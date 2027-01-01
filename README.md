# Teleflutter

[![pub package](https://img.shields.io/pub/v/teleflutter.svg)](https://pub.dev/packages/teleflutter)
[![Dart SDK](https://img.shields.io/badge/dart-%3E%3D3.0-blue)](https://dart.dev)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

A pure-Dart implementation of the **Telegram MTProto protocol**, heavily inspired by [Telethon](https://github.com/LonamiWebs/Telethon). Works on Flutter (Android, iOS, Web, Desktop) and plain Dart.

> **Status:** The MTProto transport layer (connection, encryption, auth-key exchange, send/recv loops, session persistence) is fully implemented. High-level API methods (`sendMessage`, `getDialogs`, etc.) require the generated TL schema to be wired up — contributions welcome.

---

## Features

- 🔐 **MTProto 2.0** — full AES-IGE encryption, SHA-256 key derivation, DH key exchange
- 🔌 **Multiple transports** — TCP Full, TCP Intermediate, TCP Abridged
- 💾 **Session management** — `MemorySession` and `StringSession` (serialisable, copy-pasteable)
- 📦 **Core TL objects** — `RpcResult`, `MessageContainer`, `GzipPacked`, `TLMessage`
- 📝 **Markdown & HTML parsers** — parse/unparse Telegram formatting entities
- 🔄 **Event system** — subscribe to `NewMessage`, `MessageEdited`, `ChatAction`, etc.
- 🔁 **Auto-reconnect** — configurable retries and back-off
- 🪵 **Structured logging** — via the `logging` package

---

## Getting started

Add to your `pubspec.yaml`:

```yaml
dependencies:
  teleflutter: ^1.42.0
```

Then run:

```sh
dart pub get
# or
flutter pub get
```

---

## Usage

```dart
import 'package:teleflutter/teleflutter.dart';

void main() async {
  // Use ':memory:' for a temporary session, or a StringSession string to resume.
  final client = TelegramClient(
    ':memory:',   // session
    12345,        // your api_id from https://my.telegram.org
    'your_api_hash',
  );

  await client.connect();
  print('Connected: ${client.isConnected}');

  // Listen for incoming messages
  client.on(NewMessage(incoming: true), (event) {
    final msg = event as NewMessageEvent;
    print('Message: ${msg.text}');
  });

  // Keep running until you call disconnect()
  // await client.disconnect();
}
```

### Session persistence

```dart
// Save session to a string (survives restarts)
final session = StringSession();
final client = TelegramClient(session, apiId, apiHash);
await client.connect();
final saved = session.encode(); // store this somewhere safe

// Restore later
final client2 = TelegramClient(StringSession(saved), apiId, apiHash);
```

### Markdown parsing

```dart
import 'package:teleflutter/src/extensions/markdown.dart';

final (text, entities) = parseMarkdown('**bold** and __italic__ with `code`');
// text     → 'bold and italic with code'
// entities → [MessageEntityBold, MessageEntityItalic, MessageEntityCode]

// Round-trip back to markdown
final markdown = unparseMarkdown(text, entities);
// → '**bold** and __italic__ with `code`'
```

---

## Architecture

```
lib/src/
├── client/          # TelegramClient — public-facing API
├── crypto/          # AES-IGE, RSA, AuthKey, Diffie-Hellman
├── network/         # MTProtoSender, MTProtoState, connections
│   └── connection/  # TCP Full / Intermediate / Abridged transports
├── sessions/        # MemorySession, StringSession
├── events/          # NewMessage, MessageEdited, ChatAction, Raw, …
├── extensions/      # BinaryReader/Writer, Markdown parser, HTML parser
├── tl/              # TL object base classes and core objects
│   └── core/        # RpcResult, MessageContainer, GzipPacked, TLMessage
└── errors/          # Typed error hierarchy (RpcError, FloodWaitError, …)
```

---

## Error handling

Teleflutter throws typed exceptions so you can handle Telegram-specific errors precisely:

```dart
try {
  await client.sendMessage(peer, 'Hello!');
} on FloodWaitError catch (e) {
  print('Rate limited — wait ${e.seconds}s');
} on PhoneMigrateError catch (e) {
  print('Account is on DC ${e.dcId}');
} on RpcError catch (e) {
  print('Telegram error ${e.errorCode}: ${e.errorMessage}');
}
```

---

## Contributing

1. Fork and clone the repo.
2. Make your changes — run `dart analyze` and `dart test` before submitting.
3. Open a pull request describing what you changed and why.

Bug reports and feature requests are welcome via [GitHub Issues](https://github.com/your-org/teleflutter/issues).


## Android example app

An Arabic Flutter example that imports a v1 IPv4 `StringSession`, connects the MTProto transport, and stores credentials locally using Android secure storage is available in [`example/`](example/README.md).

The Android example is an early connection prototype, **not a complete Telegram client**. High-level authentication, dialogs, and message methods still need generated TL schema support. See the example README for build instructions and limitations. Never commit or share a real StringSession.

---

## License

MIT — see [LICENSE](LICENSE).

> Teleflutter is an independent project and is not affiliated with or endorsed by Telegram.
