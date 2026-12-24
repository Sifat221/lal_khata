import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/core/data/demo_seed_data.dart';
import 'package:lal_khata/core/utils/bangla_formatters.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/domain/app_user.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/baki/data/baki_repository.dart';
import 'package:lal_khata/features/baki/domain/baki_models.dart';
import 'package:lal_khata/features/baki/presentation/baki_providers.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/domain/ledger_calculator.dart';
import 'package:lal_khata/features/ledger/domain/ledger_models.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_providers.dart';
import 'package:lal_khata/features/milan/data/milan_repository.dart';
import 'package:lal_khata/features/milan/domain/milan_models.dart';
import 'package:lal_khata/features/reminders/daily_reminder.dart';
import 'package:lal_khata/features/security/app_lock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeLocalAuthGateway implements LocalAuthGateway {
  _FakeLocalAuthGateway({this.supported = true, this.authResult = true});

  bool supported;
  bool authResult;
  int authCalls = 0;
  String? lastReason;

  @override
  Future<bool> isDeviceSupported() async => supported;

  @override
  Future<bool> authenticate({required String localizedReason}) async {
    authCalls++;
    lastReason = localizedReason;
    return authResult;
  }
}

class _FakeReminderGateway implements DailyReminderGateway {
  _FakeReminderGateway({this.permit = true});

  bool permit;
  int permissionRequests = 0;
  int scheduleCalls = 0;
  int cancelCalls = 0;
  int? lastHour;
  int? lastMinute;
  String? lastTitle;
  String? lastBody;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permit;
  }

  @override
  Future<void> scheduleDaily({
    required int hour,
    required int minute,
    required String title,
    required String body,
    String channelName = 'Daily Reminder',
    String channelDescription = 'Daily reminder notification',
  }) async {
    scheduleCalls++;
    lastHour = hour;
    lastMinute = minute;
    lastTitle = title;
    lastBody = body;
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
  }
}

class _RecentLoginFailingAuthRepo extends DemoAuthRepository {
  _RecentLoginFailingAuthRepo({super.initialUser});

  @override
  Future<void> deleteAccount() async {
    throw const AuthFailure('requires-recent-login');
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Part C — Month Summary & Category Breakdown Calculations (B1)', () {
    test(
      'Demo Dec 2026 computes opening ১০,০০০, জমা ১০,০০০, খরচ ১,৫৫০, closing ১৮,৪৫০, and sorted category percentages',
      () {
        final entries = DemoSeedData.initialEntries();
        final summaries = DemoSeedData.initialMonthSummaries();
        final decEntries = entries
            .where((e) => e.monthKey == '2026-12')
            .toList();

        final report = LedgerCalculator.computeMonthReport(
          monthKey: '2026-12',
          profile: DemoSeedData.profile,
          allMonthSummaries: summaries,
          monthEntries: decEntries,
        );

        expect(report.openingCarryPaisa, 1000000); // ৳ ১০,০০০
        expect(report.totalJomaPaisa, 1000000); // ৳ ১০,০০০
        expect(report.totalKhorochPaisa, 155000); // ৳ ১,৫৫০
        expect(report.closingCarryPaisa, 1845000); // ৳ ১৮,৪৫০

        // Source totals (exact spec: cash khoroch 1,150; bKash jama 10,000 & khoroch 400)
        expect(report.cashJomaPaisa, 0);
        expect(report.cashKhorochPaisa, 115000);
        expect(report.bkashJomaPaisa, 1000000);
        expect(report.bkashKhorochPaisa, 40000);
        expect(report.cardJomaPaisa, 0);
        expect(report.cardKhorochPaisa, 0);

        // Categories sorted descending by total:
        // education 450 (29%), bill 400 (26%), transport 260 (17%), food 240 (15%), bazar 200 (13%)
        expect(
          report.expenseCategories.map((r) => r.category).toList(),
          [
            EntryCategory.education,
            EntryCategory.bill,
            EntryCategory.transport,
            EntryCategory.food,
            EntryCategory.bazar,
          ],
        );
        expect(
          report.expenseCategories.map((r) => r.totalPaisa).toList(),
          [45000, 40000, 26000, 24000, 20000],
        );
        expect(
          report.expenseCategories.map((r) => r.count).toList(),
          [1, 2, 2, 3, 1],
        );
        expect(
          report.expenseCategories.map((r) => r.percent).toList(),
          [29, 26, 17, 15, 13],
        );
      },
    );

    test('Uncategorized খরচ entries group into অন্যান্য (EntryCategory.other)', () {
      final entries = [
        LedgerEntry(
          id: 'e1',
          type: EntryType.khoroch,
          amountPaisa: 75000,
          description: 'অজানা খরচ',
          category: null,
          source: PaymentSource.cash,
          date: '2026-12-10',
          monthKey: '2026-12',
          createdAt: DateTime(2026, 12, 10, 10),
        ),
        LedgerEntry(
          id: 'e2',
          type: EntryType.khoroch,
          amountPaisa: 25000,
          description: 'খাবার',
          category: EntryCategory.food,
          source: PaymentSource.cash,
          date: '2026-12-11',
          monthKey: '2026-12',
          createdAt: DateTime(2026, 12, 11, 12),
        ),
      ];
      final summaries = LedgerCalculator.rebuildMonthSummaries(entries);
      final report = LedgerCalculator.computeMonthReport(
        monthKey: '2026-12',
        profile: const UserLedgerProfile(),
        allMonthSummaries: summaries,
        monthEntries: entries,
      );

      expect(report.expenseCategories.length, 2);
      expect(report.expenseCategories.first.category, EntryCategory.other);
      expect(report.expenseCategories.first.percent, 75);
      expect(report.expenseCategories.last.category, EntryCategory.food);
      expect(report.expenseCategories.last.percent, 25);
    });
  });

  group('Part C — Search Logic (B2)', () {
    test(
      'searchEntries requires >= 2 chars, matches Bangla & English case-insensitively, newest first, max 50',
      () {
        final many = List<LedgerEntry>.generate(
          65,
          (i) => LedgerEntry(
            id: 'id-$i',
            type: EntryType.khoroch,
            amountPaisa: (i + 1) * 100,
            description: i.isEven ? 'Coffee Shop #$i' : 'দুপুরের খাবার #$i',
            category: EntryCategory.food,
            source: PaymentSource.cash,
            date: '2026-12-${((i % 20) + 1).toString().padLeft(2, '0')}',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, (i % 20) + 1, 9, i),
          ),
        );

        expect(
          LedgerCalculator.searchEntries(entries: many, query: 'c'),
          isEmpty,
        );

        final enResults = LedgerCalculator.searchEntries(
          entries: many,
          query: 'COFFEE',
        );
        expect(enResults.length, 33);
        expect(enResults.first.date.compareTo(enResults.last.date) >= 0, isTrue);

        final bnResults = LedgerCalculator.searchEntries(
          entries: many,
          query: 'খাবার',
        );
        expect(bnResults.length, 32);

        final capped = LedgerCalculator.searchEntries(
          entries: many,
          query: '#',
          limit: 50,
        );
        // '#' is 1 char -> empty; ' #' is 1 trimmed char -> empty; test 2-char match across all 65.
        expect(capped, isEmpty);
        final all65 = List<LedgerEntry>.generate(
          65,
          (i) => LedgerEntry(
            id: 'a-$i',
            type: EntryType.khoroch,
            amountPaisa: 1000,
            description: 'item-$i',
            category: null,
            source: PaymentSource.cash,
            date: '2026-12-01',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 1, 0, i),
          ),
        );
        final top50 = LedgerCalculator.searchEntries(
          entries: all65,
          query: 'ITem',
          limit: 50,
        );
        expect(top50.length, 50);
        expect(top50.first.id, 'a-64'); // newest first
      },
    );
  });

  group('Part C — App Lock State Logic (B3)', () {
    test(
      'AppLockNotifier requires auth to enable, locks on start & after >30s background, handles unlock failure/success',
      () async {
        final fakeAuth = _FakeLocalAuthGateway(supported: true, authResult: false);
        var now = DateTime(2026, 12, 21, 10, 0, 0);

        final container = ProviderContainer(
          overrides: [
            localAuthGatewayProvider.overrideWithValue(fakeAuth),
            clockProvider.overrideWithValue(() => now),
          ],
        );
        addTearDown(container.dispose);

        await container.read(appLockProvider.notifier).initialize();
        expect(container.read(appLockProvider).enabled, isFalse);
        expect(container.read(appLockProvider).locked, isFalse);

        // Turning ON while auth fails -> remains OFF.
        final enableFail = await container
            .read(appLockProvider.notifier)
            .setEnabled(true, reason: 'খাতা খুলতে আপনার পরিচয় দিন');
        expect(enableFail, isFalse);
        expect(container.read(appLockProvider).enabled, isFalse);

        // Turning ON with auth succeeding -> enabled & persisted.
        fakeAuth.authResult = true;
        final enableOk = await container
            .read(appLockProvider.notifier)
            .setEnabled(true, reason: 'খাতা খুলতে আপনার পরিচয় দিন');
        expect(enableOk, isTrue);
        expect(container.read(appLockProvider).enabled, isTrue);
        expect(container.read(appLockProvider).locked, isFalse);

        // Background for 25 seconds (<= 30s) -> stays unlocked.
        container.read(appLockProvider.notifier).onBackgrounded(now);
        now = now.add(const Duration(seconds: 25));
        container.read(appLockProvider.notifier).onResumed(now);
        expect(container.read(appLockProvider).locked, isFalse);

        // Background for 31 seconds (> 30s) -> locks!
        container.read(appLockProvider.notifier).onBackgrounded(now);
        now = now.add(const Duration(seconds: 31));
        container.read(appLockProvider.notifier).onResumed(now);
        expect(container.read(appLockProvider).locked, isTrue);

        // Failed unlock sets authFailed=true; subsequent success unlocks.
        fakeAuth.authResult = false;
        expect(
          await container
              .read(appLockProvider.notifier)
              .unlock(reason: 'খাতা খুলতে আপনার পরিচয় দিন'),
          isFalse,
        );
        expect(container.read(appLockProvider).locked, isTrue);
        expect(container.read(appLockProvider).authFailed, isTrue);

        fakeAuth.authResult = true;
        expect(
          await container
              .read(appLockProvider.notifier)
              .unlock(reason: 'খাতা খুলতে আপনার পরিচয় দিন'),
          isTrue,
        );
        expect(container.read(appLockProvider).locked, isFalse);
        expect(container.read(appLockProvider).authFailed, isFalse);

        // Cold app restart with persisted preference starts LOCKED.
        final restartContainer = ProviderContainer(
          overrides: [
            localAuthGatewayProvider.overrideWithValue(fakeAuth),
            clockProvider.overrideWithValue(() => now),
          ],
        );
        addTearDown(restartContainer.dispose);
        await restartContainer.read(appLockProvider.notifier).initialize();
        expect(restartContainer.read(appLockProvider).enabled, isTrue);
        expect(restartContainer.read(appLockProvider).locked, isTrue);
      },
    );
  });

  group('Part C — Delete Account (>400 docs multi-batch) & Opening Balance Edit (B4, B5)', () {
    test(
      'deleteAllUserData deletes >400 documents across multiple batches plus users/{uid} in FakeFirebaseFirestore',
      () async {
        final fakeFs = FakeFirebaseFirestore();
        final ledgerRepo = FirestoreLedgerRepository(firestore: fakeFs);
        final bakiRepo = FirestoreBakiRepository(firestore: fakeFs);
        final milanRepo = FirestoreMilanRepository(firestore: fakeFs);
        const uid = 'delete-test-uid';

        ledgerRepo.saveProfile(uid, DemoSeedData.profile);

        // Write 420 entries directly to exercise >400 batch chunking.
        final userDoc = fakeFs.collection('users').doc(uid);
        for (var i = 0; i < 420; i++) {
          await userDoc.collection('entries').doc('e-$i').set({
            'type': 'khoroch',
            'amountPaisa': 1000,
            'description': 'Entry $i',
            'category': '',
            'source': 'cash',
            'date': '2026-12-01',
            'monthKey': '2026-12',
          });
        }
        await userDoc.collection('monthSummaries').doc('2026-12').set({
          'monthKey': '2026-12',
          'totalKhorochPaisa': 420000,
          'entryCount': 420,
        });
        bakiRepo.addPersonWithTxn(
          uid: uid,
          name: 'রহিম',
          phone: '',
          note: '',
          amountPaisa: 50000,
          direction: BakiDirection.pabo,
          dateKey: '2026-12-21',
        );
        milanRepo.saveReconciliation(
          uid,
          ReconciliationRecord(
            date: '2026-12-21',
            monthKey: '2026-12',
            bookPaisa: 10000,
            countedPaisa: 10000,
            noteCounts: MilanCalculator.emptyCounts(),
            sealed: true,
            createdAt: DateTime(2026, 12, 21, 20),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        await ledgerRepo.deleteAllUserData(uid);

        expect((await userDoc.get()).exists, isFalse);
        expect((await userDoc.collection('entries').get()).docs, isEmpty);
        expect((await userDoc.collection('monthSummaries').get()).docs, isEmpty);
        expect((await userDoc.collection('people').get()).docs, isEmpty);
        expect(
          (await userDoc.collection('reconciliations').get()).docs,
          isEmpty,
        );
      },
    );

    test(
      'updateOpeningBalances changes carry across pages while preserving openingDate',
      () async {
        final fakeFs = FakeFirebaseFirestore();
        final repo = FirestoreLedgerRepository(firestore: fakeFs);
        const uid = 'opening-edit-uid';

        await repo.seedDemoLedger(uid);
        await Future<void>.delayed(Duration.zero);

        // Increase opening cash by +৳ 1,000 (1,500 -> 2,500).
        repo.updateOpeningBalances(
          uid,
          cashPaisa: 250000,
          bkashPaisa: 150000,
          cardPaisa: 0,
        );
        await Future<void>.delayed(Duration.zero);

        final updatedProfile = await repo.watchProfile(uid).first;
        expect(updatedProfile, isNotNull);
        expect(updatedProfile!.openingCashPaisa, 250000);
        expect(updatedProfile.openingDate, '2026-10-01');

        final summaries = await repo.watchMonthSummaries(uid).first;
        final decEntries = await repo.watchMonthEntries(uid, '2026-12').first;
        final dec21 = LedgerCalculator.computeDaySnapshot(
          dateKey: '2026-12-21',
          profile: updatedProfile,
          allMonthSummaries: summaries,
          currentMonthEntries: decEntries,
        );
        expect(dec21.carryForwardPaisa, 1485000); // 13,850 + 1,000
        expect(dec21.closingCarryPaisa, 1945000); // 18,450 + 1,000
      },
    );

    test('DailyReminderNotifier defaults to 21:00 (৯:০০ রাত) and requests permission only on enable', () async {
      final fakeGateway = _FakeReminderGateway(permit: true);
      final container = ProviderContainer(
        overrides: [
          dailyReminderGatewayProvider.overrideWithValue(fakeGateway),
        ],
      );
      addTearDown(container.dispose);

      final initial = container.read(dailyReminderProvider);
      expect(initial.enabled, isFalse);
      expect(initial.hour, 21);
      expect(initial.minute, 0);
      expect(
        BanglaFormatters.formatTimeOfDay(initial.hour, initial.minute),
        '৯:০০ রাত',
      );
      expect(fakeGateway.permissionRequests, 0);

      final ok = await container
          .read(dailyReminderProvider.notifier)
          .setEnabled(
            true,
            title: 'লাল খাতা',
            body: 'আজকের খরচ লিখেছেন?',
          );
      expect(ok, isTrue);
      expect(fakeGateway.permissionRequests, 1);
      expect(fakeGateway.scheduleCalls, 1);
      expect(fakeGateway.lastTitle, 'লাল খাতা');
      expect(fakeGateway.lastBody, 'আজকের খরচ লিখেছেন?');

      await container
          .read(dailyReminderProvider.notifier)
          .setEnabled(false, title: 'লাল খাতা', body: 'আজকের খরচ লিখেছেন?');
      expect(fakeGateway.cancelCalls, 1);
      expect(container.read(dailyReminderProvider).enabled, isFalse);
    });
  });

  group('Part A2 & Part B End-to-End Widget Scenarios', () {
    testWidgets(
      'B1 Month Summary (/month/2026-12) opens from Cover খণ্ড row, shows exact Dec figures, navigates months, and opens first page',
      (tester) async {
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

        // Tap খণ্ড row on Cover -> opens /month/2026-12 (no bottom nav!).
        await tester.tap(find.byKey(const ValueKey('cover_volume_row')));
        await tester.pumpAndSettle();

        expect(find.text('খণ্ডের যোগফল'), findsOneWidget);
        expect(find.text('ডিসেম্বর ২০২৬'), findsOneWidget);
        expect(find.text('শুরুর জের'), findsOneWidget);
        expect(find.text('মোট জমা'), findsOneWidget);
        expect(find.text('মোট খরচ'), findsOneWidget);
        expect(find.text('শেষ জের'), findsOneWidget);
        expect(find.text('১০,০০০'), findsAtLeastNWidgets(2)); // opening + জমা (+ bKash জমা)
        expect(find.text('১,৫৫০'), findsNWidgets(2)); // summary + cat total
        expect(find.text('১৮,৪৫০'), findsOneWidget);
        expect(find.text('খরচের খাত'), findsOneWidget);
        expect(find.text('২৯%'), findsOneWidget);
        expect(find.text('কোথায় কত'), findsOneWidget);
        // No bottom nav on full-screen /month/:yyyy-mm.
        expect(find.text('মিলান'), findsNothing);

        // Tap ‹ -> November 2026.
        await tester.tap(find.byKey(const ValueKey('month_prev_btn')));
        await tester.pumpAndSettle();
        expect(find.text('নভেম্বর ২০২৬'), findsOneWidget);

        // Tap › -> back to December 2026, then tap "প্রথম পাতা খুলুন" -> 2026-12-01.
        await tester.tap(find.byKey(const ValueKey('month_next_btn')));
        await tester.pumpAndSettle();
        final openFirst = find.byKey(const ValueKey('month_open_first_page_btn'));
        await tester.scrollUntilVisible(openFirst, 200);
        await tester.ensureVisible(openFirst);
        await tester.pumpAndSettle();
        await tester.tap(openFirst);
        await tester.pumpAndSettle();
        expect(find.text('পাতা ১'), findsOneWidget);
      },
    );

    testWidgets(
      'B2 Date-Jump & Search opens from Today badge & Cover পাতা row, jumps by date, and filters search results',
      (tester) async {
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

        // Tap পাতা row on Cover -> opens তারিখে যান sheet.
        await tester.tap(find.byKey(const ValueKey('cover_page_row')));
        await tester.pumpAndSettle();
        expect(find.text('তারিখে যান'), findsOneWidget);
        expect(find.byKey(const ValueKey('calendar_dot_2026-12-15')), findsOneWidget);

        // Search "বিদ্যুৎ" -> shows Dec 10 entry; tapping jumps to 2026-12-10.
        await tester.enterText(
          find.byKey(const ValueKey('date_jump_search_field')),
          'বিদ্যুৎ',
        );
        await tester.pumpAndSettle();
        expect(find.text('বিদ্যুৎ ও নেট বিল'), findsOneWidget);
        expect(find.text('১০ ডিসেম্বর'), findsOneWidget);
        await tester.tap(find.text('বিদ্যুৎ ও নেট বিল'));
        await tester.pumpAndSettle();
        expect(find.text('পাতা ১০'), findsOneWidget);

        // Open sheet again by tapping "পাতা ১৫" badge -> test no-result state & "আজ" jump.
        await tester.tap(find.byKey(const ValueKey('page_badge_btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('date_jump_search_field')),
          'নাইকোনোলেখা',
        );
        await tester.pumpAndSettle();
        expect(find.text('কিছু পাওয়া যায়নি'), findsOneWidget);

        // Clear search -> tap আজ -> returns to 2026-12-21.
        await tester.tap(find.byKey(const ValueKey('date_jump_search_clear')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('calendar_today_btn')));
        await tester.pumpAndSettle();
        expect(find.text('পাতা ২১'), findsOneWidget);
      },
    );

    testWidgets(
      'A2(a)+(b): Write জমা without category, add Baki with empty memo & settle to zero/archive, Milan short+over flows',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        final ledgerRepo = InMemoryLedgerRepository();
        final bakiRepo = InMemoryBakiRepository(ledgerRepository: ledgerRepo);
        addTearDown(authRepo.dispose);
        addTearDown(ledgerRepo.dispose);
        addTearDown(bakiRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
              bakiRepositoryProvider.overrideWithValue(bakiRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Write a জমা with NO category chip.
        await tester.tap(find.text('আজকের পাতা খুলুন'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('লিখুন'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('write_type_joma')));
        await tester.pump();
        await tester.enterText(
          find.byKey(const ValueKey('write_desc_field')),
          'বোনাস',
        );
        await tester.tap(find.byKey(const ValueKey('keypad_1')));
        await tester.tap(find.byKey(const ValueKey('keypad_0')));
        await tester.tap(find.byKey(const ValueKey('keypad_0')));
        await tester.pump();
        final writeBtn = find.byKey(const ValueKey('write_submit_btn'));
        await tester.ensureVisible(writeBtn);
        await tester.tap(writeBtn);
        await tester.pumpAndSettle();

        final decEntries = await ledgerRepo
            .watchMonthEntries(DemoAuthRepository.defaultDemoUser.uid, '2026-12')
            .first;
        final bonus = decEntries.firstWhere((e) => e.description == 'বোনাস');
        expect(bonus.type, EntryType.joma);
        expect(bonus.category, isNull);
        expect(bonus.toFirestore()['category'], '');

        // 2. Baki: add a person with empty memo -> settles to 0 -> archives cleanly.
        await tester.tap(find.text('বাকি'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('baki_add_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('baki_add_name')),
          'করিম',
        );
        await tester.enterText(
          find.byKey(const ValueKey('baki_add_amount')),
          '200',
        );
        await tester.tap(find.byKey(const ValueKey('baki_add_save')));
        await tester.pumpAndSettle();

        final people = await bakiRepo
            .watchPeople(DemoAuthRepository.defaultDemoUser.uid)
            .first;
        final karim = people.firstWhere((p) => p.name == 'করিম');
        expect(karim.note, '');
        final karimTxns = await bakiRepo
            .watchPersonTxns(DemoAuthRepository.defaultDemoUser.uid, karim.id)
            .first;
        // Satisfies firestore.rules description.size() > 0 even when memo was empty!
        expect(karimTxns.first.description.isNotEmpty, isTrue);

        // Newly added করিম is first in list and auto-expanded; settle করিম to zero.
        final settleBtn = find.byKey(ValueKey('baki_settle_${karim.id}'));
        if (settleBtn.evaluate().isEmpty) {
          await tester.tap(find.text('করিম'));
          await tester.pumpAndSettle();
        }
        await tester.tap(settleBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('settle_full_btn')));
        await tester.pump();
        final confirmSettle = find.byKey(const ValueKey('settle_confirm_btn'));
        await tester.ensureVisible(confirmSettle);
        await tester.tap(confirmSettle);
        await tester.pumpAndSettle();

        // Settled card appears & can be archived via long-press.
        final settledCard = find.byKey(ValueKey('baki_settled_card_${karim.id}'));
        await tester.scrollUntilVisible(settledCard, 200);
        await tester.pumpAndSettle();
        await tester.longPress(settledCard);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('baki_menu_archive')));
        await tester.pumpAndSettle();
        expect(settledCard, findsNothing);

        // Wait for archive SnackBar to dismiss before tapping Milan bottom CTA.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // 3. Milan: currently bookCash = 2,850 + 100 (bonus) + 200 (karim settle) = 3,150, counted = 2,800 -> short by 350.
        await tester.tap(find.text('মিলান'));
        await tester.pumpAndSettle();
        expect(find.text('৳ ৩৫০ কম পাওয়া গেছে'), findsOneWidget);
        final unknownExpBtn = find.text('অজানা খরচ হিসেবে লিখুন');
        await tester.ensureVisible(unknownExpBtn);
        await tester.tap(unknownExpBtn);
        await tester.pumpAndSettle();
        expect(find.text('হিসাব মিলেছে'), findsOneWidget);

        // Before sealing, add a ৳ 500 note -> over by ৳ 500 -> record as অজানা জমা!
        final inc500 = find.byKey(const ValueKey('milan_inc_500'));
        await tester.ensureVisible(inc500);
        await tester.tap(inc500);
        await tester.pumpAndSettle();
        expect(find.text('৳ ৫০০ বেশি পাওয়া গেছে'), findsOneWidget);
        final unknownIncBtn = find.text('অজানা জমা হিসেবে লিখুন');
        await tester.ensureVisible(unknownIncBtn);
        await tester.tap(unknownIncBtn);
        await tester.pumpAndSettle();
        expect(find.text('হিসাব মিলেছে'), findsOneWidget);

        // Now stamp seal (locks today's reconciliation once per day).
        await tester.tap(find.text('সিল দিন'));
        await tester.pumpAndSettle();
        expect(find.text('সিল দেওয়া হয়েছে'), findsOneWidget);
      },
    );

    testWidgets(
      'A2(d)+(e): Sign out as User A and sign in as User B shows zero data of User A and friendly empty states',
      (tester) async {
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

        // User A (রাফি) is signed in with Demo data.
        expect(find.text('রাফি'), findsOneWidget);

        // Sign out via Cover Settings sheet.
        await tester.tap(find.byKey(const ValueKey('cover_name_row')));
        await tester.pumpAndSettle();
        final signOutBtn = find.byKey(const ValueKey('cover_sign_out_btn'));
        await tester.ensureVisible(signOutBtn);
        await tester.tap(signOutBtn);
        await tester.pumpAndSettle();
        expect(find.text('খাতায় প্রবেশ করুন'), findsOneWidget);

        // Sign up as brand-new User B.
        await tester.tap(find.byKey(const ValueKey('auth_toggle_mode_btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('auth_name_field')),
          'নাফিস',
        );
        await tester.enterText(
          find.byKey(const ValueKey('auth_email_field')),
          'nafis@example.com',
        );
        await tester.enterText(
          find.byKey(const ValueKey('auth_password_field')),
          'secret123',
        );
        await tester.tap(find.byKey(const ValueKey('auth_submit_btn')));
        await tester.pumpAndSettle();

        // Redirects to /welcome (no profile yet for User B!).
        expect(find.text('স্বাগতম'), findsOneWidget);
        final startBtn = find.byKey(const ValueKey('welcome_submit_button'));
        await tester.ensureVisible(startBtn);
        await tester.tap(startBtn);
        await tester.pumpAndSettle();

        // User B sees their own name, NEVER User A's name or entries!
        expect(find.text('নাফিস'), findsOneWidget);
        expect(find.text('রাফি'), findsNothing);

        // Open Today -> friendly empty state, carry ০ (not ১৩,৮৫০).
        await tester.tap(find.text('আজকের পাতা খুলুন'));
        await tester.pumpAndSettle();
        expect(find.text('এই পাতায় এখনো কোনো লেখা নেই'), findsOneWidget);
        expect(find.text('সকালের নাস্তা'), findsNothing);

        // Baki -> friendly empty state (not তানভীর ভাই).
        await tester.tap(find.text('বাকি'));
        await tester.pumpAndSettle();
        expect(find.text('এখনো কোনো বাকি লেখা হয়নি'), findsOneWidget);
        expect(find.text('তানভীর ভাই'), findsNothing);
      },
    );

    testWidgets(
      'A2(f): Max amount ৳ ৯,৯৯,৯৯,৯৯৯.৯৯ + 200-char description at textScale 1.3 on 360x800 has zero overflow',
      (tester) async {
        const size = Size(360, 800);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final longDesc = List.filled(200, 'ক').join();
        final extremeEntry = LedgerEntry(
          id: 'max-1',
          type: EntryType.khoroch,
          amountPaisa: BanglaFormatters.maxAmountPaisa, // ৳ ৯,৯৯,৯৯,৯৯৯.৯৯
          description: longDesc,
          category: EntryCategory.food,
          source: PaymentSource.cash,
          date: '2026-12-21',
          monthKey: '2026-12',
          createdAt: DateTime(2026, 12, 21, 10),
        );
        final ledgerRepo = InMemoryLedgerRepository(
          profile: const UserLedgerProfile(
            displayName: 'অনেক লম্বা ব্যবহারকারীর নাম',
            openingCashPaisa: BanglaFormatters.maxAmountPaisa,
            openingDate: '2026-12-01',
          ),
          entries: [extremeEntry],
          summaries: LedgerCalculator.rebuildMonthSummaries([extremeEntry]),
        );
        final bakiRepo = InMemoryBakiRepository(
          people: [
            BakiPerson(
              id: 'p-max',
              name: List.filled(80, 'ম').join(),
              phone: '01700000000',
              note: longDesc,
              netBalancePaisa: BanglaFormatters.maxAmountPaisa,
              firstTxnDate: '2026-12-01',
              lastTxnDate: '2026-12-21',
            ),
          ],
          txnsByPerson: {
            'p-max': [
              BakiTxn(
                id: 't-max',
                amountPaisa: BanglaFormatters.maxAmountPaisa,
                deltaPaisa: BanglaFormatters.maxAmountPaisa,
                kind: BakiTxnKind.pabo,
                description: longDesc,
                date: '2026-12-21',
                createdAt: DateTime(2026, 12, 21, 11),
              ),
            ],
          },
        );
        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        addTearDown(ledgerRepo.dispose);
        addTearDown(bakiRepo.dispose);
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(1.3),
            ),
            child: ProviderScope(
              overrides: [
                firebaseReadyProvider.overrideWithValue(false),
                clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
                authRepositoryProvider.overrideWithValue(authRepo),
                ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
                bakiRepositoryProvider.overrideWithValue(bakiRepo),
              ],
              child: const LalKhataApp(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Cover -> Month Summary -> back
        await tester.tap(find.byKey(const ValueKey('cover_volume_row')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('month_back_btn')));
        await tester.pumpAndSettle();

        // Cover -> Bazar List -> back (verify zero overflow at 1.3x on 360x800)
        final bazarListBtn = find.byKey(const ValueKey('cover_bazar_list_btn'));
        await tester.ensureVisible(bazarListBtn);
        await tester.tap(bazarListBtn);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('bazar_list_back_btn')));
        await tester.pumpAndSettle();

        // Cover -> Today -> Baki -> Milan
        final openToday = find.text('আজকের পাতা খুলুন');
        await tester.ensureVisible(openToday);
        await tester.tap(openToday);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('বাকি'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('মিলান'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'B3/B5 Settings sheet shows disabled App Lock helper when unsupported & handles requires-recent-login on account delete',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final fakeAuth = _FakeLocalAuthGateway(supported: false);
        final authRepo = _RecentLoginFailingAuthRepo(
          initialUser: const AppUser(
            uid: 'demo-rafi',
            email: 'rafi@lalkhata.app',
            displayName: 'রাফি',
            isDemo: true,
            providerKind: AuthProviderKind.demo,
          ),
        );
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
              localAuthGatewayProvider.overrideWithValue(fakeAuth),
              authRepositoryProvider.overrideWithValue(authRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Open Settings sheet -> verify sections & unsupported App Lock helper.
        await tester.tap(find.byKey(const ValueKey('cover_name_row')));
        await tester.pumpAndSettle();
        expect(find.text('ভাষা'), findsOneWidget);
        expect(find.text('নিরাপত্তা'), findsOneWidget);
        expect(find.text('আগে ফোনে স্ক্রিন লক চালু করুন'), findsOneWidget);
        final lockSwitch = tester.widget<Switch>(
          find.byKey(const ValueKey('app_lock_switch')),
        );
        expect(lockSwitch.onChanged, isNull);
        expect(find.text('৯:০০ রাত'), findsOneWidget);

        // Scroll to Delete Account -> confirm -> requires-recent-login signs user out with message!
        final deleteRow = find.byKey(
          const ValueKey('settings_delete_account_row'),
        );
        await tester.ensureVisible(deleteRow);
        await tester.tap(deleteRow);
        await tester.pumpAndSettle();
        expect(
          find.text('সব লেখা চিরতরে মুছে যাবে। এটা ফেরানো যাবে না।'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('delete_account_confirm_btn')));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'সব লেখা মুছে ফেলা হয়েছে, তবে অ্যাকাউন্টটি মুছতে সমস্যা হয়েছে। আবার ঢুকে চেষ্টা করুন।',
          ),
          findsOneWidget,
        );
        expect(find.text('খাতায় প্রবেশ করুন'), findsOneWidget);
      },
    );
  });
}
