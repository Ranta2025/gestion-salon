import 'package:intl/intl.dart';

/// Money and number formatting. The currency symbol is configurable at
/// runtime (Settings) and defaults to '$'.
class Formatters {
  Formatters._();

  static String currencySymbol = '\$';

  static final NumberFormat _twoDecimals = NumberFormat('#,##0.00', 'es');
  static final NumberFormat _compact = NumberFormat.compact(locale: 'es');

  static String money(num value) =>
      _signed(value, _twoDecimals);

  /// Short form for chart centers and tight spaces, e.g. `$12,5 mil`.
  static String moneyCompact(num value) =>
      _signed(value, _compact);

  /// The sign goes before the symbol: `-$50,00`, not `$-50,00`.
  static String _signed(num value, NumberFormat format) =>
      '${value < 0 ? '-' : ''}$currencySymbol${format.format(value.abs())}';

  /// Reads an amount the way it is written here: `1.500` and `1.500,50` use
  /// the dot for thousands, exactly like [money] prints them, while `12.5` and
  /// `12,50` are decimals. Returns null when the text is not an amount.
  static double? parseAmount(String text) {
    var raw = text.trim().replaceAll(' ', '');
    if (raw.isEmpty) return null;

    final dot = raw.lastIndexOf('.');
    final comma = raw.lastIndexOf(',');
    if (dot >= 0 && comma >= 0) {
      // Both present: the last one is the decimal separator.
      final thousands = dot > comma ? ',' : '.';
      raw = raw.replaceAll(thousands, '').replaceAll(',', '.');
    } else if (RegExp(r'^[1-9]\d{0,2}([.,]\d{3})+$').hasMatch(raw)) {
      // Money has no three-decimal amounts, so groups of three are thousands.
      raw = raw.replaceAll(RegExp('[.,]'), '');
    } else {
      raw = raw.replaceAll(',', '.');
    }
    final value = double.tryParse(raw);
    return value != null && value.isFinite ? value : null;
  }

  /// [value] as the user would type it, to prefill an amount field.
  static String amountInput(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2).replaceAll('.', ',');

  static String percent(num value) => '${value.toStringAsFixed(0)}%';
}
