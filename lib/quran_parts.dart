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

/// Which way a copy's own texts run.
TextDirection directionFor(QuranCopy copy, String text) {
  return switch (copy.language) {
    'ar' => TextDirection.rtl,
    'en' => TextDirection.ltr,
    _ => directionOf(text),
  };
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
