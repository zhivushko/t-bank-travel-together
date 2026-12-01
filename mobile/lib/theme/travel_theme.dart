import 'package:flutter/material.dart';

// Shared palette with the expenses screens.
abstract final class TravelColors {
  static const yellow = Color(0xFFFFDD2D);
  static const background = Color(0xFFF6F7F8);
  static const surface = Colors.white;
  static const secondarySurface = Color(0xFFF0F2F5);
  static const border = Color(0xFFE5E8EC);
  static const text = Color(0xFF191C1F);
  static const secondaryText = Color(0xFF677079);
  static const successBackground = Color(0xFFE8F7EE);
  static const success = Color(0xFF1A7F4B);
  static const warningBackground = Color(0xFFFFF3E0);
  static const warning = Color(0xFF974A09);
}

ThemeData buildTravelTheme() {
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(16)),
  );
  const fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(16)),
    borderSide: BorderSide.none,
  );
  final base = ThemeData(
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: TravelColors.yellow,
          surface: TravelColors.surface,
        ).copyWith(
          primary: TravelColors.text,
          onPrimary: Colors.white,
          onSurface: TravelColors.text,
          onSurfaceVariant: TravelColors.secondaryText,
          outline: TravelColors.border,
          outlineVariant: TravelColors.border,
        ),
    scaffoldBackgroundColor: TravelColors.background,
  );
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineLarge: base.textTheme.headlineLarge?.copyWith(
        fontWeight: FontWeight.w800,
      ),
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      backgroundColor: TravelColors.surface,
      foregroundColor: TravelColors.text,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
    ),
    tabBarTheme: const TabBarThemeData(
      dividerColor: TravelColors.border,
      labelColor: TravelColors.text,
      unselectedLabelColor: TravelColors.secondaryText,
      indicatorColor: TravelColors.yellow,
      indicatorSize: TabBarIndicatorSize.label,
      labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
    ),
    cardTheme: const CardThemeData(
      margin: EdgeInsets.only(bottom: 12),
      color: TravelColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(22)),
        side: BorderSide(color: TravelColors.border),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: TravelColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(22)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: TravelColors.yellow,
        foregroundColor: TravelColors.text,
        shape: shape,
        minimumSize: const Size(0, 52),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: TravelColors.surface,
        foregroundColor: TravelColors.text,
        side: const BorderSide(color: TravelColors.border),
        shape: shape,
        minimumSize: const Size(0, 48),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: const InputDecorationThemeData(
      filled: true,
      fillColor: TravelColors.secondarySurface,
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        borderSide: BorderSide(color: TravelColors.text),
      ),
    ),
  );
}
