import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/api.dart';
import 'package:islam_mob_admin/frame.dart';
import 'package:islam_mob_admin/main.dart';
import 'package:islam_mob_admin/server_check.dart';
import 'package:islam_mob_admin/states.dart';
import 'package:islam_mob_admin/transport.dart';

import 'pretend_server.dart';

const save = 'PUT /v1/admin/app-settings/ios';
const read = 'GET /v1/admin/app-settings';

/// Stands for the pages that come next: it loads, takes text and saves.
class TryPage extends StatefulWidget {
  const TryPage(this.api, {super.key});

  final Api api;

  @override
  State<TryPage> createState() => _TryPageState();
}

class _TryPageState extends State<TryPage> {
  final _text = TextEditingController();
  String _result = '';

  Future<void> _save() async {
    var result = 'Saved.';
    try {
      await widget.api.change(
        'PUT',
        '/v1/admin/app-settings/ios',
        body: {
          'latest_version': _text.text,
          'min_supported_version': '2.1.0',
          'confirm_min_supported_version': '2.1.0',
        },
      );
    } on ApiError catch (error) {
      result = error.message;
    }
    if (mounted) setState(() => _result = result);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LoadView<Object?>(
      load: () => widget.api.get('/v1/admin/app-settings'),
      isEmpty: (data) => data is Map && data.isEmpty,
      builder: (context, data, reload) => Column(
        children: [
          TextField(key: const Key('typed'), controller: _text),
          FilledButton(onPressed: _save, child: const Text('Save')),
          Text(_result),
        ],
      ),
    );
  }
}

final sections = [
  PanelSection(
    title: 'Try',
    icon: Icons.tune,
    builder: (context, api) => TryPage(api),
  ),
  PanelSection(
    title: 'Other',
    icon: Icons.menu_book,
    builder: (context, api) => const Notice('Another page.'),
  ),
];

final signInPage = find.byKey(const Key('password'));
final typed = find.byKey(const Key('typed'));
final anyPage = find.byType(TryPage, skipOffstage: false);

Future<void> open(WidgetTester tester, PretendServer server) async {
  tester.view
    ..physicalSize = const Size(1280, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AdminApp(
      settings: development,
      release: false,
      send: server.send,
      sections: sections,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> signIn(
  WidgetTester tester, {
  String withPassword = password,
}) async {
  await tester.enterText(find.byKey(const Key('email')), email);
  await tester.enterText(signInPage, withPassword);
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
}

Future<void> typeAndSave(WidgetTester tester) async {
  await tester.enterText(typed, '3.0.0');
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
}

String typedText(WidgetTester tester) =>
    tester.widget<TextField>(typed).controller!.text;

/// A signed-in [Api] without the screens.
Future<Api> signedIn(PretendServer server) async {
  final check = ServerCheck(development, server.send);
  final api = Api(settings: development, send: server.send, server: check);
  addTearDown(api.dispose);
  await api.signIn(email, password);
  return api;
}

Matcher apiError(String part, [int? status]) => isA<ApiError>()
    .having((error) => error.message, 'message', contains(part))
    .having((error) => error.status, 'status', status);

void main() {
  group('sign-in', () {
    testWidgets('before it, only the health check is asked', (tester) async {
      final server = PretendServer();
      await open(tester, server);

      expect(server.routes, ['GET /health']);
      expect(anyPage, findsNothing);
      expect(find.text('DEVELOPMENT'), findsOneWidget);
    });

    testWidgets('confirms the server, then the token goes with each call', (
      tester,
    ) async {
      final server = PretendServer();
      await open(tester, server);
      await signIn(tester);

      expect(server.routes, [
        'GET /health',
        'GET /health',
        'POST /v1/admin/login',
        read,
      ]);
      expect(server.requests[2].headers, {'Content-Type': 'application/json'});
      expect(server.requests[3].headers, {'Authorization': 'Bearer token-1'});
      expect(typed, findsOneWidget);
      expect(signInPage, findsNothing);
      expect(find.text('DEVELOPMENT'), findsOneWidget);
    });

    testWidgets('hides the password, and empty fields send nothing', (
      tester,
    ) async {
      final server = PretendServer();
      await open(tester, server);
      expect(tester.widget<TextField>(signInPage).obscureText, isTrue);

      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      expect(find.text('Type your email and password.'), findsOneWidget);
      expect(server.routes, ['GET /health']);
    });

    testWidgets('a wrong password says so, and the right one still works', (
      tester,
    ) async {
      await open(tester, PretendServer());
      await signIn(tester, withPassword: 'wrong');

      expect(find.text('Wrong email or password.'), findsOneWidget);
      expect(anyPage, findsNothing);

      await signIn(tester);
      expect(typed, findsOneWidget);
    });

    for (final (status, words) in [
      (429, 'Wait 15 minutes'),
      (503, './scripts.sh create-admin'),
      (500, 'The server had a problem (500). Try again.'),
    ]) {
      testWidgets('$status is said in plain words', (tester) async {
        final server = PretendServer()
          ..answers['POST /v1/admin/login'] = () => reply(status);
        await open(tester, server);
        await signIn(tester);

        expect(find.textContaining(words), findsOneWidget);
        expect(anyPage, findsNothing);
      });
    }

    testWidgets('only one try is sent at a time', (tester) async {
      final answer = Completer<ApiResponse>();
      final server = PretendServer()
        ..answers['POST /v1/admin/login'] = () => answer.future;
      await open(tester, server);
      await tester.enterText(find.byKey(const Key('email')), email);
      await tester.enterText(signInPage, password);
      await tester.tap(find.text('Sign in'));
      await tester.pump();

      await tester.tap(find.text('Signing in…'));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(
        server.routes.where((route) => route == 'POST /v1/admin/login'),
        hasLength(1),
      );
      answer.complete(reply(401));
      await tester.pumpAndSettle();
    });

    testWidgets('to a server that changed, the password is not sent', (
      tester,
    ) async {
      final server = PretendServer();
      await open(tester, server);
      server.environment = 'production';
      await signIn(tester);

      expect(server.routes, ['GET /health', 'GET /health']);
      expect(find.textContaining('says production'), findsOneWidget);
      expect(signInPage, findsNothing);

      server.environment = 'development';
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextField>(find.byKey(const Key('email')))
            .controller!
            .text,
        email,
      );
      expect(anyPage, findsNothing);
    });
  });

  group('before every change', () {
    testWidgets('the server is confirmed again', (tester) async {
      final server = PretendServer();
      await open(tester, server);
      await signIn(tester);
      server.requests.clear();
      await typeAndSave(tester);

      expect(server.routes, ['GET /health', save]);
      expect(
        server.requests.last.body,
        '{"latest_version":"3.0.0","min_supported_version":"2.1.0",'
        '"confirm_min_supported_version":"2.1.0"}',
      );
      expect(find.text('Saved.'), findsOneWidget);
    });

    testWidgets('another environment blocks, sends nothing and keeps text', (
      tester,
    ) async {
      final server = PretendServer();
      await open(tester, server);
      await signIn(tester);
      server.environment = 'production';
      await typeAndSave(tester);

      expect(server.routes, isNot(contains(save)));
      expect(find.textContaining('Wrong server.'), findsOneWidget);
      expect(typed, findsNothing);

      server.environment = 'development';
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(typedText(tester), '3.0.0');
      expect(find.textContaining('Nothing was sent.'), findsOneWidget);
      expect(server.routes, isNot(contains(save)));
    });

    testWidgets('no answer blocks too', (tester) async {
      final server = PretendServer();
      await open(tester, server);
      await signIn(tester);
      server.down = true;
      await typeAndSave(tester);

      expect(server.routes, isNot(contains(save)));
      expect(find.textContaining('Cannot confirm'), findsOneWidget);
    });
  });

  group('the end of a sign-in', () {
    testWidgets('401 on a save asks again and keeps what was typed', (
      tester,
    ) async {
      final server = PretendServer();
      await open(tester, server);
      await signIn(tester);
      server.endSessions();
      await typeAndSave(tester);

      expect(find.textContaining('Your sign-in ended.'), findsOneWidget);
      expect(typed, findsNothing);
      expect(find.text('DEVELOPMENT'), findsOneWidget);
      server.requests.clear();

      await signIn(tester);

      expect(typedText(tester), '3.0.0');
      expect(find.textContaining('Nothing was changed.'), findsOneWidget);
      // Saving again is the admin's choice.
      expect(server.routes, isNot(contains(save)));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Saved.'), findsOneWidget);
    });

    testWidgets('401 on a load asks again, and signing in loads it', (
      tester,
    ) async {
      final server = PretendServer()..answers[read] = () => reply(401);
      await open(tester, server);
      await signIn(tester);

      expect(find.textContaining('Your sign-in ended.'), findsOneWidget);
      server.answers.clear();
      await signIn(tester);

      // Not left on "Sign in again" after signing in again.
      expect(find.textContaining('Your sign-in ended.'), findsNothing);
      expect(typed, findsOneWidget);
    });

    testWidgets('signing in again leaves another failed load alone', (
      tester,
    ) async {
      final server = PretendServer()..answers[read] = () => reply(500);
      await open(tester, server);
      await signIn(tester);
      await tester.pump(Api.sessionLength);
      await tester.pumpAndSettle();
      server.requests.clear();

      await signIn(tester);

      expect(find.textContaining('The server had a problem'), findsOneWidget);
      expect(server.routes, isNot(contains(read)));
    });

    testWidgets('a dialog is hidden with its page', (tester) async {
      final server = PretendServer();
      await open(tester, server);
      await signIn(tester);
      unawaited(
        showDialog<void>(
          context: tester.element(typed),
          builder: (_) => const AlertDialog(content: Text('Sure?')),
        ),
      );
      await tester.pumpAndSettle();

      await tester.pump(Api.sessionLength);
      await tester.pumpAndSettle();

      expect(find.text('Sure?'), findsNothing);
      expect(signInPage, findsOneWidget);
    });

    testWidgets('after 8 hours it is asked again, not before', (tester) async {
      final server = PretendServer();
      await open(tester, server);
      await signIn(tester);

      await tester.pump(const Duration(hours: 7, minutes: 59));
      expect(typed, findsOneWidget);

      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining('Your sign-in ended.'), findsOneWidget);
      expect(typed, findsNothing);
    });

    testWidgets('Sign out ends the token and clears every page', (
      tester,
    ) async {
      final server = PretendServer();
      await open(tester, server);
      await signIn(tester);
      await tester.enterText(typed, '3.0.0');
      server.requests.clear();

      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      expect(server.routes, ['GET /health', 'POST /v1/admin/logout']);
      expect(server.requests.last.headers, {
        'Authorization': 'Bearer token-1',
      });
      expect(anyPage, findsNothing);
      expect(signInPage, findsOneWidget);
      expect(find.textContaining('could not be told'), findsNothing);

      await signIn(tester);
      expect(typedText(tester), isEmpty);
    });

    testWidgets('Sign out without an answer still forgets the token', (
      tester,
    ) async {
      final server = PretendServer()
        ..answers['POST /v1/admin/logout'] = () => throw StateError('gone');
      await open(tester, server);
      await signIn(tester);
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      expect(anyPage, findsNothing);
      expect(find.textContaining('could not be told'), findsOneWidget);
    });

    testWidgets('Sign out of an ended sign-in is just a sign-out', (
      tester,
    ) async {
      final server = PretendServer();
      await open(tester, server);
      await signIn(tester);
      server.endSessions();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      expect(anyPage, findsNothing);
      expect(find.textContaining('Your sign-in ended.'), findsNothing);
      expect(find.textContaining('could not be told'), findsNothing);
    });

    test('a late 401 for an old token keeps the new sign-in', () async {
      final late = Completer<ApiResponse>();
      final server = PretendServer();
      final api = await signedIn(server);
      server.answers[read] = () => late.future;
      final old = expectLater(api.get('/v1/admin/app-settings'), throwsA(
        apiError('Your sign-in ended.', 401),
      ));
      await api.signIn(email, password);

      late.complete(reply(401));
      await old;

      expect(api.session, Session.signedIn);
    });
  });

  group('loading, empty and error', () {
    testWidgets('a page shows each, with Retry', (tester) async {
      final answer = Completer<ApiResponse>();
      final server = PretendServer()..answers[read] = () => answer.future;
      await open(tester, server);
      await tester.enterText(find.byKey(const Key('email')), email);
      await tester.enterText(signInPage, password);
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      answer.complete(reply(500));
      await tester.pumpAndSettle();
      expect(
        find.text('The server had a problem (500). Try again.'),
        findsOneWidget,
      );

      server.answers[read] = () => reply(200, <String, Object>{});
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Nothing here yet.'), findsOneWidget);

      server.answers.clear();
      await tester.tap(find.text('Reload'));
      await tester.pumpAndSettle();
      expect(typed, findsOneWidget);
    });

    testWidgets('an unreadable answer is an error, not a crash', (
      tester,
    ) async {
      final server = PretendServer()
        ..answers[read] = () => const ApiResponse(200, '<html>');
      await open(tester, server);
      await signIn(tester);

      expect(find.textContaining('cannot read'), findsOneWidget);
      expect(find.textContaining('<html>'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('the list on the left changes the page', (tester) async {
      await open(tester, PretendServer());
      await signIn(tester);
      await tester.tap(find.text('Other'));
      await tester.pumpAndSettle();

      expect(find.text('Another page.'), findsOneWidget);
      expect(find.text('IslamMob Admin · Other'), findsOneWidget);
    });

    testWidgets('the real panel has its three pages', (tester) async {
      tester.view
        ..physicalSize = const Size(1280, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final server = PretendServer();
      await tester.pumpWidget(
        AdminApp(settings: development, release: false, send: server.send),
      );
      await tester.pumpAndSettle();
      await signIn(tester);

      expect(find.text('App settings'), findsOneWidget);
      expect(find.text('Not filled in yet'), findsNWidgets(2));
      await tester.tap(find.text('Quran copies'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No Quran copies on this server yet.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Hijri dates'));
      await tester.pumpAndSettle();
      expect(find.text('Saved on the server'), findsOneWidget);
    });
  });

  group('what the server refuses', () {
    Future<Object?> change(Api api) =>
        api.change('PUT', '/v1/admin/app-settings/ios', body: {});

    for (final (status, body, words) in [
      (409, {'detail': 'Confirm the minimum'}, 'Confirm the minimum'),
      (413, {'detail': 'x'}, 'too large'),
      (415, {'detail': 'x'}, 'does not accept this file'),
      (500, null, 'It may have saved'),
      (418, null, 'code 418'),
    ]) {
      test('$status on a change', () async {
        final server = PretendServer();
        final api = await signedIn(server);
        server.answers[save] = () => reply(status, body);

        await expectLater(change(api), throwsA(apiError(words, status)));
        expect(api.session, Session.signedIn);
      });
    }

    test('422 shows the field and msg, never what was typed', () async {
      final server = PretendServer();
      final api = await signedIn(server);
      server.answers[save] = () => reply(422, {
        'detail': [
          {
            'type': 'string_type',
            'loc': ['body', 'latest_version'],
            'msg': 'Input should be a valid string',
            'input': 'secret-input',
            'ctx': {'value': 'secret-ctx'},
          },
        ],
      });

      await expectLater(
        change(api),
        throwsA(
          isA<ApiError>().having(
            (error) => error.message,
            'message',
            'latest_version: Input should be a valid string',
          ),
        ),
      );
    });

    testWidgets('a silent change may have saved, and is not sent twice', (
      tester,
    ) async {
      final server = PretendServer();
      await open(tester, server);
      await signIn(tester);
      server.answers[save] = () => Completer<ApiResponse>().future;
      await tester.enterText(typed, '3.0.0');
      await tester.tap(find.text('Save'));
      await tester.pump(const Duration(seconds: 31));
      await tester.pump();

      expect(find.textContaining('It may have saved'), findsOneWidget);
      expect(server.routes.where((route) => route == save), hasLength(1));
    });
  });

  test('Arabic runs from the right', () {
    expect(directionOf('مصحف المدينة'), TextDirection.rtl);
    expect(directionOf('1. ٱلْفَاتِحَة'), TextDirection.rtl);
    expect(directionOf('Madinah Mushaf مصحف'), TextDirection.ltr);
    expect(directionOf('2.1.0'), TextDirection.ltr);
  });
}
