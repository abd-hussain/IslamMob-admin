/// The made-up files of `docs/trial/`, named in the README, pass the panel's
/// own rules. Otherwise the trial stops at its first step.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/quran_copy.dart';
import 'package:islam_mob_admin/quran_rules.dart';

String text(String name) => File('docs/trial/$name').readAsStringSync();

void main() {
  test('the page lists are complete', () {
    expect(
      readPages(text('surah-pages.json'), surahKeys, 'surah').problem,
      isNull,
    );
    expect(readPages(text('juz-pages.json'), juzKeys, 'juz').problem, isNull);
  });

  test('the cut-off file uploads as a PDF that cannot be counted', () {
    final pdf = text('TEST-ONLY-uncountable.pdf');
    expect(FileKind.pdf.contentTypeOf(pdf.codeUnits), 'application/pdf');
    expect(pdf, contains('TEST ONLY - not a Quran'));
    // The server counts no file that lacks its end mark.
    expect(pdf, isNot(contains('%%EOF')));
  });

  test('the file is a whole PDF that says it is a test', () {
    final pdf = text('TEST-ONLY.pdf');
    expect(FileKind.pdf.contentTypeOf(pdf.codeUnits), 'application/pdf');
    expect(pdf, contains('TEST ONLY - not a Quran'));

    // A PDF reader finds each part by where it starts, counted in bytes.
    final places = RegExp(
      r'^(\d{10}) 00000 n',
      multiLine: true,
    ).allMatches(pdf).map((match) => int.parse(match[1]!)).toList();
    expect(places, hasLength(5));
    for (final (index, place) in places.indexed) {
      expect(pdf.substring(place), startsWith('${index + 1} 0 obj\n'));
    }
    final table = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(pdf)![1]!);
    expect(pdf.substring(table), startsWith('xref\n'));
  });
}
