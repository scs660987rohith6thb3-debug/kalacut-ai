import 'package:flutter/material.dart';
import '../constants/app_constants.dart';

/// Restrained, minimal dark NLE studio palette inspired by DaVinci Resolve & Premiere Pro.
/// Zero flashy gradients or glowing effects — optimized for long editing sessions & color accuracy.
class AppColors {
  AppColors._();

  static const Color bg = Color(0xFF0C0E12);
  static const Color surface = Color(0xFF13161C);
  static const Color surfaceElevated = Color(0xFF191D25);
  static const Color surfaceHigh = Color(0xFF222732);
  static const Color border = Color(0xFF282F3C);
  static const Color borderStrong = Color(0xFF394254);

  static const Color textPrimary = Color(0xFFEDEFF4);
  static const Color textSecondary = Color(0xFF9EA8B8);
  static const Color textMuted = Color(0xFF6B7587);

  // Restrained, purposeful editing accents
  static const Color amber = Color(0xFFE89B2D); // Primary CTA, active playhead, selection
  static const Color amberSoft = Color(0xFF2E2212);
  static const Color cyan = Color(0xFF38BDF8); // Captions & speech waveforms
  static const Color violet = Color(0xFFA78BFA); // AI Director & effects
  static const Color emerald = Color(0xFF34D399); // Protected audio & saved state
  static const Color rose = Color(0xFFF43F5E); // Destructive / mute / cancel
  static const Color blue = Color(0xFF60A5FA); // Main video track
  static const Color orange = Color(0xFFFB923C); // Overlay / B-roll track
  static const Color teal = Color(0xFF2DD4BF); // Music / BGM track
  static const Color pink = Color(0xFFF472B6); // SFX track
}

class AppTheme {
  AppTheme._();

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: AppColors.amber,
      onPrimary: Color(0xFF140D02),
      secondary: AppColors.cyan,
      onSecondary: Color(0xFF031521),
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
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 16.5,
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
          borderRadius: BorderRadius.circular(10),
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
          fontSize: 12,
          fontWeight: FontWeight.w500,
          fontFamilyFallback: [AppConstants.teluguFontFamily],
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.amber,
        inactiveTrackColor: AppColors.surfaceHigh,
        thumbColor: AppColors.amber,
        overlayColor: AppColors.amber.withValues(alpha: 0.14),
        trackHeight: 2.5,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.amber,
          foregroundColor: const Color(0xFF140D02),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          side: const BorderSide(color: AppColors.borderStrong),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.textSecondary,
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: const BorderSide(color: AppColors.amber, width: 1.4),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceHigh,
        contentTextStyle: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.borderStrong),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
      ),
    );
  }
}
