import 'package:material_ui/material_ui.dart';

import 'potiq_colors.dart';

abstract final class PotiqTheme {
  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: PotiqColors.emerald,
      brightness: Brightness.dark,
    ).copyWith(
      primary: PotiqColors.emerald,
      onPrimary: PotiqColors.canvas,
      secondary: PotiqColors.emeraldSoft,
      onSecondary: PotiqColors.textPrimary,
      surface: PotiqColors.surface,
      onSurface: PotiqColors.textPrimary,
      error: PotiqColors.danger,
      onError: PotiqColors.textPrimary,
      outline: PotiqColors.borderSubtle,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: PotiqColors.canvas,
      canvasColor: PotiqColors.canvas,
      dividerColor: PotiqColors.borderSubtle,
      appBarTheme: const AppBarTheme(
        backgroundColor: PotiqColors.canvas,
        foregroundColor: PotiqColors.textPrimary,
        elevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: PotiqColors.surface,
        indicatorColor: PotiqColors.emeraldSoft,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            color: selected ? PotiqColors.emerald : PotiqColors.textSecondary,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? PotiqColors.emerald : PotiqColors.textSecondary,
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: PotiqColors.emerald,
          foregroundColor: PotiqColors.canvas,
          disabledBackgroundColor: PotiqColors.surfaceRaised,
          disabledForegroundColor: PotiqColors.textDisabled,
          minimumSize: const Size.fromHeight(52),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: PotiqColors.emerald),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: PotiqColors.surfaceRaised,
        labelStyle: const TextStyle(color: PotiqColors.textSecondary),
        hintStyle: const TextStyle(color: PotiqColors.textDisabled),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PotiqColors.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PotiqColors.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PotiqColors.emerald, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PotiqColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PotiqColors.danger, width: 1.5),
        ),
      ),
      cardTheme: CardThemeData(
        color: PotiqColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: PotiqColors.borderSubtle),
        ),
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: PotiqColors.textPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 32,
          height: 1.25,
        ),
        titleLarge: TextStyle(
          color: PotiqColors.textPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 24,
        ),
        titleMedium: TextStyle(
          color: PotiqColors.textPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 18,
        ),
        bodyLarge: TextStyle(color: PotiqColors.textPrimary, fontSize: 16, height: 1.5),
        bodyMedium: TextStyle(color: PotiqColors.textSecondary, fontSize: 14, height: 1.4),
        labelLarge: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    );
  }
}
