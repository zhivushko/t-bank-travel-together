import 'package:flutter/material.dart';

abstract final class TravelColors {
  static const yellow = Color(0xFFFFDD2D);
  static const yellowPressed = Color(0xFFF5D000);
  static const background = Color(0xFFF6F7F8);
  static const surface = Colors.white;
  static const secondarySurface = Color(0xFFF0F2F5);
  static const border = Color(0xFFE5E8EC);
  static const text = Color(0xFF191C1F);
  static const secondaryText = Color(0xFF677079);

  static const successBackground = Color(0xFFE8F7EE);
  static const success = Color(0xFF1A7F4B);

  static const warningBackground = Color(0xFFFFF3E0);
  static const warningBorder = Color(0xFFFFB74D);
  static const warning = Color(0xFFB25000);

  static const dangerBackground = Color(0xFFFFECEB);
  static const danger = Color(0xFFD92D20);

  static const unreadNotificationBackground = Color(0xFFFFFBE6);
  static const offlinePillBackground = Color(0xFF2B2F36);

  static const sberAccent = Color(0xFF21A038);
  static const gpbAccent = Color(0xFF1D4ED8);

  static const categoryFoodBackground = Color(0xFFFFF2DF);
  static const categoryFoodIcon = Color(0xFFC76B00);
  static const categoryHousingBackground = Color(0xFFEAF2FF);
  static const categoryHousingIcon = Color(0xFF1F6FEB);
  static const categoryTransportBackground = Color(0xFFE9F7EF);
  static const categoryTransportIcon = Color(0xFF1A7F4B);
  static const categoryTicketsBackground = Color(0xFFF3EBFF);
  static const categoryTicketsIcon = Color(0xFF7A3E9D);
  static const categoryEntertainmentBackground = Color(0xFFFFEBF2);
  static const categoryEntertainmentIcon = Color(0xFFC2185B);
}

abstract final class TravelRadii {
  static const double badge = 10;
  static const double chip = 12;
  static const double field = 14;
  static const double button = 16;
  static const double card = 18;
  static const double dialog = 22;
}

abstract final class TravelDecorations {
  static BoxDecoration card({
    Color color = TravelColors.surface,
    Color borderColor = TravelColors.border,
    double radius = TravelRadii.card,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor),
    );
  }
}

ThemeData buildTravelTheme() {
  const buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(TravelRadii.button)),
  );
  const fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(TravelRadii.field)),
    borderSide: BorderSide.none,
  );
  final base = ThemeData(
    useMaterial3: true,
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
        color: TravelColors.text,
      ),
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        color: TravelColors.text,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: TravelColors.text,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: TravelColors.text,
      ),
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      elevation: 0,
      backgroundColor: TravelColors.surface,
      foregroundColor: TravelColors.text,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: TravelColors.text,
      ),
    ),
    tabBarTheme: const TabBarThemeData(
      dividerColor: TravelColors.border,
      labelColor: TravelColors.text,
      unselectedLabelColor: TravelColors.secondaryText,
      indicatorColor: TravelColors.yellow,
      indicatorSize: TabBarIndicatorSize.label,
      labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
    ),
    cardTheme: const CardThemeData(
      margin: EdgeInsets.only(bottom: 12),
      color: TravelColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(TravelRadii.card)),
        side: BorderSide(color: TravelColors.border),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: TravelColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(TravelRadii.dialog)),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: TravelColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(TravelRadii.dialog),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: TravelColors.yellow,
        foregroundColor: TravelColors.text,
        shape: buttonShape,
        elevation: 0,
        minimumSize: const Size(0, 52),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: TravelColors.yellow,
        foregroundColor: TravelColors.text,
        disabledBackgroundColor: TravelColors.secondarySurface,
        shape: buttonShape,
        elevation: 0,
        minimumSize: const Size(0, 48),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: TravelColors.surface,
        foregroundColor: TravelColors.text,
        side: const BorderSide(color: TravelColors.border),
        shape: buttonShape,
        minimumSize: const Size(0, 48),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    inputDecorationTheme: const InputDecorationThemeData(
      filled: true,
      fillColor: TravelColors.secondarySurface,
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(TravelRadii.field)),
        borderSide: BorderSide(color: TravelColors.text),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: TravelColors.border,
      thickness: 1,
    ),
  );
}
