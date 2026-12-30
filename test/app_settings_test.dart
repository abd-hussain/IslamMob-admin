import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/api.dart';
import 'package:islam_mob_admin/app_settings.dart';
import 'package:islam_mob_admin/main.dart';
import 'package:islam_mob_admin/settings.dart';
import 'package:islam_mob_admin/transport.dart';

import 'pretend_server.dart';

const read = 'GET /v1/admin/app-settings';
const saveIos = 'PUT /v1/admin/app-settings/ios';
const saveAndroid = 'PUT /v1/admin/app-settings/android';

Future<PretendServer> open(
  WidgetTester tester, {
  PretendServer? server,
  PanelSettings settings = development,
}) async {
  server ??= PretendServer(environment: settings.environment);
  tester.view
    ..physicalSize = const Size(1280, 1000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AdminApp(settings: settings, release: false, send: server.send),
  );
  await tester.pumpAndSettle();
  await signIn(tester);
  return server;
}

Future<void> signIn(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('email')), email);
  await tester.enterText(find.byKey(const Key('password')), password);
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
}

/// A server where both platforms are filled in with 2.1.0.
PretendServer filled({String environment = 'development'}) =>
    PretendServer(environment: environment)
      ..fill('ios', '2.1.0', '2.1.0')
      ..fill('android', '2.1.0', '2.1.0');

Finder field(String name) => find.byKey(Key(name));

String textOf(WidgetTester tester, String name) =>
    tester.widget<TextField>(field(name)).controller!.text;

Future<void> type(
  WidgetTester tester, {
  String platform = 'ios',
  String? latest,
  String? minimum,
}) async {
  if (latest != null) {
    await tester.enterText(field('$platform-latest'), latest);
  }
  if (minimum != null) {
    await tester.enterText(field('$platform-minimum'), minimum);
  }
}

Future<void> press(WidgetTester tester, String key) async {
  await tester.ensureVisible(field(key));
  await tester.tap(field(key));
  await tester.pumpAndSettle();
}

/// Types in the confirmation and says yes.
Future<void> confirm(WidgetTester tester, {String? typed}) async {
  if (typed != null) {
    await tester.enterText(field('confirm-version'), typed);
    await tester.pump();
  }
  await press(tester, 'confirm-yes');
}

bool canConfirm(WidgetTester tester) =>
    tester.widget<FilledButton>(field('confirm-yes')).enabled;

Finder inDialog(String text) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.textContaining(text),
);

final dialog = find.byType(AlertDialog);
final reminder = find.textContaining('Now Firebase, by hand');

void main() {
  group('reading', () {
    testWidgets('a platform without settings says so, the other shows them', (
      tester,
    ) async {
      final server = PretendServer()..fill('android', '3.0.0', '2.1.0');
      await open(tester, server: server);

      expect(find.text('Not filled in yet'), findsOneWidget);
      expect(
        find.textContaining('Saved now: latest 3.0.0, minimum 2.1.0'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Last saved: 2026-12-29 12:00 UTC'),
        findsOneWidget,
      );
      expect(textOf(tester, 'ios-latest'), isEmpty);
      expect(textOf(tester, 'android-latest'), '3.0.0');
      expect(textOf(tester, 'android-minimum'), '2.1.0');
      expect(find.textContaining('reads Firebase'), findsOneWidget);
    });

    testWidgets('loading, an error with Retry, then the page', (tester) async {
      final answer = Completer<ApiResponse>();
      final server = PretendServer()..answers[read] = () => answer.future;
      tester.view
        ..physicalSize = const Size(1280, 1000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        AdminApp(settings: development, release: false, send: server.send),
      );
      await tester.pumpAndSettle();
      await tester.enterText(field('email'), email);
      await tester.enterText(field('password'), password);
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      answer.complete(reply(500));
      await tester.pumpAndSettle();
      expect(find.textContaining('server had a problem'), findsOneWidget);
      expect(find.text('Not filled in yet'), findsNothing);

      server.answers.clear();
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Not filled in yet'), findsNWidgets(2));
    });

    for (final (name, body) in <(String, Object)>[
      ('nothing', <String, Object>{}),
      ('one platform only', {'ios': null}),
      (
        'a record without a minimum',
        {
          'ios': {'latest_version': '3.0.0'},
          'android': null,
        },
      ),
      ('a list', <Object>[]),
    ]) {
      testWidgets('$name is not taken for "Not filled in yet"', (tester) async {
        final server = PretendServer()..answers[read] = () => reply(200, body);
        await open(tester, server: server);

        expect(find.textContaining('cannot read'), findsOneWidget);
        expect(find.text('Not filled in yet'), findsNothing);
        expect(field('ios-save'), findsNothing);
      });
    }
  });

  group('this update corrects prayer times', () {
    bool switchedOn(WidgetTester tester, String platform) => tester
        .widget<SwitchListTile>(field('$platform-corrects-prayer-times'))
        .value;

    testWidgets('empty and older settings default to off', (tester) async {
      final server = PretendServer()..fill('android', '2.1.0', '2.1.0');
      server.settings['android']!.remove('corrects_prayer_times');
      await open(tester, server: server);

      expect(find.text('This update corrects prayer times'), findsNWidgets(2));
      expect(
        find.textContaining('the app hides prayer times'),
        findsNWidgets(2),
      );
      expect(switchedOn(tester, 'ios'), isFalse);
      expect(switchedOn(tester, 'android'), isFalse);
    });

    for (final invalid in [null, 'false', 1]) {
      testWidgets('rejects a non-boolean value ($invalid)', (tester) async {
        final server = filled();
        server.settings['ios']!['corrects_prayer_times'] = invalid;
        await open(tester, server: server);
        expect(find.textContaining('cannot read'), findsOneWidget);
        expect(field('ios-save'), findsNothing);
      });
    }

    testWidgets('only the switch changes, with confirmation, on Android', (
      tester,
    ) async {
      final server = await open(
        tester,
        settings: production,
        server: filled(environment: 'production'),
      );
      await press(tester, 'android-corrects-prayer-times');
      await press(tester, 'android-save');
      expect(inDialog('PRODUCTION · Android'), findsOneWidget);
      expect(inDialog('from off to on'), findsOneWidget);
      expect(field('confirm-version'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(server.saved, isEmpty);
      expect(switchedOn(tester, 'android'), isTrue);

      await press(tester, 'android-save');
      await confirm(tester);
      expect(server.saved.single, {
        'latest_version': '2.1.0',
        'min_supported_version': '2.1.0',
        'corrects_prayer_times': true,
      });
      expect(server.settings['android']!['corrects_prayer_times'], isTrue);
      expect(server.settings['ios']!['corrects_prayer_times'], isFalse);
      expect(reminder, findsNothing);
      await press(tester, 'android-save');
      expect(find.textContaining('Nothing changed'), findsOneWidget);
    });

    testWidgets('keeps on across version edits until explicitly turned off', (
      tester,
    ) async {
      final server = filled()
        ..fill('ios', '2.1.0', '2.1.0', correctsPrayerTimes: true);
      await open(tester, server: server);
      expect(switchedOn(tester, 'ios'), isTrue);
      expect(switchedOn(tester, 'android'), isFalse);
      await type(tester, latest: '3.0.0');
      await press(tester, 'ios-save');
      await confirm(tester);
      expect(server.settings['ios']!['corrects_prayer_times'], isTrue);

      await press(tester, 'ios-corrects-prayer-times');
      await press(tester, 'ios-reload');
      expect(switchedOn(tester, 'ios'), isFalse);
      await press(tester, 'ios-save');
      expect(inDialog('from on to off'), findsOneWidget);
      await confirm(tester);
      expect(server.settings['ios']!['corrects_prayer_times'], isFalse);
      expect(switchedOn(tester, 'ios'), isFalse);
    });

    testWidgets('a switch change elsewhere stops an outdated save', (
      tester,
    ) async {
      final server = await open(tester, server: filled());
      await type(tester, latest: '3.0.0');
      await press(tester, 'ios-save');
      server.settings['ios']!['corrects_prayer_times'] = true;
      await confirm(tester);
      expect(server.saved, isEmpty);
      expect(find.textContaining('changed meanwhile'), findsOneWidget);
      expect(switchedOn(tester, 'ios'), isTrue);
      expect(textOf(tester, 'ios-latest'), '3.0.0');
    });

    testWidgets('"Saved now" says on or off, as saved and not as switched', (
      tester,
    ) async {
      final server = filled()
        ..fill('ios', '2.1.0', '2.1.0', correctsPrayerTimes: true);
      await open(tester, server: server);
      const on = 'This update corrects prayer times: on';
      const off = 'This update corrects prayer times: off';
      expect(find.textContaining(on), findsOneWidget);
      expect(find.textContaining(off), findsOneWidget);

      await press(tester, 'android-corrects-prayer-times');
      expect(find.textContaining(on), findsOneWidget);
      expect(find.textContaining(off), findsOneWidget);

      await press(tester, 'android-save');
      await confirm(tester);
      expect(find.textContaining(on), findsNWidgets(2));
      expect(find.textContaining(off), findsNothing);
    });

    testWidgets('the confirmation says what people will see', (tester) async {
      await open(tester, server: filled());
      const hidden =
          'People who must update will not see prayer times in that message.';
      const shown =
          'People who must update will still see prayer times in that message.';

      await press(tester, 'ios-corrects-prayer-times');
      await press(tester, 'ios-save');
      expect(inDialog(hidden), findsOneWidget);
      expect(inDialog(shown), findsNothing);
      await confirm(tester);

      await press(tester, 'ios-corrects-prayer-times');
      await press(tester, 'ios-save');
      expect(inDialog(shown), findsOneWidget);
      expect(inDialog(hidden), findsNothing);
    });

    for (final (name, stored, words) in [
      ('nothing was stored', false, 'It may have saved'),
      ('only the versions were stored', true, 'changed meanwhile'),
    ]) {
      testWidgets('a 200 answer without the value, $name: not "Saved."', (
        tester,
      ) async {
        final server = await open(tester, server: filled());
        await type(tester, latest: '3.0.0');
        await press(tester, 'ios-corrects-prayer-times');
        await press(tester, 'ios-save');
        server.answers[saveIos] = () {
          if (stored) server.fill('ios', '3.0.0', '2.1.0');
          return reply(200, {
            'platform': 'ios',
            'latest_version': '3.0.0',
            'min_supported_version': '2.1.0',
            'updated_at': '2026-12-29T13:00:00Z',
          });
        };
        await confirm(tester);

        expect(find.text('Saved.'), findsNothing);
        expect(find.textContaining('Saved:'), findsNothing);
        expect(find.textContaining(words), findsOneWidget);
        expect(switchedOn(tester, 'ios'), isTrue);
      });
    }

    testWidgets('matching versions alone cannot confirm a lost save', (
      tester,
    ) async {
      final server = await open(tester, server: filled());
      await type(tester, latest: '3.0.0');
      await press(tester, 'ios-corrects-prayer-times');
      await press(tester, 'ios-save');
      server.answers[saveIos] = () {
        server.fill('ios', '3.0.0', '2.1.0');
        return reply(500);
      };
      await confirm(tester);
      expect(find.textContaining('Saved:'), findsNothing);
      expect(find.textContaining('changed meanwhile'), findsOneWidget);
      expect(switchedOn(tester, 'ios'), isTrue);
    });
  });

  group('the version rules', () {
    for (final (latest, minimum, words) in [
      ('', '', 'Fill in both versions.'),
      ('3.0.0', '', 'Fill in both versions.'),
      ('3.0', '2.1.0', 'Latest must be three single digits'),
      ('2.10.0', '2.1.0', 'Latest must be three single digits'),
      ('v3.0.0', '2.1.0', 'Latest must be three single digits'),
      ('٣.٠.٠', '2.1.0', 'Latest must be three single digits'),
      ('3.0.0', '2.1', 'Minimum must be three single digits'),
      ('3.0.0', '3.0.1', 'The minimum cannot be above the latest version.'),
    ]) {
      testWidgets('"$latest" and "$minimum" are refused', (tester) async {
        final server = await open(tester);
        server.requests.clear();
        await type(tester, latest: latest, minimum: minimum);
        await press(tester, 'ios-save');

        expect(find.textContaining(words), findsOneWidget);
        expect(dialog, findsNothing);
        expect(server.requests, isEmpty);
      });
    }

    test('what the server accepts passes', () {
      expect(versionsProblem('3.0.0', '3.0.0'), isNull);
      expect(versionsProblem('3.0.0', '2.9.9'), isNull);
      expect(versionsProblem('0.0.0', '0.0.0'), isNull);
    });

    testWidgets('without a change nothing is sent', (tester) async {
      final server = await open(tester, server: filled());
      server.requests.clear();
      await press(tester, 'ios-save');

      expect(find.textContaining('Nothing changed'), findsOneWidget);
      expect(dialog, findsNothing);
      expect(server.requests, isEmpty);
    });

    testWidgets('outer spaces are not sent', (tester) async {
      final server = await open(tester, server: filled());
      await type(tester, latest: ' 3.0.0 ');
      await press(tester, 'ios-save');
      await confirm(tester);

      expect(server.saved, [
        {
          'latest_version': '3.0.0',
          'min_supported_version': '2.1.0',
          'corrects_prayer_times': false,
        },
      ]);
    });
  });

  group('saving', () {
    testWidgets('asks first, reads again, then sends', (tester) async {
      final server = await open(tester, server: filled());
      await type(tester, latest: '3.0.0');
      server.requests.clear();
      await press(tester, 'ios-save');

      expect(inDialog('DEVELOPMENT · iOS'), findsOneWidget);
      expect(inDialog('Latest: from 2.1.0 to 3.0.0'), findsOneWidget);
      expect(inDialog('Minimum: 2.1.0 (no change)'), findsOneWidget);
      expect(inDialog('in the store?'), findsNothing);
      expect(
        inDialog('Save only if the store already shows 3.0.0.'),
        findsOneWidget,
      );
      expect(field('confirm-version'), findsNothing);
      expect(server.requests, isEmpty);

      await confirm(tester);

      expect(server.routes, ['GET /health', read, 'GET /health', saveIos]);
      expect(server.saved, [
        {
          'latest_version': '3.0.0',
          'min_supported_version': '2.1.0',
          'corrects_prayer_times': false,
        },
      ]);
      expect(find.text('Saved.'), findsOneWidget);
      expect(
        find.textContaining('latest 3.0.0, minimum 2.1.0'),
        findsOneWidget,
      );
      // Development values must never go to Firebase.
      expect(reminder, findsNothing);
      expect(server.settings['android']!['latest_version'], '2.1.0');
    });

    testWidgets('Cancel sends nothing and keeps what was typed', (
      tester,
    ) async {
      final server = await open(tester, server: filled());
      await type(tester, latest: '3.0.0', minimum: '3.0.0');
      server.requests.clear();
      await press(tester, 'ios-save');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(server.requests, isEmpty);
      expect(textOf(tester, 'ios-latest'), '3.0.0');
      expect(textOf(tester, 'ios-minimum'), '3.0.0');
    });

    testWidgets('Android says Android and saves only Android', (tester) async {
      final server = await open(tester, server: filled());
      await type(tester, platform: 'android', latest: '3.0.0');
      await press(tester, 'android-save');
      expect(inDialog('DEVELOPMENT · Android'), findsOneWidget);
      await confirm(tester);

      expect(server.routes, contains(saveAndroid));
      expect(server.routes, isNot(contains(saveIos)));
      expect(server.settings['ios']!['latest_version'], '2.1.0');
    });

    testWidgets('Enter in a field asks, and does not save by itself', (
      tester,
    ) async {
      final server = await open(tester, server: filled());
      await type(tester, latest: '3.0.0');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(dialog, findsOneWidget);
      expect(server.saved, isEmpty);
    });
  });

  group('a forced update', () {
    for (final (name, server) in [
      ('the first save', PretendServer()),
      ('a higher minimum', filled()),
    ]) {
      testWidgets('$name needs the version typed', (tester) async {
        await open(tester, server: server);
        await type(tester, latest: '3.0.0', minimum: '3.0.0');
        await press(tester, 'ios-corrects-prayer-times');
        await press(tester, 'ios-save');

        expect(inDialog('DEVELOPMENT · iOS'), findsOneWidget);
        expect(
          inDialog('Is 3.0.0 in the store? Everyone below it must update.'),
          findsOneWidget,
        );
        for (final wrong in ['', '3.0', '2.1.0', '3.0.1']) {
          await tester.enterText(field('confirm-version'), wrong);
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
          expect(canConfirm(tester), isFalse, reason: '"$wrong"');
          expect(dialog, findsOneWidget, reason: '"$wrong"');
        }
        expect(server.saved, isEmpty);

        await confirm(tester, typed: '3.0.0');

        expect(server.saved, [
          {
            'latest_version': '3.0.0',
            'min_supported_version': '3.0.0',
            'corrects_prayer_times': true,
            'confirm_min_supported_version': '3.0.0',
          },
        ]);
        expect(find.text('Saved.'), findsOneWidget);
      });
    }

    testWidgets('the first save says nothing was filled in', (tester) async {
      await open(tester);
      await type(tester, latest: '3.0.0', minimum: '2.1.0');
      await press(tester, 'ios-save');

      expect(inDialog('Latest: from not filled in to 3.0.0'), findsOneWidget);
      expect(inDialog('Is 2.1.0 in the store?'), findsOneWidget);
    });

    testWidgets('a lower minimum forces nobody', (tester) async {
      final server = await open(
        tester,
        server: PretendServer()..fill('ios', '3.0.0', '3.0.0'),
      );
      await type(tester, minimum: '2.1.0');
      await press(tester, 'ios-save');
      expect(field('confirm-version'), findsNothing);
      expect(inDialog('store already shows'), findsNothing);
      await confirm(tester);

      expect(server.saved, [
        {
          'latest_version': '3.0.0',
          'min_supported_version': '2.1.0',
          'corrects_prayer_times': false,
        },
      ]);
    });
  });

  group('when the record changed meanwhile', () {
    testWidgets('nothing is saved, the new values show, typed text stays', (
      tester,
    ) async {
      final server = await open(tester, server: filled());
      await type(tester, latest: '3.0.0');
      await press(tester, 'ios-save');
      server.fill('ios', '2.5.0', '2.5.0');
      await confirm(tester);

      expect(server.saved, isEmpty);
      expect(find.textContaining('changed meanwhile'), findsOneWidget);
      expect(
        find.textContaining('latest 2.5.0, minimum 2.5.0'),
        findsOneWidget,
      );
      expect(textOf(tester, 'ios-latest'), '3.0.0');
      // The field nobody touched follows, so it cannot undo the other change.
      expect(textOf(tester, 'ios-minimum'), '2.5.0');

      await press(tester, 'ios-save');
      expect(inDialog('Latest: from 2.5.0 to 3.0.0'), findsOneWidget);
      await confirm(tester);
      expect(server.saved, [
        {
          'latest_version': '3.0.0',
          'min_supported_version': '2.5.0',
          'corrects_prayer_times': false,
        },
      ]);
    });

    testWidgets('the same values saved again still stop it', (tester) async {
      final server = await open(tester, server: filled());
      await type(tester, latest: '3.0.0');
      await press(tester, 'ios-save');
      server.fill('ios', '2.1.0', '2.1.0');
      await confirm(tester);

      expect(server.saved, isEmpty);
      expect(find.textContaining('changed meanwhile'), findsOneWidget);
    });

    testWidgets('a record filled in meanwhile stops the first save', (
      tester,
    ) async {
      final server = await open(tester);
      await type(tester, latest: '3.0.0', minimum: '2.1.0');
      await press(tester, 'ios-save');
      server.fill('ios', '2.1.0', '2.1.0');
      await confirm(tester, typed: '2.1.0');

      expect(server.saved, isEmpty);
      expect(find.textContaining('changed meanwhile'), findsOneWidget);
    });

    testWidgets('a change to the other platform does not stop it', (
      tester,
    ) async {
      final server = await open(tester, server: filled());
      await type(tester, latest: '3.0.0');
      await press(tester, 'ios-save');
      server.fill('android', '2.5.0', '2.5.0');
      await confirm(tester);

      expect(server.saved, hasLength(1));
    });

    testWidgets('Reload shows it and keeps what was typed', (tester) async {
      final server = await open(tester, server: filled());
      await type(tester, latest: '3.0.0');
      server.fill('ios', '2.5.0', '2.5.0');
      await press(tester, 'ios-reload');

      expect(
        find.textContaining('latest 2.5.0, minimum 2.5.0'),
        findsOneWidget,
      );
      expect(textOf(tester, 'ios-latest'), '3.0.0');
      expect(textOf(tester, 'ios-minimum'), '2.5.0');
      expect(server.saved, isEmpty);
    });
  });

  group('a save that fails', () {
    Future<PretendServer> ready(WidgetTester tester) async {
      final server = await open(tester, server: filled());
      await type(tester, latest: '3.0.0', minimum: '3.0.0');
      await press(tester, 'ios-save');
      return server;
    }

    void expectKept(WidgetTester tester) {
      expect(textOf(tester, 'ios-latest'), '3.0.0');
      expect(textOf(tester, 'ios-minimum'), '3.0.0');
      expect(find.text('Saved.'), findsNothing);
    }

    testWidgets('the read before it fails: nothing is sent', (tester) async {
      final server = await ready(tester);
      server.answers[read] = () => reply(500);
      await confirm(tester, typed: '3.0.0');

      expect(server.saved, isEmpty);
      expect(find.textContaining('Nothing was saved.'), findsOneWidget);
      expectKept(tester);
    });

    testWidgets('the read before it is unreadable: nothing is sent', (
      tester,
    ) async {
      final server = await ready(tester);
      server.answers[read] = () => const ApiResponse(200, '<html>');
      await confirm(tester, typed: '3.0.0');

      expect(server.saved, isEmpty);
      expect(find.textContaining('Nothing was saved.'), findsOneWidget);
      expectKept(tester);
    });

    testWidgets('another environment: blocked, nothing read or sent', (
      tester,
    ) async {
      final server = await ready(tester);
      server.environment = 'production';
      server.requests.clear();
      await confirm(tester, typed: '3.0.0');

      expect(server.routes, ['GET /health']);
      expect(find.textContaining('Wrong server.'), findsOneWidget);
    });

    testWidgets('a 409 with nothing changed shows the server\'s words', (
      tester,
    ) async {
      final server = await ready(tester);
      server.answers[saveIos] = () =>
          reply(409, {'detail': 'Confirm the higher minimum version'});
      await confirm(tester, typed: '3.0.0');

      expect(find.text('Confirm the higher minimum version'), findsOneWidget);
      expectKept(tester);
    });

    testWidgets('a 409 after a change shows the new values', (tester) async {
      final server = await ready(tester);
      server.answers[saveIos] = () {
        server.fill('ios', '3.0.0', '3.0.0');
        return reply(409, {'detail': 'Refused'});
      };
      await confirm(tester, typed: '3.0.0');

      expect(find.textContaining('Refused'), findsOneWidget);
      expect(find.textContaining('changed meanwhile'), findsOneWidget);
      // Somebody else's save is not reported as this one.
      expect(find.textContaining('Saved:'), findsNothing);
    });

    testWidgets('422 names the field', (tester) async {
      final server = await ready(tester);
      server.answers[saveIos] = () => reply(422, {
        'detail': [
          {
            'loc': ['body', 'latest_version'],
            'msg': 'Refused here',
          },
        ],
      });
      await confirm(tester, typed: '3.0.0');

      expect(find.text('latest_version: Refused here'), findsOneWidget);
      expectKept(tester);
    });

    testWidgets('no answer and not saved: it says so, sent once', (
      tester,
    ) async {
      final server = await ready(tester);
      server.answers[saveIos] = () => throw StateError('gone');
      server.requests.clear();
      await confirm(tester, typed: '3.0.0');

      expect(find.textContaining('It may have saved'), findsOneWidget);
      expect(server.routes, [
        'GET /health',
        read,
        'GET /health',
        saveIos,
        read,
      ]);
      expectKept(tester);
    });

    for (final (name, answer) in <(String, ApiResponse Function())>[
      ('no answer', () => throw StateError('gone')),
      ('a 500', () => reply(500)),
      ('an unreadable answer', () => const ApiResponse(200, '<html>')),
      ('an empty answer', () => const ApiResponse(200)),
      ('an answer without the values', () => reply(200, {'platform': 'ios'})),
    ]) {
      testWidgets('$name after it saved: reads and says it is saved', (
        tester,
      ) async {
        final server = await ready(tester);
        server.answers[saveIos] = () {
          server.fill('ios', '3.0.0', '3.0.0');
          return answer();
        };
        await confirm(tester, typed: '3.0.0');

        expect(
          find.text('Saved: the server now has these values.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('latest 3.0.0, minimum 3.0.0'),
          findsOneWidget,
        );
      });
    }

    testWidgets('no answer and no reading either: it may have saved', (
      tester,
    ) async {
      final server = await ready(tester);
      server.answers[saveIos] = () {
        server.down = true;
        throw StateError('gone');
      };
      await confirm(tester, typed: '3.0.0');

      expect(find.textContaining('It may have saved'), findsOneWidget);
      expectKept(tester);
    });

    testWidgets('401 asks to sign in again and keeps what was typed', (
      tester,
    ) async {
      final server = await ready(tester);
      server.endSessions();
      await confirm(tester, typed: '3.0.0');

      expect(field('password'), findsOneWidget);
      expect(server.saved, isEmpty);
      await signIn(tester);

      expectKept(tester);
      expect(find.textContaining('Your sign-in ended.'), findsOneWidget);
      expect(tester.widget<FilledButton>(field('ios-save')).enabled, isTrue);
    });

    testWidgets('the sign-in ends while the confirmation is open', (
      tester,
    ) async {
      final server = await ready(tester);
      await tester.pump(Api.sessionLength);
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);

      await signIn(tester);
      // Still asked, and still to be typed.
      expect(dialog, findsOneWidget);
      expect(canConfirm(tester), isFalse);
      expect(server.saved, isEmpty);
      await confirm(tester, typed: '3.0.0');
      expect(server.saved, hasLength(1));
    });

    testWidgets('while it is being sent, it cannot be sent twice', (
      tester,
    ) async {
      final answer = Completer<ApiResponse>();
      final server = await ready(tester);
      server.answers[saveIos] = () => answer.future;
      await tester.enterText(field('confirm-version'), '3.0.0');
      await tester.pump();
      await tester.tap(field('confirm-yes'));
      await tester.pumpAndSettle();

      expect(tester.widget<FilledButton>(field('ios-save')).enabled, isFalse);
      expect(tester.widget<TextButton>(field('ios-reload')).enabled, isFalse);
      expect(
        tester
            .widget<SwitchListTile>(field('ios-corrects-prayer-times'))
            .onChanged,
        isNull,
      );
      await tester.tap(field('ios-save'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(server.saved, hasLength(1));
      answer.complete(reply(500));
      await tester.pumpAndSettle();
    });

    testWidgets('leaving the page before it is sent sends nothing', (
      tester,
    ) async {
      final answer = Completer<ApiResponse>();
      final server = await ready(tester);
      server.answers[read] = () => answer.future;
      await tester.enterText(field('confirm-version'), '3.0.0');
      await tester.pump();
      await tester.tap(field('confirm-yes'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Quran copies'));
      await tester.pumpAndSettle();
      answer.complete(reply(200, server.settings));
      await tester.pumpAndSettle();

      expect(server.saved, isEmpty);
    });
  });

  group('production', () {
    testWidgets('is named in the confirmation, then reminds about Firebase', (
      tester,
    ) async {
      await open(
        tester,
        settings: production,
        server: filled(environment: 'production'),
      );
      expect(find.textContaining('development values'), findsNothing);
      await type(tester, platform: 'android', latest: '3.0.0', minimum: '3.0.0');
      await press(tester, 'android-save');
      expect(inDialog('PRODUCTION · Android'), findsOneWidget);
      expect(reminder, findsNothing);
      await confirm(tester, typed: '3.0.0');

      expect(reminder, findsOneWidget);
      expect(
        find.textContaining(
          'version/android set latestVersion to 3.0.0 and '
          'minSupportedVersion to 3.0.0',
        ),
        findsOneWidget,
      );

      // It stays while the founder goes on typing.
      await type(tester, platform: 'android', latest: '3.0.1');
      await tester.pump();
      expect(reminder, findsOneWidget);
    });

    /// Production, after iOS was saved with latest 3.0.0.
    Future<PretendServer> reminded(WidgetTester tester) async {
      final server = await open(
        tester,
        settings: production,
        server: filled(environment: 'production'),
      );
      await type(tester, latest: '3.0.0');
      await press(tester, 'ios-save');
      await confirm(tester);
      expect(reminder, findsOneWidget);
      return server;
    }

    Finder reminding(String latest) =>
        find.textContaining('set latestVersion to $latest ');

    testWidgets('a switch-only save keeps the reminder', (tester) async {
      final server = await reminded(tester);
      await press(tester, 'ios-corrects-prayer-times');
      await press(tester, 'ios-save');
      expect(reminding('3.0.0'), findsOneWidget);
      await confirm(tester);

      expect(server.saved, hasLength(2));
      expect(find.text('Saved.'), findsOneWidget);
      expect(reminding('3.0.0'), findsOneWidget);
    });

    for (final (name, answer) in <(String, ApiResponse Function())>[
      ('refused', () => reply(409, {'detail': 'Refused'})),
      ('lost', () => throw StateError('gone')),
    ]) {
      testWidgets('a $name switch-only save keeps the reminder', (
        tester,
      ) async {
        final server = await reminded(tester);
        server.answers[saveIos] = answer;
        await press(tester, 'ios-corrects-prayer-times');
        await press(tester, 'ios-save');
        await confirm(tester);

        expect(reminding('3.0.0'), findsOneWidget);
      });
    }

    testWidgets('a cancelled save and a Reload keep the reminder', (
      tester,
    ) async {
      final server = await reminded(tester);
      await type(tester, latest: '3.0.1');
      await press(tester, 'ios-save');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(reminding('3.0.0'), findsOneWidget);

      server.fill('ios', '3.0.0', '2.1.0', correctsPrayerTimes: true);
      await press(tester, 'ios-reload');
      expect(reminding('3.0.0'), findsOneWidget);
    });

    testWidgets('a new version save replaces the reminder', (tester) async {
      await reminded(tester);
      await type(tester, latest: '3.0.1');
      await press(tester, 'ios-save');
      await confirm(tester);

      expect(reminding('3.0.0'), findsNothing);
      expect(reminding('3.0.1'), findsOneWidget);
    });

    for (final (name, latest, minimum) in [
      ('latest', '3.0.1', '2.1.0'),
      ('minimum', '3.0.0', '3.0.0'),
    ]) {
      testWidgets('a $name changed elsewhere removes the old reminder', (
        tester,
      ) async {
        final server = await reminded(tester);
        server.fill('ios', latest, minimum);
        await press(tester, 'ios-reload');

        expect(reminder, findsNothing);
      });
    }

    testWidgets('reminds also when the answer was lost', (tester) async {
      final server = filled(environment: 'production');
      server.answers[saveIos] = () {
        server.fill('ios', '3.0.0', '2.1.0');
        throw StateError('gone');
      };
      await open(tester, settings: production, server: server);
      await type(tester, latest: '3.0.0');
      await press(tester, 'ios-save');
      await confirm(tester);

      expect(reminder, findsOneWidget);
    });

    testWidgets('a refused save gives no reminder', (tester) async {
      final server = filled(environment: 'production')
        ..answers[saveIos] = () => reply(409, {'detail': 'Refused'});
      await open(tester, settings: production, server: server);
      await type(tester, latest: '3.0.0');
      await press(tester, 'ios-save');
      await confirm(tester);

      expect(reminder, findsNothing);
    });
  });
}
