import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Flat Material You (Android 17 / M3 Expressive) — Selaras 100% dengan Webpanel app.css (bot_tele_jualan)
/// Dominant Primary: Expressive Lavender (#65558F / #D0BCFF), Tonal Surfaces (#FEF7FF / #141218),
/// Full Light & Dark Mode WCAG Contrast, Concentric Radii (28 / 20 / 16 / 12 / Full Pill).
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

    final scheme = isDark
        ? baseScheme.copyWith(
            primary: const Color(0xFFD0BCFF),
            onPrimary: const Color(0xFF381E72),
            primaryContainer: const Color(0xFF4F378B),
            onPrimaryContainer: const Color(0xFFEADDFF),
            secondary: const Color(0xFFCCC2DC),
            onSecondary: const Color(0xFF332D41),
            secondaryContainer: const Color(0xFF4A4458),
            onSecondaryContainer: const Color(0xFFE8DEF8),
            tertiary: const Color(0xFF6DD58C),
            onTertiary: const Color(0xFF0A3818),
            tertiaryContainer: const Color(0xFF0F5223),
            onTertiaryContainer: const Color(0xFFC4EED0),
            error: const Color(0xFFF2B8B5),
            onError: const Color(0xFF601410),
            errorContainer: const Color(0xFF8C1D18),
            onErrorContainer: const Color(0xFFF9DEDC),
            surface: const Color(0xFF141218),
            surfaceContainerLowest: const Color(0xFF0F0D13),
            surfaceContainerLow: const Color(0xFF1D1B20),
            surfaceContainer: const Color(0xFF211F26),
            surfaceContainerHigh: const Color(0xFF2B2930),
            surfaceContainerHighest: const Color(0xFF36343B),
            onSurface: const Color(0xFFE6E0E9),
            onSurfaceVariant: const Color(0xFFCAC4D0),
            outline: const Color(0xFF938F99),
            outlineVariant: const Color(0xFF49454F),
            inverseSurface: const Color(0xFFE6E0E9),
            onInverseSurface: const Color(0xFF313033),
          )
        : baseScheme.copyWith(
            primary: const Color(0xFF65558F),
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFEADDFF),
            onPrimaryContainer: const Color(0xFF21005D),
            secondary: const Color(0xFF625B71),
            onSecondary: Colors.white,
            secondaryContainer: const Color(0xFFE8DEF8),
            onSecondaryContainer: const Color(0xFF1D192B),
            tertiary: const Color(0xFF146C2E),
            onTertiary: Colors.white,
            tertiaryContainer: const Color(0xFFC4EED0),
            onTertiaryContainer: const Color(0xFF072711),
            error: const Color(0xFFBA1A1A),
            onError: Colors.white,
            errorContainer: const Color(0xFFFFDAD6),
            onErrorContainer: const Color(0xFF410002),
            surface: const Color(0xFFFEF7FF),
            surfaceContainerLowest: Colors.white,
            surfaceContainerLow: const Color(0xFFF3EDF7),
            surfaceContainer: const Color(0xFFECE6F0),
            surfaceContainerHigh: const Color(0xFFE6E0E9),
            surfaceContainerHighest: const Color(0xFFE1E2EC),
            onSurface: const Color(0xFF1D1B20),
            onSurfaceVariant: const Color(0xFF49454F),
            outline: const Color(0xFF79747E),
            outlineVariant: const Color(0xFFCAC4D0),
            inverseSurface: const Color(0xFF313033),
            onInverseSurface: const Color(0xFFF4EFF4),
          );

    final baseText = GoogleFonts.poppinsTextTheme(
      isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme,
    ).apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      textTheme: baseText,
      iconTheme: IconThemeData(color: scheme.onSurface),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1),
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: scheme.surfaceContainerLow,
        foregroundColor: scheme.onSurface,
        iconTheme: IconThemeData(color: scheme.onSurface),
        titleTextStyle: GoogleFonts.poppins(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: isDark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest,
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
          foregroundColor: scheme.primary,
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
        fillColor: isDark ? scheme.surfaceContainer : scheme.surfaceContainerLow,
        hintStyle: GoogleFonts.poppins(color: scheme.onSurfaceVariant, fontSize: 14),
        labelStyle: GoogleFonts.poppins(color: scheme.onSurfaceVariant, fontSize: 14),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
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
        backgroundColor: isDark ? scheme.surfaceContainer : scheme.surfaceContainerLowest,
        selectedColor: scheme.secondaryContainer,
        checkmarkColor: scheme.onSecondaryContainer,
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant),
        labelStyle: GoogleFonts.poppins(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: scheme.onSurface,
        ),
        secondaryLabelStyle: GoogleFonts.poppins(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: scheme.onSecondaryContainer,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.secondaryContainer,
        indicatorShape: const StadiumBorder(),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: scheme.onSecondaryContainer, size: 22);
          }
          return IconThemeData(color: scheme.onSurfaceVariant, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            );
          }
          return GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: scheme.onSurfaceVariant,
          );
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: GoogleFonts.poppins(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
        contentTextStyle: GoogleFonts.poppins(
          fontSize: 13.5,
          color: scheme.onSurfaceVariant,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: GoogleFonts.poppins(
          color: scheme.onInverseSurface,
          fontSize: 13,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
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
