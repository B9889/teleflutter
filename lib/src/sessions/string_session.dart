import 'dart:convert';
import 'dart:typed_data';
import '../crypto/auth_key.dart';
import 'memory_session.dart';

class StringSession extends MemorySession {
  static const String _encoding = '1'; // Version prefix

  StringSession([String? sessionString]) {
    if (sessionString != null && sessionString.isNotEmpty) {
      _load(sessionString);
    }
  }

  void _load(String sessionString) {
    if (sessionString[0] != _encoding) {
      throw ArgumentError('Invalid session string version');
    }

    final data = base64Url.decode(sessionString.substring(1));
    if (data.length < 259) {
      throw ArgumentError('Session string too short');
    }

    final bd = ByteData.sublistView(Uint8List.fromList(data));
    final dcId = bd.getUint8(0);

    // Read IP address (4 or 16 bytes depending on IPv4/IPv6)
    final ipBytes = data.sublist(1, 5);
    final ip = ipBytes.join('.');

    final port = bd.getUint16(5, Endian.big);
    final authKeyData = Uint8List.fromList(data.sublist(7, 263));

    setDc(dcId, ip, port);
    authKey = AuthKey(authKeyData);
  }

  @override
  void save() {
    // String sessions are saved by calling toString()
  }

  String encode() {
    final buffer = BytesBuilder();
    buffer.addByte(dcId);

    // IP address as 4 bytes
    final parts = serverAddress.split('.');
    for (final part in parts) {
      buffer.addByte(int.parse(part));
    }

    // Port as 2 bytes big-endian
    final portData = ByteData(2);
    portData.setUint16(0, port, Endian.big);
    buffer.add(portData.buffer.asUint8List());

    // Auth key (256 bytes)
    if (authKey?.key != null) {
      buffer.add(authKey!.key!);
    } else {
      buffer.add(Uint8List(256));
    }

    return _encoding + base64Url.encode(buffer.toBytes());
  }

  @override
  String toString() => encode();
}
