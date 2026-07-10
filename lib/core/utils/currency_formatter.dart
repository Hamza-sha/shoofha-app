import 'package:intl/intl.dart';

class CurrencyFormatter {
  /// Formats a number into a localized currency string.
  /// Currently defaults to 'JOD' (د.أ) but can be easily mapped to 
  /// the user's local locale in the future.
  static String format(num price) {
    final format = NumberFormat.simpleCurrency(
      name: 'JOD',
      decimalDigits: price.truncateToDouble() == price ? 0 : 2,
    );
    // simpleCurrency will automatically output the correct symbol
    return format.format(price);
  }
}
