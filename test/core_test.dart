import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:teleflutter/teleflutter.dart';

void main() {
  group('TeleFlutterError hierarchy', () {
    test('TeleFlutterError has message', () {
      final err = TeleFlutterError('oops');
      expect(err.message, equals('oops'));
      expect(err.toString(), contains('oops'));
    });

    test('SecurityError extends TeleFlutterError', () {
      final err = SecurityError('bad key');
      expect(err, isA<TeleFlutterError>());
      expect(err.toString(), contains('SecurityError'));
    });

    test('InvalidBufferError returns code for 4-byte body', () {
      final body = [0xdc, 0xff, 0xff, 0xff]; // -36 LE
      final err = InvalidBufferError(body);
      expect(err.code, isNotNull);
    });

    test('InvalidBufferError code is null for wrong-length body', () {
      final err = InvalidBufferError([1, 2]);
      expect(err.code, isNull);
    });

    test('BadMessageError has code', () {
      final err = BadMessageError(16);
      expect(err.code, equals(16));
      expect(err.toString(), contains('msg_id too low'));
    });

    test('BadMessageError unknown code falls back gracefully', () {
      final err = BadMessageError(999);
      expect(err.toString(), contains('999'));
    });

    test('FloodWaitError exposes seconds', () {
      final err = FloodWaitError(30);
      expect(err.seconds, equals(30));
      expect(err, isA<RpcError>());
    });

    test('PhoneCodeInvalidError is an RpcError', () {
      final err = PhoneCodeInvalidError();
      expect(err, isA<RpcError>());
      expect(err.errorCode, equals(400));
    });

    test('PhoneMigrateError exposes dcId', () {
      final err = PhoneMigrateError(4);
      expect(err.dcId, equals(4));
    });
  });

  group('rpcMessageToError', () {
    test('FLOOD_WAIT_X parses seconds', () {
      final err = rpcMessageToError(420, 'FLOOD_WAIT_60');
      expect(err, isA<FloodWaitError>());
      expect((err as FloodWaitError).seconds, equals(60));
    });

    test('PHONE_MIGRATE_X parses dcId', () {
      final err = rpcMessageToError(303, 'PHONE_MIGRATE_2');
      expect(err, isA<PhoneMigrateError>());
      expect((err as PhoneMigrateError).dcId, equals(2));
    });

    test('USER_MIGRATE_X parses dcId', () {
      final err = rpcMessageToError(303, 'USER_MIGRATE_3');
      expect(err, isA<UserMigrateError>());
    });

    test('NETWORK_MIGRATE_X parses dcId', () {
      final err = rpcMessageToError(303, 'NETWORK_MIGRATE_1');
      expect(err, isA<NetworkMigrateError>());
    });

    test('FILE_MIGRATE_X parses dcId', () {
      final err = rpcMessageToError(303, 'FILE_MIGRATE_5');
      expect(err, isA<FileMigrateError>());
    });

    test('PHONE_CODE_INVALID becomes PhoneCodeInvalidError', () {
      final err = rpcMessageToError(400, 'PHONE_CODE_INVALID');
      expect(err, isA<PhoneCodeInvalidError>());
    });

    test('PASSWORD_HASH_INVALID becomes PasswordHashInvalidError', () {
      final err = rpcMessageToError(400, 'PASSWORD_HASH_INVALID');
      expect(err, isA<PasswordHashInvalidError>());
    });

    test('unknown error becomes generic RpcError', () {
      final err = rpcMessageToError(500, 'INTERNAL_SERVER_ERROR');
      expect(err, isA<RpcError>());
      expect(err.errorCode, equals(500));
      expect(err.errorMessage, equals('INTERNAL_SERVER_ERROR'));
    });
  });

  group('BinaryReader / BinaryWriter round-trips', () {
    test('int32 round-trip', () {
      final writer = BinaryWriter();
      writer.writeInt(42);
      writer.writeInt(-1);
      final reader = BinaryReader(writer.toBytes());
      expect(reader.readInt(), equals(42));
      expect(reader.readInt(), equals(-1));
    });

    test('int64 round-trip', () {
      final writer = BinaryWriter();
      writer.writeLong(123456789);
      final reader = BinaryReader(writer.toBytes());
      expect(reader.readLong(), equals(123456789));
    });

    test('tgWriteBytes / tgReadBytes round-trip (short)', () {
      final writer = BinaryWriter();
      final data = Uint8List.fromList([1, 2, 3, 4, 5]);
      writer.tgWriteBytes(data);
      final reader = BinaryReader(writer.toBytes());
      expect(reader.tgReadBytes(), equals(data));
    });

    test('tgWriteBytes / tgReadBytes round-trip (long, >253 bytes)', () {
      final writer = BinaryWriter();
      final data = Uint8List(300);
      for (var i = 0; i < 300; i++) {
        data[i] = i % 256;
      }
      writer.tgWriteBytes(data);
      final reader = BinaryReader(writer.toBytes());
      expect(reader.tgReadBytes(), equals(data));
    });

    test('tgWriteString / tgReadString round-trip', () {
      final writer = BinaryWriter();
      writer.tgWriteString('Hello, Telegram!');
      final reader = BinaryReader(writer.toBytes());
      expect(reader.tgReadString(), equals('Hello, Telegram!'));
    });

    test('tgReadBool true', () {
      final writer = BinaryWriter();
      writer.writeInt(0x997275b5, signed: false); // boolTrue
      final reader = BinaryReader(writer.toBytes());
      expect(reader.tgReadBool(), isTrue);
    });

    test('tgReadBool false', () {
      final writer = BinaryWriter();
      writer.writeInt(0xbc799737, signed: false); // boolFalse
      final reader = BinaryReader(writer.toBytes());
      expect(reader.tgReadBool(), isFalse);
    });

    test('seek and tellPosition work', () {
      final writer = BinaryWriter();
      writer.writeInt(10);
      writer.writeInt(20);
      final reader = BinaryReader(writer.toBytes());
      reader.readInt();
      expect(reader.tellPosition, equals(4));
      reader.seek(-4);
      expect(reader.readInt(), equals(10));
    });

    test('read(-1) reads to end', () {
      final data = Uint8List.fromList([1, 2, 3, 4, 5, 6]);
      final reader = BinaryReader(data);
      reader.readInt(); // consume 4 bytes
      final rest = reader.read(-1);
      expect(rest, equals(Uint8List.fromList([5, 6])));
    });
  });
}
