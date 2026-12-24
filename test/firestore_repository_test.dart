import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lal_khata/core/data/demo_seed_data.dart';
import 'package:lal_khata/features/baki/data/baki_repository.dart';
import 'package:lal_khata/features/baki/domain/baki_models.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/domain/ledger_calculator.dart';
import 'package:lal_khata/features/ledger/domain/ledger_models.dart';
import 'package:lal_khata/features/milan/data/milan_repository.dart';
import 'package:lal_khata/features/milan/domain/milan_models.dart';

void main() {
  const uid = 'test-user-1';

  group('FirestoreLedgerRepository with FakeFirebaseFirestore', () {
    test('watchProfile emits null until saveProfile creates users/{uid}', () async {
      final fakeFs = FakeFirebaseFirestore();
      final repo = FirestoreLedgerRepository(firestore: fakeFs);

      expect(await repo.watchProfile(uid).first, isNull);

      const profile = UserLedgerProfile(
        displayName: 'রাফি',
        openingCashPaisa: 100000,
        openingBkashPaisa: 200000,
        openingCardPaisa: 50000,
      );
      repo.saveProfile(uid, profile);
      await Future<void>.delayed(Duration.zero);

      final loaded = await repo.watchProfile(uid).first;
      expect(loaded, profile);
    });

    test(
      'stored monthSummaries equal rebuildMonthSummaries() across add, cross-month edit, and delete',
      () async {
        final fakeFs = FakeFirebaseFirestore();
        final repo = FirestoreLedgerRepository(firestore: fakeFs);

        // 1. Add entries in Oct, Nov, and Dec.
        final eOct = repo.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.joma,
            amountPaisa: 300000,
            description: 'বেতন',
            category: EntryCategory.other,
            source: PaymentSource.bkash,
            date: '2026-10-10',
            monthKey: '2026-10',
            createdAt: DateTime(2026, 10, 10, 10),
          ),
        );
        final eDec1 = repo.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.khoroch,
            amountPaisa: 25000,
            description: 'দুপুরের খাবার',
            category: EntryCategory.food,
            source: PaymentSource.cash,
            date: '2026-12-21',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 21, 13),
          ),
        );
        final eDec2 = repo.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.joma,
            amountPaisa: 120000,
            description: 'টিউশনি',
            category: EntryCategory.education,
            source: PaymentSource.card,
            date: '2026-12-21',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 21, 15),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        // 2. Edit eDec1 across months into 2026-11 and change amount + source.
        final movedToNov = eDec1.copyWith(
          date: '2026-11-15',
          monthKey: '2026-11',
          amountPaisa: 40000,
          source: PaymentSource.bkash,
        );
        repo.updateEntry(uid, previous: eDec1, next: movedToNov);
        await Future<void>.delayed(Duration.zero);

        // Verify stored summaries BEFORE rebuild match rebuildMonthSummaries()!
        final storedAfterMove = await repo.watchMonthSummaries(uid).first;
        final rebuiltAfterMove = await repo.rebuildMonthSummaries(uid);
        await Future<void>.delayed(Duration.zero);
        expect(storedAfterMove, rebuiltAfterMove);

        // Verify getEntryById reads updated document.
        final fetched = await repo.getEntryById(uid, eDec1.id);
        expect(fetched?.monthKey, '2026-11');
        expect(fetched?.amountPaisa, 40000);
        expect(fetched?.source, PaymentSource.bkash);

        // 3. Delete eDec2 -> stored summaries still match rebuilt!
        repo.deleteEntry(uid, eDec2);
        await Future<void>.delayed(Duration.zero);

        final storedAfterDelete = await repo.watchMonthSummaries(uid).first;
        final rebuiltAfterDelete = await repo.rebuildMonthSummaries(uid);
        expect(
          storedAfterDelete.where((s) => s.entryCount > 0).toList(),
          rebuiltAfterDelete,
        );

        // Clean check: eOct still intact.
        expect((await repo.getEntryById(uid, eOct.id))?.amountPaisa, 300000);
      },
    );

    test('seedDemoLedger writes 21 Dec 2026 dataset with exact rebuilt summaries', () async {
      final fakeFs = FakeFirebaseFirestore();
      final repo = FirestoreLedgerRepository(firestore: fakeFs);

      await repo.seedDemoLedger(uid);
      await Future<void>.delayed(Duration.zero);

      final profile = await repo.watchProfile(uid).first;
      final summaries = await repo.watchMonthSummaries(uid).first;
      final decEntries = await repo.watchMonthEntries(uid, '2026-12').first;

      expect(profile, DemoSeedData.profile);
      expect(summaries, await repo.rebuildMonthSummaries(uid));

      final dec21 = LedgerCalculator.computeDaySnapshot(
        dateKey: '2026-12-21',
        profile: profile!,
        allMonthSummaries: summaries,
        currentMonthEntries: decEntries,
      );
      expect(dec21.carryForwardPaisa, 1385000);
      expect(dec21.dayJomaPaisa, 500000);
      expect(dec21.dayKhorochPaisa, 40000);
      expect(dec21.closingCarryPaisa, 1845000);

      final bookCash = LedgerCalculator.computeBookCashPaisa(
        upToDateKey: '2026-12-21',
        profile: profile,
        allMonthSummaries: summaries,
        currentMonthEntries: decEntries,
      );
      expect(bookCash, 285000);
    });
  });

  group('FirestoreBakiRepository & FirestoreMilanRepository with FakeFirebaseFirestore', () {
    test('supports add, partial settle, edit, archive, delete, and matches summarizePerson', () async {
      final fakeFs = FakeFirebaseFirestore();
      final repo = FirestoreBakiRepository(firestore: fakeFs);

      repo.addPersonWithTxn(
        uid: uid,
        name: 'তানভীর ভাই',
        phone: '01711000001',
        note: 'মেসের বাজার',
        amountPaisa: 120000,
        direction: BakiDirection.pabo,
        dateKey: '2026-12-15',
      );
      await Future<void>.delayed(Duration.zero);

      final people1 = await repo.watchPeople(uid).first;
      expect(people1.length, 1);
      final tanvir = people1.first;

      // Record partial receipt of 500 Tk.
      repo.addTxnToPerson(
        uid: uid,
        person: tanvir,
        amountPaisa: 50000,
        deltaPaisa: -50000,
        kind: BakiTxnKind.received,
        description: 'টাকা পেলাম',
        dateKey: '2026-12-21',
      );
      await Future<void>.delayed(Duration.zero);

      final people2 = await repo.watchPeople(uid).first;
      final txns = await repo.watchPersonTxns(uid, tanvir.id).first;
      final summarized = BakiCalculator.summarizePerson(txns);
      expect(people2.first.netBalancePaisa, 70000);
      expect(summarized.netBalancePaisa, people2.first.netBalancePaisa);

      // Edit phone and note.
      repo.updatePerson(
        uid: uid,
        person: people2.first,
        name: 'তানভীর',
        phone: '01811000009',
        note: 'বাজার',
      );
      await Future<void>.delayed(Duration.zero);
      final people3 = await repo.watchPeople(uid).first;
      expect(people3.first.name, 'তানভীর');
      expect(people3.first.phone, '01811000009');

      // Archive hides from active filter.
      repo.archivePerson(uid: uid, personId: tanvir.id);
      await Future<void>.delayed(Duration.zero);
      final people4 = await repo.watchPeople(uid).first;
      expect(people4.first.archived, isTrue);
      expect(BakiCalculator.filterPeople(people4, BakiFilter.all), isEmpty);

      // Delete removes person and txns.
      await repo.deletePerson(uid: uid, personId: tanvir.id);
      await Future<void>.delayed(Duration.zero);
      expect(await repo.watchPeople(uid).first, isEmpty);
      expect(await repo.watchPersonTxns(uid, tanvir.id).first, isEmpty);
    });

    test('FirestoreMilanRepository saves and streams sealed reconciliation', () async {
      final fakeFs = FakeFirebaseFirestore();
      final repo = FirestoreMilanRepository(firestore: fakeFs);

      final record = ReconciliationRecord(
        date: '2026-12-21',
        monthKey: '2026-12',
        bookPaisa: 280000,
        countedPaisa: 280000,
        noteCounts: DemoSeedData.initialMilanNoteCounts,
        sealed: true,
        createdAt: DateTime(2026, 12, 21, 21),
      );
      repo.saveReconciliation(uid, record);
      await Future<void>.delayed(Duration.zero);

      final loaded = await repo.watchReconciliation(uid, '2026-12-21').first;
      expect(loaded, isNotNull);
      expect(loaded!.sealed, isTrue);
      expect(loaded.bookPaisa, 280000);
      expect(loaded.countedPaisa, 280000);
      expect(loaded.differencePaisa, 0);
    });
  });
}
