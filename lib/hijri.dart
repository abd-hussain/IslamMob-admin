/// What the "Hijri dates" page knows: the countries, the months and what the
/// server holds. No date is ever worked out for a user: the founder types each
/// announced one.
library;

/// The countries to enter every month, by name. From the Islamic Reviewer's
/// list (`IslamMob-backend/docs/hijri-calendars.md`, 30 December 2026). The
/// server has no list of its own.
const hijriCountries = {
  'DZ': 'Algeria',
  'BH': 'Bahrain',
  'EG': 'Egypt',
  'IQ': 'Iraq',
  'JO': 'Jordan',
  'KW': 'Kuwait',
  'LB': 'Lebanon',
  'MR': 'Mauritania',
  'MA': 'Morocco',
  'OM': 'Oman',
  'PS': 'Palestine',
  'QA': 'Qatar',
  'SA': 'Saudi Arabia',
  'SO': 'Somalia',
  'SD': 'Sudan',
  'SY': 'Syria',
  'TN': 'Tunisia',
  'AE': 'United Arab Emirates',
};

/// The founder's decisions of 30 December 2026: nothing is entered for these,
/// and apps show the calculated date there. The server does not refuse them.
const leftOutCountries = {
  'KM': 'Comoros',
  'DJ': 'Djibouti',
  'LY': 'Libya',
  'YE': 'Yemen',
};

/// An authority's official names. [en] is null where no official English name
/// is confirmed: the founder has not decided it yet.
typedef ListedName = ({String ar, String? en});

/// Whose announcement counts, with the names from the Islamic Reviewer's table
/// of 30 December 2026. Two means that the app asks each person to choose. The
/// backend makes the same ids from these English names, with [authorityId].
const listedAuthorities = <String, List<ListedName>>{
  'DZ': [
    (
      ar: 'وزارة الشؤون الدينية والأوقاف',
      en: 'Ministry of Religious Affairs and Wakfs',
    ),
  ],
  'BH': [(ar: 'هيئة الرؤية الشرعية', en: null)],
  'EG': [(ar: 'دار الإفتاء المصرية', en: "Egypt's Dar Al-Ifta")],
  'IQ': [
    (ar: 'ديوان الوقف السني', en: 'Sunni Endowment Diwan'),
    (
      ar: 'مكتب السيد علي الحسيني السيستاني',
      en: 'Office of Al-Sayyid Ali Al-Husseini Al-Sistani',
    ),
  ],
  'JO': [(ar: 'دائرة الإفتاء العام', en: "General Iftaa' Department")],
  'KW': [(ar: 'هيئة الرؤية الشرعية', en: 'Kuwait Sighting Authority')],
  'LB': [
    (ar: 'دار الفتوى في الجمهورية اللبنانية', en: 'Dar al-Fatwa'),
    (ar: 'المجلس الإسلامي الشيعي الأعلى', en: 'Supreme Islamic Shiite Council'),
  ],
  'MR': [(ar: 'اللجنة الوطنية للأهلة', en: null)],
  'MA': [
    (
      ar: 'وزارة الأوقاف والشؤون الإسلامية',
      en: 'Ministry of Endowments and Islamic Affairs',
    ),
  ],
  'OM': [
    (
      ar: 'وزارة الأوقاف والشؤون الدينية',
      en: 'Ministry of Endowments and Religious Affairs',
    ),
  ],
  'PS': [(ar: 'دار الإفتاء الفلسطينية', en: 'Palestinian Dar al-Iftaa')],
  'QA': [(ar: 'لجنة تحري رؤية الهلال', en: 'Crescent Sighting Committee')],
  'SA': [(ar: 'المحكمة العليا', en: 'Supreme Court')],
  'SO': [
    (
      ar: 'وزارة الأوقاف والشؤون الإسلامية',
      en: 'Ministry of Endowments and Islamic Affairs',
    ),
  ],
  'SD': [(ar: 'مجمع الفقه الإسلامي', en: null)],
  'SY': [
    (
      ar: 'اللجنة الوطنية لرصد الأهلة',
      en: 'National Committee on Observing Crescents',
    ),
  ],
  'TN': [(ar: 'مفتي الجمهورية', en: 'Mufti of the Republic')],
  'AE': [(ar: 'مجلس الإمارات للإفتاء الشرعي', en: 'UAE Council for Fatwa')],
};

/// Whether [listed] is one of [there] already, by its names or its id.
bool isAdded(ListedName listed, List<HijriAuthority> there) {
  final en = listed.en;
  return there.any(
    (one) =>
        one.nameAr == listed.ar ||
        (en != null && (one.nameEn == en || one.id == authorityId(en))),
  );
}

/// The listed authority a new one most likely is, or null when that is not
/// certain: one that is there under other names may be any of them.
ListedName? nextListed(String country, List<HijriAuthority> there) {
  final listed = listedAuthorities[country] ?? const <ListedName>[];
  final missing = [
    for (final one in listed)
      if (!isAdded(one, there)) one,
  ];
  return missing.length == listed.length - there.length
      ? missing.firstOrNull
      : null;
}

String countryName(String code) =>
    hijriCountries[code] ?? leftOutCountries[code] ?? code;

/// What to keep in mind when adding an authority to this country.
String? authorityWarning(String country) => switch (country) {
  'SA' => 'Never add Umm al-Qura: it is the calculated calendar.',
  'IQ' => "Do not add the Kurdistan Region's ministry: it is not confirmed.",
  'AE' => 'The Presidential Court gives out the announcement.',
  _ => null,
};

const _monthNames = [
  'Muharram',
  'Safar',
  'Rabi al-Awwal',
  'Rabi al-Thani',
  'Jumada al-Ula',
  'Jumada al-Akhirah',
  'Rajab',
  "Sha'ban",
  'Ramadan',
  'Shawwal',
  "Dhu al-Qa'dah",
  'Dhu al-Hijjah',
];

/// A Hijri year and month.
class HijriMonth {
  /// [month] may run over: month 13 of 1448 is month 1 of 1449.
  const HijriMonth(int year, int month) : _count = year * 12 + month - 1;

  /// From the server's form, such as `1448-09`.
  factory HijriMonth.parse(String code) {
    final found = RegExp(r'^(1[45][0-9]{2})-(0[1-9]|1[0-2])$').firstMatch(code);
    if (found == null) throw const FormatException('Not a Hijri month');
    return HijriMonth(int.parse(found[1]!), int.parse(found[2]!));
  }

  final int _count;

  int get year => _count ~/ 12;
  int get month => _count % 12 + 1;
  String get code => '$year-${'$month'.padLeft(2, '0')}';
  String get name => '${_monthNames[month - 1]} $year';

  HijriMonth plus(int months) => HijriMonth(year, month + months);

  /// Where the arithmetic calendar puts the 1st, as the server's typing check
  /// does. Only to know which month is coming: it is never shown or saved.
  DateTime get calculatedStart {
    final julianDay =
        (59 * (month - 1) + 1) ~/ 2 +
        (year - 1) * 354 +
        (3 + 11 * year) ~/ 30 +
        1948440;
    // 2451545 is the Julian day of 1 January 2000.
    return DateTime.utc(2000, 1, 1 + julianDay - 2451545);
  }

  @override
  bool operator ==(Object other) =>
      other is HijriMonth && other._count == _count;

  @override
  int get hashCode => _count;
}

/// The month the founder enters next. One that began in the last three days is
/// still it, as it may have been announced only just now.
HijriMonth comingMonth(DateTime today) {
  final earliest = DateTime.utc(today.year, today.month, today.day - 3);
  // A year before [today], so never too late.
  var month = HijriMonth((today.year - 622) * 33 ~/ 32 - 1, 1);
  while (month.calculatedStart.isBefore(earliest)) {
    month = month.plus(1);
  }
  return month;
}

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _gregorianMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// The day written as year-month-day, or null when it is not a real one.
DateTime? parseDay(String text) {
  if (!RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(text)) return null;
  final [year, month, day] = text.split('-').map(int.parse).toList();
  final date = DateTime.utc(year, month, day);
  // A day such as 30 February would silently become one in March.
  return year > 0 && date.month == month && date.day == day ? date : null;
}

/// "Saturday 9 January 2027", so that a wrong day or month is seen.
String dayInWords(String text) {
  final date = parseDay(text);
  return date == null
      ? text
      : '${_weekdays[date.weekday - 1]} ${date.day} '
            '${_gregorianMonths[date.month - 1]} ${date.year}';
}

/// One authority of a country, with the months entered for it.
class HijriAuthority {
  const HijriAuthority({
    required this.country,
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.months,
  });

  final String country;
  final String id;
  final String nameAr;
  final String nameEn;

  /// The first day of each entered month, by the month's code.
  final Map<String, String> months;
}

/// Everything in the answer of `GET /v1/hijri`.
List<HijriAuthority> hijriFromJson(Object? json) {
  const wrong = FormatException('Not Hijri months');
  if (json case {'countries': final List countries}) {
    final all = <HijriAuthority>[];
    for (final entry in countries) {
      if (entry case {
        'country': final String country,
        'authorities': final List authorities,
      }) {
        for (final authority in authorities) {
          if (authority case {
            'id': final String id,
            'name_ar': final String nameAr,
            'name_en': final String nameEn,
            'months': final List months,
          }) {
            final days = <String, String>{};
            for (final month in months) {
              if (month case {
                'month': final String code,
                'starts_on': final String day,
              } when parseDay(day) != null) {
                days[HijriMonth.parse(code).code] = day;
              } else {
                throw wrong;
              }
            }
            all.add(
              HijriAuthority(
                country: country,
                id: id,
                nameAr: nameAr,
                nameEn: nameEn,
                months: days,
              ),
            );
          } else {
            throw wrong;
          }
        }
      } else {
        throw wrong;
      }
    }
    return all;
  }
  throw wrong;
}

/// The id of a new authority, made from its English name. It never changes, as
/// phones save the person's choice by it. Null when the name gives none.
String? authorityId(String nameEn) {
  var id = nameEn
      .toLowerCase()
      // "Sistani's" is one word.
      .replaceAll("'", '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+'), '');
  if (id.length > 40) id = id.substring(0, 40);
  id = id.replaceAll(RegExp(r'-+$'), '');
  return id.length < 2 ? null : id;
}

final _arabic = RegExp(r'[\u0621-\u064A\u0671-\u06D3]');

/// Vowel marks and the line that stretches a word: the same name without them.
final _arabicMarks = RegExp(r'[\u0640\u064B-\u065F\u0670]');

/// "Umm al-Qura" in either language.
final _calculated = RegExp(
  r'umm\W*(al|ul)\W*qura|[\u0623\u0627]\u0645\s*\u0627\u0644\u0642\u0631[\u0649\u064A]',
  caseSensitive: false,
);

/// Why these names of an authority cannot be used, or null when they can.
String? namesProblem(String nameEn, String nameAr) {
  if (nameEn.isEmpty || nameAr.isEmpty) return 'Fill in both names.';
  if (nameEn.runes.length > 100 || nameAr.runes.length > 100) {
    return 'A name can be at most 100 characters.';
  }
  if (_arabic.hasMatch(nameEn)) return 'The English name has Arabic letters.';
  if (!_arabic.hasMatch(nameAr)) return 'The Arabic name has no Arabic letters.';
  if (_calculated.hasMatch(nameEn) ||
      _calculated.hasMatch(nameAr.replaceAll(_arabicMarks, ''))) {
    return 'Umm al-Qura is the calculated calendar, not an authority.';
  }
  return null;
}
