import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Flat Material You (Android 17 / M3 Expressive) — Selaras 100% dengan Webpanel app.css (bot_tele_jualan)
/// Dominant Primary: Expressive Lavender (#65558F / #D0BCFF), Tonal Surfaces (#FEF7FF / #141218),
/// Concentric Radii (28 / 20 / 16 / 12 / Full Pill), Zero Heavy Shadow.
class M3Theme {
  M3Theme._();

  static const Color seedLavender = Color(0xFF65558F);
  static const Color successGreen = Color(0xFF146C2E);
  static const Color warningAmber = Color(0xFFB45309);

  static ThemeData light() => _buildTheme(Brightness.light);
  static ThemeData dark() => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: seedLavender,
      brightness: brightness,
    );

    // Override surface & primary tokens agar identik dengan app.css website jualan
    final scheme = isDark
        ? baseScheme.copyWith(
            primary: const Color(0xFFD0BCFF),
            onPrimary: const Color(0xFF381E72),
            primaryContainer: const Color(0xFF4F378B),
            onPrimaryContainer: const Color(0xFFEADDFF),
            secondary: const Color(0xFFCCC2DC),
            secondaryContainer: const Color(0xFF4A4458),
            onSecondaryContainer: const Color(0xFFE8DEF8),
            tertiary: const Color(0xFF6DD58C),
            tertiaryContainer: const Color(0xFF0F5223),
            onTertiaryContainer: const Color(0xFFC4EED0),
            surface: const Color(0xFF141218),
            surfaceContainerLowest: const Color(0xFF0F0D13),
            surfaceContainerLow: const Color(0xFF1D1B20),
            surfaceContainer: const Color(0xFF211F26),
            surfaceContainerHigh: const Color(0xFF2B2930),
            surfaceContainerHighest: const Color(0xFF36343B),
            onSurface: const Color(0xFFE6E0E9),
            onSurfaceVariant: const Color(0xFFCAC4D0),
            outlineVariant: const Color(0xFF49454F),
          )
        : baseScheme.copyWith(
            primary: const Color(0xFF65558F),
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFEADDFF),
            onPrimaryContainer: const Color(0xFF21005D),
            secondary: const Color(0xFF625B71),
            secondaryContainer: const Color(0xFFE8DEF8),
            onSecondaryContainer: const Color(0xFF1D192B),
            tertiary: const Color(0xFF146C2E),
            tertiaryContainer: const Color(0xFFC4EED0),
            onTertiaryContainer: const Color(0xFF072711),
            surface: const Color(0xFFFEF7FF),
            surfaceContainerLowest: Colors.white,
            surfaceContainerLow: const Color(0xFFF3EDF7),
            surfaceContainer: const Color(0xFFECE6F0),
            surfaceContainerHigh: const Color(0xFFE6E0E9),
            surfaceContainerHighest: const Color(0xFFE1E2EC),
            onSurface: const Color(0xFF1D1B20),
            onSurfaceVariant: const Color(0xFF49454F),
            outlineVariant: const Color(0xFFCAC4D0),
          );

    final baseText = GoogleFonts.poppinsTextTheme(
      isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      textTheme: baseText,
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: scheme.surfaceContainerLow,
        foregroundColor: scheme.onSurface,
        titleTextStyle: GoogleFonts.poppins(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: const StadiumBorder(),
          textStyle: GoogleFonts.poppins(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          shape: const StadiumBorder(),
          side: BorderSide(color: scheme.outlineVariant),
          textStyle: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant),
        selectedColor: scheme.secondaryContainer,
        labelStyle: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w500),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
    );
  }

  static TextStyle monoStyle(
    BuildContext context, {
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
  }) {
    return GoogleFonts.robotoMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? Theme.of(context).colorScheme.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}
