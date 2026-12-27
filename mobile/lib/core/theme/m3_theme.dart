import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Official Water-Utility Clean SaaS Theme — 100% sesuai Mockup High-Fidelity KP-SPAMS Tirta Tama.
/// Light: Kanvas #F8FAFC • Kartu #FFFFFF • Aksen Biru Air #2563EB • Border #E2E8F0
/// Dark:  Kanvas #0F172A • Kartu #1E293B • Aksen Biru #3B82F6 • Border #334155 (100% WCAG Kontras)
class M3Theme {
  M3Theme._();

  static const Color brandBlue = Color(0xFF2563EB);
  static const Color brandBlueSoft = Color(0xFFEFF6FF);
  static const Color successGreen = Color(0xFF047857);
  static const Color successSoft = Color(0xFFECFDF5);
  static const Color warningAmber = Color(0xFFB45309);
  static const Color warningSoft = Color(0xFFFEF3C7);
  static const Color dangerRed = Color(0xFFB91C1C);
  static const Color dangerSoft = Color(0xFFFEF2F2);

  static ThemeData light() => _buildTheme(Brightness.light);
  static ThemeData dark() => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: brandBlue,
      brightness: brightness,
    );

    final scheme = isDark
        ? baseScheme.copyWith(
            primary: const Color(0xFF3B82F6),
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFF1E3A5F),
            onPrimaryContainer: const Color(0xFFDBEAFE),
            secondary: const Color(0xFF60A5FA),
            onSecondary: const Color(0xFF0F172A),
            secondaryContainer: const Color(0xFF1E3A5F),
            onSecondaryContainer: const Color(0xFFBFDBFE),
            tertiary: const Color(0xFF34D399),
            onTertiary: const Color(0xFF064E3B),
            tertiaryContainer: const Color(0xFF064E3B),
            onTertiaryContainer: const Color(0xFFA7F3D0),
            error: const Color(0xFFF87171),
            onError: const Color(0xFF450A0A),
            errorContainer: const Color(0xFF7F1D1D),
            onErrorContainer: const Color(0xFFFECACA),
            surface: const Color(0xFF0F172A),
            surfaceContainerLowest: const Color(0xFF0B1120),
            surfaceContainerLow: const Color(0xFF1E293B),
            surfaceContainer: const Color(0xFF263348),
            surfaceContainerHigh: const Color(0xFF334155),
            surfaceContainerHighest: const Color(0xFF3E4C63),
            onSurface: const Color(0xFFF8FAFC),
            onSurfaceVariant: const Color(0xFF94A3B8),
            outline: const Color(0xFF64748B),
            outlineVariant: const Color(0xFF334155),
            inverseSurface: const Color(0xFFF8FAFC),
            onInverseSurface: const Color(0xFF0F172A),
          )
        : baseScheme.copyWith(
            primary: brandBlue,
            onPrimary: Colors.white,
            primaryContainer: brandBlueSoft,
            onPrimaryContainer: const Color(0xFF1D4ED8),
            secondary: const Color(0xFF475569),
            onSecondary: Colors.white,
            secondaryContainer: brandBlueSoft,
            onSecondaryContainer: const Color(0xFF1D4ED8),
            tertiary: successGreen,
            onTertiary: Colors.white,
            tertiaryContainer: successSoft,
            onTertiaryContainer: successGreen,
            error: dangerRed,
            onError: Colors.white,
            errorContainer: dangerSoft,
            onErrorContainer: dangerRed,
            surface: const Color(0xFFF8FAFC),
            surfaceContainerLowest: Colors.white,
            surfaceContainerLow: Colors.white,
            surfaceContainer: const Color(0xFFF1F5F9),
            surfaceContainerHigh: const Color(0xFFE2E8F0),
            surfaceContainerHighest: const Color(0xFFCBD5E1),
            onSurface: const Color(0xFF0F172A),
            onSurfaceVariant: const Color(0xFF64748B),
            outline: const Color(0xFF94A3B8),
            outlineVariant: const Color(0xFFE2E8F0),
            inverseSurface: const Color(0xFF0F172A),
            onInverseSurface: const Color(0xFFF8FAFC),
          );

    final baseText = GoogleFonts.plusJakartaSansTextTheme(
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
        shape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
        titleTextStyle: GoogleFonts.plusJakartaSans(
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: GoogleFonts.plusJakartaSans(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          foregroundColor: scheme.onSurface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          side: BorderSide(color: scheme.outlineVariant),
          textStyle: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? scheme.surfaceContainer : Colors.white,
        hintStyle: GoogleFonts.plusJakartaSans(color: scheme.onSurfaceVariant, fontSize: 14),
        labelStyle: GoogleFonts.plusJakartaSans(color: scheme.onSurfaceVariant, fontSize: 14),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.primary, width: 1.8),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? scheme.surfaceContainer : Colors.white,
        selectedColor: scheme.primaryContainer,
        checkmarkColor: scheme.onPrimaryContainer,
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant),
        labelStyle: GoogleFonts.plusJakartaSans(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: scheme.onSurface,
        ),
        secondaryLabelStyle: GoogleFonts.plusJakartaSans(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: scheme.onPrimaryContainer,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        elevation: 0,
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: scheme.primary, size: 22);
          }
          return IconThemeData(color: scheme.onSurfaceVariant, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: scheme.primary,
            );
          }
          return GoogleFonts.plusJakartaSans(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: scheme.onSurfaceVariant,
          );
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: GoogleFonts.plusJakartaSans(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
        contentTextStyle: GoogleFonts.plusJakartaSans(
          fontSize: 13.5,
          color: scheme.onSurfaceVariant,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: GoogleFonts.plusJakartaSans(
          color: scheme.onInverseSurface,
          fontSize: 13,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  static Color warningBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF451A03)
          : warningSoft;

  static Color warningFg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFFFCD34D)
          : warningAmber;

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
