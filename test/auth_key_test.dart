import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:teleflutter/src/crypto/auth_key.dart';

void main() {
  group('AuthKey', () {
    test('null key is not valid', () {
      final k = AuthKey(null);
      expect(k.isValid, isFalse);
    });

    test(
      'zero-filled key is valid (isValid checks for non-null, not content)',
      () {
        final k = AuthKey(Uint8List(256));
        expect(k.isValid, isTrue);
      },
    );

    test('non-zero key is valid', () {
      final bytes = Uint8List(256);
      bytes[0] = 1;
      final k = AuthKey(bytes);
      expect(k.isValid, isTrue);
    });

    test('keyId is computed from key', () {
      final bytes = Uint8List(256);
      bytes[0] = 42;
      final k = AuthKey(bytes);
      expect(k.keyId, isNotNull);
      expect(k.keyId, isA<int>());
    });

    test('same key bytes produce same keyId', () {
      final bytes = Uint8List(256);
      bytes[10] = 99;
      final k1 = AuthKey(bytes);
      final k2 = AuthKey(Uint8List.fromList(bytes));
      expect(k1.keyId, k2.keyId);
    });

    test('key can be replaced via setter', () {
      final k = AuthKey(null);
      expect(k.isValid, isFalse);
      final bytes = Uint8List(256);
      bytes[1] = 7;
      k.key = bytes;
      expect(k.isValid, isTrue);
    });
  });
}
