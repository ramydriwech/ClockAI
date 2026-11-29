import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

class AppTheme {
  AppTheme._();

  static const double radiusSm = 12;
  static const double radiusMd = 16;
  static const double radiusLg = 24;

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final background = isDark ? AppColors.backgroundDark : AppColors.background;
    final surface = isDark ? AppColors.surfaceDark : AppColors.surface;
    final surfaceMuted = isDark ? AppColors.surfaceMutedDark : AppColors.surfaceMuted;
    final outline = isDark ? AppColors.outlineDark : AppColors.outline;
    final onSurface = isDark ? const Color(0xFFE8EEF7) : AppColors.textPrimary;
    final onSurfaceVariant = isDark ? const Color(0xFF9DB0CA) : AppColors.textSecondary;
    final primary = isDark ? AppColors.cyan : AppColors.navy;

    final scheme = ColorScheme.fromSeed(seedColor: AppColors.navy, brightness: brightness).copyWith(
      primary: primary,
      onPrimary: isDark ? AppColors.navyDeep : Colors.white,
      secondary: AppColors.cyan,
      onSecondary: Colors.white,
      surface: surface,
      onSurface: onSurface,
      onSurfaceVariant: onSurfaceVariant,
      surfaceContainerHighest: surfaceMuted,
      surfaceContainerHigh: surfaceMuted,
      surfaceContainer: surface,
      outline: outline,
      outlineVariant: outline,
      error: AppColors.danger,
    );

    final body = GoogleFonts.interTextTheme(ThemeData(brightness: brightness).textTheme);
    TextStyle display(double size, FontWeight weight, {double spacing = -0.3}) =>
        GoogleFonts.plusJakartaSans(fontSize: size, fontWeight: weight, letterSpacing: spacing, color: onSurface);
    final textTheme = body
        .copyWith(
          displaySmall: display(34, FontWeight.w800, spacing: -0.8),
          headlineMedium: display(28, FontWeight.w800, spacing: -0.6),
          headlineSmall: display(22, FontWeight.w700, spacing: -0.4),
          titleLarge: display(19, FontWeight.w700),
          titleMedium: display(16, FontWeight.w700, spacing: -0.1),
          titleSmall: display(14, FontWeight.w700, spacing: 0),
          labelLarge: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
        )
        .apply(bodyColor: onSurface, displayColor: onSurface);

    final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusMd));

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: background,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        iconTheme: IconThemeData(color: onSurface),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          side: BorderSide(color: outline),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          shape: rounded,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          shape: rounded,
          side: BorderSide(color: outline, width: 1.4),
          foregroundColor: onSurface,
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: primary, textStyle: textTheme.labelLarge),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceMuted,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(radiusSm), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(radiusSm), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSm),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.2),
        ),
        labelStyle: TextStyle(color: onSurfaceVariant),
        prefixIconColor: onSurfaceVariant,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: primary,
        secondarySelectedColor: primary,
        labelStyle: textTheme.labelLarge?.copyWith(fontSize: 13),
        secondaryLabelStyle: textTheme.labelLarge?.copyWith(fontSize: 13, color: scheme.onPrimary),
        checkmarkColor: scheme.onPrimary,
        side: BorderSide(color: outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(rounded),
          side: WidgetStatePropertyAll(BorderSide(color: outline)),
          backgroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected)
              ? (isDark ? AppColors.cyan.withValues(alpha: 0.22) : AppColors.cyanSoft)
              : Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled)
              ? onSurfaceVariant.withValues(alpha: 0.5)
              : states.contains(WidgetState.selected)
                  ? (isDark ? Colors.white : AppColors.navy)
                  : onSurface),
          textStyle: WidgetStatePropertyAll(textTheme.labelLarge?.copyWith(fontSize: 14)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: isDark ? AppColors.cyan.withValues(alpha: 0.22) : AppColors.cyanSoft,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStatePropertyAll(textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(radiusLg))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? AppColors.surfaceMutedDark : AppColors.navy,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusSm)),
      ),
      dividerTheme: DividerThemeData(color: outline, space: 1, thickness: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: primary, linearTrackColor: surfaceMuted),
    );
  }

  /// Hero gradient used by the splash, login header and home header.
  static const LinearGradient heroGradient = LinearGradient(
    colors: [AppColors.navyDeep, AppColors.navy, Color(0xFF0B5A85)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
