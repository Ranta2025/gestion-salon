import 'package:flutter/material.dart';

/// Two to four exclusive options side by side. Long labels shrink instead of
/// breaking into two lines.
class SegmentedChoice<T> extends StatelessWidget {
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  const SegmentedChoice({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<T>(
        showSelectedIcon: false,
        segments: [
          for (final MapEntry(key: value, value: label) in options.entries)
            ButtonSegment(
              value: value,
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1),
              ),
            ),
        ],
        selected: {selected},
        onSelectionChanged: (value) => onChanged(value.single),
      ),
    );
  }
}
