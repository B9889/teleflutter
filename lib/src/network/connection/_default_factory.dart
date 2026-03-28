// Default connection factory for native platforms.
import 'connection.dart';
import 'tcp_full.dart';

/// Creates the default [Connection] for native platforms: TCP Full transport.
Connection createDefaultConnection(String ip, int port, int dcId) =>
    ConnectionTcpFull(ip, port, dcId);
