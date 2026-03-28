import 'dart:async';
import 'dart:typed_data';
import 'package:logging/logging.dart';
import '../network/mtproto_sender.dart';
import '../network/connection/connection.dart';
import '../network/connection/_default_factory.dart'
    if (dart.library.js_interop) '../network/connection/_default_factory_web.dart';
import '../sessions/abstract_session.dart';
import '../sessions/memory_session.dart';
import '../sessions/string_session.dart';
import '../events/event_common.dart';
import '../events/events.dart';
import '../tl/tl_object.dart';

const int defaultDcId = 2;
const String defaultIpv4Ip = '149.154.167.51';
const String defaultIpv6Ip = '2001:67c:4e8:f002::a';
const int defaultPort = 443;

/// Factory function that creates a [Connection] for a given DC.
typedef ConnectionFactory = Connection Function(String ip, int port, int dcId);

/// A Telegram MTProto client that handles authentication, messaging, and updates.
///
/// This is the main entry point for interacting with the Telegram API.
/// It manages the MTProto connection, session persistence, and event handling.
///
/// Example:
/// ```dart
/// final client = TelegramClient(':memory:', apiId, apiHash);
/// await client.connect();
/// client.on(NewMessage(), (event) => print(event));
/// ```
class TelegramClient {
  final int apiId;
  final String apiHash;
  final Session _session;
  final Logger _log = Logger('TelegramClient');
  final bool useIpv6;
  final Duration timeout;
  final int requestRetries;
  final int connectionRetries;
  final int retryDelay;
  final bool autoReconnect;
  final int floodSleepThreshold;
  final String? deviceModel;
  final String? systemVersion;
  final String? appVersion;
  final String langCode;
  final String systemLangCode;
  final bool receiveUpdates;
  final ConnectionFactory? connectionFactory;

  MTProtoSender? _sender;
  bool _connected = false;
  final StreamController<TLObject> _updatesController =
      StreamController<TLObject>.broadcast();
  final List<(EventBuilder, Function)> _eventHandlers = [];

  TelegramClient(
    dynamic session,
    this.apiId,
    this.apiHash, {
    this.useIpv6 = false,
    this.timeout = const Duration(seconds: 10),
    this.requestRetries = 5,
    this.connectionRetries = 5,
    this.retryDelay = 1,
    this.autoReconnect = true,
    this.floodSleepThreshold = 60,
    this.deviceModel,
    this.systemVersion,
    this.appVersion,
    this.langCode = 'en',
    this.systemLangCode = 'en',
    this.receiveUpdates = true,
    this.connectionFactory,
  }) : _session = _resolveSession(session) {
    // Set default DC if not set
    if (_session.dcId == 0) {
      _session.setDc(
        defaultDcId,
        useIpv6 ? defaultIpv6Ip : defaultIpv4Ip,
        defaultPort,
      );
    }
  }

  static Session _resolveSession(dynamic session) {
    if (session is Session) return session;
    if (session is String) {
      if (session.isEmpty || session == ':memory:') return MemorySession();
      // If starts with session encoding prefix, treat as string session
      if (session.startsWith('1')) {
        try {
          return StringSession(session);
        } catch (_) {}
      }
      // Otherwise treat as file path - use memory for now
      return MemorySession();
    }
    return MemorySession();
  }

  Session get session => _session;
  bool get isConnected => _connected;

  Stream<TLObject> get updates => _updatesController.stream;

  Future<void> connect() async {
    if (_connected) return;

    final ip = _session.serverAddress;
    final port = _session.port;
    final dcId = _session.dcId;

    final connection = connectionFactory != null
        ? connectionFactory!(ip, port, dcId)
        : createDefaultConnection(ip, port, dcId);

    _sender = MTProtoSender(
      authKey: _session.authKey,
      retries: connectionRetries,
      delay: retryDelay,
      autoReconnect: autoReconnect,
      connectTimeout: timeout,
      authKeyCallback: (key) async {
        _session.authKey = key;
        _session.save();
      },
      updatesQueue: _updatesController,
    );

    await _sender!.connect(connection);
    _connected = true;
    _session.authKey = _sender!.authKey;
    _session.save();

    // Start update processing
    _updatesController.stream.listen(_processUpdate);

    _log.info('Connected to DC$dcId ($ip:$port)');
  }

  Future<void> disconnect() async {
    if (!_connected) return;
    _connected = false;
    await _sender?.disconnect();
    _session.close();
    _log.info('Disconnected');
  }

  Future<TLObject> invoke(TLRequest request) async {
    if (!_connected) throw StateError('Not connected');
    return await _sender!.send(request);
  }

  // Event handling
  void on(EventBuilder builder, Function handler) {
    _eventHandlers.add((builder, handler));
  }

  void removeEventHandler(Function handler) {
    _eventHandlers.removeWhere((e) => e.$2 == handler);
  }

  void _processUpdate(TLObject update) {
    for (final (builder, handler) in _eventHandlers) {
      try {
        final event = builder.build(update);
        if (event != null && builder.filterEvent(event)) {
          event.client = this;
          handler(event);
        }
      } catch (e) {
        _log.warning('Error processing update: $e');
      }
    }
  }

  // Auth methods
  Future<TelegramClient> start({
    String? phone,
    String? password,
    String? botToken,
    bool forceSms = false,
    Future<String> Function()? codeCallback,
    Future<String> Function()? passwordCallback,
    String firstName = 'New User',
    String lastName = '',
    int maxAttempts = 3,
  }) async {
    await connect();

    // Check if already authorized
    try {
      await getMe();
      return this;
    } catch (_) {}

    if (botToken != null) {
      await signInBot(botToken);
      return this;
    }

    if (phone == null) throw ArgumentError('Phone number required');

    // Send code request
    await sendCodeRequest(phone);

    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final code = codeCallback != null ? await codeCallback() : '';
      try {
        await signIn(phone: phone, code: code);
        break;
      } catch (e) {
        if (attempt == maxAttempts - 1) rethrow;
      }
    }

    return this;
  }

  Future<TLObject> sendCodeRequest(
    String phone, {
    bool forceSms = false,
  }) async {
    // Send auth.sendCode request
    throw UnimplementedError('Requires TL type registration for auth.sendCode');
  }

  Future<TLObject> signIn({
    String? phone,
    String? code,
    String? password,
  }) async {
    // Send auth.signIn request
    throw UnimplementedError('Requires TL type registration for auth.signIn');
  }

  Future<TLObject> signInBot(String botToken) async {
    // Send auth.importBotAuthorization
    throw UnimplementedError(
      'Requires TL type registration for auth.importBotAuthorization',
    );
  }

  Future<void> signOut() async {
    // Send auth.logOut
    throw UnimplementedError('Requires TL type registration for auth.logOut');
  }

  Future<TLObject> getMe() async {
    // Send users.getUsers with InputUserSelf
    throw UnimplementedError(
      'Requires TL type registration for users.getUsers',
    );
  }

  // Message methods
  Future<TLObject> sendMessage(
    dynamic entity,
    String message, {
    String? parseMode,
    List<TLObject>? buttons,
    int? replyTo,
    bool silent = false,
    DateTime? scheduleDate,
  }) async {
    throw UnimplementedError(
      'Requires TL type registration for messages.sendMessage',
    );
  }

  Future<TLObject> editMessage(
    dynamic entity,
    int messageId,
    String text, {
    String? parseMode,
  }) async {
    throw UnimplementedError(
      'Requires TL type registration for messages.editMessage',
    );
  }

  Future<void> deleteMessages(
    dynamic entity,
    List<int> messageIds, {
    bool revoke = true,
  }) async {
    throw UnimplementedError(
      'Requires TL type registration for messages.deleteMessages',
    );
  }

  Future<TLObject> sendFile(
    dynamic entity,
    dynamic file, {
    String? caption,
    bool forceDocument = false,
    int? replyTo,
    String? parseMode,
  }) async {
    throw UnimplementedError(
      'Requires TL type registration for messages.sendMedia',
    );
  }

  Future<Uint8List> downloadMedia(dynamic message, {String? file}) async {
    throw UnimplementedError(
      'Requires TL type registration for upload.getFile',
    );
  }

  // Dialog methods
  Future<List<TLObject>> getDialogs({int? limit}) async {
    throw UnimplementedError(
      'Requires TL type registration for messages.getDialogs',
    );
  }

  // Chat methods
  Future<TLObject> getEntity(dynamic entity) async {
    throw UnimplementedError('Requires TL type registration');
  }

  Future<List<TLObject>> getParticipants(dynamic entity, {int? limit}) async {
    throw UnimplementedError('Requires TL type registration');
  }

  // Convenience methods
  Future<void> run({Duration? untilDisconnected}) async {
    await connect();
    if (untilDisconnected != null) {
      await Future.delayed(untilDisconnected);
    } else {
      // Run forever until disconnect
      final completer = Completer<void>();
      // Wait for disconnection
      await completer.future;
    }
  }

  // Cleanup
  Future<void> dispose() async {
    await disconnect();
    await _updatesController.close();
  }
}
