import 'package:bsharp/data/providers/mobireg/parsers/json_fields.dart';
import 'package:flutter_test/flutter_test.dart';

const _privateName = 'Maria Kowalska';

Matcher _hidesValues() => throwsA(
  isA<FormatException>().having(
    (e) => '${e.source}',
    'source',
    isNot(contains(_privateName)),
  ),
);

void main() {
  final record = <String, dynamic>{'id': 'x', 'name': _privateName};

  test('a bad int field names the keys, not the values', () {
    expect(() => intField(record, 'id', 'users'), _hidesValues());
  });

  test('a bad string field names the keys, not the values', () {
    expect(() => stringField(record, 'missing', 'users'), _hidesValues());
  });

  group('text fields sent as numbers', () {
    final typed = <String, dynamic>{
      'points': 17,
      'fraction': 2.5,
      'empty': '',
      'flag': true,
    };

    test('a required text field reads a number as its text', () {
      expect(stringField(typed, 'points', 'marks'), '17');
      expect(stringField(typed, 'fraction', 'marks'), '2.5');
    });

    test('a required text field still rejects other types', () {
      expect(() => stringField(typed, 'flag', 'marks'), throwsFormatException);
      expect(
        () => stringField(typed, 'missing', 'marks'),
        throwsFormatException,
      );
    });

    test('an optional text field keeps a number instead of dropping it', () {
      expect(optionalStringField(typed, 'points'), '17');
    });

    test('a nullable text field keeps empty text and reads numbers', () {
      expect(nullableStringField(typed, 'empty', 'mail'), '');
      expect(nullableStringField(typed, 'points', 'mail'), '17');
      expect(nullableStringField(typed, 'missing', 'mail'), isNull);
    });

    test('a nullable text field rejects other types', () {
      expect(
        () => nullableStringField(typed, 'flag', 'mail'),
        throwsFormatException,
      );
    });

    test('an optional text field is absent when missing or empty', () {
      expect(optionalStringField(typed, 'missing'), isNull);
      expect(optionalStringField(typed, 'empty'), isNull);
    });
  });

  test('a non-list view names its type, not its content', () {
    expect(() => objectsOf(record, 'users'), _hidesValues());
  });

  test('a non-object item names its type, not its content', () {
    expect(() => objectsOf([_privateName], 'users'), _hidesValues());
  });
}
