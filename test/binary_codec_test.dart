import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:teleflutter/src/extensions/binary_reader.dart';
import 'package:teleflutter/src/extensions/binary_writer.dart';

void main() {
  group('BinaryWriter / BinaryReader round-trips', () {
    test('writeInt / readInt (signed)', () {
      final w = BinaryWriter();
      w.writeInt(-1);
      final r = BinaryReader(w.toBytes());
      expect(r.readInt(), -1);
    });

    test('writeInt / readInt (unsigned)', () {
      final w = BinaryWriter();
      w.writeInt(0xDEADBEEF, signed: false);
      final r = BinaryReader(w.toBytes());
      expect(r.readInt(signed: false), 0xDEADBEEF);
    });

    test('writeLong / readLong', () {
      final w = BinaryWriter();
      w.writeLong(123456789012345);
      final r = BinaryReader(w.toBytes());
      expect(r.readLong(), 123456789012345);
    });

    test('writeLong / readLong negative', () {
      final w = BinaryWriter();
      w.writeLong(-42);
      final r = BinaryReader(w.toBytes());
      expect(r.readLong(), -42);
    });

    test('tgWriteBytes / tgReadBytes small (< 254 bytes)', () {
      final w = BinaryWriter();
      final data = Uint8List.fromList([1, 2, 3, 4, 5]);
      w.tgWriteBytes(data);
      final r = BinaryReader(w.toBytes());
      expect(r.tgReadBytes(), data);
    });

    test('tgWriteBytes / tgReadBytes large (>= 254 bytes)', () {
      final w = BinaryWriter();
      final data = Uint8List(300);
      for (var i = 0; i < 300; i++) {
        data[i] = i % 256;
      }
      w.tgWriteBytes(data);
      final r = BinaryReader(w.toBytes());
      expect(r.tgReadBytes(), data);
    });

    test('write / read raw bytes', () {
      final w = BinaryWriter();
      w.write(Uint8List.fromList([0xAA, 0xBB, 0xCC]));
      final r = BinaryReader(w.toBytes());
      expect(r.read(3), [0xAA, 0xBB, 0xCC]);
    });

    test('tgReadBool true', () {
      final w = BinaryWriter();
      w.writeInt(0x997275b5, signed: false);
      final r = BinaryReader(w.toBytes());
      expect(r.tgReadBool(), isTrue);
    });

    test('tgReadBool false', () {
      final w = BinaryWriter();
      w.writeInt(0xbc799737, signed: false);
      final r = BinaryReader(w.toBytes());
      expect(r.tgReadBool(), isFalse);
    });

    test('tgReadString round-trip', () {
      final w = BinaryWriter();
      w.tgWriteString('hello, телефлаттер!');
      final r = BinaryReader(w.toBytes());
      expect(r.tgReadString(), 'hello, телефлаттер!');
    });

    test('seek and position', () {
      final w = BinaryWriter();
      w.writeInt(10);
      w.writeInt(20);
      final r = BinaryReader(w.toBytes());
      r.readInt();
      expect(r.tellPosition, 4);
      r.seek(-4);
      expect(r.readInt(), 10);
    });

    test('setPosition', () {
      final w = BinaryWriter();
      w.writeInt(11);
      w.writeInt(22);
      final r = BinaryReader(w.toBytes());
      r.readInt();
      r.setPosition(0);
      expect(r.readInt(), 11);
    });

    test('read past end throws BufferError', () {
      final r = BinaryReader(Uint8List(2));
      expect(() => r.read(10), throwsA(isA<BufferError>()));
    });

    test('writeLargeInt / readLargeInt BigInt', () {
      final w = BinaryWriter();
      final big = BigInt.parse('123456789012345678901234567890');
      w.writeLargeInt(big, 128, signed: false);
      final r = BinaryReader(w.toBytes());
      expect(r.readLargeInt(128, signed: false), big);
    });
  });
}
