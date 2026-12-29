/// Every rule of `docs/api.md`, section 5, that the panel checks before it
/// sends anything.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/quran_copy.dart';
import 'package:islam_mob_admin/quran_rules.dart';

import 'pretend_server.dart';

Map<String, Object?> surahs() => {
  for (final (index, key) in surahKeys.indexed) key: index + 1,
};

String? problemWith(Object? list, [List<String>? keys]) => readPages(
  list is String ? list : jsonEncode(list),
  keys ?? surahKeys,
  'surah',
).problem;

void main() {
  test('a new id: 3 to 40 of a-z 0-9 _ -, and unused', () {
    final all = [QuranCopy.fromJson(copyJson('taken'))];
    for (final id in ['abc', 'a-b_c', '1st', 'a' * 40]) {
      expect(newIdProblem(id, all), isNull, reason: id);
    }
    for (final id in [
      '',
      'ab',
      'a' * 41,
      '_abc',
      '-abc',
      'Abc',
      'a.b',
      'a b',
      'a/b',
      '../x',
      'abc\n',
      'مصحف',
    ]) {
      expect(newIdProblem(id, all), contains('3 to 40'), reason: id);
    }
    expect(newIdProblem('taken', all), contains('already used'));
  });

  test('name and description: not empty, not only spaces, not too long', () {
    expect(textProblem('The name', 'م' * 100, nameLength), isNull);
    // One character for the server, two units for Dart.
    expect(textProblem('The name', '𝔸' * 100, nameLength), isNull);
    expect(
      textProblem('The name', 'a' * 101, nameLength),
      contains('at most 100'),
    );
    for (final empty in ['', '   ', '\n\t']) {
      expect(textProblem('The name', empty, nameLength), contains('needed'));
    }
    for (final unsavable in ['a\u0000b', 'a\uD800']) {
      expect(
        textProblem('The name', unsavable, nameLength),
        contains('cannot save'),
      );
    }
  });

  test('a note: up to 500 characters, may be empty', () {
    expect(noteProblem(''), isNull);
    expect(noteProblem('n' * 500), isNull);
    expect(noteProblem('n' * 501), contains('500'));
    expect(noteProblem('\u0000'), isNotNull);
  });

  test('a riwayah: up to 100 characters, may be empty', () {
    expect(riwayahProblem(''), isNull);
    expect(riwayahProblem('   '), isNull);
    expect(riwayahProblem('م' * 100), isNull);
    expect(riwayahProblem('م' * 101), contains('100'));
    expect(riwayahProblem('a\u0000b'), isNotNull);
  });

  test('a position: a whole number from 1 to 1000', () {
    expect(positionFrom('1'), 1);
    expect(positionFrom('1000'), 1000);
    for (final wrong in ['', '0', '1001', '-1', '+1', '1.0', 'x', '١', '1e2']) {
      expect(positionFrom(wrong), isNull, reason: wrong);
    }
  });

  test('a day: real, as YYYY-MM-DD, not after tomorrow (UTC)', () {
    final now = DateTime.utc(2026, 12, 31, 23);
    for (final day in ['2026-12-31', '2027-01-01', '2024-02-29', '2020-01-01']) {
      expect(dateProblem(day, now), isNull, reason: day);
    }
    expect(dateProblem('2027-01-02', now), contains('after tomorrow'));
    for (final wrong in [
      '',
      '2026-2-3',
      '31-12-2026',
      '2026/12/31',
      '2026-02-30',
      '2026-13-01',
      '2026-00-10',
      '0000-01-01',
      '2026-12-31T10:00',
    ]) {
      expect(dateProblem(wrong, now), contains('year-month-day'), reason: wrong);
    }
  });

  group('a page list', () {
    test('gives every page, in the order of the keys', () {
      final read = readPages(
        jsonEncode(Map.fromEntries(surahs().entries.toList().reversed)),
        surahKeys,
        'surah',
      );
      expect(read.problem, isNull);
      expect(read.pages!.keys, surahKeys);
      expect(read.pages!.values.last, 114);
    });

    test('may start several surahs on one page', () {
      expect(problemWith({for (final key in surahKeys) key: 7}), isNull);
    });

    test('takes the juz keys 1 to 30', () {
      final juz = {for (final key in juzKeys) key: int.parse(key) * 20};
      expect(problemWith(juz, juzKeys), isNull);
      expect(problemWith(surahs(), juzKeys), contains('Missing: 1, 2, 3'));
    });

    for (final (what, list, says) in <(String, Object?, String)>[
      ('nothing', '  ', 'Paste the surah list.'),
      ('not JSON', '{"quranSorahName1": 1,}', 'This is not JSON'),
      ('a plain list', [1, 2], 'Paste one list in braces'),
      (
        'a number in quotes',
        {...surahs(), 'quranSorahName2': '2'},
        '"quranSorahName2": write the page number without quotes.',
      ),
      (
        'no number',
        {...surahs(), 'quranSorahName2': null},
        '"quranSorahName2" has no page number.',
      ),
      (
        'a list in the list',
        {...surahs(), 'quranSorahName2': <int>[]},
        '"quranSorahName2" has no page number.',
      ),
      (
        'page 0',
        {...surahs(), 'quranSorahName1': 0},
        '"quranSorahName1": 0 is not a page.',
      ),
      (
        'a page that goes back',
        {...surahs(), 'quranSorahName3': 1},
        '"quranSorahName3" is on page 1, before "quranSorahName2" on page 2.',
      ),
      (
        'a missing surah',
        surahs()..remove('quranSorahName5'),
        'Missing: quranSorahName5.',
      ),
      (
        'many missing',
        {'quranSorahName1': 1},
        'quranSorahName3, quranSorahName4 and 110 more.',
      ),
      (
        'one too many',
        {...surahs(), 'quranSorahName115': 200},
        'Not wanted: quranSorahName115.',
      ),
    ]) {
      test('refuses $what', () => expect(problemWith(list), contains(says)));
    }

    test('refuses a key written twice, which decoding would hide', () {
      final text = jsonEncode(surahs()).replaceFirst(
        '"quranSorahName1":1',
        '"quranSorahName1":1,"quranSorahName1":1',
      );
      expect(problemWith(text), '"quranSorahName1" is in the list twice.');
    });

    test('refuses 2.0 and 2e0 as written, also where they decode whole', () {
      for (final page in ['2.0', '2e0', '-2']) {
        final text = jsonEncode(
          surahs(),
        ).replaceFirst('"quranSorahName2":2', '"quranSorahName2": $page');
        expect(problemWith(text), contains('"quranSorahName2"'), reason: page);
      }
    });

    test('says which line is broken', () {
      for (final (text, line) in [
        ('{\n"a": 1,\n"b" 2\n}', 3), // no colon
        ('{\n"a": 1\n"b": 2\n}', 3), // no comma
        ('{\n"a": 1,\n}', 3), // a comma too many
        ('{\n"a": 1,\n"b: 2\n}', 3), // a quote not closed
        ('{\n"a": 1,\n"b": 2', 3), // no closing brace
        ('"a": 1', 1), // no opening brace
        ('{"a": 1}\n}', 2), // a brace too many
      ]) {
        expect(problemWith(text), endsWith('near line $line.'), reason: text);
      }
    });
  });

  test('a file is told by its content, as the server does', () {
    final pdf = '%PDF-1.7'.codeUnits;
    const jpeg = [0xFF, 0xD8, 0xFF, 0xE0];
    const png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    final webp = [...'RIFF'.codeUnits, 1, 2, 3, 4, ...'WEBP'.codeUnits];

    expect(FileKind.pdf.contentTypeOf(pdf), 'application/pdf');
    expect(FileKind.preview.contentTypeOf(jpeg), 'image/jpeg');
    expect(FileKind.preview.contentTypeOf(png), 'image/png');
    expect(FileKind.preview.contentTypeOf(webp), 'image/webp');

    expect(FileKind.preview.contentTypeOf(pdf), isNull);
    expect(FileKind.pdf.contentTypeOf(png), isNull);
    for (final other in [<int>[], 'GIF89a'.codeUnits, 'RIFF1234WAVE'.codeUnits]) {
      expect(FileKind.pdf.contentTypeOf(other), isNull);
      expect(FileKind.preview.contentTypeOf(other), isNull);
    }
  });
}
