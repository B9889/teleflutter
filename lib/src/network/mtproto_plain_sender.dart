// MTProto plain-text message sender for unauthenticated requests.
//
// This is a Dart port of Telethon's MTProtoPlainSender.
// Used during the initial key exchange (authentication) phase where
// messages are sent unencrypted (auth_key_id = 0).
import 'package:logging/logging.dart';

import '../extensions/binary_reader.dart';
import '../extensions/binary_writer.dart';
import '../tl/tl_object.dart';
import 'connection/connection.dart';

/// Sends and receives unencrypted MTProto messages.
///
/// Plain messages have the format:
///   [auth_key_id:8 = 0][msg_id:8][msg_len:4][body:N]
///
/// This sender is only used for the authentication handshake before
/// an auth key has been negotiated.
class MTProtoPlainSender {
  final Connection _connection;
  final Logger _log = Logger('MTProtoPlainSender');
  int _sequence = 0;

  MTProtoPlainSender(this._connection);

  /// Sends a [request] as an unencrypted message and reads the response.
  ///
  /// The response is parsed using [TLRequest.readResult] on the request
  /// object itself, which knows how to deserialize its expected result type.
  Future<TLObject> send(TLRequest request) async {
    final body = request.toBytes();
    final writer = BinaryWriter();

    // auth_key_id = 0 (8 bytes) - indicates plain text
    writer.writeLong(0);

    // msg_id (8 bytes) - must be divisible by 4, based on current time
    final now = DateTime.now().millisecondsSinceEpoch;
    final seconds = now ~/ 1000;
    final millis = now % 1000;
    // Construct msg_id: upper 32 bits = unix time, lower 32 bits from millis
    // Must be divisible by 4 (last 2 bits = 0)
    var msgId = (seconds << 32) | ((millis * 4294967) & 0xFFFFFFFC);
    // Ensure uniqueness by incorporating the sequence counter
    msgId += _sequence * 4;
    writer.writeLong(msgId);

    // message_data_length
    writer.writeInt(body.length);

    // message_data
    writer.write(body);

    _log.fine('Sending plain message #$_sequence (${body.length} bytes)');
    await _connection.send(writer.toBytes());
    _sequence++;

    // Read the response
    final responseBody = await _connection.recv();
    final reader = BinaryReader(responseBody);

    final authKeyId = reader.readLong();
    if (authKeyId != 0) {
      throw StateError(
        'Bad auth_key_id in plain response: expected 0, got $authKeyId',
      );
    }

    final responseMsgId = reader.readLong();
    _log.fine('Received plain response msg_id=$responseMsgId');

    final msgLen = reader.readInt();
    if (msgLen <= 0) {
      throw StateError('Invalid message length in plain response: $msgLen');
    }

    return request.readResult(reader);
  }
}
