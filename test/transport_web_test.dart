@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/transport.dart';
import 'package:islam_mob_admin/transport_web.dart';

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

  test('throws when there is no answer', () async {
    // Nothing listens on port 1: browsers refuse it.
    await expectLater(
      sendRequest(ApiRequest('GET', Uri.parse('http://localhost:1/health'))),
      throwsA(anything),
    );
  });
}
