import 'package:flutter/material.dart';

/// One complete set of colors. Widgets read it with `context.colors`, so
/// choosing another palette repaints the whole app.
///
/// In every palette green reads as "money in", red as "money out" and one
/// accent carries the brand. The `*Deep` tones are the ones used for text and
/// icons and keep at least 4.5:1 contrast on [card]; the lighter ones are only
/// for fills (charts, tints).
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  /// Stored in the preferences and known by the Android side, which has one
  /// launcher icon and one native splash per palette.
  final String id;
  final String name;

  final Color background;
  final Color card;
  final Color line;
  final Color field;

  final Color income;
  final Color incomeDeep;
  final Color expense;
  final Color expenseDeep;

  final Color accent;
  final Color accentDeep;

  /// Main buttons, and what is written on them.
  final Color button;
  final Color onButton;

  final Color goal;
  final Color goalDeep;

  final Color textPrimary;
  final Color textSecondary;

  /// Splash and icon: the flat color of the native splash, the gradient over
  /// it, what is written on top and the mark. Same tones as tool/icon/mark.py.
  final Color brand;
  final List<Color> brandGradient;
  final Color onBrand;
  final String brandMark;

  /// Rotation used for "expenses by category" pie sections.
  final List<Color> categories;

  const AppPalette({
    required this.id,
    required this.name,
    required this.background,
    required this.card,
    required this.line,
    required this.field,
    required this.income,
    required this.incomeDeep,
    required this.expense,
    required this.expenseDeep,
    required this.accent,
    required this.accentDeep,
    required this.button,
    required this.onButton,
    required this.goal,
    required this.goalDeep,
    required this.textPrimary,
    required this.textSecondary,
    required this.brand,
    required this.brandGradient,
    required this.onBrand,
    required this.brandMark,
    required this.categories,
  });

  static const AppPalette petrol = AppPalette(
    id: 'petrol',
    name: 'Petróleo',
    background: Color(0xFFF5F6F5),
    card: Colors.white,
    line: Color(0xFFE3E7E6),
    field: Color(0xFFECEFEE),
    income: Color(0xFF4DB08E),
    incomeDeep: Color(0xFF1B7358),
    expense: Color(0xFFE58A84),
    expenseDeep: Color(0xFFB23A3F),
    accent: Color(0xFFCFE3E6),
    accentDeep: Color(0xFF1F5C66),
    button: Color(0xFF1F5C66),
    onButton: Colors.white,
    goal: Color(0xFFE0A93B),
    goalDeep: Color(0xFF7A5600),
    textPrimary: Color(0xFF1D2426),
    textSecondary: Color(0xFF5E696C),
    brand: Color(0xFF1F5C66),
    brandGradient: [Color(0xFF2C7682), Color(0xFF174850)],
    onBrand: Colors.white,
    brandMark: 'assets/icon/splash_mark.png',
    categories: [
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
    ],
  );

  /// Pink and lavender. The fills are pastel and the text over them is plum:
  /// pastel text on white could not be read.
  static const AppPalette pastel = AppPalette(
    id: 'pastel',
    name: 'Pastel',
    background: Color(0xFFFFF6FA),
    card: Colors.white,
    line: Color(0xFFF4E1EB),
    field: Color(0xFFFBECF3),
    income: Color(0xFFA6DCC3),
    incomeDeep: Color(0xFF2A6B54),
    expense: Color(0xFFF8B4B8),
    expenseDeep: Color(0xFFA8364F),
    accent: Color(0xFFE6DAF8),
    accentDeep: Color(0xFF7D3C70),
    button: Color(0xFFF7BCD6),
    onButton: Color(0xFF54214A),
    goal: Color(0xFFF6D08A),
    goalDeep: Color(0xFF7A5200),
    textPrimary: Color(0xFF3A2436),
    textSecondary: Color(0xFF75596E),
    brand: Color(0xFFE6C6EB),
    brandGradient: [Color(0xFFFBCFE2), Color(0xFFCDBCF3)],
    onBrand: Color(0xFF6B3060),
    brandMark: 'assets/icon/pastel/splash_mark.png',
    categories: [
      Color(0xFFF7BCD6),
      Color(0xFFCDBCF3),
      Color(0xFFA6DCC3),
      Color(0xFFF6D08A),
      Color(0xFFACD0F2),
      Color(0xFFF9C3A9),
      Color(0xFFD59CC4),
      Color(0xFFCFE0A0),
      Color(0xFF93CFD6),
      Color(0xFFD8C6CF),
    ],
  );

  static const List<AppPalette> values = [petrol, pastel];

  static AppPalette byId(String? id) =>
      values.firstWhere((palette) => palette.id == id, orElse: () => petrol);

  Color category(int index) => categories[index % categories.length];

  @override
  AppPalette copyWith() => this;

  /// The colors change at once: a half-way palette has no name nor contrast
  /// guarantee.
  @override
  AppPalette lerp(AppPalette? other, double t) =>
      t < 0.5 ? this : other ?? this;
}

extension AppPaletteContext on BuildContext {
  AppPalette get colors => Theme.of(this).extension<AppPalette>()!;
}
