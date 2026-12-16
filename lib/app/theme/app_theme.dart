import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

/// Material 3 Themes for PitMate (Light & Dark).
///
/// Both themes share one builder ([_buildTheme]) so changing button shapes,
/// card borders, input padding, or typography applies to Light and Dark mode at once.
class AppTheme {
  const AppTheme._();

  static ThemeData get lightTheme => _buildTheme(
        colorScheme: ColorScheme(
          brightness: Brightness.light,
          primary: AppColors.racingRed,
          onPrimary: Colors.white,
          primaryContainer: AppColors.accentRed,
          onPrimaryContainer: Colors.white,
          secondary: AppColors.graphitePrimary,
          onSecondary: Colors.white,
          secondaryContainer: AppColors.surfaceElevatedLight,
          onSecondaryContainer: AppColors.textPrimaryLight,
          tertiary: AppColors.graphiteSecondary,
          onTertiary: Colors.white,
          error: AppColors.danger,
          onError: Colors.white,
          errorContainer: const Color(0xFFFFDAD6),
          onErrorContainer: const Color(0xFF93000A),
          surface: AppColors.surfaceLight,
          onSurface: AppColors.textPrimaryLight,
          outline: AppColors.borderLight,
          outlineVariant: AppColors.borderStrongLight,
          shadow: Colors.black.withValues(alpha: 0.05),
        ),
        scaffoldBg: AppColors.backgroundLight,
        surface: AppColors.surfaceLight,
        surfaceElevated: AppColors.surfaceElevatedLight,
        border: AppColors.borderLight,
        textPrimary: AppColors.textPrimaryLight,
        textSecondary: AppColors.textSecondaryLight,
        textMuted: AppColors.textMutedLight,
        errorBorderColor: AppColors.danger,
      );

  static ThemeData get darkTheme => _buildTheme(
        colorScheme: ColorScheme(
          brightness: Brightness.dark,
          primary: AppColors.accentRed,
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFF5C0004),
          onPrimaryContainer: const Color(0xFFFFDAD6),
          secondary: const Color(0xFFBFC7D1),
          onSecondary: const Color(0xFF293138),
          secondaryContainer: AppColors.surfaceElevatedDark,
          onSecondaryContainer: AppColors.textPrimaryDark,
          tertiary: const Color(0xFF77DAA8),
          onTertiary: const Color(0xFF003823),
          error: AppColors.dangerDark,
          onError: const Color(0xFF690005),
          errorContainer: const Color(0xFF93000A),
          onErrorContainer: const Color(0xFFFFDAD6),
          surface: AppColors.surfaceDark,
          onSurface: AppColors.textPrimaryDark,
          outline: AppColors.borderDark,
          outlineVariant: AppColors.borderStrongDark,
          shadow: Colors.black.withValues(alpha: 0.3),
        ),
        scaffoldBg: AppColors.backgroundDark,
        surface: AppColors.surfaceDark,
        surfaceElevated: AppColors.surfaceElevatedDark,
        border: AppColors.borderDark,
        textPrimary: AppColors.textPrimaryDark,
        textSecondary: AppColors.textSecondaryDark,
        textMuted: AppColors.textMutedDark,
        errorBorderColor: AppColors.dangerDark,
      );

  /// Shared ThemeData builder used by both [lightTheme] and [darkTheme].
  static ThemeData _buildTheme({
    required ColorScheme colorScheme,
    required Color scaffoldBg,
    required Color surface,
    required Color surfaceElevated,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
    required Color textMuted,
    required Color errorBorderColor,
  }) {
    final inputBorder = OutlineInputBorder(
      borderRadius: AppSpacing.roundedMedium,
      borderSide: BorderSide(color: border, width: 1),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: colorScheme.brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBg,
      cardColor: surface,
      dividerColor: border,
      textTheme: TextTheme(
        displayLarge: AppTypography.displayLarge(color: textPrimary),
        displayMedium: AppTypography.displayMedium(color: textPrimary),
        headlineLarge: AppTypography.headlineLarge(color: textPrimary),
        headlineMedium: AppTypography.headlineMedium(color: textPrimary),
        headlineSmall: AppTypography.headlineSmall(color: textPrimary),
        titleLarge: AppTypography.headlineSmall(color: textPrimary),
        titleMedium: AppTypography.labelLarge(color: textPrimary),
        titleSmall: AppTypography.labelMedium(color: textPrimary),
        bodyLarge: AppTypography.bodyLarge(color: textPrimary),
        bodyMedium: AppTypography.bodyMedium(color: textPrimary),
        bodySmall: AppTypography.bodySmall(color: textSecondary),
        labelLarge: AppTypography.labelLarge(color: textPrimary),
        labelMedium: AppTypography.labelMedium(color: textSecondary),
        labelSmall: AppTypography.labelSmall(color: textMuted),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 1,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: AppTypography.headlineSmall(color: textPrimary),
        iconTheme: IconThemeData(color: textPrimary),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppSpacing.roundedCard,
          side: BorderSide(color: border, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accentRed,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.space16,
            vertical: AppSpacing.space12,
          ),
          shape: RoundedRectangleBorder(borderRadius: AppSpacing.roundedMedium),
          textStyle: GoogleFonts.barlowCondensed(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: BorderSide(color: border, width: 1),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.space16,
            vertical: AppSpacing.space12,
          ),
          shape: RoundedRectangleBorder(borderRadius: AppSpacing.roundedMedium),
          textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.accentRed,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.space12,
            vertical: AppSpacing.space8,
          ),
          textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceElevated,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.space16,
          vertical: AppSpacing.space12,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: AppSpacing.roundedMedium,
          borderSide: const BorderSide(color: AppColors.accentRed, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppSpacing.roundedMedium,
          borderSide: BorderSide(color: errorBorderColor, width: 1),
        ),
        hintStyle: AppTypography.bodyMedium(color: textMuted),
        labelStyle: AppTypography.bodyMedium(color: textSecondary),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: surface,
        selectedItemColor: AppColors.accentRed,
        unselectedItemColor: textSecondary,
        elevation: 8,
        type: BottomNavigationBarType.fixed,
      ),
    );
  }
}
