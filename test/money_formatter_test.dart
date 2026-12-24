import 'package:flutter_test/flutter_test.dart';
import 'package:lal_khata/core/utils/bangla_formatters.dart';
import 'package:lal_khata/core/utils/date_key.dart';

void main() {
  group('BanglaFormatters.formatPaisa', () {
    test('formats zero and small whole taka values in Bangla', () {
      expect(BanglaFormatters.formatPaisa(0), '০');
      expect(BanglaFormatters.formatPaisa(0, withSymbol: true), '৳ ০');
      expect(BanglaFormatters.formatPaisa(3000), '৩০');
      expect(BanglaFormatters.formatPaisa(40000), '৪০০');
    });

    test('formats Indian-grouped numbers accurately', () {
      expect(BanglaFormatters.formatPaisa(100000), '১,০০০');
      expect(BanglaFormatters.formatPaisa(500000), '৫,০০০');
      expect(BanglaFormatters.formatPaisa(1385000), '১৩,৮৫০');
      expect(BanglaFormatters.formatPaisa(1845000), '১৮,৪৫০');
      expect(BanglaFormatters.formatPaisa(123456700), '১২,৩৪,৫৬৭');
      expect(
        BanglaFormatters.formatPaisa(123456700, withSymbol: true),
        '৳ ১২,৩৪,৫৬৭',
      );
      expect(
        BanglaFormatters.formatPaisa(123456700, bangla: false),
        '12,34,567',
      );
    });

    test('formats fractional poisha values with two decimal digits', () {
      expect(BanglaFormatters.formatPaisa(25050), '২৫০.৫০');
      expect(BanglaFormatters.formatPaisa(505, withSymbol: true), '৳ ৫.০৫');
      expect(BanglaFormatters.formatPaisa(75), '০.৭৫');
    });

    test('formats negative values cleanly', () {
      expect(BanglaFormatters.formatPaisa(-5000), '-৫০');
      expect(BanglaFormatters.formatPaisa(-5000, withSymbol: true), '-৳ ৫০');
      expect(BanglaFormatters.formatPaisa(-1385025), '-১৩,৮৫০.২৫');
    });
  });

  group('BanglaFormatters.parseTakaToPaisa', () {
    test('parses whole and fractional ASCII and Bangla strings without double', () {
      expect(BanglaFormatters.parseTakaToPaisa(''), 0);
      expect(BanglaFormatters.parseTakaToPaisa('250'), 25000);
      expect(BanglaFormatters.parseTakaToPaisa('২৫০'), 25000);
      expect(BanglaFormatters.parseTakaToPaisa('12,34,567'), 123456700);
      expect(BanglaFormatters.parseTakaToPaisa('19.99'), 1999);
      expect(BanglaFormatters.parseTakaToPaisa('19.5'), 1950);
      expect(BanglaFormatters.parseTakaToPaisa('.75'), 75);
      expect(BanglaFormatters.parseTakaToPaisa('২৫০.০৫'), 25005);
    });
  });

  group('BanglaFormatters.formatRawAmountInput', () {
    test('preserves trailing dot and formats live keypad input', () {
      expect(BanglaFormatters.formatRawAmountInput(''), '৳ ০');
      expect(BanglaFormatters.formatRawAmountInput('250'), '৳ ২৫০');
      expect(BanglaFormatters.formatRawAmountInput('1250.'), '৳ ১,২৫০.');
      expect(BanglaFormatters.formatRawAmountInput('1250.5'), '৳ ১,২৫০.৫');
    });
  });

  group('Bangla date formatting (21 Dec 2026)', () {
    test('matches screenshot labels exactly', () {
      expect(
        BanglaFormatters.formatWeekdayDayMonth('2026-12-21'),
        'সোমবার, ২১ ডিসেম্বর',
      );
      expect(BanglaFormatters.formatMonthYear('2026-12'), 'ডিসেম্বর ২০২৬');
      expect(BanglaFormatters.formatShortMonth('2026-10'), 'অক্টো');
      expect(BanglaFormatters.formatShortMonth('2026-11'), 'নভে');
      expect(BanglaFormatters.formatShortMonth('2026-12'), 'ডিসে');
      expect(BanglaFormatters.formatDayMonth('2026-12-15'), '১৫ ডিসেম্বর');
      expect(DateKey.daysInMonth(2026, 12), 31);
      expect(DateKey.recentMonths('2026-12', count: 3), [
        '2026-10',
        '2026-11',
        '2026-12',
      ]);
    });
  });
}
