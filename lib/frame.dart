import 'package:flutter/material.dart';

import 'api.dart';
import 'app_settings.dart';
import 'states.dart';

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

/// The two pages of the first version. The second comes next.
const panelSections = [
  PanelSection(
    title: 'App settings',
    icon: Icons.tune,
    builder: _appSettings,
  ),
  PanelSection(
    title: 'Quran copies',
    icon: Icons.menu_book,
    builder: _notBuilt,
  ),
];

Widget _appSettings(BuildContext context, Api api) => AppSettingsPage(api);

Widget _notBuilt(BuildContext context, Api api) =>
    const Notice('This page is not built yet.');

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
  bool _leaving = false;

  Future<void> _signOut() async {
    setState(() => _leaving = true);
    await widget.api.signOut();
    if (mounted) setState(() => _leaving = false);
  }

  @override
  Widget build(BuildContext context) {
    final section = widget.sections[_selected];
    return Scaffold(
      appBar: AppBar(
        title: Text('IslamMob Admin · ${section.title}'),
        actions: [
          TextButton.icon(
            onPressed: _leaving ? null : _signOut,
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Row(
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
