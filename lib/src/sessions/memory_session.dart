import '../crypto/auth_key.dart';
import 'abstract_session.dart';

/// Holds the update sequence state for a Telegram entity.
class UpdateState {
  int pts;
  int qts;
  int date;
  int seq;

  UpdateState({this.pts = 0, this.qts = 0, this.date = 0, this.seq = 0});
}

/// A non-persistent, in-memory implementation of [Session].
///
/// All session data (DC info, auth key, entities) is stored in RAM and
/// discarded when the process exits. Useful for short-lived scripts and tests.
class MemorySession extends Session {
  int _dcId = 0;
  String _serverAddress = '';
  int _port = 0;
  AuthKey? _authKey;
  int? _takeoutId;

  final Map<String, (int, int)> _files = {};
  final Map<int, _EntityInfo> _entities = {};
  final Map<int, UpdateState> _updateStates = {};

  MemorySession();

  @override
  Session createInstance() => MemorySession();

  @override
  void setDc(int dcId, String serverAddress, int port) {
    _dcId = dcId;
    _serverAddress = serverAddress;
    _port = port;
  }

  @override
  int get dcId => _dcId;
  @override
  String get serverAddress => _serverAddress;
  @override
  int get port => _port;

  @override
  AuthKey? get authKey => _authKey;
  @override
  set authKey(AuthKey? value) => _authKey = value;

  @override
  int? get takeoutId => _takeoutId;
  @override
  set takeoutId(int? value) => _takeoutId = value;

  @override
  dynamic getUpdateState(int entityId) => _updateStates[entityId];

  @override
  void setUpdateState(int entityId, dynamic state) {
    if (state is UpdateState) {
      _updateStates[entityId] = state;
    }
  }

  @override
  List<(int, dynamic)> getUpdateStates() {
    return _updateStates.entries.map((e) => (e.key, e.value)).toList();
  }

  @override
  void save() {} // Memory only, no persistence

  @override
  void delete() {
    _files.clear();
    _entities.clear();
    _updateStates.clear();
  }

  @override
  void processEntities(dynamic tlo) {
    // Extract entities from TL objects and cache them
    // This would parse User, Chat, Channel objects and store their IDs/hashes
  }

  @override
  dynamic getInputEntity(dynamic key) {
    if (key is int) {
      final entity = _entities[key];
      if (entity != null) return entity;
    }
    if (key is String) {
      // Search by username or phone
      for (final entity in _entities.values) {
        if (entity.username == key || entity.phone == key) {
          return entity;
        }
      }
    }
    return null;
  }

  @override
  void cacheFile(List<int>? md5Digest, int fileSize, dynamic instance) {
    if (md5Digest == null) return;
    // File caching not implemented for MemorySession — subclass to persist.
  }

  @override
  dynamic getFile(List<int>? md5Digest, int fileSize, dynamic cls) {
    if (md5Digest == null) return null;
    final key = '${md5Digest.join(',')}_$fileSize';
    return _files[key];
  }
}

class _EntityInfo {
  final int id;
  final int accessHash;
  final String? username;
  final String? phone;

  _EntityInfo({
    required this.id,
    required this.accessHash,
    // ignore: unused_element_parameter
    this.username,
    // ignore: unused_element_parameter
    this.phone,
  });
}
