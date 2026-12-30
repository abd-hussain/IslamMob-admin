/// Page 1 of `docs/plan.md`: the versions that suggest or force an update.
library;

import 'package:flutter/material.dart';

import 'api.dart';
import 'server_check.dart';
import 'states.dart';

const _path = '/v1/admin/app-settings';
const _platforms = {'ios': 'iOS', 'android': 'Android'};

/// What the server holds for one platform. Null stands for "not filled in".
typedef SavedVersions = ({
  String latest,
  String minimum,
  bool correctsPrayerTimes,
  String updatedAt,
});

/// Three single digits, because version 2.1.0 compares versions without the
/// dots. So they also sort as text.
final _version = RegExp(r'^[0-9]\.[0-9]\.[0-9]$');

/// Why the server would refuse these versions, or null when it would not.
String? versionsProblem(String latest, String minimum) {
  if (latest.isEmpty || minimum.isEmpty) return 'Fill in both versions.';
  for (final (name, value) in [('Latest', latest), ('Minimum', minimum)]) {
    if (!_version.hasMatch(value)) {
      return '$name must be three single digits, such as 3.0.0. '
          'After 2.9.9 comes 3.0.0.';
    }
  }
  if (minimum.compareTo(latest) > 0) {
    return 'The minimum cannot be above the latest version.';
  }
  return null;
}

SavedVersions? _saved(Object? json) => switch (json) {
  null => null,
  {
    'latest_version': final String latest,
    'min_supported_version': final String minimum,
    'updated_at': final String updatedAt,
  } =>
    (
      latest: latest,
      minimum: minimum,
      correctsPrayerTimes: switch (json) {
        {'corrects_prayer_times': final bool value} => value,
        {'corrects_prayer_times': _} => throw const FormatException(
          'Invalid prayer times setting',
        ),
        _ => false, // Older servers omit the field.
      },
      updatedAt: updatedAt,
    ),
  _ => throw const FormatException('Not app settings'),
};

Future<Map<String, SavedVersions?>> _read(Api api) async {
  final answer = await api.get(_path);
  // Both keys must be there: a missing one is not "Not filled in yet".
  if (answer case {'ios': final Object? ios, 'android': final Object? android}) {
    return {'ios': _saved(ios), 'android': _saved(android)};
  }
  throw const FormatException('Not app settings');
}

class AppSettingsPage extends StatelessWidget {
  const AppSettingsPage(this.api, {super.key});

  final Api api;

  @override
  Widget build(BuildContext context) {
    final production = api.settings.environment == 'production';
    return LoadView<Map<String, SavedVersions?>>(
      load: () => _read(api),
      builder: (context, saved, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // As wide as the two cards under it.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 864),
              child: InfoNote(
                'Version 2.1.0 of the app reads Firebase, not this server: '
                'saving here does not reach it.'
                '${production ? '' : ' Never copy development values to Firebase.'}',
              ),
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 24,
              runSpacing: 24,
              children: [
                for (final platform in _platforms.keys)
                  _PlatformCard(
                    key: ValueKey(platform),
                    api: api,
                    platform: platform,
                    loaded: saved[platform],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PlatformCard extends StatefulWidget {
  const _PlatformCard({
    super.key,
    required this.api,
    required this.platform,
    required this.loaded,
  });

  final Api api;
  final String platform;
  final SavedVersions? loaded;

  @override
  State<_PlatformCard> createState() => _PlatformCardState();
}

class _PlatformCardState extends State<_PlatformCard> {
  late SavedVersions? _now = widget.loaded;
  late final _latest = TextEditingController(text: _now?.latest);
  late final _minimum = TextEditingController(text: _now?.minimum);
  late bool _correctsPrayerTimes = _now?.correctsPrayerTimes ?? false;
  bool _busy = false;
  String? _message;
  bool _failed = false;

  /// What to set in Firebase by hand, after a change to production.
  String? _reminder;

  String get _platformName => _platforms[widget.platform]!;

  @override
  void dispose() {
    _latest.dispose();
    _minimum.dispose();
    super.dispose();
  }

  /// Shows what the server holds now. A field the founder has not edited
  /// follows it, so an old value is not saved back over a newer one. Typed
  /// text stays. A reminder about other versions is out of date and goes.
  void _show(SavedVersions? now) {
    if (now?.latest != _now?.latest || now?.minimum != _now?.minimum) {
      _reminder = null;
    }
    if (_latest.text == (_now?.latest ?? '')) _latest.text = now?.latest ?? '';
    if (_minimum.text == (_now?.minimum ?? '')) {
      _minimum.text = now?.minimum ?? '';
    }
    if (_correctsPrayerTimes == (_now?.correctsPrayerTimes ?? false)) {
      _correctsPrayerTimes = now?.correctsPrayerTimes ?? false;
    }
    _now = now;
  }

  void _say(String message, {bool failed = true}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _failed = failed;
    });
  }

  Future<void> _reload() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final all = await _read(widget.api);
      if (mounted) setState(() => _show(all[widget.platform]));
    } on ApiError catch (error) {
      _say(error.message);
    } on FormatException {
      _say('The panel cannot read the server\'s answer.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final latest = _latest.text.trim();
    final minimum = _minimum.text.trim();
    final shown = _now;
    final problem = versionsProblem(latest, minimum);
    if (problem != null) return _say(problem);
    if (shown?.latest == latest &&
        shown?.minimum == minimum &&
        shown?.correctsPrayerTimes == _correctsPrayerTimes) {
      return _say('Nothing changed, so nothing was sent.', failed: false);
    }
    // The same rule as the server's: the first minimum, or a higher one.
    final forced = shown == null || minimum.compareTo(shown.minimum) > 0;

    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => _Confirmation(
          where:
              '${widget.api.settings.environment.toUpperCase()} · '
              '$_platformName',
          shown: shown,
          latest: latest,
          minimum: minimum,
          correctsPrayerTimes: _correctsPrayerTimes,
          forced: forced,
        ),
      );
      if (confirmed == true && mounted) {
        await _send(shown, latest, minimum, forced);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send(
    SavedVersions? shown,
    String latest,
    String minimum,
    bool forced,
  ) async {
    // The server takes no revision here, so read again just before saving.
    final SavedVersions? before;
    try {
      await widget.api.confirmServer();
      before = (await _read(widget.api))[widget.platform];
    } on ApiError catch (error) {
      return _say('Nothing was saved. ${error.message}');
    } on FormatException {
      return _say(
        'Nothing was saved. The panel cannot read the server\'s answer.',
      );
    }
    // Leaving the page is not a yes: nothing is sent out of sight.
    if (!mounted) return;
    if (before != shown) {
      setState(() => _show(before));
      return _say(
        'These settings changed meanwhile, so nothing was saved. '
        'Check "Saved now", then save again.',
      );
    }

    try {
      final answer = await widget.api.change(
        'PUT',
        '$_path/${widget.platform}',
        body: {
          'latest_version': latest,
          'min_supported_version': minimum,
          'corrects_prayer_times': _correctsPrayerTimes,
          if (forced) 'confirm_min_supported_version': minimum,
        },
      );
      final saved = _saved(answer);
      if (saved == null || saved.correctsPrayerTimes != _correctsPrayerTimes) {
        throw const FormatException('Unconfirmed prayer times setting');
      }
      _done(saved, 'Saved.');
    } on ApiError catch (error) {
      await _afterFailure(error, shown, latest, minimum);
    } on FormatException {
      await _afterFailure(
        const ApiError(
          'The panel cannot read the server\'s answer. It may have saved: '
          'reload and check before you try again.',
          status: 200,
        ),
        shown,
        latest,
        minimum,
      );
    }
  }

  /// Reads again after a failed save, to show what the server really holds.
  Future<void> _afterFailure(
    ApiError error,
    SavedVersions? shown,
    String latest,
    String minimum,
  ) async {
    final status = error.status;
    // Nothing to read with after a 401, and a server that could not be
    // confirmed was sent nothing and must not be read.
    if (status == 401 || widget.api.server.state != ServerState.same) {
      return _say(error.message);
    }
    final SavedVersions? after;
    try {
      after = (await _read(widget.api))[widget.platform];
    } on ApiError {
      return _say(error.message);
    } on FormatException {
      return _say(error.message);
    }
    if (!mounted) return;
    if (after == shown) return _say(error.message);

    // No answer, a server fault or an unreadable success.
    final mayHaveSaved = status == null || status < 300 || status >= 500;
    if (mayHaveSaved &&
        after?.latest == latest &&
        after?.minimum == minimum &&
        after?.correctsPrayerTimes == _correctsPrayerTimes) {
      return _done(after!, 'Saved: the server now has these values.');
    }
    setState(() => _show(after));
    _say(
      '${error.message}\nThese settings changed meanwhile. '
      'Check "Saved now" before you try again.',
    );
  }

  void _done(SavedVersions saved, String message) {
    if (!mounted) return;
    // A switch-only save has no version change to copy to Firebase.
    final versionsChanged =
        _now?.latest != saved.latest || _now?.minimum != saved.minimum;
    setState(() {
      _now = saved;
      _latest.text = saved.latest;
      _minimum.text = saved.minimum;
      _correctsPrayerTimes = saved.correctsPrayerTimes;
      _message = message;
      _failed = false;
      if (versionsChanged && widget.api.settings.environment == 'production') {
        _reminder =
            'Now Firebase, by hand, once the store shows these versions: in '
            'version/${widget.platform} set latestVersion to ${saved.latest} '
            'and minSupportedVersion to ${saved.minimum}. Firebase never warns '
            'or asks, and version 2.1.0 reads it.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = _now;
    return SizedBox(
      width: 420,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_platformName, style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                now == null
                    ? 'Not filled in yet'
                    : 'Saved now: latest ${now.latest}, '
                          'minimum ${now.minimum}\n'
                          'This update corrects prayer times: '
                          '${now.correctsPrayerTimes ? 'on' : 'off'}\n'
                          'Last saved: ${_when(now.updatedAt)}',
              ),
              const SizedBox(height: 16),
              TextField(
                key: Key('${widget.platform}-latest'),
                controller: _latest,
                enabled: !_busy,
                onSubmitted: (_) => _save(),
                decoration: const InputDecoration(
                  labelText: 'Latest version',
                  helperText:
                      'People below it are offered an update. Set it only once '
                      'the store shows it.',
                  helperMaxLines: 3,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                key: Key('${widget.platform}-minimum'),
                controller: _minimum,
                enabled: !_busy,
                onSubmitted: (_) => _save(),
                decoration: const InputDecoration(
                  labelText: 'Minimum version',
                  helperText:
                      'People below it must update. Never above the latest or '
                      'the version in the store.',
                  helperMaxLines: 3,
                ),
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                key: Key('${widget.platform}-corrects-prayer-times'),
                contentPadding: EdgeInsets.zero,
                title: const Text('This update corrects prayer times'),
                subtitle: const Text(
                  'When on, the app hides prayer times in the message '
                  'that tells people they must update.',
                ),
                value: _correctsPrayerTimes,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _correctsPrayerTimes = value),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  FilledButton(
                    key: Key('${widget.platform}-save'),
                    onPressed: _busy ? null : _save,
                    child: Text('Save $_platformName'),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    key: Key('${widget.platform}-reload'),
                    onPressed: _busy ? null : _reload,
                    child: const Text('Reload'),
                  ),
                ],
              ),
              if (_message case final message?) ...[
                const SizedBox(height: 12),
                Text(
                  message,
                  style: TextStyle(
                    color: _failed ? theme.colorScheme.error : null,
                  ),
                ),
              ],
              if (_reminder case final reminder?) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  color: theme.colorScheme.errorContainer,
                  child: Text(
                    reminder,
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _when(String stamp) {
    final time = DateTime.tryParse(stamp)?.toUtc().toIso8601String();
    return time == null
        ? stamp
        : '${time.substring(0, 16).replaceFirst('T', ' ')} UTC';
  }
}

/// Asks once more, starting with the environment and platform. A higher
/// minimum must also be typed.
class _Confirmation extends StatefulWidget {
  const _Confirmation({
    required this.where,
    required this.shown,
    required this.latest,
    required this.minimum,
    required this.correctsPrayerTimes,
    required this.forced,
  });

  final String where;
  final SavedVersions? shown;
  final String latest;
  final String minimum;
  final bool correctsPrayerTimes;
  final bool forced;

  @override
  State<_Confirmation> createState() => _ConfirmationState();
}

class _ConfirmationState extends State<_Confirmation> {
  final _typed = TextEditingController();

  bool get _ready => !widget.forced || _typed.text.trim() == widget.minimum;

  bool get _latestGoesUp {
    final old = widget.shown?.latest;
    return old == null || widget.latest.compareTo(old) > 0;
  }

  void _yes() {
    if (_ready) Navigator.of(context).pop(true);
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  String _change(String name, String? old, String next) {
    if (old == next) return '$name: $next (no change)';
    return '$name: from ${old ?? 'not filled in'} to $next';
  }

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return AlertDialog(
      title: Text(widget.where),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.forced) ...[
                Text(
                  'Is ${widget.minimum} in the store? '
                  'Everyone below it must update.',
                  style: TextStyle(color: error, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
              ],
              Text(_change('Latest', widget.shown?.latest, widget.latest)),
              Text(_change('Minimum', widget.shown?.minimum, widget.minimum)),
              Text(
                _change(
                  'This update corrects prayer times',
                  widget.shown?.correctsPrayerTimes == true ? 'on' : 'off',
                  widget.correctsPrayerTimes ? 'on' : 'off',
                ),
              ),
              Text(
                'People who must update will '
                '${widget.correctsPrayerTimes ? 'not' : 'still'} see prayer '
                'times in that message.',
              ),
              const SizedBox(height: 12),
              Text(
                'Apps reading this server offer an update below '
                '${widget.latest} and force one below ${widget.minimum}.',
              ),
              if (_latestGoesUp) ...[
                const SizedBox(height: 12),
                Text(
                  'Save only if the store already shows ${widget.latest}.',
                ),
              ],
              if (widget.forced) ...[
                const SizedBox(height: 12),
                TextField(
                  key: const Key('confirm-version'),
                  controller: _typed,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _yes(),
                  decoration: InputDecoration(
                    labelText: 'Type ${widget.minimum} to confirm',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('confirm-yes'),
          onPressed: _ready ? _yes : null,
          child: Text(widget.forced ? 'Force update' : 'Save'),
        ),
      ],
    );
  }
}
