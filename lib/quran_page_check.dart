/// The server can report that it could not count the pages (explicit null).
/// An absent or invalid field does not authorize that manual review path.
typedef PdfCount = ({int? pages, bool manual});

PdfCount readPdfCount(Object? pdf) => switch (pdf) {
  {'page_count': final int n} when n > 0 => (pages: n, manual: false),
  {'page_count': null} => (pages: null, manual: true),
  _ => (pages: null, manual: false),
};

/// Report the first offending entry of each list in Quran order, even when
/// the server returns the keys in a different order.
String? pageWarning(
  PdfCount count,
  Map<String, int>? surahs,
  Map<String, int>? juz,
) {
  final last = count.pages;
  if (last == null) {
    return count.manual
        ? 'Could not read the PDF page count. Open the PDF and check every '
              'start page by hand before ticking the review box.'
        : 'The server did not send a valid PDF page count. Passed is off. '
              'Reload. If this message stays, the server needs an update.';
  }

  final errors = <String>[];
  for (var n = 1; n <= _names.length; n++) {
    final page = surahs?['quranSorahName$n'];
    if (page != null && page > last) {
      errors.add('Surah $n (${_names[n - 1]}) starts on page $page.');
      break;
    }
  }
  for (var n = 1; n <= 30; n++) {
    final page = juz?['$n'];
    if (page != null && page > last) {
      errors.add('Juz $n starts on page $page.');
      break;
    }
  }
  if (errors.isEmpty) return null;
  return '${errors.join(' ')} The PDF ends on page $last. '
      'Passed is off. Check the file and the start pages.';
}

// English quranSorahName1–114 from the app's lib/l10n/arb/app_en.arb.
const _names = [
  'Al-Fatiha',
  'Al-Baqarah',
  "Ali 'Imran",
  'An-Nisa',
  "Al-Ma'idah",
  "Al-An'am",
  "Al-A'raf",
  'Al-Anfal',
  'At-Tawbah',
  'Yunus',
  'Hud',
  'Yusuf',
  "Ar-Ra'd",
  'Ibrahim',
  'Al-Hijr',
  'An-Nahl',
  'Al-Isra',
  'Al-Kahf',
  'Maryam',
  'Ta-Ha',
  'Al-Anbiya',
  'Al-Hajj',
  "Al-Mu'minun",
  'An-Nur',
  'Al-Furqan',
  "Ash-Shu'ara",
  'An-Naml',
  'Al-Qasas',
  'Al-Ankabut',
  'Ar-Rum',
  'Luqman',
  'As-Sajda',
  'Al-Ahzab',
  'Saba',
  'Fatir',
  'Ya-Sin',
  'As-Saffat',
  'Sad',
  'Az-Zumar',
  'Ghafir',
  'Fussilat',
  'Ash-Shura',
  'Az-Zukhruf',
  'Ad-Dukhan',
  'Al-Jathiya',
  'Al-Ahqaf',
  'Muhammad',
  'Al-Fath',
  'Al-Hujurat',
  'Qaf',
  'Adh-Dhariyat',
  'At-Tur',
  'An-Najm',
  'Al-Qamar',
  'Ar-Rahman',
  "Al-Waqi'a",
  'Al-Hadid',
  'Al-Mujadila',
  'Al-Hashr',
  'Al-Mumtahina',
  'As-Saff',
  "Al-Jumu'a",
  'Al-Munafiqun',
  'At-Taghabun',
  'At-Talaq',
  'At-Tahrim',
  'Al-Mulk',
  'Al-Qalam',
  'Al-Haqqah',
  "Al-Ma'arij",
  'Nuh',
  'Al-Jinn',
  'Al-Muzzammil',
  'Al-Muddathir',
  'Al-Qiyama',
  'Al-Insan',
  'Al-Mursalat',
  'An-Naba',
  "An-Nazi'at",
  'Abasa',
  'At-Takwir',
  'Al-Infitar',
  'Al-Mutaffifin',
  'Al-Inshiqaq',
  'Al-Buruj',
  'At-Tariq',
  "Al-A'la",
  'Al-Ghashiyah',
  'Al-Fajr',
  'Al-Balad',
  'Ash-Shams',
  'Al-Lail',
  'Ad-Duhaa',
  'Ash-Sharh',
  'At-Tin',
  'Al-Alaq',
  'Al-Qadr',
  'Al-Bayyina',
  'Az-Zalzalah',
  'Al-Adiyat',
  "Al-Qari'ah",
  'At-Takathur',
  'Al-Asr',
  'Al-Humazah',
  'Al-Fil',
  'Quraish',
  "Al-Ma'un",
  'Al-Kawthar',
  'Al-Kafirun',
  'An-Nasr',
  'Al-Masad',
  'Al-Ikhlas',
  'Al-Falaq',
  'An-Nas',
];
