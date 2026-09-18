import 'package:intl/intl.dart';

class DashboardFormatters {
  static final NumberFormat _intFormatter = NumberFormat('#,##,###', 'en_IN');
  static final NumberFormat _decFormatter = NumberFormat('#,##,##0.0', 'en_IN');
  static final NumberFormat _twoDecFormatter = NumberFormat('#,##,##0.00', 'en_IN');

  /// Formats an integer using Indian numbering format (e.g. 318153 -> 3,18,153 or 318,153 standard)
  static String formatNumber(num? value) {
    if (value == null) return '0';
    if (value is int || value == value.roundToDouble()) {
      return _intFormatter.format(value.toInt());
    }
    return _decFormatter.format(value);
  }

  /// Formats currency with ₹ symbol and Lakh / Crore abbreviations when appropriate
  static String formatCurrency(num? value, {bool compact = true}) {
    if (value == null || value == 0) return '₹0';
    final d = value.toDouble();
    if (!compact) {
      return '₹ ${_twoDecFormatter.format(d)}';
    }
    if (d.abs() >= 10000000) {
      return '₹ ${(d / 10000000).toStringAsFixed(2)} Cr';
    } else if (d.abs() >= 100000) {
      return '₹ ${(d / 100000).toStringAsFixed(2)} Lakh';
    } else if (d.abs() >= 1000) {
      return '₹ ${_intFormatter.format(d.toInt())}';
    }
    return '₹ ${d.toStringAsFixed(0)}';
  }

  /// Formats a quantity with unit (e.g. 30000, 'Mtrs' -> '30,000 Mtrs')
  static String formatQuantityWithUnit(num? value, String unit) {
    if (value == null) return '0 $unit';
    final formatted = formatNumber(value);
    if (unit.trim().isEmpty) return formatted;
    return '$formatted $unit';
  }

  /// Formats percentage value with % sign (e.g. 84.56 -> '84.6%')
  static String formatPercentage(num? value, {int decimals = 1}) {
    if (value == null || value.isNaN) return '0.0%';
    return '${value.toStringAsFixed(decimals)}%';
  }

  /// Formats a delta value with sign (+4.8% or -2.1%)
  static String formatDelta(num? delta, {String suffix = '%'}) {
    if (delta == null || delta == 0) return '0$suffix';
    final sign = delta > 0 ? '+' : '';
    return '$sign${formatNumber(delta)}$suffix';
  }

  /// Formats large numbers compactly (e.g. 2064411 -> 2.06M, 30000 -> 30K)
  static String formatCompact(num? value) {
    if (value == null || value == 0) return '0';
    final d = value.toDouble();
    if (d.abs() >= 10000000) {
      return '${(d / 10000000).toStringAsFixed(2)}Cr';
    } else if (d.abs() >= 1000000) {
      return '${(d / 1000000).toStringAsFixed(2)}M';
    } else if (d.abs() >= 100000) {
      return '${(d / 100000).toStringAsFixed(2)}L';
    } else if (d.abs() >= 1000) {
      return '${(d / 1000).toStringAsFixed(1)}K';
    }
    return formatNumber(value);
  }
}
