import 'dart:async';
import 'dart:typed_data';

/// Exception thrown when a network connection fails or is closed unexpectedly.
class ConnectionException implements Exception {
  /// A message describing the connection failure.
  final String message;

  /// Creates a [ConnectionException] with the given [message].
  const ConnectionException(this.message);

  @override
  String toString() => 'ConnectionException: $message';
}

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
  /// Throws [ConnectionException] if the connection is closed before
  /// enough bytes are available.
  Future<Uint8List> readExactly(int count) async {
    while (_buffer.length < count) {
      if (_closed) {
        throw const ConnectionException('Connection closed while reading');
      }
      try {
        await _notifier.stream.first;
      } catch (_) {
        if (_buffer.length < count) {
          throw const ConnectionException('Connection closed while reading');
        }
      }
    }
    final result = Uint8List.fromList(_buffer.sublist(0, count));
    _buffer.removeRange(0, count);
    return result;
  }
}
