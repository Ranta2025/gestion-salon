import 'package:flutter/material.dart';

/// Design system for Gestión Salón.
///
/// Palette rationale: green reads as "money in", red as "money out" and a
/// petrol blue is the single brand accent. The `*Deep` tones are the ones
/// used for text and icons and keep at least 4.5:1 contrast on white; the
/// lighter ones are only for fills (charts, tints).
class AppColors {
  AppColors._();

  static const Color background = Color(0xFFF5F6F5);
  static const Color card = Colors.white;
  static const Color line = Color(0xFFE3E7E6);
  static const Color field = Color(0xFFECEFEE);

  static const Color income = Color(0xFF4DB08E);
  static const Color incomeDeep = Color(0xFF1B7358);

  static const Color expense = Color(0xFFE58A84);
  static const Color expenseDeep = Color(0xFFB23A3F);

  static const Color accent = Color(0xFFCFE3E6);
  static const Color accentDeep = Color(0xFF1F5C66);

  /// Same tones as the app icon (tool/icon/mark.py).
  static const List<Color> brandGradient = [
    Color(0xFF2C7682),
    Color(0xFF174850),
  ];

  static const Color goal = Color(0xFFE0A93B);
  static const Color goalDeep = Color(0xFF7A5600);
  static const Color info = Color(0xFF5B9BC4);
  static const Color infoDeep = Color(0xFF1D5F8A);

  static const Color textPrimary = Color(0xFF1D2426);
  static const Color textSecondary = Color(0xFF5E696C);

  /// Rotation used for "expenses by category" pie sections.
  static const List<Color> categoryPalette = [
    Color(0xFF1F5C66),
    Color(0xFFE0A93B),
    Color(0xFF4DB08E),
    Color(0xFFE58A84),
    Color(0xFF5B9BC4),
    Color(0xFFC77B4A),
    Color(0xFF8FA6A8),
    Color(0xFFA9BF5A),
    Color(0xFF3B8794),
    Color(0xFFD9C08A),
  ];

  static Color categoryColor(int index) =>
      categoryPalette[index % categoryPalette.length];
}

class AppTheme {
  AppTheme._();

  static ThemeData get light {
    final base = ThemeData.light(useMaterial3: true);
    final text = base.textTheme
        .apply(
          bodyColor: AppColors.textPrimary,
          displayColor: AppColors.textPrimary,
        )
        .copyWith(
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: AppColors.textPrimary,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: AppColors.textPrimary,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            color: AppColors.textPrimary,
          ),
        );
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.background,
      // Background of the dropdown menus.
      canvasColor: AppColors.card,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.accent,
        primary: AppColors.accentDeep,
        secondary: AppColors.incomeDeep,
        surface: AppColors.card,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),
      cardTheme: CardThemeData(
        color: AppColors.card,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.field,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.accentDeep, width: 1.4),
        ),
        hintStyle: const TextStyle(color: AppColors.textSecondary),
        labelStyle: const TextStyle(color: AppColors.textSecondary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accentDeep,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: text.titleMedium,
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.white,
        selectedItemColor: AppColors.accentDeep,
        unselectedItemColor: AppColors.textSecondary,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        selectedLabelStyle: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: TextStyle(fontSize: 11),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.accentDeep,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: AppColors.field,
        selectedColor: AppColors.accent,
        labelStyle: text.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: BorderSide.none,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: AppColors.field,
          foregroundColor: AppColors.textSecondary,
          selectedBackgroundColor: AppColors.card,
          selectedForegroundColor: AppColors.accentDeep,
          side: const BorderSide(color: AppColors.field, width: 3),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(0, 44),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: AppColors.accentDeep),
      dividerTheme: const DividerThemeData(color: AppColors.line, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      textTheme: text,
    );
  }
}
