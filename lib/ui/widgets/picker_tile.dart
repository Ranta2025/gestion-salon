import 'package:flutter/material.dart';

import '../../core/utils/date_helpers.dart';

/// Tappable field that opens a picker (date, time…). Looks like a text field.
class PickerTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  const PickerTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16),
        ),
      ),
    );
  }
}

/// Date and time of a record, side by side. [firstDate] limits the calendar,
/// but never beyond [value]: a stored date always has to be valid.
class DateTimeFields extends StatelessWidget {
  final DateTime value;
  final DateTime? firstDate;
  final ValueChanged<DateTime> onChanged;

  const DateTimeFields({
    super.key,
    required this.value,
    required this.onChanged,
    this.firstDate,
  });

  Future<void> _pickDate(BuildContext context) async {
    final first = firstDate ?? DateTime(2020);
    final picked = await showDatePicker(
      context: context,
      initialDate: value,
      firstDate: value.isBefore(first) ? value : first,
      lastDate: DateTime(2100),
      locale: const Locale('es'),
    );
    if (picked == null) return;
    onChanged(
      DateTime(
        picked.year,
        picked.month,
        picked.day,
        value.hour,
        value.minute,
      ),
    );
  }

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(value),
    );
    if (picked == null) return;
    onChanged(
      DateTime(
        value.year,
        value.month,
        value.day,
        picked.hour,
        picked.minute,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: PickerTile(
            icon: Icons.calendar_today_outlined,
            label: 'Fecha',
            value: DateHelpers.relativeDay(value),
            onTap: () => _pickDate(context),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: PickerTile(
            icon: Icons.access_time,
            label: 'Hora',
            value: DateHelpers.humanTime(value),
            onTap: () => _pickTime(context),
          ),
        ),
      ],
    );
  }
}
