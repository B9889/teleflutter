import 'package:test/test.dart';
import 'package:teleflutter/src/sessions/string_session.dart';
import 'package:teleflutter/src/sessions/memory_session.dart';
import 'package:teleflutter/src/crypto/auth_key.dart';
import 'dart:typed_data';

void main() {
  group('MemorySession', () {
    test('default values', () {
      final s = MemorySession();
      expect(s.dcId, 0);
      expect(s.serverAddress, '');
      expect(s.port, 0);
      expect(s.authKey, isNull);
    });

    test('setDc stores values', () {
      final s = MemorySession();
      s.setDc(2, '149.154.167.51', 443);
      expect(s.dcId, 2);
      expect(s.serverAddress, '149.154.167.51');
      expect(s.port, 443);
    });

    test('authKey round-trip', () {
      final s = MemorySession();
      final key = AuthKey(Uint8List(256));
      s.authKey = key;
      expect(s.authKey, key);
    });

    test('takeoutId', () {
      final s = MemorySession();
      expect(s.takeoutId, isNull);
      s.takeoutId = 42;
      expect(s.takeoutId, 42);
    });

    test('update states', () {
      final s = MemorySession();
      final state = UpdateState(pts: 10, qts: 5, date: 1000, seq: 3);
      s.setUpdateState(123, state);
      final got = s.getUpdateState(123) as UpdateState;
      expect(got.pts, 10);
      expect(got.qts, 5);
    });

    test('getUpdateStates returns all', () {
      final s = MemorySession();
      s.setUpdateState(1, UpdateState(pts: 1));
      s.setUpdateState(2, UpdateState(pts: 2));
      expect(s.getUpdateStates().length, 2);
    });

    test('getInputEntity returns null for unknown key', () {
      final s = MemorySession();
      expect(s.getInputEntity(999), isNull);
      expect(s.getInputEntity('unknown'), isNull);
    });

    test('delete clears state', () {
      final s = MemorySession();
      s.setUpdateState(1, UpdateState(pts: 1));
      s.delete();
      expect(s.getUpdateStates(), isEmpty);
    });

    test('clone returns new MemorySession', () {
      final s = MemorySession();
      s.setDc(1, '10.0.0.1', 80);
      final c = s.clone();
      expect(c, isA<MemorySession>());
      // Clone is independent
      expect(c.dcId, 0);
    });

    test('save and close do not throw', () {
      final s = MemorySession();
      expect(() => s.save(), returnsNormally);
      expect(() => s.close(), returnsNormally);
    });
  });

  group('StringSession', () {
    test('empty constructor does not throw', () {
      expect(() => StringSession(), returnsNormally);
    });

    test('encode/decode round-trip', () {
      final s = StringSession();
      s.setDc(2, '149.154.167.51', 443);
      s.authKey = AuthKey(Uint8List(256));

      final encoded = s.encode();
      expect(encoded, startsWith('1'));

      final s2 = StringSession(encoded);
      expect(s2.dcId, 2);
      expect(s2.serverAddress, '149.154.167.51');
      expect(s2.port, 443);
    });

    test('toString returns same as encode', () {
      final s = StringSession();
      s.setDc(1, '149.154.175.52', 443);
      s.authKey = AuthKey(Uint8List(256));
      expect(s.toString(), s.encode());
    });

    test('invalid version prefix throws', () {
      expect(() => StringSession('0invaliddata'), throwsArgumentError);
    });

    test('string too short throws', () {
      // Version prefix "1" + short base64 that decodes to fewer than 259 bytes
      final short = '1AAAA';
      expect(() => StringSession(short), throwsArgumentError);
    });
  });
}
