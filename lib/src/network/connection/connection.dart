// MTProto transport connection — platform-adaptive barrel.
//
// On native platforms (Android, iOS, Windows, macOS, Linux) this exports
// a TCP Socket-based [Connection] via [dart:io].
//
// On the web platform this exports a WebSocket-based [Connection] that
// connects to Telegram's CDN endpoints.
export '_connection_shared.dart';
export 'connection_io.dart' if (dart.library.js_interop) 'connection_web.dart';
