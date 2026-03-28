import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

int generateRandomLong({bool signed = true}) {
  final random = Random.secure();
  final bytes = Uint8List(8);
  for (var i = 0; i < 8; i++) {
    bytes[i] = random.nextInt(256);
  }
  final bd = ByteData.sublistView(bytes);
  return signed
      ? bd.getInt64(0, Endian.little)
      : bd.getUint64(0, Endian.little);
}

(Uint8List, Uint8List) generateKeyDataFromNonce(
  BigInt serverNonce,
  BigInt newNonce,
) {
  final serverNonceBytes = _bigIntToBytes(serverNonce, 16, signed: true);
  final newNonceBytes = _bigIntToBytes(newNonce, 32, signed: true);

  final hash1 = sha1.convert([...newNonceBytes, ...serverNonceBytes]).bytes;
  final hash2 = sha1.convert([...serverNonceBytes, ...newNonceBytes]).bytes;
  final hash3 = sha1.convert([...newNonceBytes, ...newNonceBytes]).bytes;

  final key = Uint8List.fromList([...hash1, ...hash2.sublist(0, 12)]);
  final iv = Uint8List.fromList([
    ...hash2.sublist(12, 20),
    ...hash3,
    ...newNonceBytes.sublist(0, 4),
  ]);

  return (key, iv);
}

Uint8List _bigIntToBytes(BigInt value, int length, {bool signed = false}) {
  final result = Uint8List(length);
  var v = signed && value < BigInt.zero
      ? (BigInt.one << (length * 8)) + value
      : value;
  for (var i = 0; i < length; i++) {
    result[i] = (v & BigInt.from(0xFF)).toInt();
    v >>= 8;
  }
  return result;
}

Uint8List getByteArray(BigInt integer) {
  // Big-endian representation
  final bitLength = integer.bitLength;
  final byteLength = (bitLength + 7) ~/ 8;
  final result = Uint8List(byteLength);
  var v = integer;
  for (var i = byteLength - 1; i >= 0; i--) {
    result[i] = (v & BigInt.from(0xFF)).toInt();
    v >>= 8;
  }
  return result;
}

String addSurrogate(String text) {
  final buf = StringBuffer();
  for (final char in text.runes) {
    if (char >= 0x10000 && char <= 0x10FFFF) {
      final high = 0xD800 + ((char - 0x10000) >> 10);
      final low = 0xDC00 + ((char - 0x10000) & 0x3FF);
      buf.writeCharCode(high);
      buf.writeCharCode(low);
    } else {
      buf.writeCharCode(char);
    }
  }
  return buf.toString();
}

String delSurrogate(String text) {
  // Dart handles surrogates natively
  return text;
}

class TotalList<T> extends Iterable<T> {
  final List<T> _items;
  int total;

  TotalList([List<T>? items, this.total = 0]) : _items = items ?? [];

  @override
  Iterator<T> get iterator => _items.iterator;

  @override
  int get length => _items.length;

  T operator [](int index) => _items[index];
  void operator []=(int index, T value) => _items[index] = value;

  void add(T item) => _items.add(item);
  void addAll(Iterable<T> items) => _items.addAll(items);

  @override
  String toString() => '[${_items.join(', ')}, total=$total]';
}
