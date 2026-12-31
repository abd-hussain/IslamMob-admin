/// A real browser draws only the letters the panel brings with it (nothing
/// comes from Google), so a sign that is not in them is an empty box. Widget
/// tests cannot see that: this reads the font itself.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/fonts.dart';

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
  TestWidgetsFlutterBinding.ensureInitialized();
  final roboto = File(
    '${Platform.environment['FLUTTER_ROOT']}'
    '/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
  ).readAsBytesSync();

  test('the check can tell a sign that is there from one that is not', () {
    expect(hasGlyph(roboto, 'A'.codeUnitAt(0)), isTrue);
    expect(hasGlyph(roboto, 0x0628), isFalse, reason: 'Roboto has no Arabic');
  });

  const weights = ['Regular', 'Bold'];

  test('both Arabic fonts and their licence ship with the panel', () async {
    const sample = 'مُصْحَف المدينة رواية حفص عن عاصم ١٢٣ ﷺ ﴿ ﴾ '
        '\u064B\u064C\u064D\u064E\u064F\u0650\u0651\u0652\u0670';
    for (final weight in weights) {
      final path = 'assets/fonts/NotoSansArabic-$weight.ttf';
      final bytes = Uint8List.sublistView(await rootBundle.load(path));
      for (final code in sample.runes.toSet()) {
        expect(
          hasGlyph(bytes, code),
          isTrue,
          reason: '$path U+${code.toRadixString(16)}',
        );
      }
    }
    final licence = await rootBundle.loadString('assets/fonts/OFL.txt');
    expect(licence, contains('SIL OPEN FONT LICENSE Version 1.1'));
  });

  testWidgets('loadPanelFonts registers distinct regular and bold Arabic', (
    tester,
  ) async {
    await tester.runAsync(() => loadPanelFonts(rootBundle));
    // The test font draws identical boxes. Noto shapes the same word
    // differently in each weight, even without a system Arabic font.
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            for (final weight in [FontWeight.normal, FontWeight.bold])
              Text(
                'المدينة',
                key: ValueKey(weight),
                style: TextStyle(
                  fontFamily: arabicFamily,
                  fontSize: 32,
                  fontWeight: weight,
                ),
              ),
          ],
        ),
      ),
    );
    double width(FontWeight weight) =>
        tester.getSize(find.byKey(ValueKey(weight))).width;
    expect(width(FontWeight.bold), isNot(width(FontWeight.normal)));
  });

  bool isArabic(int code) => code >= 0x0600 && code <= 0x06FF;

  /// The signs beyond plain English in every file of `lib/`, with their file.
  Iterable<(int, String)> written() sync* {
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      for (final code in file.readAsStringSync().runes) {
        if (code > 0x7F) yield (code, file.path);
      }
    }
  }

  String named((int, String) sign) {
    final hex = sign.$1.toRadixString(16).toUpperCase().padLeft(4, '0');
    return '${String.fromCharCode(sign.$1)} U+$hex in ${sign.$2}';
  }

  test('every sign the panel writes is in its letters', () {
    // Flutter itself writes this one, for each letter of a password.
    expect(hasGlyph(roboto, 0x2022), isTrue);
    final missing = {
      for (final sign in written())
        // The authorities' Arabic names are drawn by the Arabic letters,
        // checked below. Arabic anywhere else still fails here.
        if (!(isArabic(sign.$1) && sign.$2.endsWith('hijri.dart')) &&
            !hasGlyph(roboto, sign.$1))
          named(sign),
    };
    expect(missing, isEmpty);
  });

  test('both Arabic weights cover every Arabic sign in the panel', () {
    for (final weight in weights) {
      final path = 'assets/fonts/NotoSansArabic-$weight.ttf';
      final font = File(path).readAsBytesSync();
      final missing = {
        for (final sign in written())
          if (isArabic(sign.$1) && !hasGlyph(font, sign.$1)) named(sign),
      };
      expect(missing, isEmpty, reason: path);
    }
  });
}
