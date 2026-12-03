import 'package:flutter/material.dart';

/// City Clinic colours: the same teal as the staff web app (BLUEPRINT.md 5.7).
/// Status colours are used only for appointment status.
class AppColors {
  AppColors._();

  static const primary = Color(0xFF0F766E);
  static const primaryDark = Color(0xFF0B3B38);
  static const background = Color(0xFFF4F6F8);
  static const surface = Colors.white;
  static const text = Color(0xFF1F2933);
  static const muted = Color(0xFF64748B);
  static const border = Color(0xFFE2E8F0);
  static const danger = Color(0xFFDC2626);
  static const darkBackground = Color(0xFF10191D);
  static const darkSurface = Color(0xFF172328);
  static const darkText = Color(0xFFE5EEEE);
  static const darkMuted = Color(0xFFA4B5BA);
  static const darkBorder = Color(0xFF30434A);

  static const scheduled = Color(0xFF1D4ED8);
  static const completed = Color(0xFF15803D);
  static const cancelled = Color(0xFFDC2626);
  static const noShow = Color(0xFFB45309);
}

/// Spacing scale (8-pt) and the single corner radius.
class AppSpacing {
  AppSpacing._();

  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const radius = 16.0;

  /// Content is centred and capped at this width on tablets.
  static const maxContentWidth = 600.0;
}

class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final background = dark ? AppColors.darkBackground : AppColors.background;
    final surface = dark ? AppColors.darkSurface : AppColors.surface;
    final textColor = dark ? AppColors.darkText : AppColors.text;
    final muted = dark ? AppColors.darkMuted : AppColors.muted;
    final border = dark ? AppColors.darkBorder : AppColors.border;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: brightness,
          primary: AppColors.primary,
          surface: surface,
          error: AppColors.danger,
        ).copyWith(
          onSurface: textColor,
          onSurfaceVariant: muted,
          outline: border,
          outlineVariant: border,
        );
    final radius = BorderRadius.circular(AppSpacing.radius);
    const minButton = Size(64, 52);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: textColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: dark ? 0 : 1,
        shadowColor: Colors.black.withValues(alpha: dark ? 0 : 0.035),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
        errorMaxLines: 3,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: minButton,
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: minButton,
          shape: RoundedRectangleBorder(borderRadius: radius),
          side: BorderSide(color: border),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: AppColors.primary.withValues(alpha: 0.12),
      ),
      dividerTheme: DividerThemeData(color: border, space: 1),
    );
  }
}
