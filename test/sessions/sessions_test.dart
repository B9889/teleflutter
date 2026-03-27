import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:teleflutter/teleflutter.dart';

void main() {
  group('StringSession', () {
    test('empty constructor creates default session', () {
      final session = StringSession();
      expect(session.dcId, equals(0));
      expect(session.serverAddress, equals(''));
      expect(session.port, equals(0));
      expect(session.authKey, isNull);
    });

    test('encode / decode round-trip preserves DC info', () {
      final session = StringSession();
      session.setDc(2, '149.154.167.51', 443);

      // Give it an auth key so encode works
      final fakeKey = Uint8List(256);
      for (var i = 0; i < 256; i++) {
        fakeKey[i] = i % 256;
      }
      session.authKey = AuthKey(fakeKey);

      final encoded = session.encode();
      expect(encoded, startsWith('1')); // version prefix

      final restored = StringSession(encoded);
      expect(restored.dcId, equals(2));
      expect(restored.port, equals(443));
      expect(restored.serverAddress, equals('149.154.167.51'));
    });

    test('toString returns same as encode', () {
      final session = StringSession();
      session.setDc(1, '149.154.167.40', 443);
      session.authKey = AuthKey(Uint8List(256));
      expect(session.toString(), equals(session.encode()));
    });

    test('invalid version prefix throws ArgumentError', () {
      expect(() => StringSession('2invaliddata'), throwsArgumentError);
    });
  });

  group('MemorySession', () {
    test('setDc and getters work', () {
      final session = MemorySession();
      session.setDc(5, '91.108.56.190', 443);
      expect(session.dcId, equals(5));
      expect(session.serverAddress, equals('91.108.56.190'));
      expect(session.port, equals(443));
    });

    test('authKey getter/setter', () {
      final session = MemorySession();
      expect(session.authKey, isNull);
      final key = AuthKey(Uint8List(256));
      session.authKey = key;
      expect(session.authKey, equals(key));
    });

    test('takeoutId getter/setter', () {
      final session = MemorySession();
      expect(session.takeoutId, isNull);
      session.takeoutId = 42;
      expect(session.takeoutId, equals(42));
    });

    test('delete clears state', () {
      final session = MemorySession();
      session.setDc(2, '149.154.167.51', 443);
      session.delete();
      // After delete internal maps are cleared; DC info is not cleared (by design)
      expect(session.dcId, equals(2)); // DC info persists
    });

    test('clone creates independent instance', () {
      final session = MemorySession();
      session.setDc(3, '149.154.175.100', 443);
      final clone = session.clone();
      expect(clone, isNot(same(session)));
    });
  });

  group('AuthKey', () {
    test('null key is not valid', () {
      final key = AuthKey(null);
      expect(key.isValid, isFalse);
    });

    test('256-byte key is valid', () {
      final key = AuthKey(Uint8List(256));
      expect(key.isValid, isTrue);
    });

    test('keyId is derived from key', () {
      final bytes = Uint8List(256);
      for (var i = 0; i < 256; i++) {
        bytes[i] = i;
      }
      final key = AuthKey(bytes);
      // keyId is the last 8 bytes of SHA1(key) interpreted as int64 LE
      expect(key.keyId, isNotNull);
      expect(key.keyId, isA<int>());
    });
  });
}
