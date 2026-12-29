import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/frame.dart';
import 'package:islam_mob_admin/main.dart';
import 'package:islam_mob_admin/quran_copies.dart';
import 'package:islam_mob_admin/quran_copy.dart';
import 'package:islam_mob_admin/transport.dart';

import 'pretend_server.dart';

const list = 'GET /v1/admin/mushafs';

String hash(String digit) => digit * 64;

/// A copy object with every field, as in `docs/api.md` section 5. The file
/// addresses point elsewhere on purpose: the panel must not follow them.
Map<String, Object?> copyJson(
  String id, {
  String state = 'draft',
  String name = 'Example Mushaf',
  String description = 'Short description',
  String language = 'en',
  int position = 1,
  String file = '1',
  String? preview = 'a',
  Map<String, Object?>? review,
  String? replacedBy,
  bool? replacementComing,
}) {
  final published = !['draft', 'checked'].contains(state);
  return {
    'id': id,
    'name': name,
    'description': description,
    'language': language,
    'preview_url': preview == null
        ? null
        : 'https://elsewhere.example.org/preview.jpg',
    'pdf': {
      'url': 'https://elsewhere.example.org/copy.pdf',
      'size_bytes': 104857600,
      'sha256': hash(file),
    },
    'preview_file': preview == null ? null : '${hash(preview)}.jpg',
    'pdf_file': '${hash(file)}.pdf',
    'sorah_to_page_numbers': {
      for (var n = 1; n <= 114; n++) 'quranSorahName$n': n + 1,
    },
    'juz_to_page_numbers': {for (var n = 1; n <= 30; n++) '$n': n * 20},
    'position': position,
    'hidden': state != 'published',
    'state': state,
    'revision': 3,
    'review': review,
    'published_at': published ? '2026-12-28T12:05:00Z' : null,
    'withdrawn_at': state == 'withdrawn' ? '2026-12-28T12:30:00Z' : null,
    'replaced_by': replacedBy,
    'replacement_coming': replacementComing,
    'updated_at': '2026-12-28T12:00:00Z',
  };
}

const passed = {'result': 'passed', 'date': '2026-12-27', 'note': ''};
const failed = {'result': 'failed', 'date': '2026-12-26', 'note': 'Page 4'};

/// One copy of each state.
List<Map<String, Object?>> everyState() => [
  copyJson('new_one', name: 'Draft copy', position: 1),
  copyJson(
    'checked_one',
    name: 'Checked copy',
    state: 'checked',
    position: 2,
    review: passed,
  ),
  copyJson(
    'live_one',
    name: 'مصحف المدينة',
    language: 'ar',
    state: 'published',
    position: 3,
  ),
  copyJson(
    'hidden_one',
    name: 'Hidden copy',
    state: 'hidden',
    position: 4,
    preview: null,
    review: failed,
  ),
  copyJson(
    'wrong_one',
    name: 'Withdrawn copy',
    state: 'withdrawn',
    position: 5,
    file: '2',
    preview: 'b',
    review: passed,
    replacedBy: 'live_one',
    replacementComing: true,
  ),
];

PretendServer serverWith(List<Map<String, Object?>> copies) =>
    PretendServer()..answers[list] = () => reply(200, {'mushafs': copies});

final opened = <Uri>[];

/// Signs in on a laptop screen and lands on the list.
Future<void> open(WidgetTester tester, PretendServer server) async {
  opened.clear();
  tester.view
    ..physicalSize = const Size(1280, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AdminApp(
      settings: development,
      release: false,
      send: server.send,
      sections: [
        PanelSection(
          title: 'Quran copies',
          icon: Icons.menu_book,
          builder: (context, api) =>
              QuranCopiesPage(api, openTab: opened.add),
        ),
        const PanelSection(title: 'Other', icon: Icons.tune, builder: _other),
      ],
    ),
  );
  await tester.pumpAndSettle();
  await signIn(tester);
}

Widget _other(BuildContext context, Object api) => const SizedBox();

Future<void> signIn(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('email')), email);
  await tester.enterText(find.byKey(const Key('password')), password);
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
}

Future<void> openCopy(WidgetTester tester, String name) async {
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

List<String> pictures(WidgetTester tester) => [
  for (final image in tester.widgetList<Image>(find.byType(Image)))
    (image.image as NetworkImage).url,
];

/// The theme's red, as the page around [finder] has it.
Color errorColor(WidgetTester tester, Finder finder) =>
    Theme.of(tester.element(finder)).colorScheme.error;

String fileAt(String digit, String ending) =>
    'http://localhost:8000/v1/files/${hash(digit)}.$ending';

/// The panel's own letters, from the Flutter that runs the test. The test
/// font is far wider, so it says nothing about what fits a screen.
Future<void> loadRealLetters() async {
  final fonts =
      '${Platform.environment['FLUTTER_ROOT']}'
      '/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final weight in ['Regular', 'Medium', 'Bold']) {
    final bytes = File('$fonts/Roboto-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

void main() {
  group('the list', () {
    testWidgets('has every column, in the server\'s order', (tester) async {
      final server = serverWith(everyState());
      await open(tester, server);

      for (final column in [
        'Position',
        'Preview',
        'Name',
        'ID',
        'Language',
        'Size',
        'State',
        'Review',
        'Updated',
      ]) {
        expect(find.text(column), findsOneWidget, reason: column);
      }
      final table = tester.widget<DataTable>(find.byType(DataTable));
      expect(table.rows.map((row) => row.key), [
        for (final id in [
          'new_one',
          'checked_one',
          'live_one',
          'hidden_one',
          'wrong_one',
        ])
          ValueKey(id),
      ]);
      expect(find.text('checked_one'), findsOneWidget);
      expect(find.text('Arabic'), findsOneWidget);
      expect(find.text('English'), findsNWidgets(4));
      expect(find.text('100.0 MB'), findsNWidgets(5));
      expect(find.text('2026-12-28\n12:00 UTC'), findsNWidgets(5));
      expect(server.requests.last.headers, {
        'Authorization': 'Bearer token-1',
      });
    });

    testWidgets('names every state and review', (tester) async {
      await open(tester, serverWith(everyState()));

      for (final state in CopyState.values) {
        expect(find.text(state.label), findsOneWidget, reason: state.label);
      }
      expect(find.text('Passed\n2026-12-27'), findsNWidgets(2));
      expect(find.text('Failed\n2026-12-26'), findsOneWidget);
      expect(find.text('Not reviewed'), findsNWidgets(2));
      expect(find.textContaining('reads Firebase'), findsOneWidget);
    });

    testWidgets('a published copy without a review is red, a draft is not', (
      tester,
    ) async {
      await open(tester, serverWith(everyState()));

      // In the rows' order: new_one (draft), then live_one (published).
      final texts = tester.widgetList<Text>(find.text('Not reviewed'));
      expect(texts.map((text) => text.style?.color), [
        null,
        errorColor(tester, find.byType(DataTable)),
      ]);
    });

    testWidgets('a preview that fails to load says so', (tester) async {
      // A test answers every picture request with 400.
      await open(tester, serverWith([copyJson('one')]));

      expect(pictures(tester), [fileAt('a', 'jpg')]);
      expect(find.text('Cannot load'), findsOneWidget);

      await openCopy(tester, 'Example Mushaf');

      expect(pictures(tester), [fileAt('a', 'jpg')]);
      expect(find.text('Cannot load'), findsOneWidget);
    });

    testWidgets('takes pictures from the panel\'s own server only', (
      tester,
    ) async {
      await open(tester, serverWith(everyState()));

      expect(pictures(tester), everyElement(fileAt('a', 'jpg')));
      expect(pictures(tester), hasLength(3));
      expect(find.text('No preview'), findsOneWidget);
      // Only the withdrawn copy uses its picture.
      expect(find.text('Not served'), findsOneWidget);
    });

    testWidgets('writes Arabic from the right', (tester) async {
      await open(tester, serverWith(everyState()));

      expect(
        tester.widget<Text>(find.text('مصحف المدينة')).textDirection,
        TextDirection.rtl,
      );
    });

    testWidgets('fits a laptop with the longest names and ids', (tester) async {
      await loadRealLetters();
      await open(
        tester,
        serverWith([
          copyJson('W' * 100, name: 'Long name ' * 10, review: passed),
          ...everyState(),
        ]),
      );

      expect(
        tester.getRect(find.byType(DataTable)).right,
        lessThanOrEqualTo(1280),
      );
    });

    testWidgets('can be scrolled sideways in a narrow window', (tester) async {
      await open(tester, serverWith(everyState()));
      tester.view.physicalSize = const Size(800, 800);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('Updated')).left, greaterThan(800));

      await tester.ensureVisible(find.text('Updated'));
      await tester.pumpAndSettle();

      expect(tester.getRect(find.text('Updated')).right, lessThanOrEqualTo(800));
      expect(find.byType(Scrollbar), findsWidgets);
    });

    testWidgets(
      'has its sideways scrollbar at the bottom of the window, however long',
      (tester) async {
        await open(
          tester,
          serverWith([for (var n = 1; n <= 40; n++) copyJson('copy_$n')]),
        );
        tester.view.physicalSize = const Size(800, 600);
        await tester.pumpAndSettle();
        final left = tester.getRect(find.text('Position')).left;
        final page = tester.getRect(find.byType(QuranCopiesPage));

        // A mouse cannot drag the table itself, so only the scrollbar's thumb
        // can move it.
        await tester.dragFrom(
          page.bottomLeft + const Offset(40, -6),
          const Offset(200, 0),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();

        expect(tester.getRect(find.text('Position')).left, lessThan(left));
      },
      // The founder's laptop. A phone's scrollbar cannot be dragged.
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('Reload reads the list again', (tester) async {
      final server = serverWith([copyJson('one', name: 'Old name')]);
      await open(tester, server);
      server.answers[list] = () => reply(200, {
        'mushafs': [copyJson('one', name: 'New name')],
      });
      server.requests.clear();

      await tester.tap(find.text('Reload'));
      await tester.pumpAndSettle();

      expect(server.routes, [list]);
      expect(find.text('New name'), findsOneWidget);
      expect(find.text('Old name'), findsNothing);
    });

    testWidgets('shows loading, then an error with Retry, then empty', (
      tester,
    ) async {
      final answer = Completer<ApiResponse>();
      final server = PretendServer()..answers[list] = () => answer.future;
      tester.view
        ..physicalSize = const Size(1280, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // The real panel, so that its own list of pages is what is tried.
      await tester.pumpWidget(
        AdminApp(settings: development, release: false, send: server.send),
      );
      await tester.pumpAndSettle();
      await signIn(tester);
      await tester.tap(find.text('Quran copies'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      answer.complete(reply(500));
      await tester.pumpAndSettle();
      expect(
        find.text('The server had a problem (500). Try again.'),
        findsOneWidget,
      );

      server.answers[list] = () => reply(200, {'mushafs': <Object>[]});
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No Quran copies on this server yet.'),
        findsOneWidget,
      );
      expect(find.byType(DataTable), findsNothing);

      server.answers[list] = () => reply(200, {'mushafs': everyState()});
      await tester.tap(find.text('Reload'));
      await tester.pumpAndSettle();
      expect(find.byType(DataTable), findsOneWidget);
    });

    for (final (what, change) in <(String, Map<String, Object?>)>[
      ('an unknown state', {'state': 'archived'}),
      ('a missing name', {'name': null}),
      ('a page that is text', {
        'juz_to_page_numbers': {'1': '1'},
      }),
      ('an unknown review result', {
        'review': {'result': 'maybe', 'date': '2026-12-27', 'note': ''},
      }),
    ]) {
      testWidgets('$what is an error, not a half list', (tester) async {
        await open(
          tester,
          serverWith([copyJson('good'), {...copyJson('bad'), ...change}]),
        );

        expect(find.textContaining('cannot read'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        expect(find.byType(DataTable), findsNothing);
      });
    }
  });

  group('one copy', () {
    testWidgets('shows its preview, facts and page lists', (tester) async {
      await open(tester, serverWith(everyState()));
      await openCopy(tester, 'Checked copy');

      expect(find.text('IslamMob Admin · Quran copy'), findsOneWidget);
      expect(find.text('DEVELOPMENT'), findsOneWidget);
      expect(pictures(tester), [fileAt('a', 'jpg')]);
      for (final words in [
        'Short description',
        'checked_one',
        'Never published. The review passed.',
        '2 (lower is shown first)',
        'Passed on 2026-12-27',
        'Never',
        '2026-12-28 12:00 UTC',
        '3',
        hash('1'),
        'Surah 1: page 2',
        'Surah 114: page 115',
        'Juz 1: page 20',
        'Juz 30: page 600',
      ]) {
        expect(find.text(words), findsOneWidget, reason: words);
      }
      expect(find.textContaining(RegExp(r'^Surah \d+: ')), findsNWidgets(114));
      expect(find.textContaining(RegExp(r'^Juz \d+: ')), findsNWidgets(30));
    });

    testWidgets('opens the PDF from the panel\'s own server', (tester) async {
      await open(tester, serverWith(everyState()));
      await openCopy(tester, 'Checked copy');

      expect(find.text(fileAt('1', 'pdf')), findsOneWidget);
      await tester.tap(find.text('Open the PDF'));

      expect(opened, [Uri.parse(fileAt('1', 'pdf'))]);
    });

    testWidgets('has nothing that changes it, and only reads', (tester) async {
      final server = serverWith(everyState());
      await open(tester, server);
      server.requests.clear();
      await openCopy(tester, 'Checked copy');

      expect(server.routes, [list]);
      // Below the title bar, which has back and Sign out: Reload and Open the
      // PDF, and nothing else.
      expect(
        find.descendant(
          of: find.byType(SelectionArea),
          matching: find.byWidgetPredicate(
            (widget) => widget is ButtonStyleButton,
          ),
        ),
        findsNWidgets(2),
      );
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('shows loading, then an error with Retry', (tester) async {
      final server = serverWith(everyState());
      await open(tester, server);
      final answer = Completer<ApiResponse>();
      server.answers[list] = () => answer.future;
      await tester.tap(find.text('Draft copy'));
      // The spinner never settles: wait for the page to slide in.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      answer.complete(reply(500));
      await tester.pumpAndSettle();
      expect(
        find.text('The server had a problem (500). Try again.'),
        findsOneWidget,
      );

      server.answers[list] = () => reply(200, {'mushafs': everyState()});
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('new_one'), findsOneWidget);
    });

    testWidgets('Reload reads this copy again', (tester) async {
      final server = serverWith([copyJson('one')]);
      await open(tester, server);
      await openCopy(tester, 'Example Mushaf');
      server.answers[list] = () => reply(200, {
        'mushafs': [copyJson('one', state: 'checked', review: passed)],
      });
      server.requests.clear();

      await tester.tap(find.text('Reload'));
      await tester.pumpAndSettle();

      expect(server.routes, [list]);
      expect(find.text('IslamMob Admin · Quran copy'), findsOneWidget);
      expect(find.text('Never published. The review passed.'), findsOneWidget);
      expect(find.text('Passed on 2026-12-27'), findsOneWidget);
    });

    testWidgets('has Sign out, which closes it and ends the token', (
      tester,
    ) async {
      final server = serverWith(everyState());
      await open(tester, server);
      await openCopy(tester, 'Draft copy');
      server.requests.clear();

      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      expect(server.routes, ['GET /health', 'POST /v1/admin/logout']);
      expect(find.byKey(const Key('password')), findsOneWidget);
      expect(find.text('new_one', skipOffstage: false), findsNothing);

      // The next sign-in starts at the list, not on the copy.
      await signIn(tester);

      expect(find.byType(DataTable), findsOneWidget);
      expect(find.text('IslamMob Admin · Quran copy'), findsNothing);
    });

    testWidgets('going back reads the list again', (tester) async {
      final server = serverWith(everyState());
      await open(tester, server);
      await openCopy(tester, 'Checked copy');
      server.requests.clear();

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(server.routes, [list]);
      expect(find.byType(DataTable), findsOneWidget);
    });

    testWidgets('a note and a missing page are shown', (tester) async {
      final copy = copyJson('hidden_one', state: 'hidden', review: failed);
      (copy['juz_to_page_numbers']! as Map).remove('7');
      await open(tester, serverWith([copy]));
      await openCopy(tester, 'Example Mushaf');

      expect(find.text('Failed on 2026-12-26'), findsOneWidget);
      expect(find.text('Page 4'), findsOneWidget);
      expect(find.text('Juz 7: missing'), findsOneWidget);
      expect(find.text('2026-12-28 12:05 UTC'), findsOneWidget);
    });

    testWidgets('a published copy without a review is red, a draft is not', (
      tester,
    ) async {
      await open(tester, serverWith(everyState()));
      await openCopy(tester, 'Draft copy');

      expect(
        tester.widget<Text>(find.text('Not reviewed')).style?.color,
        isNull,
      );

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await openCopy(tester, 'مصحف المدينة');

      final warning = find.textContaining('Not reviewed. It is published');
      expect(
        tester.widget<Text>(warning).style?.color,
        errorColor(tester, warning),
      );
    });

    testWidgets('an imported one says it was never reviewed', (tester) async {
      await open(
        tester,
        serverWith([
          copyJson(
            'imported',
            state: 'published',
            description: '',
            preview: null,
          ),
        ]),
      );
      await openCopy(tester, 'Example Mushaf');

      expect(find.textContaining('taken over from Firebase'), findsOneWidget);
      expect(find.text('No description'), findsOneWidget);
      expect(find.text('No preview'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('a withdrawn one has no files and says what phones hear', (
      tester,
    ) async {
      await open(tester, serverWith(everyState()));
      await openCopy(tester, 'Withdrawn copy');

      expect(find.text('2026-12-28 12:30 UTC'), findsOneWidget);
      expect(find.text('Replaced by live_one (Published)'), findsOneWidget);
      expect(
        find.text('Download the corrected copy live_one'),
        findsOneWidget,
      );
      expect(find.text('Not served'), findsOneWidget);
      expect(find.textContaining('no longer gives this file'), findsOneWidget);
      expect(find.text('Open the PDF'), findsNothing);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('a hidden replacement means the fix is coming', (tester) async {
      await open(
        tester,
        serverWith([
          copyJson('spare', name: 'Spare', state: 'hidden'),
          copyJson(
            'wrong',
            name: 'Wrong',
            state: 'withdrawn',
            replacedBy: 'spare',
            replacementComing: true,
          ),
        ]),
      );
      await openCopy(tester, 'Wrong');

      expect(find.text('Replaced by spare (Hidden)'), findsOneWidget);
      expect(find.text('The fix is coming'), findsOneWidget);
      // Another copy uses the same files, so the server still gives them.
      expect(find.text('Open the PDF'), findsOneWidget);
    });

    testWidgets('one removed meanwhile says so', (tester) async {
      final server = serverWith(everyState());
      await open(tester, server);
      server.answers[list] = () => reply(200, {'mushafs': <Object>[]});
      await openCopy(tester, 'Draft copy');

      expect(find.textContaining('not on the server any more'), findsOneWidget);
    });

    testWidgets('an ended sign-in hides it, and keeps the place', (
      tester,
    ) async {
      final server = serverWith(everyState());
      await open(tester, server);
      server.answers[list] = () => reply(401);
      await openCopy(tester, 'Draft copy');

      expect(find.byKey(const Key('password')), findsOneWidget);
      expect(find.text('IslamMob Admin · Quran copy'), findsNothing);

      server.answers[list] = () => reply(200, {'mushafs': everyState()});
      await signIn(tester);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('new_one'), findsOneWidget);
      expect(find.text('IslamMob Admin · Quran copy'), findsOneWidget);
    });
  });

  group('what phones are told about a withdrawn copy', () {
    QuranCopy withdrawn(String id, String? replacedBy, bool coming) =>
        QuranCopy.fromJson(
          copyJson(
            id,
            state: 'withdrawn',
            replacedBy: replacedBy,
            replacementComing: coming,
          ),
        );
    QuranCopy other(String id, String state) =>
        QuranCopy.fromJson(copyJson(id, state: state));

    for (final (what, copies, told) in [
      (
        'a published replacement',
        [withdrawn('old', 'new', true), other('new', 'published')],
        (replacedBy: 'new', coming: true),
      ),
      (
        'a hidden replacement',
        [withdrawn('old', 'new', true), other('new', 'hidden')],
        (replacedBy: null, coming: true),
      ),
      (
        'a fix not named yet',
        [withdrawn('old', null, true)],
        (replacedBy: null, coming: true),
      ),
      (
        'a copy that is gone',
        [withdrawn('old', null, false)],
        (replacedBy: null, coming: false),
      ),
      (
        'a replacement withdrawn too, with its own',
        [
          withdrawn('old', 'mid', true),
          withdrawn('mid', 'new', true),
          other('new', 'published'),
        ],
        (replacedBy: 'new', coming: true),
      ),
      (
        'a replacement that is gone too',
        [withdrawn('old', 'mid', true), withdrawn('mid', null, false)],
        (replacedBy: null, coming: false),
      ),
      (
        'two that name each other',
        [withdrawn('old', 'mid', true), withdrawn('mid', 'old', true)],
        (replacedBy: null, coming: true),
      ),
    ]) {
      test(what, () => expect(toldToPhones(copies.first, copies), told));
    }
  });

  test('only a name the server gives becomes an address', () {
    expect(
      fileUrl(development, '${hash('a')}.pdf').toString(),
      fileAt('a', 'pdf'),
    );
    for (final name in [
      '../admin/mushafs',
      'https://elsewhere.example.org/copy.pdf',
      '${hash('a')}.exe',
      '${hash('a')}.pdf?x=1',
      '',
    ]) {
      expect(fileUrl(development, name), isNull, reason: name);
    }
  });
}
