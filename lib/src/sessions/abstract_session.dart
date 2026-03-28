import '../crypto/auth_key.dart';

/// Abstract base class representing a Telegram session.
///
/// A session stores the DC information, authorization key, and cached entity
/// data needed to maintain a persistent Telegram connection across restarts.
/// Subclasses implement persistence (e.g. in-memory, file, or database).
abstract class Session {
  Session();

  Session clone({Session? toInstance}) => toInstance ?? createInstance();
  Session createInstance();

  void setDc(int dcId, String serverAddress, int port);

  int get dcId;
  String get serverAddress;
  int get port;

  AuthKey? get authKey;
  set authKey(AuthKey? value);

  int? get takeoutId;
  set takeoutId(int? value);

  dynamic getUpdateState(int entityId);
  void setUpdateState(int entityId, dynamic state);
  List<(int, dynamic)> getUpdateStates();

  void close() {}
  void save();
  void delete();

  static List<Session> listSessions() => [];

  void processEntities(dynamic tlo);
  dynamic getInputEntity(dynamic key);
  void cacheFile(List<int>? md5Digest, int fileSize, dynamic instance);
  dynamic getFile(List<int>? md5Digest, int fileSize, dynamic cls);
}
