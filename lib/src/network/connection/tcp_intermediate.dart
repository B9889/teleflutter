// TCP Intermediate transport connection.
//
// This is a Dart port of Telethon's ConnectionTcpIntermediate.
// Packets are framed with a simple 4-byte little-endian length prefix.
import 'dart:typed_data';

import 'connection.dart';

/// Packet codec for the TCP Intermediate transport mode.
///
/// The tag 0xEEEEEEEE (4 bytes) is sent after connecting.
/// Each packet is simply: [length:4 LE][body:N].
class IntermediatePacketCodec extends PacketCodec {
  @override
  Uint8List? get tag => Uint8List.fromList([0xEE, 0xEE, 0xEE, 0xEE]);

  @override
  Uint8List encodePacket(Uint8List data) {
    final result = Uint8List(4 + data.length);
    ByteData.sublistView(result).setInt32(0, data.length, Endian.little);
    result.setRange(4, 4 + data.length, data);
    return result;
  }

  @override
  Future<Uint8List> readPacket(BufferedReader reader) async {
    final lenBytes = await reader.readExactly(4);
    final length = ByteData.sublistView(lenBytes).getInt32(0, Endian.little);
    if (length <= 0) {
      throw StateError('Invalid packet length: $length');
    }
    return await reader.readExactly(length);
  }
}

/// TCP Intermediate transport connection.
///
/// A simple transport mode that uses a 4-byte length prefix for each
/// packet and sends 0xEEEEEEEE as the initial tag.
class ConnectionTcpIntermediate extends Connection {
  ConnectionTcpIntermediate(super.ip, super.port, super.dcId);

  @override
  PacketCodec createCodec() => IntermediatePacketCodec();
}
