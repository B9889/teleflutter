import 'dart:typed_data';

class TeleFlutterError implements Exception {
  final String message;
  TeleFlutterError(this.message);
  @override
  String toString() => 'TeleFlutterError: $message';
}

class SecurityError extends TeleFlutterError {
  SecurityError(super.message);
  @override
  String toString() => 'SecurityError: $message';
}

class InvalidBufferError extends TeleFlutterError {
  final List<int>? body;
  InvalidBufferError(this.body) : super('Invalid buffer received');

  int? get code {
    if (body != null && body!.length == 4) {
      return ByteData.sublistView(Uint8List.fromList(body!))
          .getInt32(0, Endian.little);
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

class InvalidChecksumError extends TeleFlutterError {
  final int checksum;
  final int validChecksum;
  InvalidChecksumError(this.checksum, this.validChecksum)
      : super('Invalid checksum ($checksum vs $validChecksum)');
}

class TypeNotFoundError extends TeleFlutterError {
  final int constructorId;
  final List<int> remaining;
  TypeNotFoundError(this.constructorId, this.remaining)
      : super(
            'Could not find type with constructor ID ${constructorId.toRadixString(16)}');
}

class AuthKeyNotFound extends TeleFlutterError {
  AuthKeyNotFound()
      : super(
            'The server claims it does not know about the authorization key');
}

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

class RpcError extends TeleFlutterError {
  final int errorCode;
  final String errorMessage;
  final int? requestId;

  RpcError(this.errorCode, this.errorMessage, {this.requestId})
      : super('RPCError $errorCode: $errorMessage');
}

class FloodWaitError extends RpcError {
  final int seconds;
  FloodWaitError(this.seconds) : super(420, 'FLOOD_WAIT_$seconds');
}

class PhoneCodeInvalidError extends RpcError {
  PhoneCodeInvalidError() : super(400, 'PHONE_CODE_INVALID');
}

class PasswordHashInvalidError extends RpcError {
  PasswordHashInvalidError() : super(400, 'PASSWORD_HASH_INVALID');
}

class PhoneMigrateError extends RpcError {
  final int dcId;
  PhoneMigrateError(this.dcId) : super(303, 'PHONE_MIGRATE_$dcId');
}

class UserMigrateError extends RpcError {
  final int dcId;
  UserMigrateError(this.dcId) : super(303, 'USER_MIGRATE_$dcId');
}

class NetworkMigrateError extends RpcError {
  final int dcId;
  NetworkMigrateError(this.dcId) : super(303, 'NETWORK_MIGRATE_$dcId');
}

class FileMigrateError extends RpcError {
  final int dcId;
  FileMigrateError(this.dcId) : super(303, 'FILE_MIGRATE_$dcId');
}

RpcError rpcMessageToError(int errorCode, String errorMessage,
    {int? requestId}) {
  // Parse FLOOD_WAIT_X
  if (errorMessage.startsWith('FLOOD_WAIT_')) {
    final seconds =
        int.tryParse(errorMessage.substring('FLOOD_WAIT_'.length)) ?? 0;
    return FloodWaitError(seconds);
  }

  // Parse migration errors
  final migrateMatch =
      RegExp(r'(\w+)_MIGRATE_(\d+)').firstMatch(errorMessage);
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
