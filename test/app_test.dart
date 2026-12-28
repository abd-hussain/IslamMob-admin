import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/health.dart';
import 'package:islam_mob_admin/main.dart';
import 'package:islam_mob_admin/settings.dart';

const development = PanelSettings(
  environment: 'development',
  api: 'http://localhost:8000',
);
const production = PanelSettings(
  environment: 'production',
  api: 'https://api.example.org',
);
const notBuilt = 'Sign-in is not built yet.';

PanelSettings fromFile(String path) {
  final json = jsonDecode(File(path).readAsStringSync()) as Map;
  return PanelSettings(
    environment: json['ENVIRONMENT'] as String,
    api: json['API'] as String,
  );
}

void main() {
  group('settings', () {
    testWidgets('built without settings, the panel is blocked and asks nobody', (
      tester,
    ) async {
      var asked = false;
      await tester.pumpWidget(
        AdminApp(
          serverEnvironment: (_) async {
            asked = true;
            return 'development';
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('ENVIRONMENT is not set.'), findsOneWidget);
      expect(find.text(notBuilt), findsNothing);
      expect(find.text('DEVELOPMENT'), findsNothing);
      expect(asked, isFalse);
    });

    test('missing and invalid values are refused', () {
      for (final (environment, api, problem) in [
        ('', 'https://a.example', 'ENVIRONMENT is not set.'),
        ('dev', 'https://a.example', 'must be development or production'),
        ('Production', 'https://a.example', 'must be development or production'),
        ('development', '', 'API is not set.'),
        ('development', 'localhost:8000', 'not a server address'),
        ('development', '/v1', 'not a server address'),
        ('development', 'ftp://a.example', 'not a server address'),
        ('development', 'https://', 'not a server address'),
        ('development', 'https://a.example?x=1', 'not a server address'),
        ('development', 'https://a.example#x', 'not a server address'),
        ('production', 'http://a.example', 'https://'),
      ]) {
        final settings = PanelSettings(environment: environment, api: api);
        expect(
          settings.problem(release: false),
          contains(problem),
          reason: '"$environment" "$api"',
        );
      }
    });

    test('a release build refuses http, also in development', () {
      expect(development.problem(release: false), isNull);
      expect(development.problem(release: true), contains('https://'));
      expect(production.problem(release: true), isNull);
    });

    test('a password in the address is refused and not repeated', () {
      const settings = PanelSettings(
        environment: 'development',
        api: 'https://me:secret-word@a.example',
      );
      expect(settings.problem(release: false), isNot(contains('secret-word')));
      expect(settings.problem(release: false), isNotNull);
    });

    test('the health address has one slash', () {
      const settings = PanelSettings(
        environment: 'development',
        api: 'http://localhost:8000/',
      );
      expect('${settings.healthUrl}', 'http://localhost:8000/health');
    });

    test('each config file names its own environment', () {
      final dev = fromFile('config/dev.json');
      expect(dev.environment, 'development');
      expect(dev.problem(release: false), isNull);

      final prod = fromFile('config/prod.json');
      expect(prod.environment, 'production');
      // Empty until a production host is chosen: the panel is then blocked.
      expect(prod.api, anyOf(isEmpty, startsWith('https://')));
    });
  });

  group('server check', () {
    for (final settings in [development, production]) {
      testWidgets('the same ${settings.environment} opens with its bar', (
        tester,
      ) async {
        Uri? asked;
        await tester.pumpWidget(
          AdminApp(
            settings: settings,
            release: false,
            serverEnvironment: (url) async {
              asked = url;
              return settings.environment;
            },
          ),
        );
        await tester.pumpAndSettle();

        expect(asked, settings.healthUrl);
        expect(find.text(settings.environment.toUpperCase()), findsOneWidget);
        expect(find.text(notBuilt), findsOneWidget);
      });
    }

    for (final (settings, server) in [
      (development, 'production'),
      (production, 'development'),
    ]) {
      testWidgets('a $server server blocks a ${settings.environment} panel', (
        tester,
      ) async {
        await tester.pumpWidget(
          AdminApp(
            settings: settings,
            release: false,
            serverEnvironment: (_) async => server,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Wrong server.'), findsOneWidget);
        expect(find.text(notBuilt), findsNothing);
      });
    }

    testWidgets('no answer shows Retry, and Retry asks again', (tester) async {
      var tries = 0;
      await tester.pumpWidget(
        AdminApp(
          settings: development,
          release: false,
          serverEnvironment: (_) async {
            if (++tries == 1) throw StateError('secret detail');
            return 'development';
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Cannot confirm the development'),
        findsOneWidget,
      );
      expect(find.textContaining('secret detail'), findsNothing);
      expect(find.text(notBuilt), findsNothing);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(tries, 2);
      expect(find.text(notBuilt), findsOneWidget);
    });

    testWidgets('a silent server stops loading after 10 seconds', (
      tester,
    ) async {
      await tester.pumpWidget(
        AdminApp(
          settings: development,
          release: false,
          serverEnvironment: (_) => Completer<String>().future,
        ),
      );
      await tester.pump(const Duration(seconds: 9));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text(notBuilt), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('the bar stays above a dialog', (tester) async {
      await tester.pumpWidget(
        AdminApp(
          settings: production,
          release: true,
          serverEnvironment: (_) async => 'production',
        ),
      );
      await tester.pumpAndSettle();

      unawaited(
        showDialog<void>(
          context: tester.element(find.text(notBuilt)),
          builder: (_) => const AlertDialog(content: Text('Sure?')),
        ),
      );
      await tester.pumpAndSettle();

      final bar = find.text('PRODUCTION');
      expect(bar.hitTestable(), findsOneWidget);
      expect(find.text('Sure?'), findsOneWidget);
    });

    test('only the answer of /health is believed', () {
      expect(
        environmentFromHealth('{"status":"ok","environment":"production"}'),
        'production',
      );
      for (final body in [
        '',
        '<html></html>',
        '[]',
        '{"environment":"production"}',
        '{"status":"ok"}',
        '{"status":"ok","environment":"staging"}',
        '{"status":"ok","environment":1}',
      ]) {
        expect(
          () => environmentFromHealth(body),
          throwsFormatException,
          reason: body,
        );
      }
    });
  });
}
