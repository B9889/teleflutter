// WebSocket connection implementation for MTProto transport on web platforms.
//
// Telegram supports WebSocket connections to CDN endpoints for browser-based clients.
// Each WebSocket binary message corresponds to one complete MTProto transport frame.
import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:web/web.dart' as web;

import '_connection_shared.dart';

export '_connection_shared.dart';

/// Maps DC IDs to Telegram's official web CDN WebSocket hostnames.
const Map<int, String> _dcHostnames = {
  1: 'pluto.web.telegram.org',
  2: 'venus.web.telegram.org',
  3: 'aurora.web.telegram.org',
  4: 'vesta.web.telegram.org',
  5: 'flora.web.telegram.org',
};

/// Base class for all MTProto transport connections on web platforms.
///
/// Uses WebSocket connections to Telegram's CDN endpoints. Subclasses must
/// implement [createCodec] to provide the appropriate [PacketCodec].
///
/// The WebSocket URL is automatically derived from [dcId] using Telegram's
/// official CDN hostnames. Override [wsUrl] to use a custom endpoint.
abstract class Connection {
  /// The IP address of the Telegram DC (kept for API compatibility with native).
  final String ip;

  /// The port number of the Telegram DC.
  final int port;

  /// The data center ID.
  final int dcId;

  final Logger _log = Logger('Connection');

  web.WebSocket? _socket;
  bool _connected = false;
  late PacketCodec _codec;
  final List<Uint8List> _messageQueue = [];
  late StreamController<void> _msgNotifier;
  StreamSubscription<web.MessageEvent>? _msgSub;
  StreamSubscription<web.CloseEvent>? _closeSub;

  /// Creates a connection targeting the DC at [ip]:[port] with ID [dcId].
  Connection(this.ip, this.port, this.dcId);

  /// Creates the codec appropriate for this transport mode.
  PacketCodec createCodec();

  /// The WebSocket URL to connect to.
  ///
  /// Defaults to Telegram's CDN WebSocket endpoint for [dcId].
  /// Override to use a custom or proxy endpoint.
  String get wsUrl {
    final host = _dcHostnames[dcId] ?? 'venus.web.telegram.org';
    return 'wss://$host/apiws';
  }

  /// Establishes a WebSocket connection and initializes the transport codec.
  Future<void> connect({Duration? timeout}) async {
    timeout ??= const Duration(seconds: 10);
    _log.info('Connecting to $wsUrl (DC$dcId)...');

    _msgNotifier = StreamController<void>.broadcast();
    final openCompleter = Completer<void>();

    _socket = web.WebSocket(wsUrl);
    _socket!.binaryType = 'arraybuffer';

    _socket!.onOpen.first.then((_) {
      if (!openCompleter.isCompleted) openCompleter.complete();
    });

    _socket!.onError.first.then((_) {
      if (!openCompleter.isCompleted) {
        openCompleter.completeError(
          ConnectionException('Failed to connect to $wsUrl'),
        );
      }
    });

    _msgSub = _socket!.onMessage.listen((event) {
      final data = event.data;
      if (data != null) {
        final bytes = (data as JSArrayBuffer).toDart.asUint8List();
        _messageQueue.add(Uint8List.fromList(bytes));
        if (!_msgNotifier.isClosed) _msgNotifier.add(null);
      }
    });

    _closeSub = _socket!.onClose.listen((_) {
      _connected = false;
      if (!openCompleter.isCompleted) {
        openCompleter.completeError(
          ConnectionException('WebSocket closed during connect'),
        );
      }
      if (!_msgNotifier.isClosed) _msgNotifier.add(null);
    });

    await openCompleter.future.timeout(
      timeout,
      onTimeout: () =>
          throw ConnectionException('Connection to $wsUrl timed out'),
    );

    _codec = createCodec();
    _connected = true;

    final tag = _codec.tag;
    if (tag != null) {
      _socket!.send(tag.toJS);
    }

    _log.info('Connected to $wsUrl (DC$dcId)');
  }

  /// Whether the WebSocket connection is currently open.
  bool get isConnected => _connected;

  /// Sends a TL payload [data] through the WebSocket connection.
  ///
  /// The data is encoded by the transport codec before sending.
  /// Throws [ConnectionException] if not connected.
  Future<void> send(Uint8List data) async {
    if (!_connected || _socket == null) {
      throw const ConnectionException('Not connected');
    }
    _socket!.send(_codec.encodePacket(data).toJS);
  }

  /// Receives one complete TL payload from the WebSocket connection.
  ///
  /// Waits for the next WebSocket message and decodes it using the transport
  /// codec. Throws [ConnectionException] if the connection is closed.
  Future<Uint8List> recv() async {
    if (!_connected) {
      throw const ConnectionException('Not connected');
    }

    while (_messageQueue.isEmpty) {
      if (!_connected) throw const ConnectionException('Connection closed');
      try {
        await _msgNotifier.stream.first;
      } catch (_) {
        if (_messageQueue.isEmpty) {
          throw const ConnectionException('Connection closed while waiting');
        }
      }
    }

    final rawMessage = _messageQueue.removeAt(0);
    // Decode the WebSocket message using the transport codec
    final reader = BufferedReader();
    reader.addData(rawMessage);
    return await _codec.readPacket(reader);
  }

  /// Closes the WebSocket connection and releases all resources.
  Future<void> disconnect() async {
    if (!_connected) return;
    _connected = false;
    _log.info('Disconnecting from $wsUrl');

    await _msgSub?.cancel();
    await _closeSub?.cancel();
    _msgSub = null;
    _closeSub = null;

    if (!_msgNotifier.isClosed) {
      _msgNotifier.close();
    }

    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
  }

  @override
  String toString() => '$wsUrl/DC$dcId/${runtimeType.toString()}';
}

/// WebSocket connection using the TCP Abridged transport codec.
///
/// This is the default connection type for web platforms. Connects to
/// Telegram's CDN WebSocket endpoints using the Abridged MTProto transport.
class ConnectionWebSocket extends Connection {
  /// Creates a WebSocket connection to DC [dcId].
  ///
  /// The [ip] and [port] parameters are accepted for API compatibility with
  /// native connections but are not used directly; the WebSocket URL is
  /// derived from [dcId] via [Connection.wsUrl].
  ConnectionWebSocket(super.ip, super.port, super.dcId);

  @override
  PacketCodec createCodec() => _WebSocketAbridgedCodec();
}

/// Packet codec for WebSocket transport using Abridged framing.
///
/// Sends the 0xEF tag on connection and uses Abridged length encoding
/// for outgoing packets. Compatible with Telegram's WebSocket transport.
class _WebSocketAbridgedCodec implements PacketCodec {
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
