// Default connection factory for web platforms.
import 'connection_web.dart';

/// Creates the default [Connection] for web platforms: WebSocket transport.
Connection createDefaultConnection(String ip, int port, int dcId) =>
    ConnectionWebSocket(ip, port, dcId);
