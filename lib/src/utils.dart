// Port of Telethon's utils.py - Utility functions for entity handling.

/// Get numeric peer ID from a peer object.
/// User: positive, Chat: negative (-id), Channel: negative (-1000000000000 - id)
int getPeerId(dynamic peer) {
  if (peer is int) return peer;
  if (peer is Map) {
    final type = peer['_'] as String?;
    final id = peer['id'] as int? ?? 0;
    if (type != null) {
      if (type.contains('User')) return id;
      if (type.contains('Chat')) return -id;
      if (type.contains('Channel')) return -1000000000000 - id;
    }
  }
  return 0;
}

/// Get display name from an entity.
String getDisplayName(dynamic entity) {
  if (entity == null) return '';
  final dict = entity is Map ? entity : (entity as dynamic).toDict();
  final firstName = dict['first_name'] as String? ?? '';
  final lastName = dict['last_name'] as String? ?? '';
  final title = dict['title'] as String? ?? '';

  if (title.isNotEmpty) return title;
  return '$firstName $lastName'.trim();
}

/// Determine file extension from media type.
String getExtension(dynamic media) {
  if (media == null) return '.bin';
  if (media is Map) {
    final mime = media['mime_type'] as String?;
    if (mime != null) {
      final parts = mime.split('/');
      if (parts.length == 2) return '.${parts[1]}';
    }
  }
  return '.bin';
}

/// Split a list into chunks of the given size.
Iterable<List<T>> chunks<T>(List<T> list, int size) sync* {
  for (var i = 0; i < list.length; i += size) {
    yield list.sublist(i, i + size > list.length ? list.length : i + size);
  }
}

/// Resolve a peer from various input types.
dynamic resolveId(int markedId) {
  if (markedId >= 0) {
    return (markedId, 'User');
  } else if (markedId > -1000000000000) {
    return (-markedId, 'Chat');
  } else {
    return (-1000000000000 - markedId, 'Channel');
  }
}
