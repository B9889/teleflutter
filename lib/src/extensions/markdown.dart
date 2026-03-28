import 'dart:core';
import '../tl/tl_object.dart';

class MessageEntityBold extends TLObject {
  final int offset;
  final int length;
  MessageEntityBold(this.offset, this.length);
  @override
  int get constructorId => 0xbd610bc9;
  @override
  int get subclassOfId => 0;
  @override
  toBytes() => throw UnimplementedError();
  @override
  Map<String, dynamic> toDict() => {
    '_': 'MessageEntityBold',
    'offset': offset,
    'length': length,
  };
}

class MessageEntityItalic extends TLObject {
  final int offset;
  final int length;
  MessageEntityItalic(this.offset, this.length);
  @override
  int get constructorId => 0x826f8b60;
  @override
  int get subclassOfId => 0;
  @override
  toBytes() => throw UnimplementedError();
  @override
  Map<String, dynamic> toDict() => {
    '_': 'MessageEntityItalic',
    'offset': offset,
    'length': length,
  };
}

class MessageEntityCode extends TLObject {
  final int offset;
  final int length;
  MessageEntityCode(this.offset, this.length);
  @override
  int get constructorId => 0x28a20571;
  @override
  int get subclassOfId => 0;
  @override
  toBytes() => throw UnimplementedError();
  @override
  Map<String, dynamic> toDict() => {
    '_': 'MessageEntityCode',
    'offset': offset,
    'length': length,
  };
}

class MessageEntityPre extends TLObject {
  final int offset;
  final int length;
  final String language;
  MessageEntityPre(this.offset, this.length, this.language);
  @override
  int get constructorId => 0x73924be0;
  @override
  int get subclassOfId => 0;
  @override
  toBytes() => throw UnimplementedError();
  @override
  Map<String, dynamic> toDict() => {
    '_': 'MessageEntityPre',
    'offset': offset,
    'length': length,
    'language': language,
  };
}

class MessageEntityStrike extends TLObject {
  final int offset;
  final int length;
  MessageEntityStrike(this.offset, this.length);
  @override
  int get constructorId => 0xbf0693d4;
  @override
  int get subclassOfId => 0;
  @override
  toBytes() => throw UnimplementedError();
  @override
  Map<String, dynamic> toDict() => {
    '_': 'MessageEntityStrike',
    'offset': offset,
    'length': length,
  };
}

class MessageEntityTextUrl extends TLObject {
  final int offset;
  final int length;
  final String url;
  MessageEntityTextUrl(this.offset, this.length, this.url);
  @override
  int get constructorId => 0x76a6d327;
  @override
  int get subclassOfId => 0;
  @override
  toBytes() => throw UnimplementedError();
  @override
  Map<String, dynamic> toDict() => {
    '_': 'MessageEntityTextUrl',
    'offset': offset,
    'length': length,
    'url': url,
  };
}

(String, List<TLObject>) parseMarkdown(String message) {
  final entities = <TLObject>[];
  final result = StringBuffer();

  final delimiters = {
    '**': (int offset, int length) => MessageEntityBold(offset, length),
    '__': (int offset, int length) => MessageEntityItalic(offset, length),
    '~~': (int offset, int length) => MessageEntityStrike(offset, length),
    '`': (int offset, int length) => MessageEntityCode(offset, length),
  };

  var i = 0;
  while (i < message.length) {
    var found = false;

    // Check for code block ```
    if (i + 2 < message.length && message.substring(i, i + 3) == '```') {
      final endIndex = message.indexOf('```', i + 3);
      if (endIndex != -1) {
        var content = message.substring(i + 3, endIndex);
        var language = '';
        final newline = content.indexOf('\n');
        if (newline != -1 && newline < 20) {
          language = content.substring(0, newline).trim();
          content = content.substring(newline + 1);
        }
        entities.add(MessageEntityPre(result.length, content.length, language));
        result.write(content);
        i = endIndex + 3;
        found = true;
      }
    }

    // Check for URL [text](url)
    if (!found && message[i] == '[') {
      final closeBracket = message.indexOf('](', i);
      if (closeBracket != -1) {
        final closeParen = message.indexOf(')', closeBracket + 2);
        if (closeParen != -1) {
          final text = message.substring(i + 1, closeBracket);
          final url = message.substring(closeBracket + 2, closeParen);
          entities.add(MessageEntityTextUrl(result.length, text.length, url));
          result.write(text);
          i = closeParen + 1;
          found = true;
        }
      }
    }

    // Check for other delimiters
    if (!found) {
      for (final entry in delimiters.entries) {
        final delim = entry.key;
        if (i + delim.length <= message.length &&
            message.substring(i, i + delim.length) == delim) {
          final endIndex = message.indexOf(delim, i + delim.length);
          if (endIndex != -1) {
            final content = message.substring(i + delim.length, endIndex);
            entities.add(entry.value(result.length, content.length));
            result.write(content);
            i = endIndex + delim.length;
            found = true;
            break;
          }
        }
      }
    }

    if (!found) {
      result.write(message[i]);
      i++;
    }
  }

  return (result.toString(), entities);
}

String unparseMarkdown(String text, List<TLObject> entities) {
  if (entities.isEmpty) return text;

  // Sort entities by offset in reverse order to avoid offset shifting
  final sorted = List<TLObject>.from(entities);
  sorted.sort((a, b) {
    final aOffset = (a.toDict()['offset'] as int?) ?? 0;
    final bOffset = (b.toDict()['offset'] as int?) ?? 0;
    return bOffset.compareTo(aOffset);
  });

  var result = text;
  for (final entity in sorted) {
    final dict = entity.toDict();
    final offset = dict['offset'] as int;
    final length = dict['length'] as int;
    final before = result.substring(0, offset);
    final content = result.substring(offset, offset + length);
    final after = result.substring(offset + length);

    String delim;
    if (entity is MessageEntityBold) {
      delim = '**';
    } else if (entity is MessageEntityItalic) {
      delim = '__';
    } else if (entity is MessageEntityStrike) {
      delim = '~~';
    } else if (entity is MessageEntityCode) {
      delim = '`';
    } else if (entity is MessageEntityPre) {
      final lang = (entity).language;
      result = '$before```$lang\n$content```$after';
      continue;
    } else if (entity is MessageEntityTextUrl) {
      result = '$before[$content](${entity.url})$after';
      continue;
    } else {
      continue;
    }

    result = '$before$delim$content$delim$after';
  }

  return result;
}
