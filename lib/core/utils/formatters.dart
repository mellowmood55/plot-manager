import 'package:intl/intl.dart';

final kesFormat = NumberFormat.currency(
  locale: 'en_KE',
  symbol: 'KES ',
  decimalDigits: 0,
);

String formatKes(num value) => kesFormat.format(value);

String monthLabel(int year, int month) {
  return DateFormat.yMMMM().format(DateTime(year, month));
}
