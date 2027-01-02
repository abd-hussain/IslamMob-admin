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

/// The new look's colours and control sizes, for the review page. Other pages
/// take it when they get the new look.
ThemeData reviewTheme(ThemeData panel) {
  const teal = Color(0xFF0B5C60);
  const ink = Color(0xFF14292B);
  const muted = Color(0xFF47595B);
  const line = Color(0xFFDCE3E4);
  const page = Color(0xFFF5F6F7);
  final corners = BorderRadius.circular(16);
  final shape = RoundedRectangleBorder(borderRadius: corners);
  final text = panel.textTheme.apply(bodyColor: ink, displayColor: ink);
  final button = text.titleMedium!.copyWith(fontWeight: FontWeight.bold);
  return panel.copyWith(
    scaffoldBackgroundColor: page,
    colorScheme: panel.colorScheme.copyWith(
      primary: teal,
      onPrimary: Colors.white,
      onSurface: ink,
      onSurfaceVariant: muted,
      secondaryContainer: const Color(0xFFDDEBEB),
      outlineVariant: line,
      error: const Color(0xFF8A3B12),
      errorContainer: const Color(0xFFFBEBDD),
    ),
    textTheme: text.copyWith(
      titleLarge: text.titleLarge!.copyWith(fontWeight: FontWeight.bold),
    ),
    appBarTheme: panel.appBarTheme.copyWith(
      titleTextStyle: button.copyWith(fontSize: 20),
      iconTheme: const IconThemeData(color: teal),
    ),
    cardTheme: panel.cardTheme.copyWith(margin: EdgeInsets.zero, shape: shape),
    inputDecorationTheme: panel.inputDecorationTheme.copyWith(
      border: OutlineInputBorder(borderRadius: corners),
      helperStyle: text.bodyMedium!.copyWith(color: muted),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        side: const BorderSide(color: teal, width: 2),
        minimumSize: const Size(64, 48),
        textStyle: button,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        minimumSize: const Size(64, 56),
        textStyle: button.copyWith(fontSize: 18),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: shape,
        side: const BorderSide(color: line, width: 2),
        foregroundColor: ink,
        selectedForegroundColor: Colors.white,
        selectedBackgroundColor: teal,
        disabledBackgroundColor: page,
        disabledForegroundColor: muted,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        textStyle: button.copyWith(fontSize: 17),
      ),
    ),
  );
}
