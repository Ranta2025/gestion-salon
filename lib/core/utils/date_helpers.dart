import 'package:flutter/material.dart' show DateTimeRange;
import 'package:intl/intl.dart';

// Re-exported so data/state layers that already import this file get the
// Flutter range type without pulling in all of material.dart.
export 'package:flutter/material.dart' show DateTimeRange;

/// Date key helpers. Storage format is ISO-8601 text so SQLite range
/// queries stay simple lexicographic comparisons.
class DateHelpers {
  DateHelpers._();

  static final DateFormat _day = DateFormat('yyyy-MM-dd');
  static final DateFormat _month = DateFormat('yyyy-MM');
  static final DateFormat _dateTime = DateFormat('yyyy-MM-dd HH:mm:ss');

  static String dayKey(DateTime d) => _day.format(d);
  static String monthKey(DateTime d) => _month.format(d);
  static String dateTimeKey(DateTime d) => _dateTime.format(d);

  static DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Monday-first week, matching the most common salon bookkeeping week.
  static DateTimeRange currentWeek([DateTime? now]) {
    final n = startOfDay(now ?? DateTime.now());
    // Calendar arithmetic, not Duration: a day is 23 or 25 hours long when the
    // clock changes, which used to drop the Sunday from that week.
    final monday = n.day - (n.weekday - DateTime.monday);
    return DateTimeRange(
      start: DateTime(n.year, n.month, monday),
      end: DateTime(n.year, n.month, monday + 6),
    );
  }

  static DateTimeRange currentMonth([DateTime? now]) {
    final n = now ?? DateTime.now();
    return DateTimeRange(
      start: DateTime(n.year, n.month, 1),
      end: DateTime(n.year, n.month + 1, 0),
    );
  }

  static DateTimeRange currentYear([DateTime? now]) {
    final n = now ?? DateTime.now();
    return DateTimeRange(start: DateTime(n.year, 1, 1), end: DateTime(n.year, 12, 31));
  }

  // Lazy and reused: lists format one date per row while scrolling, and
  // building a DateFormat costs far more than using it.
  static final DateFormat _humanDate = DateFormat("d 'de' MMMM 'de' y", 'es');
  static final DateFormat _humanShort = DateFormat('d MMM', 'es');
  static final DateFormat _humanTime = DateFormat('HH:mm');
  static final DateFormat _monthLabel = DateFormat('MMM y', 'es');
  static final DateFormat _weekday = DateFormat('EEE d MMM', 'es');

  static String humanDate(DateTime d) => _humanDate.format(d);

  static String humanShort(DateTime d) => _humanShort.format(d);

  /// "Hoy", "Mañana", "Ayer" or e.g. "Vie 4 sep" (with the year when it is
  /// not the current one) — headers of day-grouped lists.
  static String relativeDay(DateTime d, {DateTime? now}) {
    final today = now ?? DateTime.now();
    // UTC so the difference is always a whole number of days.
    final diff = DateTime.utc(d.year, d.month, d.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays;
    if (diff == 0) return 'Hoy';
    if (diff == 1) return 'Mañana';
    if (diff == -1) return 'Ayer';
    final text = _weekday.format(d);
    final year = d.year == today.year ? '' : ' ${d.year}';
    return '${text[0].toUpperCase()}${text.substring(1)}$year';
  }

  static String humanTime(DateTime d) => _humanTime.format(d);

  static String monthLabel(String monthKeyValue) {
    final d = DateTime.parse('$monthKeyValue-01');
    return _monthLabel.format(d);
  }

  static String rangeLabel(DateTimeRange range) {
    final start = range.start;
    final end = range.end;
    final suffix = end.year == DateTime.now().year ? '' : ' ${end.year}';
    if (dayKey(start) == dayKey(end)) return '${humanShort(end)}$suffix';
    final from = start.year == end.year
        ? humanShort(start)
        : '${humanShort(start)} ${start.year}';
    return '$from – ${humanShort(end)}'
        '${start.year == end.year ? suffix : ' ${end.year}'}';
  }
}
