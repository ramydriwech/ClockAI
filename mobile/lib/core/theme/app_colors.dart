import 'package:flutter/material.dart';

/// ClockAI palette: clinical navy + cyan, with a 6-step CDT severity scale.
class AppColors {
  AppColors._();

  // Brand
  static const Color navy = Color(0xFF0E2A5C);
  static const Color navyDeep = Color(0xFF081A3A);
  static const Color cyan = Color(0xFF00A8C6);
  static const Color cyanSoft = Color(0xFFD6F3F8);

  // Light surfaces
  static const Color background = Color(0xFFF3F7FB);
  static const Color surface = Colors.white;
  static const Color surfaceMuted = Color(0xFFEAF0F6);
  static const Color outline = Color(0xFFDCE4EE);
  static const Color textPrimary = Color(0xFF0F1B2D);
  static const Color textSecondary = Color(0xFF5B6B80);

  // Dark surfaces
  static const Color backgroundDark = Color(0xFF0A1424);
  static const Color surfaceDark = Color(0xFF12213A);
  static const Color surfaceMutedDark = Color(0xFF1A2C4A);
  static const Color outlineDark = Color(0xFF253A5C);

  // Feedback
  static const Color success = Color(0xFF1F9D6B);
  static const Color danger = Color(0xFFD64545);
  static const Color warning = Color(0xFFE8A33D);
  static const Color info = Color(0xFF2F7BE0);

  // SHAP legend (matches the backend overlay)
  static const Color shapSupport = Color(0xFFD63031);
  static const Color shapContradict = Color(0xFF2166AC);

  /// CDT score 0 (severe impairment) ... 5 (cognitively intact).
  static const List<Color> severity = [
    Color(0xFFC0392B), // 0 severe
    Color(0xFFE4572E), // 1 marked
    Color(0xFFEF8A2D), // 2 moderate
    Color(0xFFE6B52E), // 3 mild
    Color(0xFF7DB547), // 4 near normal
    Color(0xFF1F9D6B), // 5 normal
  ];

  static Color forScore(int score) => severity[score.clamp(0, 5)];
}

/// Human-readable labels for the CDT scale.
class Severity {
  Severity._();

  static const List<String> labels = [
    'Severe impairment',
    'Marked impairment',
    'Moderate impairment',
    'Mild impairment',
    'Near normal',
    'Normal',
  ];

  static const List<String> shortLabels = [
    'Severe',
    'Marked',
    'Moderate',
    'Mild',
    'Near normal',
    'Normal',
  ];

  static String label(int score) => labels[score.clamp(0, 5)];
  static String short(int score) => shortLabels[score.clamp(0, 5)];
}
