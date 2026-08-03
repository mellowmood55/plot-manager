/// Helpers for partial-payment “complete balance by” promise dates.
class PromiseDateWindow {
  PromiseDateWindow._();

  /// Canonical month due day (rent must be paid by the 5th).
  static const dueDayOfMonth = 5;

  /// End of the third week of the month.
  static const week3EndDay = 21;

  /// Returns selectable calendar dates (date-only, local) for a promise,
  /// or an empty list when partial payments must be closed.
  ///
  /// Intersection of:
  /// - [today+7 … today+14]
  /// - day of month ≤ 21 (for [periodYear]/[periodMonth])
  /// - if today is after the 5th of the period month: day ≤ 12
  static List<DateTime> allowedDates({
    required DateTime today,
    required int periodYear,
    required int periodMonth,
  }) {
    final startOfToday = DateTime(today.year, today.month, today.day);
    final earliest = startOfToday.add(const Duration(days: 7));
    final latestBySpan = startOfToday.add(const Duration(days: 14));

    final week3Cap = DateTime(periodYear, periodMonth, week3EndDay);
    var latest = latestBySpan.isBefore(week3Cap) ? latestBySpan : week3Cap;

    final afterFifth = startOfToday.isAfter(
      DateTime(periodYear, periodMonth, dueDayOfMonth),
    );
    if (afterFifth) {
      final twelfth = DateTime(periodYear, periodMonth, 12);
      if (twelfth.isBefore(latest)) latest = twelfth;
    }

    if (earliest.isAfter(latest)) return const [];

    final out = <DateTime>[];
    for (var d = earliest;
        !d.isAfter(latest);
        d = d.add(const Duration(days: 1))) {
      if (d.year == periodYear &&
          d.month == periodMonth &&
          d.day <= week3EndDay) {
        out.add(DateTime(d.year, d.month, d.day));
      } else if (d.year != periodYear || d.month != periodMonth) {
        // Promise must stay in the rent period month and ≤ day 21.
        continue;
      }
    }
    return out;
  }

  static String formatIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
