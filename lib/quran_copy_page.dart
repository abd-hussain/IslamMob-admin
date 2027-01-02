/// The page of one Quran copy: preview, facts, PDF and page lists, and the way
/// to edit it and to record its review.
library;

import 'package:flutter/material.dart';

import 'api.dart';
import 'quran_actions.dart';
import 'quran_copy.dart';
import 'quran_copy_form.dart';
import 'quran_parts.dart';
import 'quran_review.dart';
import 'sign_in.dart';
import 'states.dart';
import 'theme.dart';
import 'transport.dart';

class QuranCopyPage extends StatelessWidget {
  const QuranCopyPage({
    super.key,
    required this.api,
    required this.id,
    required this.openTab,
    required this.pickFile,
  });

  final Api api;
  final String id;
  final void Function(Uri url) openTab;
  final PickFile pickFile;

  /// Reads the copy again on the way back, as it may have changed.
  Future<void> _edit(
    BuildContext context,
    QuranCopy copy,
    List<QuranCopy> all,
    VoidCallback reload,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final saved = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) => QuranCopyForm(
          api: api,
          all: all,
          copy: copy,
          pickFile: pickFile,
          openTab: openTab,
        ),
      ),
    );
    if (saved != null) {
      messenger.showSnackBar(SnackBar(content: Text('Saved $saved.')));
    }
    if (context.mounted) reload();
  }

  Future<void> _review(
    BuildContext context,
    QuranCopy copy,
    List<QuranCopy> all,
    VoidCallback reload,
  ) async {
    // A copy comes back when "Edit this copy" was pressed on a warning.
    final toEdit = await Navigator.of(context).push(
      MaterialPageRoute<QuranCopy>(
        builder: (context) => Theme(
          data: reviewTheme(Theme.of(context)),
          child: QuranReviewPage(
            api: api,
            copy: copy,
            all: all,
            openTab: openTab,
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    if (toEdit != null && toEdit.canEdit) {
      await _edit(context, toEdit, all, reload);
    } else {
      reload();
    }
  }

  /// What can be done with this copy, and why something cannot.
  Widget _actions(
    BuildContext context,
    QuranCopy copy,
    List<QuranCopy> all,
    VoidCallback reload,
  ) {
    Widget action(CopyAction kind) => OutlinedButton(
      onPressed: () async {
        await openAction(context, api, kind, copy, all);
        if (context.mounted) reload();
      },
      child: Text(kind.label),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Wrap(
          spacing: 8,
          children: [
            if (copy.canEdit)
              FilledButton.tonalIcon(
                onPressed: () => _edit(context, copy, all, reload),
                icon: const Icon(Icons.edit),
                label: const Text('Edit'),
              ),
            if (copy.canEditRiwayah)
              FilledButton.tonalIcon(
                onPressed: () => _edit(context, copy, all, reload),
                icon: const Icon(Icons.edit),
                label: const Text('Edit the riwayah'),
              ),
            if (copy.canReview)
              FilledButton.tonalIcon(
                onPressed: () => _review(context, copy, all, reload),
                icon: const Icon(Icons.fact_check),
                label: const Text('Record the review'),
              ),
            if (copy.review?.result == 'passed') ...[
              if (copy.state == CopyState.checked) action(CopyAction.publish),
              if (copy.state == CopyState.hidden) action(CopyAction.republish),
            ],
            if (copy.canEdit) action(CopyAction.delete),
            if (copy.state == CopyState.published) action(CopyAction.hide),
            if (!copy.canEdit) action(CopyAction.move),
            if (copy.state == CopyState.published ||
                copy.state == CopyState.hidden)
              action(CopyAction.withdraw),
            if (copy.state == CopyState.withdrawn) action(CopyAction.replace),
          ],
        ),
        if (!copy.canEdit)
          const Text(
            'This copy was published, so its file, pages and texts never '
            'change. Add a correction as a new copy.',
          ),
        if (copy.state == CopyState.published)
          const Text(
            'To enter or change the riwayah, hide the copy first. Then save it, '
            'record the review and publish.',
          ),
        if (copy.state == CopyState.published && copy.review != null)
          const Text('Hide this copy before recording a new review.'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('IslamMob Admin · Quran copy'),
        actions: [SignOutButton(api)],
      ),
      // There is no route for one copy. The list also says what the other
      // copies are, which a withdrawn one needs.
      body: LoadView<List<QuranCopy>>(
        load: () => readCopies(api),
        builder: (context, all, reload) {
          final copy = all.where((copy) => copy.id == id).firstOrNull;
          if (copy == null) {
            return Notice(
              'This copy is not on the server any more. Go back to the list.',
              action: 'Reload',
              onAction: reload,
            );
          }
          return _content(context, copy, all, reload);
        },
      ),
    );
  }

  Widget _content(
    BuildContext context,
    QuranCopy copy,
    List<QuranCopy> all,
    VoidCallback reload,
  ) {
    final titles = Theme.of(context).textTheme;
    return SelectionArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(child: InfoNote(firebaseNote)),
                const SizedBox(width: 16),
                OutlinedButton(onPressed: reload, child: const Text('Reload')),
              ],
            ),
            const SizedBox(height: 16),
            if (copy.startPageWarning case final warning?) ...[
              InfoNote(warning),
              const SizedBox(height: 16),
            ],
            _actions(context, copy, all, reload),
            const SizedBox(height: 24),
            Wrap(
              spacing: 32,
              runSpacing: 24,
              children: [
                CopyPreview(
                  settings: api.settings,
                  copy: copy,
                  all: all,
                  width: 280,
                  height: 380,
                ),
                SizedBox(width: 640, child: _facts(context, copy, all)),
              ],
            ),
            const SizedBox(height: 32),
            Text('Start pages', style: titles.titleLarge),
            const Text('Pages of the PDF, counted from 1.'),
            const SizedBox(height: 16),
            Text('Surahs', style: titles.titleMedium),
            const SizedBox(height: 8),
            PageListView('Surah', surahKeys, copy.surahPages),
            const SizedBox(height: 24),
            Text('Juz', style: titles.titleMedium),
            const SizedBox(height: 8),
            PageListView('Juz', juzKeys, copy.juzPages),
          ],
        ),
      ),
    );
  }

  Widget _facts(BuildContext context, QuranCopy copy, List<QuranCopy> all) {
    final review = copy.review;
    final published = copy.publishedAt;
    final error = TextStyle(color: Theme.of(context).colorScheme.error);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          copy.name,
          style: Theme.of(context).textTheme.headlineSmall,
          textDirection: directionFor(copy, copy.name),
        ),
        const SizedBox(height: 8),
        if (copy.description.isEmpty)
          const Text('No description')
        else
          Text(
            copy.description,
            textDirection: directionFor(copy, copy.description),
          ),
        const SizedBox(height: 16),
        _Fact(
          'State',
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StateLabel(copy.state),
              const SizedBox(height: 4),
              Text(copy.state.meaning),
            ],
          ),
        ),
        if (copy.state == CopyState.withdrawn) ..._withdrawal(copy, all),
        _Fact('ID', Text(copy.id)),
        _Fact('Language', Text(languageName(copy.language))),
        _Fact('Riwayah', riwayahText(copy)),
        _Fact('Position', Text('${copy.position} (lower is shown first)')),
        _Fact(
          'Review',
          review == null
              ? Text(
                  copy.state == CopyState.published
                      ? 'Not reviewed. It is published already, taken over '
                            'from Firebase.'
                      : 'Not reviewed',
                  style: copy.state == CopyState.published ? error : null,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${review.result == 'passed' ? 'Passed' : 'Failed'} '
                      'on ${review.date}',
                      style: review.result == 'passed' ? null : error,
                    ),
                    if (review.note.isNotEmpty)
                      Text(
                        review.note,
                        textDirection: directionOf(review.note),
                      ),
                  ],
                ),
        ),
        _Fact(
          'First published',
          Text(published == null ? 'Never' : utcTime(published)),
        ),
        _Fact('Updated', Text(utcTime(copy.updatedAt))),
        _Fact('Revision', Text('${copy.revision}')),
        _Fact('PDF', _pdf(copy, all)),
        _Fact('PDF SHA-256', Text(copy.sha256)),
      ],
    );
  }

  List<Widget> _withdrawal(QuranCopy copy, List<QuranCopy> all) {
    final when = copy.withdrawnAt;
    final told = toldToPhones(copy, all);
    final named = all
        .where((other) => other.id == copy.replacedBy)
        .firstOrNull;
    return [
      if (when != null) _Fact('Withdrawn', Text(utcTime(when))),
      _Fact(
        'Saved choice',
        Text(switch ((copy.replacedBy, copy.replacementComing)) {
          (final String other, _) =>
            'Replaced by $other'
                '${named == null ? '' : ' (${named.state.label})'}',
          (null, true) => 'No replacement named yet: the fix is coming',
          _ => 'No replacement: this copy is gone',
        }),
      ),
      _Fact(
        'Phones are told',
        Text(switch ((told.replacedBy, told.coming)) {
          (final String other, _) => 'Download the corrected copy $other',
          (null, true) => 'The fix is coming',
          _ => 'This copy is gone and nothing replaces it',
        }),
      ),
    ];
  }

  Widget _pdf(QuranCopy copy, List<QuranCopy> all) {
    final size = fileSize(copy.sizeBytes);
    if (!isServed(copy.pdfFile, all)) {
      return Text(
        '$size. The server no longer gives this file: only withdrawn copies '
        'use it.',
      );
    }
    final url = fileUrl(api.settings, copy.pdfFile);
    if (url == null) return Text('$size. The file name cannot be read.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(size),
        const SizedBox(height: 4),
        FilledButton.icon(
          onPressed: () => openTab(url),
          icon: const Icon(Icons.open_in_new),
          label: const Text('Open the PDF'),
        ),
        const SizedBox(height: 4),
        Text('$url'),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: value),
        ],
      ),
    );
  }
}
