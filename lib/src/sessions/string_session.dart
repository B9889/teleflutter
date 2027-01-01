import 'dart:convert';
import 'dart:typed_data';

import '../crypto/auth_key.dart';
import 'memory_session.dart';

/// Telethon StringSession v1.
///
/// Binary payload (big-endian): DC id, packed IPv4/IPv6 address, port,
/// and the 256-byte MTProto authorization key. The encoded string is a
/// bearer credential: anyone who obtains it can access the Telegram account.
class StringSession extends MemorySession {
  static const String _encoding = '1';
  static const int _authKeyLength = 256;

  StringSession([String? sessionString]) {
    if (sessionString != null && sessionString.isNotEmpty) {
      _load(sessionString.trim());
    }
  }

  void _load(String sessionString) {
    if (!sessionString.startsWith(_encoding)) {
      throw ArgumentError('Unsupported Telethon StringSession version');
    }

    late final Uint8List data;
    try {
      data = Uint8List.fromList(base64Url.decode(sessionString.substring(1)));
    } on FormatException {
      throw ArgumentError('StringSession is not valid Base64URL');
    }

    // Telethon v1: 1-byte DC + 4/16-byte IP + 2-byte port + 256-byte key.
    final ipLength = data.length == 1 + 4 + 2 + _authKeyLength
        ? 4
        : data.length == 1 + 16 + 2 + _authKeyLength
            ? 16
            : 0;
    if (ipLength == 0) {
      throw ArgumentError(
        'Invalid Telethon StringSession payload length: ${data.length}',
      );
    }

    final view = ByteData.sublistView(data);
    final dcId = view.getUint8(0);
    final ipBytes = data.sublist(1, 1 + ipLength);
    final ip = ipLength == 4 ? ipBytes.join('.') : _formatIpv6(ipBytes);
    final portOffset = 1 + ipLength;
    final port = view.getUint16(portOffset, Endian.big);
    final key = Uint8List.fromList(
      data.sublist(portOffset + 2, portOffset + 2 + _authKeyLength),
    );

    if (dcId < 1 || dcId > 5 || port == 0 || key.every((b) => b == 0)) {
      throw ArgumentError('StringSession contains invalid connection data');
    }

    setDc(dcId, ip, port);
    authKey = AuthKey(key);
  }

  @override
  void save() {
    // Persist by explicitly calling encode().
  }

  String encode() {
    final key = authKey?.key;
    if (dcId < 1 || dcId > 5 || serverAddress.isEmpty || port < 1 || port > 65535 ||
        key == null || key.length != _authKeyLength) {
      throw StateError('Cannot encode an incomplete Telethon session');
    }

    final ipBytes = _parseIp(serverAddress);
    final buffer = BytesBuilder();
    buffer.addByte(dcId);
    buffer.add(ipBytes);
    final portData = ByteData(2)..setUint16(0, port, Endian.big);
    buffer.add(portData.buffer.asUint8List());
    buffer.add(key);
    return _encoding + base64Url.encode(buffer.toBytes());
  }

  static Uint8List _parseIp(String address) {
    final ipv4 = address.split('.');
    if (ipv4.length == 4) {
      final values = ipv4.map(int.tryParse).toList();
      if (values.any((v) => v == null || v < 0 || v > 255)) {
        throw StateError('Invalid IPv4 address');
      }
      return Uint8List.fromList(values.cast<int>());
    }

    if (!address.contains(':')) {
      throw StateError('Invalid IP address');
    }
    var normalized = address.toLowerCase();
    if (normalized.contains('.')) {
      final lastColon = normalized.lastIndexOf(':');
      if (lastColon < 0) throw StateError('Invalid IPv6 address');
      final tail = _parseIp(normalized.substring(lastColon + 1));
      normalized = normalized.substring(0, lastColon) +
          ':${((tail[0] << 8) | tail[1]).toRadixString(16)}:${((tail[2] << 8) | tail[3]).toRadixString(16)}';
    }

    final halves = normalized.split('::');
    if (halves.length > 2) throw StateError('Invalid IPv6 address');
    final left = halves[0].isEmpty ? <String>[] : halves[0].split(':');
    final right = halves.length == 1 || halves[1].isEmpty
        ? <String>[]
        : halves[1].split(':');
    final missing = 8 - left.length - right.length;
    if ((halves.length == 1 && missing != 0) ||
        (halves.length == 2 && missing < 1)) {
      throw StateError('Invalid IPv6 address');
    }
    final groups = [
      ...left,
      ...List<String>.filled(missing, '0'),
      ...right,
    ];
    if (groups.length != 8) throw StateError('Invalid IPv6 address');

    final result = Uint8List(16);
    for (var i = 0; i < 8; i++) {
      final value = int.tryParse(groups[i], radix: 16);
      if (value == null || value < 0 || value > 0xffff) {
        throw StateError('Invalid IPv6 address');
      }
      result[i * 2] = value >> 8;
      result[i * 2 + 1] = value & 0xff;
    }
    return result;
  }

  static String _formatIpv6(Uint8List bytes) {
    final groups = List<int>.generate(
      8,
      (i) => (bytes[i * 2] << 8) | bytes[i * 2 + 1],
    );

    var bestStart = -1;
    var bestLength = 1;
    for (var i = 0; i < groups.length;) {
      if (groups[i] != 0) {
        i++;
        continue;
      }
      var end = i;
      while (end < groups.length && groups[end] == 0) {
        end++;
      }
      if (end - i > bestLength) {
        bestStart = i;
        bestLength = end - i;
      }
      i = end;
    }
    if (bestStart < 0) {
      return groups.map((v) => v.toRadixString(16)).join(':');
    }
    final before = groups
        .sublist(0, bestStart)
        .map((v) => v.toRadixString(16))
        .join(':');
    final after = groups
        .sublist(bestStart + bestLength)
        .map((v) => v.toRadixString(16))
        .join(':');
    return '$before::$after';
  }

  @override
  String toString() => encode();
}
