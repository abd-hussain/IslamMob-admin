/// Wherever a page draws Arabic, its style names the panel's Arabic letters.
/// This does not show that the font file is in `assets/fonts/`.
library;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/fonts.dart';

import 'hijri_test.dart' as hijri;
import 'pretend_server.dart';
import 'quran_edit_test.dart' hide main;

const name = 'مصحف المدينة';
const description = 'نسخة للتجربة';
const riwayah = 'رواية حفص عن عاصم';

/// Checks every piece of Arabic on screen, and gives back what it checked.
Set<String> checkedArabic(WidgetTester tester) {
  final arabic = RegExp(r'[\u0600-\u06FF]');
  final seen = <String>{};
  void visit(InlineSpan span, TextStyle above) {
    if (span is! TextSpan) return;
    final style = above.merge(span.style);
    final text = span.text;
    if (text != null && arabic.hasMatch(text)) {
      seen.add(text);
      expect(style.fontFamilyFallback, contains(arabicFamily), reason: text);
    }
    for (final child in span.children ?? const <InlineSpan>[]) {
      visit(child, style);
    }
  }

  for (final object in tester.allRenderObjects) {
    final span = switch (object) {
      RenderParagraph() => object.text,
      RenderEditable() => object.text,
      _ => null,
    };
    if (span != null) visit(span, const TextStyle());
  }
  return seen;
}

Map<String, Object?> arabicCopy(
  String id, {
  String state = 'draft',
  String called = name,
}) => copyJson(
  id,
  state: state,
  name: called,
  description: description,
  language: 'ar',
  riwayah: riwayah,
  review: state == 'published' ? passed : null,
);

void main() {
  testWidgets('Hijri authority names in the list and edit dialog', (
    tester,
  ) async {
    await hijri.open(tester, server: hijri.withJordan());
    expect(checkedArabic(tester), contains('جهة للمثال'));

    await hijri.press(tester, 'hijri-rename-JO-ifta');
    expect(checkedArabic(tester), contains('دائرة الإفتاء العام'));
    const typed = 'مجلس الإفتاء';
    await tester.enterText(hijri.byKey('authority-ar'), typed);
    await tester.pumpAndSettle();
    expect(checkedArabic(tester), contains(typed));
  });

  testWidgets('the list, a copy, its form and its review', (tester) async {
    await open(tester, serverWith([arabicCopy('one')]));
    expect(checkedArabic(tester), contains(name));

    await press(tester, name);
    expect(checkedArabic(tester), containsAll([name, description, riwayah]));

    await press(tester, 'Edit');
    // The typed text of the fields, not only the page's own words.
    expect(find.byType(EditableText), findsWidgets);
    expect(checkedArabic(tester), containsAll([name, description, riwayah]));

    await tap(tester, find.byType(BackButton));
    await press(tester, 'Record the review');
    expect(checkedArabic(tester), contains(riwayah));
  });

  testWidgets('the choice of a replacement', (tester) async {
    const other = 'مصحف التجربة';
    await open(
      tester,
      serverWith([
        arabicCopy('wrong', state: 'published'),
        arabicCopy('right', state: 'published', called: other),
      ]),
    );
    await press(tester, name);
    await press(tester, 'Withdraw a wrong copy');
    // Both share the made-up PDF, so the page asks about the other one too.
    await tap(tester, find.byKey(const Key('peer-right-false')));
    await press(tester, 'Correction ready');

    expect(checkedArabic(tester), contains('right · $other'));
  });
}
