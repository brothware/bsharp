import 'package:bsharp/data/providers/mobireg/mobireg_message_handler.dart';
import 'package:flutter_test/flutter_test.dart';

const _folder = 'inbox';
const _messageId = 7;

Map<String, dynamic> _message({Object? id = _messageId, Object? date}) {
  return {
    'id': id,
    'subject': 'Wycieczka',
    'author': {'name': 'Agnieszka Nowak'},
    'date': date ?? '2026-10-01T12:30:00Z',
    'content': 'Szczegóły w załączniku',
    'stared': true,
    'recipients': [
      {'name': 'Jan Kowalski', 'roleName': 'rodzic', 'read_at': null},
    ],
  };
}

void main() {
  group('parsePocztaMessages', () {
    test('parses a well-formed list', () {
      final messages = parsePocztaMessages([_message()], _folder);

      expect(messages.single.id, _messageId);
      expect(messages.single.title, 'Wycieczka');
      expect(messages.single.senderName, 'Agnieszka Nowak');
      expect(messages.single.isStarred, isTrue);
      expect(messages.single.isRead, isFalse);
      expect(messages.single.recipients.single.role, 'parent');
    });

    test('the list text is only a preview, never the body', () {
      final message = parsePocztaMessages([_message()], _folder).single;

      expect(message.preview, 'Szczegóły w załączniku');
      expect(message.content, isNull);
    });

    test('keeps optional fields optional', () {
      final messages = parsePocztaMessages([
        {'id': 1, 'date': '2026-10-01T12:30:00Z'},
      ], _folder);

      expect(messages.single.title, '');
      expect(messages.single.senderName, '');
      expect(messages.single.recipients, isEmpty);
    });

    test('an item that is not an object is a FormatException', () {
      expect(
        () => parsePocztaMessages(['x'], _folder),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('poczta inbox'),
          ),
        ),
      );
    });

    test('a missing id is a FormatException', () {
      expect(
        () => parsePocztaMessages([_message(id: null)], _folder),
        throwsFormatException,
      );
    });

    test('a failure does not carry the mail content', () {
      expect(
        () => parsePocztaMessages([_message(id: null)], _folder),
        throwsA(
          isA<FormatException>().having(
            (e) => '${e.source}',
            'source',
            isNot(contains('Szczegóły')),
          ),
        ),
      );
    });

    test('reads text fields sent as numbers as text', () {
      final message = parsePocztaMessages([
        {
          ..._message(),
          'subject': 2026,
          'content': 17,
          'author': {'name': 5},
          'recipients': [
            {'name': 6, 'read_at': null},
          ],
        },
      ], _folder).single;

      expect(message.title, '2026');
      expect(message.preview, '17');
      expect(message.senderName, '5');
      expect(message.recipients.single.name, '6');
    });

    test('a subject that is not text is a FormatException', () {
      expect(
        () => parsePocztaMessages([
          {
            ..._message(),
            'subject': {'text': 'Wycieczka'},
          },
        ], _folder),
        throwsA(
          isA<FormatException>().having(
            (e) => '${e.source}',
            'source',
            isNot(contains('Wycieczka')),
          ),
        ),
      );
    });

    test('an unreadable date is a FormatException', () {
      expect(
        () => parsePocztaMessages([_message(date: 'jutro')], _folder),
        throwsFormatException,
      );
    });
  });

  group('parsePocztaMessageDetail', () {
    test('reads a body and attachment name sent as numbers as text', () {
      final detail = parsePocztaMessageDetail({
        'id': _messageId,
        'content': 17,
        'files': [
          {'name': 2026, 'url': 'https://example.com/f', 'size': 10},
        ],
      });

      expect(detail.content, '17');
      expect(detail.files!.single.name, '2026');
    });

    test('a body that is not text is a FormatException', () {
      expect(
        () => parsePocztaMessageDetail({
          'id': _messageId,
          'content': ['x'],
        }),
        throwsFormatException,
      );
    });
  });
}
