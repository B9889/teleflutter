import 'dart:typed_data';

/// Base class for all TeleFlutter exceptions.
class TeleFlutterError implements Exception {
  final String message;
  TeleFlutterError(this.message);
  @override
  String toString() => 'TeleFlutterError: $message';
}

/// Thrown when a cryptographic or authentication security check fails.
class SecurityError extends TeleFlutterError {
  SecurityError(super.message);
  @override
  String toString() => 'SecurityError: $message';
}

/// Thrown when the server sends a response with an invalid or unexpected buffer.
class InvalidBufferError extends TeleFlutterError {
  final List<int>? body;
  InvalidBufferError(this.body) : super('Invalid buffer received');

  int? get code {
    if (body != null && body!.length == 4) {
      return ByteData.sublistView(
        Uint8List.fromList(body!),
      ).getInt32(0, Endian.little);
    }
    return null;
  }

  @override
  String toString() {
    final c = code;
    if (c != null) return 'InvalidBufferError: code $c';
    return 'InvalidBufferError: $body';
  }
}

/// Thrown when a packet's CRC32 checksum does not match the expected value.
class InvalidChecksumError extends TeleFlutterError {
  final int checksum;
  final int validChecksum;
  InvalidChecksumError(this.checksum, this.validChecksum)
    : super('Invalid checksum ($checksum vs $validChecksum)');
}

/// Thrown when a TL constructor ID has no registered deserialization handler.
class TypeNotFoundError extends TeleFlutterError {
  final int constructorId;
  final List<int> remaining;
  TypeNotFoundError(this.constructorId, this.remaining)
    : super(
        'Could not find type with constructor ID ${constructorId.toRadixString(16)}',
      );
}

/// Thrown when the server does not recognize the current authorization key.
class AuthKeyNotFound extends TeleFlutterError {
  AuthKeyNotFound()
    : super('The server claims it does not know about the authorization key');
}

/// Thrown when the server reports a bad message error with a specific error code.
class BadMessageError extends TeleFlutterError {
  final int code;
  static const Map<int, String> errorMessages = {
    16: 'msg_id too low',
    17: 'msg_id too high',
    18: 'Incorrect two lower order msg_id bits',
    19: 'Container msg_id is the same as msg_id of a previously received message',
    20: 'Message too old',
    32: 'msg_seqno too low',
    33: 'msg_seqno too high',
    34: 'An even msg_seqno expected, but odd received',
    35: 'Odd msg_seqno expected, but even received',
    48: 'Incorrect server salt',
    64: 'Invalid container',
  };

  BadMessageError(this.code)
    : super(errorMessages[code] ?? 'Unknown error code $code');
}

/// Thrown when the Telegram server returns an RPC error response.
class RpcError extends TeleFlutterError {
  final int errorCode;
  final String errorMessage;
  final int? requestId;

  RpcError(this.errorCode, this.errorMessage, {this.requestId})
    : super('RPCError $errorCode: $errorMessage');
}

/// Thrown when the server imposes a flood wait (rate limit) of [seconds] seconds.
class FloodWaitError extends RpcError {
  final int seconds;
  FloodWaitError(this.seconds) : super(420, 'FLOOD_WAIT_$seconds');
}

/// Thrown when the provided phone verification code is incorrect.
class PhoneCodeInvalidError extends RpcError {
  PhoneCodeInvalidError() : super(400, 'PHONE_CODE_INVALID');
}

/// Thrown when the provided 2FA password hash is invalid.
class PasswordHashInvalidError extends RpcError {
  PasswordHashInvalidError() : super(400, 'PASSWORD_HASH_INVALID');
}

/// Thrown when the phone number belongs to a different DC ([dcId]).
class PhoneMigrateError extends RpcError {
  final int dcId;
  PhoneMigrateError(this.dcId) : super(303, 'PHONE_MIGRATE_$dcId');
}

/// Thrown when the user account is located on a different DC ([dcId]).
class UserMigrateError extends RpcError {
  final int dcId;
  UserMigrateError(this.dcId) : super(303, 'USER_MIGRATE_$dcId');
}

/// Thrown when the network requires migration to a different DC ([dcId]).
class NetworkMigrateError extends RpcError {
  final int dcId;
  NetworkMigrateError(this.dcId) : super(303, 'NETWORK_MIGRATE_$dcId');
}

/// Thrown when the file is stored on a different DC ([dcId]).
class FileMigrateError extends RpcError {
  final int dcId;
  FileMigrateError(this.dcId) : super(303, 'FILE_MIGRATE_$dcId');
}

/// Converts an RPC error code and message into the appropriate [RpcError] subclass.
RpcError rpcMessageToError(
  int errorCode,
  String errorMessage, {
  int? requestId,
}) {
  // Parse FLOOD_WAIT_X
  if (errorMessage.startsWith('FLOOD_WAIT_')) {
    final seconds =
        int.tryParse(errorMessage.substring('FLOOD_WAIT_'.length)) ?? 0;
    return FloodWaitError(seconds);
  }

  // Parse migration errors
  final migrateMatch = RegExp(r'(\w+)_MIGRATE_(\d+)').firstMatch(errorMessage);
  if (migrateMatch != null) {
    final dcId = int.parse(migrateMatch.group(2)!);
    switch (migrateMatch.group(1)) {
      case 'PHONE':
        return PhoneMigrateError(dcId);
      case 'USER':
        return UserMigrateError(dcId);
      case 'NETWORK':
        return NetworkMigrateError(dcId);
      case 'FILE':
        return FileMigrateError(dcId);
    }
  }

  if (errorMessage == 'PHONE_CODE_INVALID') return PhoneCodeInvalidError();
  if (errorMessage == 'PASSWORD_HASH_INVALID') {
    return PasswordHashInvalidError();
  }

  return RpcError(errorCode, errorMessage, requestId: requestId);
}
