/// A Quran copy as `GET /v1/admin/mushafs` gives it, and the rules of
/// `docs/api.md` that the panel needs to show one truthfully.
library;

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'quran_page_check.dart';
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
    required this.riwayah,
    required this.previewFile,
    required this.pdfFile,
    required this.pdfCount,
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
      'riwayah': final String? riwayah,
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
        // Blank is "not entered", as null is. It is never filled in.
        riwayah: riwayah == null || riwayah.trim().isEmpty ? null : riwayah,
        previewFile: previewFile,
        pdfFile: pdfFile,
        pdfCount: readPdfCount(json['pdf']),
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

  /// As the founder typed it. Null until it is entered.
  final String? riwayah;

  /// Null only for a copy taken over from Firebase.
  final String? previewFile;
  final String pdfFile;
  final PdfCount pdfCount;
  String? get startPageWarning => pageWarning(pdfCount, surahPages, juzPages);
  String? get publishWarning => publishPageWarning(
    pdfCount,
    surahPages,
    juzPages,
    publishedBefore: publishedAt != null,
  );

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

  /// The nine fields that `PUT` sends, as saved.
  Map<String, Object?> get content => {
    'name': name,
    'description': description,
    'language': language,
    'riwayah': riwayah,
    'preview_file': previewFile,
    'pdf_file': pdfFile,
    'sorah_to_page_numbers': surahPages,
    'juz_to_page_numbers': juzPages,
    'position': position,
  };

  /// Whether [other] holds the same nine fields. The revision alone does not
  /// say so: a copy deleted and added again starts at 1 once more.
  bool sameContent(Map<String, Object?> other) =>
      content.entries.every((field) {
        final value = field.value;
        return value is Map
            ? mapEquals(value, other[field.key] as Map?)
            : value == other[field.key];
      });

  /// Only a copy that was never published can be changed, apart from
  /// [canEditRiwayah].
  bool get canEdit =>
      state == CopyState.draft || state == CopyState.checked;

  /// A published copy keeps its file, pages and texts for ever. Its riwayah can
  /// still be entered or corrected, but only while it is hidden.
  bool get canEditRiwayah => state == CopyState.hidden;

  /// A published copy takes a review only if it has none (an imported one), and
  /// a withdrawn copy takes none.
  bool get canReview => switch (state) {
    CopyState.draft || CopyState.checked || CopyState.hidden => true,
    CopyState.published => review == null,
    CopyState.withdrawn => false,
  };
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
    final all = copies.map(QuranCopy.fromJson).toList();
    // Imported IDs follow section 7. Both ID and PDF must unambiguously
    // identify the copy and file named in a confirmation.
    final ids = <String>{};
    final validId = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$');
    for (final copy in all) {
      if (!ids.add(copy.id) ||
          !validId.hasMatch(copy.id) ||
          !_fileName.hasMatch(copy.pdfFile) ||
          copy.pdfFile != '${copy.sha256}.pdf') {
        throw const FormatException('Invalid copy ID or PDF');
      }
    }
    return all;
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

/// The replacement of a withdrawn [copy], followed through replacements that
/// were withdrawn too.
({String? replacedBy, bool coming}) _followed(
  QuranCopy copy,
  Map<String, QuranCopy> byId,
) {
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
  return (replacedBy: target, coming: coming);
}

/// What `GET /v1/mushafs` tells phones about a withdrawn [copy] (`docs/api.md`,
/// section 4): a replacement that was withdrawn too is followed, and one that
/// is not published means the fix is coming.
({String? replacedBy, bool coming}) toldToPhones(
  QuranCopy copy,
  List<QuranCopy> all,
) {
  final byId = {for (final other in all) other.id: other};
  final told = _followed(copy, byId);
  final target = told.replacedBy;
  if (target != null && byId[target]?.state != CopyState.published) {
    return (replacedBy: null, coming: true);
  }
  return told;
}

/// Include every earlier link, even when [copy] is itself withdrawn and
/// currently points onwards to another correction.
List<String> withdrawnLeadingTo(QuranCopy copy, List<QuranCopy> all) {
  final previous = <String, List<String>>{};
  for (final other in all) {
    if (other.state == CopyState.withdrawn && other.replacedBy != null) {
      (previous[other.replacedBy!] ??= []).add(other.id);
    }
  }
  final seen = {copy.id};
  final pending = [copy.id];
  while (pending.isNotEmpty) {
    for (final id in previous[pending.removeLast()] ?? const <String>[]) {
      if (seen.add(id)) pending.add(id);
    }
  }
  return [
    for (final other in all)
      if (other.id != copy.id && seen.contains(other.id)) other.id,
  ];
}

/// A deleted draft can be created again with the same revision.
bool sameCopy(QuranCopy before, QuranCopy? now) =>
    now != null &&
    before.id == now.id &&
    before.revision == now.revision &&
    before.updatedAt == now.updatedAt &&
    before.state == now.state &&
    before.publishedAt == now.publishedAt &&
    before.withdrawnAt == now.withdrawnAt &&
    before.review == now.review &&
    before.sha256 == now.sha256 &&
    before.replacedBy == now.replacedBy &&
    before.replacementComing == now.replacementComing &&
    before.sameContent(now.content);
