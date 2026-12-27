import 'date_key.dart';

/// Bangla-first formatting utilities for currency (integer poisha),
/// Indian-style digit grouping (`১২,৩৪,৫৬৭`), and Bangla dates.
abstract final class BanglaFormatters {
  static const List<String> _bnDigits = [
    '০',
    '১',
    '২',
    '৩',
    '৪',
    '৫',
    '৬',
    '৭',
    '৮',
    '৯',
  ];

  static const List<String> _bnMonths = [
    'জানুয়ারি',
    'ফেব্রুয়ারি',
    'মার্চ',
    'এপ্রিল',
    'মে',
    'জুন',
    'জুলাই',
    'আগস্ট',
    'সেপ্টেম্বর',
    'অক্টোবর',
    'নভেম্বর',
    'ডিসেম্বর',
  ];

  static const List<String> _bnShortMonths = [
    'জানু',
    'ফেব্রু',
    'মার্চ',
    'এপ্রি',
    'মে',
    'জুন',
    'জুলা',
    'আগ',
    'সেপ্টে',
    'অক্টো',
    'নভে',
    'ডিসে',
  ];

  static const List<String> _bnWeekdays = [
    'সোমবার', // DateTime.monday == 1
    'মঙ্গলবার',
    'বুধবার',
    'বৃহস্পতিবার',
    'শুক্রবার',
    'শনিবার',
    'রবিবার',
  ];

  static const List<String> _enMonths = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> _enShortMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static const List<String> _enWeekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  /// Converts ASCII digits `0-9` inside [input] into Bangla digits `০-৯`.
  static String toBanglaDigits(String input) {
    final buffer = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final code = input.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        buffer.write(_bnDigits[code - 48]);
      } else {
        buffer.writeCharCode(code);
      }
    }
    return buffer.toString();
  }

  /// Converts Bangla digits `০-৯` inside [input] into ASCII digits `0-9`.
  static String toAsciiDigits(String input) {
    final buffer = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      final idx = _bnDigits.indexOf(ch);
      if (idx != -1) {
        buffer.write(idx);
      } else {
        buffer.write(ch);
      }
    }
    return buffer.toString();
  }

  /// Formats an integer into localized digits (Bangla by default).
  static String formatInt(int value, {bool bangla = true}) {
    final raw = value.toString();
    return bangla ? toBanglaDigits(raw) : raw;
  }

  /// Groups a non-negative integer string using the Indian numbering system:
  /// last 3 digits, then pairs of 2 digits (e.g. `1234567` -> `12,34,567`).
  static String groupIndian(int nonNegativeWhole) {
    assert(nonNegativeWhole >= 0);
    final str = nonNegativeWhole.toString();
    if (str.length <= 3) return str;

    final lastThree = str.substring(str.length - 3);
    final rest = str.substring(0, str.length - 3);
    final groups = <String>[];
    var i = rest.length;
    while (i > 0) {
      final start = (i - 2).clamp(0, i);
      groups.add(rest.substring(start, i));
      i = start;
    }
    return '${groups.reversed.join(',')},$lastThree';
  }

  /// Formats integer [paisa] into Indian-grouped Taka string.
  ///
  /// - Whole Taka amounts omit `.00` (e.g. `1385000` -> `১৩,৮৫০`).
  /// - Fractional poisha amounts include 2 decimal digits (e.g. `25050` -> `২৫০.৫০`).
  /// - When [withSymbol] is true, prefixes `৳ ` (with `-৳ ` for negatives).
  static String formatPaisa(
    int paisa, {
    bool withSymbol = false,
    bool bangla = true,
  }) {
    final isNegative = paisa < 0;
    final absPaisa = paisa.abs();
    final wholeTaka = absPaisa ~/ 100;
    final remPaisa = absPaisa % 100;

    final grouped = groupIndian(wholeTaka);
    final numberPart = remPaisa == 0
        ? grouped
        : '$grouped.${remPaisa.toString().padLeft(2, '0')}';

    final localized = bangla ? toBanglaDigits(numberPart) : numberPart;
    final sign = isNegative ? '-' : '';
    if (withSymbol) {
      return '$sign৳ $localized';
    }
    return '$sign$localized';
  }

  /// Formats a raw keypad input string (ASCII digits with optional `.` and
  /// up to 2 decimal digits) for live display on the Write screen.
  static String formatRawAmountInput(String rawInput, {bool bangla = true}) {
    if (rawInput.isEmpty) {
      return bangla ? '৳ ০' : '৳ 0';
    }
    final dotIndex = rawInput.indexOf('.');
    final String wholeStr;
    final String? fracPart;
    if (dotIndex == -1) {
      wholeStr = rawInput;
      fracPart = null;
    } else {
      wholeStr = rawInput.substring(0, dotIndex);
      fracPart = rawInput.substring(dotIndex); // includes '.'
    }
    final wholeVal = wholeStr.isEmpty ? 0 : int.tryParse(wholeStr) ?? 0;
    final grouped = groupIndian(wholeVal);
    final combined = fracPart == null ? grouped : '$grouped$fracPart';
    final localized = bangla ? toBanglaDigits(combined) : combined;
    return '৳ $localized';
  }

  /// Maximum supported ledger/baki amount in poisha (`৳ ৯,৯৯,৯৯,৯৯৯.৯৯`).
  static const int maxAmountPaisa = 9999999999;

  /// Parses an ASCII or Bangla numeric string (up to 2 decimal places) into
  /// exact integer poisha, never using `double`. Clamps to [maxAmountPaisa].
  static int parseTakaToPaisa(String rawInput) {
    final cleaned = toAsciiDigits(rawInput).replaceAll(',', '').trim();
    if (cleaned.isEmpty) return 0;

    final parts = cleaned.split('.');
    if (parts.length > 2) return 0;

    final wholePart = parts[0].isEmpty ? '0' : parts[0];
    final whole = int.tryParse(wholePart);
    if (whole == null || whole < 0) return 0;

    var fractional = 0;
    if (parts.length == 2 && parts[1].isNotEmpty) {
      final fracStr = parts[1].length > 2
          ? parts[1].substring(0, 2)
          : parts[1].padRight(2, '0');
      fractional = int.tryParse(fracStr) ?? 0;
    }
    if (whole > maxAmountPaisa ~/ 100) return maxAmountPaisa;
    final total = whole * 100 + fractional;
    return total > maxAmountPaisa ? maxAmountPaisa : total;
  }

  /// Formats `YYYY-MM-DD` as `সোমবার, ২১ ডিসেম্বর` (bn) or `Monday, 21 December` (en).
  static String formatWeekdayDayMonth(String dateKey, {bool bangla = true}) {
    final dt = DateKey.parse(dateKey);
    final weekday = bangla
        ? _bnWeekdays[dt.weekday - 1]
        : _enWeekdays[dt.weekday - 1];
    final day = formatInt(dt.day, bangla: bangla);
    final month = bangla ? _bnMonths[dt.month - 1] : _enMonths[dt.month - 1];
    return '$weekday, $day $month';
  }

  /// Formats `YYYY-MM-DD` as `১৫ ডিসেম্বর` (bn) or `15 December` (en).
  static String formatDayMonth(String dateKey, {bool bangla = true}) {
    final dt = DateKey.parse(dateKey);
    final day = formatInt(dt.day, bangla: bangla);
    final month = bangla ? _bnMonths[dt.month - 1] : _enMonths[dt.month - 1];
    return '$day $month';
  }

  /// Formats `YYYY-MM-DD` as `১৫ ডিসেম্বর ২০২৬` (bn) or `15 December 2026` (en).
  static String formatDayMonthYear(String dateKey, {bool bangla = true}) {
    final dt = DateKey.parse(dateKey);
    final day = formatInt(dt.day, bangla: bangla);
    final month = bangla ? _bnMonths[dt.month - 1] : _enMonths[dt.month - 1];
    final year = formatInt(dt.year, bangla: bangla);
    return '$day $month $year';
  }

  /// Formats `YYYY-MM` as `ডিসেম্বর ২০২৬` (bn) or `December 2026` (en).
  static String formatMonthYear(String monthKey, {bool bangla = true}) {
    final dt = DateKey.parseMonth(monthKey);
    final month = bangla ? _bnMonths[dt.month - 1] : _enMonths[dt.month - 1];
    final year = formatInt(dt.year, bangla: bangla);
    return '$month $year';
  }

  /// Formats `YYYY-MM` as short shelf label: `অক্টো`, `নভে`, `ডিসে` (bn) or `Oct`, `Nov`, `Dec` (en).
  static String formatShortMonth(String monthKey, {bool bangla = true}) {
    final dt = DateKey.parseMonth(monthKey);
    return bangla ? _bnShortMonths[dt.month - 1] : _enShortMonths[dt.month - 1];
  }

  static const List<String> _bnShortWeekdaysSunFirst = [
    'রবি',
    'সোম',
    'মঙ্গল',
    'বুধ',
    'বৃহ',
    'শুক্র',
    'শনি',
  ];

  static const List<String> _enShortWeekdaysSunFirst = [
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
  ];

  /// Returns 7 short weekday labels starting on Sunday (for the B2 calendar grid).
  static List<String> shortWeekdaysSunFirst({bool bangla = true}) {
    return bangla ? _bnShortWeekdaysSunFirst : _enShortWeekdaysSunFirst;
  }

  /// Formats a 24-hour clock time (`hour:minute`) in natural Bangla
  /// (e.g. `21:00` -> `৯:০০ রাত`, `08:30` -> `৮:৩০ সকাল`) or English (`9:00 PM`).
  static String formatTimeOfDay(
    int hour,
    int minute, {
    bool bangla = true,
  }) {
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final minStr = minute.toString().padLeft(2, '0');
    if (!bangla) {
      final ampm = hour < 12 ? 'AM' : 'PM';
      return '$h12:$minStr $ampm';
    }
    final period = switch (hour) {
      >= 4 && < 6 => 'ভোর',
      >= 6 && < 12 => 'সকাল',
      >= 12 && < 15 => 'দুপুর',
      >= 15 && < 18 => 'বিকেল',
      >= 18 && < 20 => 'সন্ধ্যা',
      _ => 'রাত',
    };
    return '${toBanglaDigits('$h12:$minStr')} $period';
  }
}
