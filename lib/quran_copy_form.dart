/// "Add or edit" of Page 2 in `docs/plan.md`. It saves drafts, and the riwayah
/// of a hidden copy: nothing here reaches a phone.
library;

import 'dart:convert';

import 'package:flutter/material.dart';

import 'api.dart';
import 'quran_copy.dart';
import 'quran_page_check.dart';
import 'quran_parts.dart';
import 'quran_rules.dart';
import 'server_check.dart';
import 'sign_in.dart';
import 'states.dart';
import 'transport.dart';

const _unreadable = 'The panel cannot read the server\'s answer.';

String _written(Map<String, int>? pages) =>
    pages == null ? '' : const JsonEncoder.withIndent('  ').convert(pages);

/// Pops with the id of the copy once the server has it.
class QuranCopyForm extends StatefulWidget {
  const QuranCopyForm({
    super.key,
    required this.api,
    required this.all,
    required this.pickFile,
    required this.openTab,
    this.copy,
  });

  final Api api;

  /// The copies on the server when the page was opened.
  final List<QuranCopy> all;

  /// The copy to change, or null to add one. Of a hidden copy only the riwayah
  /// is changed.
  final QuranCopy? copy;

  final PickFile pickFile;
  final void Function(Uri url) openTab;

  @override
  State<QuranCopyForm> createState() => _QuranCopyFormState();
}

class _QuranCopyFormState extends State<QuranCopyForm> {
  late List<QuranCopy> _all = widget.all;

  /// Set once: the page does not turn into another one while it is open.
  late final bool _onlyRiwayah = widget.copy?.canEditRiwayah ?? false;

  /// What the server held when the fields were last filled from it.
  late QuranCopy? _saved = widget.copy;

  late final _id = TextEditingController(text: _saved?.id);
  late final _name = TextEditingController(text: _saved?.name);
  late final _description = TextEditingController(text: _saved?.description);
  late final _riwayah = TextEditingController(text: _saved?.riwayah);
  late final _position = TextEditingController(
    text: _saved?.position.toString(),
  );
  late final _surahs = TextEditingController(
    text: _written(_saved?.surahPages),
  );
  late final _juz = TextEditingController(text: _written(_saved?.juzPages));
  late String? _language = _saved?.language;
  late String? _previewFile = _saved?.previewFile;
  late String? _pdfFile = _saved?.pdfFile;
  late PdfCount? _pdfCount = _saved?.pdfCount;

  final _uploading = <FileKind, PickedFile>{};

  /// Chosen, but not on the server. Nothing is saved meanwhile, so an older file
  /// is never saved as if it were the new one.
  final _failed = <FileKind, ({PickedFile file, String why, bool again})>{};

  /// The name and size of each file uploaded from this page.
  final _uploaded = <FileKind, String>{};

  bool _tried = false;
  bool _saving = false;
  bool _closed = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void dispose() {
    for (final field in [
      _id,
      _name,
      _description,
      _riwayah,
      _position,
      _surahs,
      _juz,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  bool get _dirty {
    final old = _saved;
    return _id.text != (old?.id ?? '') ||
        _name.text != (old?.name ?? '') ||
        _description.text != (old?.description ?? '') ||
        _riwayah.text != (old?.riwayah ?? '') ||
        _position.text != (old?.position.toString() ?? '') ||
        _surahs.text != _written(old?.surahPages) ||
        _juz.text != _written(old?.juzPages) ||
        _language != old?.language ||
        _previewFile != old?.previewFile ||
        _pdfFile != old?.pdfFile;
  }

  void _say(String message, {bool failed = true}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _messageIsError = failed;
    });
  }

  /// A text as it will be sent: without outer spaces, unless untouched.
  String _text(TextEditingController field, String? old) =>
      field.text == old ? field.text : field.text.trim();

  String? get _idProblem =>
      _saved == null ? newIdProblem(_id.text, _all) : null;
  String? get _nameProblem =>
      textProblem('The name', _text(_name, _saved?.name), nameLength);
  String? get _descriptionProblem => textProblem(
    'The description',
    _text(_description, _saved?.description),
    descriptionLength,
  );
  String? get _riwayahProblem => riwayahProblem(_riwayahSent ?? '');

  /// What is sent: an empty box is null, never "" and never a guess.
  String? get _riwayahSent {
    final text = _text(_riwayah, _saved?.riwayah);
    return text.trim().isEmpty ? null : text;
  }

  String? get _positionProblem => positionFrom(_position.text.trim()) == null
      ? 'A whole number from 1 to 1000, written with 0 to 9.'
      : null;

  /// The names of the fields that are not ready.
  List<String> get _notReady => _onlyRiwayah
      ? [if (_riwayahProblem != null) 'Riwayah']
      : _notReadyWhole;

  List<String> get _notReadyWhole => [
    if (_idProblem != null) 'ID',
    if (_nameProblem != null) 'Name',
    if (_descriptionProblem != null) 'Description',
    if (_language == null) 'Language',
    if (_riwayahProblem != null) 'Riwayah',
    if (_previewFile == null) 'Preview picture',
    if (_pdfFile == null) 'Quran PDF',
    if (readPages(_surahs.text, surahKeys, 'surah').problem != null)
      'Surah pages',
    if (readPages(_juz.text, juzKeys, 'juz').problem != null) 'Juz pages',
    if (_positionProblem != null) 'Position',
  ];

  Future<void> _save() async {
    if (_saving || _closed || _uploading.isNotEmpty) return;
    setState(() {
      _tried = true;
      _message = null;
    });
    if (_failed.isNotEmpty) {
      return _say(
        'A file you chose is not on the server. Try it again or leave it out. '
        'Nothing was sent.',
      );
    }
    final wrong = _notReady;
    if (wrong.isNotEmpty) {
      return _say('Nothing was sent. Check: ${wrong.join(', ')}.');
    }
    final old = _saved;
    final id = old?.id ?? _id.text;
    // The other eight of a hidden copy go back exactly as they are saved.
    final content = _onlyRiwayah
        ? <String, Object?>{...old!.content, 'riwayah': _riwayahSent}
        : <String, Object?>{
            'name': _text(_name, old?.name),
            'description': _text(_description, old?.description),
            'language': _language,
            'riwayah': _riwayahSent,
            'preview_file': _previewFile,
            'pdf_file': _pdfFile,
            'sorah_to_page_numbers': readPages(
              _surahs.text,
              surahKeys,
              '',
            ).pages,
            'juz_to_page_numbers': readPages(_juz.text, juzKeys, '').pages,
            'position': positionFrom(_position.text.trim()),
          };
    if (old != null && old.sameContent(content)) {
      return _say('Nothing changed, so nothing was sent.', failed: false);
    }

    setState(() => _saving = true);
    try {
      final review = old?.review;
      if (old != null &&
          review != null &&
          !old.sameContent({...content, 'position': old.position})) {
        final yes = await askToConfirm(
          context,
          where: whereFor(widget.api.settings, id),
          lines: [
            'This removes the recorded review '
                '(${review.result} on ${review.date}).',
            _onlyRiwayah
                ? 'The copy stays hidden. It needs a new check by the Islamic '
                      'Reviewer before it can be published again.'
                : 'The copy goes back to draft and needs a new check by the '
                      'Islamic Reviewer.',
          ],
          yes: 'Save and remove the review',
        );
        if (!yes || !mounted) return;
      }
      await _send(id, old, content);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _send(
    String id,
    QuranCopy? old,
    Map<String, Object?> content,
  ) async {
    // The server takes no revision here, and a PUT to a used id replaces that
    // copy. So read again just before saving.
    final QuranCopy? before;
    try {
      await widget.api.confirmServer();
      before = await _read(id);
    } on ApiError catch (error) {
      return _say('Nothing was saved. ${error.message}');
    } on FormatException {
      return _say('Nothing was saved. $_unreadable');
    }
    // Leaving the page is not a yes: nothing is sent out of sight.
    if (!mounted) return;
    if (old == null && before != null) {
      // An earlier try can have saved it without the answer arriving.
      if (before.sameContent(content)) return _done(id);
      return _say(
        'A copy with this ID already exists, so nothing was saved. '
        'Choose another ID.',
      );
    }
    if (old != null) {
      if (before == null) return _gone();
      if (before.revision != old.revision ||
          !before.sameContent(old.content)) {
        return _changedMeanwhile(before, 'Nothing was saved.');
      }
    }

    try {
      final answer = await widget.api.change(
        'PUT',
        '/v1/admin/mushafs/${Uri.encodeComponent(id)}',
        body: content,
      );
      QuranCopy.fromJson(answer);
      _done(id);
    } on ApiError catch (error) {
      await _afterFailure(error, id, old, content);
    } on FormatException {
      await _afterFailure(
        const ApiError(
          '$_unreadable It may have saved: reload and check before you try '
          'again.',
          status: 200,
        ),
        id,
        old,
        content,
      );
    }
  }

  /// The copy with [id] as the server has it now, or null.
  Future<QuranCopy?> _read(String id) async {
    final all = await readCopies(widget.api);
    if (mounted) setState(() => _all = all);
    return all.where((copy) => copy.id == id).firstOrNull;
  }

  Future<void> _afterFailure(
    ApiError error,
    String id,
    QuranCopy? old,
    Map<String, Object?> content,
  ) async {
    final status = error.status;
    // Nothing to read with after a 401, and a server that could not be
    // confirmed was sent nothing and must not be read.
    if (status == 401 || widget.api.server.state != ServerState.same) {
      return _say(error.message);
    }
    final QuranCopy? after;
    try {
      after = await _read(id);
    } on ApiError {
      return _say(error.message);
    } on FormatException {
      return _say(error.message);
    }
    if (!mounted) return;
    // No answer, a server fault or an unreadable success.
    final mayHaveSaved = status == null || status < 300 || status >= 500;
    if (after != null && mayHaveSaved && after.sameContent(content)) {
      return _done(id);
    }
    if (old != null) {
      if (after == null) return _gone();
      if (after.revision != old.revision) {
        return _changedMeanwhile(after, error.message);
      }
    }
    _say(error.message);
  }

  void _done(String id) {
    if (mounted) Navigator.of(context).pop(id);
  }

  void _gone() {
    if (!mounted) return;
    setState(() => _closed = true);
    _say('This copy is not on the server any more. Nothing was saved.');
  }

  /// Fields the founder did not touch follow the server, so an old value is not
  /// saved back over a newer one. Typed text stays.
  void _changedMeanwhile(QuranCopy now, String first) {
    if (!mounted) return;
    final old = _saved!;
    void follow(TextEditingController field, String was, String next) {
      if (field.text == was) field.text = next;
    }

    setState(() {
      follow(_name, old.name, now.name);
      follow(_description, old.description, now.description);
      follow(_riwayah, old.riwayah ?? '', now.riwayah ?? '');
      follow(_position, '${old.position}', '${now.position}');
      follow(_surahs, _written(old.surahPages), _written(now.surahPages));
      follow(_juz, _written(old.juzPages), _written(now.juzPages));
      if (_language == old.language) _language = now.language;
      if (_previewFile == old.previewFile) _previewFile = now.previewFile;
      if (_pdfFile == old.pdfFile) {
        _pdfFile = now.pdfFile;
        _pdfCount = now.pdfCount;
        if (old.pdfFile != now.pdfFile) _uploaded.remove(FileKind.pdf);
      }
      _saved = now;
      _closed = _onlyRiwayah ? !now.canEditRiwayah : !now.canEdit;
    });
    _say('$first\n${_nowWords(now)}');
  }

  String _nowWords(QuranCopy now) {
    if (!_closed) {
      return 'This copy changed meanwhile. Check every field, then save again.';
    }
    if (!_onlyRiwayah) {
      return 'This copy was published meanwhile, so it can no longer be '
          'changed.';
    }
    return now.state == CopyState.withdrawn
        ? 'This copy was withdrawn meanwhile, so it can no longer be changed.'
        : 'This copy was published again meanwhile. Hide it before changing '
              'its riwayah.';
  }

  /// Called straight from the click: the browser opens its file window only
  /// then.
  Future<void> _choose(FileKind kind) async {
    final PickedFile? file;
    try {
      file = await widget.pickFile(kind.accept);
    } catch (_) {
      return _say('The file could not be read. Choose it again.');
    }
    if (file == null || !mounted) return;
    await _upload(kind, file);
  }

  Future<void> _upload(FileKind kind, PickedFile file) async {
    final type = kind.contentTypeOf(file.start);
    if (type == null) {
      setState(() {
        _failed[kind] = (
          file: file,
          why: 'It is not ${kind.words}. Nothing was sent.',
          again: false,
        );
      });
      return;
    }
    setState(() {
      _uploading[kind] = file;
      _failed.remove(kind);
      _message = null;
    });
    try {
      final answer = await widget.api.upload('/v1/admin/files', file, type);
      if (answer case {'name': final String name}
          when fileUrl(widget.api.settings, name) != null &&
              name.endsWith('.pdf') == (kind == FileKind.pdf)) {
        if (!mounted) return;
        setState(() {
          if (kind == FileKind.pdf) {
            _pdfFile = name;
            _pdfCount = readPdfCount(answer);
          } else {
            _previewFile = name;
          }
          _uploaded[kind] = '${file.name} · ${fileSize(file.size)}';
        });
      } else {
        throw const ApiError('$_unreadable Try the upload again.');
      }
    } on ApiError catch (error) {
      if (!mounted) return;
      setState(() {
        _failed[kind] = (file: file, why: error.message, again: true);
      });
    } finally {
      if (mounted) setState(() => _uploading.remove(kind));
    }
  }

  @override
  Widget build(BuildContext context) {
    final old = _saved;
    final theme = Theme.of(context);
    return LeaveGuard(
      busy: _saving,
      dirty: _dirty || _failed.isNotEmpty || _uploading.isNotEmpty,
      where: whereFor(widget.api.settings, old?.id ?? 'new copy'),
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _onlyRiwayah
                ? 'IslamMob Admin · Edit the riwayah'
                : 'IslamMob Admin · ${old == null ? 'Add' : 'Edit'} a Quran copy',
          ),
          actions: [SignOutButton(widget.api)],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 20,
                children: _onlyRiwayah
                    ? _riwayahFields(theme, old!)
                    : _fields(theme, old),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The language's direction, or null until it is chosen.
  TextDirection? get _direction => switch (_language) {
    'ar' => TextDirection.rtl,
    'en' => TextDirection.ltr,
    _ => null,
  };

  Widget _riwayahField() => _field(
    'riwayah',
    _riwayah,
    'Riwayah (may stay empty)',
    problem: _riwayahProblem,
    helper:
        'Such as Hafs from Asim, written in the copy\'s language. Leave it '
        'empty if you are not sure.',
    counter: '${lengthOf(_riwayah.text)} / $riwayahLength',
    direction: _direction ?? directionOf(_riwayah.text),
  );

  /// A hidden copy: which one it is, and the one field that can still change.
  List<Widget> _riwayahFields(ThemeData theme, QuranCopy old) => [
    const Text(
      'This copy is hidden. Only its riwayah can change here. After saving, '
      'record the Islamic Reviewer\'s check again, then publish.',
    ),
    Text('ID: ${old.id} · ${languageName(old.language)}'),
    if (old.startPageWarning case final warning?) InfoNote(warning),
    Text(
      old.name,
      style: theme.textTheme.titleMedium,
      textDirection: directionFor(old, old.name),
    ),
    _riwayahField(),
    ..._ending(theme, 'Save'),
  ];

  /// The save button, and how the save ended.
  List<Widget> _ending(ThemeData theme, String save) => [
    Align(
      alignment: Alignment.centerLeft,
      child: FilledButton(
        key: const Key('save'),
        onPressed: _saving || _closed || _uploading.isNotEmpty ? null : _save,
        child: Text(_saving ? 'Saving…' : save),
      ),
    ),
    if (_message case final message?)
      Text(
        message,
        style: TextStyle(
          color: _messageIsError ? theme.colorScheme.error : null,
        ),
      ),
  ];

  List<Widget> _fields(ThemeData theme, QuranCopy? old) {
    final direction = _direction;
    final surahs = readPages(_surahs.text, surahKeys, 'surah');
    final juz = readPages(_juz.text, juzKeys, 'juz');
    final count = _pdfCount;
    return [
      Text(
        old == null
            ? 'Saved as a draft: no phone sees it. It can be published only '
                  'after the Islamic Reviewer\'s check is recorded.'
            : old.review == null
            ? 'A draft: no phone sees it.'
            : 'Changing anything but the position removes the recorded review.',
      ),
      if (old == null)
        _field(
          'id',
          _id,
          'ID',
          problem: _idProblem,
          helper:
              '3 to 40 of a-z, 0-9, _ and -. Phones use it as the file name. '
              'It cannot be changed later.',
        )
      else
        Text('ID: ${old.id}'),
      _field(
        'name',
        _name,
        'Name',
        problem: _nameProblem,
        counter: '${lengthOf(_name.text)} / $nameLength',
        direction: direction ?? directionOf(_name.text),
      ),
      _field(
        'description',
        _description,
        'Description',
        problem: _descriptionProblem,
        counter: '${lengthOf(_description.text)} / $descriptionLength',
        direction: direction ?? directionOf(_description.text),
        lines: 3,
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Language', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            emptySelectionAllowed: true,
            segments: [
              for (final code in ['ar', 'en'])
                ButtonSegment(value: code, label: Text(languageName(code))),
            ],
            selected: {?_language},
            onSelectionChanged: _saving
                ? null
                : (chosen) => setState(() => _language = chosen.firstOrNull),
          ),
          if (_tried && _language == null) _red('Choose the language.'),
        ],
      ),
      _riwayahField(),
      _file(theme, FileKind.preview, _previewFile),
      _file(theme, FileKind.pdf, _pdfFile),
      if (count != null && !_uploading.containsKey(FileKind.pdf))
        if (pageWarning(count, surahs.pages, juz.pages) case final warning?)
          InfoNote(warning),
      const Text(
        'Start pages: paste one list for the surahs and one for the juz. Pages '
        'are those of the PDF, counted from 1.',
      ),
      _pageField(
        'surahs',
        _surahs,
        surahKeys,
        surahs,
        'Surah pages: {"quranSorahName1": 1, … "quranSorahName114": …}',
      ),
      _pageField('juz', _juz, juzKeys, juz, 'Juz pages: {"1": 1, … "30": …}'),
      _field(
        'position',
        _position,
        'Position',
        problem: _positionProblem,
        helper: '1 to 1000. A lower number is shown first.',
      ),
      ..._ending(theme, old == null ? 'Save as draft' : 'Save'),
    ];
  }

  Widget _red(String words) => Text(
    words,
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  );

  /// A problem shows once something is typed, or after a try to save.
  Widget _field(
    String key,
    TextEditingController controller,
    String label, {
    required String? problem,
    String? helper,
    String? counter,
    TextDirection? direction,
    int lines = 1,
  }) {
    return TextField(
      key: Key(key),
      controller: controller,
      enabled: !_saving,
      minLines: lines,
      maxLines: lines == 1 ? 1 : lines * 2,
      textDirection: direction,
      autocorrect: false,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 3,
        counterText: counter,
        errorText: _tried || controller.text.isNotEmpty ? problem : null,
        errorMaxLines: 5,
      ),
    );
  }

  Widget _pageField(
    String key,
    TextEditingController controller,
    List<String> keys,
    PageList read,
    String label,
  ) {
    final pages = read.pages;
    return _field(
      key,
      controller,
      label,
      problem: read.problem,
      helper: pages == null
          ? null
          : 'All ${keys.length} are there: the first starts on page '
                '${pages[keys.first]}, the last on page ${pages[keys.last]}.',
      direction: TextDirection.ltr,
      lines: 4,
    );
  }

  Widget _file(ThemeData theme, FileKind kind, String? file) {
    final uploading = _uploading[kind];
    final failed = _failed[kind];
    final url = file == null ? null : fileUrl(widget.api.settings, file);
    return Column(
      key: Key(kind.name),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(kind.label, style: theme.textTheme.titleMedium),
        if (file == null)
          const Text('No file yet.')
        else ...[
          Text(
            _uploaded[kind] == null
                ? 'The saved file.'
                : 'Uploaded: ${_uploaded[kind]}',
          ),
          if (url == null || !isServed(file, _all))
            const Text(
              'The server does not give this file: only withdrawn copies use '
              'it. Use it only if the file itself is correct.',
            )
          else if (kind == FileKind.pdf)
            OutlinedButton.icon(
              onPressed: () => widget.openTab(url),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open the PDF'),
            )
          else
            SizedBox(
              width: 140,
              height: 190,
              child: Image.network(
                url.toString(),
                fit: BoxFit.contain,
                semanticLabel: 'The preview picture',
                errorBuilder: (_, _, _) => const Text('Cannot load'),
              ),
            ),
        ],
        if (uploading != null) ...[
          const SizedBox(width: 300, child: LinearProgressIndicator()),
          Text(
            'Uploading ${uploading.name} (${fileSize(uploading.size)})… '
            'Stay on this page.',
          ),
        ] else
          FilledButton.tonalIcon(
            key: Key('choose-${kind.name}'),
            onPressed: _saving || _closed ? null : () => _choose(kind),
            icon: const Icon(Icons.upload_file),
            label: Text(file == null ? 'Choose a file' : 'Choose another file'),
          ),
        if (failed != null) ...[
          _red('${failed.file.name} was not uploaded. ${failed.why}'),
          Wrap(
            spacing: 8,
            children: [
              if (failed.again)
                TextButton(
                  onPressed: () => _upload(kind, failed.file),
                  child: const Text('Try the upload again'),
                ),
              TextButton(
                onPressed: () => setState(() => _failed.remove(kind)),
                child: const Text('Leave it out'),
              ),
            ],
          ),
        ] else if (_tried && file == null && uploading == null)
          _red('Upload ${kind.words}.'),
      ],
    );
  }
}
