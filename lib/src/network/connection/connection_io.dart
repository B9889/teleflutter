// Native TCP connection implementation for MTProto transport.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';

import '_connection_shared.dart';

export '_connection_shared.dart';

/// Base class for all MTProto transport connections on native platforms.
///
/// Uses raw TCP sockets via [dart:io]. Subclasses must implement [createCodec]
/// to provide the appropriate [PacketCodec] for their transport mode.
abstract class Connection {
  /// The IP address of the Telegram DC to connect to.
  final String ip;

  /// The port number of the Telegram DC.
  final int port;

  /// The data center ID.
  final int dcId;

  final Logger _log = Logger('Connection');

  Socket? _socket;
  bool _connected = false;
  late PacketCodec _codec;
  final BufferedReader _reader = BufferedReader();
  StreamSubscription? _socketSub;

  /// Creates a connection to the given [ip]:[port] on data center [dcId].
  Connection(this.ip, this.port, this.dcId);

  /// Creates the codec appropriate for this transport mode.
  PacketCodec createCodec();

  /// Establishes a TCP connection and initializes the transport codec.
  ///
  /// If the codec specifies a [PacketCodec.tag], it is written
  /// immediately after connecting.
  Future<void> connect({Duration? timeout}) async {
    timeout ??= const Duration(seconds: 10);
    _log.info('Connecting to $ip:$port/DC$dcId...');

    _socket = await Socket.connect(ip, port, timeout: timeout);
    _codec = createCodec();
    _connected = true;

    final tag = _codec.tag;
    if (tag != null) {
      _socket!.add(tag);
      await _socket!.flush();
    }

    _socketSub = _socket!.listen(
      (data) => _reader.addData(data),
      onError: (error) {
        _log.warning('Socket error: $error');
        _connected = false;
      },
      onDone: () {
        _log.fine('Socket closed by remote');
        _connected = false;
        _reader.close();
      },
    );

    _log.info('Connected to $this');
  }

  /// Whether the underlying socket is currently connected.
  bool get isConnected => _connected;

  /// Sends a TL payload [data] through the connection, encoding it
  /// with the transport codec first.
  ///
  /// Throws [ConnectionException] if not connected.
  Future<void> send(Uint8List data) async {
    if (!_connected || _socket == null) {
      throw const ConnectionException('Not connected');
    }
    _socket!.add(_codec.encodePacket(data));
    await _socket!.flush();
  }

  /// Receives one complete TL payload from the connection, decoding it
  /// from the transport framing.
  ///
  /// Throws [ConnectionException] if not connected.
  Future<Uint8List> recv() async {
    if (!_connected) {
      throw const ConnectionException('Not connected');
    }
    return await _codec.readPacket(_reader);
  }

  /// Closes the connection and releases all resources.
  Future<void> disconnect() async {
    if (!_connected) return;
    _connected = false;
    _log.info('Disconnecting from $this');

    await _socketSub?.cancel();
    _socketSub = null;
    _reader.close();

    try {
      _socket?.destroy();
    } catch (_) {}
    _socket = null;
  }

  @override
  String toString() =>
      '$ip:$port/${runtimeType.toString().replaceAll('Connection', '')}';
}
