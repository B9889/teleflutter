// RSA encryption utilities for Telegram's MTProto authentication.
//
// This is a Dart port of Telethon's RSA module. It holds the server's
// public keys and provides encryption in the format Telegram expects.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

/// A single Telegram server RSA public key with its fingerprint.
class _ServerKey {
  final RSAPublicKey key;
  final bool old;

  _ServerKey(this.key, this.old);
}

/// Provides RSA encryption using Telegram's server public keys.
///
/// Server keys are stored by fingerprint. The fingerprint is computed as
/// the last 8 bytes of SHA-1(serialize_bytes(n) + serialize_bytes(e)),
/// interpreted as a little-endian signed 64-bit integer.
class RSA {
  static final Map<int, _ServerKey> _serverKeys = {};
  static bool _initialized = false;

  /// Ensures all server keys are loaded.
  static void _ensureInitialized() {
    if (_initialized) return;
    _initialized = true;

    // Current keys
    for (final pem in _currentKeyPems) {
      _addKey(pem, old: false);
    }
    // Old keys
    for (final pem in _oldKeyPems) {
      _addKey(pem, old: true);
    }
  }

  /// Parses a PKCS#1 RSA public key PEM and adds it to the key store.
  static void _addKey(String pem, {required bool old}) {
    final key = _parsePkcs1PublicKey(pem);
    final fingerprint = _computeFingerprint(key);
    _serverKeys[fingerprint] = _ServerKey(key, old);
  }

  /// Returns the variable-length big-endian byte representation of [value].
  static Uint8List _getByteArray(BigInt value) {
    final byteLength = (value.bitLength + 8 - 1) ~/ 8;
    final result = Uint8List(byteLength);
    var v = value;
    for (var i = byteLength - 1; i >= 0; i--) {
      result[i] = (v & BigInt.from(0xFF)).toInt();
      v >>= 8;
    }
    return result;
  }

  /// Serializes bytes in the TL format: length prefix + data + padding.
  ///
  /// If length < 254: 1-byte length prefix, then data, padded to 4-byte boundary.
  /// If length >= 254: 0xFE + 3-byte little-endian length, then data, padded to 4-byte boundary.
  static Uint8List _serializeBytes(Uint8List data) {
    final builder = BytesBuilder();
    if (data.length < 254) {
      builder.addByte(data.length);
    } else {
      builder.addByte(0xFE);
      builder.addByte(data.length & 0xFF);
      builder.addByte((data.length >> 8) & 0xFF);
      builder.addByte((data.length >> 16) & 0xFF);
    }
    builder.add(data);
    // Pad to 4-byte alignment
    final totalLength = builder.length;
    final padding = (4 - (totalLength % 4)) % 4;
    for (var i = 0; i < padding; i++) {
      builder.addByte(0);
    }
    return builder.toBytes();
  }

  /// Computes the Telegram fingerprint for an RSA public key.
  ///
  /// fingerprint = last 8 bytes of SHA-1(serialize_bytes(n) + serialize_bytes(e))
  /// as a signed little-endian 64-bit integer.
  static int _computeFingerprint(RSAPublicKey key) {
    final nBytes = _serializeBytes(_getByteArray(key.modulus!));
    final eBytes = _serializeBytes(_getByteArray(key.publicExponent!));
    final combined = Uint8List(nBytes.length + eBytes.length);
    combined.setAll(0, nBytes);
    combined.setAll(nBytes.length, eBytes);
    final hash = sha1.convert(combined).bytes;
    // Last 8 bytes as signed little-endian int64
    final data = ByteData.sublistView(Uint8List.fromList(hash.sublist(12, 20)));
    return data.getInt64(0, Endian.little);
  }

  /// Encrypts [data] with the server key matching [fingerprint].
  ///
  /// The encryption format is: SHA-1(data) + data + random_padding (256 bytes total).
  /// Then RSA raw encryption (modular exponentiation) is applied.
  ///
  /// If [useOld] is false (default), old keys will not be used.
  /// Returns null if no matching key is found.
  static Uint8List? encrypt(
    int fingerprint,
    Uint8List data, {
    bool useOld = false,
  }) {
    _ensureInitialized();

    final serverKey = _serverKeys[fingerprint];
    if (serverKey == null) return null;
    if (serverKey.old && !useOld) return null;

    final key = serverKey.key;
    final random = Random.secure();

    // sha1(data) + data + random_padding = 256 bytes total
    // sha1 digest is always 20 bytes, so padding = 256 - 20 - data.length = 236 - data.length
    // But Telethon uses 255 - len(data) random bytes (total 20 + data + (235-data) = 255???)
    // Actually: 20 + data.length + (235 - data.length) = 255, padded to 256 with the to_bytes call
    // Let's match Telethon: sha1(data) is 20 bytes, then data, then 235-len(data) random bytes = 255 total
    // Then encrypted to 256 bytes block
    final dataHash = sha1.convert(data).bytes;
    final toEncrypt = Uint8List(255);
    toEncrypt.setAll(0, dataHash);
    toEncrypt.setAll(20, data);
    for (var i = 20 + data.length; i < 255; i++) {
      toEncrypt[i] = random.nextInt(256);
    }

    // Convert to BigInt (big-endian)
    var payload = BigInt.zero;
    for (var i = 0; i < toEncrypt.length; i++) {
      payload = (payload << 8) | BigInt.from(toEncrypt[i]);
    }

    // RSA raw encrypt: payload^e mod n
    final encrypted = payload.modPow(key.publicExponent!, key.modulus!);

    // Convert back to 256 bytes (big-endian)
    final block = Uint8List(256);
    var enc = encrypted;
    for (var i = 255; i >= 0; i--) {
      block[i] = (enc & BigInt.from(0xFF)).toInt();
      enc >>= 8;
    }
    return block;
  }

  /// Returns a list of all known fingerprints.
  static List<int> get fingerprints {
    _ensureInitialized();
    return _serverKeys.keys.toList();
  }

  /// Parses a PKCS#1 PEM-encoded RSA public key.
  ///
  /// PKCS#1 format (RSAPublicKey):
  /// ```
  /// RSAPublicKey ::= SEQUENCE {
  ///   modulus           INTEGER,
  ///   publicExponent    INTEGER
  /// }
  /// ```
  static RSAPublicKey _parsePkcs1PublicKey(String pem) {
    // Strip PEM headers and decode base64
    final lines = pem
        .split('\n')
        .where((line) => !line.startsWith('-----') && line.trim().isNotEmpty)
        .join('');
    final bytes = _base64Decode(lines);

    // Parse ASN.1 DER
    var offset = 0;

    // SEQUENCE
    if (bytes[offset] != 0x30) {
      throw FormatException(
        'Expected SEQUENCE tag (0x30), got 0x${bytes[offset].toRadixString(16)}',
      );
    }
    offset++;
    final seqLength = _readDerLength(bytes, offset);
    offset = seqLength.nextOffset;

    // First INTEGER (modulus)
    if (bytes[offset] != 0x02) {
      throw FormatException(
        'Expected INTEGER tag (0x02), got 0x${bytes[offset].toRadixString(16)}',
      );
    }
    offset++;
    final nLength = _readDerLength(bytes, offset);
    offset = nLength.nextOffset;
    final nBytes = bytes.sublist(offset, offset + nLength.length);
    offset += nLength.length;
    final n = _bytesToBigInt(nBytes);

    // Second INTEGER (exponent)
    if (bytes[offset] != 0x02) {
      throw FormatException(
        'Expected INTEGER tag (0x02), got 0x${bytes[offset].toRadixString(16)}',
      );
    }
    offset++;
    final eLength = _readDerLength(bytes, offset);
    offset = eLength.nextOffset;
    final eBytes = bytes.sublist(offset, offset + eLength.length);
    final e = _bytesToBigInt(eBytes);

    return RSAPublicKey(n, e);
  }

  /// Reads a DER length field starting at [offset] in [bytes].
  static ({int length, int nextOffset}) _readDerLength(
    Uint8List bytes,
    int offset,
  ) {
    if (bytes[offset] < 0x80) {
      return (length: bytes[offset], nextOffset: offset + 1);
    }
    final numBytes = bytes[offset] & 0x7F;
    var length = 0;
    for (var i = 0; i < numBytes; i++) {
      length = (length << 8) | bytes[offset + 1 + i];
    }
    return (length: length, nextOffset: offset + 1 + numBytes);
  }

  /// Converts big-endian bytes to a [BigInt] (unsigned).
  static BigInt _bytesToBigInt(Uint8List bytes) {
    var result = BigInt.zero;
    for (var i = 0; i < bytes.length; i++) {
      result = (result << 8) | BigInt.from(bytes[i]);
    }
    return result;
  }

  /// Decodes a base64 string to bytes.
  static Uint8List _base64Decode(String input) {
    // Use Dart's built-in base64 decoder
    return base64.decode(input);
  }

  // ---- Server public keys ----
  // From https://github.com/nicegram/Telegram-iOS/blob/main/submodules/MtProtoKit/PublicHeaders/MtProtoKit/MTDatacenterAuthInfo.h
  // and Telethon source

  static const _currentKeyPems = [
    '''-----BEGIN RSA PUBLIC KEY-----
MIIBCgKCAQEAruw2yP/BCcsJliRoW5eBVBVle9dtjJw+OYED160Wybum9SXtBBLX
riwt4rROd9csv0t0OHCaTmRqBcQ0J8fxhN6/cpR1GWgOZRUAiQxoMnlt0R93LCX/
j1dnVa/gVbCjdSxpbrfY2g2L4frzjJvdl84Kd9ORYjDEAyFnEA7dD556OptgLQQ2
e2iVNq8NZLYTzLp5YpOdO1doK+ttrltggTCy5SrKeLoCPPbOgGsdxJxyz5KKcZnS
Lj16yE5HvJQn0CNpRdENvRUXe6tBP78O39oJ8BTHp9oIjd6XWXAsp2CvK45Ol8wF
XGF710w9lwCGNbmNxNYhtIkdqfsEcwR5JwIDAQAB
-----END RSA PUBLIC KEY-----''',
    '''-----BEGIN RSA PUBLIC KEY-----
MIIBCgKCAQEAvfLHfYH2r9R70w8prHblWt/nDkh+XkgpflqQVcnAfSuTtO05lNPs
pQmL8Y2XjVT4t8cT6xAkdgfmmvnvRPOOKPi0OfJXoRVylFzAQG/j83u5K3kRLbae
7fLccVhKZhY46lvsueI1hQdLgNV9n1cQ3TDS2pQOCtovG4eDl9wacrXOJTG2990V
jgnIKNA0UMoP+KF03qzryqIt3oTvZq03DyWdGK+AZjgBLaDKSnC6qD2cFY81UryR
WOab8zKkWAnhw2kFpcqhI0jdV5QaSCExvnsjVaX0Y1N0870931/5Jb9ICe4nweZ9
kSDF/gip3kWLG0o8XQpChDfyvsqB9OLV/wIDAQAB
-----END RSA PUBLIC KEY-----''',
    '''-----BEGIN RSA PUBLIC KEY-----
MIIBCgKCAQEAs/ditzm+mPND6xkhzwFIz6J/968CtkcSE/7Z2qAJiXbmZ3UDJPGr
zqTDHkO30R8VeRM/Kz2f4nR05GIFiITl4bEjvpy7xqRDspJcCFIOcyXm8abVDhF+
th6knSU0yLtNKuQVP6voMrnt9MV1X92LGZQLgdHZbPQz0Z5qIpaKhdyA8DEvWWvS
Uwwc+yi1/gGaybwlzZwqXYoPOhwMebzKUk0xW14htcJrRrq+PXXQbRzTMynseCoP
Ioke0dtCodbA3qQxQovE16q9zz4Otv2k4j63cz53J+mhkVWAeWxVGI0lltJmWtEY
K6er8VqqWot3nqmWMXogrgRLggv/NbbooQIDAQAB
-----END RSA PUBLIC KEY-----''',
    '''-----BEGIN RSA PUBLIC KEY-----
MIIBCgKCAQEAvmpxVY7ld/8DAjz6F6q05shjg8/4p6047bn6/m8yPy1RBsvIyvuD
uGnP/RzPEhzXQ9UJ5Ynmh2XJZgHoE9xbnfxL5BXHplJhMtADXKM9bWB11PU1Eioc
3+AXBB8QiNFBn2XI5UkO5hPhbb9mJpjA9Uhw8EdfqJP8QetVsI/xrCEbwEXe0xvi
fRLJbY08/Gp66KpQvy7g8w7VB8wlgePexW3pT13Ap6vuC+mQuJPyiHvSxjEKHgqe
Pji9NP3tJUFQjcECqcm0yV7/2d0t/pbCm+ZH1sadZspQCEPPrtbkQBlvHb4OLiIW
PGHKSMeRFvp3IWcmdJqXahxLCUS1Eh6MAQIDAQAB
-----END RSA PUBLIC KEY-----''',
  ];

  static const _oldKeyPems = [
    '''-----BEGIN RSA PUBLIC KEY-----
MIIBCgKCAQEAwVACPi9w23mF3tBkdZz+zwrzKOaaQdr01vAbU4E1pvkfj4sqDsm6
lyDONS789sVoD/xCS9Y0hkkC3gtL1tSfTlgCMOOul9lcixlEKzwKENj1Yz/s7daS
an9tqw3bfUV/nqgbhGX81v/+7RFAEd+RwFnK7a+XYl9sluzHRyVVaTTveB2GazTw
Efzk2DWgkBluml8OREmvfraX3bkHZJTKX4EQSjBbbdJ2ZXIsRrYOXfaA+xayEGB+
8hdlLmAjbCVfaigxX0CDqWeR1yFL9kwd9P0NsZRPsmoqVwMbMu7mStFai6aIhc3n
Slv8kg9qv1m6XHVQY3PnEw+QQtqSIXklHwIDAQAB
-----END RSA PUBLIC KEY-----''',
    '''-----BEGIN RSA PUBLIC KEY-----
MIIBCgKCAQEAxq7aeLAqJR20tkQQMfRn+ocfrtMlJsQ2Uksfs7Xcoo77jAid0bRt
ksiVmT2HEIJUlRxfABoPBV8wY9zRTUMaMA654pUX41mhyVN+XoerGxFvrs9dF1Ru
vCHbI02dM2ppPvyytvvMoefRoL5BTcpAihFgm5xCaakgsJ/tH5oVl74CdhQw8J5L
xI/K++KJBUyZ26Uba1632cOiq05JBUW0Z2vWIOk4BLysk7+U9z+SxynKiZR3/xdi
XvFKk01R3BHV+GUKM2RYazpS/P8v7eyKhAbKxOdRcFpHLlVwfjyM1VlDQrEZxsMp
NTLYXb6Sce1Uov0YtNx5wEowlREH1WOTlwIDAQAB
-----END RSA PUBLIC KEY-----''',
    '''-----BEGIN RSA PUBLIC KEY-----
MIIBCgKCAQEAsQZnSWVZNfClk29RcDTJQ76n8zZaiTGuUsi8sUhW8AS4PSbPKDm+
DyJgdHDWdIF3HBzl7DHeFrILuqTs0vfS7Pa2NW8nUBwiaYQmPtwEa4n7bTmBVGsB
1700/tz8wQWOLUlL2nMv+BPlDhxq4kmJCyJfgrIrHlX8sGPcPA4Y6Rwo0MSqYn3s
g1Pu5gOKlaT9HKmE6wn5Sut6IiBjWozrRQ6n5h2RXNtO7O2qCDqjgB2vBxhV7B+z
hRbLbCmW0tYMDsvPpX5M8fsO05svN+lKtCAuz1leFns8piZpptpSCFn7bWxiA9/f
x5x17D7pfah3Sy2pA+NDXyzSlGcKdaUmwQIDAQAB
-----END RSA PUBLIC KEY-----''',
    '''-----BEGIN RSA PUBLIC KEY-----
MIIBCgKCAQEAwqjFW0pi4reKGbkc9pK83Eunwj/k0G8ZTioMMPbZmW99GivMibwa
xDM9RDWabEMyUtGoQC2ZcDeLWRK3W8jMP6dnEKAlvLkDLfC4fXYHzFO5KHEqF06i
qAqBdmI1iBGdQv/OQCBcbXIWCGDY2AsiqLhlGQfPOI7/vvKc188rTriocgUtoTUc
/n/sIUzkgwTqRyvWYynWARWzQg0I9olLBBC2q5RQJJlnYXZwyTL3y9tdb7zOHkks
WV9IMQmZmyZh/N7sMbGWQpt4NMchGpPGeJ2e5gHBjDnlIf2p1yZOYeUYrdbwcS0t
UiggS4UeE8TzIuXFQxw7fzEIlmhIaq3FnwIDAQAB
-----END RSA PUBLIC KEY-----''',
  ];
}
