import 'package:test/test.dart';
import 'package:teleflutter/src/extensions/markdown.dart';

void main() {
  group('parseMarkdown', () {
    test('plain text passthrough', () {
      final (text, entities) = parseMarkdown('hello world');
      expect(text, 'hello world');
      expect(entities, isEmpty);
    });

    test('bold **text**', () {
      final (text, entities) = parseMarkdown('**bold**');
      expect(text, 'bold');
      expect(entities.length, 1);
      expect(entities[0], isA<MessageEntityBold>());
      final e = entities[0] as MessageEntityBold;
      expect(e.offset, 0);
      expect(e.length, 4);
    });

    test('italic __text__', () {
      final (text, entities) = parseMarkdown('__italic__');
      expect(text, 'italic');
      expect(entities.length, 1);
      expect(entities[0], isA<MessageEntityItalic>());
    });

    test('strikethrough ~~text~~', () {
      final (text, entities) = parseMarkdown('~~strike~~');
      expect(text, 'strike');
      expect(entities[0], isA<MessageEntityStrike>());
    });

    test('inline code `text`', () {
      final (text, entities) = parseMarkdown('`code`');
      expect(text, 'code');
      expect(entities[0], isA<MessageEntityCode>());
    });

    test('code block with language', () {
      final (text, entities) = parseMarkdown('```dart\nprint("hi");\n```');
      expect(text, 'print("hi");\n');
      expect(entities[0], isA<MessageEntityPre>());
      final e = entities[0] as MessageEntityPre;
      expect(e.language, 'dart');
    });

    test('code block without language', () {
      final (text, entities) = parseMarkdown('```\nsome code\n```');
      expect(text, 'some code\n');
      expect(entities[0], isA<MessageEntityPre>());
      final e = entities[0] as MessageEntityPre;
      expect(e.language, isEmpty);
    });

    test('inline link [text](url)', () {
      final (text, entities) =
          parseMarkdown('[click here](https://example.com)');
      expect(text, 'click here');
      expect(entities[0], isA<MessageEntityTextUrl>());
      final e = entities[0] as MessageEntityTextUrl;
      expect(e.url, 'https://example.com');
      expect(e.offset, 0);
      expect(e.length, 10);
    });

    test('mixed: bold + plain + italic', () {
      final (text, entities) = parseMarkdown('**hi** there __you__');
      expect(text, 'hi there you');
      expect(entities.length, 2);
      expect(entities[0], isA<MessageEntityBold>());
      expect(entities[1], isA<MessageEntityItalic>());
    });

    test('entity offsets are correct for mixed content', () {
      final (text, entities) = parseMarkdown('start **bold** end');
      expect(text, 'start bold end');
      final e = entities[0] as MessageEntityBold;
      expect(e.offset, 6);
      expect(e.length, 4);
    });
  });

  group('unparseMarkdown', () {
    test('round-trip bold', () {
      final (text, entities) = parseMarkdown('**hello**');
      final result = unparseMarkdown(text, entities);
      expect(result, '**hello**');
    });

    test('round-trip italic', () {
      final (text, entities) = parseMarkdown('__world__');
      final result = unparseMarkdown(text, entities);
      expect(result, '__world__');
    });

    test('round-trip strikethrough', () {
      final (text, entities) = parseMarkdown('~~del~~');
      final result = unparseMarkdown(text, entities);
      expect(result, '~~del~~');
    });

    test('round-trip inline code', () {
      final (text, entities) = parseMarkdown('`code`');
      final result = unparseMarkdown(text, entities);
      expect(result, '`code`');
    });

    test('round-trip link', () {
      final (text, entities) =
          parseMarkdown('[label](https://dart.dev)');
      final result = unparseMarkdown(text, entities);
      expect(result, '[label](https://dart.dev)');
    });

    test('no entities returns original text', () {
      final result = unparseMarkdown('plain text', []);
      expect(result, 'plain text');
    });
  });
}
