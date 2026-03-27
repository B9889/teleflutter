import '../crypto/auth_key.dart';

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
