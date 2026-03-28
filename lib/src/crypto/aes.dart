// AES IGE mode encryption/decryption for Telegram's MTProto protocol.
//
// This is a Dart port of Telethon's AES IGE implementation.
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Provides AES IGE (Infinite Garble Extension) mode encryption and decryption,
/// as required by Telegram's MTProto protocol.
class AES {
  /// Encrypts [plainText] using AES-256-IGE mode with the given [key] and [iv].
  ///
  /// - [key] must be 32 bytes.
  /// - [iv] must be 32 bytes (first 16 = iv1, last 16 = iv2).
  /// - [plainText] is automatically padded with random bytes to 16-byte boundary.
  ///
  /// Returns the encrypted ciphertext as [Uint8List].
  static Uint8List encryptIge(
    Uint8List plainText,
    Uint8List key,
    Uint8List iv,
  ) {
    assert(key.length == 32, 'Key must be 32 bytes');
    assert(iv.length == 32, 'IV must be 32 bytes');

    // Pad plaintext with random bytes to 16-byte boundary
    final padding = plainText.length % 16;
    Uint8List data;
    if (padding != 0) {
      final random = Random.secure();
      final padLength = 16 - padding;
      data = Uint8List(plainText.length + padLength);
      data.setAll(0, plainText);
      for (var i = plainText.length; i < data.length; i++) {
        data[i] = random.nextInt(256);
      }
    } else {
      data = Uint8List.fromList(plainText);
    }

    var iv1 = Uint8List.fromList(iv.sublist(0, 16));
    var iv2 = Uint8List.fromList(iv.sublist(16, 32));

    final aes = BlockCipher('AES/ECB');
    aes.init(true, KeyParameter(key));

    final cipherText = Uint8List(data.length);
    final blocksCount = data.length ~/ 16;

    for (var blockIndex = 0; blockIndex < blocksCount; blockIndex++) {
      final offset = blockIndex * 16;
      final plainBlock = data.sublist(offset, offset + 16);

      // plain_block XOR iv1 -> temp
      final temp = Uint8List(16);
      for (var i = 0; i < 16; i++) {
        temp[i] = plainBlock[i] ^ iv1[i];
      }

      // AES_ECB_encrypt(temp) -> encryptedBlock
      final encryptedBlock = Uint8List(16);
      aes.processBlock(temp, 0, encryptedBlock, 0);

      // encryptedBlock XOR iv2 -> resultBlock
      final resultBlock = Uint8List(16);
      for (var i = 0; i < 16; i++) {
        resultBlock[i] = encryptedBlock[i] ^ iv2[i];
      }

      cipherText.setAll(offset, resultBlock);

      // Update IVs
      iv1 = resultBlock;
      iv2 = Uint8List.fromList(plainBlock);
    }

    return cipherText;
  }

  /// Decrypts [cipherText] using AES-256-IGE mode with the given [key] and [iv].
  ///
  /// - [key] must be 32 bytes.
  /// - [iv] must be 32 bytes (first 16 = iv1, last 16 = iv2).
  /// - [cipherText] length must be a multiple of 16.
  ///
  /// Returns the decrypted plaintext as [Uint8List].
  static Uint8List decryptIge(
    Uint8List cipherText,
    Uint8List key,
    Uint8List iv,
  ) {
    assert(key.length == 32, 'Key must be 32 bytes');
    assert(iv.length == 32, 'IV must be 32 bytes');
    assert(
      cipherText.length % 16 == 0,
      'Ciphertext must be a multiple of 16 bytes',
    );

    var iv1 = Uint8List.fromList(iv.sublist(0, 16));
    var iv2 = Uint8List.fromList(iv.sublist(16, 32));

    final aes = BlockCipher('AES/ECB');
    aes.init(false, KeyParameter(key));

    final plainText = Uint8List(cipherText.length);
    final blocksCount = cipherText.length ~/ 16;

    for (var blockIndex = 0; blockIndex < blocksCount; blockIndex++) {
      final offset = blockIndex * 16;
      final cipherBlock = cipherText.sublist(offset, offset + 16);

      // cipher_block XOR iv2 -> temp
      final temp = Uint8List(16);
      for (var i = 0; i < 16; i++) {
        temp[i] = cipherBlock[i] ^ iv2[i];
      }

      // AES_ECB_decrypt(temp) -> decryptedBlock
      final decryptedBlock = Uint8List(16);
      aes.processBlock(temp, 0, decryptedBlock, 0);

      // decryptedBlock XOR iv1 -> resultBlock
      final resultBlock = Uint8List(16);
      for (var i = 0; i < 16; i++) {
        resultBlock[i] = decryptedBlock[i] ^ iv1[i];
      }

      plainText.setAll(offset, resultBlock);

      // Update IVs
      iv1 = Uint8List.fromList(cipherBlock);
      iv2 = resultBlock;
    }

    return plainText;
  }
}
