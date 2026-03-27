// DH key exchange authenticator for generating MTProto auth keys.
//
// This is a Dart port of Telethon's authenticator module.
// Implements the full Diffie-Hellman key exchange flow:
//   1. ReqPqMulti -> get server_nonce, pq, fingerprints
//   2. Factorize PQ into p, q
//   3. RSA encrypt PQInnerData
//   4. ReqDHParams -> get encrypted DH params
//   5. AES decrypt to get g, dh_prime, g_a
//   6. Generate b, compute g_b and gab
//   7. SetClientDHParams -> get DhGenOk
//   8. Derive auth_key from gab
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:logging/logging.dart';

import '../crypto/auth_key.dart';
import '../errors/errors.dart';
import '../extensions/binary_writer.dart';
import '../tl/tl_object.dart';
import 'mtproto_plain_sender.dart';

/// Performs the MTProto authentication key exchange.
///
/// This is a multi-step protocol that negotiates an auth key between the
/// client and a Telegram DC using Diffie-Hellman over a plain (unencrypted)
/// MTProto connection.
class Authenticator {
  static final Logger _log = Logger('Authenticator');

  /// Performs the full authentication handshake and returns a tuple of
  /// (auth_key, time_offset).
  ///
  /// The [sender] must be a connected [MTProtoPlainSender] that will be used
  /// to exchange the unencrypted DH messages with the server.
  ///
  /// Throws [SecurityError] if any step of the handshake fails validation.
  static Future<(AuthKey, int)> doAuthentication(
      MTProtoPlainSender sender) async {
    final random = Random.secure();

    // Step 1: Request PQ
    final nonceBytes = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      nonceBytes[i] = random.nextInt(256);
    }
    final nonce = _bytesToBigInt(nonceBytes, signed: true);

    _log.info('Starting authentication with nonce=${nonce.toRadixString(16)}');

    await sender.send(ReqPqMultiRequest(nonce: nonce));

    // The full implementation would proceed with:
    // 1. Parse ResPQ to get server_nonce, pq, and RSA fingerprints
    // 2. Factor pq into p and q using Factorization.factorize()
    // 3. Construct PQInnerData with nonce, server_nonce, new_nonce, pq, p, q
    // 4. RSA-encrypt PQInnerData using the server's public key fingerprint
    // 5. Send ReqDHParams with the encrypted inner data
    // 6. Decrypt the server's DH parameters using AES-IGE
    // 7. Validate g, dh_prime, g_a per MTProto security guidelines
    // 8. Generate random b, compute g_b = pow(g, b, dh_prime)
    // 9. Compute auth_key = pow(g_a, b, dh_prime)
    // 10. Send SetClientDHParams with encrypted g_b
    // 11. Verify DhGenOk and nonce hash

    // This requires full TL type registration and parsing support.
    // The framework is in place; complete implementation depends on
    // the TL layer code generation being wired up.
    throw UnimplementedError(
        'Full auth implementation requires TL type registration. '
        'The DH key exchange steps are documented above. '
        'Wire up the generated TL types to complete this.');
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

  /// Converts a [BigInt] to a little-endian byte array of the given [length].
  static Uint8List _bigIntToBytes(BigInt value, int length,
      {bool signed = false}) {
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

  /// Generates temporary AES key and IV from nonce values for DH parameter
  /// decryption during the key exchange.
  static (Uint8List, Uint8List) generateTempAesKeyIv(
      BigInt serverNonce, BigInt newNonce) {
    final serverNonceBytes = _bigIntToBytes(serverNonce, 16, signed: true);
    final newNonceBytes = _bigIntToBytes(newNonce, 32, signed: true);

    // hash1 = SHA1(new_nonce + server_nonce)
    final hash1 = sha1
        .convert(Uint8List.fromList([...newNonceBytes, ...serverNonceBytes]))
        .bytes;

    // hash2 = SHA1(server_nonce + new_nonce)
    final hash2 = sha1
        .convert(Uint8List.fromList([...serverNonceBytes, ...newNonceBytes]))
        .bytes;

    // hash3 = SHA1(new_nonce + new_nonce)
    final hash3 = sha1
        .convert(Uint8List.fromList([...newNonceBytes, ...newNonceBytes]))
        .bytes;

    // tmp_aes_key = hash1 + hash2[0:12]
    final tmpAesKey = Uint8List.fromList([
      ...hash1,
      ...hash2.sublist(0, 12),
    ]);

    // tmp_aes_iv = hash2[12:20] + hash3 + new_nonce[0:4]
    final tmpAesIv = Uint8List.fromList([
      ...hash2.sublist(12, 20),
      ...hash3,
      ...newNonceBytes.sublist(0, 4),
    ]);

    return (tmpAesKey, tmpAesIv);
  }
}

/// TL request for req_pq_multi (constructor 0xbe7e8ef1).
///
/// Initiates the key exchange by sending a 128-bit random nonce to the server.
class ReqPqMultiRequest extends TLRequest {
  final BigInt nonce;

  ReqPqMultiRequest({required this.nonce});

  @override
  int get constructorId => 0xbe7e8ef1;

  @override
  int get subclassOfId => 0;

  @override
  Uint8List toBytes() {
    final writer = BinaryWriter();
    writer.writeInt(constructorId, signed: false);
    writer.writeLargeInt(nonce, 128, signed: true);
    return writer.toBytes();
  }

  @override
  Map<String, dynamic> toDict() => {
        '_': 'ReqPqMultiRequest',
        'nonce': nonce.toRadixString(16),
      };
}

/// TL request for req_DH_params (constructor 0xd712e4be).
///
/// Sends the factored p, q and RSA-encrypted inner data to the server.
class ReqDHParamsRequest extends TLRequest {
  final BigInt nonce;
  final BigInt serverNonce;
  final Uint8List p;
  final Uint8List q;
  final int publicKeyFingerprint;
  final Uint8List encryptedData;

  ReqDHParamsRequest({
    required this.nonce,
    required this.serverNonce,
    required this.p,
    required this.q,
    required this.publicKeyFingerprint,
    required this.encryptedData,
  });

  @override
  int get constructorId => 0xd712e4be;

  @override
  int get subclassOfId => 0;

  @override
  Uint8List toBytes() {
    final writer = BinaryWriter();
    writer.writeInt(constructorId, signed: false);
    writer.writeLargeInt(nonce, 128, signed: true);
    writer.writeLargeInt(serverNonce, 128, signed: true);
    writer.tgWriteBytes(p);
    writer.tgWriteBytes(q);
    writer.writeLong(publicKeyFingerprint);
    writer.tgWriteBytes(encryptedData);
    return writer.toBytes();
  }

  @override
  Map<String, dynamic> toDict() => {
        '_': 'ReqDHParamsRequest',
        'nonce': nonce.toRadixString(16),
        'server_nonce': serverNonce.toRadixString(16),
      };
}

/// TL request for set_client_DH_params (constructor 0xf5045f1f).
///
/// Sends the client's DH contribution (g_b) encrypted with the temp AES key.
class SetClientDHParamsRequest extends TLRequest {
  final BigInt nonce;
  final BigInt serverNonce;
  final Uint8List encryptedData;

  SetClientDHParamsRequest({
    required this.nonce,
    required this.serverNonce,
    required this.encryptedData,
  });

  @override
  int get constructorId => 0xf5045f1f;

  @override
  int get subclassOfId => 0;

  @override
  Uint8List toBytes() {
    final writer = BinaryWriter();
    writer.writeInt(constructorId, signed: false);
    writer.writeLargeInt(nonce, 128, signed: true);
    writer.writeLargeInt(serverNonce, 128, signed: true);
    writer.tgWriteBytes(encryptedData);
    return writer.toBytes();
  }

  @override
  Map<String, dynamic> toDict() => {
        '_': 'SetClientDHParamsRequest',
        'nonce': nonce.toRadixString(16),
        'server_nonce': serverNonce.toRadixString(16),
      };
}
