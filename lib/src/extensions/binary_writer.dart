import 'dart:typed_data';
import 'dart:convert';

class BinaryWriter {
  final BytesBuilder _buffer = BytesBuilder(copy: false);

  void writeByte(int value) {
    _buffer.addByte(value);
  }

  void writeInt(int value, {bool signed = true}) {
    final bd = ByteData(4);
    if (signed) {
      bd.setInt32(0, value, Endian.little);
    } else {
      bd.setUint32(0, value, Endian.little);
    }
    _buffer.add(bd.buffer.asUint8List());
  }

  void writeLong(int value, {bool signed = true}) {
    final bd = ByteData(8);
    if (signed) {
      bd.setInt64(0, value, Endian.little);
    } else {
      bd.setUint64(0, value, Endian.little);
    }
    _buffer.add(bd.buffer.asUint8List());
  }

  void writeFloat(double value) {
    final bd = ByteData(4);
    bd.setFloat32(0, value, Endian.little);
    _buffer.add(bd.buffer.asUint8List());
  }

  void writeDouble(double value) {
    final bd = ByteData(8);
    bd.setFloat64(0, value, Endian.little);
    _buffer.add(bd.buffer.asUint8List());
  }

  void writeLargeInt(BigInt value, int bits, {bool signed = false}) {
    final length = bits ~/ 8;
    final result = Uint8List(length);
    var v = signed && value < BigInt.zero
        ? (BigInt.one << (length * 8)) + value
        : value;
    for (var i = 0; i < length; i++) {
      result[i] = (v & BigInt.from(0xFF)).toInt();
      v >>= 8;
    }
    _buffer.add(result);
  }

  void write(Uint8List data) {
    _buffer.add(data);
  }

  void tgWriteBytes(Uint8List data) {
    if (data.length < 254) {
      final padding = (data.length + 1) % 4;
      _buffer.addByte(data.length);
      _buffer.add(data);
      if (padding > 0) {
        _buffer.add(Uint8List(4 - padding));
      }
    } else {
      final padding = data.length % 4;
      _buffer.addByte(254);
      _buffer.addByte(data.length & 0xFF);
      _buffer.addByte((data.length >> 8) & 0xFF);
      _buffer.addByte((data.length >> 16) & 0xFF);
      _buffer.add(data);
      if (padding > 0) {
        _buffer.add(Uint8List(4 - padding));
      }
    }
  }

  void tgWriteString(String value) {
    tgWriteBytes(Uint8List.fromList(utf8.encode(value)));
  }

  void tgWriteBool(bool value) {
    writeInt(value ? 0x997275b5 : 0xbc799737, signed: false);
  }

  void tgWriteDate(DateTime? dt) {
    if (dt == null) {
      writeInt(0);
    } else {
      writeInt(dt.millisecondsSinceEpoch ~/ 1000);
    }
  }

  Uint8List toBytes() => _buffer.toBytes();
  int get length => _buffer.length;
  void clear() => _buffer.clear();
}
