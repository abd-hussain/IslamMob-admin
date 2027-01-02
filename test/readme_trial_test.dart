/// The README's practice run, followed button by button against the pretend
/// server. Each button must be named in the README, in this order, and be in
/// the panel. The real server and browser are not tried here.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/frame.dart';
import 'package:islam_mob_admin/main.dart';
import 'package:islam_mob_admin/quran_copies.dart';
import 'package:islam_mob_admin/transport.dart';

import 'pretend_server.dart';

final readme = File('README.md').readAsStringSync();

const picture = PickedFile(
  'any.png',
  size: 100,
  start: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
);

void main() {
  test('the practice starts its server with one command only', () {
    final steps = readme
        .split('## Practice run')[1]
        .split('## For developers')[0];
    // What the command does is tested in `practice_script_test.dart`.
    final blocks = RegExp(r'```bash\n(.*?)```', dotAll: true)
        .allMatches(steps)
        .map((block) => block[1]!.trim());
    expect(blocks, ['bash scripts.sh practice']);
    // No setting to type, and no server command that uses development data.
    expect(steps, isNot(contains('export ')));
    expect(steps, isNot(contains('./scripts.sh start')));
    expect(steps, isNot(contains('./scripts.sh create-admin')));
  });

  test('the practice names the database file the command really uses', () {
    final file = RegExp(r'sqlite:///\$HOME/IslamMob-trial/([^"]+)')
        .firstMatch(File('scripts.sh').readAsStringSync())![1];
    expect(file, 'trial_dev'); // the server's naming rule: `_dev` or `_test`
    final line = readme
        .split('\n')
        .singleWhere((line) => line.startsWith('- **Database:**'));
    expect(line, contains('`trial_dev`'));
  });

  test('no help for a practice run touches the development sign-in', () {
    final help = readme
        .split('### If something is wrong')[1]
        .split('## Practice run')[0];
    expect(help, contains('never run `./scripts.sh create-admin`'));
    final rows = help.split('\n').where((line) => line.startsWith('| "'));
    expect(rows, isNotEmpty);
    for (final row in rows) {
      // | what you see | usual run | practice run |
      final cells = row.split('|');
      expect(cells, hasLength(5), reason: row);
      expect(cells[3], isNot(contains('create-admin')), reason: row);
      expect(cells[3], isNot(contains('./scripts.sh')), reason: row);
    }
  });

  testWidgets('the steps work as written', (tester) async {
    final steps = readme
        .split('## Practice run')[1]
        .split('## For developers')[0];
    var at = 0;
    void named(String words) {
      at = steps.indexOf('**$words**', at);
      expect(at, isNonNegative, reason: 'README: "$words" is missing here');
      at++;
    }

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> press(String words) {
      named(words);
      return tap(find.text(words));
    }

    /// The button of the question that asks once more.
    Future<void> confirm(String words) {
      named(words);
      final yes = find.byKey(const Key('confirm-yes'));
      expect(
        find.descendant(of: yes, matching: find.text(words)),
        findsOneWidget,
      );
      return tap(yes);
    }

    Future<void> type(String key, String text) async {
      await tester.enterText(find.byKey(Key(key)), text);
      await tester.pumpAndSettle();
    }

    Future<void> signIn(String secret) async {
      await type('email', email);
      await type('password', secret);
      await tap(find.text('Sign in'));
    }

    final server = PretendServer();
    final opened = <Uri>[];
    late PickedFile next;
    tester.view
      ..physicalSize = const Size(1280, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AdminApp(
        settings: development,
        release: false,
        send: server.send,
        sections: [
          panelSections.first,
          PanelSection(
            title: 'Quran copies',
            icon: Icons.menu_book,
            builder: (context, api) => QuranCopiesPage(
              api,
              openTab: opened.add,
              pickFile: (_) async => next,
            ),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // 1
    await signIn('not-the-password');
    expect(find.text('Wrong email or password.'), findsOneWidget);
    await signIn(password);

    // 2
    named('App settings');
    await type('ios-latest', '2.1.0');
    await type('ios-minimum', '2.1.0');
    await press('Save iOS');
    await type('confirm-version', '2.1.0');
    await confirm('Force update');
    expect(find.text('Saved.'), findsOneWidget);

    // 3
    await press('Quran copies');
    await press('Add a copy');
    await type('id', 'trial_copy');
    await type('name', 'Trial');
    await type('description', 'Not a Quran');
    await press('Arabic');
    next = picture;
    await tap(find.byKey(const Key('choose-preview')));
    final pdf = File('docs/trial/TEST-ONLY.pdf').readAsBytesSync();
    next = PickedFile('TEST-ONLY.pdf', size: pdf.length, start: pdf);
    await tap(find.byKey(const Key('choose-pdf')));
    await type(
      'surahs',
      File('docs/trial/surah-pages.json').readAsStringSync(),
    );
    await type('juz', File('docs/trial/juz-pages.json').readAsStringSync());
    await type('position', '1');
    await press('Save as draft');

    // 4
    await press('Open the PDF');
    expect(opened, hasLength(1));
    await press('Record the review');
    await press('Passed');
    final today = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    await type('date', today);
    await tap(find.byKey(const Key('pages-checked')));
    await tap(find.byKey(const Key('no-page-missing')));
    await press('Record the result');
    await confirm('Record Passed');
    await press('Back to the copy');
    await press('Publish');
    await confirm('Publish');
    expect(find.text('Published.'), findsOneWidget);
    await press('Back');
    await press('Withdraw a wrong copy');
    await press('No replacement');
    await press('Continue');
    await confirm('Withdraw trial_copy');
    expect(server.copies['trial_copy']!['state'], 'withdrawn');
    await press('Back');

    // 5
    await tap(find.byType(BackButton));
    server.down = true;
    await press('Reload');
    expect(find.textContaining('No answer from the server.'), findsOneWidget);

    // 6
    server
      ..down = false
      ..endSessions();
    await press('Retry');
    expect(find.textContaining('Your sign-in ended.'), findsOneWidget);
    await signIn(password);
    expect(find.text('trial_copy'), findsOneWidget);
  });
}
