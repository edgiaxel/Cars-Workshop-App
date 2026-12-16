import 'package:flutter/material.dart';

/// Central color palette for PitMate.
///
/// Edit hex values here to retheme buttons, backgrounds, cards, text, and status
/// badges across all screens (Admin, Mechanic, and Customer) in one place.
class AppColors {
  const AppColors._();

  // Brand accent colors (used for primary buttons, active nav bars, and badges)
  static const Color racingRed = Color(0xFFB2221C);
  static const Color accentRed = Color(0xFFE5483B);
  static const Color accentRedHover = Color(0xFFC9362B);

  // Dark neutral shades (used for headers, secondary buttons, and dark UI accents)
  static const Color graphitePrimary = Color(0xFF17191C);
  static const Color graphiteSecondary = Color(0xFF24282D);

  // Page scaffold backgrounds (behind cards)
  static const Color backgroundLight = Color(0xFFF4F5F6);
  static const Color backgroundDark = Color(0xFF0F1419);

  // Card, sidebar, and container surfaces
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceDark = Color(0xFF1B2025);
  static const Color surfaceElevatedLight = Color(0xFFECEEF0); // Inputs, active nav item
  static const Color surfaceElevatedDark = Color(0xFF242B32);
  static const Color surfaceContainerLight = Color(0xFFE9EEF8); // Highlighted callouts
  static const Color surfaceContainerDark = Color(0xFF252A30);

  // Borders and 1px card/divider outlines
  static const Color borderLight = Color(0xFFDFE2E5);
  static const Color borderDark = Color(0xFF30353B);
  static const Color borderStrongLight = Color(0xFFB0B7BF);
  static const Color borderStrongDark = Color(0xFF46515B);

  // Text hierarchy (primary titles, secondary subtitles, muted captions)
  static const Color textPrimaryLight = Color(0xFF17191C);
  static const Color textPrimaryDark = Color(0xFFF1F3F5);
  static const Color textSecondaryLight = Color(0xFF737982);
  static const Color textSecondaryDark = Color(0xFFA5ADB6);
  static const Color textMutedLight = Color(0xFF9BA1A8);
  static const Color textMutedDark = Color(0xFF7D8791);

  // Semantic status colors (used by StatusBadge, alerts, and progress indicators)
  static const Color success = Color(0xFF25845A);
  static const Color successDark = Color(0xFF55B889);
  static const Color warning = Color(0xFFD28A26);
  static const Color warningDark = Color(0xFFE6B45A);
  static const Color danger = Color(0xFFD44343);
  static const Color dangerDark = Color(0xFFF07171);
  static const Color info = Color(0xFF3479B8);
  static const Color infoDark = Color(0xFF72A9DE);

  // High-contrast license plate tag colors
  static const Color plateBackground = Color(0xFFE8EAED);
  static const Color plateText = Color(0xFF17191C);
}
