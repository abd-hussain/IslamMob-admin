@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/server_environment_web.dart';

/// `data:` addresses let the real browser call run without a server.
void main() {
  test('reads the environment from the answer', () async {
    final url = Uri.parse(
      'data:application/json,'
      '${Uri.encodeComponent('{"status":"ok","environment":"production"}')}',
    );
    expect(await fetchServerEnvironment(url), 'production');
  });

  test('fails on another answer', () async {
    final url = Uri.parse('data:text/html,hello');
    await expectLater(fetchServerEnvironment(url), throwsFormatException);
  });
}
