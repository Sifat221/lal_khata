import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Typography and Material theme for Lal Khata.
///
/// Uses bundled offline TTF fonts from `assets/fonts/`:
/// - `TiroBangla` for ledger headings, descriptions, and numbers
/// - `HindSiliguri` for UI labels, buttons, and metadata
abstract final class AppTheme {
  static const String ledgerFontFamily = 'TiroBangla';
  static const String uiFontFamily = 'HindSiliguri';

  static TextStyle ledgerText({
    double fontSize = 16,
    FontWeight fontWeight = FontWeight.w400,
    Color color = AppColors.ink,
    FontStyle fontStyle = FontStyle.normal,
    double? height,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: ledgerFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      fontStyle: fontStyle,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle uiText({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w500,
    Color color = AppColors.ink,
    double? height,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: uiFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static ThemeData build() {
    final baseUi = TextTheme(
      displayLarge: ledgerText(fontSize: 42, color: AppColors.gold),
      headlineMedium: ledgerText(fontSize: 24, color: AppColors.ink),
      titleLarge: ledgerText(fontSize: 20, color: AppColors.ink),
      titleMedium: uiText(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
      ),
      bodyLarge: uiText(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        color: AppColors.ink,
      ),
      bodyMedium: uiText(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: AppColors.ink,
      ),
      bodySmall: uiText(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: AppColors.muted,
      ),
      labelLarge: uiText(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
      ),
      labelSmall: uiText(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: AppColors.muted,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: uiFontFamily,
      scaffoldBackgroundColor: AppColors.paper,
      colorScheme: const ColorScheme.light(
        primary: AppColors.maroon,
        onPrimary: AppColors.goldLight,
        secondary: AppColors.ink,
        onSecondary: AppColors.paperWhite,
        surface: AppColors.paper,
        onSurface: AppColors.ink,
        error: AppColors.khoroch,
        onError: AppColors.paperWhite,
        outline: AppColors.border,
      ),
      textTheme: baseUi,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.maroon,
        foregroundColor: AppColors.gold,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: ledgerText(
          fontSize: 22,
          fontWeight: FontWeight.w400,
          color: AppColors.gold,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.maroonDark,
        contentTextStyle: uiText(
          fontSize: 14,
          color: AppColors.paperWhite,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: AppColors.gold,
        behavior: SnackBarBehavior.floating,
      ),
      inputDecorationTheme: InputDecorationTheme(
        labelStyle: uiText(fontSize: 13, color: AppColors.muted),
        hintStyle: uiText(
          fontSize: 15,
          color: AppColors.muted.withValues(alpha: 0.6),
          fontWeight: FontWeight.w400,
        ),
        enabledBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: AppColors.border, width: 1.5),
        ),
        focusedBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: AppColors.ink, width: 2),
        ),
      ),
      dividerColor: AppColors.ruleTan,
    );
  }
}
