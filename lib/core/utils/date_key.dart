/// Utilities for ISO date keys (`YYYY-MM-DD`) and month keys (`YYYY-MM`).
abstract final class DateKey {
  /// Formats a [DateTime] into `YYYY-MM-DD` (local date components).
  static String fromDateTime(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Extracts `YYYY-MM` from a [DateTime].
  static String monthFromDateTime(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  /// Extracts `YYYY-MM` from a `YYYY-MM-DD` string.
  static String monthOf(String dateKey) {
    assert(dateKey.length >= 7);
    return dateKey.substring(0, 7);
  }

  /// Parses `YYYY-MM-DD` into a local midnight [DateTime].
  static DateTime parse(String dateKey) {
    final parts = dateKey.split('-');
    if (parts.length != 3) {
      throw FormatException('Invalid date key: $dateKey');
    }
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  /// Parses `YYYY-MM` into the first day of that month.
  static DateTime parseMonth(String monthKey) {
    final parts = monthKey.split('-');
    if (parts.length != 2) {
      throw FormatException('Invalid month key: $monthKey');
    }
    return DateTime(int.parse(parts[0]), int.parse(parts[1]), 1);
  }

  /// Returns `dateKey` shifted by [deltaDays].
  static String shiftDays(String dateKey, int deltaDays) {
    final dt = parse(dateKey);
    return fromDateTime(DateTime(dt.year, dt.month, dt.day + deltaDays));
  }

  /// Returns the number of calendar days in [year]/[month].
  static int daysInMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
  }

  /// Returns the first `YYYY-MM-DD` date inside [monthKey].
  static String firstDayOfMonth(String monthKey) {
    return '$monthKey-01';
  }

  /// Returns the last `YYYY-MM-DD` date inside [monthKey].
  static String lastDayOfMonth(String monthKey) {
    final first = parseMonth(monthKey);
    final lastDay = daysInMonth(first.year, first.month);
    return fromDateTime(DateTime(first.year, first.month, lastDay));
  }

  /// Shifts a `YYYY-MM` [monthKey] by [deltaMonths].
  static String shiftMonths(String monthKey, int deltaMonths) {
    final dt = parseMonth(monthKey);
    return monthFromDateTime(DateTime(dt.year, dt.month + deltaMonths, 1));
  }

  /// Returns all consecutive `YYYY-MM` keys from [startMonthKey] through
  /// [endMonthKey] inclusive.
  static List<String> monthRange(String startMonthKey, String endMonthKey) {
    if (startMonthKey.compareTo(endMonthKey) > 0) {
      return [endMonthKey];
    }
    final result = <String>[];
    var cursor = startMonthKey;
    while (cursor.compareTo(endMonthKey) <= 0) {
      result.add(cursor);
      cursor = shiftMonths(cursor, 1);
    }
    return List.unmodifiable(result);
  }

  /// Returns a list of [count] consecutive month keys ending with [endMonthKey].
  static List<String> recentMonths(String endMonthKey, {int count = 3}) {
    final end = parseMonth(endMonthKey);
    return List<String>.generate(count, (index) {
      final offset = index - (count - 1);
      final dt = DateTime(end.year, end.month + offset, 1);
      return monthFromDateTime(dt);
    });
  }

  /// Computes whole calendar days elapsed from [fromDateKey] to [toDateKey].
  static int daysBetween(String fromDateKey, String toDateKey) {
    final from = parse(fromDateKey);
    final to = parse(toDateKey);
    final utcFrom = DateTime.utc(from.year, from.month, from.day);
    final utcTo = DateTime.utc(to.year, to.month, to.day);
    return utcTo.difference(utcFrom).inDays;
  }
}
