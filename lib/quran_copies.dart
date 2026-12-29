/// Page 2 of `docs/plan.md`: the list of Quran copies, and the way to add one.
library;

import 'package:flutter/material.dart';

import 'api.dart';
import 'quran_copy.dart';
import 'quran_copy_form.dart';
import 'quran_copy_page.dart';
import 'quran_parts.dart';
import 'states.dart';
import 'transport.dart';
import 'transport_stub.dart'
    if (dart.library.js_interop) 'transport_web.dart' as browser;

class QuranCopiesPage extends StatelessWidget {
  const QuranCopiesPage(
    this.api, {
    super.key,
    this.openTab = browser.openInNewTab,
    this.pickFile = browser.pickFile,
  });

  final Api api;

  /// Opens a PDF. Tests give their own.
  final void Function(Uri url) openTab;

  /// Asks for a file to upload. Tests give their own.
  final PickFile pickFile;

  @override
  Widget build(BuildContext context) {
    return LoadView<List<QuranCopy>>(
      load: () => readCopies(api),
      builder: (context, copies, reload) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Row(
              children: [
                const Expanded(
                  child: InfoNote('$firebaseNote\nClick a row to open the copy.'),
                ),
                const SizedBox(width: 16),
                FilledButton.icon(
                  onPressed: () => _add(context, copies, reload),
                  icon: const Icon(Icons.add),
                  label: const Text('Add a copy'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(onPressed: reload, child: const Text('Reload')),
              ],
            ),
          ),
          Expanded(
            child: copies.isEmpty
                ? const Notice('No Quran copies on this server yet.')
                : _BothWays(child: _table(context, copies, reload)),
          ),
        ],
      ),
    );
  }

  /// Opens the new copy once it is saved, to review it.
  Future<void> _add(
    BuildContext context,
    List<QuranCopy> copies,
    VoidCallback reload,
  ) async {
    final saved = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) => QuranCopyForm(
          api: api,
          all: copies,
          pickFile: pickFile,
          openTab: openTab,
        ),
      ),
    );
    if (!context.mounted) return;
    if (saved == null) return reload();
    await _open(context, saved, reload);
  }

  /// Reads the list again on the way back, as the copy may have changed.
  Future<void> _open(
    BuildContext context,
    String id,
    VoidCallback reload,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuranCopyPage(
          api: api,
          id: id,
          openTab: openTab,
          pickFile: pickFile,
        ),
      ),
    );
    if (context.mounted) reload();
  }

  Widget _table(
    BuildContext context,
    List<QuranCopy> copies,
    VoidCallback reload,
  ) {
    return DataTable(
      showCheckboxColumn: false,
      columnSpacing: 16,
      dataRowMinHeight: 80,
      dataRowMaxHeight: 80,
      columns: const [
        DataColumn(label: Text('Position')),
        DataColumn(label: Text('Preview')),
        DataColumn(label: Text('Name')),
        DataColumn(label: Text('ID')),
        DataColumn(label: Text('Language')),
        DataColumn(label: Text('Size')),
        DataColumn(label: Text('State')),
        DataColumn(label: Text('Review')),
        DataColumn(label: Text('Updated')),
      ],
      rows: [
        for (final copy in copies)
          DataRow(
            key: ValueKey(copy.id),
            onSelectChanged: (_) => _open(context, copy.id, reload),
            cells: [
              DataCell(Text('${copy.position}')),
              DataCell(
                CopyPreview(
                  settings: api.settings,
                  copy: copy,
                  all: copies,
                  width: 56,
                  height: 72,
                ),
              ),
              DataCell(
                SizedBox(
                  width: 200,
                  child: Text(
                    copy.name,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    textDirection: directionFor(copy, copy.name),
                    // Stays under its heading, also when it reads from the
                    // right.
                    textAlign: TextAlign.left,
                  ),
                ),
              ),
              DataCell(
                SizedBox(
                  width: 150,
                  child: Tooltip(
                    message: copy.id,
                    child: Text(
                      copy.id,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              DataCell(Text(languageName(copy.language))),
              DataCell(Text(fileSize(copy.sizeBytes))),
              DataCell(StateLabel(copy.state)),
              DataCell(_review(context, copy)),
              DataCell(Text(utcTime(copy.updatedAt).replaceFirst(' ', '\n'))),
            ],
          ),
      ],
    );
  }

  Widget _review(BuildContext context, QuranCopy copy) {
    final review = copy.review;
    if (review != null && review.result == 'passed') {
      return Text('Passed\n${review.date}');
    }
    // A published copy without a passed review is one to look at.
    final alarming = review != null || copy.state == CopyState.published;
    return Text(
      review == null ? 'Not reviewed' : 'Failed\n${review.date}',
      style: alarming
          ? TextStyle(color: Theme.of(context).colorScheme.error)
          : null,
    );
  }
}

/// Scrolls down and sideways. A table wider than the window shows a scrollbar,
/// so no column is missed.
class _BothWays extends StatefulWidget {
  const _BothWays({required this.child});

  final Widget child;

  @override
  State<_BothWays> createState() => _BothWaysState();
}

class _BothWaysState extends State<_BothWays> {
  final _sideways = ScrollController();

  @override
  void dispose() {
    _sideways.dispose();
    super.dispose();
  }

  /// The sideways bar is around the scrolling down, not inside it, so it stays
  /// at the bottom of the window however long the table is.
  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _sideways,
    thumbVisibility: true,
    // Depth 1: the sideways scroll, inside the one that goes down.
    notificationPredicate: (notification) => notification.depth == 1,
    child: SingleChildScrollView(
      child: LayoutBuilder(
        builder: (context, window) => SingleChildScrollView(
          controller: _sideways,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 12),
          // At least as wide as the window.
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: window.maxWidth),
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}
