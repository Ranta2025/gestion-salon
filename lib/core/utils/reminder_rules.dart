import 'package:intl/intl.dart';

import 'date_helpers.dart';

/// Days before the appointment the client is written to.
const int reminderDays = 2;

/// When the reminder of an appointment goes out: same time of day,
/// [reminderDays] calendar days before. Not a [Duration], so 9:00 stays 9:00
/// when the clock changes in between.
DateTime reminderTimeFor(DateTime appointment) => DateTime(
  appointment.year,
  appointment.month,
  appointment.day - reminderDays,
  appointment.hour,
  appointment.minute,
  appointment.second,
);

/// Appointments up to this moment are already due for their reminder at [now].
DateTime reminderHorizon(DateTime now) => DateTime(
  now.year,
  now.month,
  now.day + reminderDays,
  now.hour,
  now.minute,
  now.second,
);

/// Every client is in Cuba: people type the 8 digits and nothing else.
const String countryCode = '53';

/// The 8 digits of a Cuban number, or null if [phone] isn't one. Accepts how
/// numbers were typed before (spaces, dashes, +53). None starts with 0 or 1,
/// unlike what is left of a number of the area code 530 of the United States.
String? cubanDigits(String? phone) {
  var digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.length > 8) digits = digits.replaceFirst(RegExp('^(00)?53'), '');
  return RegExp(r'^[2-9]\d{7}$').hasMatch(digits) ? digits : null;
}

/// The message sent to the client. The words in braces are replaced.
abstract final class ReminderTemplate {
  static const String initial =
      'Holis, quiero confirmar tu cita del {fecha} a las {hora}';

  /// What can be inserted, with the name shown on its button.
  static const Map<String, String> fields = {
    '{nombre}': 'Nombre',
    '{fecha}': 'Fecha',
    '{hora}': 'Hora',
  };

  static final DateFormat _date = DateFormat("EEEE d 'de' MMMM", 'es');

  static String render(
    String template, {
    required String name,
    required DateTime dateTime,
  }) {
    final values = {
      '{nombre}': name.trim(),
      '{fecha}': _date.format(dateTime),
      '{hora}': DateHelpers.humanTime(dateTime),
    };
    // In one pass, so a name with braces is not replaced again.
    return template.replaceAllMapped(
      RegExp(values.keys.map(RegExp.escape).join('|'), caseSensitive: false),
      (match) => values[match[0]!.toLowerCase()]!,
    );
  }
}
