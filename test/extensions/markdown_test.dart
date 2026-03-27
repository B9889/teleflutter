import 'package:test/test.dart';
import 'package:teleflutter/teleflutter.dart';

void main() {
  group('parseMarkdown', () {
    test('plain text returns unchanged', () {
      final (text, entities) = parseMarkdown('Hello world');
      expect(text, equals('Hello world'));
      expect(entities, isEmpty);
    });

    test('bold with **', () {
      final (text, entities) = parseMarkdown('**bold**');
      expect(text, equals('bold'));
      expect(entities, hasLength(1));
      expect(entities.first, isA<MessageEntityBold>());
      final e = entities.first as MessageEntityBold;
      expect(e.offset, equals(0));
      expect(e.length, equals(4));
    });

    test('italic with __', () {
      final (text, entities) = parseMarkdown('__italic__');
      expect(text, equals('italic'));
      expect(entities, hasLength(1));
      expect(entities.first, isA<MessageEntityItalic>());
    });

    test('strikethrough with ~~', () {
      final (text, entities) = parseMarkdown('~~strike~~');
      expect(text, equals('strike'));
      expect(entities, hasLength(1));
      expect(entities.first, isA<MessageEntityStrike>());
    });

    test('inline code with `', () {
      final (text, entities) = parseMarkdown('`code`');
      expect(text, equals('code'));
      expect(entities, hasLength(1));
      expect(entities.first, isA<MessageEntityCode>());
    });

    test('code block with ```', () {
      final (text, entities) = parseMarkdown('```dart\nfinal x = 1;\n```');
      expect(text, equals('final x = 1;\n'));
      expect(entities, hasLength(1));
      final e = entities.first as MessageEntityPre;
      expect(e.language, equals('dart'));
    });

    test('url link [text](url)', () {
      final (text, entities) = parseMarkdown('[click](https://example.com)');
      expect(text, equals('click'));
      expect(entities, hasLength(1));
      final e = entities.first as MessageEntityTextUrl;
      expect(e.url, equals('https://example.com'));
    });

    test('multiple entities in one string', () {
      final (text, entities) = parseMarkdown('**bold** and `code`');
      expect(text, equals('bold and code'));
      expect(entities, hasLength(2));
    });

    test('mixed plain and formatted text', () {
      final (text, entities) = parseMarkdown('Hello **world**!');
      expect(text, equals('Hello world!'));
      expect(entities, hasLength(1));
      final e = entities.first as MessageEntityBold;
      expect(e.offset, equals(6));
      expect(e.length, equals(5));
    });
  });

  group('unparseMarkdown', () {
    test('bold entity round-trips', () {
      final (text, entities) = parseMarkdown('**bold**');
      final result = unparseMarkdown(text, entities);
      expect(result, equals('**bold**'));
    });

    test('italic entity round-trips', () {
      final (text, entities) = parseMarkdown('__italic__');
      final result = unparseMarkdown(text, entities);
      expect(result, equals('__italic__'));
    });

    test('inline code round-trips', () {
      final (text, entities) = parseMarkdown('`code`');
      final result = unparseMarkdown(text, entities);
      expect(result, equals('`code`'));
    });

    test('link round-trips', () {
      final (text, entities) = parseMarkdown('[click](https://example.com)');
      final result = unparseMarkdown(text, entities);
      expect(result, equals('[click](https://example.com)'));
    });

    test('empty entities returns plain text', () {
      expect(unparseMarkdown('Hello', []), equals('Hello'));
    });
  });
}
