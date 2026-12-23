import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../state/settings_controller.dart';

/// The palettes side by side, each one drawn with its own colors.
class PalettePicker extends StatelessWidget {
  const PalettePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<SettingsController>();
    return Row(
      children: [
        for (final palette in AppPalette.values) ...[
          if (palette != AppPalette.values.first) const SizedBox(width: 12),
          Expanded(
            child: _PaletteOption(
              palette: palette,
              selected: palette == controller.palette,
              onTap: () => controller.setPalette(palette),
            ),
          ),
        ],
      ],
    );
  }
}

class _PaletteOption extends StatelessWidget {
  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;

  const _PaletteOption({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Colores ${palette.name}',
      excludeSemantics: true,
      child: Material(
        color: palette.background,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? palette.accentDeep : context.colors.line,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: palette.brandGradient,
                    ),
                  ),
                  child: Image.asset(palette.brandMark, height: 44),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final color in [
                      palette.button,
                      palette.accent,
                      palette.income,
                      palette.expense,
                      palette.goal,
                    ])
                      Container(
                        width: 14,
                        height: 14,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        palette.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    if (selected)
                      Icon(
                        Icons.check_circle,
                        size: 20,
                        color: palette.accentDeep,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
