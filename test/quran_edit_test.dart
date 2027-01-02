/// "Add or edit" and "Review" of Page 2, against the pretend server. No real
/// Quran file is used: a chosen file is a name, a size and its first bytes.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/frame.dart';
import 'package:islam_mob_admin/main.dart';
import 'package:islam_mob_admin/quran_copies.dart';
import 'package:islam_mob_admin/quran_copy.dart';
import 'package:islam_mob_admin/settings.dart';
import 'package:islam_mob_admin/transport.dart';

import 'pretend_server.dart';

const list = 'GET /v1/admin/mushafs';
const files = 'POST /v1/admin/files';
String put(String id) => 'PUT /v1/admin/mushafs/$id';
String review(String id) => 'POST /v1/admin/mushafs/$id/review';

const passed = {'result': 'passed', 'date': '2026-01-04', 'note': ''};

/// The whole Firebase reminder for a passed copy that was published before.
String alreadyThere(String id) =>
    'Firebase, for version 2.1.0: if quran_prints already has a document with '
    'fieldName $id, add nothing and change nothing in it. Then run '
    './scripts.sh compare in IslamMob-backend on the server computer.';

/// Words that would have the founder add the copy to Firebase, or hide it.
void expectNoAdding() {
  expect(find.textContaining('goes into quran_prints'), findsNothing);
  expect(find.textContaining('hidden true'), findsNothing);
  expect(find.textContaining('hidden to true'), findsNothing);
}

const logout = 'POST /v1/admin/logout';
const signOutQuestion =
    'Sign out without saving? What you typed here is lost.';

TextButton signOutButton(WidgetTester tester) => tester.widget<TextButton>(
  find.ancestor(
    of: find.text('Sign out'),
    matching: find.bySubtype<TextButton>(),
  ),
);

final pdf = PickedFile('test.pdf', size: 2048, start: '%PDF-1.7'.codeUnits);
const picture = PickedFile(
  'test.png',
  size: 100,
  start: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
);
final notAPdf = PickedFile('notes.pdf', size: 9, start: 'hello'.codeUnits);

/// What the next file window gives. Null is "nothing chosen".
PickedFile? next;
final asked = <String>[];

final surahText = jsonEncode({for (final key in surahKeys) key: 2});
final juzText = jsonEncode({for (final key in juzKeys) key: int.parse(key)});

String uploaded(int number, String ending) =>
    '${'$number'.padLeft(64, 'e')}.$ending';

PretendServer serverWith([List<Map<String, Object?>> copies = const []]) =>
    PretendServer()..hold(copies);

/// Signs in and lands on the list. The window is tall, so nothing has to be
/// scrolled to, unless [size] says otherwise.
Future<void> open(
  WidgetTester tester,
  PretendServer server, {
  PanelSettings settings = development,
  Size size = const Size(1280, 3000),
  void Function(Uri)? openTab,
}) async {
  next = null;
  asked.clear();
  server.environment = settings.environment;
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AdminApp(
      settings: settings,
      release: false,
      send: server.send,
      sections: [
        PanelSection(
          title: 'Quran copies',
          icon: Icons.menu_book,
          builder: (context, api) => QuranCopiesPage(
            api,
            openTab: openTab ?? (_) {},
            pickFile: (accept) async {
              asked.add(accept);
              return next;
            },
          ),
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

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> press(WidgetTester tester, String words) =>
    tap(tester, find.text(words));

Future<void> type(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.byKey(Key(key)), text);
  // A field's helper fades out as its error fades in.
  await tester.pumpAndSettle();
}

String typed(WidgetTester tester, String key) => tester
    .widget<TextField>(find.byKey(Key(key), skipOffstage: false))
    .controller!
    .text;

Future<void> choose(WidgetTester tester, String kind, PickedFile file) async {
  next = file;
  await tap(tester, find.byKey(Key('choose-$kind')));
}

Future<void> save(WidgetTester tester) =>
    tap(tester, find.byKey(const Key('save')));

Future<void> yes(WidgetTester tester) =>
    tap(tester, find.byKey(const Key('confirm-yes')));

/// Every field of a new copy, filled in well.
Future<void> fill(WidgetTester tester, {String id = 'new_copy'}) async {
  await type(tester, 'id', id);
  await type(tester, 'name', ' مصحف التجربة ');
  await type(tester, 'description', 'وصف قصير');
  await press(tester, 'Arabic');
  await choose(tester, 'preview', picture);
  await choose(tester, 'pdf', pdf);
  await type(tester, 'surahs', surahText);
  await type(tester, 'juz', juzText);
  await type(tester, 'position', '7');
}

Future<void> openForm(
  WidgetTester tester,
  PretendServer server, {
  PanelSettings settings = development,
}) async {
  await open(tester, server, settings: settings);
  await press(tester, 'Add a copy');
}

Future<void> openEdit(WidgetTester tester, PretendServer server) async {
  await open(tester, server);
  await press(tester, 'Example Mushaf');
  await press(tester, 'Edit');
}

Future<void> openReview(
  WidgetTester tester,
  PretendServer server, {
  PanelSettings settings = development,
}) async {
  await open(tester, server, settings: settings);
  await press(tester, 'Example Mushaf');
  await press(tester, 'Record the review');
}

/// Fills the review form.
Future<void> judge(
  WidgetTester tester,
  String result, {
  String date = '2026-01-05',
  String note = '',
  bool pages = true,
  bool? whole,
}) async {
  await press(tester, result);
  await type(tester, 'date', date);
  await type(tester, 'note', note);
  if (pages) await tap(tester, find.byKey(const Key('pages-checked')));
  // "No page is missing or repeated" goes with the pages unless said otherwise.
  if ((whole ?? pages) && !wholeTicked(tester)) await tickWhole(tester);
}

Future<void> tickWhole(WidgetTester tester) =>
    tap(tester, find.byKey(const Key('no-page-missing')));

bool wholeTicked(WidgetTester tester) => tester
    .widget<CheckboxListTile>(find.byKey(const Key('no-page-missing')))
    .value!;

Future<void> record(WidgetTester tester) =>
    tap(tester, find.byKey(const Key('record')));

bool pagesTicked(WidgetTester tester) => tester
    .widget<CheckboxListTile>(find.byKey(const Key('pages-checked')))
    .value!;

int count(PretendServer server, String route) =>
    server.routes.where((asked) => asked == route).length;

void main() {
  group('adding a copy', () {
    testWidgets('uploads both files and saves a draft', (tester) async {
      final server = serverWith();
      await openForm(tester, server);
      server.requests.clear();

      await fill(tester);

      expect(asked, [
        'image/jpeg,image/png,image/webp',
        'application/pdf',
      ]);
      expect(server.routes, [
        'GET /health',
        files,
        'GET /health',
        files,
      ]);
      final uploads = [server.requests[1], server.requests[3]];
      expect(uploads.map((request) => request.headers), [
        {'Authorization': 'Bearer token-1', 'Content-Type': 'image/png'},
        {'Authorization': 'Bearer token-1', 'Content-Type': 'application/pdf'},
      ]);
      expect(uploads.map((request) => request.body), [picture, pdf]);
      expect(find.text('Uploaded: test.pdf · 2 KB'), findsOneWidget);
      expect(find.textContaining('All 114 are there'), findsOneWidget);
      expect(find.textContaining('All 30 are there'), findsOneWidget);
      server.requests.clear();

      await save(tester);

      expect(server.routes.take(4), [
        'GET /health',
        list,
        'GET /health',
        put('new_copy'),
      ]);
      expect(server.sent('PUT', 'new_copy'), [
        {
          'name': 'مصحف التجربة',
          'description': 'وصف قصير',
          'language': 'ar',
          'riwayah': null,
          'preview_file': uploaded(1, 'png'),
          'pdf_file': uploaded(2, 'pdf'),
          'sorah_to_page_numbers': jsonDecode(surahText),
          'juz_to_page_numbers': jsonDecode(juzText),
          'position': 7,
        },
      ]);
      // On to the new copy, to review it.
      expect(find.text('IslamMob Admin · Quran copy'), findsOneWidget);
      expect(find.text('new_copy'), findsOneWidget);
      expect(find.text('Record the review'), findsOneWidget);

      await tap(tester, find.byType(BackButton));
      expect(find.byType(DataTable), findsOneWidget);
    });

    testWidgets('with nothing filled in sends nothing and names the fields', (
      tester,
    ) async {
      final server = serverWith();
      await openForm(tester, server);
      server.requests.clear();

      await save(tester);

      expect(server.requests, isEmpty);
      expect(
        find.text(
          'Nothing was sent. Check: ID, Name, Description, Language, Preview '
          'picture, Quran PDF, Surah pages, Juz pages, Position.',
        ),
        findsOneWidget,
      );
      expect(find.text('Choose the language.'), findsOneWidget);
      expect(find.text('Upload a PDF.'), findsOneWidget);
      expect(find.text('Paste the surah list.'), findsOneWidget);
    });

    for (final (what, key, text, says) in [
      ('a used ID', 'id', 'taken', 'already used'),
      ('a capital in the ID', 'id', 'Copy', '3 to 40'),
      ('a name of spaces', 'name', '   ', 'The name is needed.'),
      ('a long name', 'name', 'n' * 101, 'at most 100'),
      ('a long description', 'description', 'd' * 501, 'at most 500'),
      ('position 0', 'position', '0', 'from 1 to 1000'),
      ('position 1001', 'position', '1001', 'from 1 to 1000'),
      ('a broken list', 'surahs', '{', 'This is not JSON'),
      ('a short list', 'juz', '{"1": 1}', 'Missing: 2, 3, 4'),
    ]) {
      testWidgets('$what is named, and nothing is sent', (tester) async {
        final server = serverWith([copyJson('taken')]);
        await openForm(tester, server);
        await fill(tester);
        await type(tester, key, text);
        expect(find.textContaining(says), findsOneWidget);
        server.requests.clear();

        await save(tester);

        expect(server.requests, isEmpty);
        expect(find.textContaining('Nothing was sent.'), findsOneWidget);
      });
    }

    testWidgets('a file of the wrong kind is not sent', (tester) async {
      final server = serverWith();
      await openForm(tester, server);
      server.requests.clear();

      await choose(tester, 'pdf', notAPdf);

      expect(server.requests, isEmpty);
      expect(
        find.text(
          'notes.pdf was not uploaded. It is not a PDF. Nothing was sent.',
        ),
        findsOneWidget,
      );
      expect(find.text('Try the upload again'), findsNothing);
    });

    testWidgets('closing the file window changes nothing', (tester) async {
      final server = serverWith();
      await openForm(tester, server);
      server.requests.clear();

      next = null;
      await tap(tester, find.byKey(const Key('choose-pdf')));

      expect(server.requests, isEmpty);
      expect(find.text('No file yet.'), findsNWidgets(2));
    });

    testWidgets('says it is uploading, and does not save meanwhile', (
      tester,
    ) async {
      final answer = Completer<ApiResponse>();
      final server = serverWith()..answers[files] = () => answer.future;
      await openForm(tester, server);
      next = pdf;

      await tester.tap(find.byKey(const Key('choose-pdf')));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('Uploading test.pdf'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('save'))).onPressed,
        isNull,
      );
      // A large file takes longer than any other request may.
      await tester.pump(const Duration(minutes: 5));
      expect(find.textContaining('Uploading test.pdf'), findsOneWidget);

      answer.complete(reply(201, {'name': uploaded(9, 'pdf')}));
      await tester.pumpAndSettle();
      expect(find.text('Uploaded: test.pdf · 2 KB'), findsOneWidget);
    });

    for (final (what, answer, says) in <(String, ApiResponse?, String)>[
      ('too large', reply(413), 'too large'),
      ('refused', reply(415), 'does not accept this file'),
      ('cut off', reply(400, {'detail': 'The upload was cut off'}), 'cut off'),
      ('a server fault', reply(500), 'The server had a problem (500).'),
      ('an unknown name', reply(201, {'name': '../x.pdf'}), 'cannot read'),
      ('no answer', null, 'No answer from the server.'),
    ]) {
      testWidgets('an upload that is $what says so and can be tried again', (
        tester,
      ) async {
        final server = serverWith()
          ..answers[files] = () => answer ?? (throw StateError('detail'));
        await openForm(tester, server);
        await type(tester, 'name', 'Kept');

        await choose(tester, 'pdf', pdf);

        expect(
          find.textContaining('test.pdf was not uploaded.'),
          findsOneWidget,
        );
        expect(find.textContaining(says), findsOneWidget);
        expect(typed(tester, 'name'), 'Kept');

        server.answers.remove(files);
        await press(tester, 'Try the upload again');

        expect(find.text('Uploaded: test.pdf · 2 KB'), findsOneWidget);
        expect(find.textContaining('was not uploaded'), findsNothing);
      });
    }

    testWidgets('a sign-in that ends during an upload keeps what was typed', (
      tester,
    ) async {
      final server = serverWith();
      await openForm(tester, server);
      await type(tester, 'name', 'Kept');
      await type(tester, 'surahs', surahText);
      server.endSessions();

      await choose(tester, 'pdf', pdf);
      expect(find.byKey(const Key('password')), findsOneWidget);
      await signIn(tester);

      expect(typed(tester, 'name'), 'Kept');
      expect(typed(tester, 'surahs'), surahText);
      await press(tester, 'Try the upload again');
      expect(find.text('Uploaded: test.pdf · 2 KB'), findsOneWidget);
    });

    testWidgets('a sign-in that ends at the save keeps everything', (
      tester,
    ) async {
      final server = serverWith();
      await openForm(tester, server);
      await fill(tester);
      server.endSessions();

      await save(tester);
      expect(find.byKey(const Key('password')), findsOneWidget);
      await signIn(tester);

      expect(typed(tester, 'id'), 'new_copy');
      expect(typed(tester, 'juz'), juzText);
      expect(find.text('Uploaded: test.pdf · 2 KB'), findsOneWidget);
      expect(server.copies, isEmpty);

      await save(tester);
      expect(server.copies.keys, ['new_copy']);
    });

    for (final (what, answer, says) in <(String, ApiResponse?, String)>[
      (
        'wrong fields',
        reply(422, {
          'detail': [
            {
              'loc': ['body', 'name'],
              'msg': 'Text, 1 to 100 characters',
              'input': 'never shown',
            },
          ],
        }),
        'name: Text, 1 to 100 characters',
      ),
      (
        'a conflict',
        reply(409, {'detail': 'The copy was changed at the same time'}),
        'changed at the same time',
      ),
      ('a server fault', reply(500), 'It may have saved'),
      ('no answer', null, 'It may have saved'),
    ]) {
      testWidgets('a save that meets $what keeps the typed input', (
        tester,
      ) async {
        final server = serverWith();
        server.answers[put('new_copy')] = () =>
            answer ?? (throw StateError('detail'));
        await openForm(tester, server);
        await fill(tester);

        await save(tester);

        expect(find.textContaining(says), findsOneWidget);
        expect(find.textContaining('never shown'), findsNothing);
        expect(typed(tester, 'name'), ' مصحف التجربة ');
        expect(typed(tester, 'surahs'), surahText);
        expect(count(server, put('new_copy')), 1);
      });
    }

    testWidgets('a save whose answer is lost is found again', (tester) async {
      final server = serverWith()..lost.add(put('new_copy'));
      await openForm(tester, server);
      await fill(tester);

      await save(tester);

      expect(find.text('IslamMob Admin · Quran copy'), findsOneWidget);
      expect(count(server, put('new_copy')), 1);
    });

    testWidgets('an ID taken meanwhile is not replaced', (tester) async {
      final server = serverWith();
      await openForm(tester, server);
      await fill(tester);
      server.hold([copyJson('new_copy', name: 'Somebody else')]);

      await save(tester);

      expect(count(server, put('new_copy')), 0);
      expect(find.textContaining('already exists'), findsOneWidget);
      expect(find.textContaining('already used'), findsOneWidget);
      expect(server.copies['new_copy']!['name'], 'Somebody else');
    });

    testWidgets('sends nothing when the server cannot be confirmed', (
      tester,
    ) async {
      final server = serverWith();
      await openForm(tester, server);
      await fill(tester);
      server.environment = 'production';
      server.requests.clear();

      await save(tester);

      expect(server.routes, ['GET /health']);
      expect(find.textContaining('Wrong server'), findsOneWidget);
      server.environment = 'development';
      await press(tester, 'Retry');
      expect(typed(tester, 'name'), ' مصحف التجربة ');
    });

    testWidgets('pressed twice saves once', (tester) async {
      final server = serverWith();
      final answer = Completer<ApiResponse>();
      server.answers[put('new_copy')] = () => answer.future;
      await openForm(tester, server);
      await fill(tester);

      await tester.tap(find.byKey(const Key('save')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('save')), warnIfMissed: false);
      await tester.pump();
      // Nor can the page be left before the save has ended.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Saving…'), findsOneWidget);

      answer.complete(reply(500));
      await tester.pumpAndSettle();
      expect(count(server, put('new_copy')), 1);
    });

    testWidgets('leaving with typed input asks first', (tester) async {
      await openForm(tester, serverWith());
      await type(tester, 'name', 'Kept');

      await tap(tester, find.byType(BackButton));
      expect(find.text('DEVELOPMENT · new copy'), findsOneWidget);
      await press(tester, 'Stay');
      expect(typed(tester, 'name'), 'Kept');

      await tap(tester, find.byType(BackButton));
      await press(tester, 'Leave');
      expect(find.text('Add a copy'), findsOneWidget);
    });

    testWidgets('leaving an empty form does not ask', (tester) async {
      await openForm(tester, serverWith());

      await tap(tester, find.byType(BackButton));

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Add a copy'), findsOneWidget);
    });

    testWidgets('has the environment bar and Sign out', (tester) async {
      await openForm(tester, serverWith(), settings: production);

      expect(find.text('PRODUCTION'), findsOneWidget);
      await press(tester, 'Sign out');
      expect(find.byKey(const Key('password')), findsOneWidget);
    });

    testWidgets('asks before Sign out drops what was typed', (tester) async {
      final server = serverWith();
      await openForm(tester, server, settings: production);
      await type(tester, 'name', 'Kept');
      server.requests.clear();

      await press(tester, 'Sign out');
      expect(find.text('PRODUCTION · new copy'), findsOneWidget);
      expect(find.text(signOutQuestion), findsOneWidget);
      await press(tester, 'Stay');

      expect(server.requests, isEmpty);
      expect(typed(tester, 'name'), 'Kept');

      await press(tester, 'Sign out');
      await yes(tester);
      expect(server.routes, ['GET /health', logout]);
      expect(find.byKey(const Key('password')), findsOneWidget);
    });

    testWidgets('asks before Sign out drops a chosen file', (tester) async {
      await openForm(tester, serverWith());
      await choose(tester, 'pdf', notAPdf);

      await press(tester, 'Sign out');

      expect(find.text(signOutQuestion), findsOneWidget);
    });

    testWidgets('cannot be signed out of while it saves', (tester) async {
      final answer = Completer<ApiResponse>();
      final server = serverWith();
      server.answers[put('new_copy')] = () => answer.future;
      await openForm(tester, server);
      await fill(tester);
      await tester.ensureVisible(find.byKey(const Key('save')));
      await tester.tap(find.byKey(const Key('save')));
      await tester.pump(const Duration(seconds: 1));

      expect(signOutButton(tester).onPressed, isNull);

      answer.complete(reply(500));
      await tester.pumpAndSettle();
      expect(signOutButton(tester).onPressed, isNotNull);
    });

    testWidgets('fits a laptop window', (tester) async {
      final server = serverWith();
      await open(tester, server, size: const Size(1280, 800));
      await press(tester, 'Add a copy');
      await fill(tester);
      await save(tester);

      // A layout that overflows fails the test by itself.
      expect(find.text('IslamMob Admin · Quran copy'), findsOneWidget);
      await press(tester, 'Record the review');
      await judge(tester, 'Passed');
      await record(tester);
      await yes(tester);
      expect(find.textContaining('Recorded for new_copy'), findsOneWidget);
    });
  });

  group('editing a copy', () {
    testWidgets('is offered for drafts and checked copies only', (
      tester,
    ) async {
      final server = serverWith([
        copyJson('a', name: 'Copy A'),
        copyJson('b', name: 'Copy B', state: 'checked', review: passed),
        copyJson('c', name: 'Copy C', state: 'published'),
        copyJson('d', name: 'Copy D', state: 'published', review: passed),
        copyJson('e', name: 'Copy E', state: 'hidden'),
        copyJson('f', name: 'Copy F', state: 'withdrawn'),
      ]);
      await open(tester, server);

      for (final (name, edit, judged) in [
        ('Copy A', true, true), // draft
        ('Copy B', true, true), // checked
        ('Copy C', false, true), // published, never reviewed
        ('Copy D', false, false), // published and reviewed
        ('Copy E', false, true), // hidden
        ('Copy F', false, false), // withdrawn
      ]) {
        await press(tester, name);
        expect(find.text('Edit'), findsExactly(edit ? 1 : 0), reason: name);
        expect(
          find.text('Record the review'),
          findsExactly(judged ? 1 : 0),
          reason: name,
        );
        await tap(tester, find.byType(BackButton));
      }
    });

    testWidgets('starts with what is saved, and sends nothing unchanged', (
      tester,
    ) async {
      final server = serverWith([copyJson('one')]);
      await openEdit(tester, server);

      expect(typed(tester, 'name'), 'Example Mushaf');
      expect(typed(tester, 'position'), '1');
      expect(
        jsonDecode(typed(tester, 'juz')),
        copyJson('one')['juz_to_page_numbers'],
      );
      expect(find.byKey(const Key('id')), findsNothing);
      expect(find.text('ID: one'), findsOneWidget);
      server.requests.clear();

      await save(tester);

      expect(server.requests, isEmpty);
      expect(
        find.text('Nothing changed, so nothing was sent.'),
        findsOneWidget,
      );
    });

    testWidgets('saves a draft without asking', (tester) async {
      final server = serverWith([copyJson('one')]);
      await openEdit(tester, server);
      await type(tester, 'name', 'Better name');

      await save(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(server.copies['one']!['name'], 'Better name');
      expect(find.text('Saved one.'), findsOneWidget);
      expect(find.text('Better name'), findsOneWidget);
    });

    testWidgets('asks before a change removes the review', (tester) async {
      final server = serverWith([
        copyJson('one', state: 'checked', review: passed),
      ]);
      await openEdit(tester, server);
      await type(tester, 'name', 'Better name');
      server.requests.clear();

      await save(tester);

      expect(find.text('DEVELOPMENT · one'), findsOneWidget);
      expect(find.textContaining('removes the recorded review'), findsWidgets);
      await press(tester, 'Cancel');
      expect(server.requests, isEmpty);
      expect(typed(tester, 'name'), 'Better name');

      await save(tester);
      await yes(tester);

      expect(server.copies['one']!['state'], 'draft');
      expect(find.text('Not reviewed'), findsOneWidget);
    });

    testWidgets('a new position keeps the review, without asking', (
      tester,
    ) async {
      final server = serverWith([
        copyJson('one', state: 'checked', review: passed),
      ]);
      await openEdit(tester, server);
      await type(tester, 'position', '5');

      await save(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(server.copies['one']!['position'], 5);
      expect(server.copies['one']!['state'], 'checked');
    });

    testWidgets('keeps the old file until a chosen one is up or left out', (
      tester,
    ) async {
      final server = serverWith([copyJson('one')]);
      await openEdit(tester, server);
      await choose(tester, 'pdf', notAPdf);
      await type(tester, 'name', 'Better name');
      server.requests.clear();

      await save(tester);

      expect(server.requests, isEmpty);
      expect(
        find.textContaining('A file you chose is not on the server.'),
        findsOneWidget,
      );
      await press(tester, 'Leave it out');
      await save(tester);
      expect(server.copies['one']!['pdf_file'], '${hash('1')}.pdf');
    });

    testWidgets('stops when the copy changed meanwhile', (tester) async {
      final server = serverWith([copyJson('one')]);
      await openEdit(tester, server);
      await type(tester, 'name', 'My name');
      server.hold([
        copyJson('one', description: 'Theirs', position: 9)..['revision'] = 4,
      ]);
      server.requests.clear();

      await save(tester);

      expect(server.routes, ['GET /health', list]);
      expect(find.textContaining('changed meanwhile'), findsOneWidget);
      expect(typed(tester, 'name'), 'My name');
      expect(typed(tester, 'description'), 'Theirs');
      expect(typed(tester, 'position'), '9');

      await save(tester);
      expect(server.copies['one']!['name'], 'My name');
      expect(server.copies['one']!['description'], 'Theirs');
    });

    testWidgets('cannot change a copy that was published meanwhile', (
      tester,
    ) async {
      final server = serverWith([copyJson('one')]);
      await openEdit(tester, server);
      await type(tester, 'name', 'My name');
      server.hold([
        copyJson('one', state: 'published', review: passed)..['revision'] = 5,
      ]);
      server.requests.clear();

      await save(tester);

      expect(count(server, put('one')), 0);
      expect(find.textContaining('published meanwhile'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('save'))).onPressed,
        isNull,
      );
      expect(typed(tester, 'name'), 'My name');
    });

    testWidgets('does not bring back a copy deleted meanwhile', (tester) async {
      final server = serverWith([copyJson('one')]);
      await openEdit(tester, server);
      await type(tester, 'name', 'My name');
      server.copies.clear();

      await save(tester);

      expect(count(server, put('one')), 0);
      expect(find.textContaining('not on the server any more'), findsOneWidget);
      expect(server.copies, isEmpty);
    });
  });

  group('recording a review', () {
    testWidgets('shows the selected Arabic copy and opens only its server PDF', (
      tester,
    ) async {
      const name = 'نسخة المراجعة';
      const description = 'وصف الطبعة';
      const riwayah = 'رواية ورش عن نافع';
      final copy = copyJson(
        'review_42',
        name: name,
        description: description,
        language: 'ar',
        riwayah: riwayah,
        file: '2',
        pageCount: 637,
      )..['revision'] = 17;
      final opened = <Uri>[];
      await open(
        tester,
        serverWith([copy]),
        size: const Size(1280, 800),
        openTab: opened.add,
      );
      await press(tester, name);
      await press(tester, 'Record the review');

      for (final text in [name, description, riwayah]) {
        expect(
          tester.widget<Text>(find.text(text)).textDirection,
          TextDirection.rtl,
        );
      }
      expect(
        Directionality.of(tester.element(find.text('ID'))),
        TextDirection.ltr,
      );
      // The environment stays on screen.
      expect(find.text('DEVELOPMENT'), findsOneWidget);
      expect(find.text('review_42'), findsOneWidget);
      expect(find.text('Arabic'), findsOneWidget);
      expect(find.text('Draft, revision 17'), findsOneWidget);
      expect(find.text('637 pages'), findsOneWidget);
      expect(find.text('Print'), findsOneWidget);
      expect(find.text('Check the printed edition in the PDF.'), findsOneWidget);
      expect(find.text('Start pages'), findsOneWidget);
      expect(find.text('Result of the check'), findsOneWidget);
      expect(find.textContaining('All start pages are inside'), findsOneWidget);
      expect(find.text('Edit this copy'), findsNothing);
      expect(
        tester.widget<Image>(find.byType(Image)).semanticLabel,
        'Preview of review_42',
      );
      await press(tester, 'Open the PDF');
      expect(opened, [development.url('/v1/files/${'2' * 64}.pdf')]);
    });

    testWidgets('narrow review shows missing facts and keeps Failed usable', (
      tester,
    ) async {
      final server = serverWith([
        copyJson('one', description: '', preview: null, pageCount: null),
      ]);
      await openReview(tester, server);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(find.text('No preview'), findsOneWidget);
      expect(find.text('No description'), findsOneWidget);
      expect(find.text('Page count unknown'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      await judge(tester, 'Failed', pages: false);
      await record(tester);
      await yes(tester);
      expect(
        find.text('Recorded for one: Failed on 2026-01-05.'),
        findsOneWidget,
      );
    });

    testWidgets('chooses no result for the founder', (tester) async {
      final server = serverWith([copyJson('one')]);
      await openReview(tester, server);
      expect(
        find.text(
          'Record the Islamic Reviewer\'s check of the whole copy: ID, texts, '
          'language, print, riwayah, preview, PDF and start pages.',
        ),
        findsOneWidget,
      );
      server.requests.clear();

      await record(tester);

      expect(server.requests, isEmpty);
      expect(find.textContaining('Choose Passed or Failed.'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^Surah \d+: ')), findsNWidgets(114));
      expect(find.textContaining(RegExp(r'^Juz \d+: ')), findsNWidgets(30));
    });

    for (final (what, date, note, pages, says) in [
      ('no day', '', '', true, 'year-month-day'),
      ('a day that does not exist', '2026-02-30', '', true, 'year-month-day'),
      ('a day far ahead', '2999-01-01', '', true, 'after tomorrow'),
      ('a long note', '2026-01-05', 'n' * 501, true, 'at most 500'),
      ('pages not checked', '2026-01-05', '', false, 'start pages were'),
    ]) {
      testWidgets('$what is named, and nothing is sent', (tester) async {
        final server = serverWith([copyJson('one')]);
        await openReview(tester, server);
        await judge(
          tester,
          'Passed',
          date: date,
          note: note,
          pages: pages,
          whole: true,
        );
        server.requests.clear();

        await record(tester);

        expect(server.requests, isEmpty);
        expect(find.textContaining(says), findsWidgets);
        expect(find.textContaining('Nothing was sent.'), findsOneWidget);
      });
    }

    testWidgets('Passed needs the missing-or-repeated tick of its own', (
      tester,
    ) async {
      final server = serverWith([copyJson('one')]);
      await openReview(tester, server);
      expect(
        find.text('No page of the Quran is missing or repeated'),
        findsOneWidget,
      );
      expect(wholeTicked(tester), isFalse);
      await judge(tester, 'Passed', whole: false);
      server.requests.clear();

      await record(tester);

      expect(server.requests, isEmpty);
      expect(
        find.textContaining(
          'confirm that no page of the Quran is missing or repeated. '
          'Nothing was sent.',
        ),
        findsOneWidget,
      );

      await tickWhole(tester);
      await record(tester);
      await yes(tester);
      expect(
        server.sent('POST', '/review').single,
        containsPair('no_page_missing_or_repeated', true),
      );
    });

    for (final ticked in [true, false]) {
      testWidgets('Failed sends the tick as it stands: $ticked', (
        tester,
      ) async {
        final server = serverWith([copyJson('one')]);
        await openReview(tester, server);
        await judge(tester, 'Failed', pages: !ticked, whole: ticked);

        await record(tester);
        await yes(tester);

        expect(
          server.sent('POST', '/review').single,
          containsPair('no_page_missing_or_repeated', ticked),
        );
      });
    }

    testWidgets('asks once more, then records the revision on screen', (
      tester,
    ) async {
      final server = serverWith([copyJson('one')]);
      await openReview(tester, server);
      await judge(tester, 'Passed', note: ' Checked all ');
      server.requests.clear();

      await record(tester);

      expect(find.text('DEVELOPMENT · one'), findsOneWidget);
      await press(tester, 'Cancel');
      expect(server.routes, ['GET /health', list]);

      await record(tester);
      await yes(tester);

      expect(server.sent('POST', '/review'), [
        {
          'revision': 3,
          'result': 'passed',
          'date': '2026-01-05',
          'note': 'Checked all',
          'no_page_missing_or_repeated': true,
        },
      ]);
      expect(
        find.text('Recorded for one: Passed on 2026-01-05.'),
        findsOneWidget,
      );
      expect(find.textContaining('State now: Checked.'), findsOneWidget);
      expect(
        find.text('Never copy development test copies to Firebase.'),
        findsOneWidget,
      );
      expect(find.textContaining('must be withdrawn'), findsNothing);

      await press(tester, 'Back to the copy');
      expect(find.text('Passed on 2026-01-05'), findsOneWidget);
    });

    testWidgets('Failed can be recorded with both boxes unticked', (
      tester,
    ) async {
      final server = serverWith([copyJson('one')]);
      await openReview(tester, server);
      await judge(tester, 'Failed', pages: false);

      await record(tester);
      expect(find.textContaining('This hides it.'), findsNothing);
      await yes(tester);

      expect(server.copies['one']!['state'], 'draft');
      expect(
        server.sent('POST', '/review').single,
        containsPair('no_page_missing_or_repeated', false),
      );
      // Never published: no phone has it.
      expect(find.textContaining('must be withdrawn'), findsNothing);
    });

    testWidgets('a failed import says it hides it, then asks about the file', (
      tester,
    ) async {
      final server = serverWith([
        copyJson('one', state: 'published', description: '', preview: null),
      ]);
      server.environment = 'production';
      await openReview(tester, server, settings: production);
      await judge(tester, 'Failed', pages: false);

      await record(tester);

      expect(find.text('PRODUCTION · one'), findsOneWidget);
      expect(find.text('This hides it.'), findsOneWidget);
      expect(find.text('Then hide it in Firebase too.'), findsOneWidget);
      await yes(tester);

      expect(server.copies['one']!['state'], 'hidden');
      expect(
        find.textContaining(
          'PRODUCTION · one: Is the Quran file or a page number wrong?',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('set its hidden to true'), findsOneWidget);
    });

    testWidgets('a passed import stays published', (tester) async {
      final server = serverWith([copyJson('one', state: 'published')]);
      server.environment = 'production';
      await openReview(tester, server, settings: production);
      await judge(tester, 'Passed');

      await record(tester);
      expect(find.textContaining('phones see no change'), findsOneWidget);
      expect(find.text('This hides it.'), findsNothing);
      await yes(tester);

      expect(server.copies['one']!['state'], 'published');
      expect(find.text(alreadyThere('one')), findsOneWidget);
      expectNoAdding();
    });

    testWidgets('a passed hidden copy is not added to Firebase again', (
      tester,
    ) async {
      final server = serverWith([copyJson('one', state: 'hidden')]);
      server.environment = 'production';
      await openReview(tester, server, settings: production);
      await judge(tester, 'Passed');

      await record(tester);
      await yes(tester);

      expect(server.copies['one']!['state'], 'hidden');
      expect(find.text(alreadyThere('one')), findsOneWidget);
      expectNoAdding();
    });

    testWidgets('a passed new copy is told how to go into Firebase', (
      tester,
    ) async {
      final server = serverWith([copyJson('one')]);
      server.environment = 'production';
      await openReview(tester, server, settings: production);
      await judge(tester, 'Passed');

      await record(tester);
      await yes(tester);

      expect(find.textContaining('goes into quran_prints'), findsOneWidget);
      expect(find.textContaining('hidden true'), findsOneWidget);
      expect(find.textContaining('already has a document'), findsNothing);
    });

    testWidgets('a failed hidden copy asks about the file too', (tester) async {
      final server = serverWith([
        copyJson('one', state: 'hidden', review: passed),
      ]);
      await openReview(tester, server);
      await judge(tester, 'Failed', pages: false);

      await record(tester);
      expect(find.textContaining('cannot be published again'), findsOneWidget);
      await yes(tester);

      expect(find.textContaining('must be withdrawn'), findsOneWidget);
    });

    testWidgets('names the withdrawn copies that a hidden one would leave', (
      tester,
    ) async {
      final server = serverWith([
        copyJson('one', state: 'published'),
        copyJson(
          'older',
          name: 'Older',
          state: 'withdrawn',
          replacedBy: 'old',
          replacementComing: true,
        ),
        copyJson(
          'old',
          name: 'Old',
          state: 'withdrawn',
          replacedBy: 'one',
          replacementComing: true,
        ),
      ]);
      await openReview(tester, server);
      await judge(tester, 'Failed', pages: false);

      await record(tester);

      expect(
        find.text(
          'Phones will have no correction to download and will say the fix is '
          'coming.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Affected copies: older, old.'),
        findsOneWidget,
      );
      expect(find.text('Update replacement for older'), findsOneWidget);
      expect(find.text('Update replacement for old'), findsOneWidget);
    });

    testWidgets('a copy that changed meanwhile must be looked at again', (
      tester,
    ) async {
      final server = serverWith([copyJson('one')]);
      await openReview(tester, server);
      await judge(tester, 'Passed', note: 'Kept');
      server.hold([copyJson('one', name: 'Another name')..['revision'] = 4]);
      server.requests.clear();

      await record(tester);

      expect(server.routes, ['GET /health', list]);
      expect(find.textContaining('changed meanwhile'), findsOneWidget);
      expect(find.text('Another name'), findsOneWidget);
      expect(typed(tester, 'note'), 'Kept');
      expect(pagesTicked(tester), isFalse);
      expect(wholeTicked(tester), isFalse);
    });

    testWidgets('nor is a copy added again under the same ID and revision', (
      tester,
    ) async {
      final server = serverWith([copyJson('one')]);
      await openReview(tester, server);
      await judge(tester, 'Passed');
      server.hold([copyJson('one', file: '2')]);
      server.requests.clear();

      await record(tester);

      expect(server.routes, ['GET /health', list]);
      expect(find.textContaining('changed meanwhile'), findsOneWidget);
      expect(pagesTicked(tester), isFalse);
      expect(wholeTicked(tester), isFalse);
    });

    testWidgets('a 409 reloads, and shows the reason when nothing changed', (
      tester,
    ) async {
      final server = serverWith([copyJson('one')]);
      server.answers[review('one')] = () =>
          reply(409, {'detail': 'This copy is withdrawn'});
      await openReview(tester, server);
      await judge(tester, 'Passed');
      await record(tester);
      server.requests.clear();
      await yes(tester);

      expect(server.routes, ['GET /health', review('one'), list]);
      expect(find.text('This copy is withdrawn'), findsOneWidget);
      expect(typed(tester, 'date'), '2026-01-05');
    });

    testWidgets('a result whose answer is lost is found again', (tester) async {
      final server = serverWith([copyJson('one')])..lost.add(review('one'));
      await openReview(tester, server);
      await judge(tester, 'Passed');

      await record(tester);
      await yes(tester);

      expect(find.textContaining('Recorded for one'), findsOneWidget);
      expect(count(server, review('one')), 1);
    });

    testWidgets('no answer keeps what was typed', (tester) async {
      final server = serverWith([copyJson('one')]);
      server.answers[review('one')] = () => throw StateError('detail');
      await openReview(tester, server);
      await judge(tester, 'Passed', note: 'Kept');

      await record(tester);
      await yes(tester);

      expect(find.textContaining('It may have saved'), findsOneWidget);
      expect(typed(tester, 'note'), 'Kept');
      expect(typed(tester, 'date'), '2026-01-05');
    });

    testWidgets('keeps what was typed through a new sign-in', (tester) async {
      final server = serverWith([copyJson('one')]);
      await openReview(tester, server);
      await judge(tester, 'Passed', note: 'Kept');
      server.endSessions();

      await record(tester);
      expect(find.byKey(const Key('password')), findsOneWidget);
      await signIn(tester);

      expect(typed(tester, 'note'), 'Kept');
      expect(typed(tester, 'date'), '2026-01-05');
      expect(pagesTicked(tester), isTrue);
      expect(wholeTicked(tester), isTrue);
      await record(tester);
      await yes(tester);
      expect(server.copies['one']!['state'], 'checked');
    });

    testWidgets('asks before Back drops what was typed', (tester) async {
      await openReview(tester, serverWith([copyJson('one')]));
      await type(tester, 'note', 'Kept');

      await tap(tester, find.byType(BackButton));
      expect(find.text('DEVELOPMENT · one'), findsOneWidget);
      await press(tester, 'Stay');
    });

    testWidgets('asks before Sign out drops what was typed', (tester) async {
      final server = serverWith([copyJson('one')]);
      await openReview(tester, server);
      await type(tester, 'note', 'Kept');
      server.requests.clear();

      await press(tester, 'Sign out');
      expect(find.text('DEVELOPMENT · one'), findsOneWidget);
      expect(find.text(signOutQuestion), findsOneWidget);
      await press(tester, 'Stay');

      expect(server.requests, isEmpty);
      expect(typed(tester, 'note'), 'Kept');

      await press(tester, 'Sign out');
      await yes(tester);
      expect(server.routes, ['GET /health', logout]);
      expect(find.byKey(const Key('password')), findsOneWidget);
    });

    testWidgets('a chosen result alone is asked about before Sign out', (
      tester,
    ) async {
      await openReview(tester, serverWith([copyJson('one')]));
      await press(tester, 'Failed');

      await press(tester, 'Sign out');

      expect(find.text(signOutQuestion), findsOneWidget);
    });

    testWidgets('signs out without asking when nothing was typed', (
      tester,
    ) async {
      await openReview(tester, serverWith([copyJson('one')]));

      await press(tester, 'Sign out');

      expect(find.byKey(const Key('password')), findsOneWidget);
    });

    testWidgets('cannot be signed out of while it records', (tester) async {
      final answer = Completer<ApiResponse>();
      final server = serverWith([copyJson('one')]);
      server.answers[review('one')] = () => answer.future;
      await openReview(tester, server);
      await judge(tester, 'Passed');
      await record(tester);
      // Pumped by time: the answer is held back on purpose.
      await tester.tap(find.byKey(const Key('confirm-yes')));
      await tester.pump(const Duration(seconds: 1));

      expect(signOutButton(tester).onPressed, isNull);

      answer.complete(reply(500));
      await tester.pumpAndSettle();
      expect(signOutButton(tester).onPressed, isNotNull);
    });
  });
}
