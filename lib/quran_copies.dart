/// Page 2 of `docs/plan.md`: the list of Quran copies. It only reads.
library;

import 'package:flutter/material.dart';

import 'api.dart';
import 'quran_copy.dart';
import 'quran_copy_page.dart';
import 'quran_parts.dart';
import 'states.dart';
import 'transport_stub.dart'
    if (dart.library.js_interop) 'transport_web.dart';

class QuranCopiesPage extends StatelessWidget {
  const QuranCopiesPage(this.api, {super.key, this.openTab = openInNewTab});

  final Api api;

  /// Opens a PDF. Tests give their own.
  final void Function(Uri url) openTab;

  @override
  Widget build(BuildContext context) {
    return LoadView<List<QuranCopy>>(
      load: () => readCopies(api),
      isEmpty: (copies) => copies.isEmpty,
      empty: 'No Quran copies on this server yet.\n$firebaseNote',
      builder: (context, copies, reload) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text('$firebaseNote\nClick a row to open the copy.'),
                ),
                const SizedBox(width: 16),
                OutlinedButton(onPressed: reload, child: const Text('Reload')),
              ],
            ),
          ),
          Expanded(child: _BothWays(child: _table(context, copies, reload))),
        ],
      ),
    );
  }

  /// Reads the list again on the way back, as the copy may have changed.
  Future<void> _open(
    BuildContext context,
    QuranCopy copy,
    VoidCallback reload,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            QuranCopyPage(api: api, id: copy.id, openTab: openTab),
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
            onSelectChanged: (_) => _open(context, copy, reload),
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
      child: SingleChildScrollView(
        controller: _sideways,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: 12),
        child: widget.child,
      ),
    ),
  );
}
