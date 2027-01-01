/// The rules of `docs/api.md`, section 5, for what the founder types or picks.
/// The server checks them all again. These say what is wrong before anything is
/// sent.
library;

import 'dart:convert';

import 'quran_copy.dart';

const nameLength = 100;
const descriptionLength = 500;
const riwayahLength = 100;
const noteLength = 500;

/// Characters as the server counts them.
int lengthOf(String text) => text.runes.length;

/// The database takes no zero character and no half of a character.
bool _canBeSaved(String text) =>
    !text.runes.any((rune) => rune == 0 || (rune >= 0xD800 && rune <= 0xDFFF));

final _newId = RegExp(r'^[a-z0-9][a-z0-9_-]{2,39}$');

/// For a copy that does not exist yet. An id cannot be changed later.
String? newIdProblem(String id, List<QuranCopy> all) {
  if (!_newId.hasMatch(id)) {
    return 'The ID is 3 to 40 of a-z, 0-9, _ and -, starting with a letter or '
        'digit.';
  }
  if (all.any((copy) => copy.id == id)) {
    return 'This ID is already used. Choose another one.';
  }
  return null;
}

/// For the name and the description.
String? textProblem(String what, String value, int longest) {
  if (value.trim().isEmpty) return '$what is needed.';
  if (lengthOf(value) > longest) return '$what: at most $longest characters.';
  if (!_canBeSaved(value)) {
    return '$what has a character the server cannot save.';
  }
  return null;
}

/// Empty is allowed: it means not entered, and is sent as null.
String? riwayahProblem(String value) => value.trim().isEmpty
    ? null
    : textProblem('The riwayah', value, riwayahLength);

String? noteProblem(String note) {
  if (lengthOf(note) > noteLength) {
    return 'The note: at most $noteLength characters.';
  }
  if (!_canBeSaved(note)) {
    return 'The note has a character the server cannot save.';
  }
  return null;
}

/// Null when [text] is not a whole number from 1 to 1000.
int? positionFrom(String text) {
  if (!RegExp(r'^[0-9]{1,4}$').hasMatch(text)) return null;
  final position = int.parse(text);
  return position >= 1 && position <= 1000 ? position : null;
}

/// The day of the check, as `YYYY-MM-DD`, not after tomorrow (UTC).
String? dateProblem(String text, DateTime now) {
  const wrong = 'Write the day as year-month-day, such as 2026-12-28.';
  if (!RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(text)) return wrong;
  final [year, month, day] = text.split('-').map(int.parse).toList();
  final date = DateTime.utc(year, month, day);
  // A day such as 30 February would silently become one in March.
  if (year == 0 || date.month != month || date.day != day) return wrong;
  final today = now.toUtc();
  if (date.isAfter(DateTime.utc(today.year, today.month, today.day + 1))) {
    return 'The day of the check cannot be after tomorrow.';
  }
  return null;
}

/// The line of the first thing that does not belong in a list of "key": page
/// pairs. Looked for here because a browser's JSON error names no place.
int _brokenLine(String text) {
  var expect = 'start';
  var at = 0;
  final tokens = RegExp(r'("(?:[^"\\\n]|\\.)*")|([0-9]+(?:\.[0-9]+)?)|(\S)');
  for (final token in tokens.allMatches(text)) {
    final found = token.group(1) != null
        ? 'text'
        : token.group(2) != null
        ? 'number'
        : token.group(3)!;
    final next = switch ((expect, found)) {
      ('start', '{') => 'first key',
      ('first key' || 'key', 'text') => 'colon',
      ('colon', ':') => 'page',
      ('page', 'number' || 'text') => 'comma',
      ('comma', ',') => 'key',
      ('comma' || 'first key', '}') => 'end',
      _ => null,
    };
    if (next == null) {
      at = token.start;
      break;
    }
    expect = next;
    at = token.end;
  }
  return '\n'.allMatches(text.substring(0, at)).length + 1;
}

/// A complete list can still be out of order. Keep the numbers for the PDF
/// warning, but only allow saving when [problem] is null.
typedef PageList = ({Map<String, int>? pages, String? problem});

/// A pasted page list: one JSON object with exactly [keys], whole pages from 1
/// that never go back. [what] is "surah" or "juz".
PageList readPages(String text, List<String> keys, String what) {
  PageList wrong(String problem) => (pages: null, problem: problem);

  if (text.trim().isEmpty) return wrong('Paste the $what list.');
  final shape = 'Paste one list in braces, such as {"${keys[0]}": 1, …}.';
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    return wrong(
      'This is not JSON. Check the commas, quotes and braces near line '
      '${_brokenLine(text)}.',
    );
  }
  if (json is! Map<String, Object?>) return wrong(shape);
  final list = json;
  for (final MapEntry(:key, :value) in list.entries) {
    if (value is! num) {
      return wrong(
        value is String
            ? '"$key": write the page number without quotes.'
            : '"$key" has no page number. $shape',
      );
    }
  }

  // Every value is a number, so each quoted text is a key. Read from the text
  // itself: decoding keeps only the last of two equal keys, without a word, and
  // a browser takes 2.0 for a whole number.
  final entries = RegExp(r'("(?:[^"\\]|\\.)*")\s*:\s*([^,}]*)');
  final written = <String>{};
  for (final entry in entries.allMatches(text)) {
    final key = jsonDecode(entry.group(1)!) as String;
    final page = entry.group(2)!.trim();
    if (!written.add(key)) return wrong('"$key" is in the list twice.');
    if (!RegExp(r'^[0-9]{1,6}$').hasMatch(page) || int.parse(page) < 1) {
      return wrong('"$key": $page is not a page. Pages are 1, 2, 3 and so on.');
    }
  }

  String some(List<String> all) => all.length <= 3
      ? all.join(', ')
      : '${all.take(3).join(', ')} and ${all.length - 3} more';
  final extra = list.keys.where((key) => !keys.contains(key)).toList();
  final missing = keys.where((key) => !list.containsKey(key)).toList();
  if (extra.isNotEmpty || missing.isNotEmpty) {
    return wrong(
      [
        'The $what list needs exactly ${keys.first} to ${keys.last}.',
        if (missing.isNotEmpty) 'Missing: ${some(missing)}.',
        if (extra.isNotEmpty) 'Not wanted: ${some(extra)}.',
      ].join(' '),
    );
  }

  final pages = {for (final key in keys) key: (list[key]! as num).toInt()};
  for (var i = 1; i < keys.length; i++) {
    final before = pages[keys[i - 1]]!;
    final page = pages[keys[i]]!;
    if (page < before) {
      return (
        pages: pages,
        problem:
            '"${keys[i]}" is on page $page, before "${keys[i - 1]}" on page '
            '$before. Pages never go back.',
      );
    }
  }
  return (pages: pages, problem: null);
}

enum FileKind {
  preview(
    'Preview picture',
    'image/jpeg,image/png,image/webp',
    'a JPEG, PNG or WebP picture',
  ),
  pdf('Quran PDF', 'application/pdf', 'a PDF');

  const FileKind(this.label, this.accept, this.words);

  final String label;

  /// The types the server takes for this kind.
  final String accept;
  final String words;

  /// The type to send [start] as, or null when it is not of this kind. The
  /// server looks at the content too, not at the file's name.
  String? contentTypeOf(List<int> start) {
    bool begins(List<int> bytes, [int at = 0]) =>
        start.length >= at + bytes.length &&
        Iterable<int>.generate(
          bytes.length,
        ).every((i) => start[at + i] == bytes[i]);
    final String type;
    if (begins('%PDF-'.codeUnits)) {
      type = 'application/pdf';
    } else if (begins(const [0xFF, 0xD8, 0xFF])) {
      type = 'image/jpeg';
    } else if (begins(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
      type = 'image/png';
    } else if (begins('RIFF'.codeUnits) && begins('WEBP'.codeUnits, 8)) {
      type = 'image/webp';
    } else {
      return null;
    }
    return accept.split(',').contains(type) ? type : null;
  }
}
