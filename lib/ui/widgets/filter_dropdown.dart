import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Compact dropdown that sits next to the filter chips.
class FilterDropdown<T> extends StatelessWidget {
  final String hint;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T?> onChanged;

  const FilterDropdown({
    super.key,
    required this.hint,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.field,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        widthFactor: 1,
        child: DropdownButton<T>(
          // A deleted option must not break the dropdown.
          value: options.containsKey(value) ? value : null,
          underline: const SizedBox.shrink(),
          isDense: true,
          style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
          selectedItemBuilder: (_) => [
            Text(hint),
            for (final label in options.values) Text(label),
          ],
          items: [
            DropdownMenuItem<T>(child: Text('$hint: sin filtro')),
            for (final MapEntry(:key, value: label) in options.entries)
              DropdownMenuItem<T>(value: key, child: Text(label)),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}
