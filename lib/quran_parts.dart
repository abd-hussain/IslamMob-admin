/// What the list of Quran copies and the page of one copy both show.
library;

import 'package:flutter/material.dart';

import 'quran_copy.dart';
import 'settings.dart';
import 'states.dart';

/// Without it, "Published" here would read as "users see it".
const firebaseNote =
    'Version 2.1.0 of the app reads Firebase, not this server: '
    'what you see here is not what it shows.';

String languageName(String language) => switch (language) {
  'ar' => 'Arabic',
  'en' => 'English',
  _ => language,
};

/// Asks once more. The title is [where]: the environment and the copy. False
/// unless [yes] was pressed.
Future<bool> askToConfirm(
  BuildContext context, {
  required String where,
  required List<String> lines,
  required String yes,
  String no = 'Cancel',
  List<Widget> Function(BuildContext)? extra,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(where),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              for (final line in lines) Text(line),
              if (extra != null) ...extra(context),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(no),
        ),
        FilledButton(
          key: const Key('confirm-yes'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// Asks before a page with typed input is left. While [busy] saving, it cannot
/// be left at all, so the founder sees how the save ended. The page's
/// `SignOutButton` follows the same two rules.
class LeaveGuard extends StatelessWidget {
  const LeaveGuard({
    super.key,
    required this.busy,
    required this.dirty,
    required this.where,
    required this.child,
    this.warning,
  });

  final bool busy;
  final bool dirty;
  final String where;
  final Widget child;

  /// What is lost by leaving, if it is more than typed input.
  final String? warning;

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !busy && !dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || busy) return;
        final leave = await askToConfirm(
          context,
          where: where,
          lines: [
            warning ?? 'Leave without saving? What you typed here is lost.',
          ],
          yes: 'Leave',
          no: 'Stay',
        );
        if (leave && context.mounted) Navigator.of(context).pop(result);
      },
      child: child,
    );
  }
}

/// The start of every confirmation: "PRODUCTION · copy_id".
String whereFor(PanelSettings settings, String id) =>
    '${settings.environment.toUpperCase()} · $id';

/// Every surah or juz with the page it starts on. One that the server did not
/// give says so, and is not left out.
class PageListView extends StatelessWidget {
  const PageListView(this.what, this.keys, this.pages, {super.key});

  final String what;
  final List<String> keys;
  final Map<String, int> pages;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final (index, key) in keys.indexed)
          SizedBox(
            width: 170,
            child: Text(
              '$what ${index + 1}: ${switch (pages[key]) {
                null => 'missing',
                final page => 'page $page',
              }}',
            ),
          ),
      ],
    );
  }
}

/// Which way a copy's own texts run.
TextDirection directionFor(QuranCopy copy, String text) {
  return switch (copy.language) {
    'ar' => TextDirection.rtl,
    'en' => TextDirection.ltr,
    _ => directionOf(text),
  };
}

/// The riwayah as entered, or that none was. It is never worked out from the
/// name or the file.
Widget riwayahText(QuranCopy copy) {
  final riwayah = copy.riwayah;
  return riwayah == null
      ? const Text('Not entered')
      : Text(
          riwayah,
          textDirection: directionFor(copy, riwayah),
          // Stays beside its label, also when it reads from the right.
          textAlign: TextAlign.left,
        );
}

String fileSize(int bytes) {
  const mb = 1024 * 1024;
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
  return '${(bytes / 1024).ceil()} KB';
}

/// The server's times are UTC.
String utcTime(String stamp) {
  final time = DateTime.tryParse(stamp)?.toUtc().toIso8601String();
  return time == null
      ? stamp
      : '${time.substring(0, 16).replaceFirst('T', ' ')} UTC';
}

class StateLabel extends StatelessWidget {
  const StateLabel(this.state, {super.key});

  final CopyState state;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      CopyState.draft => Colors.blueGrey.shade700,
      CopyState.checked => Colors.blue.shade800,
      CopyState.published => Colors.green.shade800,
      CopyState.hidden => Colors.brown.shade600,
      CopyState.withdrawn => Colors.red.shade800,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        child: Text(
          state.label,
          style: TextStyle(color: color, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

/// The preview picture, or words that say why there is none.
class CopyPreview extends StatelessWidget {
  const CopyPreview({
    super.key,
    required this.settings,
    required this.copy,
    required this.all,
    required this.width,
    required this.height,
  });

  final PanelSettings settings;
  final QuranCopy copy;
  final List<QuranCopy> all;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final file = copy.previewFile;
    final url = file == null ? null : fileUrl(settings, file);
    final Widget child;
    if (file == null) {
      child = const _NoPicture('No preview');
    } else if (!isServed(file, all)) {
      child = const _NoPicture('Not served');
    } else if (url == null) {
      child = const _NoPicture('Cannot load');
    } else {
      child = Image.network(
        url.toString(),
        fit: BoxFit.contain,
        semanticLabel: 'Preview of ${copy.id}',
        errorBuilder: (_, _, _) => const _NoPicture('Cannot load'),
      );
    }
    return SizedBox(width: width, height: height, child: child);
  }
}

class _NoPicture extends StatelessWidget {
  const _NoPicture(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      words,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );
}
