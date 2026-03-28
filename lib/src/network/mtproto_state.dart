// MTProto protocol state management: encryption, decryption, and sequencing.
//
// This is a Dart port of Telethon's MTProtoState.
// Manages message IDs, sequence numbers, encryption/decryption of
// MTProto messages, and salt/session tracking.
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:logging/logging.dart';

import '../crypto/aes.dart';
import '../crypto/auth_key.dart';
import '../errors/errors.dart';
import '../extensions/binary_reader.dart';
import '../extensions/binary_writer.dart';
import '../tl/core/core_objects.dart';

/// Maximum number of recent remote message IDs to track for deduplication.
const int maxRecentMsgIds = 500;

/// How far into the future (seconds) a server message ID can be before
/// it is considered suspicious.
const int msgTooNewDelta = 30;

/// How far into the past (seconds) a server message ID can be before
/// it is considered too old.
const int msgTooOldDelta = 300;

/// Maximum consecutive ignored messages before raising a security error.
const int maxConsecutiveIgnored = 10;

/// Manages the encryption state for an MTProto session.
///
/// Handles:
/// - Message ID generation (monotonically increasing, time-based)
/// - Sequence number tracking (content-related vs non-content-related)
/// - Message encryption (AES-IGE with SHA-256 key derivation)
/// - Message decryption and validation
/// - Duplicate message detection
class MTProtoState {
  /// The authorization key used for encryption/decryption.
  AuthKey authKey;

  final Logger _log;

  /// Offset in seconds between local time and server time.
  int timeOffset = 0;

  /// The server salt for this session.
  int salt = 0;

  int _id = 0;
  int _sequence = 0;
  int _lastMsgId = 0;
  final List<int> _recentRemoteIds = [];
  int _highestRemoteId = 0;
  int _ignoreCount = 0;

  MTProtoState(this.authKey, {Logger? logger})
    : _log = logger ?? Logger('MTProtoState') {
    reset();
  }

  /// Resets the session state: generates a new random session ID and clears
  /// all sequence and message tracking state.
  void reset() {
    final random = Random.secure();
    final bytes = Uint8List(8);
    for (var i = 0; i < 8; i++) {
      bytes[i] = random.nextInt(256);
    }
    _id = ByteData.sublistView(bytes).getInt64(0, Endian.little);
    _sequence = 0;
    _lastMsgId = 0;
    _recentRemoteIds.clear();
    _highestRemoteId = 0;
    _ignoreCount = 0;
  }

  /// Updates the message ID of the given [message] to a fresh value.
  void updateMessageId(TLMessage message) {
    message.msgId = _getNewMsgId();
  }

  /// Derives AES key and IV from [authKeyData] and [msgKey] for
  /// MTProto 2.0 encryption.
  ///
  /// [client] should be true when encrypting (client -> server) and
  /// false when decrypting (server -> client).
  ///
  /// Returns a tuple of (aesKey, aesIv), each 32 bytes.
  static (Uint8List, Uint8List) calcKey(
    Uint8List authKeyData,
    Uint8List msgKey,
    bool client,
  ) {
    final x = client ? 0 : 8;

    final sha256a = sha256
        .convert(
          Uint8List.fromList([...msgKey, ...authKeyData.sublist(x, x + 36)]),
        )
        .bytes;

    final sha256b = sha256
        .convert(
          Uint8List.fromList([
            ...authKeyData.sublist(x + 40, x + 76),
            ...msgKey,
          ]),
        )
        .bytes;

    final aesKey = Uint8List.fromList([
      ...sha256a.sublist(0, 8),
      ...sha256b.sublist(8, 24),
      ...sha256a.sublist(24, 32),
    ]);

    final aesIv = Uint8List.fromList([
      ...sha256b.sublist(0, 8),
      ...sha256a.sublist(8, 24),
      ...sha256b.sublist(24, 32),
    ]);

    return (aesKey, aesIv);
  }

  /// Writes [data] into [buffer] as a properly formatted MTProto message.
  ///
  /// If [afterId] is provided, the data is wrapped in an InvokeAfterMsg
  /// container to enforce ordering relative to the specified message.
  ///
  /// Returns the assigned message ID.
  int writeDataAsMessage(
    BinaryWriter buffer,
    Uint8List data,
    bool contentRelated, {
    int? afterId,
  }) {
    final msgId = _getNewMsgId();
    final seqNo = _getSeqNo(contentRelated);

    Uint8List body;
    if (afterId == null) {
      body = GzipPacked.gzipIfSmaller(contentRelated, data);
    } else {
      // Wrap in InvokeAfterMsg
      final writer = BinaryWriter();
      writer.writeInt(
        0xcb9f372d,
        signed: false,
      ); // InvokeAfterMsgRequest constructor
      writer.writeLong(afterId);
      writer.write(data);
      body = GzipPacked.gzipIfSmaller(contentRelated, writer.toBytes());
    }

    buffer.writeLong(msgId);
    buffer.writeInt(seqNo);
    buffer.writeInt(body.length);
    buffer.write(body);
    return msgId;
  }

  /// Encrypts the given message [data] using the current auth key.
  ///
  /// The data should already contain the message body (msg_id, seq_no, etc.)
  /// as written by [writeDataAsMessage]. This method prepends the salt and
  /// session ID, adds random padding, computes the message key, and
  /// encrypts with AES-IGE.
  ///
  /// Returns the complete encrypted payload ready to send:
  ///   [auth_key_id:8][msg_key:16][encrypted_data:N]
  Uint8List encryptMessageData(Uint8List data) {
    final writer = BinaryWriter();
    writer.writeLong(salt);
    writer.writeLong(_id);
    writer.write(data);
    final paddedData = writer.toBytes();

    // Padding must be 12..1024 bytes, total (paddedData + padding) % 16 == 0
    var paddingLen = (-(paddedData.length + 12) % 16 + 12);
    if (paddingLen < 12) paddingLen += 16;
    final random = Random.secure();
    final padding = Uint8List(paddingLen);
    for (var i = 0; i < paddingLen; i++) {
      padding[i] = random.nextInt(256);
    }

    // msg_key_large = SHA256(auth_key[88:120] + data + padding)
    final msgKeyLarge = sha256
        .convert(
          Uint8List.fromList([
            ...authKey.key!.sublist(88, 120),
            ...paddedData,
            ...padding,
          ]),
        )
        .bytes;

    final msgKey = Uint8List.fromList(msgKeyLarge.sublist(8, 24));
    final (aesKey, aesIv) = calcKey(authKey.key!, msgKey, true);

    final encrypted = AES.encryptIge(
      Uint8List.fromList([...paddedData, ...padding]),
      aesKey,
      aesIv,
    );

    final keyIdBytes = ByteData(8);
    keyIdBytes.setUint64(0, authKey.keyId!, Endian.little);

    return Uint8List.fromList([
      ...keyIdBytes.buffer.asUint8List(),
      ...msgKey,
      ...encrypted,
    ]);
  }

  /// Decrypts an incoming encrypted message [body] from the server.
  ///
  /// Validates the auth key ID, message key, session ID, and checks
  /// for duplicate or out-of-order messages.
  ///
  /// Returns the deserialized [TLMessage], or null if the message
  /// should be ignored (e.g. duplicate).
  TLMessage? decryptMessageData(Uint8List body) {
    if (body.length < 8) {
      throw InvalidBufferError(body.toList());
    }

    final keyId = ByteData.sublistView(body, 0, 8).getUint64(0, Endian.little);
    if (keyId != authKey.keyId) {
      throw SecurityError('Server replied with an invalid auth key');
    }

    final msgKey = Uint8List.sublistView(body, 8, 24);
    final (aesKey, aesIv) = calcKey(authKey.key!, msgKey, false);
    final decrypted = AES.decryptIge(
      Uint8List.sublistView(body, 24),
      aesKey,
      aesIv,
    );

    // Verify msg_key matches SHA256 of auth_key[96:128] + decrypted
    final ourKey = sha256
        .convert(
          Uint8List.fromList([...authKey.key!.sublist(96, 128), ...decrypted]),
        )
        .bytes;

    for (var i = 0; i < 16; i++) {
      if (msgKey[i] != ourKey[i + 8]) {
        throw SecurityError("Received msg_key doesn't match with expected one");
      }
    }

    final reader = BinaryReader(Uint8List.fromList(decrypted));
    reader.readLong(); // remote salt (ignored, server may update it)
    final sessionId = reader.readLong();
    if (sessionId != _id) {
      throw SecurityError('Server replied with a wrong session ID');
    }

    final remoteMsgId = reader.readLong();
    if (remoteMsgId % 2 != 1) {
      throw SecurityError('Server sent an even msg_id');
    }

    // Check for duplicate messages
    if (remoteMsgId <= _highestRemoteId &&
        _recentRemoteIds.contains(remoteMsgId)) {
      _log.warning('Server resent older message $remoteMsgId, ignoring');
      _countIgnored();
      return null;
    }

    final remoteSequence = reader.readInt();
    reader.readInt(); // msg_len (not needed, we read from the reader directly)

    final obj = reader.tgReadObject();

    _recentRemoteIds.add(remoteMsgId);
    if (_recentRemoteIds.length > maxRecentMsgIds) {
      _recentRemoteIds.removeAt(0);
    }
    if (remoteMsgId > _highestRemoteId) {
      _highestRemoteId = remoteMsgId;
    }
    _ignoreCount = 0;

    return TLMessage(remoteMsgId, remoteSequence, obj);
  }

  void _countIgnored() {
    _ignoreCount++;
    if (_ignoreCount >= maxConsecutiveIgnored) {
      throw SecurityError('Too many messages had to be ignored consecutively');
    }
  }

  int _getNewMsgId() {
    final now = DateTime.now().millisecondsSinceEpoch / 1000 + timeOffset;
    final nanoseconds = ((now - now.floor()) * 1e9).toInt();
    var newMsgId = (now.floor() << 32) | (nanoseconds << 2);

    if (_lastMsgId >= newMsgId) {
      newMsgId = _lastMsgId + 4;
    }

    _lastMsgId = newMsgId;
    return newMsgId;
  }

  /// Updates [timeOffset] based on a known correct server message ID.
  ///
  /// Returns the new time offset value.
  int updateTimeOffset(int correctMsgId) {
    final old = timeOffset;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final correct = correctMsgId >> 32;
    timeOffset = correct - now;

    if (timeOffset != old) {
      _lastMsgId = 0;
      _log.fine('Updated time offset (old=$old, new=$timeOffset)');
    }

    return timeOffset;
  }

  int _getSeqNo(bool contentRelated) {
    if (contentRelated) {
      final result = _sequence * 2 + 1;
      _sequence++;
      return result;
    }
    return _sequence * 2;
  }
}
