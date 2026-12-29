/// A Quran copy as `GET /v1/admin/mushafs` gives it, and the rules of
/// `docs/api.md` that the panel needs to show one truthfully.
library;

import 'api.dart';
import 'settings.dart';

enum CopyState {
  draft('Draft', 'Never published, and no passed review.'),
  checked('Checked', 'Never published. The review passed.'),
  published('Published', 'In the list for apps that read this server.'),
  hidden('Hidden', 'Not in the list. Phones that have it keep it.'),
  withdrawn(
    'Withdrawn',
    'It had a mistake. Phones that learn of this remove it. This is for good.',
  );

  const CopyState(this.label, this.meaning);

  final String label;
  final String meaning;
}

/// The keys of the two page lists, in the order of the surahs and the juz.
final surahKeys = [for (var n = 1; n <= 114; n++) 'quranSorahName$n'];
final juzKeys = [for (var n = 1; n <= 30; n++) '$n'];

/// The Islamic Reviewer's result, as recorded.
typedef Review = ({String result, String date, String note});

class QuranCopy {
  const QuranCopy({
    required this.id,
    required this.name,
    required this.description,
    required this.language,
    required this.previewFile,
    required this.pdfFile,
    required this.sizeBytes,
    required this.sha256,
    required this.surahPages,
    required this.juzPages,
    required this.position,
    required this.state,
    required this.revision,
    required this.review,
    required this.publishedAt,
    required this.withdrawnAt,
    required this.replacedBy,
    required this.replacementComing,
    required this.updatedAt,
  });

  /// Throws a [FormatException] for anything but a whole copy object: a half
  /// read copy must not look like a real one.
  factory QuranCopy.fromJson(Object? json) {
    if (json case {
      'id': final String id,
      'name': final String name,
      'description': final String description,
      'language': final String language,
      'preview_file': final String? previewFile,
      'pdf_file': final String pdfFile,
      'pdf': {'size_bytes': final int sizeBytes, 'sha256': final String sha256},
      'sorah_to_page_numbers': final Map<String, Object?> surahs,
      'juz_to_page_numbers': final Map<String, Object?> juz,
      'position': final int position,
      'state': final String state,
      'revision': final int revision,
      'review': final Object? review,
      'published_at': final String? publishedAt,
      'withdrawn_at': final String? withdrawnAt,
      'replaced_by': final String? replacedBy,
      'replacement_coming': final bool? replacementComing,
      'updated_at': final String updatedAt,
    }) {
      return QuranCopy(
        id: id,
        name: name,
        description: description,
        language: language,
        previewFile: previewFile,
        pdfFile: pdfFile,
        sizeBytes: sizeBytes,
        sha256: sha256,
        surahPages: _pages(surahs),
        juzPages: _pages(juz),
        position: position,
        state:
            CopyState.values.asNameMap()[state] ??
            (throw const FormatException('Unknown state')),
        revision: revision,
        review: _review(review),
        publishedAt: publishedAt,
        withdrawnAt: withdrawnAt,
        replacedBy: replacedBy,
        replacementComing: replacementComing,
        updatedAt: updatedAt,
      );
    }
    throw const FormatException('Not a Quran copy');
  }

  final String id;
  final String name;

  /// Empty only for a copy taken over from Firebase.
  final String description;
  final String language;

  /// Null only for a copy taken over from Firebase.
  final String? previewFile;
  final String pdfFile;
  final int sizeBytes;
  final String sha256;
  final Map<String, int> surahPages;
  final Map<String, int> juzPages;
  final int position;
  final CopyState state;
  final int revision;
  final Review? review;
  final String? publishedAt;
  final String? withdrawnAt;

  /// What was saved at withdrawal. [toldToPhones] can differ.
  final String? replacedBy;
  final bool? replacementComing;
  final String updatedAt;
}

Map<String, int> _pages(Map<String, Object?> json) => {
  for (final MapEntry(:key, :value) in json.entries)
    key: value is int
        ? value
        : throw const FormatException('A page is not a whole number'),
};

Review? _review(Object? json) => switch (json) {
  null => null,
  {
    'result': final String result,
    'date': final String date,
    'note': final String note,
  }
      when result == 'passed' || result == 'failed' =>
    (result: result, date: date, note: note),
  _ => throw const FormatException('Not a review'),
};

/// Every copy, in the order the server shows them.
Future<List<QuranCopy>> readCopies(Api api) async {
  final answer = await api.get('/v1/admin/mushafs');
  if (answer case {'mushafs': final List<Object?> copies}) {
    return [for (final copy in copies) QuranCopy.fromJson(copy)];
  }
  throw const FormatException('Not a list of Quran copies');
}

final _fileName = RegExp(r'^[0-9a-f]{64}\.(pdf|jpg|png|webp)$');

/// Built from the panel's own server address, never from an address in an
/// answer, so a file always comes from the environment on the bar. Null for a
/// name the server never gives.
Uri? fileUrl(PanelSettings settings, String file) =>
    _fileName.hasMatch(file) ? settings.url('/v1/files/$file') : null;

/// The server stops giving a file that only withdrawn copies use.
bool isServed(String file, List<QuranCopy> all) {
  final users = all.where(
    (copy) => copy.pdfFile == file || copy.previewFile == file,
  );
  return users.isEmpty || users.any((copy) => copy.state != CopyState.withdrawn);
}

/// What `GET /v1/mushafs` tells phones about a withdrawn [copy] (`docs/api.md`,
/// section 4): a replacement that was withdrawn too is followed, and one that
/// is not published means the fix is coming.
({String? replacedBy, bool coming}) toldToPhones(
  QuranCopy copy,
  List<QuranCopy> all,
) {
  final byId = {for (final other in all) other.id: other};
  var target = copy.replacedBy;
  var coming = copy.replacementComing ?? false;
  final seen = {copy.id};
  for (
    var next = byId[target];
    next != null && next.state == CopyState.withdrawn && seen.add(next.id);
    next = byId[target]
  ) {
    target = next.replacedBy;
    coming = next.replacementComing ?? false;
  }
  if (target != null && byId[target]?.state != CopyState.published) {
    return (replacedBy: null, coming: true);
  }
  return (replacedBy: target, coming: coming);
}
