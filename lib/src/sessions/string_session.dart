import 'dart:convert';
import 'dart:typed_data';

import '../crypto/auth_key.dart';
import 'memory_session.dart';

/// A serialisable Telegram session compatible with the library's v1 format.
///
/// The encoded payload is: DC id, IPv4 address, port and 256-byte auth key.
/// Keep the returned string private: anyone holding it may access the account.
class StringSession extends MemorySession {
  static const String _encoding = '1';

  StringSession([String? sessionString]) {
    if (sessionString != null && sessionString.isNotEmpty) {
      _load(sessionString.trim());
    }
  }

  void _load(String sessionString) {
    if (!sessionString.startsWith(_encoding)) {
      throw ArgumentError('Unsupported session string version');
    }

    late final Uint8List data;
    try {
      data = Uint8List.fromList(base64Url.decode(sessionString.substring(1)));
    } on FormatException {
      throw ArgumentError('Session string is not valid Base64URL');
    }

    // v1 currently stores IPv4 (1 + 4 + 2 + 256 = 263 bytes).
    if (data.length != 263) {
      throw ArgumentError(
        'Unsupported session payload length: ${data.length}. '
        'This version expects an IPv4 StringSession.',
      );
    }

    final view = ByteData.sublistView(data);
    final dcId = view.getUint8(0);
    final ip = data.sublist(1, 5).join('.');
    final port = view.getUint16(5, Endian.big);
    final authKeyData = Uint8List.fromList(data.sublist(7, 263));

    if (dcId == 0 || port == 0 || authKeyData.every((byte) => byte == 0)) {
      throw ArgumentError('Session data is incomplete or invalid');
    }

    setDc(dcId, ip, port);
    authKey = AuthKey(authKeyData);
  }

  @override
  void save() {
    // Persist by explicitly calling encode().
  }

  String encode() {
    if (dcId == 0 || serverAddress.isEmpty || port == 0 || authKey?.key == null) {
      throw StateError('Cannot encode an incomplete Telegram session');
    }

    final parts = serverAddress.split('.');
    if (parts.length != 4) {
      throw StateError('Only IPv4 sessions are supported by this encoder');
    }

    final buffer = BytesBuilder();
    buffer.addByte(dcId);
    for (final part in parts) {
      final octet = int.tryParse(part);
      if (octet == null || octet < 0 || octet > 255) {
        throw StateError('Invalid IPv4 address');
      }
      buffer.addByte(octet);
    }

    final portData = ByteData(2)..setUint16(0, port, Endian.big);
    buffer.add(portData.buffer.asUint8List());
    buffer.add(authKey!.key!);

    return _encoding + base64Url.encode(buffer.toBytes());
  }

  @override
  String toString() => encode();
}
