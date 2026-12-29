/// The copy a reviewer reads must be the README, byte for byte, so that no
/// second copy is needed to compare. Delete this file with `docs/review/`.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the README copy for the review is the README, unchanged', () {
    final copy = File('docs/review/admin-README-copy.md');
    expect(
      copy.readAsBytesSync(),
      File('README.md').readAsBytesSync(),
      reason: 'The README changed: delete docs/review/ and this test.',
    );
  });
}
