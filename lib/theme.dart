import 'package:flutter/material.dart';

import 'fonts.dart';

/// The app's own teal.
const _teal = Color(0xFF008480);

/// One look for every page. The bar that names the environment has its own
/// colours, so it stays apart from all of this.
ThemeData panelTheme() {
  final colors = ColorScheme.fromSeed(seedColor: _teal);
  final corners = BorderRadius.circular(10);
  // What holds things is white, on a page that is not quite.
  final white = colors.surfaceContainerLowest;
  final button = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(64, 44)),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: corners),
    ),
  );
  return ThemeData(
    colorScheme: colors,
    fontFamilyFallback: const [arabicFamily],
    // A browser would otherwise squeeze every field and button.
    visualDensity: VisualDensity.standard,
    scaffoldBackgroundColor: colors.surfaceContainerLow,
    appBarTheme: AppBarTheme(
      backgroundColor: white,
      scrolledUnderElevation: 0,
      centerTitle: false,
      shape: Border(bottom: BorderSide(color: colors.outlineVariant)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: white,
      minWidth: 112,
    ),
    cardTheme: CardThemeData(
      color: white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: white,
      border: OutlineInputBorder(borderRadius: corners),
    ),
    filledButtonTheme: FilledButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(style: button),
    textButtonTheme: TextButtonThemeData(style: button),
    dataTableTheme: DataTableThemeData(
      decoration: BoxDecoration(color: white),
      headingRowColor: WidgetStatePropertyAll(colors.surfaceContainer),
    ),
  );
}
