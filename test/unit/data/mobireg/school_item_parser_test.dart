import 'package:bsharp/data/providers/mobireg/parsers/school_item_parser.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../fixtures/mobireg/fixtures.dart';

const _praiseType = 1;
const _remarkType = 2;

void main() {
  group('parseTestItems', () {
    test('keeps the date part of dateTime and normalises subjects', () {
      final tests = parseTestItems(loadMobiregFixture('tests'));

      expect(tests.first.date, '2026-10-12');
      expect(tests.first.subjectName, 'ear training');
      expect(tests.first.description, isNull);
      expect(tests.last.description, 'rozdziały 1-3');
    });

    test('a payload that is not an object is a FormatException', () {
      expect(() => parseTestItems(<Object>[]), throwsFormatException);
    });

    test('leaves an unknown subject name alone', () {
      final tests = parseTestItems({
        'items': [
          {
            'id': 1,
            'subjectName': 'Próba chóru',
            'dateTime': '2026-09-17 10:00:00',
          },
        ],
      });

      expect(tests.single.subjectName, 'Próba chóru');
    });

    test('leaves an empty subject name empty', () {
      final tests = parseTestItems({
        'items': [
          {'id': 1, 'subjectName': '', 'dateTime': '2026-09-17 10:00:00'},
        ],
      });

      expect(tests.single.subjectName, '');
    });
  });

  group('parseReprimandItems', () {
    test('reads the app API field names', () {
      final reprimands = parseReprimandItems(loadMobiregFixture('reprimands'));

      expect(reprimands.single.date, '2026-10-01');
      expect(reprimands.single.teacherName, 'Agnieszka Nowak');
      expect(reprimands.single.content, 'Rozmawia podczas lekcji');
    });

    test('keeps type 2 as the remark the official app labels Uwaga', () {
      final reprimands = parseReprimandItems(loadMobiregFixture('reprimands'));

      expect(reprimands.single.type, _remarkType);
    });

    test('keeps type 1 as praise', () {
      final reprimands = parseReprimandItems({
        'items': [
          {
            'id': 1,
            'type': _praiseType,
            'date': '2026-10-02',
            'content': 'Wzorowe zachowanie na koncercie',
          },
        ],
      });

      expect(reprimands.single.type, _praiseType);
    });
  });

  group('parseAnnouncements', () {
    test('become bulletins with their read state', () {
      final bulletins = parseAnnouncements(loadMobiregFixture('announcements'));

      expect(bulletins.single.id, 12);
      expect(bulletins.single.isRead, isTrue);
      expect(bulletins.single.content, '<p>Szanowni Państwo</p>');
    });

    test('carry their publication time in local time', () {
      final bulletins = parseAnnouncements(loadMobiregFixture('announcements'));

      expect(
        bulletins.single.date,
        DateTime.parse('2026-09-30T15:09:03+02:00').toLocal(),
      );
      expect(bulletins.single.date.isUtc, isFalse);
    });

    test('a dateTime that is not a date is a FormatException', () {
      expect(
        () => parseAnnouncements({
          'data': [
            {'id': 1, 'title': 'T', 'dateTime': 'wczoraj'},
          ],
        }),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('announcements'),
          ),
        ),
      );
    });

    test('a missing data list is a FormatException', () {
      expect(() => parseAnnouncements({'count': 0}), throwsFormatException);
    });
  });
}
