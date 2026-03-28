// Full MTProto message sender with encryption, retries, and reconnection.
//
// This is a Dart port of Telethon's MTProtoSender.
// Manages the send/recv loops, pending request tracking, acknowledgments,
// and handles various server responses (RPC results, bad salt, etc.).
import 'dart:async';
import 'dart:typed_data';

import 'package:logging/logging.dart';

import '../crypto/auth_key.dart';
import '../errors/errors.dart';
import '../extensions/binary_reader.dart';
import '../extensions/binary_writer.dart';
import '../tl/core/core_objects.dart';
import '../tl/tl_object.dart';
import 'authenticator.dart';
import 'connection/connection.dart';
import 'mtproto_plain_sender.dart';
import 'mtproto_state.dart';
import 'request_state.dart';

/// The primary class for sending and receiving encrypted MTProto messages.
///
/// Handles:
/// - Connection lifecycle (connect, disconnect, reconnect)
/// - Auth key generation on first connect
/// - Asynchronous send/receive loops
/// - Request/response matching via message IDs
/// - Server salt updates and bad message handling
/// - Forwarding updates to an external queue
class MTProtoSender {
  Connection? _connection;
  final Logger _log = Logger('MTProtoSender');
  final int _retries;
  final int _delay;
  final bool _autoReconnect;
  final Duration? _connectTimeout;
  final Future<void> Function(AuthKey)? _authKeyCallback;
  final StreamController<TLObject>? _updatesQueue;
  final Future<void> Function()? _autoReconnectCallback;

  bool _userConnected = false;
  bool _reconnecting = false;

  /// The authorization key for this sender.
  AuthKey authKey;
  late MTProtoState _state;

  final Map<int, RequestState> _pendingState = {};
  final Set<int> _pendingAck = {};

  // Send/recv loop control
  final List<RequestState> _sendQueue = [];
  Completer<void>? _sendNotifier;
  bool _sendLoopRunning = false;
  bool _recvLoopRunning = false;

  /// Creates a new MTProto sender.
  ///
  /// - [authKey]: An existing auth key, or null to generate one on connect.
  /// - [retries]: Number of connection attempts before giving up.
  /// - [delay]: Seconds to wait between connection retries.
  /// - [autoReconnect]: Whether to automatically reconnect on errors.
  /// - [connectTimeout]: Timeout for each connection attempt.
  /// - [authKeyCallback]: Called when a new auth key is generated.
  /// - [updatesQueue]: Stream controller to receive Telegram updates.
  /// - [autoReconnectCallback]: Called after a successful automatic reconnect.
  MTProtoSender({
    AuthKey? authKey,
    int retries = 5,
    int delay = 1,
    bool autoReconnect = true,
    Duration? connectTimeout,
    Future<void> Function(AuthKey)? authKeyCallback,
    StreamController<TLObject>? updatesQueue,
    Future<void> Function()? autoReconnectCallback,
  }) : authKey = authKey ?? AuthKey(null),
       _retries = retries,
       _delay = delay,
       _autoReconnect = autoReconnect,
       _connectTimeout = connectTimeout,
       _authKeyCallback = authKeyCallback,
       _updatesQueue = updatesQueue,
       _autoReconnectCallback = autoReconnectCallback {
    _state = MTProtoState(this.authKey);
  }

  /// Connects to the given [connection] endpoint.
  ///
  /// If no auth key exists, one will be generated via the DH key exchange.
  /// Returns true if a new connection was established, false if already connected.
  Future<bool> connect(Connection connection) async {
    if (_userConnected) {
      _log.info('Already connected');
      return false;
    }

    _connection = connection;
    await _doConnect();
    _userConnected = true;
    return true;
  }

  /// Whether the sender is currently connected.
  bool get isConnected => _userConnected;

  Future<void> _doConnect() async {
    _log.info('Connecting to $_connection...');

    for (var attempt = 1; attempt <= _retries; attempt++) {
      try {
        await _connection!.connect(timeout: _connectTimeout);
        break;
      } catch (e) {
        if (attempt == _retries) rethrow;
        _log.warning('Connection attempt $attempt failed: $e');
        await Future.delayed(Duration(seconds: _delay));
      }
    }

    // Generate auth key if needed
    if (!authKey.isValid) {
      _log.info('No auth key, generating...');
      final plain = MTProtoPlainSender(_connection!);
      final (newAuthKey, timeOffset) = await Authenticator.doAuthentication(
        plain,
      );
      authKey.key = newAuthKey.key;
      _state.timeOffset = timeOffset;

      if (_authKeyCallback != null) {
        await _authKeyCallback(authKey);
      }
    }

    _state.reset();
    _startLoops();
  }

  void _startLoops() {
    if (!_sendLoopRunning) _sendLoop();
    if (!_recvLoopRunning) _recvLoop();
  }

  /// Sends a TL [request] and returns a future that completes with the response.
  ///
  /// If [ordered] is true and [after] is provided, the request will only be
  /// processed by the server after the specified request completes.
  Future<TLObject> send(
    TLRequest request, {
    bool ordered = false,
    RequestState? after,
  }) async {
    final state = RequestState(request, after: after);
    _sendQueue.add(state);
    // Wake up the send loop
    if (_sendNotifier != null && !_sendNotifier!.isCompleted) {
      _sendNotifier!.complete();
    }
    return state.future.future;
  }

  /// Disconnects from the server and cancels all pending requests.
  Future<void> disconnect() async {
    if (!_userConnected) return;
    _userConnected = false;
    _log.info('Disconnecting...');

    // Wake up the send loop so it can exit
    if (_sendNotifier != null && !_sendNotifier!.isCompleted) {
      _sendNotifier!.complete();
    }

    // Cancel all pending requests
    final pendingError = const ConnectionException('Disconnected');
    for (final state in _pendingState.values) {
      if (!state.future.isCompleted) {
        state.future.completeError(pendingError);
      }
    }
    _pendingState.clear();

    for (final state in _sendQueue) {
      if (!state.future.isCompleted) {
        state.future.completeError(pendingError);
      }
    }
    _sendQueue.clear();

    await _connection?.disconnect();
  }

  void _sendLoop() async {
    _sendLoopRunning = true;
    try {
      while (_userConnected && _connection?.isConnected == true) {
        if (_sendQueue.isEmpty && _pendingAck.isEmpty) {
          _sendNotifier = Completer<void>();
          try {
            await _sendNotifier!.future.timeout(
              const Duration(seconds: 60),
              onTimeout: () {},
            );
          } catch (_) {}
          if (!_userConnected) break;
          continue;
        }

        try {
          await _doSend();
        } catch (e) {
          _log.warning('Error in send loop: $e');
          if (!_userConnected) break;
        }
      }
    } finally {
      _sendLoopRunning = false;
    }
  }

  Future<void> _doSend() async {
    // Send pending acknowledgments first
    if (_pendingAck.isNotEmpty) {
      final ackData = _buildAckMessage();
      if (ackData != null) {
        final writer = BinaryWriter();
        _state.writeDataAsMessage(writer, ackData, false);
        final encrypted = _state.encryptMessageData(writer.toBytes());
        await _connection!.send(encrypted);
        _pendingAck.clear();
      }
    }

    // Send queued requests
    while (_sendQueue.isNotEmpty) {
      final state = _sendQueue.removeAt(0);
      final writer = BinaryWriter();
      state.msgId = _state.writeDataAsMessage(
        writer,
        state.data,
        true,
        afterId: state.after?.msgId,
      );

      _pendingState[state.msgId] = state;

      final encrypted = _state.encryptMessageData(writer.toBytes());
      await _connection!.send(encrypted);
      _log.fine(
        'Sent request ${state.request.runtimeType} '
        'msg_id=${state.msgId}',
      );
    }
  }

  Uint8List? _buildAckMessage() {
    if (_pendingAck.isEmpty) return null;
    final writer = BinaryWriter();
    writer.writeInt(0x62d6b459, signed: false); // MsgsAck constructor
    writer.writeInt(0x1cb5c415, signed: false); // Vector constructor
    writer.writeInt(_pendingAck.length);
    for (final msgId in _pendingAck) {
      writer.writeLong(msgId);
    }
    return writer.toBytes();
  }

  void _recvLoop() async {
    _recvLoopRunning = true;
    try {
      while (_userConnected && _connection?.isConnected == true) {
        try {
          final body = await _connection!.recv();
          final message = _state.decryptMessageData(body);
          if (message != null) {
            await _processMessage(message);
          }
        } catch (e) {
          if (!_userConnected) break;
          _log.warning('Error in recv loop: $e');
          if (e is SecurityError || e is InvalidBufferError) {
            if (_autoReconnect) {
              await _reconnect();
            }
            break;
          }
        }
      }
    } finally {
      _recvLoopRunning = false;
    }
  }

  Future<void> _processMessage(TLMessage message) async {
    _pendingAck.add(message.msgId);

    final obj = message.obj;
    final cid = obj.constructorId;

    if (cid == RpcResult.constructorIdValue) {
      await _handleRpcResult(obj as RpcResult);
    } else if (cid == MessageContainer.constructorIdValue) {
      for (final msg in (obj as MessageContainer).messages) {
        await _processMessage(msg);
      }
    } else if (cid == GzipPacked.constructorIdValue) {
      final packed = obj as GzipPacked;
      final reader = BinaryReader(packed.data);
      final innerObj = reader.tgReadObject();
      final innerMsg = TLMessage(message.msgId, message.seqNo, innerObj);
      await _processMessage(innerMsg);
    } else if (cid == 0x347773c5) {
      // Pong - just acknowledge
      _log.fine('Received Pong');
    } else if (cid == 0xedab447b) {
      // BadServerSalt
      await _handleBadServerSalt(obj);
    } else if (cid == 0xa7eff811) {
      // BadMsgNotification
      await _handleBadNotification(obj);
    } else if (cid == 0x9ec20908) {
      // NewSessionCreated - update salt from the new session info
      _log.fine('New session created by server');
    } else if (cid == 0x62d6b459) {
      // MsgsAck - server acknowledged our messages, nothing to do
      _log.fine('Received MsgsAck');
    } else {
      // Likely an update, forward to the updates queue
      _log.fine('Received update: ${obj.runtimeType}');
      _updatesQueue?.add(obj);
    }
  }

  Future<void> _handleRpcResult(RpcResult result) async {
    final state = _pendingState.remove(result.reqMsgId);
    if (state == null) {
      _log.warning(
        'Received RPC result for unknown message ${result.reqMsgId}',
      );
      return;
    }

    if (result.error != null) {
      final err = result.error as RpcErrorObj;
      final rpcErr = rpcMessageToError(
        err.errorCode,
        err.errorMessage,
        requestId: result.reqMsgId,
      );
      if (!state.future.isCompleted) {
        state.future.completeError(rpcErr);
      }
      return;
    }

    try {
      final reader = BinaryReader(result.body);
      final obj = state.request.readResult(reader);
      if (!state.future.isCompleted) {
        state.future.complete(obj);
      }
    } catch (e) {
      if (!state.future.isCompleted) {
        state.future.completeError(e);
      }
    }
  }

  Future<void> _handleBadServerSalt(TLObject obj) async {
    // BadServerSalt layout: constructor(4) + bad_msg_id(8) +
    //   bad_msg_seqno(4) + error_code(4) + new_server_salt(8)
    final bytes = obj.toBytes();
    final reader = BinaryReader(bytes);
    reader.readInt(signed: false); // constructor
    final badMsgId = reader.readLong();
    reader.readInt(); // bad_msg_seqno
    reader.readInt(); // error_code
    _state.salt = reader.readLong();
    _log.info('Updated server salt, resending message $badMsgId');

    // Resend the affected message
    final state = _pendingState.remove(badMsgId);
    if (state != null) {
      _sendQueue.add(state);
      if (_sendNotifier != null && !_sendNotifier!.isCompleted) {
        _sendNotifier!.complete();
      }
    }
  }

  Future<void> _handleBadNotification(TLObject obj) async {
    final bytes = obj.toBytes();
    final reader = BinaryReader(bytes);
    reader.readInt(signed: false); // constructor
    final badMsgId = reader.readLong();
    reader.readInt(); // bad_msg_seqno
    final errorCode = reader.readInt();

    _log.warning(
      'Bad message notification: code $errorCode '
      'for msg_id $badMsgId',
    );

    final state = _pendingState.remove(badMsgId);
    if (state != null && !state.future.isCompleted) {
      state.future.completeError(BadMessageError(errorCode));
    }
  }

  Future<void> _reconnect() async {
    if (_reconnecting) return;
    _reconnecting = true;
    _log.info('Attempting to reconnect...');

    try {
      await _connection?.disconnect();
      _state.reset();
      await _doConnect();

      // Resend all pending messages
      for (final state in _pendingState.values) {
        _sendQueue.add(state);
      }
      _pendingState.clear();

      if (_sendNotifier != null && !_sendNotifier!.isCompleted) {
        _sendNotifier!.complete();
      }

      if (_autoReconnectCallback != null) {
        await _autoReconnectCallback();
      }

      _log.info('Reconnected successfully');
    } catch (e) {
      _log.severe('Failed to reconnect: $e');
      // Fail all pending requests
      final error = ConnectionException('Reconnection failed: $e');
      for (final state in _pendingState.values) {
        if (!state.future.isCompleted) {
          state.future.completeError(error);
        }
      }
      _pendingState.clear();
      for (final state in _sendQueue) {
        if (!state.future.isCompleted) {
          state.future.completeError(error);
        }
      }
      _sendQueue.clear();
    } finally {
      _reconnecting = false;
    }
  }
}
