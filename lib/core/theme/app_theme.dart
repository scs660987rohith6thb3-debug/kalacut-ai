import 'package:flutter/material.dart';
import '../constants/app_constants.dart';

/// Restrained, human-designed dark NLE studio palette inspired by
/// DaVinci Resolve, Adobe Premiere Pro, and LumaFusion.
/// Deep charcoal tonal hierarchy (not pure black everywhere), one restrained amber accent,
/// semantic status colors only, subtle 1px dividers, compact 6–8px corner radii.
class AppColors {
  AppColors._();

  // Deep charcoal tonal layers
  static const Color bg = Color(0xFF111317);
  static const Color surface = Color(0xFF171A20);
  static const Color surfaceElevated = Color(0xFF1E222A);
  static const Color surfaceHigh = Color(0xFF262B35);
  static const Color border = Color(0xFF2C323E);
  static const Color borderStrong = Color(0xFF3A4252);

  // Neutral typography
  static const Color textPrimary = Color(0xFFECEEF2);
  static const Color textSecondary = Color(0xFF9EA6B4);
  static const Color textMuted = Color(0xFF6E7787);

  // Single restrained primary editing accent + semantic status colors only
  static const Color amber = Color(0xFFD9923B); // Primary accent, playhead, active selection
  static const Color amberSoft = Color(0xFF2A2218);
  static const Color cyan = Color(0xFF4BA3C7); // Caption lane
  static const Color violet = Color(0xFF8B82C4); // Adjustment / FX lane
  static const Color emerald = Color(0xFF3FA37C); // Dialogue protection / Ready / Saved
  static const Color rose = Color(0xFFD45B6E); // Error / Mute / Destructive
  static const Color blue = Color(0xFF5A89C4); // Main video lane
  static const Color orange = Color(0xFFC4824E); // Overlay / B-Roll lane
  static const Color teal = Color(0xFF46A39B); // Music lane
  static const Color pink = Color(0xFFBC7496); // SFX lane
}

class AppTypography {
  AppTypography._();

  static const TextStyle tabularTimecode = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
    fontFeatures: [FontFeature.tabularFigures()],
    letterSpacing: 0.2,
  );

  static const TextStyle sectionHeader = TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.7,
    color: AppColors.textMuted,
  );

  static const TextStyle panelTitle = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
    letterSpacing: -0.1,
  );
}

class AppSpacing {
  AppSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double radiusSm = 6;
  static const double radiusMd = 8;
}

class AppTheme {
  AppTheme._();

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: AppColors.amber,
      onPrimary: Color(0xFF140D04),
      secondary: AppColors.cyan,
      onSecondary: Color(0xFF06161E),
      tertiary: AppColors.violet,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      error: AppColors.rose,
      outline: AppColors.border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.bg,
      fontFamilyFallback: const [AppConstants.teluguFontFamily],
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 48,
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          fontFamilyFallback: [AppConstants.teluguFontFamily],
        ),
        shape: Border(bottom: BorderSide(color: AppColors.border, width: 1)),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surfaceElevated,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surfaceElevated,
        selectedColor: AppColors.amber.withValues(alpha: 0.16),
        side: const BorderSide(color: AppColors.border),
        labelStyle: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          fontFamilyFallback: [AppConstants.teluguFontFamily],
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.amber,
        inactiveTrackColor: AppColors.surfaceHigh,
        thumbColor: AppColors.textPrimary,
        overlayColor: AppColors.amber.withValues(alpha: 0.14),
        trackHeight: 2.0,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.amber,
          foregroundColor: const Color(0xFF140D04),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          side: const BorderSide(color: AppColors.borderStrong),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.textSecondary,
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.bg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(color: AppColors.amber, width: 1.2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceHigh,
        contentTextStyle: const TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          side: const BorderSide(color: AppColors.borderStrong),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
        ),
      ),
    );
  }
}
