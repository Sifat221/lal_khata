import 'package:flutter/foundation.dart';

import '../../../core/utils/date_key.dart';
import 'ledger_models.dart';

@immutable
class DayLedgerSnapshot {
  const DayLedgerSnapshot({
    required this.dateKey,
    required this.carryForwardPaisa,
    required this.entries,
    required this.dayJomaPaisa,
    required this.dayKhorochPaisa,
    required this.closingCarryPaisa,
  });

  final String dateKey;
  final int carryForwardPaisa;
  final List<LedgerEntry> entries;
  final int dayJomaPaisa;
  final int dayKhorochPaisa;
  final int closingCarryPaisa;
}

/// Pure, integer-poisha calculator for daily carry, daily totals, closing
/// balance, book cash balance, shelf volumes, and month summary deltas/rebuilds.
abstract final class LedgerCalculator {
  /// Returns chronological month keys (`YYYY-MM`) for the Cover shelf:
  /// all older months (`< currentMonthKey`) that have entries (`entryCount > 0`),
  /// ordered oldest to newest, followed by [currentMonthKey] last.
  static List<String> buildShelfMonths({
    required String currentMonthKey,
    required List<MonthSummary> summaries,
  }) {
    final older = <String>{
      for (final s in summaries)
        if (s.entryCount > 0 && s.monthKey.compareTo(currentMonthKey) < 0)
          s.monthKey,
    }.toList()..sort();
    return List.unmodifiable([...older, currentMonthKey]);
  }
  /// Computes the incremental deltas to apply to one or two `monthSummaries`
  /// documents for an entry create (`previous == null`), delete (`next == null`),
  /// same-month update, or cross-month move (`previous.monthKey != next.monthKey`).
  static Map<String, MonthSummaryDelta> monthSummaryDelta({
    LedgerEntry? previous,
    LedgerEntry? next,
  }) {
    final deltas = <String, MonthSummaryDelta>{};

    void accumulate(MonthSummaryDelta d) {
      final existing = deltas[d.monthKey];
      deltas[d.monthKey] = existing == null ? d : existing + d;
    }

    if (previous != null) {
      accumulate(MonthSummaryDelta.forEntry(previous, sign: -1));
    }
    if (next != null) {
      accumulate(MonthSummaryDelta.forEntry(next, sign: 1));
    }

    deltas.removeWhere((_, delta) => delta.isZero);
    return Map.unmodifiable(deltas);
  }

  /// Rebuilds sorted [MonthSummary] documents from raw [allEntries].
  static List<MonthSummary> rebuildMonthSummaries(
    List<LedgerEntry> allEntries,
  ) {
    final map = <String, MonthSummary>{};
    for (final entry in allEntries) {
      final current =
          map[entry.monthKey] ?? MonthSummary(monthKey: entry.monthKey);
      map[entry.monthKey] = current.applyEntryDelta(entry, sign: 1);
    }
    final list = map.values.toList()
      ..sort((a, b) => a.monthKey.compareTo(b.monthKey));
    return List.unmodifiable(list);
  }

  /// Carry for [dateKey] = opening balances + net of all earlier months +
  /// net of all entries in [dateKey]'s month strictly before [dateKey].
  static DayLedgerSnapshot computeDaySnapshot({
    required String dateKey,
    required UserLedgerProfile profile,
    required List<MonthSummary> allMonthSummaries,
    required List<LedgerEntry> currentMonthEntries,
  }) {
    final monthKey = DateKey.monthOf(dateKey);

    var carryPaisa = profile.openingTotalPaisa;
    for (final summary in allMonthSummaries) {
      if (summary.monthKey.compareTo(monthKey) < 0) {
        carryPaisa += summary.netPaisa;
      }
    }

    final dayEntries = <LedgerEntry>[];
    var dayJomaPaisa = 0;
    var dayKhorochPaisa = 0;

    for (final entry in currentMonthEntries) {
      if (entry.monthKey != monthKey) continue;
      final cmp = entry.date.compareTo(dateKey);
      if (cmp < 0) {
        carryPaisa += entry.signedPaisa;
      } else if (cmp == 0) {
        dayEntries.add(entry);
        if (entry.type == EntryType.joma) {
          dayJomaPaisa += entry.amountPaisa;
        } else {
          dayKhorochPaisa += entry.amountPaisa;
        }
      }
    }

    dayEntries.sort((a, b) {
      final t = a.createdAt.compareTo(b.createdAt);
      if (t != 0) return t;
      return a.id.compareTo(b.id);
    });

    final closingCarryPaisa = carryPaisa + dayJomaPaisa - dayKhorochPaisa;

    return DayLedgerSnapshot(
      dateKey: dateKey,
      carryForwardPaisa: carryPaisa,
      entries: List.unmodifiable(dayEntries),
      dayJomaPaisa: dayJomaPaisa,
      dayKhorochPaisa: dayKhorochPaisa,
      closingCarryPaisa: closingCarryPaisa,
    );
  }

  /// Book cash (`হাতে নগদ`) balance up to and including [upToDateKey].
  static int computeBookCashPaisa({
    required String upToDateKey,
    required UserLedgerProfile profile,
    required List<MonthSummary> allMonthSummaries,
    required List<LedgerEntry> currentMonthEntries,
  }) {
    final monthKey = DateKey.monthOf(upToDateKey);

    var cashPaisa = profile.openingCashPaisa;
    for (final summary in allMonthSummaries) {
      if (summary.monthKey.compareTo(monthKey) < 0) {
        cashPaisa += summary.cashNetPaisa;
      }
    }

    for (final entry in currentMonthEntries) {
      if (entry.monthKey != monthKey) continue;
      if (entry.source != PaymentSource.cash) continue;
      if (entry.date.compareTo(upToDateKey) <= 0) {
        cashPaisa += entry.signedPaisa;
      }
    }

    return cashPaisa;
  }

  /// Computes the monthly summary report (`খণ্ডের যোগফল`) for [monthKey] using
  /// [allMonthSummaries] for totals & opening carry and [monthEntries] for the
  /// sorted `খরচের খাত` breakdown.
  static MonthReport computeMonthReport({
    required String monthKey,
    required UserLedgerProfile profile,
    required List<MonthSummary> allMonthSummaries,
    required List<LedgerEntry> monthEntries,
  }) {
    var openingCarryPaisa = profile.openingTotalPaisa;
    MonthSummary? currentSummary;

    for (final summary in allMonthSummaries) {
      final cmp = summary.monthKey.compareTo(monthKey);
      if (cmp < 0) {
        openingCarryPaisa += summary.netPaisa;
      } else if (cmp == 0) {
        currentSummary = summary;
      }
    }

    final totalJomaPaisa = currentSummary?.totalJomaPaisa ?? 0;
    final totalKhorochPaisa = currentSummary?.totalKhorochPaisa ?? 0;
    final closingCarryPaisa =
        openingCarryPaisa + totalJomaPaisa - totalKhorochPaisa;

    // Group খরচ entries by category; null category maps to EntryCategory.other.
    final countsByCat = <EntryCategory, int>{};
    final totalsByCat = <EntryCategory, int>{};
    var computedKhorochTotal = 0;

    for (final entry in monthEntries) {
      if (entry.monthKey != monthKey) continue;
      if (entry.type != EntryType.khoroch) continue;
      final cat = entry.category ?? EntryCategory.other;
      countsByCat[cat] = (countsByCat[cat] ?? 0) + 1;
      totalsByCat[cat] = (totalsByCat[cat] ?? 0) + entry.amountPaisa;
      computedKhorochTotal += entry.amountPaisa;
    }

    final denominator = totalKhorochPaisa > 0
        ? totalKhorochPaisa
        : computedKhorochTotal;

    final categories = <CategoryBreakdownRow>[
      for (final entry in totalsByCat.entries)
        CategoryBreakdownRow(
          category: entry.key,
          count: countsByCat[entry.key] ?? 0,
          totalPaisa: entry.value,
          percent: denominator > 0
              ? ((entry.value * 100) + (denominator ~/ 2)) ~/ denominator
              : 0,
        ),
    ]..sort((a, b) {
        final cmp = b.totalPaisa.compareTo(a.totalPaisa);
        if (cmp != 0) return cmp;
        return a.category.index.compareTo(b.category.index);
      });

    return MonthReport(
      monthKey: monthKey,
      openingCarryPaisa: openingCarryPaisa,
      totalJomaPaisa: totalJomaPaisa,
      totalKhorochPaisa: totalKhorochPaisa,
      closingCarryPaisa: closingCarryPaisa,
      cashJomaPaisa: currentSummary?.cashJomaPaisa ?? 0,
      cashKhorochPaisa: currentSummary?.cashKhorochPaisa ?? 0,
      bkashJomaPaisa: currentSummary?.bkashJomaPaisa ?? 0,
      bkashKhorochPaisa: currentSummary?.bkashKhorochPaisa ?? 0,
      cardJomaPaisa: currentSummary?.cardJomaPaisa ?? 0,
      cardKhorochPaisa: currentSummary?.cardKhorochPaisa ?? 0,
      entryCount: currentSummary?.entryCount ?? monthEntries.length,
      expenseCategories: List.unmodifiable(categories),
    );
  }

  /// Searches [entries] in memory (case-insensitive Bangla & English) returning
  /// newest first, capped at [limit] results. Returns empty when trimmed query
  /// is shorter than 2 characters.
  static List<LedgerEntry> searchEntries({
    required List<LedgerEntry> entries,
    required String query,
    int limit = 50,
  }) {
    final normalized = query.trim().toLowerCase();
    if (normalized.length < 2) return const [];

    final matched = <LedgerEntry>[];
    for (final entry in entries) {
      if (entry.description.toLowerCase().contains(normalized)) {
        matched.add(entry);
      }
    }

    matched.sort((a, b) {
      final d = b.date.compareTo(a.date);
      if (d != 0) return d;
      final t = b.createdAt.compareTo(a.createdAt);
      if (t != 0) return t;
      return b.id.compareTo(a.id);
    });

    if (matched.length > limit) {
      return List.unmodifiable(matched.sublist(0, limit));
    }
    return List.unmodifiable(matched);
  }
}
