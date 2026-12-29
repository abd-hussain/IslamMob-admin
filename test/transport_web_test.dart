@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/transport.dart';
import 'package:islam_mob_admin/transport_web.dart';

JSObject _new(String type, [JSAny? first, JSAny? second]) =>
    (globalContext[type]! as JSFunction).callAsConstructor<JSObject>(
      first,
      second,
    );

JSObject _jsFile(String name, List<int> bytes) =>
    _new('File', [Uint8List.fromList(bytes).toJS].toJS, name.toJS);

JSObject? _fileInput() => (globalContext['document']! as JSObject)
    .callMethod<JSObject?>('querySelector'.toJS, 'input[type=file]'.toJS);

void _dispatch(JSObject input, String event) => input.callMethod<JSAny?>(
  'dispatchEvent'.toJS,
  _new('Event', event.toJS),
);

void _choose(JSObject input, JSObject file) {
  final transfer = _new('DataTransfer');
  (transfer['items']! as JSObject).callMethod<JSAny?>('add'.toJS, file);
  input['files'] = transfer['files'];
  _dispatch(input, 'change');
}

/// `data:` addresses let the real browser call run without a server.
void main() {
  final url = Uri.parse(
    'data:application/json,${Uri.encodeComponent('{"name":"مصحف"}')}',
  );

  test('gives the status and the text of the answer', () async {
    final answer = await sendRequest(ApiRequest('GET', url));
    expect(answer.status, 200);
    expect(answer.body, '{"name":"مصحف"}');
  });

  test('takes headers and a body', () async {
    final answer = await sendRequest(
      ApiRequest(
        'POST',
        url,
        headers: {'Content-Type': 'application/json'},
        body: '{"a":1}',
      ),
    );
    expect(answer.status, 200);
  });

  test('opens a new tab that cannot reach the panel', () {
    final real = globalContext['open'];
    addTearDown(() => globalContext['open'] = real);
    final asked = <String>[];
    globalContext['open'] =
        (JSString url, JSString target, JSString features) {
          asked.addAll([url.toDart, target.toDart, features.toDart]);
        }.toJS;

    openInNewTab(Uri.parse('http://localhost:8000/v1/files/a.pdf'));

    expect(asked, [
      'http://localhost:8000/v1/files/a.pdf',
      '_blank',
      'noopener,noreferrer',
    ]);
  });

  group('the file window', () {
    test('gives the name, size and first bytes of the chosen file', () async {
      final chosen = pickFile('application/pdf');
      final input = _fileInput()!;
      expect((input['accept']! as JSString).toDart, 'application/pdf');

      // What the browser does once a file is chosen. Not a real Quran file.
      _choose(input, _jsFile('test.pdf', '%PDF-1.7 and some more'.codeUnits));
      final file = (await chosen)!;

      expect(file.name, 'test.pdf');
      expect(file.size, 22);
      expect(file.start, '%PDF-1.7 and som'.codeUnits);
      expect(_fileInput(), isNull, reason: 'it is taken off the page');
    });

    test('gives nothing when it is closed', () async {
      final chosen = pickFile('image/png');
      _dispatch(_fileInput()!, 'cancel');

      expect(await chosen, isNull);
      expect(_fileInput(), isNull);
    });

    test('the chosen file itself is sent as the body', () async {
      final real = globalContext['fetch'];
      addTearDown(() => globalContext['fetch'] = real);
      final chosen = pickFile('application/pdf');
      final jsFile = _jsFile('test.pdf', '%PDF-1.7'.codeUnits);
      _choose(_fileInput()!, jsFile);
      final file = (await chosen)!;
      JSObject? sent;
      globalContext['fetch'] = (JSString url, JSObject options) {
        sent = options;
        return (globalContext['Promise']! as JSObject).callMethod<JSObject>(
          'reject'.toJS,
        );
      }.toJS;

      await expectLater(
        sendRequest(
          ApiRequest(
            'POST',
            url,
            headers: {'Content-Type': 'application/pdf'},
            body: file,
          ),
        ),
        throwsA(anything),
      );

      expect(sent!['body'].strictEquals(jsFile).toDart, isTrue);
      expect(
        ((sent!['headers']! as JSObject)['Content-Type']! as JSString).toDart,
        'application/pdf',
      );
    });

    test('a file that did not come from it cannot be sent', () async {
      await expectLater(
        sendRequest(
          ApiRequest(
            'POST',
            url,
            body: const PickedFile('a.pdf', size: 1, start: [1]),
          ),
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  test('throws when there is no answer', () async {
    // Nothing listens on port 1: browsers refuse it.
    await expectLater(
      sendRequest(ApiRequest('GET', Uri.parse('http://localhost:1/health'))),
      throwsA(anything),
    );
  });
}
