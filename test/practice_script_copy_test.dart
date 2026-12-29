/// A reviewer's copy of the project may have no `scripts.sh`, so they read it
/// in `docs/review/`. That block must be the script, byte for byte. Delete this
/// file with `docs/review/`.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the script quoted for the review is scripts.sh, unchanged', () {
    final blocks = RegExp(r'^```bash\n(.*?)^```$', multiLine: true, dotAll: true)
        .allMatches(File('docs/review/practice-script.md').readAsStringSync());
    expect(
      blocks.single.group(1),
      File('scripts.sh').readAsStringSync(),
      reason: 'scripts.sh changed: quote it again, or delete docs/review/.',
    );
  });
}
