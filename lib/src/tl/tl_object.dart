import 'dart:typed_data';
import 'dart:convert';
import '../extensions/binary_reader.dart';
import '../extensions/binary_writer.dart';

typedef TLObjectFactory = TLObject Function(BinaryReader reader);

class TLObjectRegistry {
  static final Map<int, TLObjectFactory> _registry = {};

  static void register(int constructorId, TLObjectFactory factory) {
    _registry[constructorId] = factory;
  }

  static TLObjectFactory? get(int constructorId) => _registry[constructorId];

  static void registerAll(Map<int, TLObjectFactory> objects) {
    _registry.addAll(objects);
  }
}

abstract class TLObject {
  int get constructorId;
  int get subclassOfId;

  Uint8List toBytes();
  Map<String, dynamic> toDict();

  static Uint8List serializeBytes(dynamic data) {
    Uint8List bytes;
    if (data is String) {
      bytes = Uint8List.fromList(utf8.encode(data));
    } else if (data is Uint8List) {
      bytes = data;
    } else if (data is List<int>) {
      bytes = Uint8List.fromList(data);
    } else {
      throw TypeError();
    }

    final writer = BinaryWriter();
    writer.tgWriteBytes(bytes);
    return writer.toBytes();
  }

  static Uint8List serializeDatetime(DateTime? dt) {
    final writer = BinaryWriter();
    writer.tgWriteDate(dt);
    return writer.toBytes();
  }

  String prettyFormat({int? indent}) {
    final d = toDict();
    if (indent == null) {
      return _formatSingleLine(d);
    }
    return _formatMultiLine(d, indent);
  }

  static String _formatSingleLine(dynamic obj) {
    if (obj is Map) {
      final name = obj['_'] ?? 'dict';
      final fields = obj.entries
          .where((e) => e.key != '_')
          .map((e) => '${e.key}=${_formatSingleLine(e.value)}')
          .join(', ');
      return '$name($fields)';
    }
    if (obj is String) return "'$obj'";
    if (obj is Uint8List) return 'bytes(${obj.length})';
    if (obj is List) {
      return '[${obj.map(_formatSingleLine).join(', ')}]';
    }
    return obj.toString();
  }

  static String _formatMultiLine(dynamic obj, int indent) {
    if (obj is Map) {
      final name = obj['_'] ?? 'dict';
      final buf = StringBuffer('$name(\n');
      for (final e in obj.entries) {
        if (e.key == '_') continue;
        buf.write(
            '${'  ' * (indent + 1)}${e.key}=${_formatMultiLine(e.value, indent + 1)},\n');
      }
      buf.write('${'  ' * indent})');
      return buf.toString();
    }
    return _formatSingleLine(obj);
  }

  String toJson() => jsonEncode(toDict());

  @override
  String toString() => prettyFormat();

  @override
  bool operator ==(Object other) =>
      other is TLObject &&
      other.runtimeType == runtimeType &&
      _deepEquals(toDict(), other.toDict());

  @override
  int get hashCode => toDict().hashCode;

  static bool _deepEquals(dynamic a, dynamic b) {
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}

abstract class TLRequest extends TLObject {
  TLObject readResult(BinaryReader reader) {
    return reader.tgReadObject();
  }

  Future<void> resolve(dynamic client) async {}
}

// Special TL types for built-in values
class BoolTrue extends TLObject {
  @override
  int get constructorId => 0x997275b5;
  @override
  int get subclassOfId => 0;
  @override
  Uint8List toBytes() => Uint8List.fromList([0xb5, 0x75, 0x72, 0x99]);
  @override
  Map<String, dynamic> toDict() => {'_': 'BoolTrue'};
}

class BoolFalse extends TLObject {
  @override
  int get constructorId => 0xbc799737;
  @override
  int get subclassOfId => 0;
  @override
  Uint8List toBytes() => Uint8List.fromList([0x37, 0x97, 0x79, 0xbc]);
  @override
  Map<String, dynamic> toDict() => {'_': 'BoolFalse'};
}

class TLVector extends TLObject {
  final List<TLObject> items;
  TLVector(this.items);

  @override
  int get constructorId => 0x1cb5c415;
  @override
  int get subclassOfId => 0;

  @override
  Uint8List toBytes() {
    final writer = BinaryWriter();
    writer.writeInt(0x1cb5c415, signed: false);
    writer.writeInt(items.length);
    for (final item in items) {
      writer.write(item.toBytes());
    }
    return writer.toBytes();
  }

  @override
  Map<String, dynamic> toDict() => {
        '_': 'Vector',
        'items': items.map((e) => e.toDict()).toList(),
      };
}
