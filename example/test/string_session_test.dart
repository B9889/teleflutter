import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:teleflutter/src/crypto/auth_key.dart';
import 'package:teleflutter/teleflutter.dart';

void main() {
  group('StringSession', () {
    test('round-trips an IPv4 session', () {
      final original = StringSession()
        ..setDc(2, '149.154.167.51', 443)
        ..authKey = AuthKey(Uint8List.fromList(List<int>.generate(256, (i) => i + 1)));

      final encoded = original.encode();
      final restored = StringSession(encoded);

      expect(restored.dcId, 2);
      expect(restored.serverAddress, '149.154.167.51');
      expect(restored.port, 443);
      expect(restored.authKey?.key, original.authKey?.key);
      expect(restored.encode(), encoded);
    });

    test('rejects malformed or unsupported session strings', () {
      expect(() => StringSession('not-a-session'), throwsArgumentError);
      expect(() => StringSession('1AAAA'), throwsArgumentError);
    });

    test('does not encode an empty session', () {
      expect(() => StringSession().encode(), throwsStateError);
    });
  });
}
