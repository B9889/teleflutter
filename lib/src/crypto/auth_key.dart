// Represents an authorization key used to encrypt and decrypt
// messages sent to Telegram's data centers.
//
// This is a Dart port of Telethon's AuthKey class.
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../extensions/binary_reader.dart';

/// Holds the authorization key data and computes the auxiliary hash
/// and key ID from the SHA-1 digest of the key.
class AuthKey {
  Uint8List? _key;

  /// The auxiliary hash derived from the first 8 bytes of SHA-1(key).
  int? auxHash;

  /// The key ID derived from bytes 12..20 of SHA-1(key).
  int? keyId;

  /// Creates an [AuthKey] from the given [data] bytes.
  AuthKey(Uint8List? data) {
    key = data;
  }

  /// Returns the raw key bytes.
  Uint8List? get key => _key;

  /// Sets the raw key bytes and recomputes [auxHash] and [keyId].
  set key(Uint8List? value) {
    if (value == null || value.isEmpty) {
      _key = null;
      auxHash = null;
      keyId = null;
      return;
    }
    _key = value;
    final digest = sha1.convert(value).bytes;
    final reader = BinaryReader(Uint8List.fromList(digest));
    auxHash = reader.readLong(signed: false);
    reader.read(4);
    keyId = reader.readLong(signed: false);
  }

  /// Calculates the new nonce hash based on the current key attributes.
  ///
  /// [newNonce] is a 256-bit integer, [number] is the hash variant (1, 2, or 3).
  /// Returns a signed 128-bit integer as [BigInt].
  BigInt calcNewNonceHash(BigInt newNonce, int number) {
    // newNonce as 32 bytes little-endian signed
    final nonceBytes = _bigIntToBytes(newNonce, 32, signed: true);
    final writer = BytesBuilder();
    writer.add(nonceBytes);
    writer.addByte(number);
    // auxHash as 8 bytes little-endian unsigned
    writer.add(_int64ToBytes(auxHash!));
    final data = writer.toBytes();
    final hash = sha1.convert(data).bytes;
    // bytes 4..20 as little-endian signed 128-bit int
    return _bytesToBigInt(
      Uint8List.fromList(hash.sublist(4, 20)),
      signed: true,
    );
  }

  /// Whether this key contains valid data.
  bool get isValid => _key != null;

  /// Converts a [BigInt] to a little-endian byte array of the given [length].
  static Uint8List _bigIntToBytes(
    BigInt value,
    int length, {
    bool signed = false,
  }) {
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

  /// Converts a 64-bit integer to 8 little-endian bytes.
  static Uint8List _int64ToBytes(int value) {
    final data = ByteData(8);
    data.setUint64(0, value, Endian.little);
    return data.buffer.asUint8List();
  }

  /// Converts little-endian bytes to a [BigInt].
  static BigInt _bytesToBigInt(Uint8List bytes, {bool signed = false}) {
    var result = BigInt.zero;
    for (var i = bytes.length - 1; i >= 0; i--) {
      result = (result << 8) | BigInt.from(bytes[i]);
    }
    if (signed && bytes.isNotEmpty && (bytes.last & 0x80) != 0) {
      result -= BigInt.one << (bytes.length * 8);
    }
    return result;
  }

  @override
  bool operator ==(Object other) =>
      other is AuthKey && _listEquals(_key, other._key);

  @override
  int get hashCode => _key?.hashCode ?? 0;

  static bool _listEquals(Uint8List? a, Uint8List? b) {
    if (a == null && b == null) return true;
    if (a == null || b == null) return false;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
