/// A real browser draws only the letters the panel brings with it (nothing
/// comes from Google), so a sign that is not in them is an empty box. Widget
/// tests cannot see that: this reads the font itself.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// Whether the TrueType font [bytes] has a picture for [code] (`cmap` table,
/// format 4, which covers every sign up to U+FFFF).
bool hasGlyph(Uint8List bytes, int code) {
  final font = ByteData.sublistView(bytes);
  int short(int at) => font.getUint16(at);
  int long(int at) => font.getUint32(at);

  var cmap = 0;
  for (var table = 0; table < short(4); table++) {
    final at = 12 + table * 16;
    if (String.fromCharCodes(bytes, at, at + 4) == 'cmap') cmap = long(at + 8);
  }
  for (var record = 0; record < short(cmap + 2); record++) {
    final sub = cmap + long(cmap + 4 + record * 8 + 4);
    if (short(sub) != 4) continue;
    final segments = short(sub + 6) ~/ 2;
    final ends = sub + 14;
    final starts = ends + segments * 2 + 2;
    final deltas = starts + segments * 2;
    final offsets = deltas + segments * 2;
    for (var i = 0; i < segments; i++) {
      if (code > short(ends + i * 2)) continue;
      final start = short(starts + i * 2);
      if (code < start) return false;
      final offset = short(offsets + i * 2);
      final glyph = offset == 0
          ? code
          : short(offsets + i * 2 + offset + (code - start) * 2);
      return glyph != 0 && (glyph + short(deltas + i * 2)) % 0x10000 != 0;
    }
  }
  return false;
}

void main() {
  final roboto = File(
    '${Platform.environment['FLUTTER_ROOT']}'
    '/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
  ).readAsBytesSync();

  test('the check can tell a sign that is there from one that is not', () {
    expect(hasGlyph(roboto, 'A'.codeUnitAt(0)), isTrue);
    expect(hasGlyph(roboto, 0x0628), isFalse, reason: 'Roboto has no Arabic');
  });

  test('every sign the panel writes is in its letters', () {
    // Flutter itself writes this one, for each letter of a password.
    expect(hasGlyph(roboto, 0x2022), isTrue);
    final missing = <String>{};
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      for (final code in file.readAsStringSync().runes) {
        if (code > 0x7F && !hasGlyph(roboto, code)) {
          final hex = code.toRadixString(16).toUpperCase().padLeft(4, '0');
          missing.add('${String.fromCharCode(code)} U+$hex in ${file.path}');
        }
      }
    }
    expect(missing, isEmpty);
  });
}
