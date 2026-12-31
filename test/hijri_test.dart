import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/frame.dart';
import 'package:islam_mob_admin/hijri.dart';
import 'package:islam_mob_admin/hijri_page.dart';
import 'package:islam_mob_admin/main.dart';
import 'package:islam_mob_admin/settings.dart';
import 'package:islam_mob_admin/transport.dart';

import 'pretend_server.dart';

const read = 'GET /v1/hijri';
const jordan = 'PUT /v1/admin/hijri/JO/ifta/months/1448-08';

/// The coming month on 30 December 2026 is Sha'ban 1448.
final today = DateTime.utc(2026, 12, 30);

/// The evening Sha'ban is announced, to start on 9 January.
final announced = DateTime.utc(2027, 1, 8);

Future<PretendServer> open(
  WidgetTester tester, {
  PretendServer? server,
  PanelSettings settings = development,
  DateTime? day,
}) async {
  server ??= PretendServer(environment: settings.environment);
  final now = day ?? announced;
  server.today = now;
  tester.view
    ..physicalSize = const Size(1280, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AdminApp(
      settings: settings,
      release: false,
      send: server.send,
      sections: [
        PanelSection(
          title: 'Hijri dates',
          icon: Icons.calendar_month,
          builder: (context, api) => HijriPage(api, today: () => now),
        ),
        const PanelSection(title: 'Other', icon: Icons.tune, builder: _other),
      ],
    ),
  );
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('email')), email);
  await tester.enterText(find.byKey(const Key('password')), password);
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
  return server;
}

Widget _other(BuildContext context, Object api) => const SizedBox();

/// Jordan with one authority, and Rajab 1448 entered for it.
PretendServer withJordan({Map<String, String>? months}) => PretendServer()
  ..announce(
    'JO',
    'ifta',
    nameEn: 'Council of Ifta',
    months: months ?? {'1448-07': '2026-12-11'},
  );

Finder byKey(String key) => find.byKey(Key(key));

Future<void> press(WidgetTester tester, String key) async {
  await tester.ensureVisible(byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(byKey(key));
  await tester.pumpAndSettle();
}

Future<void> yes(WidgetTester tester) => press(tester, 'confirm-yes');

Future<void> cancel(WidgetTester tester) async {
  await tester.tap(find.text('Cancel'));
  await tester.pumpAndSettle();
}

Future<void> typeDay(WidgetTester tester, String day) async {
  await tester.ensureVisible(byKey('hijri-day'));
  await tester.enterText(byKey('hijri-day'), day);
  await tester.pump();
}

String field(WidgetTester tester, String key) =>
    tester.widget<TextField>(byKey(key)).controller!.text;

String typedDay(WidgetTester tester) => field(tester, 'hijri-day');

/// Picks Jordan's authority in the table, types [day] and presses Save.
Future<void> saveJordan(WidgetTester tester, String day) async {
  await press(tester, 'hijri-enter-JO-ifta');
  await typeDay(tester, day);
  await press(tester, 'hijri-save');
}

Future<void> choose(WidgetTester tester, String key, String words) async {
  await press(tester, key);
  await tester.tap(find.text(words).last);
  await tester.pumpAndSettle();
}

Future<void> typeNames(WidgetTester tester, String en, String ar) async {
  await tester.enterText(byKey('authority-en'), en);
  await tester.enterText(byKey('authority-ar'), ar);
  await press(tester, 'authority-continue');
}

/// The words of the question that is open.
String asked(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(Text),
    ),
  ))
    text.data,
].join('\n');

String textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(byKey(key)).data!;

Iterable<String> changes(PretendServer server) => server.routes.where(
  (route) => route.startsWith('PUT') || route.startsWith('DELETE'),
);

void main() {
  group('the months', () {
    test('the calculated start is close to Umm al-Qura\'s', () {
      // The same known days as the backend's test.
      for (final (code, known) in [
        ('1447-01', '2025-06-26'),
        ('1447-09', '2026-02-18'),
        ('1448-01', '2026-06-16'),
        ('1448-07', '2026-12-10'),
      ]) {
        final days = HijriMonth.parse(
          code,
        ).calculatedStart.difference(parseDay(known)!).inDays;
        expect(days.abs(), lessThanOrEqualTo(2), reason: code);
      }
      expect(
        HijriMonth.parse('1448-09').calculatedStart,
        DateTime.utc(2027, 2, 8),
      );
    });

    test('the coming one stays for three days after it began', () {
      // The arithmetic calendar puts 1 Sha'ban 1448 on 10 January 2027.
      expect(comingMonth(today).code, '1448-08');
      expect(comingMonth(DateTime.utc(2027, 1, 13, 23)).code, '1448-08');
      expect(comingMonth(DateTime.utc(2027, 1, 14)).code, '1448-09');
    });

    test('run over the end of a year', () {
      expect(const HijriMonth(1448, 12).plus(1).code, '1449-01');
      expect(const HijriMonth(1448, 1).plus(-1).name, 'Dhu al-Hijjah 1447');
      expect(() => HijriMonth.parse('1448-13'), throwsFormatException);
    });

    test('a day is real and said in words', () {
      expect(parseDay('2027-02-30'), isNull);
      expect(parseDay('2027-2-8'), isNull);
      expect(dayInWords('2027-02-08'), 'Monday 8 February 2027');
    });
  });

  group('an authority\'s names', () {
    test('give an id the server accepts', () {
      expect(authorityId('Council of Ifta'), 'council-of-ifta');
      expect(
        authorityId("Al-Sistani's office, Najaf"),
        'al-sistanis-office-najaf',
      );
      expect(authorityId('(A)'), isNull);
      final long = authorityId('Ministry ' * 12)!;
      expect(long, matches(r'^[a-z0-9][a-z0-9_-]{1,39}$'));
      expect(long, isNot(endsWith('-')));
    });

    test('are refused when swapped, or when they are Umm al-Qura', () {
      expect(namesProblem('Dar al-Ifta', 'دار الإفتاء'), isNull);
      expect(namesProblem('دار الإفتاء', 'Dar al-Ifta'), isNotNull);
      expect(namesProblem('Dar al-Ifta', 'Dar al-Ifta'), isNotNull);
      expect(namesProblem('', 'دار'), 'Fill in both names.');
      expect(namesProblem('Umm al-Qura', 'دار'), contains('calculated'));
      expect(namesProblem('Calendar', 'أم القرى'), contains('calculated'));
      expect(namesProblem('a' * 101, 'دار'), contains('100'));
    });

    test('Umm al-Qura is refused with its vowel marks too', () {
      expect(namesProblem('Calendar', 'أُمّ القُرَى'), contains('calculated'));
      expect(namesProblem('Calendar', 'أم القــرى'), contains('calculated'));
    });

    test('the listed ones can be saved, under ids that stay', () {
      final ids = <String>[];
      for (final MapEntry(key: country, value: names)
          in listedAuthorities.entries) {
        for (final name in names) {
          if (name.en case final en?) {
            expect(namesProblem(en, name.ar), isNull, reason: en);
            ids.add('$country/${authorityId(en)}');
          }
        }
      }
      // The backend adds names under these.
      expect(ids, [
        'DZ/ministry-of-religious-affairs-and-wakfs',
        'EG/egypts-dar-al-ifta',
        'IQ/sunni-endowment-diwan',
        'IQ/office-of-al-sayyid-ali-al-husseini-al-s',
        'JO/general-iftaa-department',
        'KW/kuwait-sighting-authority',
        'LB/dar-al-fatwa',
        'LB/supreme-islamic-shiite-council',
        'MA/ministry-of-endowments-and-islamic-affai',
        'OM/ministry-of-endowments-and-religious-aff',
        'PS/palestinian-dar-al-iftaa',
        'QA/crescent-sighting-committee',
        'SA/supreme-court',
        'SO/ministry-of-endowments-and-islamic-affai',
        'SY/national-committee-on-observing-crescent',
        'TN/mufti-of-the-republic',
        'AE/uae-council-for-fatwa',
      ]);
      expect(
        [
          for (final MapEntry(:key, :value) in listedAuthorities.entries)
            if (value.any((name) => name.en == null)) key,
        ],
        ['BH', 'MR', 'SD'],
      );
    });

    test('the next one is offered only when it is certain', () {
      HijriAuthority there(String id, String nameEn) => HijriAuthority(
        country: 'IQ',
        id: id,
        nameAr: 'جهة للمثال',
        nameEn: nameEn,
        months: const {},
      );
      final [sunni, sistani] = listedAuthorities['IQ']!;
      expect(nextListed('IQ', []), sunni);
      expect(
        nextListed('IQ', [there('sunni-endowment-diwan', 'Renamed')]),
        sistani,
      );
      // One under another name may be either of the two.
      expect(nextListed('IQ', [there('sunni', 'Sunni')]), isNull);
      expect(nextListed('JO', [there('ifta', 'Council of Ifta')]), isNull);
      expect(nextListed('YE', []), isNull);
    });

    test('every country listed has a name to show', () {
      expect(listedAuthorities.keys.toSet(), hijriCountries.keys.toSet());
      expect(
        hijriCountries.keys.toSet().intersection(leftOutCountries.keys.toSet()),
        isEmpty,
      );
    });
  });

  group('what is shown', () {
    testWidgets('an empty server: every country is missing', (tester) async {
      await open(tester);

      expect(find.text("Coming month: Sha'ban 1448"), findsOneWidget);
      expect(
        textOf(tester, 'hijri-missing'),
        startsWith('Still missing, 18 of 18: Algeria, '),
      );
      expect(
        textOf(tester, 'hijri-missing-before'),
        startsWith('The month before, Rajab 1448, is also missing for: '),
      );
      expect(find.textContaining('Nothing entered yet.'), findsOneWidget);
      expect(
        find.textContaining('Comoros, Djibouti, Libya, Yemen'),
        findsOneWidget,
      );
      expect(byKey('hijri-add-JO'), findsOneWidget);
      expect(byKey('hijri-add-YE'), findsNothing);
      expect(find.text('DEVELOPMENT'), findsOneWidget);
    });

    testWidgets('loading, and an error with Retry', (tester) async {
      final answer = Completer<ApiResponse>();
      final server = PretendServer()..answers[read] = () => answer.future;
      server.today = today;
      tester.view
        ..physicalSize = const Size(1280, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        AdminApp(
          settings: development,
          release: false,
          send: server.send,
          sections: [
            PanelSection(
              title: 'Hijri dates',
              icon: Icons.calendar_month,
              builder: (context, api) => HijriPage(api, today: () => today),
            ),
            const PanelSection(title: 'O', icon: Icons.tune, builder: _other),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(byKey('email'), email);
      await tester.enterText(byKey('password'), password);
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      answer.complete(reply(200, {'countries': 'none'}));
      await tester.pumpAndSettle();
      expect(find.textContaining('cannot read'), findsOneWidget);

      server.answers.clear();
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(byKey('hijri-save'), findsOneWidget);
    });

    testWidgets('an entered country is no longer missing', (tester) async {
      await open(
        tester,
        server: withJordan(
          months: {'1448-07': '2026-12-11', '1448-08': '2027-01-09'},
        ),
      );

      expect(textOf(tester, 'hijri-missing'), contains('17 of 18'));
      expect(textOf(tester, 'hijri-missing'), isNot(contains('Jordan')));
      expect(
        textOf(tester, 'hijri-missing-before'),
        isNot(contains('Jordan')),
      );
      expect(find.text('Saturday 9 January 2027'), findsOneWidget);
      expect(
        find.text("Sha'ban 1448: Saturday 9 January 2027"),
        findsOneWidget,
      );
    });

    testWidgets('Iraq stays missing until both authorities have it', (
      tester,
    ) async {
      final server = PretendServer()
        ..announce(
          'IQ',
          'sunni',
          nameEn: 'Sunni Endowment',
          months: {'1448-08': '2027-01-09'},
        );
      await open(tester, server: server);

      expect(textOf(tester, 'hijri-missing'), contains('Iraq'));
      expect(find.text('One more authority to add'), findsOneWidget);
    });

    testWidgets('a double authority is pointed out', (tester) async {
      await open(tester, server: withJordan()..announce('JO', 'ifta-2'));

      expect(
        find.textContaining('people are asked to choose: Jordan.'),
        findsOneWidget,
      );
    });

    testWidgets('older months are behind "Show all"', (tester) async {
      await open(
        tester,
        server: withJordan(
          months: {
            '1448-04': '2026-09-13',
            '1448-05': '2026-10-12',
            '1448-06': '2026-11-11',
            '1448-07': '2026-12-11',
          },
        ),
      );

      expect(byKey('hijri-correct-JO-ifta-1448-04'), findsNothing);
      await press(tester, 'hijri-all-JO-ifta');
      expect(byKey('hijri-correct-JO-ifta-1448-04'), findsOneWidget);
    });

    testWidgets('an authority that should not be there can only be removed', (
      tester,
    ) async {
      final server = PretendServer()
        ..announce('YE', 'aden', months: {'1448-07': '2026-12-11'});
      await open(tester, server: server);

      expect(
        find.textContaining('Entered but should not be: Yemen.'),
        findsOneWidget,
      );
      expect(byKey('hijri-correct-YE-aden-1448-07'), findsNothing);
      expect(byKey('hijri-rename-YE-aden'), findsNothing);
      expect(byKey('hijri-remove-YE-aden-1448-07'), findsOneWidget);
    });
  });

  group('saving a month', () {
    testWidgets('asks first, and Cancel sends nothing', (tester) async {
      final server = await open(tester, server: withJordan());
      await saveJordan(tester, '2027-01-09');

      final words = asked(tester);
      expect(words, contains('DEVELOPMENT · Jordan'));
      expect(words, contains('Council of Ifta'));
      expect(words, contains("Sha'ban 1448 starts on Saturday 9 January 2027."));
      expect(words, contains('Has this authority announced it?'));
      expect(words, contains('Everyone in Jordan'));
      await cancel(tester);

      expect(changes(server), isEmpty);
      expect(typedDay(tester), '2027-01-09');
    });

    testWidgets('sends only the day, after reading again', (tester) async {
      final server = await open(tester, server: withJordan());
      await saveJordan(tester, '2027-01-09');
      server.requests.clear();
      await yes(tester);

      expect(server.routes, ['GET /health', read, 'GET /health', jordan, read]);
      expect(server.requests[3].body, '{"starts_on":"2027-01-09"}');
      expect(
        find.text(
          "Saved: Jordan, Council of Ifta, Sha'ban 1448 starts on Saturday "
          '9 January 2027.',
        ),
        findsOneWidget,
      );
      expect(textOf(tester, 'hijri-missing'), isNot(contains('Jordan')));
      // The next country must not get this date by accident.
      expect(typedDay(tester), isEmpty);
    });

    testWidgets('a correction shows the old day and the new one', (
      tester,
    ) async {
      final server = await open(
        tester,
        server: withJordan(months: {'1448-07': '2026-12-11'}),
      );
      await press(tester, 'hijri-correct-JO-ifta-1448-07');
      expect(typedDay(tester), '2026-12-11');

      await typeDay(tester, '2026-12-10');
      await press(tester, 'hijri-save');
      final words = asked(tester);
      expect(words, contains('Saved now: Friday 11 December 2026'));
      expect(words, contains('Change to: Thursday 10 December 2026'));
      await yes(tester);

      expect(server.hijri['JO/ifta']!.months, {'1448-07': '2026-12-10'});
    });

    testWidgets('the same day again sends nothing', (tester) async {
      final server = await open(tester, server: withJordan());
      await press(tester, 'hijri-correct-JO-ifta-1448-07');
      await press(tester, 'hijri-save');

      expect(find.textContaining('Nothing changed'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(changes(server), isEmpty);
    });

    testWidgets('nothing chosen or a wrong day sends nothing', (tester) async {
      final server = await open(tester, server: withJordan());
      await press(tester, 'hijri-save');
      expect(find.textContaining('Choose a country.'), findsOneWidget);

      await press(tester, 'hijri-enter-JO-ifta');
      await typeDay(tester, '2027-02-30');
      await press(tester, 'hijri-save');

      expect(find.textContaining('year-month-day, such as'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(changes(server), isEmpty);
    });

    testWidgets('the lists choose the country, authority and month', (
      tester,
    ) async {
      final server = await open(tester, server: withJordan());
      await choose(tester, 'hijri-country', 'Jordan');
      await choose(tester, 'hijri-month', 'Rajab 1448');

      // The only authority needs no choosing.
      expect(find.text('Saved now: Friday 11 December 2026'), findsOneWidget);
      await typeDay(tester, '2026-12-10');
      await press(tester, 'hijri-save');
      await yes(tester);

      expect(
        changes(server),
        ['PUT /v1/admin/hijri/JO/ifta/months/1448-07'],
      );
    });

    testWidgets('with two authorities none is chosen for the founder', (
      tester,
    ) async {
      final server = PretendServer()
        ..announce('LB', 'dar', nameEn: 'Dar al-Fatwa')
        ..announce('LB', 'shia', nameEn: 'Shia Council');
      await open(tester, server: server);
      await choose(tester, 'hijri-country', 'Lebanon');
      await typeDay(tester, '2027-01-09');
      await press(tester, 'hijri-save');
      expect(find.textContaining('Choose an authority.'), findsOneWidget);

      await choose(tester, 'hijri-authority', 'Shia Council');
      await press(tester, 'hijri-save');
      expect(asked(tester), contains('who chose this authority'));
      await yes(tester);

      expect(server.hijri['LB/shia']!.months, {'1448-08': '2027-01-09'});
      expect(server.hijri['LB/dar']!.months, isEmpty);
    });

    testWidgets('Iraq with one authority warns that all get its date', (
      tester,
    ) async {
      final server = PretendServer()
        ..announce('IQ', 'sunni', nameEn: 'Sunni Endowment');
      await open(tester, server: server);
      await press(tester, 'hijri-enter-IQ-sunni');
      await typeDay(tester, '2027-01-09');
      await press(tester, 'hijri-save');

      expect(asked(tester), contains('without being asked'));
    });

    for (final (day, words) in [
      ('2027-01-09', 'First day: Not announced yet'),
      ('2026-12-20', "First day: Sha'ban 1448 cannot start on this day"),
    ]) {
      testWidgets('the server\'s refusal of $day is said plainly', (
        tester,
      ) async {
        final server = await open(tester, server: withJordan(), day: today);
        await saveJordan(tester, day);
        await yes(tester);

        expect(find.textContaining(words), findsOneWidget);
        expect(typedDay(tester), day);
        expect(server.hijri['JO/ifta']!.months.keys, ['1448-07']);
      });
    }

    testWidgets('a month of 31 days is refused, naming the months', (
      tester,
    ) async {
      final server = await open(
        tester,
        server: withJordan(),
        day: DateTime.utc(2027, 1, 10),
      );
      await saveJordan(tester, '2027-01-11');
      await yes(tester);

      expect(
        find.text(
          "Rajab 1448 starts on 2026-12-11: Sha'ban 1448 starts 29 or 30 days "
          'later',
        ),
        findsOneWidget,
      );
      expect(server.hijri['JO/ifta']!.months.keys, ['1448-07']);
    });

    testWidgets('changed meanwhile: nothing is sent', (tester) async {
      final server = await open(tester, server: withJordan());
      await saveJordan(tester, '2027-01-09');
      server.hijri['JO/ifta']!.months['1448-08'] = '2026-12-31';
      await yes(tester);

      expect(changes(server), isEmpty);
      expect(find.textContaining('changed meanwhile'), findsOneWidget);
      expect(find.text('Saved now: Thursday 31 December 2026'), findsOneWidget);
    });

    testWidgets('a lost answer is checked, and not sent twice', (
      tester,
    ) async {
      final server = await open(tester, server: withJordan());
      server.lost.add(jordan);
      await saveJordan(tester, '2027-01-09');
      await yes(tester);

      expect(find.textContaining('Saved: Jordan'), findsOneWidget);
      expect(changes(server), [jordan]);
    });

    testWidgets('a server fault that saved nothing says it may have', (
      tester,
    ) async {
      final server = await open(tester, server: withJordan());
      server.answers[jordan] = () => reply(500);
      await saveJordan(tester, '2027-01-09');
      await yes(tester);

      expect(find.textContaining('It may have saved'), findsOneWidget);
      expect(typedDay(tester), '2027-01-09');
    });

    testWidgets('success that the server does not show is not believed', (
      tester,
    ) async {
      final server = await open(tester, server: withJordan());
      server.answers[jordan] = () => reply(201, {});
      await saveJordan(tester, '2027-01-09');
      await yes(tester);

      expect(
        find.textContaining('does not show this change'),
        findsOneWidget,
      );
    });

    testWidgets('another environment is sent nothing', (tester) async {
      final server = await open(tester, server: withJordan());
      await saveJordan(tester, '2027-01-09');
      server.environment = 'production';
      await yes(tester);

      expect(changes(server), isEmpty);
      expect(find.textContaining('Wrong server.'), findsOneWidget);
    });

    testWidgets('production is named in the question', (tester) async {
      final server = PretendServer(environment: 'production')
        ..announce('JO', 'ifta');
      await open(tester, server: server, settings: production);
      await saveJordan(tester, '2027-01-09');

      expect(asked(tester), contains('PRODUCTION · Jordan'));
    });

    testWidgets('an ended sign-in saves nothing and keeps the day', (
      tester,
    ) async {
      final server = await open(tester, server: withJordan());
      await saveJordan(tester, '2027-01-09');
      server.endSessions();
      await yes(tester);

      expect(find.textContaining('Your sign-in ended.'), findsOneWidget);
      // Sent once, refused by the server, and not repeated after signing in.
      expect(changes(server), [jordan]);
      expect(server.hijri['JO/ifta']!.months.keys, ['1448-07']);
      await tester.enterText(byKey('email'), email);
      await tester.enterText(byKey('password'), password);
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(typedDay(tester), '2027-01-09');
    });
  });

  group('removing', () {
    testWidgets('a month asks first', (tester) async {
      final server = await open(tester, server: withJordan());
      await press(tester, 'hijri-remove-JO-ifta-1448-07');
      expect(asked(tester), contains('calculated Umm al-Qura date'));
      await cancel(tester);
      expect(changes(server), isEmpty);

      await press(tester, 'hijri-remove-JO-ifta-1448-07');
      await yes(tester);

      expect(server.hijri['JO/ifta']!.months, isEmpty);
      expect(find.text('No month entered.'), findsOneWidget);
    });

    testWidgets('an authority only without months', (tester) async {
      final server = await open(tester, server: withJordan());
      final button = byKey('hijri-remove-authority-JO-ifta');
      expect(tester.widget<OutlinedButton>(button).onPressed, isNull);

      await press(tester, 'hijri-remove-JO-ifta-1448-07');
      await yes(tester);
      await press(tester, 'hijri-remove-authority-JO-ifta');
      expect(asked(tester), contains('Remove Council of Ifta from Jordan?'));
      await yes(tester);

      expect(server.hijri, isEmpty);
    });
  });

  group('authorities', () {
    const put = 'PUT /v1/admin/hijri/JO/council-of-ifta';

    testWidgets('one is added after two questions', (tester) async {
      final server = await open(tester);
      await press(tester, 'hijri-add-JO');
      await typeNames(tester, ' Council of Ifta ', 'مجلس الإفتاء');
      expect(asked(tester), contains('ID: council-of-ifta'));
      expect(changes(server), isEmpty);
      await yes(tester);

      expect(changes(server), [put]);
      expect(server.hijri['JO/council-of-ifta']!.nameEn, 'Council of Ifta');
      expect(server.hijri['JO/council-of-ifta']!.nameAr, 'مجلس الإفتاء');
      // Ready for its month.
      await typeDay(tester, '2027-01-09');
      await press(tester, 'hijri-save');
      expect(asked(tester), contains('Council of Ifta'));
    });

    testWidgets('a name in use never renames the one there', (tester) async {
      final server = PretendServer()
        ..announce('JO', 'council-of-ifta', nameEn: 'Old name');
      await open(tester, server: server);
      await choose(tester, 'hijri-country', 'Jordan');
      await press(tester, 'hijri-add-authority');
      await typeNames(tester, 'Council of Ifta', 'مجلس الإفتاء');

      expect(asked(tester), contains('already has an authority'));
      expect(changes(server), isEmpty);
    });

    testWidgets('a second one says people will be asked', (tester) async {
      await open(tester, server: withJordan());
      await choose(tester, 'hijri-country', 'Jordan');
      await press(tester, 'hijri-add-authority');
      await typeNames(tester, 'Another', 'جهة أخرى');

      expect(asked(tester), contains('Jordan then has 2 authorities'));
    });

    testWidgets('Iraq\'s first one says the other is needed', (tester) async {
      await open(tester);
      await press(tester, 'hijri-add-IQ');
      expect(asked(tester), contains('Kurdistan'));
      await typeNames(tester, 'Sunni Endowment', 'الوقف السني');

      expect(asked(tester), contains('Iraq needs 2.'));
    });

    testWidgets('names are corrected, and the id stays', (tester) async {
      final server = await open(tester, server: withJordan());
      await press(tester, 'hijri-rename-JO-ifta');
      await typeNames(tester, 'Council of Iftaa', 'مجلس الإفتاء');
      expect(asked(tester), contains('Was: Council of Ifta'));
      await yes(tester);

      expect(server.hijri.keys, ['JO/ifta']);
      expect(server.hijri['JO/ifta']!.nameEn, 'Council of Iftaa');
      expect(server.hijri['JO/ifta']!.months, {'1448-07': '2026-12-11'});
    });

    testWidgets('typed names are kept when saving fails', (tester) async {
      final server = PretendServer()..answers[put] = () => reply(500);
      await open(tester, server: server);
      await press(tester, 'hijri-add-JO');
      await typeNames(tester, 'Council of Ifta', 'مجلس الإفتاء');
      await yes(tester);
      expect(find.textContaining('It may have saved'), findsOneWidget);

      await press(tester, 'hijri-add-JO');
      expect(field(tester, 'authority-en'), 'Council of Ifta');
    });

    testWidgets('the window comes filled from the list', (tester) async {
      final server = await open(tester);
      await press(tester, 'hijri-add-JO');
      expect(field(tester, 'authority-en'), "General Iftaa' Department");
      expect(field(tester, 'authority-ar'), 'دائرة الإفتاء العام');

      await press(tester, 'authority-continue');
      await yes(tester);

      final saved = server.hijri['JO/general-iftaa-department']!;
      expect(saved.nameEn, "General Iftaa' Department");
      expect(saved.nameAr, 'دائرة الإفتاء العام');
    });

    for (final (country, arabic) in [
      ('BH', 'هيئة الرؤية الشرعية'),
      ('SD', 'مجمع الفقه الإسلامي'),
      ('MR', 'اللجنة الوطنية للأهلة'),
    ]) {
      testWidgets('$country is filled in Arabic only', (tester) async {
        final server = await open(tester);
        await press(tester, 'hijri-add-$country');

        expect(field(tester, 'authority-en'), isEmpty);
        expect(field(tester, 'authority-ar'), arabic);
        expect(asked(tester), contains('still your open decision'));
        await press(tester, 'authority-continue');
        expect(asked(tester), contains('Fill in both names.'));
        expect(changes(server), isEmpty);
      });
    }

    testWidgets('Iraq\'s second one is offered, the first is "Added"', (
      tester,
    ) async {
      final server = await open(tester);
      await press(tester, 'hijri-add-IQ');
      expect(field(tester, 'authority-en'), 'Sunni Endowment Diwan');
      await press(tester, 'authority-continue');
      await yes(tester);

      await press(tester, 'hijri-add-IQ');
      expect(
        field(tester, 'authority-en'),
        'Office of Al-Sayyid Ali Al-Husseini Al-Sistani',
      );
      expect(
        tester.widget<TextButton>(byKey('authority-fill-0')).onPressed,
        isNull,
      );
      expect(find.text('Added'), findsOneWidget);
      await press(tester, 'authority-continue');
      await yes(tester);

      expect(server.hijri, hasLength(2));
    });

    testWidgets('an old name is replaced with "Fill in"', (tester) async {
      final server = await open(tester, server: withJordan());
      await press(tester, 'hijri-rename-JO-ifta');
      expect(field(tester, 'authority-en'), 'Council of Ifta');
      await press(tester, 'authority-fill-0');
      await press(tester, 'authority-continue');
      await yes(tester);

      expect(server.hijri.keys, ['JO/ifta']);
      expect(server.hijri['JO/ifta']!.nameEn, "General Iftaa' Department");
    });

    testWidgets('the same name under another ID is refused', (tester) async {
      final server = PretendServer()
        ..announce('JO', 'ifta', nameAr: 'دائرة الإفتاء العام');
      await open(tester, server: server);
      await choose(tester, 'hijri-country', 'Jordan');
      await press(tester, 'hijri-add-authority');
      await typeNames(tester, 'Iftaa', 'دائرة الإفتاء العام');

      expect(asked(tester), contains('already has an authority with this name'));
      expect(changes(server), isEmpty);
    });
  });

  group('removing an authority', () {
    PretendServer iraq(int count) {
      final server = PretendServer();
      for (var i = 1; i <= count; i++) {
        server.announce('IQ', 'a$i', nameEn: 'Authority $i');
      }
      return server;
    }

    testWidgets('that leaves one says everyone gets its dates', (tester) async {
      await open(tester, server: iraq(2));
      await press(tester, 'hijri-remove-authority-IQ-a1');

      expect(
        asked(tester),
        contains(
          'Iraq then has only Authority 2, so everyone in Iraq gets its dates '
          'without being asked.',
        ),
      );
    });

    for (final count in [1, 3]) {
      testWidgets('that leaves ${count - 1} does not say so', (tester) async {
        await open(tester, server: iraq(count));
        await press(tester, 'hijri-remove-authority-IQ-a1');

        expect(asked(tester), contains('Remove Authority 1 from Iraq?'));
        expect(asked(tester), isNot(contains('without being asked')));
      });
    }
  });

  group('the day box is emptied', () {
    PretendServer lebanon() => withJordan()
      ..announce('LB', 'dar', nameEn: 'Dar al-Fatwa')
      ..announce('LB', 'shia', nameEn: 'Shia Council');

    testWidgets('when the country changes', (tester) async {
      await open(tester, server: lebanon());
      await press(tester, 'hijri-enter-JO-ifta');
      await typeDay(tester, '2027-01-09');
      await choose(tester, 'hijri-country', 'Jordan');
      expect(typedDay(tester), '2027-01-09');

      await choose(tester, 'hijri-country', 'Kuwait');
      expect(typedDay(tester), isEmpty);
    });

    testWidgets('when the authority changes', (tester) async {
      await open(tester, server: lebanon());
      await press(tester, 'hijri-enter-LB-dar');
      await typeDay(tester, '2027-01-09');
      await choose(tester, 'hijri-authority', 'Shia Council');

      expect(typedDay(tester), isEmpty);
    });

    testWidgets('when another authority is added', (tester) async {
      await open(tester, server: withJordan());
      await press(tester, 'hijri-enter-JO-ifta');
      await typeDay(tester, '2027-01-09');
      await press(tester, 'hijri-add-authority');
      await typeNames(tester, 'Another', 'جهة أخرى');
      await yes(tester);

      expect(typedDay(tester), isEmpty);
    });

    testWidgets('when Reload takes the authority away', (tester) async {
      final server = await open(tester, server: lebanon());
      await press(tester, 'hijri-enter-LB-dar');
      await typeDay(tester, '2027-01-09');
      server.hijri.remove('LB/dar');
      await press(tester, 'hijri-reload');

      expect(typedDay(tester), isEmpty);
    });

    testWidgets('after removing a month', (tester) async {
      await open(tester, server: withJordan());
      await press(tester, 'hijri-correct-JO-ifta-1448-07');
      await press(tester, 'hijri-remove-JO-ifta-1448-07');
      await cancel(tester);
      expect(typedDay(tester), '2026-12-11');

      await press(tester, 'hijri-remove-JO-ifta-1448-07');
      await yes(tester);
      expect(typedDay(tester), isEmpty);
    });
  });
}
