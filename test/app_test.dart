import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/fonts.dart';
import 'package:islam_mob_admin/health.dart';
import 'package:islam_mob_admin/main.dart';
import 'package:islam_mob_admin/settings.dart';
import 'package:islam_mob_admin/transport.dart';

import 'pretend_server.dart';

/// Only the sign-in page has it.
final signInPage = find.byKey(const Key('password'));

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
      final server = PretendServer();
      await tester.pumpWidget(AdminApp(send: server.send));
      await tester.pumpAndSettle();

      expect(find.textContaining('ENVIRONMENT is not set.'), findsOneWidget);
      expect(signInPage, findsNothing);
      expect(find.text('DEVELOPMENT'), findsNothing);
      expect(server.requests, isEmpty);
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

    test('a route address has one slash', () {
      const settings = PanelSettings(
        environment: 'development',
        api: 'http://localhost:8000/',
      );
      expect('${settings.healthUrl}', 'http://localhost:8000/health');
      expect(
        '${settings.url('/v1/admin/login')}',
        'http://localhost:8000/v1/admin/login',
      );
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
        final server = PretendServer(environment: settings.environment);
        await tester.pumpWidget(
          AdminApp(settings: settings, release: false, send: server.send),
        );
        await tester.pumpAndSettle();

        expect(server.requests.single.url, settings.healthUrl);
        expect(server.requests.single.headers, isEmpty);
        expect(find.text(settings.environment.toUpperCase()), findsOneWidget);
        expect(signInPage, findsOneWidget);
        expect(
          tester.widget<Title>(find.byType(Title)).title,
          startsWith(settings.environment.toUpperCase()),
        );
      });
    }

    for (final (settings, other) in [
      (development, 'production'),
      (production, 'development'),
    ]) {
      testWidgets('a $other server blocks a ${settings.environment} panel', (
        tester,
      ) async {
        final server = PretendServer(environment: other);
        await tester.pumpWidget(
          AdminApp(settings: settings, release: false, send: server.send),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Wrong server.'), findsOneWidget);
        expect(signInPage, findsNothing);
        expect(find.text(settings.environment.toUpperCase()), findsOneWidget);
      });
    }

    testWidgets('no answer shows Retry, and Retry asks again', (tester) async {
      final server = PretendServer()..down = true;
      await tester.pumpWidget(
        AdminApp(settings: development, release: false, send: server.send),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Cannot confirm the development'),
        findsOneWidget,
      );
      expect(find.textContaining('secret detail'), findsNothing);
      expect(signInPage, findsNothing);

      server.down = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(server.routes, ['GET /health', 'GET /health']);
      expect(signInPage, findsOneWidget);
    });

    testWidgets('a silent server stops loading after 10 seconds', (
      tester,
    ) async {
      final server = PretendServer()
        ..answers['GET /health'] = () => Completer<ApiResponse>().future;
      await tester.pumpWidget(
        AdminApp(settings: development, release: false, send: server.send),
      );
      await tester.pump(const Duration(seconds: 9));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(signInPage, findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('the bar stays above a dialog', (tester) async {
      final server = PretendServer(environment: 'production');
      await tester.pumpWidget(
        AdminApp(settings: production, release: true, send: server.send),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('email')), email);
      await tester.enterText(signInPage, password);
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      unawaited(
        showDialog<void>(
          context: tester.element(find.text('Sign out')),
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

  group('nothing loads from Google', () {
    test('the web files point at the panel\'s own address', () {
      final bootstrap = File('web/flutter_bootstrap.js').readAsStringSync();
      expect(bootstrap, contains('canvasKitBaseUrl: "canvaskit/"'));
      expect(bootstrap, contains('fontFallbackBaseUrl: "fonts-fallback/"'));
      for (final path in ['web/index.html', 'web/flutter_bootstrap.js']) {
        expect(
          File(path).readAsStringSync(),
          isNot(matches(RegExp('https?://|gstatic|googleapis'))),
          reason: path,
        );
      }
    });

    test('the start command and GitHub build without the web copy', () {
      for (final path in ['scripts.sh', '.github/workflows/check.yml']) {
        expect(
          File(path).readAsStringSync(),
          contains('--no-web-resources-cdn'),
          reason: path,
        );
      }
    });

    test('the font files are sorted into their families', () {
      expect(fontFamilyOf('assets/fonts/Roboto-Bold.ttf'), 'Roboto');
      expect(
        fontFamilyOf('assets/fonts/NotoSansArabic-Regular.ttf'),
        arabicFamily,
      );
      expect(fontFamilyOf('assets/fonts/README.md'), isNull);
      expect(fontFamilyOf('fonts/MaterialIcons-Regular.otf'), isNull);
    });
  });
}
