import 'package:flutter/material.dart';

import 'api.dart';
import 'app_settings.dart';
import 'hijri_page.dart';
import 'quran_copies.dart';
import 'sign_in.dart';

/// One page of the panel, as listed on the left.
class PanelSection {
  const PanelSection({
    required this.title,
    required this.icon,
    required this.builder,
  });

  final String title;
  final IconData icon;
  final Widget Function(BuildContext context, Api api) builder;
}

/// The pages of the panel.
const panelSections = [
  PanelSection(
    title: 'App settings',
    icon: Icons.tune,
    builder: _appSettings,
  ),
  PanelSection(
    title: 'Quran copies',
    icon: Icons.menu_book,
    builder: _quranCopies,
  ),
  PanelSection(
    title: 'Hijri dates',
    icon: Icons.calendar_month,
    builder: _hijriDates,
  ),
];

Widget _appSettings(BuildContext context, Api api) => AppSettingsPage(api);

Widget _quranCopies(BuildContext context, Api api) => QuranCopiesPage(api);

Widget _hijriDates(BuildContext context, Api api) => HijriPage(api);

/// What every page has around it: the title, Sign out and the list of pages.
class PanelFrame extends StatefulWidget {
  const PanelFrame({super.key, required this.api, required this.sections});

  final Api api;
  final List<PanelSection> sections;

  @override
  State<PanelFrame> createState() => _PanelFrameState();
}

class _PanelFrameState extends State<PanelFrame> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final section = widget.sections[_selected];
    return Scaffold(
      appBar: AppBar(
        title: Text('IslamMob Admin · ${section.title}'),
        actions: [SignOutButton(widget.api)],
      ),
      body: Row(
        // Pages start at the top, not half way down.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NavigationRail(
            selectedIndex: _selected,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (index) =>
                setState(() => _selected = index),
            destinations: [
              for (final section in widget.sections)
                NavigationRailDestination(
                  icon: Icon(section.icon),
                  label: Text(section.title),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: KeyedSubtree(
              key: ValueKey(_selected),
              child: Builder(
                builder: (context) => section.builder(context, widget.api),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
