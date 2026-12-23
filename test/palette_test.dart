import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_salon/core/theme/app_theme.dart';
import 'package:gestion_salon/services/brand_icon.dart';
import 'package:gestion_salon/state/settings_controller.dart';
import 'package:gestion_salon/ui/screens/home_shell.dart';
import 'package:gestion_salon/ui/screens/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';

class _RecordingIcon extends BrandIcon {
  final List<String> applied = [];

  @override
  Future<void> apply(String paletteId) async => applied.add(paletteId);
}

double _contrast(Color a, Color b) {
  final light = a.computeLuminance(), dark = b.computeLuminance();
  final (high, low) = light > dark ? (light, dark) : (dark, light);
  return (high + 0.05) / (low + 0.05);
}

void main() {
  for (final palette in AppPalette.values) {
    test('${palette.name}: every text can be read', () {
      final pairs = {
        'income': (palette.incomeDeep, palette.card),
        'expense': (palette.expenseDeep, palette.card),
        'accent': (palette.accentDeep, palette.card),
        'accent on its fill': (palette.accentDeep, palette.accent),
        'accent on background': (palette.accentDeep, palette.background),
        'goal': (palette.goalDeep, palette.card),
        'button': (palette.onButton, palette.button),
        'primary': (palette.textPrimary, palette.background),
        'secondary': (palette.textSecondary, palette.background),
        'secondary on field': (palette.textSecondary, palette.field),
        'white on income': (Colors.white, palette.incomeDeep),
        'white on expense': (Colors.white, palette.expenseDeep),
        for (final color in palette.brandGradient)
          'splash on $color': (palette.onBrand, color),
      };
      for (final MapEntry(key: name, value: (text, surface))
          in pairs.entries) {
        expect(
          _contrast(text, surface),
          greaterThanOrEqualTo(4.5),
          reason: name,
        );
      }
    });
  }

  test('the palette is remembered and the icon follows it', () async {
    SharedPreferences.setMockInitialValues({});
    final icon = _RecordingIcon();
    final settings = SettingsController(brandIcon: icon);
    await settings.load();
    expect(settings.palette, AppPalette.petrol);

    await settings.setPalette(AppPalette.pastel);
    expect(icon.applied, ['petrol', 'pastel']);

    final restarted = SettingsController(brandIcon: icon);
    await restarted.load();
    expect(restarted.palette, AppPalette.pastel);
    expect(icon.applied.last, 'pastel');
  });

  test('an unknown stored palette falls back to the default', () async {
    SharedPreferences.setMockInitialValues({'palette': 'gone'});
    final settings = SettingsController(brandIcon: _RecordingIcon());
    await settings.load();
    expect(settings.palette, AppPalette.petrol);
  });

  testWidgets('choosing Pastel in Ajustes repaints the whole app',
      (tester) async {
    final db = await tester.runAsync(openTestDatabase);
    addTearDown(() => tester.runAsync(db!.close));
    final app = (await tester.runAsync(AppHarness.create))!;
    await tester.runAsync(app.refreshAll);
    await openApp(tester, app);

    await tester.tap(find.byTooltip('Ajustes'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Colores Pastel'));
    await settle(tester);

    for (final screen in [SettingsScreen, HomeShell]) {
      final element = tester.element(find.byType(screen, skipOffstage: false));
      expect(element.colors, AppPalette.pastel, reason: '$screen');
      expect(
        Theme.of(element).scaffoldBackgroundColor,
        AppPalette.pastel.background,
      );
    }
  });
}
