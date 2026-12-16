import 'package:material_ui/material_ui.dart';

class CoserColors {
  static const Color emergencyRed = Color(0xFFD32F2F);
  static const Color emergencyRedSoft = Color(0xFFFDECEC);
  static const Color navy = Color(0xFF0F1E36);
  static const Color navyMuted = Color(0xFF475569);
  static const Color teal = Color(0xFF0D7377);
  static const Color tealSoft = Color(0xFFE6F4F4);
  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color backgroundLight = Color(0xFFF8FAFC);
  static const Color borderSubtle = Color(0xFFE2E8F0);
  static const Color warningAmber = Color(0xFFB45309);
  static const Color warningSoft = Color(0xFFFEF3C7);
  static const Color successGreen = Color(0xFF15803D);
  static const Color successSoft = Color(0xFFDCFCE7);
}

ThemeData buildCoserTheme() {
  final colorScheme = ColorScheme.fromSeed(
    seedColor: CoserColors.emergencyRed,
    primary: CoserColors.emergencyRed,
    secondary: CoserColors.teal,
    surface: CoserColors.surfaceWhite,
    onSurface: CoserColors.navy,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: CoserColors.backgroundLight,
    appBarTheme: const AppBarTheme(
      backgroundColor: CoserColors.surfaceWhite,
      foregroundColor: CoserColors.navy,
      elevation: 0,
      scrolledUnderElevation: 1,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: CoserColors.navy,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    ),
    cardTheme: CardThemeData(
      color: CoserColors.surfaceWhite,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: CoserColors.borderSubtle),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(56, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: CoserColors.surfaceWhite,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: CoserColors.borderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: CoserColors.borderSubtle),
      ),
    ),
  );
}
