// Base connection class and packet codec for Telegram MTProto transport.
//
// This is a Dart port of Telethon's Connection base class.
// Provides a buffered reader abstraction over raw TCP sockets and
// defines the [PacketCodec] interface for different transport modes.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';

/// Abstraction for encoding and decoding MTProto transport packets.
///
/// Different transport modes (Full, Abridged, Intermediate) implement
/// this interface to define how raw TL payloads are framed on the wire.
abstract class PacketCodec {
  /// Optional tag bytes sent immediately after connecting.
  ///
  /// Some transports (e.g. Abridged, Intermediate) require a magic byte
  /// sequence to be sent before any packets.
  Uint8List? get tag;

  /// Wraps [data] into a transport-level packet.
  Uint8List encodePacket(Uint8List data);

  /// Reads and decodes one complete packet from the [reader] buffer.
  Future<Uint8List> readPacket(BufferedReader reader);
}

/// A buffered byte reader that accumulates data from a socket stream
/// and allows reading exact byte counts asynchronously.
class BufferedReader {
  final List<int> _buffer = [];
  final StreamController<void> _notifier = StreamController<void>.broadcast();
  bool _closed = false;

  /// Appends incoming socket [data] to the internal buffer and notifies
  /// any pending [readExactly] calls.
  void addData(List<int> data) {
    _buffer.addAll(data);
    if (!_notifier.isClosed) {
      _notifier.add(null);
    }
  }

  /// Marks the reader as closed, preventing further reads.
  void close() {
    _closed = true;
    if (!_notifier.isClosed) {
      _notifier.add(null);
      _notifier.close();
    }
  }

  /// Whether this reader has been closed.
  bool get isClosed => _closed;

  /// Reads exactly [count] bytes from the buffer, waiting for more data
  /// to arrive if the buffer does not yet contain enough.
  ///
  /// Throws [SocketException] if the connection is closed before
  /// enough bytes are available.
  Future<Uint8List> readExactly(int count) async {
    while (_buffer.length < count) {
      if (_closed) {
        throw const SocketException('Connection closed while reading');
      }
      try {
        await _notifier.stream.first;
      } catch (_) {
        if (_buffer.length < count) {
          throw const SocketException('Connection closed while reading');
        }
      }
    }
    final result = Uint8List.fromList(_buffer.sublist(0, count));
    _buffer.removeRange(0, count);
    return result;
  }
}

/// Base class for all MTProto transport connections.
///
/// Subclasses must implement [createCodec] to provide the appropriate
/// [PacketCodec] for their transport mode.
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
  /// Throws [SocketException] if not connected.
  Future<void> send(Uint8List data) async {
    if (!_connected || _socket == null) {
      throw const SocketException('Not connected');
    }
    _socket!.add(_codec.encodePacket(data));
    await _socket!.flush();
  }

  /// Receives one complete TL payload from the connection, decoding it
  /// from the transport framing.
  ///
  /// Throws [SocketException] if not connected.
  Future<Uint8List> recv() async {
    if (!_connected) {
      throw const SocketException('Not connected');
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
