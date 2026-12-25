import 'dart:async';
import 'dart:math' as math;

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/core/config/app_config.dart';
import 'package:lal_khata/core/data/demo_seed_data.dart';
import 'package:lal_khata/core/utils/bangla_formatters.dart';
import 'package:lal_khata/core/utils/date_key.dart';
import 'package:lal_khata/core/widgets/bangla_keypad.dart';
import 'package:lal_khata/core/widgets/ledger_animations.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/domain/app_user.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/auth/presentation/auth_screen.dart';
import 'package:lal_khata/features/auth/presentation/welcome_screen.dart';
import 'package:lal_khata/features/baki/data/baki_repository.dart';
import 'package:lal_khata/features/baki/domain/baki_models.dart';
import 'package:lal_khata/features/baki/presentation/baki_providers.dart';
import 'package:lal_khata/features/baki/presentation/baki_screen.dart';
import 'package:lal_khata/features/bazar_list/data/bazar_list_repository.dart';
import 'package:lal_khata/features/bazar_list/domain/bazar_list_models.dart';
import 'package:lal_khata/features/bazar_list/presentation/bazar_list_providers.dart';
import 'package:lal_khata/features/bazar_list/presentation/bazar_list_screen.dart';
import 'package:lal_khata/features/cover/presentation/cover_screen.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/domain/ledger_calculator.dart';
import 'package:lal_khata/features/ledger/domain/ledger_models.dart';
import 'package:lal_khata/features/ledger/presentation/date_jump_search_sheet.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_page_screen.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_providers.dart';
import 'package:lal_khata/features/ledger/presentation/opening_balances_sheet.dart';
import 'package:lal_khata/features/milan/data/milan_repository.dart';
import 'package:lal_khata/features/milan/domain/milan_models.dart';
import 'package:lal_khata/features/milan/presentation/milan_providers.dart';
import 'package:lal_khata/features/milan/presentation/milan_screen.dart';
import 'package:lal_khata/features/month/presentation/month_summary_screen.dart';
import 'package:lal_khata/features/security/app_lock.dart';
import 'package:lal_khata/features/security/app_lock_screen.dart';
import 'package:lal_khata/features/write/domain/mobile_money_sms_parser.dart';
import 'package:lal_khata/features/write/presentation/write_entry_screen.dart';
import 'package:lal_khata/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _QaLocalAuthGateway implements LocalAuthGateway {
  _QaLocalAuthGateway({this.supported = true, this.authResult = true});
  bool supported;
  bool authResult;
  @override
  Future<bool> isDeviceSupported() async => supported;
  @override
  Future<bool> authenticate({required String localizedReason}) async =>
      authResult;
}

class _FailingLedgerRepository extends InMemoryLedgerRepository {
  @override
  Stream<List<MonthSummary>> watchMonthSummaries(String uid) =>
      Stream<List<MonthSummary>>.error(Exception('offline-err'));

  @override
  Stream<List<LedgerEntry>> watchMonthEntries(String uid, String monthKey) =>
      Stream<List<LedgerEntry>>.error(Exception('offline-err'));
}

class _LoadingLedgerRepository extends InMemoryLedgerRepository {
  @override
  Stream<List<MonthSummary>> watchMonthSummaries(String uid) =>
      const Stream.empty();

  @override
  Stream<List<LedgerEntry>> watchMonthEntries(String uid, String monthKey) =>
      const Stream.empty();
}

/// Checks if a Bangla-locale rendered screen has leaked ASCII words other than
/// explicitly permitted tokens (brand subtitle, language button, phone/email).
List<String> _findUnexpectedEnglishWords(WidgetTester tester) {
  const allowed = {
    'lal',
    'khata',
    'english',
    'bkash',
    'firebase',
    'sms',
    'sifat',
    'khan',
    'github',
  };
  final leaks = <String>[];
  final asciiWord = RegExp(r'[A-Za-z]{2,}');
  for (final element in find.byType(Text).evaluate()) {
    final textWidget = element.widget as Text;
    final str = textWidget.data ?? textWidget.textSpan?.toPlainText() ?? '';
    for (final m in asciiWord.allMatches(str)) {
      final w = m.group(0)!;
      if (!allowed.contains(w.toLowerCase()) && !str.contains('@')) {
        leaks.add('$w (in "$str")');
      }
    }
  }
  return leaks;
}

/// Checks for leaked ASCII digits (`0-9`) on Bangla screens (ignoring phone/email).
List<String> _findUnexpectedAsciiDigits(WidgetTester tester) {
  final leaks = <String>[];
  final asciiDigit = RegExp(r'[0-9]');
  for (final element in find.byType(Text).evaluate()) {
    final textWidget = element.widget as Text;
    final str = textWidget.data ?? textWidget.textSpan?.toPlainText() ?? '';
    if (str.contains('@') || RegExp(r'^01[3-9]\d{8}$').hasMatch(str.trim())) {
      continue;
    }
    if (asciiDigit.hasMatch(str)) {
      leaks.add(str);
    }
  }
  return leaks;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 1 — Release Flag Guards', () {
    test('USE_EMULATOR and DEMO_MODE are always ignored in release mode', () {
      final rel = AppConfig.resolveRuntimeFlags(
        isReleaseMode: true,
        useEmulatorFlag: true,
        demoModeFlag: true,
      );
      expect(rel.useEmulator, isFalse);
      expect(rel.demoMode, isFalse);

      final dbg = AppConfig.resolveRuntimeFlags(
        isReleaseMode: false,
        useEmulatorFlag: true,
        demoModeFlag: false,
      );
      expect(dbg.useEmulator, isTrue);
      expect(dbg.demoMode, isFalse);
    });
  });

  group('Phase 3 — Money Logic Edge & Property Tests', () {
    test(
      '3a. Carry chain invariant (day D+1 carry == day D closing) over 500 random entry sequences incl. empty days, year boundary & leap day 2028-02-29',
      () {
        final rng = math.Random(20261221);
        final calendarDates = <String>[
          '2026-12-28',
          '2026-12-29',
          '2026-12-30',
          '2026-12-31',
          '2027-01-01',
          '2027-01-02',
          '2027-01-03',
          '2028-02-27',
          '2028-02-28',
          '2028-02-29',
          '2028-03-01',
          '2028-03-02',
        ];

        for (var seq = 0; seq < 500; seq++) {
          final profile = UserLedgerProfile(
            displayName: 'Test',
            openingCashPaisa: rng.nextInt(500000),
            openingBkashPaisa: rng.nextInt(500000),
            openingCardPaisa: rng.nextInt(500000),
            openingDate: '2026-12-28',
          );

          final entryCount = rng.nextInt(25);
          final entries = <LedgerEntry>[];
          for (var i = 0; i < entryCount; i++) {
            final date = calendarDates[rng.nextInt(calendarDates.length)];
            entries.add(
              LedgerEntry(
                id: 's$seq-e$i',
                type: rng.nextBool() ? EntryType.joma : EntryType.khoroch,
                amountPaisa: 1 + rng.nextInt(250000),
                description: 'Entry $i',
                category: rng.nextBool()
                    ? EntryCategory.values[rng.nextInt(
                        EntryCategory.values.length,
                      )]
                    : null,
                source: PaymentSource.values[rng.nextInt(3)],
                date: date,
                monthKey: DateKey.monthOf(date),
                createdAt: DateKey.parse(date).add(Duration(minutes: i)),
              ),
            );
          }

          final summaries = LedgerCalculator.rebuildMonthSummaries(entries);

          // Check contiguous runs across year boundary and leap day.
          for (final run in [
            [
              '2026-12-28',
              '2026-12-29',
              '2026-12-30',
              '2026-12-31',
              '2027-01-01',
              '2027-01-02',
              '2027-01-03',
            ],
            [
              '2028-02-27',
              '2028-02-28',
              '2028-02-29',
              '2028-03-01',
              '2028-03-02',
            ],
          ]) {
            DayLedgerSnapshot? prev;
            for (final day in run) {
              final mk = DateKey.monthOf(day);
              final monthEntries =
                  entries.where((e) => e.monthKey == mk).toList();
              final snap = LedgerCalculator.computeDaySnapshot(
                dateKey: day,
                profile: profile,
                allMonthSummaries: summaries,
                currentMonthEntries: monthEntries,
              );
              if (prev != null) {
                expect(
                  snap.carryForwardPaisa,
                  prev.closingCarryPaisa,
                  reason: 'Seq $seq: $day carry must equal ${prev.dateKey} closing',
                );
              }
              prev = snap;
            }
          }
        }
      },
    );

    test(
      '3b. Edit (amount, source, category, cross-day & cross-month date) and delete keep monthSummaries == rebuild and recompute later pages',
      () async {
        final fakeFs = FakeFirebaseFirestore();
        final repo = FirestoreLedgerRepository(firestore: fakeFs);
        const uid = 'qa-3b';
        const profile = UserLedgerProfile(
          displayName: 'QA',
          openingCashPaisa: 100000,
          openingDate: '2026-11-01',
        );
        repo.saveProfile(uid, profile);

        Future<void> assertSummariesMatchRebuild() async {
          await Future<void>.delayed(Duration.zero);
          final stored = await repo.watchMonthSummaries(uid).first;
          final allEntriesSnap = await fakeFs
              .collection('users')
              .doc(uid)
              .collection('entries')
              .get();
          final allEntries =
              allEntriesSnap.docs.map(LedgerEntry.fromFirestore).toList();
          final rebuilt = LedgerCalculator.rebuildMonthSummaries(allEntries);
          final nonEmptyStored = stored
              .where((s) =>
                  s.entryCount != 0 ||
                  s.totalJomaPaisa != 0 ||
                  s.totalKhorochPaisa != 0)
              .toList();
          expect(nonEmptyStored, rebuilt);
        }

        final e1 = repo.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.khoroch,
            amountPaisa: 25000,
            description: 'নভেম্বর বাজার',
            category: EntryCategory.bazar,
            source: PaymentSource.cash,
            date: '2026-11-10',
            monthKey: '2026-11',
            createdAt: DateTime(2026, 11, 10, 10),
          ),
        );
        await assertSummariesMatchRebuild();

        final e2 = repo.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.joma,
            amountPaisa: 50000,
            description: 'ডিসেম্বর জমা',
            category: null,
            source: PaymentSource.bkash,
            date: '2026-12-05',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 5, 11),
          ),
        );
        await assertSummariesMatchRebuild();

        // Move e1 across months (Nov 10 -> Dec 02), change amount/source/category.
        final e1Moved = e1.copyWith(
          amountPaisa: 40000,
          source: PaymentSource.bkash,
          category: EntryCategory.bill,
          date: '2026-12-02',
          monthKey: '2026-12',
        );
        repo.updateEntry(uid, previous: e1, next: e1Moved);
        await assertSummariesMatchRebuild();

        // Verify Dec 05 page carry reflects moved entry (1000 - 400 = 600).
        final summaries = await repo.watchMonthSummaries(uid).first;
        final decEntries = await repo.watchMonthEntries(uid, '2026-12').first;
        final dec05 = LedgerCalculator.computeDaySnapshot(
          dateKey: '2026-12-05',
          profile: profile,
          allMonthSummaries: summaries,
          currentMonthEntries: decEntries,
        );
        expect(dec05.carryForwardPaisa, 60000);
        expect(dec05.closingCarryPaisa, 110000);

        // Delete e2 -> recomputes Dec 05 closing to 600 & summaries match rebuild.
        repo.deleteEntry(uid, e2);
        await assertSummariesMatchRebuild();

        final summariesAfterDel = await repo.watchMonthSummaries(uid).first;
        final decEntriesAfterDel =
            await repo.watchMonthEntries(uid, '2026-12').first;
        final dec05AfterDel = LedgerCalculator.computeDaySnapshot(
          dateKey: '2026-12-05',
          profile: profile,
          allMonthSummaries: summariesAfterDel,
          currentMonthEntries: decEntriesAfterDel,
        );
        expect(dec05AfterDel.closingCarryPaisa, 60000);
      },
    );

    test('3c. Pre-openingDate entries are summed into carry alongside opening balances', () {
      const profile = UserLedgerProfile(
        displayName: 'Test',
        openingCashPaisa: 100000, // ৳ 1,000
        openingDate: '2026-12-10',
      );
      final entries = [
        LedgerEntry(
          id: 'pre-1',
          type: EntryType.khoroch,
          amountPaisa: 20000, // -৳ 200 dated BEFORE openingDate
          description: 'আগের খরচ',
          category: EntryCategory.food,
          source: PaymentSource.cash,
          date: '2026-12-01',
          monthKey: '2026-12',
          createdAt: DateTime(2026, 12, 1, 10),
        ),
      ];
      final snap = LedgerCalculator.computeDaySnapshot(
        dateKey: '2026-12-10',
        profile: profile,
        allMonthSummaries: LedgerCalculator.rebuildMonthSummaries(entries),
        currentMonthEntries: entries,
      );
      // Documents actual behavior: pre-openingDate entries DO affect carry (1,000 - 200 = 800).
      expect(snap.carryForwardPaisa, 80000);
    });

    test('3d & 3e. Negative balances, very large amounts, zero, and 1 poisha formatting', () {
      expect(BanglaFormatters.formatPaisa(-125050, withSymbol: true), '-৳ ১,২৫০.৫০');
      expect(BanglaFormatters.formatPaisa(-50000), '-৫০০');
      expect(BanglaFormatters.formatPaisa(999999999, withSymbol: true), '৳ ৯৯,৯৯,৯৯৯.৯৯');
      expect(BanglaFormatters.formatPaisa(9999999999, withSymbol: true), '৳ ৯,৯৯,৯৯,৯৯৯.৯৯');
      expect(BanglaFormatters.formatPaisa(0, withSymbol: true), '৳ ০');
      expect(BanglaFormatters.formatPaisa(1, withSymbol: true), '৳ ০.০১');
      expect(BanglaFormatters.parseTakaToPaisa('0.01'), 1);
      expect(BanglaFormatters.parseTakaToPaisa('99,99,999.99'), 999999999);
      expect(BanglaFormatters.parseTakaToPaisa('9,99,99,999.99'), 9999999999);
    });

    test('3f. Baki add pabo, partial payment, full settle, txn removal summary', () {
      final txns = [
        BakiTxn(
          id: 't1',
          amountPaisa: 100000,
          deltaPaisa: 100000,
          kind: BakiTxnKind.pabo,
          description: 'ধার',
          date: '2026-12-10',
          createdAt: DateTime(2026, 12, 10, 10),
        ),
        BakiTxn(
          id: 't2',
          amountPaisa: 40000,
          deltaPaisa: -40000,
          kind: BakiTxnKind.received,
          description: 'আংশিক পেলাম',
          date: '2026-12-12',
          createdAt: DateTime(2026, 12, 12, 10),
        ),
      ];
      final partialSummary = BakiCalculator.summarizePerson(txns);
      expect(partialSummary.netBalancePaisa, 60000);
      expect(partialSummary.isSettled, isFalse);

      // Settle fully
      final settledTxns = [
        ...txns,
        BakiTxn(
          id: 't3',
          amountPaisa: 60000,
          deltaPaisa: -60000,
          kind: BakiTxnKind.received,
          description: 'বাকি শোধ',
          date: '2026-12-15',
          createdAt: DateTime(2026, 12, 15, 10),
        ),
      ];
      final settledSummary = BakiCalculator.summarizePerson(settledTxns);
      expect(settledSummary.netBalancePaisa, 0);
      expect(settledSummary.isSettled, isTrue);

      // Removing a txn recomputes cleanly
      final afterDelete = BakiCalculator.summarizePerson([txns[0], settledTxns[2]]);
      expect(afterDelete.netBalancePaisa, 40000);
    });

    test('3h. Local calendar date keys at 00:30 and 23:45 stay on 2026-12-24 without UTC shift', () {
      final early = resolveClockNow(
        isDebugMode: true,
        fakeTodayOverride: '',
        systemClock: () => DateTime(2026, 12, 24, 0, 30),
      );
      final late = resolveClockNow(
        isDebugMode: true,
        fakeTodayOverride: '',
        systemClock: () => DateTime(2026, 12, 24, 23, 45),
      );
      expect(DateKey.fromDateTime(early), '2026-12-24');
      expect(DateKey.fromDateTime(late), '2026-12-24');
      expect(DateKey.monthFromDateTime(early), '2026-12');
      expect(DateKey.monthFromDateTime(late), '2026-12');
    });
  });

  group('Phase 3g & Phase 6 — Milan Persistence Across Restart & Once-Per-Day Seal', () {
    test('canStampSeal rejects future days, unmatched balances, and already-sealed days', () {
      expect(
        MilanCalculator.canStampSeal(
          targetDateKey: '2026-12-22',
          todayKey: '2026-12-21',
          isMatched: true,
          existingRecord: null,
        ),
        isFalse,
      );
      expect(
        MilanCalculator.canStampSeal(
          targetDateKey: '2026-12-21',
          todayKey: '2026-12-21',
          isMatched: false,
          existingRecord: null,
        ),
        isFalse,
      );
      expect(
        MilanCalculator.canStampSeal(
          targetDateKey: '2026-12-21',
          todayKey: '2026-12-21',
          isMatched: true,
          existingRecord: ReconciliationRecord(
            date: '2026-12-21',
            monthKey: '2026-12',
            bookPaisa: 10000,
            countedPaisa: 10000,
            noteCounts: MilanCalculator.emptyCounts(),
            sealed: true,
            createdAt: DateTime(2026, 12, 21, 20),
          ),
        ),
        isFalse,
      );
      expect(
        MilanCalculator.canStampSeal(
          targetDateKey: '2026-12-21',
          todayKey: '2026-12-21',
          isMatched: true,
          existingRecord: null,
        ),
        isTrue,
      );
    });

    testWidgets(
      'Milan sealed state & note counts persist across app restart (no duplicate adjustment prompt)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final fakeFs = FakeFirebaseFirestore();
        final ledgerRepo = FirestoreLedgerRepository(firestore: fakeFs);
        final milanRepo = FirestoreMilanRepository(firestore: fakeFs);
        const user = AppUser(
          uid: 'milan-restart-uid',
          email: 'milan@test.com',
          displayName: 'রাফি',
        );
        final authRepo = DemoAuthRepository(initialUser: user);
        addTearDown(authRepo.dispose);

        await tester.runAsync(() async {
          await ledgerRepo.seedDemoLedger(user.uid);
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });

        // Session 1: Open Milan, count 2,800 (book is 2,850), write অজানা খরচ once, stamp seal.
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(true),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 20)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
              milanRepositoryProvider.overrideWithValue(milanRepo),
            ],
            child: const MaterialApp(
              locale: Locale('bn'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: MilanScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Count 2x1000 + 1x500 + 3x100 = 2,800
        await tester.tap(find.byKey(const ValueKey('milan_inc_1000')));
        await tester.tap(find.byKey(const ValueKey('milan_inc_1000')));
        await tester.tap(find.byKey(const ValueKey('milan_inc_500')));
        await tester.tap(find.byKey(const ValueKey('milan_inc_100')));
        await tester.tap(find.byKey(const ValueKey('milan_inc_100')));
        await tester.tap(find.byKey(const ValueKey('milan_inc_100')));
        await tester.pumpAndSettle();

        expect(find.text('৳ ৫০ কম পাওয়া গেছে'), findsOneWidget);
        final adjBtn = find.text('অজানা খরচ হিসেবে লিখুন');
        await tester.ensureVisible(adjBtn);
        await tester.tap(adjBtn);
        await tester.pumpAndSettle();

        expect(find.text('হিসাব মিলেছে'), findsOneWidget);
        await tester.tap(find.text('সিল দিন'));
        await tester.pumpAndSettle();
        expect(find.text('সিল দেওয়া হয়েছে'), findsOneWidget);

        // Session 2: Simulate full app restart (brand new ProviderScope, same FakeFirebaseFirestore).
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(true),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 21)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
              milanRepositoryProvider.overrideWithValue(milanRepo),
            ],
            child: const MaterialApp(
              locale: Locale('bn'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: MilanScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // MUST still show sealed state and MUST NOT prompt another adjustment!
        expect(find.text('সিল দেওয়া হয়েছে'), findsOneWidget);
        expect(find.text('অজানা খরচ হিসেবে লিখুন'), findsNothing);
        expect(find.text('৳ ২,৮০০'), findsNWidgets(2)); // খাতায় আছে & আপনি গুনলেন
      },
    );
  });

  group('Phase 6 — SMS Parser (bKash, Nagad, Rocket & Ambiguity)', () {
    test('Handles bKash, Nagad, Rocket, Bangla digits, fee/balance isolation, and rejects ambiguity/garbage', () {
      // bKash Tk 1,250.50 with fee & balance
      expect(
        parseMobileMoneySms(
          'You have received Tk 1,250.50 from 01711112222. Fee Tk 5.00. Balance Tk 9,500.00.',
        ),
        const ParsedMobileMoneySms(
          type: EntryType.joma,
          amountPaisa: 125050,
          counterpartyNumber: '01711112222',
        ),
      );

      // Bangla currency + Bangla digits
      expect(
        parseMobileMoneySms(
          'Cash Out ৳১,২৫০ সফল হয়েছে। নম্বর 01811223344। চার্জ ৳১৮.৫০। ব্যালেন্স ৳৪,০০০।',
        ),
        const ParsedMobileMoneySms(
          type: EntryType.khoroch,
          amountPaisa: 125000,
          counterpartyNumber: '01811223344',
        ),
      );

      // Nagad-style Money Received / Cash-In / Send Money / Payment
      expect(
        parseMobileMoneySms(
          'Money Received. Amount: Tk 750.00 Sender: 01912345678 TxnID: 71A2B3C4 Balance: Tk 2,350.00',
        ),
        const ParsedMobileMoneySms(
          type: EntryType.joma,
          amountPaisa: 75000,
          counterpartyNumber: '01912345678',
        ),
      );
      expect(
        parseMobileMoneySms(
          'Cash-In Successful. Amount: Tk 2,000.00 Uddokta: 01612345678 Comm: Tk 0.00 Balance: Tk 4,350.00',
        ),
        const ParsedMobileMoneySms(
          type: EntryType.joma,
          amountPaisa: 200000,
          counterpartyNumber: '01612345678',
        ),
      );
      expect(
        parseMobileMoneySms(
          'Send Money Successful. Amount: Tk 300.00 Receiver: 01512345678 Charge: Tk 5.00 Balance: Tk 4,045.00',
        ),
        const ParsedMobileMoneySms(
          type: EntryType.khoroch,
          amountPaisa: 30000,
          counterpartyNumber: '01512345678',
        ),
      );

      // Rocket-style BDT + 12-digit A/C + Bal:
      expect(
        parseMobileMoneySms(
          'Cash Out to A/C:017123456789 BDT 1,500.00 Fee:BDT 25.00 Bal:BDT 6,475.00 TxnId:1234567890',
        ),
        const ParsedMobileMoneySms(
          type: EntryType.khoroch,
          amountPaisa: 150000,
          counterpartyNumber: '017123456789',
        ),
      );
      expect(
        parseMobileMoneySms(
          'Payment of BDT 650.00 to 018123456780 successful. Fee: BDT 0.00. Bal: BDT 5,825.00.',
        ),
        const ParsedMobileMoneySms(
          type: EntryType.khoroch,
          amountPaisa: 65000,
          counterpartyNumber: '018123456780',
        ),
      );

      // Ambiguous: TWO transaction amounts in one SMS -> MUST return null (never guess!)
      expect(
        parseMobileMoneySms(
          'Payment of Tk 500.00 and Send Money Tk 300.00 successful. Balance Tk 2,000.00.',
        ),
        isNull,
      );

      // Ambiguous: NO transaction direction keyword -> MUST return null (never guess!)
      expect(
        parseMobileMoneySms('The shirt costs Tk 1,200 at the mall.'),
        isNull,
      );

      // Balance/fee only, empty string, garbage -> null
      expect(parseMobileMoneySms(''), isNull);
      expect(parseMobileMoneySms('   \n  '), isNull);
      expect(parseMobileMoneySms('asdfghjkl 123456'), isNull);
      expect(parseMobileMoneySms('New Balance Tk 5,000.00 Fee Tk 10.00'), isNull);
    });
  });

  group('Phase 5 — Keypad Validation & Back Navigation', () {
    test('BanglaKeypad rejects second decimal point, leading zeros, and >2 decimals', () {
      expect(BanglaKeypad.appendDigit('', '0'), '0');
      expect(BanglaKeypad.appendDigit('0', '0'), '0');
      expect(BanglaKeypad.appendDigit('0', '5'), '5');
      expect(BanglaKeypad.appendDecimal(''), '0.');
      expect(BanglaKeypad.appendDecimal('12.5'), '12.5'); // rejects 2nd dot
      expect(BanglaKeypad.appendDigit('12.34', '5'), '12.34'); // rejects 3rd decimal
      expect(BanglaKeypad.appendDigit('12.3', '4'), '12.34');
      expect(BanglaKeypad.backspace('12.3'), '12.');
      expect(BanglaKeypad.backspace(''), '');
    });

    testWidgets('Hardware Back on /baki and /milan goes to Today; Back on /page goes to Cover', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final authRepo = DemoAuthRepository(
        initialUser: DemoAuthRepository.defaultDemoUser,
      );
      addTearDown(authRepo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            firebaseReadyProvider.overrideWithValue(false),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
            authRepositoryProvider.overrideWithValue(authRepo),
          ],
          child: const LalKhataApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Cover -> Today -> Baki
      await tester.tap(find.text('আজকের পাতা খুলুন'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('বাকি'));
      await tester.pumpAndSettle();
      expect(find.text('বাকির খাতা'), findsOneWidget);

      // System Back on /baki -> should return to Today (/page/2026-12-21)
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('আজকের পাতা'), findsOneWidget);

      // System Back on /page -> should return to Cover (/cover)
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('আজকের পাতা খুলুন'), findsOneWidget);
    });
  });

  group('Phase 5 & 6 — Accessibility disableAnimations & Rapid Swipes', () {
    testWidgets(
      'disableAnimations degrades page switch to zero animation; rapid swipes across month boundary never throw',
      (tester) async {
        const size = Size(390, 844);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(size: size, disableAnimations: true),
            child: ProviderScope(
              overrides: [
                firebaseReadyProvider.overrideWithValue(false),
                clockProvider.overrideWithValue(() => DateTime(2026, 12, 1, 12)),
                authRepositoryProvider.overrideWithValue(authRepo),
              ],
              child: const LalKhataApp(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('আজকের পাতা খুলুন'));
        await tester.pumpAndSettle();
        expect(find.text('পাতা ১'), findsOneWidget);

        // Swipe right -> 2026-11-30 (month boundary) with disableAnimations=true:
        // Must have NO SlideTransition and NO LedgerPageTurnTransition.
        await tester.fling(find.text('পূর্বের জের'), const Offset(300, 0), 1000);
        await tester.pump();
        expect(find.byType(LedgerPageTurnTransition), findsNothing);
        expect(find.byType(SlideTransition), findsNothing);
        await tester.pumpAndSettle();
        expect(find.text('পাতা ৩০'), findsOneWidget);

        // Rapid swipes back and forth without waiting for settle.
        for (var i = 0; i < 4; i++) {
          await tester.fling(
            find.byKey(const ValueKey('ledger_swipe_area')),
            const Offset(-280, 0),
            900,
          );
          await tester.pump(const Duration(milliseconds: 50));
          await tester.fling(
            find.byKey(const ValueKey('ledger_swipe_area')),
            const Offset(280, 0),
            900,
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Phase 5 — Full Screen Matrix (360x640 & 411x891, textScale 1.0 & 1.5, Light & Dark)', () {
    final configs = [
      (name: '360x640 s1.0 light', size: const Size(360, 640), scale: 1.0, dark: false),
      (name: '360x640 s1.5 dark', size: const Size(360, 640), scale: 1.5, dark: true),
      (name: '411x891 s1.0 dark', size: const Size(411, 891), scale: 1.0, dark: true),
      (name: '411x891 s1.5 light', size: const Size(411, 891), scale: 1.5, dark: false),
    ];

    Widget wrapScreen(
      Widget child, {
      required Size size,
      required double scale,
      required bool dark,
      required List<Override> overrides,
    }) {
      return MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(scale),
          platformBrightness: dark ? Brightness.dark : Brightness.light,
        ),
        child: ProviderScope(
          key: UniqueKey(),
          overrides: overrides,
          child: MaterialApp(
            key: UniqueKey(),
            locale: const Locale('bn'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: child,
          ),
        ),
      );
    }

    for (final cfg in configs) {
      testWidgets('All core screens render cleanly without overflow (${cfg.name})', (
        tester,
      ) async {
        tester.view.physicalSize = cfg.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        final ledgerRepo = InMemoryLedgerRepository();
        final bakiRepo = InMemoryBakiRepository();
        final milanRepo = InMemoryMilanRepository();
        final listRepo = InMemoryBazarListRepository(
          initialItems: [
            BazarListItem(
              id: 'i1',
              name: 'চাল',
              estimatePaisa: 75000,
              checked: true,
              createdAt: DateTime(2026, 12, 21, 9),
            ),
          ],
        );
        final fakeAuth = _QaLocalAuthGateway();
        addTearDown(() {
          authRepo.dispose();
          ledgerRepo.dispose();
          bakiRepo.dispose();
          milanRepo.dispose();
          listRepo.dispose();
        });

        final overrides = <Override>[
          firebaseReadyProvider.overrideWithValue(false),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
          authRepositoryProvider.overrideWithValue(authRepo),
          ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
          bakiRepositoryProvider.overrideWithValue(bakiRepo),
          milanRepositoryProvider.overrideWithValue(milanRepo),
          bazarListRepositoryProvider.overrideWithValue(listRepo),
          localAuthGatewayProvider.overrideWithValue(fakeAuth),
        ];

        final screens = <String, Widget>{
          'Cover': const CoverScreen(),
          'Auth': const AuthScreen(),
          'Welcome': const WelcomeScreen(),
          'LedgerPage': const LedgerPageScreen(dateKey: '2026-12-21'),
          'WriteEntry': const WriteEntryScreen(dateKey: '2026-12-21'),
          'Baki': const BakiScreen(),
          'Milan': const MilanScreen(),
          'MonthSummary': const MonthSummaryScreen(monthKey: '2026-12'),
          'BazarList': const BazarListScreen(),
          'AppLock': const AppLockScreen(),
          'DateJump': const Scaffold(
            body: DateJumpSearchSheet(initialDateKey: '2026-12-21'),
          ),
        };

        for (final entry in screens.entries) {
          await tester.pumpWidget(
            wrapScreen(
              entry.value,
              size: cfg.size,
              scale: cfg.scale,
              dark: cfg.dark,
              overrides: overrides,
            ),
          );
          await tester.pumpAndSettle();

          final exc = tester.takeException();
          expect(
            exc,
            isNull,
            reason: '${entry.key} threw exception on ${cfg.name}: $exc',
          );

          if (cfg.scale == 1.0 && !cfg.dark) {
            expect(
              _findUnexpectedEnglishWords(tester),
              isEmpty,
              reason: '${entry.key} had unexpected English words in bn locale',
            );
            expect(
              _findUnexpectedAsciiDigits(tester),
              isEmpty,
              reason: '${entry.key} had unexpected ASCII digits in bn locale',
            );
          }
        }

        // Also test Opening Balances sheet, Cover Settings sheet, Baki Add/Settle sheets, and SMS Paste sheet.
        await tester.pumpWidget(
          wrapScreen(
            Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const ValueKey('open_opening_sheet'),
                    onPressed: () => showOpeningBalancesEditSheet(
                      ctx,
                      currentProfile: DemoSeedData.profile,
                    ),
                    child: const Text('খুলুন'),
                  ),
                ),
              ),
            ),
            size: cfg.size,
            scale: cfg.scale,
            dark: cfg.dark,
            overrides: overrides,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('open_opening_sheet')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Cover Settings sheet (App Lock, Daily Reminder, Opening Balances, Delete Account)
        await tester.pumpWidget(
          wrapScreen(
            const CoverScreen(),
            size: cfg.size,
            scale: cfg.scale,
            dark: cfg.dark,
            overrides: overrides,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('cover_name_row')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Write screen SMS Paste sheet
        await tester.pumpWidget(
          wrapScreen(
            const WriteEntryScreen(dateKey: '2026-12-21'),
            size: cfg.size,
            scale: cfg.scale,
            dark: cfg.dark,
            overrides: overrides,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('write_sms_paste_btn')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Baki Add & Settle sheets
        await tester.pumpWidget(
          wrapScreen(
            const BakiScreen(),
            size: cfg.size,
            scale: cfg.scale,
            dark: cfg.dark,
            overrides: overrides,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('baki_add_button')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        Navigator.of(tester.element(find.byKey(const ValueKey('baki_add_save')))).pop();
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('baki_settle_person-tanvir')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Primary tap targets >= 48dp, Semantics labels, and loading/empty/error states render cleanly', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final authRepo = DemoAuthRepository(
        initialUser: DemoAuthRepository.defaultDemoUser,
      );
      addTearDown(authRepo.dispose);

      // 1. Check primary button heights on Baki, Milan, BazarList.
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            firebaseReadyProvider.overrideWithValue(false),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
            authRepositoryProvider.overrideWithValue(authRepo),
          ],
          child: const MaterialApp(
            locale: Locale('bn'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: BakiScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('baki_tagada_person-tanvir'))).height,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('baki_settle_person-tanvir'))).height,
        greaterThanOrEqualTo(48),
      );

      // Milan primary CTA >= 48dp
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            firebaseReadyProvider.overrideWithValue(false),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
            authRepositoryProvider.overrideWithValue(authRepo),
          ],
          child: const MaterialApp(
            locale: Locale('bn'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: MilanScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final milanCta = find.ancestor(
        of: find.text('অজানা খরচ হিসেবে লিখুন'),
        matching: find.byType(ElevatedButton),
      );
      expect(tester.getSize(milanCta).height, greaterThanOrEqualTo(48));

      // BazarList Add button >= 48dp
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            firebaseReadyProvider.overrideWithValue(false),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
            authRepositoryProvider.overrideWithValue(authRepo),
          ],
          child: const MaterialApp(
            locale: Locale('bn'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: BazarListScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('bazar_item_add_btn'))).height,
        greaterThanOrEqualTo(48),
      );

      // Semantics on LedgerPageScreen money rows & Write button
      final semanticsHandle = tester.ensureSemantics();
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            firebaseReadyProvider.overrideWithValue(false),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
            authRepositoryProvider.overrideWithValue(authRepo),
          ],
          child: const MaterialApp(
            locale: Locale('bn'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: LedgerPageScreen(dateKey: '2026-12-21'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('পূর্বের জের')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('সকালের নাস্তা')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('আজকের যোগফল')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('পরের পাতায় জের')), findsOneWidget);
      expect(find.bySemanticsLabel('লিখুন'), findsOneWidget);
      semanticsHandle.dispose();

      // Loading and Error states on LedgerPageScreen
      final loadingRepo = _LoadingLedgerRepository();
      addTearDown(loadingRepo.dispose);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            firebaseReadyProvider.overrideWithValue(false),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
            authRepositoryProvider.overrideWithValue(authRepo),
            ledgerRepositoryProvider.overrideWithValue(loadingRepo),
          ],
          child: const MaterialApp(
            locale: Locale('bn'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: LedgerPageScreen(dateKey: '2026-12-21'),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      final failingRepo = _FailingLedgerRepository();
      addTearDown(failingRepo.dispose);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            firebaseReadyProvider.overrideWithValue(false),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
            authRepositoryProvider.overrideWithValue(authRepo),
            ledgerRepositoryProvider.overrideWithValue(failingRepo),
          ],
          child: const MaterialApp(
            locale: Locale('bn'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: LedgerPageScreen(dateKey: '2026-12-21'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('কিছু একটা সমস্যা হয়েছে'), findsOneWidget);
      expect(find.text('আবার চেষ্টা করুন'), findsOneWidget);
    });
  });

  group('Phase 5 & 7 — App Lock Background Lifecycle & Offline Immediate Write', () {
    testWidgets('App Lock shows lock screen after backgrounding >30s via lifecycle', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var now = DateTime(2026, 12, 21, 10, 0, 0);
      final fakeAuth = _QaLocalAuthGateway(supported: true, authResult: true);
      final authRepo = DemoAuthRepository(
        initialUser: DemoAuthRepository.defaultDemoUser,
      );
      addTearDown(authRepo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            firebaseReadyProvider.overrideWithValue(false),
            clockProvider.overrideWithValue(() => now),
            authRepositoryProvider.overrideWithValue(authRepo),
            localAuthGatewayProvider.overrideWithValue(fakeAuth),
          ],
          child: const LalKhataApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Enable App Lock via settings sheet.
      await tester.tap(find.byKey(const ValueKey('cover_name_row')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('app_lock_switch')));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byKey(const ValueKey('app_lock_switch')))).pop();
      await tester.pumpAndSettle();

      // Background app -> advance clock 45s -> resume -> AppLockScreen overlays!
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(seconds: 45));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('app_lock_screen')), findsOneWidget);
      expect(find.text('খাতা বন্ধ আছে'), findsOneWidget);

      // Unlock returns to Cover.
      await tester.tap(find.byKey(const ValueKey('app_lock_unlock_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app_lock_screen')), findsNothing);
    });

    test('Offline write returns synchronously and updates local stream immediately', () async {
      final fakeFs = FakeFirebaseFirestore();
      final repo = FirestoreLedgerRepository(firestore: fakeFs);
      const uid = 'offline-uid';

      final emissions = <List<LedgerEntry>>[];
      final sub = repo.watchMonthEntries(uid, '2026-12').listen(emissions.add);
      addTearDown(sub.cancel);
      await Future<void>.delayed(Duration.zero);

      // addEntry is synchronous void/LedgerEntry — does NOT return Future or await commit.
      final created = repo.addEntry(
        uid,
        LedgerEntry(
          id: '',
          type: EntryType.khoroch,
          amountPaisa: 12000,
          description: 'অফলাইন চা',
          category: EntryCategory.food,
          source: PaymentSource.cash,
          date: '2026-12-21',
          monthKey: '2026-12',
          createdAt: DateTime(2026, 12, 21, 14),
        ),
      );
      expect(created.id.isNotEmpty, isTrue);

      await Future<void>.delayed(Duration.zero);
      expect(emissions.last.any((e) => e.id == created.id), isTrue);
    });
  });
}
