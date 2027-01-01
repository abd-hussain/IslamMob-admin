/// "Review" of Page 2 in `docs/plan.md`: the founder records the Islamic
/// Reviewer's check of the whole copy. A copy can be published only after a
/// passed one.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'api.dart';
import 'quran_actions.dart';
import 'quran_copy.dart';
import 'quran_parts.dart';
import 'quran_rules.dart';
import 'server_check.dart';
import 'sign_in.dart';
import 'states.dart';

const _unreadable = 'The panel cannot read the server\'s answer.';

String _word(String result) => result == 'passed' ? 'Passed' : 'Failed';

class QuranReviewPage extends StatefulWidget {
  const QuranReviewPage({
    super.key,
    required this.api,
    required this.copy,
    required this.all,
    required this.openTab,
  });

  final Api api;
  final QuranCopy copy;
  final List<QuranCopy> all;
  final void Function(Uri url) openTab;

  @override
  State<QuranReviewPage> createState() => _QuranReviewPageState();
}

class _QuranReviewPageState extends State<QuranReviewPage> {
  /// The copy on screen. Its revision is the one the result is recorded for.
  late QuranCopy _copy = widget.copy;
  late List<QuranCopy> _all = widget.all;

  /// No result is chosen for the founder.
  String? _result;
  final _date = TextEditingController();
  final _note = TextEditingController();
  bool _pagesChecked = false;
  bool _passRefused = false;

  bool get _canPass =>
      !_closed &&
      !_passRefused &&
      (_copy.pdfCount.manual ? _pagesChecked : _copy.startPageWarning == null);

  bool _busy = false;
  bool _closed = false;
  String? _message;

  /// The copy after the result was saved.
  QuranCopy? _recorded;

  @override
  void dispose() {
    _date.dispose();
    _note.dispose();
    super.dispose();
  }

  void _say(String message) {
    if (mounted) setState(() => _message = message);
  }

  Future<void> _record() async {
    if (_busy || _closed) return;
    setState(() => _message = null);
    final result = _result;
    final date = _date.text.trim();
    final note = _note.text.trim();
    if (result == null) {
      return _say(
        _canPass
            ? 'Choose Passed or Failed. Nothing was sent.'
            : 'Passed is off. You can still record Failed. Nothing was sent.',
      );
    }
    if (result == 'passed' && !_canPass) {
      return _say('Passed is off. Nothing was sent.');
    }
    final problem = dateProblem(date, DateTime.now()) ?? noteProblem(note);
    if (problem != null) return _say('$problem Nothing was sent.');
    if (result == 'passed' && !_pagesChecked) {
      return _say(
        'A copy passes only after its surah and juz start pages were checked. '
        'Nothing was sent.',
      );
    }

    setState(() => _busy = true);
    try {
      await _send((result: result, date: date, note: note));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send(Review review) async {
    final shown = _copy;
    // Read first: the question below depends on what the copy and the withdrawn
    // ones are now.
    final QuranCopy? before;
    try {
      await widget.api.confirmServer();
      before = await _read();
    } on ApiError catch (error) {
      return _say('Nothing was recorded. ${error.message}');
    } on FormatException {
      return _say('Nothing was recorded. $_unreadable');
    }
    if (!mounted) return;
    if (before == null) return _gone();
    // The PDF reader can give a different count without an edit or revision.
    if (!sameCopy(shown, before) ||
        (review.result == 'passed' && before.pdfCount != shown.pdfCount)) {
      return _changedMeanwhile(before, 'Nothing was recorded.');
    }

    if (!await _confirm(before, review) || !mounted) return;

    if (review.result == 'failed' && shown.state == CopyState.published) {
      final previous = withdrawnLeadingTo(shown, _all);
      final visible = _all.where((c) => c.state == CopyState.published).length;
      try {
        await widget.api.confirmServer();
        final current = await _read();
        if (!mounted) return;
        if (current == null) return _gone();
        if (!sameCopy(shown, current)) {
          return _changedMeanwhile(current, 'Nothing was recorded.');
        }
        if (visible !=
                _all.where((c) => c.state == CopyState.published).length ||
            !listEquals(previous, withdrawnLeadingTo(shown, _all))) {
          return _say(
            'The list changed. Check who would lose a correction and confirm again.',
          );
        }
      } on ApiError catch (error) {
        return _say(error.message);
      } on FormatException {
        return _say(_unreadable);
      }
    }

    try {
      final answer = await widget.api.change(
        'POST',
        '/v1/admin/mushafs/${Uri.encodeComponent(shown.id)}/review',
        body: {
          'revision': shown.revision,
          'result': review.result,
          'date': review.date,
          'note': review.note,
        },
      );
      _done(QuranCopy.fromJson(answer));
    } on ApiError catch (error) {
      await _afterFailure(error, shown, review);
    } on FormatException {
      await _afterFailure(
        const ApiError(
          '$_unreadable It may have saved: reload and check before you try '
          'again.',
          status: 200,
        ),
        shown,
        review,
      );
    }
  }

  Future<bool> _confirm(QuranCopy copy, Review review) {
    final failed = review.result == 'failed';
    final production = widget.api.settings.environment == 'production';
    final hides = failed && copy.state == CopyState.published;
    final question =
        'Record "${_word(review.result)}", checked on ${review.date}? '
        'Record only what the Islamic Reviewer told you.';
    if (hides) {
      return confirmHiding(
        context,
        widget.api,
        copy,
        _all,
        lines: [
          question,
          'This hides it.',
          if (production) 'Then hide it in Firebase too.',
        ],
        yes: 'Record Failed',
      );
    }
    return askToConfirm(
      context,
      where: whereFor(widget.api.settings, copy.id),
      lines: [
        question,
        if (!failed && copy.pdfCount.manual) copy.startPageWarning!,
        if (!failed && copy.state == CopyState.published)
          'It stays published: phones see no change.',
        if (failed && copy.state == CopyState.checked) 'It goes back to draft.',
        if (failed && copy.state == CopyState.hidden)
          'It cannot be published again until a review passes.',
      ],
      yes: 'Record ${_word(review.result)}',
    );
  }

  Future<QuranCopy?> _read() async {
    final all = await readCopies(widget.api);
    if (mounted) setState(() => _all = all);
    return all.where((copy) => copy.id == _copy.id).firstOrNull;
  }

  Future<void> _afterFailure(
    ApiError error,
    QuranCopy shown,
    Review review,
  ) async {
    final status = error.status;
    // A 409 can have several causes. Keep the server's reason and prevent
    // resubmission even if the refresh fails or returns the same stale count.
    if (mounted && status == 409 && review.result == 'passed') {
      setState(() {
        _passRefused = true;
        _result = null;
        _pagesChecked = false;
      });
    }
    if (status == 401 || widget.api.server.state != ServerState.same) {
      return _say(error.message);
    }
    final QuranCopy? after;
    try {
      after = await _read();
    } on ApiError {
      return _say(error.message);
    } on FormatException {
      return _say(error.message);
    }
    if (!mounted) return;
    if (after == null) return _gone(error.message);
    if (sameCopy(shown, after) && shown.pdfCount == after.pdfCount) {
      return _say(error.message);
    }
    // No answer, a server fault or an unreadable success.
    final mayHaveSaved = status == null || status < 300 || status >= 500;
    if (mayHaveSaved &&
        after.review == review &&
        after.revision > shown.revision &&
        after.sameContent(shown.content)) {
      return _done(after);
    }
    _changedMeanwhile(after, error.message);
  }

  void _gone([String message = 'Nothing was recorded.']) {
    if (!mounted) return;
    setState(() => _closed = true);
    _say('This copy is not on the server any more. $message');
  }

  /// Shows the copy as it is now. What was typed stays, but the pages have to
  /// be confirmed again for it.
  void _changedMeanwhile(QuranCopy now, String first) {
    if (!mounted) return;
    setState(() {
      if (!sameCopy(_copy, now)) _passRefused = false;
      _copy = now;
      _pagesChecked = false;
      if (_result == 'passed') _result = null;
      _closed = !now.canReview;
    });
    _say(
      _closed
          ? '$first\nThis copy changed meanwhile and takes no review now.'
          : '$first\nThis copy changed meanwhile. Check that the reviewer\'s '
                'result is for the copy as shown now, then record it again.',
    );
  }

  void _done(QuranCopy copy) {
    if (mounted) setState(() => _recorded = copy);
  }

  @override
  Widget build(BuildContext context) {
    final recorded = _recorded;
    return LeaveGuard(
      busy: _busy,
      dirty:
          recorded == null &&
          (_result != null || _date.text.isNotEmpty || _note.text.isNotEmpty),
      where: whereFor(widget.api.settings, _copy.id),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('IslamMob Admin · Record a review'),
          actions: [SignOutButton(widget.api)],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: recorded == null ? _form() : _recordedView(recorded),
          ),
        ),
      ),
    );
  }

  List<Widget> _form() {
    final theme = Theme.of(context);
    final copy = _copy;
    final url = fileUrl(widget.api.settings, copy.pdfFile);
    return [
      const Text(
        'Record the Islamic Reviewer\'s check of the whole copy: ID, texts, '
        'language, print, riwayah, preview, PDF and start pages.',
      ),
      Wrap(
        spacing: 32,
        runSpacing: 16,
        children: [
          CopyPreview(
            settings: widget.api.settings,
            copy: copy,
            all: _all,
            width: 160,
            height: 220,
          ),
          SizedBox(
            width: 640,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Text(
                  copy.name,
                  style: theme.textTheme.headlineSmall,
                  textDirection: directionFor(copy, copy.name),
                ),
                Text(
                  copy.description.isEmpty
                      ? 'No description'
                      : copy.description,
                  textDirection: directionFor(copy, copy.description),
                ),
                Text(
                  'ID: ${copy.id} · ${languageName(copy.language)} · '
                  '${copy.state.label} · revision ${copy.revision}',
                ),
                Wrap(
                  spacing: 8,
                  children: [const Text('Riwayah:'), riwayahText(copy)],
                ),
                if (copy.riwayah == null)
                  const Text(
                    'Entering a riwayah later removes this review. If you know '
                    'it, enter it first.',
                  ),
                if (url != null && isServed(copy.pdfFile, _all))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => widget.openTab(url),
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Open the PDF'),
                    ),
                  )
                else
                  const Text('The server does not give this PDF.'),
              ],
            ),
          ),
        ],
      ),
      Text(
        'Surah start pages (PDF pages, from 1)',
        style: theme.textTheme.titleMedium,
      ),
      PageListView('Surah', surahKeys, copy.surahPages),
      Text('Juz start pages', style: theme.textTheme.titleMedium),
      PageListView('Juz', juzKeys, copy.juzPages),
      const Divider(),
      if (copy.startPageWarning case final warning?) InfoNote(warning),
      if (_passRefused)
        const InfoNote(
          'The server refused Passed. Reopen the copy and check it again.',
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: SegmentedButton<String>(
          emptySelectionAllowed: true,
          segments: [
            for (final result in ['passed', 'failed'])
              ButtonSegment(
                value: result,
                label: Text(_word(result)),
                enabled: result != 'passed' || _canPass,
              ),
          ],
          selected: {?_result},
          onSelectionChanged: _busy || _closed
              ? null
              : (chosen) => setState(() => _result = chosen.firstOrNull),
        ),
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 300,
            child: TextField(
              key: const Key('date'),
              controller: _date,
              enabled: !_busy,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Day of the check',
                hintText: '2026-12-28',
                helperText: 'Year-month-day',
              ),
            ),
          ),
        ],
      ),
      TextField(
        key: const Key('note'),
        controller: _note,
        enabled: !_busy,
        minLines: 2,
        maxLines: 6,
        textDirection: directionOf(_note.text),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Note (may stay empty)',
          helperText: 'Write no names of people.',
          counterText: '${lengthOf(_note.text)} / $noteLength',
          errorText: noteProblem(_note.text.trim()),
        ),
      ),
      CheckboxListTile(
        key: const Key('pages-checked'),
        value: _pagesChecked,
        onChanged: _busy
            ? null
            : (value) => setState(() {
                _pagesChecked = value ?? false;
                if (!_canPass && _result == 'passed') _result = null;
              }),
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        title: const Text(
          'The surah and juz start pages were checked against the PDF, counting '
          'its pages from 1. No page of the Quran is missing or repeated.',
        ),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(
          key: const Key('record'),
          onPressed: _busy || _closed ? null : _record,
          child: Text(_busy ? 'Recording…' : 'Record the result'),
        ),
      ),
      if (_message case final message?)
        Text(message, style: TextStyle(color: theme.colorScheme.error)),
    ];
  }

  List<Widget> _recordedView(QuranCopy copy) {
    final theme = Theme.of(context);
    final review = copy.review!;
    final failed = review.result == 'failed';
    final production = widget.api.settings.environment == 'production';
    Widget warning(String words) => Container(
      padding: const EdgeInsets.all(12),
      color: theme.colorScheme.errorContainer,
      child: Text(
        words,
        style: TextStyle(color: theme.colorScheme.onErrorContainer),
      ),
    );
    return [
      Text(
        'Recorded for ${copy.id}: ${_word(review.result)} on ${review.date}.',
        style: theme.textTheme.titleLarge,
      ),
      Text('State now: ${copy.state.label}. ${copy.state.meaning}'),
      if (failed &&
          copy.publishedAt != null &&
          copy.state == CopyState.hidden) ...[
        warning(
          '${whereFor(widget.api.settings, copy.id)}: Is the Quran file or a '
          'page number wrong? If yes, this copy must be withdrawn: hiding it '
          'does not remove it from phones that downloaded it.',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: () async {
              final saved = await openAction(
                context,
                widget.api,
                CopyAction.withdraw,
                copy,
                [
                  for (final c in _all)
                    if (c.id == copy.id) copy else c,
                ],
              );
              // Left without saving: the result and its warnings stay.
              if (saved && mounted) Navigator.of(context).pop();
            },
            child: const Text('Yes, withdraw a wrong copy'),
          ),
        ),
      ],
      warning(
        !production
            ? 'Never copy development test copies to Firebase.'
            : failed
            ? 'Now Firebase, by hand: if this copy is in quran_prints, set its '
                  'hidden to true (not as text). Then run ./scripts.sh compare '
                  'in IslamMob-backend on the server computer.'
            // A copy published before, an imported one above all, is in
            // Firebase already. Adding or hiding it there would change what
            // version 2.1.0 shows.
            : copy.publishedAt != null
            ? 'Firebase, for version 2.1.0: if quran_prints already has a '
                  'document with fieldName ${copy.id}, add nothing and change '
                  'nothing in it. Then run ./scripts.sh compare in '
                  'IslamMob-backend on the server computer.'
            : 'Firebase, by hand, for version 2.1.0: only a copy that passed '
                  'goes into quran_prints, with fieldName ${copy.id}, page '
                  'numbers as numbers, and hidden true until your typing is '
                  'checked. One wrong type empties the whole list in 2.1.0. '
                  'Never remove or overwrite what is there. Then run '
                  './scripts.sh compare in IslamMob-backend on the server '
                  'computer.',
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Back to the copy'),
        ),
      ),
    ];
  }
}
