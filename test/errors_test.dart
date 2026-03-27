import 'package:test/test.dart';
import 'package:teleflutter/src/errors/errors.dart';

void main() {
  group('TeleFlutterError', () {
    test('message is stored', () {
      final e = TeleFlutterError('oops');
      expect(e.message, 'oops');
      expect(e.toString(), contains('oops'));
    });
  });

  group('SecurityError', () {
    test('toString prefix', () {
      final e = SecurityError('bad key');
      expect(e.toString(), startsWith('SecurityError'));
    });
  });

  group('InvalidBufferError', () {
    test('code from 4-byte body (little-endian int32)', () {
      final e = InvalidBufferError([0x01, 0x00, 0x00, 0x00]);
      expect(e.code, 1);
    });

    test('null body gives null code', () {
      final e = InvalidBufferError(null);
      expect(e.code, isNull);
    });

    test('wrong length body gives null code', () {
      final e = InvalidBufferError([1, 2]);
      expect(e.code, isNull);
    });
  });

  group('InvalidChecksumError', () {
    test('stores values', () {
      final e = InvalidChecksumError(100, 200);
      expect(e.checksum, 100);
      expect(e.validChecksum, 200);
    });
  });

  group('BadMessageError', () {
    test('known error code 16', () {
      final e = BadMessageError(16);
      expect(e.toString(), contains('msg_id too low'));
    });

    test('unknown error code', () {
      final e = BadMessageError(99);
      expect(e.toString(), contains('99'));
    });
  });

  group('RpcError', () {
    test('basic rpc error', () {
      final e = RpcError(400, 'BAD_REQUEST');
      expect(e.errorCode, 400);
      expect(e.errorMessage, 'BAD_REQUEST');
    });
  });

  group('FloodWaitError', () {
    test('stores seconds', () {
      final e = FloodWaitError(30);
      expect(e.seconds, 30);
      expect(e.errorCode, 420);
    });
  });

  group('rpcMessageToError', () {
    test('FLOOD_WAIT_X parsed', () {
      final e = rpcMessageToError(420, 'FLOOD_WAIT_60');
      expect(e, isA<FloodWaitError>());
      expect((e as FloodWaitError).seconds, 60);
    });

    test('PHONE_MIGRATE_X parsed', () {
      final e = rpcMessageToError(303, 'PHONE_MIGRATE_2');
      expect(e, isA<PhoneMigrateError>());
      expect((e as PhoneMigrateError).dcId, 2);
    });

    test('USER_MIGRATE_X parsed', () {
      final e = rpcMessageToError(303, 'USER_MIGRATE_4');
      expect(e, isA<UserMigrateError>());
      expect((e as UserMigrateError).dcId, 4);
    });

    test('NETWORK_MIGRATE_X parsed', () {
      final e = rpcMessageToError(303, 'NETWORK_MIGRATE_1');
      expect(e, isA<NetworkMigrateError>());
    });

    test('FILE_MIGRATE_X parsed', () {
      final e = rpcMessageToError(303, 'FILE_MIGRATE_3');
      expect(e, isA<FileMigrateError>());
    });

    test('PHONE_CODE_INVALID parsed', () {
      final e = rpcMessageToError(400, 'PHONE_CODE_INVALID');
      expect(e, isA<PhoneCodeInvalidError>());
    });

    test('PASSWORD_HASH_INVALID parsed', () {
      final e = rpcMessageToError(400, 'PASSWORD_HASH_INVALID');
      expect(e, isA<PasswordHashInvalidError>());
    });

    test('generic error fallback', () {
      final e = rpcMessageToError(400, 'SOME_UNKNOWN_ERROR');
      expect(e, isA<RpcError>());
      expect(e.errorMessage, 'SOME_UNKNOWN_ERROR');
    });
  });
}
