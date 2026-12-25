import 'package:material_ui/material_ui.dart';

/// Colours from the approved mockups.
abstract final class AppColors {
  static const accent = Color(0xFF2557D6);
  static const accentDark = Color(0xFF1A3FA0);
  static const accentSoft = Color(0xFFE8EEFC);
  static const ground = Color(0xFFF7F8FA);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE3E6EB);
  static const fieldBorder = Color(0xFFC4CAD3);
  static const text = Color(0xFF1B1F24);
  static const muted = Color(0xFF5B6470);
  static const ok = Color(0xFF1E7A46);
  static const tile = Color(0xFFEEF0F3);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.accent,
    primary: AppColors.accent,
    surface: AppColors.surface,
  );
  OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: c),
      );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.ground,
    dividerColor: AppColors.border,
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: border(AppColors.fieldBorder),
      enabledBorder: border(AppColors.fieldBorder),
      focusedBorder: border(AppColors.accent),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 36),
        foregroundColor: AppColors.text,
        side: const BorderSide(color: AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
  );
}
