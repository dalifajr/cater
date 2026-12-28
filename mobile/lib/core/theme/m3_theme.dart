import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// "Tirta Calm" Water-Blue Minimalist Design System — KP-SPAMS Tirta Tama
/// Light (Morning Spring): Kanvas #F2F7FB • Kartu #FFFFFF • Biru Mata Air #0369A1 • Aksen #0284C7 • Border #CFE1EE
/// Dark  (Deep Ocean):     Kanvas #08131F • Kartu #0F2032 • Aqua #38BDF8 • Border #223F5C (WCAG AA+)
class M3Theme {
  M3Theme._();

  static const Color brandBlue = Color(0xFF0369A1);
  static const Color waterAccent = Color(0xFF0284C7);
  static const Color waterLight = Color(0xFF38BDF8);
  static const Color brandBlueSoft = Color(0xFFE0F2FE);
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
            primary: waterLight,
            onPrimary: const Color(0xFF06253A),
            primaryContainer: const Color(0xFF12334D),
            onPrimaryContainer: const Color(0xFFBAE6FD),
            secondary: const Color(0xFF7DD3FC),
            onSecondary: const Color(0xFF06253A),
            secondaryContainer: const Color(0xFF132940),
            onSecondaryContainer: const Color(0xFFE0F2FE),
            tertiary: const Color(0xFF34D399),
            onTertiary: const Color(0xFF064E3B),
            tertiaryContainer: const Color(0xFF083B2E),
            onTertiaryContainer: const Color(0xFFA7F3D0),
            error: const Color(0xFFF87171),
            onError: const Color(0xFF450A0A),
            errorContainer: const Color(0xFF6B1A1F),
            onErrorContainer: const Color(0xFFFECACA),
            surface: const Color(0xFF08131F),
            surfaceContainerLowest: const Color(0xFF050D17),
            surfaceContainerLow: const Color(0xFF0F2032),
            surfaceContainer: const Color(0xFF132940),
            surfaceContainerHigh: const Color(0xFF1B3550),
            surfaceContainerHighest: const Color(0xFF223F5C),
            onSurface: const Color(0xFFEEF6FC),
            onSurfaceVariant: const Color(0xFF7FA2BF),
            outline: const Color(0xFF4A6B88),
            outlineVariant: const Color(0xFF223F5C),
            inverseSurface: const Color(0xFFEEF6FC),
            onInverseSurface: const Color(0xFF08131F),
          )
        : baseScheme.copyWith(
            primary: brandBlue,
            onPrimary: Colors.white,
            primaryContainer: brandBlueSoft,
            onPrimaryContainer: const Color(0xFF075985),
            secondary: waterAccent,
            onSecondary: Colors.white,
            secondaryContainer: brandBlueSoft,
            onSecondaryContainer: const Color(0xFF075985),
            tertiary: successGreen,
            onTertiary: Colors.white,
            tertiaryContainer: successSoft,
            onTertiaryContainer: successGreen,
            error: dangerRed,
            onError: Colors.white,
            errorContainer: dangerSoft,
            onErrorContainer: dangerRed,
            surface: const Color(0xFFF2F7FB),
            surfaceContainerLowest: Colors.white,
            surfaceContainerLow: Colors.white,
            surfaceContainer: const Color(0xFFEBF4FA),
            surfaceContainerHigh: const Color(0xFFDFEEF8),
            surfaceContainerHighest: const Color(0xFFCFE1EE),
            onSurface: const Color(0xFF0B2239),
            onSurfaceVariant: const Color(0xFF557189),
            outline: const Color(0xFF84A4BC),
            outlineVariant: const Color(0xFFCFE1EE),
            inverseSurface: const Color(0xFF0B2239),
            onInverseSurface: const Color(0xFFF2F7FB),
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
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: GoogleFonts.plusJakartaSans(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          foregroundColor: scheme.onSurface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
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
        indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: scheme.onPrimaryContainer, size: 22);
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
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: scheme.outline.withValues(alpha: 0.55),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: GoogleFonts.plusJakartaSans(
          color: scheme.onInverseSurface,
          fontSize: 13,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  static Color warningBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF422006)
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
