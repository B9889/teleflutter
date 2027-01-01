# Teleflutter Android example

A Flutter Android shell for importing a Telethon-compatible **IPv4 StringSession** and opening an MTProto transport connection.

## Build locally

Requires Flutter/Dart compatible with the SDK constraint in this repository.

```bash
cd example
flutter create --project-name teleflutter_android --org com.b9889.teleflutter --platforms android .
flutter pub get
flutter build apk --release
```

The generated Android platform folder is intentionally not committed; the GitHub Actions workflow generates it before building.

## What this prototype does

- Accepts API ID, API Hash and a v1 StringSession.
- Validates and parses the session locally.
- Connects using `TelegramClient.connect()`.
- Stores the session and API credentials using `flutter_secure_storage` on Android.
- Never sends session text to a backend or writes it to the repository.

## Current limitations

This is **not yet a complete Telegram client**. In the current Teleflutter library, `auth.sendCodeRequest`, `auth.signIn`, `users.getUsers`, `messages.getDialogs` and `messages.sendMessage` still throw `UnimplementedError` pending TL schema registration. Therefore the prototype can establish the transport connection but cannot confirm the account identity, display chats, or send messages.

The StringSession parser supports Telethon v1 IPv4 and IPv6 payloads. This covers the session string layout only; the wider Telegram client API remains incomplete.

## Security

Treat a StringSession like a password. Do not paste it into issues, pull requests, chat messages, logs, screenshots, or source files. Use a test account while validating this prototype.
