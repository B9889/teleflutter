import 'dart:typed_data';
import 'dart:convert';
import '../tl/tl_object.dart';
import '../tl/core/core_objects.dart';
import '../errors/errors.dart';

class BinaryReader {
  final Uint8List stream;
  int position = 0;

  BinaryReader(this.stream);

  int readByte() {
    final value = stream[position];
    position += 1;
    return value;
  }

  int readInt({bool signed = true}) {
    final bd = ByteData.sublistView(stream, position, position + 4);
    position += 4;
    return signed
        ? bd.getInt32(0, Endian.little)
        : bd.getUint32(0, Endian.little);
  }

  int readLong({bool signed = true}) {
    final bd = ByteData.sublistView(stream, position, position + 8);
    position += 8;
    return signed
        ? bd.getInt64(0, Endian.little)
        : bd.getUint64(0, Endian.little);
  }

  double readFloat() {
    final bd = ByteData.sublistView(stream, position, position + 4);
    position += 4;
    return bd.getFloat32(0, Endian.little);
  }

  double readDouble() {
    final bd = ByteData.sublistView(stream, position, position + 8);
    position += 8;
    return bd.getFloat64(0, Endian.little);
  }

  BigInt readLargeInt(int bits, {bool signed = true}) {
    final bytes = read(bits ~/ 8);
    var result = BigInt.zero;
    for (var i = bytes.length - 1; i >= 0; i--) {
      result = (result << 8) | BigInt.from(bytes[i]);
    }
    if (signed && bytes.isNotEmpty && (bytes.last & 0x80) != 0) {
      result -= BigInt.one << (bytes.length * 8);
    }
    return result;
  }

  Uint8List read(int length) {
    if (length < 0) {
      final result = Uint8List.sublistView(stream, position);
      position = stream.length;
      return result;
    }
    if (position + length > stream.length) {
      throw BufferError(
        'No more data left to read (need $length, got ${stream.length - position})',
      );
    }
    final result = Uint8List.sublistView(stream, position, position + length);
    position += length;
    return result;
  }

  Uint8List get bytes => stream;

  // Telegram custom reading
  Uint8List tgReadBytes() {
    final firstByte = readByte();
    int length;
    int padding;
    if (firstByte == 254) {
      length = readByte() | (readByte() << 8) | (readByte() << 16);
      padding = length % 4;
    } else {
      length = firstByte;
      padding = (length + 1) % 4;
    }
    final data = read(length);
    if (padding > 0) {
      read(4 - padding);
    }
    return data;
  }

  String tgReadString() {
    return utf8.decode(tgReadBytes(), allowMalformed: true);
  }

  bool tgReadBool() {
    final value = readInt(signed: false);
    if (value == 0x997275b5) return true; // boolTrue
    if (value == 0xbc799737) return false; // boolFalse
    throw StateError('Invalid boolean code ${value.toRadixString(16)}');
  }

  DateTime tgReadDate() {
    final value = readInt();
    return DateTime.fromMillisecondsSinceEpoch(value * 1000, isUtc: true);
  }

  TLObject tgReadObject() {
    final constructorId = readInt(signed: false);

    // Check for built-in types
    if (constructorId == 0x997275b5) return BoolTrue(); // boolTrue
    if (constructorId == 0xbc799737) return BoolFalse(); // boolFalse
    if (constructorId == 0x1cb5c415) {
      // Vector
      final count = readInt();
      return TLVector([for (var i = 0; i < count; i++) tgReadObject()]);
    }

    // Check TL objects registry
    final clazz = TLObjectRegistry.get(constructorId);
    if (clazz != null) {
      return clazz(this);
    }

    // Check core objects
    final coreClazz = coreObjects[constructorId];
    if (coreClazz != null) {
      return coreClazz(this);
    }

    // Not found
    seek(-4);
    final pos = tellPosition;
    final remaining = read(-1);
    setPosition(pos);
    throw TypeNotFoundError(constructorId, remaining.toList());
  }

  List<TLObject> tgReadVector() {
    final constructorId = readInt(signed: false);
    if (constructorId != 0x1cb5c415) {
      throw StateError('Invalid constructor code, vector was expected');
    }
    final count = readInt();
    return [for (var i = 0; i < count; i++) tgReadObject()];
  }

  int get tellPosition => position;
  void setPosition(int pos) => position = pos;
  void seek(int offset) => position += offset;
  void close() {}
}

class BufferError implements Exception {
  final String message;
  BufferError(this.message);
  @override
  String toString() => 'BufferError: $message';
}
