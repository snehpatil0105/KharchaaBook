import 'package:intl/intl.dart';

/// Indian Rupee currency formatter (`₹12,850`, `₹1,25,000`, `₹12.8K`).
abstract final class CurrencyFormatter {
  static final NumberFormat _whole = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  static final NumberFormat _decimal = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static String format(double amount, {bool forceDecimals = false}) {
    final abs = amount.abs();
    final hasFraction = (abs - abs.truncateToDouble()).abs() > 0.005;
    final formatted = (forceDecimals || hasFraction)
        ? _decimal.format(abs)
        : _whole.format(abs);
    return amount < 0 ? '-$formatted' : formatted;
  }

  static String formatSigned(double amount, {required bool isCredit}) {
    final prefix = isCredit ? '+' : '-';
    return '$prefix${format(amount.abs())}';
  }

  static String formatCompact(double amount) {
    final abs = amount.abs();
    final sign = amount < 0 ? '-' : '';
    if (abs >= 10000000) {
      return '$sign₹${(abs / 10000000).toStringAsFixed(1)}Cr';
    }
    if (abs >= 100000) {
      return '$sign₹${(abs / 100000).toStringAsFixed(1)}L';
    }
    if (abs >= 1000) {
      return '$sign₹${(abs / 1000).toStringAsFixed(1)}K';
    }
    return '$sign₹${abs.toStringAsFixed(0)}';
  }
}
