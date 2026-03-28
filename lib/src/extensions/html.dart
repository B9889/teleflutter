import '../tl/tl_object.dart';
import 'markdown.dart';

(String, List<TLObject>) parseHtml(String html) {
  final entities = <TLObject>[];
  final result = StringBuffer();

  final tagPattern = RegExp(r'<(/?)(\w+)(?:\s+[^>]*)?>');
  final stack = <(String, int, Map<String, String>)>[];

  var lastEnd = 0;
  for (final match in tagPattern.allMatches(html)) {
    // Add text before tag
    result.write(_unescapeHtml(html.substring(lastEnd, match.start)));
    lastEnd = match.end;

    final isClosing = match.group(1) == '/';
    final tag = match.group(2)!.toLowerCase();

    if (isClosing && stack.isNotEmpty && stack.last.$1 == tag) {
      final (_, startOffset, attrs) = stack.removeLast();
      final length = result.length - startOffset;

      switch (tag) {
        case 'b':
        case 'strong':
          entities.add(MessageEntityBold(startOffset, length));
          break;
        case 'i':
        case 'em':
          entities.add(MessageEntityItalic(startOffset, length));
          break;
        case 'code':
          entities.add(MessageEntityCode(startOffset, length));
          break;
        case 'pre':
          entities.add(
            MessageEntityPre(startOffset, length, attrs['language'] ?? ''),
          );
          break;
        case 's':
        case 'del':
        case 'strike':
          entities.add(MessageEntityStrike(startOffset, length));
          break;
        case 'a':
          final href = attrs['href'] ?? '';
          entities.add(MessageEntityTextUrl(startOffset, length, href));
          break;
      }
    } else if (!isClosing) {
      // Parse attributes
      final attrs = <String, String>{};
      final attrPattern = RegExp(r"""(\w+)=["']([^"']*)["']""");
      final fullTag = match.group(0)!;
      for (final attrMatch in attrPattern.allMatches(fullTag)) {
        attrs[attrMatch.group(1)!] = attrMatch.group(2)!;
      }
      stack.add((tag, result.length, attrs));
    }
  }

  // Add remaining text
  result.write(_unescapeHtml(html.substring(lastEnd)));

  return (result.toString(), entities);
}

String unparseHtml(String text, List<TLObject> entities) {
  if (entities.isEmpty) return _escapeHtml(text);

  final sorted = List<TLObject>.from(entities);
  sorted.sort((a, b) {
    final aOffset = (a.toDict()['offset'] as int?) ?? 0;
    final bOffset = (b.toDict()['offset'] as int?) ?? 0;
    return bOffset.compareTo(aOffset);
  });

  var result = _escapeHtml(text);
  for (final entity in sorted) {
    final dict = entity.toDict();
    final offset = dict['offset'] as int;
    final length = dict['length'] as int;
    final before = result.substring(0, offset);
    final content = result.substring(offset, offset + length);
    final after = result.substring(offset + length);

    if (entity is MessageEntityBold) {
      result = '$before<b>$content</b>$after';
    } else if (entity is MessageEntityItalic) {
      result = '$before<i>$content</i>$after';
    } else if (entity is MessageEntityStrike) {
      result = '$before<s>$content</s>$after';
    } else if (entity is MessageEntityCode) {
      result = '$before<code>$content</code>$after';
    } else if (entity is MessageEntityPre) {
      result = '$before<pre>$content</pre>$after';
    } else if (entity is MessageEntityTextUrl) {
      result = '$before<a href="${entity.url}">$content</a>$after';
    }
  }

  return result;
}

String _escapeHtml(String text) {
  return text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
}

String _unescapeHtml(String text) {
  return text
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'");
}
