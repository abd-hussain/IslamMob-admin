import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/quran_copy.dart';
import 'package:islam_mob_admin/quran_page_check.dart';

import 'pretend_server.dart';
import 'quran_edit_test.dart' hide main;

const lastSurah = 'Surah 114 (An-Nas) starts on page 601.';
const unknown = 'Could not read the PDF page count';
// The server's own words, from `docs/api.md` section 5.
const refusal =
    'A start page is past the end of the PDF, which has 600 pages';

Map<String, Object?> startsAt(int page, {int? count = 600}) =>
    copyJson('one', pageCount: count)
      ..['sorah_to_page_numbers'] = {
        for (final key in surahKeys) key: 1,
        surahKeys.last: page,
      };

void expectBlocked(WidgetTester tester) {
  final button = tester.widget<SegmentedButton<String>>(
    find.byType(SegmentedButton<String>),
  );
  expect(button.segments.first.enabled, isFalse);
  expect(button.selected, isNot(contains('passed')));
  expect(button.segments.last.enabled, isTrue);
}

Future<void> tick(WidgetTester tester) =>
    tap(tester, find.byKey(const Key('pages-checked')));

void main() {
  test('uses Quran order and names the first bad entry in each list', () {
    final count = readPdfCount({'page_count': 9});
    final warning = pageWarning(
      count,
      {'quranSorahName114': 21, 'quranSorahName18': 10, 'quranSorahName1': 9},
      {'30': 20, '2': 11},
    );
    expect(warning, contains('Surah 18 (Al-Kahf) starts on page 10.'));
    expect(warning, contains('Juz 2 starts on page 11.'));
    expect(warning, contains('PDF ends on page 9.'));
    expect(pageWarning(count, {'quranSorahName1': 9}, {'1': 9}), isNull);
  });

  test('only an explicit null allows the manual check', () {
    for (final pdf in [
      {},
      for (final invalid in [0, -1, 0.5, '600', true]) {'page_count': invalid},
    ]) {
      final count = readPdfCount(pdf);
      expect(count.pages, isNull);
      expect(count.manual, isFalse);
      expect(pageWarning(count, {}, {}), contains('Passed is off'));
    }
  });

  testWidgets('copy and edit follow corrections and new or repeated uploads', (
    tester,
  ) async {
    final server = serverWith([startsAt(601)]);
    await open(tester, server, size: const Size(1280, 800));
    await press(tester, 'Example Mushaf');
    expect(find.textContaining(lastSurah), findsOneWidget);
    expect(find.textContaining('PDF ends on page 600.'), findsOneWidget);
    await press(tester, 'Edit');
    expect(find.textContaining(lastSurah), findsOneWidget);
    final valid = startsAt(600)['sorah_to_page_numbers'];
    await type(tester, 'surahs', jsonEncode(valid));
    expect(find.textContaining(lastSurah), findsNothing);
    expect(find.textContaining('Passed is off'), findsNothing);

    server.answers[files] = () =>
        reply(200, {'name': uploaded(1, 'pdf'), 'page_count': 599});
    await choose(tester, 'pdf', pdf);
    expect(find.textContaining('Surah 114 (An-Nas)'), findsOneWidget);
    expect(find.textContaining('Juz 30 starts on page 600.'), findsOneWidget);
    expect(find.textContaining('PDF ends on page 599.'), findsOneWidget);
    server.answers[files] = () =>
        reply(201, {'name': uploaded(2, 'pdf'), 'page_count': null});
    await choose(tester, 'pdf', pdf);
    expect(find.textContaining('PDF ends on page 599.'), findsNothing);
    expect(find.textContaining(unknown), findsOneWidget);
  });

  testWidgets('a bad middle entry shows both errors and cannot be saved', (
    tester,
  ) async {
    final server = serverWith([copyJson('one')]);
    await openEdit(tester, server);
    final pages = jsonDecode(typed(tester, 'surahs')) as Map;
    pages['quranSorahName18'] = 601;
    await type(tester, 'surahs', jsonEncode(pages));
    expect(find.textContaining('Surah 18 (Al-Kahf)'), findsOneWidget);
    expect(find.textContaining('Pages never go back'), findsOneWidget);
    await save(tester);
    expect(server.saved, isEmpty);
  });

  testWidgets('can save a draft past the end and record only Failed', (
    tester,
  ) async {
    final server = serverWith([startsAt(600)]);
    await openEdit(tester, server);
    final invalid = startsAt(601)['sorah_to_page_numbers'];
    await type(tester, 'surahs', jsonEncode(invalid));
    await save(tester);
    expect(server.saved.single as Map, isNot(contains('page_count')));
    await press(tester, 'Record the review');
    expect(find.textContaining(lastSurah), findsOneWidget);
    expectBlocked(tester);
    await tick(tester);
    await press(tester, 'Passed');
    await record(tester);
    expectBlocked(tester);
    expect(find.text('Record Passed'), findsNothing);
    expect(server.sent('POST', '/review'), isEmpty);
    await judge(tester, 'Failed', pages: false);
    await record(tester);
    await yes(tester);
    expect(
      server.sent('POST', '/review').single,
      containsPair('result', 'failed'),
    );
  });

  testWidgets('a lone juz past the end also blocks Passed', (tester) async {
    await openReview(tester, serverWith([copyJson('one', pageCount: 599)]));
    expect(find.textContaining('Juz 30 starts on page 600.'), findsOneWidget);
    expectBlocked(tester);
  });

  testWidgets('opening Edit from the warning protects unfinished reviews', (
    tester,
  ) async {
    final server = serverWith([startsAt(601)]);
    await openReview(tester, server);
    expect(
      find.text('1 start page is past the end of the file'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    await type(tester, 'note', 'Check the last page');
    await press(tester, 'Edit this copy');
    await press(tester, 'Stay');
    expect(typed(tester, 'note'), 'Check the last page');
    await press(tester, 'Edit this copy');
    await yes(tester);
    expect(typed(tester, 'surahs'), contains('601'));
    expect(server.sent('POST', '/review'), isEmpty);
    expect(server.saved, isEmpty);
  });

  testWidgets('a tick alone is asked about before leaving', (tester) async {
    await openReview(tester, serverWith([startsAt(601)]));
    await tickWhole(tester);
    await press(tester, 'Edit this copy');
    expect(find.text('Stay'), findsOneWidget);
  });

  for (final state in ['hidden', 'published']) {
    testWidgets('a $state copy with bad pages offers no edit', (tester) async {
      await openReview(
        tester,
        serverWith([copyJson('one', state: state, pageCount: 599)]),
      );
      expectBlocked(tester);
      expect(find.text('Edit this copy'), findsNothing);
      expect(find.textContaining('All start pages are inside'), findsNothing);
    });
  }

  testWidgets('a missing count stays blocked after checking the box', (
    tester,
  ) async {
    final copy = copyJson('one');
    (copy['pdf'] as Map).remove('page_count');
    await openReview(tester, serverWith([copy]));
    await tick(tester);
    expectBlocked(tester);
    expect(find.textContaining('valid PDF page count'), findsOneWidget);
  });

  testWidgets('null warns and requires the manual check before Passed', (
    tester,
  ) async {
    final server = serverWith([copyJson('one', pageCount: null)]);
    await open(tester, server);
    await press(tester, 'Example Mushaf');
    expect(find.textContaining(unknown), findsOneWidget);
    await press(tester, 'Record the review');
    expect(find.textContaining(unknown), findsOneWidget);
    expectBlocked(tester);
    await tick(tester);
    await judge(tester, 'Passed', pages: false);
    await tick(tester);
    expectBlocked(tester);
    await tick(tester);
    await press(tester, 'Passed');
    await tickWhole(tester);
    await record(tester);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining(unknown),
      ),
      findsOneWidget,
    );
    await yes(tester);
    expect(
      server.sent('POST', '/review').single,
      containsPair('result', 'passed'),
    );
  });

  testWidgets('a new count at the same revision stops confirmation', (
    tester,
  ) async {
    final server = serverWith([startsAt(601, count: 601)]);
    await openReview(tester, server);
    await judge(tester, 'Passed');
    server.hold([startsAt(601)]);
    await record(tester);
    expectBlocked(tester);
    expect(find.textContaining(lastSurah), findsOneWidget);
    expect(pagesTicked(tester), isFalse);
    expect(wholeTicked(tester), isFalse);
    expect(find.text('Record Passed'), findsNothing);
    expect(server.sent('POST', '/review'), isEmpty);
  });

  testWidgets('the server refuses by its own rule, and nothing is saved', (
    tester,
  ) async {
    final server = serverWith([startsAt(601, count: 601)]);
    await openReview(tester, server);
    await judge(tester, 'Passed');
    await record(tester);
    // The file is counted differently while the panel asks.
    server.hold([startsAt(601)]);
    await yes(tester);
    expectBlocked(tester);
    expect(find.textContaining(refusal), findsOneWidget);
    expect(find.textContaining(lastSurah), findsOneWidget);
    expect(server.copies['one']!['review'], isNull);
    expect(server.copies['one']!['revision'], 3);
  });

  for (final reading in ['changed', 'the same', 'unavailable']) {
    testWidgets('409 clears Passed and keeps the reason, reading $reading', (
      tester,
    ) async {
      final server = serverWith([startsAt(601, count: 601)]);
      server.answers[review('one')] = () {
        if (reading == 'changed') server.hold([startsAt(601)]);
        if (reading == 'unavailable') server.answers[list] = () => reply(503);
        return reply(409, {'detail': refusal});
      };
      await openReview(tester, server);
      await judge(tester, 'Passed', note: 'Keep this');
      await record(tester);
      await yes(tester);
      expectBlocked(tester);
      expect(find.textContaining(refusal), findsOneWidget);
      expect(find.textContaining('server refused Passed'), findsOneWidget);
      if (reading == 'changed') {
        expect(find.textContaining(lastSurah), findsOneWidget);
      }
      expect(typed(tester, 'note'), 'Keep this');
      expect(pagesTicked(tester), isFalse);
      expect(wholeTicked(tester), isFalse);
      expect(server.sent('POST', '/review'), hasLength(1));
    });
  }

  for (final (action, state) in [
    ('Publish', 'checked'),
    ('Republish', 'hidden'),
  ]) {
    Map<String, Object?> reviewed(int page, {int? count = 600}) =>
        startsAt(page, count: count)
          ..['state'] = state
          // A hidden copy was published once; a checked one never was.
          ..['published_at'] = state == 'hidden' ? '2026-12-28T12:05:00Z' : null
          ..['review'] = passed;

    Finder inDialog(String words) => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.textContaining(words),
    );

    Future<void> ask(WidgetTester tester, PretendServer server) async {
      await open(tester, server);
      await press(tester, 'Example Mushaf');
      await press(tester, action);
    }

    // A copy that was published cannot be edited, so the way out differs.
    final way = state == 'checked'
        ? 'Cancel, then correct the file or the start pages.'
        : 'Cancel. This copy cannot be edited: save a corrected copy, and '
              'withdraw this one.';

    /// Publishing is not a review: the question never speaks of one.
    void expectNoReviewWords() {
      expect(inDialog('Passed'), findsNothing);
      expect(inDialog('review box'), findsNothing);
    }

    testWidgets('$action confirmation warns about a page past the end', (
      tester,
    ) async {
      final server = serverWith([reviewed(601)]);
      await ask(tester, server);
      expect(
        inDialog('$lastSurah The PDF ends on page 600. $way'),
        findsOneWidget,
      );
      expectNoReviewWords();
      await press(tester, 'Cancel');
      expect(server.sent('POST', '/publish'), isEmpty);
    });

    testWidgets('$action confirmation warns about an uncounted PDF', (
      tester,
    ) async {
      final server = serverWith([reviewed(600, count: null)]);
      await ask(tester, server);
      expect(inDialog(unknown), findsOneWidget);
      expect(inDialog('checked against the PDF by hand'), findsOneWidget);
      expectNoReviewWords();
      // It warns and asks; it does not block.
      await yes(tester);
      expect(server.sent('POST', '/publish'), hasLength(1));
    });

    testWidgets('$action confirmation says when no count was sent', (
      tester,
    ) async {
      final copy = reviewed(600);
      (copy['pdf'] as Map).remove('page_count');
      final server = serverWith([copy]);
      await ask(tester, server);
      expect(inDialog('Cancel and reload.'), findsOneWidget);
      expectNoReviewWords();
      await press(tester, 'Cancel');
      expect(server.sent('POST', '/publish'), isEmpty);
    });

    testWidgets('$action confirmation has no warning when pages fit', (
      tester,
    ) async {
      final server = serverWith([reviewed(600)]);
      await ask(tester, server);
      expect(inDialog('PDF ends on page'), findsNothing);
      expect(inDialog('page count'), findsNothing);
      await yes(tester);
      expect(server.sent('POST', '/publish'), hasLength(1));
    });

    testWidgets('$action warns from the fresh count, not the shown one', (
      tester,
    ) async {
      final server = serverWith([reviewed(601, count: 601)]);
      await open(tester, server);
      await press(tester, 'Example Mushaf');
      server.hold([reviewed(601)]);
      await press(tester, action);
      expect(inDialog(lastSurah), findsOneWidget);
    });

    testWidgets('$action sends nothing if the count changes after asking', (
      tester,
    ) async {
      final server = serverWith([reviewed(601, count: 601)]);
      await ask(tester, server);
      expect(inDialog(lastSurah), findsNothing);
      server.hold([reviewed(601)]);
      await yes(tester);
      expect(server.sent('POST', '/publish'), isEmpty);
      expect(find.textContaining('page count changed'), findsOneWidget);
      await press(tester, 'Try again');
      expect(inDialog(lastSurah), findsOneWidget);
    });
  }
}
