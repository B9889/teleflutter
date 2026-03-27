// Port of Telethon's _updates/entitycache.py - In-memory entity cache.

class CachedEntity {
  final int id;
  final int accessHash;
  final String? username;
  final String? phone;

  CachedEntity(this.id, this.accessHash, {this.username, this.phone});
}

class EntityCache {
  final int _limit;
  final Map<int, CachedEntity> _cache = {};

  EntityCache({int limit = 5000}) : _limit = limit;

  void add(int id, int accessHash, {String? username, String? phone}) {
    if (_cache.length >= _limit) {
      _cache.remove(_cache.keys.first);
    }
    _cache[id] =
        CachedEntity(id, accessHash, username: username, phone: phone);
  }

  CachedEntity? get(int id) => _cache[id];

  int? getAccessHash(int id) => _cache[id]?.accessHash;

  CachedEntity? getByUsername(String username) {
    for (final entity in _cache.values) {
      if (entity.username == username) return entity;
    }
    return null;
  }

  CachedEntity? getByPhone(String phone) {
    for (final entity in _cache.values) {
      if (entity.phone == phone) return entity;
    }
    return null;
  }

  void remove(int id) => _cache.remove(id);
  void clear() => _cache.clear();
  int get length => _cache.length;
  bool containsKey(int id) => _cache.containsKey(id);
  Iterable<CachedEntity> get values => _cache.values;
}
