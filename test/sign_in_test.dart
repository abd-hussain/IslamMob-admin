/// The password field of the sign-in page, and the look it shares with the
/// other pages.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/main.dart';

import 'pretend_server.dart';

final emailField = find.byKey(const Key('email'));
final passwordField = find.byKey(const Key('password'));
final eye = find.byKey(const Key('show-password'));

TextField field(WidgetTester tester, Finder finder) =>
    tester.widget<TextField>(finder);

bool focused(WidgetTester tester, Finder finder) =>
    field(tester, finder).focusNode!.hasFocus;

/// Types where the cursor is, as a keyboard does.
Future<void> keyboard(WidgetTester tester, String text) async {
  tester.testTextInput.enterText(text);
  await tester.pump();
}

Future<void> open(WidgetTester tester, PretendServer server) async {
  tester.view
    ..physicalSize = const Size(1280, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AdminApp(settings: development, release: false, send: server.send),
  );
  await tester.pumpAndSettle();
}

Future<void> tryWith(WidgetTester tester, String secret) async {
  await tester.enterText(emailField, email);
  await tester.enterText(passwordField, secret);
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
}

int logins(PretendServer server) =>
    server.routes.where((route) => route == 'POST /v1/admin/login').length;

void main() {
  testWidgets('the eye shows and hides the password, and typing goes on', (
    tester,
  ) async {
    await open(tester, PretendServer());
    await tester.enterText(passwordField, 'half');
    expect(field(tester, passwordField).obscureText, isTrue);

    await tester.tap(eye);
    await tester.pumpAndSettle();
    expect(field(tester, passwordField).obscureText, isFalse);
    expect(find.byTooltip('Hide password'), findsOneWidget);
    expect(focused(tester, passwordField), isTrue);
    expect(field(tester, passwordField).controller!.text, 'half');

    await tester.tap(eye);
    await tester.pumpAndSettle();
    expect(field(tester, passwordField).obscureText, isTrue);
    expect(find.byTooltip('Show password'), findsOneWidget);
    expect(focused(tester, passwordField), isTrue);
  });

  testWidgets('a wrong password is emptied, with the cursor left in it', (
    tester,
  ) async {
    final server = PretendServer();
    await open(tester, server);
    await tryWith(tester, 'wrong');

    expect(find.text('Wrong email or password.'), findsOneWidget);
    expect(field(tester, passwordField).controller!.text, isEmpty);
    expect(field(tester, emailField).controller!.text, email);
    expect(focused(tester, passwordField), isTrue);

    // No click needed: type and press Enter.
    await keyboard(tester, password);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Sign out'), findsOneWidget);
  });

  testWidgets('another failure keeps the password, hidden again', (
    tester,
  ) async {
    final server = PretendServer()
      ..answers['POST /v1/admin/login'] = () => reply(500);
    await open(tester, server);
    await tester.tap(eye);
    await tryWith(tester, password);

    expect(find.textContaining('The server had a problem'), findsOneWidget);
    expect(field(tester, passwordField).controller!.text, password);
    expect(field(tester, passwordField).obscureText, isTrue);
    expect(focused(tester, passwordField), isTrue);
  });

  testWidgets('Enter moves from the email to the password', (tester) async {
    final server = PretendServer();
    await open(tester, server);
    // The cursor starts in the email.
    expect(focused(tester, emailField), isTrue);
    await keyboard(tester, email);
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(focused(tester, passwordField), isTrue);

    await keyboard(tester, password);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(logins(server), 1);
    expect(find.text('Sign out'), findsOneWidget);
  });

  testWidgets('the cursor goes to the field that is empty', (tester) async {
    final server = PretendServer();
    await open(tester, server);
    await tester.enterText(emailField, email);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(focused(tester, passwordField), isTrue);

    await tester.enterText(emailField, '');
    await tester.enterText(passwordField, password);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(focused(tester, emailField), isTrue);
    expect(logins(server), 0);
  });

  for (final settings in [development, production]) {
    testWidgets('the page says it is ${settings.environment}', (tester) async {
      await tester.pumpWidget(
        AdminApp(
          settings: settings,
          release: false,
          send: PretendServer(environment: settings.environment).send,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Sign in to the ${settings.environment} server'),
        findsOneWidget,
      );
      expect(find.text(settings.environment.toUpperCase()), findsOneWidget);
    });
  }
}
