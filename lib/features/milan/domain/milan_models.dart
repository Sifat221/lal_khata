import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../../core/utils/date_key.dart';

/// Standard Bangladesh Taka banknote denominations counted in Hisab Milan.
const List<int> kMilanDenominationsTaka = [1000, 500, 100, 50, 20, 10];

@immutable
class MilanCalculation {
  const MilanCalculation({
    required this.bookCashPaisa,
    required this.countedCashPaisa,
    required this.totalNotes,
    required this.noteCounts,
  });

  final int bookCashPaisa;
  final int countedCashPaisa;
  final int totalNotes;
  final Map<int, int> noteCounts;

  /// `countedCashPaisa - bookCashPaisa`.
  /// Negative means cash is short; positive means cash has surplus; 0 means matched.
  int get differencePaisa => countedCashPaisa - bookCashPaisa;

  int get shortfallPaisa => differencePaisa < 0 ? -differencePaisa : 0;
  int get surplusPaisa => differencePaisa > 0 ? differencePaisa : 0;
  bool get isMatched => differencePaisa == 0;
  bool get isShortfall => differencePaisa < 0;
  bool get isSurplus => differencePaisa > 0;

  int lineTotalPaisa(int denomTaka) {
    final count = noteCounts[denomTaka] ?? 0;
    return count > 0 ? denomTaka * 100 * count : 0;
  }
}

/// Monthly reconciliation summary shown in `খণ্ডের যোগফল` (`সিলের খাতা`).
@immutable
class MonthSealSummary {
  const MonthSealSummary({
    required this.monthKey,
    required this.daysInMonth,
    required this.daysPassed,
    required this.sealedDates,
    required this.unknownExpensePaisa,
    required this.unknownIncomePaisa,
  });

  final String monthKey;
  final int daysInMonth;
  final int daysPassed;
  final Set<String> sealedDates;

  /// Sum of negative `adjustmentPaisa` magnitudes (positive integer poisha).
  final int unknownExpensePaisa;

  /// Sum of positive `adjustmentPaisa` values (positive integer poisha).
  final int unknownIncomePaisa;

  int get sealedDaysCount => sealedDates.length;
}

abstract final class MilanCalculator {
  /// Returns true only if a reconciliation seal may be stamped for
  /// [targetDateKey]: not a future day, cash matches, and not already sealed.
  static bool canStampSeal({
    required String targetDateKey,
    required String todayKey,
    required bool isMatched,
    required ReconciliationRecord? existingRecord,
  }) {
    if (targetDateKey.compareTo(todayKey) > 0) return false;
    if (!isMatched) return false;
    if (existingRecord != null && existingRecord.sealed) return false;
    return true;
  }

  static Map<int, int> emptyCounts() {
    return {for (final d in kMilanDenominationsTaka) d: 0};
  }

  static MilanCalculation compute({
    required int bookCashPaisa,
    required Map<int, int> noteCounts,
  }) {
    final normalized = <int, int>{};
    var totalNotes = 0;
    var countedPaisa = 0;

    for (final denom in kMilanDenominationsTaka) {
      final raw = noteCounts[denom] ?? 0;
      final count = raw < 0 ? 0 : raw;
      normalized[denom] = count;
      totalNotes += count;
      countedPaisa += denom * 100 * count;
    }

    return MilanCalculation(
      bookCashPaisa: bookCashPaisa,
      countedCashPaisa: countedPaisa,
      totalNotes: totalNotes,
      noteCounts: Map.unmodifiable(normalized),
    );
  }

  /// Summarizes a month's reconciliation records for `খণ্ডের যোগফল`.
  ///
  /// The denominator (`daysPassed`) is the inclusive number of calendar days
  /// from `max(openingDate, firstDayOfMonth)` to `min(todayKey, lastDayOfMonth)`.
  /// Sealed days before [openingDate] or after [todayKey] are never counted.
  static MonthSealSummary computeMonthSealSummary({
    required String monthKey,
    required String todayKey,
    required List<ReconciliationRecord> records,
    String? openingDate,
  }) {
    final firstDay = DateKey.parseMonth(monthKey);
    final daysInMonth = DateKey.daysInMonth(firstDay.year, firstDay.month);
    final monthFirstKey = DateKey.firstDayOfMonth(monthKey);
    final monthLastKey = DateKey.lastDayOfMonth(monthKey);
    final effectiveOpening =
        (openingDate != null && openingDate.isNotEmpty) ? openingDate : null;

    final startKey =
        (effectiveOpening != null &&
            effectiveOpening.compareTo(monthFirstKey) > 0)
        ? effectiveOpening
        : monthFirstKey;
    final endKey = todayKey.compareTo(monthLastKey) < 0
        ? todayKey
        : monthLastKey;

    final int daysPassed = startKey.compareTo(endKey) > 0
        ? 0
        : DateKey.daysBetween(startKey, endKey) + 1;

    final sealedDates = <String>{};
    var unknownExpensePaisa = 0;
    var unknownIncomePaisa = 0;

    for (final rec in records) {
      if (rec.date.length < 7 || DateKey.monthOf(rec.date) != monthKey) {
        continue;
      }
      final isBeforeOpening =
          effectiveOpening != null && rec.date.compareTo(effectiveOpening) < 0;
      if (rec.sealed &&
          !isBeforeOpening &&
          rec.date.compareTo(todayKey) <= 0) {
        sealedDates.add(rec.date);
      }
      if (rec.adjustmentPaisa < 0) {
        unknownExpensePaisa += -rec.adjustmentPaisa;
      } else if (rec.adjustmentPaisa > 0) {
        unknownIncomePaisa += rec.adjustmentPaisa;
      }
    }

    return MonthSealSummary(
      monthKey: monthKey,
      daysInMonth: daysInMonth,
      daysPassed: daysPassed,
      sealedDates: Set.unmodifiable(sealedDates),
      unknownExpensePaisa: unknownExpensePaisa,
      unknownIncomePaisa: unknownIncomePaisa,
    );
  }

  /// Computes the current consecutive streak of stamped days ending on
  /// [todayKey] or yesterday. Days before [openingDate] or after [todayKey]
  /// are never counted. Returns `0` if neither today nor yesterday is stamped.
  static int computeSealStreak({
    required String todayKey,
    required List<ReconciliationRecord> records,
    String? openingDate,
  }) {
    final effectiveOpening =
        (openingDate != null && openingDate.isNotEmpty) ? openingDate : null;
    final sealedDates = <String>{
      for (final rec in records)
        if (rec.sealed &&
            rec.date.compareTo(todayKey) <= 0 &&
            (effectiveOpening == null ||
                rec.date.compareTo(effectiveOpening) >= 0))
          rec.date,
    };

    String cursor;
    if (sealedDates.contains(todayKey)) {
      cursor = todayKey;
    } else {
      final yesterday = DateKey.shiftDays(todayKey, -1);
      if (sealedDates.contains(yesterday)) {
        cursor = yesterday;
      } else {
        return 0;
      }
    }

    var streak = 0;
    while (sealedDates.contains(cursor)) {
      streak++;
      cursor = DateKey.shiftDays(cursor, -1);
    }
    return streak;
  }
}

@immutable
class ReconciliationRecord {
  const ReconciliationRecord({
    required this.date,
    required this.monthKey,
    required this.bookPaisa,
    required this.countedPaisa,
    required this.noteCounts,
    required this.sealed,
    required this.createdAt,
    this.adjustmentPaisa = 0,
  });

  final String date; // YYYY-MM-DD
  final String monthKey; // YYYY-MM
  final int bookPaisa;
  final int countedPaisa;
  final Map<int, int> noteCounts;
  final bool sealed;
  final DateTime createdAt;

  /// Net cash adjustment written via Milan on [date]:
  /// negative for `অজানা খরচ`, positive for `অজানা জমা`, `0` if none.
  final int adjustmentPaisa;

  int get differencePaisa => countedPaisa - bookPaisa;

  Map<String, Object?> toFirestore() {
    return {
      'date': date,
      'monthKey': monthKey,
      'source': 'cash',
      'bookPaisa': bookPaisa,
      'countedPaisa': countedPaisa,
      'differencePaisa': differencePaisa,
      'adjustmentPaisa': adjustmentPaisa,
      'noteCounts': {
        for (final d in kMilanDenominationsTaka)
          d.toString(): noteCounts[d] ?? 0,
      },
      'sealed': sealed,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory ReconciliationRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    final rawMap = data['noteCounts'] as Map<String, dynamic>? ?? const {};
    final counts = <int, int>{
      for (final d in kMilanDenominationsTaka)
        d: (rawMap[d.toString()] as num?)?.toInt() ?? 0,
    };
    final created = data['createdAt'];
    return ReconciliationRecord(
      date: data['date'] as String? ?? doc.id,
      monthKey: data['monthKey'] as String? ?? '',
      bookPaisa: (data['bookPaisa'] as num?)?.toInt() ?? 0,
      countedPaisa: (data['countedPaisa'] as num?)?.toInt() ?? 0,
      noteCounts: counts,
      sealed: data['sealed'] as bool? ?? false,
      adjustmentPaisa: (data['adjustmentPaisa'] as num?)?.toInt() ?? 0,
      createdAt: created is Timestamp
          ? created.toDate()
          : DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}
