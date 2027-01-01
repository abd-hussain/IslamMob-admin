import 'package:flutter/material.dart';

import 'api.dart';
import 'quran_copy.dart';
import 'quran_parts.dart';
import 'quran_rules.dart';
import 'server_check.dart';
import 'sign_in.dart';

enum CopyAction {
  publish('Publish'),
  republish('Republish'),
  hide('Hide'),
  move('Move'),
  delete('Delete'),
  withdraw('Withdraw a wrong copy'),
  replace('Update replacement');

  const CopyAction(this.label);
  final String label;

  bool get publishes => this == publish || this == republish;
  bool get withdrawal => this == withdraw || this == replace;
}

enum _Choice { ready, coming, gone }

/// Only a copy that apps are shown now can be the last one they are shown.
bool _lastShown(QuranCopy copy, List<QuranCopy> all) =>
    copy.state == CopyState.published &&
    all.where((c) => c.state == CopyState.published).length == 1;

/// True if the page saved something before it was closed. False also when an
/// answer was unclear and could not be checked.
Future<bool> openAction(
  BuildContext context,
  Api api,
  CopyAction action,
  QuranCopy copy,
  List<QuranCopy> all, {
  String? hiding,
}) async {
  var saved = false;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          _ActionPage(api, action, copy, all, hiding, () => saved = true),
    ),
  );
  return saved;
}

/// A failed first review of an import has the same effect as Hide. Opening
/// a replacement cancels this confirmation. Ask again with a fresh list.
Future<bool> confirmHiding(
  BuildContext context,
  Api api,
  QuranCopy copy,
  List<QuranCopy> all, {
  required List<String> lines,
  required String yes,
}) async {
  final left = withdrawnLeadingTo(copy, all);
  QuranCopy? update;
  final confirmed = await askToConfirm(
    context,
    where: whereFor(api.settings, copy.id),
    lines: [
      ...lines,
      if (_lastShown(copy, all)) 'Apps show no Quran copies.',
      if (left.isNotEmpty) ...[
        'Phones will have no correction to download and will say the fix is coming.',
        'Affected copies: ${left.join(', ')}. You can choose another correction '
            'or mark each copy gone first.',
      ],
    ],
    extra: (dialog) => [
      for (final id in left)
        OutlinedButton(
          onPressed: () {
            update = all.firstWhere((c) => c.id == id);
            Navigator.of(dialog).pop(false);
          },
          child: Text('Update replacement for $id'),
        ),
    ],
    yes: yes,
  );
  if (update != null && context.mounted) {
    await openAction(
      context,
      api,
      CopyAction.replace,
      update!,
      all,
      hiding: copy.id,
    );
  }
  return confirmed;
}

class _ActionPage extends StatefulWidget {
  const _ActionPage(
    this.api,
    this.action,
    this.copy,
    this.all,
    this.hiding,
    this.onSaved,
  );

  final Api api;
  final CopyAction action;
  final QuranCopy copy;
  final List<QuranCopy> all;
  final String? hiding;
  final VoidCallback onSaved;

  @override
  State<_ActionPage> createState() => _ActionPageState();
}

class _ActionPageState extends State<_ActionPage> {
  Api get api => widget.api;
  CopyAction get action => widget.action;
  late QuranCopy _copy = widget.copy;
  late List<QuranCopy> _all = widget.all;
  String get _where => whereFor(api.settings, _copy.id);
  bool get _quick => !action.withdrawal && action != CopyAction.move;

  final _position = TextEditingController();
  _Choice? _choice;
  String? _target;
  // Selecting another copy never sends a request for it. Each gets its own
  // replacement choice, displayed revision and irreversible confirmation.
  final _decisions = <String, bool>{};
  // Every copy withdrawn on this page. Each needs its Firebase step, so all
  // stay named while the next one is open.
  final _withdrawn = <String>[];
  bool _busy = false;
  bool _closed = false;
  bool _done = false;
  // A request went out, and the panel could not find out whether it was saved.
  bool _unknown = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    if (_quick) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _submit();
      });
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  Iterable<QuranCopy> get _shared =>
      _all.where((c) => c.id != _copy.id && c.sha256 == _copy.sha256);

  Iterable<QuranCopy> get _peers => _shared.where(
    (c) => c.state == CopyState.published || c.state == CopyState.hidden,
  );

  /// Copies with the same PDF that the founder said to withdraw too, and has
  /// not withdrawn yet. Only once the first one was saved, or when this page
  /// can go no further.
  List<String> get _leftToWithdraw => [
    if (_done || _closed || _copy.id != widget.copy.id)
      for (final c in _all)
        if (_decisions[c.id] == true &&
            !(_unknown && c.id == _copy.id) &&
            (c.state == CopyState.published || c.state == CopyState.hidden))
          c.id,
  ];

  /// Said before the page is left, when more is lost than typed input.
  String? get _leaveWarning {
    final left = _leftToWithdraw;
    final unsure = _unknown && action == CopyAction.withdraw;
    if (left.isEmpty && !unsure) return null;
    return [
      if (left.isNotEmpty)
        'Not withdrawn yet: ${left.join(', ')}. Phones keep it.',
      if (unsure) 'Check ${_copy.id}: it may not be withdrawn.',
      'Leave anyway?',
    ].join(' ');
  }

  Iterable<QuranCopy> get _targets => _all.where(
    (c) =>
        c.state == CopyState.published &&
        c.review?.result == 'passed' &&
        c.id != _copy.id &&
        c.id != widget.hiding &&
        _decisions[c.id] != true,
  );

  bool get _confirmPdf =>
      action.publishes && _shared.any((c) => c.state == CopyState.withdrawn);

  String? _problem() {
    if (action == CopyAction.move) {
      final value = positionFrom(_position.text.trim());
      if (value == null) return 'Enter a whole number from 1 to 1000.';
      if (value == _copy.position) return 'Choose a different position.';
    }
    if (!action.withdrawal) return null;
    if (action == CopyAction.withdraw &&
        _peers.any((c) => !_decisions.containsKey(c.id))) {
      return 'Answer for each copy with the same PDF.';
    }
    if (_choice == null) return 'Choose what phones should be told.';
    if (_choice == _Choice.ready && !_targets.any((c) => c.id == _target)) {
      return 'Choose a published correction with a passed review.';
    }
    return null;
  }

  Future<bool> _confirm() async {
    if (_confirmPdf) {
      final correct = await askToConfirm(
        context,
        where: _where,
        lines: const [
          'This PDF belongs to a withdrawn copy. Is the file itself correct?',
        ],
        yes: 'Yes, the file is correct',
        no: 'No, cancel',
      );
      if (!correct || !mounted) return false;
    }
    if (action == CopyAction.hide) {
      return confirmHiding(
        context,
        api,
        _copy,
        _all,
        lines: const ['Downloads stay on phones.'],
        yes: 'Hide',
      );
    }
    final earlier = withdrawnLeadingTo(_copy, _all);
    return askToConfirm(
      context,
      where: _where,
      lines: [
        if (action.publishes)
          "Apps reading this server show it to everyone. File, pages and texts can never change; it can't be deleted.",
        if (action.publishes) ?_copy.startPageWarning,
        if (action == CopyAction.delete)
          'Removed for good; uploaded files stay.',
        if (action == CopyAction.move) ...[
          if (_copy.state == CopyState.published) "Everyone's order changes.",
          // In words: the panel's letters have no arrow.
          'Position: from ${_copy.position} to ${_position.text.trim()}.',
        ],
        if (action.withdrawal) ...[
          if (action == CopyAction.withdraw)
            'Phones will delete this Quran copy. This cannot be undone.'
          else
            'This changes only the replacement. The withdrawal is permanent.',
          if (action == CopyAction.withdraw && _lastShown(_copy, _all))
            'Apps show no Quran copies.',
          switch (_choice!) {
            _Choice.ready => 'Phones will be offered $_target.',
            _Choice.coming => 'Phones will say the fix is coming.',
            _Choice.gone =>
              'Phones will say this copy is gone. No replacement.',
          },
          if (earlier.isNotEmpty)
            'This also applies to: ${earlier.join(', ')}.',
          'Version 2.1.0 keeps downloads.',
        ],
      ],
      yes: action == CopyAction.withdraw
          ? 'Withdraw ${_copy.id}'
          : action.label,
    );
  }

  Future<List<QuranCopy>> _read() async {
    await api.confirmServer();
    return readCopies(api);
  }

  /// Never reuse consent after the list behind a warning changed. In
  /// particular, PUT, hide and delete have no revision in their request.
  bool _refresh(List<QuranCopy> fresh) {
    final byId = {for (final c in fresh) c.id: c};
    final current = byId[_copy.id];
    final same =
        _all.length == fresh.length &&
        _all.every((c) => sameCopy(c, byId[c.id]));
    _all = fresh;
    if (!sameCopy(_copy, current)) {
      _closed = true;
      _message =
          'This copy changed or was removed. Go back and check it again.';
      return false;
    }
    // The page count can differ at the same revision. Warnings use the new one.
    _copy = current!;
    if (!same) {
      // A "yes" is kept, so that leaving still names a copy left to withdraw.
      _decisions.removeWhere((_, yes) => !yes);
      _target = null;
      _message = 'The list changed. Check it again before continuing.';
    }
    return same;
  }

  Future<void> _submit() async {
    if (_busy || _closed || _done) return;
    setState(() => _message = _problem());
    if (_message != null) return;
    setState(() => _busy = true);
    try {
      final fresh = await _read();
      if (!mounted) return;
      if (!_refresh(fresh) && (_closed || !_quick)) return;
      final shownCount = _copy.pdfCount;
      if (!await _confirm()) {
        if (mounted && _quick) Navigator.of(context).pop();
        return;
      }
      if (!mounted) return;
      final checked = await _read();
      if (!mounted || !_refresh(checked)) return;
      if (action.publishes && _copy.pdfCount != shownCount) {
        _message = 'The PDF page count changed. Check it before publishing.';
        return;
      }
      await _send();
    } on ApiError catch (error) {
      _message = error.message;
    } on FormatException {
      _message = 'The panel cannot read the list. Reload and check it.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Object?> _request() {
    final path = '/v1/admin/mushafs/${Uri.encodeComponent(_copy.id)}';
    return switch (action) {
      CopyAction.delete => api.change('DELETE', path),
      CopyAction.hide => api.change('POST', '$path/hide'),
      CopyAction.publish || CopyAction.republish => api.change(
        'POST',
        '$path/publish',
        body: {
          'revision': _copy.revision,
          if (_confirmPdf) 'confirm_pdf_sha256': _copy.sha256,
        },
      ),
      CopyAction.move => api.change(
        'PUT',
        path,
        body: {
          ..._copy.content,
          'position': positionFrom(_position.text.trim()),
        },
      ),
      CopyAction.withdraw || CopyAction.replace => api.change(
        'POST',
        '$path/withdraw',
        body: {
          'revision': _copy.revision,
          'confirm_id': _copy.id,
          'replaced_by': _target,
          'replacement_coming': _choice != _Choice.gone,
        },
      ),
    };
  }

  bool _matches(QuranCopy? after) {
    if (action == CopyAction.delete) return after == null;
    if (after == null || after.id != _copy.id) return false;
    if (action == CopyAction.move) {
      return after.state == _copy.state &&
          after.sameContent({
            ..._copy.content,
            'position': positionFrom(_position.text.trim()),
          });
    }
    if (!after.sameContent(_copy.content)) return false;
    if (action.publishes) return after.state == CopyState.published;
    if (action == CopyAction.hide) return after.state == CopyState.hidden;
    return after.state == CopyState.withdrawn &&
        after.replacedBy == _target &&
        after.replacementComing == (_choice != _Choice.gone);
  }

  void _saved(QuranCopy? after) {
    _all = [
      for (final c in _all)
        if (c.id != _copy.id) c else if (after != null) after,
    ];
    _message = null;
    _done = true;
    if (action == CopyAction.withdraw) _withdrawn.add(_copy.id);
    widget.onSaved();
  }

  Future<void> _send() async {
    const unknown = ApiError(
      'The answer was unclear. It may have saved. Reload and check.',
      status: 200,
    );
    try {
      final answer = await _request();
      final after = answer == null ? null : QuranCopy.fromJson(answer);
      if (!_matches(after)) throw unknown;
      _saved(after);
    } on FormatException {
      await _recover(unknown);
    } on ApiError catch (error) {
      await _recover(error);
    }
  }

  Future<void> _recover(ApiError error) async {
    _message = error.message;
    final status = error.status;
    if (status == 401 || api.server.state != ServerState.same) return;
    final uncertain = status == null || status < 300 || status >= 500;
    if (!uncertain && status != 409 && status != 404) return;
    final List<QuranCopy> fresh;
    try {
      fresh = await _read();
    } on ApiError {
      _closed = true;
      _unknown = uncertain;
      return;
    } on FormatException {
      _closed = true;
      _unknown = uncertain;
      return;
    }
    final after = fresh.where((c) => c.id == _copy.id).firstOrNull;
    if (uncertain && _matches(after)) {
      _all = fresh;
      return _saved(after);
    }
    if (!_refresh(fresh)) _message = '${error.message}\n$_message';
  }

  @override
  Widget build(BuildContext context) {
    final production = api.settings.environment == 'production';
    final warning = _leaveWarning;
    final typed =
        !_done &&
        (_position.text.isNotEmpty || _choice != null || _decisions.isNotEmpty);
    return LeaveGuard(
      busy: _busy,
      dirty: typed || warning != null,
      warning: warning,
      where: _where,
      child: Scaffold(
        appBar: AppBar(
          title: Text('IslamMob Admin · ${action.label}'),
          actions: [SignOutButton(api)],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              Text(
                'Copy: ${_copy.id}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(_copy.name, textDirection: directionFor(_copy, _copy.name)),
              if (_done)
                ..._receipt()
              else ...[
                Text('${_copy.state.label} · revision ${_copy.revision}'),
                if (production && _withdrawn.isNotEmpty)
                  Text(
                    'Already withdrawn: ${_withdrawn.join(', ')}.\n\n'
                    '${_firebase(action, _withdrawn)}',
                  ),
                if (action == CopyAction.move)
                  SizedBox(
                    width: 350,
                    child: TextField(
                      controller: _position,
                      key: const Key('position'),
                      enabled: !_busy && !_closed,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'New position (1–1000)',
                        helperText:
                            'Now ${_copy.position}. Lower is first. Ties follow ID.',
                      ),
                    ),
                  ),
                if (action.withdrawal && !_closed) ..._options(),
                if (_message case final message?)
                  Text(
                    message,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (_unknown && production)
                  Text(
                    'Go back and check the copy. Only if it was saved:\n\n'
                    '${_firebase(action, [_copy.id])}',
                  ),
                if (_busy)
                  const Text('Checking with the server…')
                else if (!_closed)
                  FilledButton(
                    key: const Key('continue-action'),
                    onPressed: _submit,
                    child: Text(_quick ? 'Try again' : 'Continue'),
                  ),
              ],
              if (!_busy)
                TextButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('Back'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _options() {
    final earlier = withdrawnLeadingTo(_copy, _all);
    return [
      if (action == CopyAction.withdraw && _shared.isNotEmpty) ...[
        const Text(
          'Same PDF. If the file itself is wrong, withdraw every affected copy. '
          'A page number correction can reuse a correct file. Each withdrawal '
          'needs its own confirmation.',
        ),
        for (final c in _shared)
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${c.id} · ${c.name} (${c.state.label})'),
              if (_peers.contains(c)) ...[
                const Text('Withdraw this copy too?'),
                for (final value in [true, false])
                  ChoiceChip(
                    key: Key('peer-${c.id}-$value'),
                    label: Text(value ? 'Yes, separately' : 'No'),
                    selected: _decisions[c.id] == value,
                    onSelected: _busy
                        ? null
                        : (_) => setState(() {
                            _decisions[c.id] = value;
                            if (value && _target == c.id) _target = null;
                          }),
                  ),
              ],
            ],
          ),
      ],
      if (earlier.isNotEmpty)
        Text(
          'Choosing No replacement also leaves these copies without a '
          'correction: ${earlier.join(', ')}.',
        ),
      if (action == CopyAction.replace)
        Text(
          'Current choice: ${_copy.replacedBy ?? (_copy.replacementComing == true ? 'Fix coming' : 'No replacement')}',
        ),
      const Text('What should phones be told?'),
      Wrap(
        spacing: 12,
        children: [
          for (final choice in _Choice.values)
            ChoiceChip(
              label: Text(switch (choice) {
                _Choice.ready => 'Correction ready',
                _Choice.coming => 'Fix coming',
                _Choice.gone => 'No replacement',
              }),
              selected: _choice == choice,
              onSelected: _busy || choice == _Choice.ready && _targets.isEmpty
                  ? null
                  : (_) => setState(() {
                      _choice = choice;
                      _target = null;
                    }),
            ),
        ],
      ),
      if (_targets.isEmpty)
        const Text('No other published copy with a passed review is available.')
      else if (_choice == _Choice.ready)
        Wrap(
          spacing: 12,
          children: [
            for (final c in _targets)
              ChoiceChip(
                label: Text('${c.id} · ${c.name}'),
                selected: _target == c.id,
                onSelected: _busy
                    ? null
                    : (_) => setState(() => _target = c.id),
              ),
          ],
        ),
    ];
  }

  List<Widget> _receipt() => [
    Text(switch (action) {
      CopyAction.publish || CopyAction.republish => 'Published.',
      CopyAction.hide => 'Hidden. Downloads stay on phones.',
      CopyAction.move => 'Moved to position ${_position.text.trim()}.',
      CopyAction.delete => 'Deleted. Uploaded files stay.',
      CopyAction.withdraw => 'Withdrawn. Version 2.1.0 keeps downloads.',
      CopyAction.replace => 'Replacement updated.',
    }, style: Theme.of(context).textTheme.titleMedium),
    if (api.settings.environment == 'production')
      Text(
        _firebase(
          action,
          action == CopyAction.withdraw ? _withdrawn : [_copy.id],
        ),
      )
    else
      const Text('Never copy development test copies to Firebase.'),
    for (final c in _peers.where((c) => _decisions[c.id] == true))
      OutlinedButton(
        onPressed: () => setState(() {
          _copy = c;
          _choice = null;
          _target = null;
          _done = false;
        }),
        child: Text('Still to withdraw: ${c.id}'),
      ),
  ];
}

/// [ids] holds more than one only after several withdrawals.
String _firebase(CopyAction action, List<String> ids) {
  final id = ids.join(', ');
  final hide = ids.length == 1
      ? 'If quran_prints has fieldName $id, set hidden to true.'
      : 'For each of these that quran_prints has as a fieldName, set hidden '
            'to true: $id.';
  final step = switch (action) {
    CopyAction.publish || CopyAction.republish =>
      'Check quran_prints for fieldName $id. If it exists, verify it and set '
          'hidden to false without adding another document. Only if missing, add '
          'the reviewed copy with fieldName $id (field names: section 2 of '
          'docs/api.md), page numbers as numbers and hidden true until checked. Then set hidden to false. One wrong type empties '
          'the whole list in 2.1.0.',
    CopyAction.hide =>
      'If you hid it only to change its riwayah, leave Firebase as it is: '
          'Firebase holds no riwayah. Otherwise: $hide Version 2.1.0 keeps '
          'downloads.',
    CopyAction.withdraw || CopyAction.replace =>
      '$hide Version 2.1.0 keeps downloads.',
    CopyAction.move => 'Leave the order alone. Firebase has no position field.',
    CopyAction.delete => 'Leave Firebase documents and files in place.',
  };
  return [
    'Firebase by hand for version 2.1.0. $step',
    if (action == CopyAction.withdraw)
      'Ask those readers to update. Test delivery before sending a notification '
          'naming the wrong copy.',
    if (action != CopyAction.move && action != CopyAction.delete)
      'Never put quotes around true or false.',
    'Never remove, rename, move or overwrite files or documents. Corrections '
        'need new IDs.',
    'Run ./scripts.sh compare in IslamMob-backend on the server computer.',
  ].join('\n\n');
}
