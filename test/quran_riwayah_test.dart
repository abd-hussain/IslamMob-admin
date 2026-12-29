/// The riwayah of a Quran copy (`docs/api.md`, section 5): typed by the founder,
/// never filled in, and of a published copy changed only while it is hidden.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/quran_copy.dart';

import 'pretend_server.dart';
import 'quran_edit_test.dart' hide main;

const hafs = 'رواية حفص عن عاصم';
const warsh = 'رواية ورش عن نافع';

Future<void> openCopy(
  WidgetTester tester,
  PretendServer server, {
  String name = 'Example Mushaf',
}) async {
  await open(tester, server);
  await press(tester, name);
}

Future<void> openRiwayah(WidgetTester tester, PretendServer server) async {
  await openCopy(tester, server);
  await press(tester, 'Edit the riwayah');
}

/// A copy taken over from Firebase and hidden since: no description, no preview.
Map<String, Object?> imported({String? riwayah}) => copyJson(
  'Madinah.v2',
  state: 'hidden',
  language: 'ar',
  description: '',
  preview: null,
  riwayah: riwayah,
);

void main() {
  test('a blank riwayah is read as not entered', () {
    for (final blank in [null, '', '   ']) {
      final copy = QuranCopy.fromJson({
        ...copyJson('one'),
        'riwayah': blank,
      });
      expect(copy.riwayah, isNull);
    }
    // A server without the field would refuse it in a save: not half read.
    expect(
      () => QuranCopy.fromJson(copyJson('one')..remove('riwayah')),
      throwsFormatException,
    );
  });

  group('a new copy', () {
    testWidgets('starts with an empty riwayah, and shows it as not entered', (
      tester,
    ) async {
      final server = serverWith();
      await openForm(tester, server);
      expect(typed(tester, 'riwayah'), '');
      await fill(tester);

      await save(tester);

      expect((server.sent('PUT', 'new_copy').single! as Map)['riwayah'], isNull);
      expect(find.text('Not entered'), findsOneWidget);
    });

    testWidgets('sends the typed riwayah, and shows it and the size', (
      tester,
    ) async {
      final server = serverWith();
      await openForm(tester, server);
      await fill(tester);
      await type(tester, 'riwayah', '  $hafs ');

      await save(tester);

      expect((server.sent('PUT', 'new_copy').single! as Map)['riwayah'], hafs);
      expect(find.text(hafs), findsOneWidget);
      expect(tester.widget<Text>(find.text(hafs)).textDirection,
          TextDirection.rtl);
      // The size the server counted.
      expect(find.text('2 KB'), findsOneWidget);
      expect(find.text('Not entered'), findsNothing);
    });

    testWidgets('sends spaces alone as not entered, never as text', (
      tester,
    ) async {
      final server = serverWith();
      await openForm(tester, server);
      await fill(tester);
      await type(tester, 'riwayah', '   ');

      await save(tester);

      expect((server.sent('PUT', 'new_copy').single! as Map)['riwayah'], isNull);
    });

    testWidgets('takes 100 characters and not 101', (tester) async {
      final server = serverWith();
      await openForm(tester, server);
      await fill(tester);
      await type(tester, 'riwayah', 'r' * 101);
      expect(find.textContaining('at most 100'), findsOneWidget);
      server.requests.clear();

      await save(tester);

      expect(server.requests, isEmpty);
      expect(find.text('Nothing was sent. Check: Riwayah.'), findsOneWidget);

      await type(tester, 'riwayah', 'r' * 100);
      await save(tester);
      expect(server.copies['new_copy']!['riwayah'], 'r' * 100);
    });
  });

  group('a draft', () {
    testWidgets('starts with what is saved and keeps it on another change', (
      tester,
    ) async {
      final server = serverWith([copyJson('one', riwayah: hafs)]);
      await openEdit(tester, server);
      expect(typed(tester, 'riwayah'), hafs);
      await type(tester, 'name', 'Better name');

      await save(tester);

      expect(server.copies['one']!['riwayah'], hafs);
    });

    testWidgets('a cleared riwayah is sent as null, after asking', (
      tester,
    ) async {
      final server = serverWith([
        copyJson('one', state: 'checked', review: passed, riwayah: hafs),
      ]);
      await openEdit(tester, server);
      await type(tester, 'riwayah', '');

      await save(tester);
      expect(find.textContaining('removes the recorded review'), findsWidgets);
      await yes(tester);

      expect((server.sent('PUT', 'one').single! as Map)['riwayah'], isNull);
      expect(server.copies['one']!['state'], 'draft');
      expect(find.text('Not entered'), findsOneWidget);
    });
  });

  group('a published copy', () {
    testWidgets('cannot be changed, and says to hide it first', (tester) async {
      await openCopy(
        tester,
        serverWith([copyJson('one', state: 'published', review: passed)]),
      );

      expect(find.text('Edit the riwayah'), findsNothing);
      expect(find.text('Edit'), findsNothing);
      expect(
        find.textContaining('To enter or change the riwayah, hide the copy'),
        findsOneWidget,
      );
    });

    testWidgets('keeps its riwayah when moved', (tester) async {
      final server = serverWith([
        copyJson('one', state: 'published', review: passed, riwayah: hafs),
      ]);
      await openCopy(tester, server);
      await press(tester, 'Move');
      await type(tester, 'position', '4');
      await tap(tester, find.byKey(const Key('continue-action')));
      await yes(tester);

      expect((server.sent('PUT', 'one').single! as Map)['riwayah'], hafs);
      expect(server.copies['one']!['position'], 4);
      expect(server.copies['one']!['review'], passed);
    });
  });

  testWidgets('a withdrawn copy offers no change', (tester) async {
    await openCopy(
      tester,
      serverWith([copyJson('one', state: 'withdrawn', riwayah: hafs)]),
    );

    expect(find.text(hafs), findsOneWidget);
    expect(find.text('Edit the riwayah'), findsNothing);
    expect(find.textContaining('To enter or change'), findsNothing);
  });

  group('a hidden copy', () {
    testWidgets('gets its riwayah with the other eight fields unchanged', (
      tester,
    ) async {
      final server = serverWith([imported()]);
      await openRiwayah(tester, server);
      expect(find.text('IslamMob Admin · Edit the riwayah'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(typed(tester, 'riwayah'), '');
      final before = QuranCopy.fromJson(imported()).content;

      await type(tester, 'riwayah', warsh);
      await save(tester);

      // Nothing to remove, so nothing to ask.
      expect(server.sent('PUT', 'Madinah.v2'), [
        {...before, 'riwayah': warsh},
      ]);
      expect(find.text('Saved Madinah.v2.'), findsOneWidget);
      expect(find.text(warsh), findsOneWidget);
    });

    testWidgets('asks before the review goes, and then is not republished', (
      tester,
    ) async {
      final server = serverWith([
        copyJson('one', state: 'hidden', review: passed, riwayah: hafs),
      ]);
      await openCopy(tester, server);
      expect(find.text('Republish'), findsOneWidget);
      await press(tester, 'Edit the riwayah');
      await type(tester, 'riwayah', warsh);
      server.requests.clear();

      await save(tester);
      expect(find.text('DEVELOPMENT · one'), findsOneWidget);
      expect(find.textContaining('The copy stays hidden.'), findsOneWidget);
      expect(find.textContaining('back to draft'), findsNothing);
      await press(tester, 'Cancel');
      expect(server.requests, isEmpty);

      await save(tester);
      await yes(tester);

      expect(server.copies['one']!['riwayah'], warsh);
      expect(server.copies['one']!['state'], 'hidden');
      expect(find.text('Not reviewed'), findsOneWidget);
      expect(find.text('Republish'), findsNothing);
      expect(find.text('Record the review'), findsOneWidget);
    });

    testWidgets('can have a wrong riwayah cleared', (tester) async {
      final server = serverWith([imported(riwayah: hafs)]);
      await openRiwayah(tester, server);
      await type(tester, 'riwayah', ' ');

      await save(tester);

      expect(server.copies['Madinah.v2']!['riwayah'], isNull);
      expect(find.text('Not entered'), findsOneWidget);
    });

    testWidgets('sends nothing unchanged, or too long', (tester) async {
      final server = serverWith([imported()]);
      await openRiwayah(tester, server);
      server.requests.clear();

      await save(tester);
      expect(
        find.text('Nothing changed, so nothing was sent.'),
        findsOneWidget,
      );
      await type(tester, 'riwayah', 'r' * 101);
      await save(tester);
      expect(find.text('Nothing was sent. Check: Riwayah.'), findsOneWidget);
      expect(server.requests, isEmpty);
    });

    for (final (state, says) in [
      ('published', 'Hide it before changing its riwayah.'),
      ('withdrawn', 'withdrawn meanwhile'),
    ]) {
      testWidgets('that was $state meanwhile is not changed', (tester) async {
        final server = serverWith([imported()]);
        await openRiwayah(tester, server);
        await type(tester, 'riwayah', warsh);
        server.hold([
          {...imported(), 'state': state, 'revision': 4},
        ]);
        server.requests.clear();

        await save(tester);

        expect(count(server, put('Madinah.v2')), 0);
        expect(find.textContaining(says), findsOneWidget);
        expect(typed(tester, 'riwayah'), warsh);
        expect(
          tester.widget<FilledButton>(find.byKey(const Key('save'))).onPressed,
          isNull,
        );
      });
    }

    testWidgets('whose riwayah changed meanwhile is looked at again', (
      tester,
    ) async {
      final server = serverWith([imported()]);
      await openRiwayah(tester, server);
      server.hold([imported(riwayah: hafs)..['revision'] = 4]);
      await type(tester, 'riwayah', warsh);

      await save(tester);

      expect(count(server, put('Madinah.v2')), 0);
      expect(find.textContaining('changed meanwhile'), findsOneWidget);
      expect(typed(tester, 'riwayah'), warsh);
    });

    testWidgets('asks before leaving drops the typed riwayah', (tester) async {
      await openRiwayah(tester, serverWith([imported()]));
      await type(tester, 'riwayah', warsh);

      await tap(tester, find.byType(BackButton));

      expect(find.text('DEVELOPMENT · Madinah.v2'), findsOneWidget);
      await press(tester, 'Stay');
      expect(typed(tester, 'riwayah'), warsh);
    });
  });

  group('the review page', () {
    testWidgets('shows the riwayah that the result is for', (tester) async {
      await openReview(tester, serverWith([copyJson('one', riwayah: hafs)]));

      expect(find.text(hafs), findsOneWidget);
      expect(find.textContaining('Entering a riwayah later'), findsNothing);
    });

    testWidgets('says when none is entered', (tester) async {
      await openReview(tester, serverWith([copyJson('one')]));

      expect(find.text('Not entered'), findsOneWidget);
      expect(find.textContaining('Entering a riwayah later'), findsOneWidget);
    });

    testWidgets('records nothing when the riwayah changed meanwhile', (
      tester,
    ) async {
      final server = serverWith([copyJson('one', riwayah: hafs)]);
      await openReview(tester, server);
      await judge(tester, 'Passed');
      // Same revision, as for a copy deleted and added again.
      server.hold([copyJson('one', riwayah: warsh)]);

      await record(tester);

      expect(count(server, review('one')), 0);
      expect(find.text(warsh), findsOneWidget);
    });
  });
}
