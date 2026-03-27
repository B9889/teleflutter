// TCP Abridged transport connection.
//
// This is a Dart port of Telethon's ConnectionTcpAbridged.
// Uses a compact length encoding: 1 byte for small packets,
// 4 bytes (0x7F prefix + 3 bytes) for larger ones.
import 'dart:typed_data';

import 'connection.dart';

/// Packet codec for the TCP Abridged transport mode.
///
/// The initial tag byte 0xEF is sent after connecting. Packet lengths
/// are encoded in units of 4 bytes (since all TL payloads are 4-byte aligned):
///
/// - If length/4 < 127: a single byte holds the value.
/// - Otherwise: 0x7F followed by 3 little-endian bytes for length/4.
class AbridgedPacketCodec extends PacketCodec {
  @override
  Uint8List? get tag => Uint8List.fromList([0xEF]);

  @override
  Uint8List encodePacket(Uint8List data) {
    final length = data.length ~/ 4;
    if (length >= 127) {
      final result = Uint8List(4 + data.length);
      result[0] = 0x7F;
      result[1] = length & 0xFF;
      result[2] = (length >> 8) & 0xFF;
      result[3] = (length >> 16) & 0xFF;
      result.setRange(4, 4 + data.length, data);
      return result;
    } else {
      final result = Uint8List(1 + data.length);
      result[0] = length;
      result.setRange(1, 1 + data.length, data);
      return result;
    }
  }

  @override
  Future<Uint8List> readPacket(BufferedReader reader) async {
    final lenByte = await reader.readExactly(1);
    int length;
    if (lenByte[0] >= 127) {
      final lenBytes = await reader.readExactly(3);
      length = lenBytes[0] | (lenBytes[1] << 8) | (lenBytes[2] << 16);
    } else {
      length = lenByte[0];
    }
    return await reader.readExactly(length * 4);
  }
}

/// TCP Abridged transport connection.
///
/// The most compact transport mode. Sends a 0xEF tag byte on connect
/// and uses minimal length encoding overhead.
class ConnectionTcpAbridged extends Connection {
  ConnectionTcpAbridged(super.ip, super.port, super.dcId);

  @override
  PacketCodec createCodec() => AbridgedPacketCodec();
}
