import 'package:flutter_test/flutter_test.dart';
import 'package:lal_khata/core/data/demo_seed_data.dart';
import 'package:lal_khata/features/baki/domain/baki_models.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/domain/ledger_calculator.dart';
import 'package:lal_khata/features/ledger/domain/ledger_models.dart';

void main() {
  group('LedgerCalculator with 21 Dec 2026 screenshot dataset', () {
    test(
      'computes exact carry 13,850, joma 5,000, khoroch 400, closing 18,450, and book cash 2,850',
      () {
        final snapshot = LedgerCalculator.computeDaySnapshot(
          dateKey: '2026-12-21',
          profile: DemoSeedData.profile,
          allMonthSummaries: DemoSeedData.initialMonthSummaries(),
          currentMonthEntries: DemoSeedData.initialEntries(),
        );

        expect(snapshot.carryForwardPaisa, 1385000); // ৳ ১৩,৮৫০
        expect(snapshot.dayJomaPaisa, 500000); // ৳ ৫,০০০
        expect(snapshot.dayKhorochPaisa, 40000); // ৳ ৪০০
        expect(snapshot.closingCarryPaisa, 1845000); // ৳ ১৮,৪৫০
        expect(snapshot.entries.length, 6);

        final bookCash = LedgerCalculator.computeBookCashPaisa(
          upToDateKey: '2026-12-21',
          profile: DemoSeedData.profile,
          allMonthSummaries: DemoSeedData.initialMonthSummaries(),
          currentMonthEntries: DemoSeedData.initialEntries(),
        );
        expect(bookCash, 285000); // ৳ ২,৮৫০
      },
    );

    test('computes next day carry equal to previous day closing', () {
      final dec21 = LedgerCalculator.computeDaySnapshot(
        dateKey: '2026-12-21',
        profile: DemoSeedData.profile,
        allMonthSummaries: DemoSeedData.initialMonthSummaries(),
        currentMonthEntries: DemoSeedData.initialEntries(),
      );
      final dec22 = LedgerCalculator.computeDaySnapshot(
        dateKey: '2026-12-22',
        profile: DemoSeedData.profile,
        allMonthSummaries: DemoSeedData.initialMonthSummaries(),
        currentMonthEntries: DemoSeedData.initialEntries(),
      );

      expect(dec22.carryForwardPaisa, dec21.closingCarryPaisa);
      expect(dec22.entries, isEmpty);
      expect(dec22.closingCarryPaisa, 1845000);
    });

    test('ignores later months and later days when computing carry', () {
      final entries = [
        ...DemoSeedData.initialEntries(),
        LedgerEntry(
          id: 'dec-25-future',
          type: EntryType.khoroch,
          amountPaisa: 99900,
          description: 'Future expense',
          category: EntryCategory.other,
          source: PaymentSource.cash,
          date: '2026-12-25',
          monthKey: '2026-12',
          createdAt: DateTime(2026, 12, 25, 10, 0),
        ),
      ];
      final summaries = [
        ...DemoSeedData.initialMonthSummaries(),
        const MonthSummary(
          monthKey: '2027-01',
          totalJomaPaisa: 500000,
          cashJomaPaisa: 500000,
          entryCount: 1,
        ),
      ];

      final dec21 = LedgerCalculator.computeDaySnapshot(
        dateKey: '2026-12-21',
        profile: DemoSeedData.profile,
        allMonthSummaries: summaries,
        currentMonthEntries: entries,
      );
      expect(dec21.carryForwardPaisa, 1385000);
      expect(dec21.closingCarryPaisa, 1845000);

      final bookCash = LedgerCalculator.computeBookCashPaisa(
        upToDateKey: '2026-12-21',
        profile: DemoSeedData.profile,
        allMonthSummaries: summaries,
        currentMonthEntries: entries,
      );
      expect(bookCash, 285000);
    });
  });

  group('LedgerCalculator.monthSummaryDelta', () {
    final decCashKhoroch = LedgerEntry(
      id: 'e1',
      type: EntryType.khoroch,
      amountPaisa: 18000,
      description: 'দুপুরের খাবার',
      category: EntryCategory.food,
      source: PaymentSource.cash,
      date: '2026-12-21',
      monthKey: '2026-12',
      createdAt: DateTime(2026, 12, 21, 13, 0),
    );

    test('handles create and delete deltas accurately', () {
      final addDeltas = LedgerCalculator.monthSummaryDelta(
        next: decCashKhoroch,
      );
      expect(addDeltas.keys, ['2026-12']);
      expect(addDeltas['2026-12']!.totalKhorochPaisa, 18000);
      expect(addDeltas['2026-12']!.cashKhorochPaisa, 18000);
      expect(addDeltas['2026-12']!.entryCount, 1);

      final delDeltas = LedgerCalculator.monthSummaryDelta(
        previous: decCashKhoroch,
      );
      expect(delDeltas['2026-12']!.totalKhorochPaisa, -18000);
      expect(delDeltas['2026-12']!.cashKhorochPaisa, -18000);
      expect(delDeltas['2026-12']!.entryCount, -1);
    });

    test('handles same-month edit changing type, amount, and source', () {
      final edited = decCashKhoroch.copyWith(
        type: EntryType.joma,
        amountPaisa: 50000,
        source: PaymentSource.bkash,
      );
      final deltas = LedgerCalculator.monthSummaryDelta(
        previous: decCashKhoroch,
        next: edited,
      );

      expect(deltas.keys, ['2026-12']);
      final d = deltas['2026-12']!;
      expect(d.entryCount, 0);
      expect(d.totalKhorochPaisa, -18000);
      expect(d.cashKhorochPaisa, -18000);
      expect(d.totalJomaPaisa, 50000);
      expect(d.bkashJomaPaisa, 50000);
    });

    test('handles cross-month edit updating BOTH source and destination months', () {
      final moved = decCashKhoroch.copyWith(
        date: '2026-11-28',
        monthKey: '2026-11',
        amountPaisa: 25000,
        source: PaymentSource.card,
      );
      final deltas = LedgerCalculator.monthSummaryDelta(
        previous: decCashKhoroch,
        next: moved,
      );

      expect(deltas.keys.toSet(), {'2026-12', '2026-11'});
      final oldMonth = deltas['2026-12']!;
      expect(oldMonth.entryCount, -1);
      expect(oldMonth.totalKhorochPaisa, -18000);
      expect(oldMonth.cashKhorochPaisa, -18000);

      final newMonth = deltas['2026-11']!;
      expect(newMonth.entryCount, 1);
      expect(newMonth.totalKhorochPaisa, 25000);
      expect(newMonth.cardKhorochPaisa, 25000);
    });

    test('returns empty map for no-op edit', () {
      final deltas = LedgerCalculator.monthSummaryDelta(
        previous: decCashKhoroch,
        next: decCashKhoroch,
      );
      expect(deltas, isEmpty);
    });

    test('InMemoryLedgerRepository stays synced across add, cross-month edit, delete, undo', () async {
      final repo = InMemoryLedgerRepository();
      addTearDown(repo.dispose);

      final added = repo.addEntry(
        'u1',
        LedgerEntry(
          id: '',
          type: EntryType.khoroch,
          amountPaisa: 25000,
          description: 'দুপুরের খাবার',
          category: EntryCategory.food,
          source: PaymentSource.cash,
          date: '2026-12-21',
          monthKey: '2026-12',
          createdAt: DateTime(2026, 12, 21, 19, 0),
        ),
      );

      // Edit into November.
      final moved = added.copyWith(
        date: '2026-11-29',
        monthKey: '2026-11',
        amountPaisa: 30000,
      );
      repo.updateEntry('u1', previous: added, next: moved);

      final summaries = await repo.watchMonthSummaries('u1').first;
      final rebuilt = await repo.rebuildMonthSummaries('u1');
      expect(summaries, rebuilt);

      // Delete then undo.
      repo.deleteEntry('u1', moved);
      repo.addEntry('u1', moved);
      final afterUndo = await repo.watchMonthSummaries('u1').first;
      expect(afterUndo, await repo.rebuildMonthSummaries('u1'));
    });
  });

  group('BakiCalculator & summarizePerson', () {
    test('computes মোট পাবো ২,৩০০, মোট দেবো ৮০০, নিট ১,৫০০ and excludes archived', () {
      final people = [
        ...DemoSeedData.initialBakiPeople(),
        const BakiPerson(
          id: 'archived-1',
          name: 'আর্কাইভ ব্যক্তি',
          netBalancePaisa: 90000,
          firstTxnDate: '2026-12-01',
          lastTxnDate: '2026-12-01',
          archived: true,
        ),
      ];
      final totals = BakiCalculator.computeTotals(people);

      expect(totals.totalPaboPaisa, 230000);
      expect(totals.totalDeboPaisa, 80000);
      expect(totals.netPaisa, 150000);

      expect(BakiCalculator.filterPeople(people, BakiFilter.all).length, 4);
      expect(BakiCalculator.filterPeople(people, BakiFilter.pabo).length, 3);
      expect(BakiCalculator.filterPeople(people, BakiFilter.debo).length, 1);
    });

    test('summarizePerson computes net, direction, totals by kind, and date span', () {
      final txns = [
        BakiTxn(
          id: 't1',
          amountPaisa: 80000,
          deltaPaisa: 80000,
          kind: BakiTxnKind.pabo,
          description: 'মেসের বাজার',
          date: '2026-12-15',
          createdAt: DateTime(2026, 12, 15, 10),
        ),
        BakiTxn(
          id: 't2',
          amountPaisa: 40000,
          deltaPaisa: 40000,
          kind: BakiTxnKind.pabo,
          description: 'চা-নাস্তা',
          date: '2026-12-18',
          createdAt: DateTime(2026, 12, 18, 12),
        ),
        BakiTxn(
          id: 't3',
          amountPaisa: 50000,
          deltaPaisa: -50000,
          kind: BakiTxnKind.received,
          description: 'টাকা পেলাম',
          date: '2026-12-20',
          createdAt: DateTime(2026, 12, 20, 15),
        ),
      ];

      final summary = BakiCalculator.summarizePerson(txns);
      expect(summary.netBalancePaisa, 70000);
      expect(summary.absBalancePaisa, 70000);
      expect(summary.direction, BakiDirection.pabo);
      expect(summary.isSettled, isFalse);
      expect(summary.totalPaboPaisa, 120000);
      expect(summary.totalReceivedPaisa, 50000);
      expect(summary.totalDeboPaisa, 0);
      expect(summary.totalPaidPaisa, 0);
      expect(summary.txnCount, 3);
      expect(summary.firstTxnDate, '2026-12-15');
      expect(summary.lastTxnDate, '2026-12-20');

      // Settling remaining 700 Tk -> settled.
      final settled = BakiCalculator.summarizePerson([
        ...txns,
        BakiTxn(
          id: 't4',
          amountPaisa: 70000,
          deltaPaisa: -70000,
          kind: BakiTxnKind.received,
          description: 'টাকা পেলাম',
          date: '2026-12-21',
          createdAt: DateTime(2026, 12, 21, 18),
        ),
      ]);
      expect(settled.netBalancePaisa, 0);
      expect(settled.isSettled, isTrue);
    });

    test('summarizePerson handles debo and শোধ করলাম (paid) transactions', () {
      final txns = [
        BakiTxn(
          id: 'm1',
          amountPaisa: 80000,
          deltaPaisa: -80000,
          kind: BakiTxnKind.debo,
          description: 'মাসের বাকি',
          date: '2026-12-01',
          createdAt: DateTime(2026, 12, 1, 20),
        ),
        BakiTxn(
          id: 'm2',
          amountPaisa: 20000,
          deltaPaisa: -20000,
          kind: BakiTxnKind.debo,
          description: 'আরও বাকি',
          date: '2026-12-10',
          createdAt: DateTime(2026, 12, 10, 20),
        ),
        BakiTxn(
          id: 'm3',
          amountPaisa: 30000,
          deltaPaisa: 30000,
          kind: BakiTxnKind.paid,
          description: 'শোধ করলাম',
          date: '2026-12-21',
          createdAt: DateTime(2026, 12, 21, 20),
        ),
      ];
      final summary = BakiCalculator.summarizePerson(txns);
      expect(summary.netBalancePaisa, -70000);
      expect(summary.direction, BakiDirection.debo);
      expect(summary.totalDeboPaisa, 100000);
      expect(summary.totalPaidPaisa, 30000);
    });
  });
}
