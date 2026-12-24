import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/core/data/demo_seed_data.dart';
import 'package:lal_khata/core/utils/date_key.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/domain/ledger_calculator.dart';
import 'package:lal_khata/features/ledger/domain/ledger_models.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_providers.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Cross-year carry, leap years, and multi-month shelf calculations', () {
    test('carry and book cash roll cleanly from 2026-12-31 into 2027-01-01', () {
      final entries = [
        ...DemoSeedData.initialEntries(),
        LedgerEntry(
          id: 'dec-31-cash',
          type: EntryType.khoroch,
          amountPaisa: 15000, // -৳ 150 cash
          description: 'বছর শেষের খাবার',
          category: EntryCategory.food,
          source: PaymentSource.cash,
          date: '2026-12-31',
          monthKey: '2026-12',
          createdAt: DateTime(2026, 12, 31, 21, 0),
        ),
        LedgerEntry(
          id: 'jan-01-cash',
          type: EntryType.joma,
          amountPaisa: 50000, // +৳ 500 cash
          description: 'নববর্ষ উপহার',
          category: EntryCategory.other,
          source: PaymentSource.cash,
          date: '2027-01-01',
          monthKey: '2027-01',
          createdAt: DateTime(2027, 1, 1, 9, 0),
        ),
      ];
      final summaries = LedgerCalculator.rebuildMonthSummaries(entries);

      final dec31 = LedgerCalculator.computeDaySnapshot(
        dateKey: '2026-12-31',
        profile: DemoSeedData.profile,
        allMonthSummaries: summaries,
        currentMonthEntries: entries
            .where((e) => e.monthKey == '2026-12')
            .toList(),
      );
      final jan01 = LedgerCalculator.computeDaySnapshot(
        dateKey: '2027-01-01',
        profile: DemoSeedData.profile,
        allMonthSummaries: summaries,
        currentMonthEntries: entries
            .where((e) => e.monthKey == '2027-01')
            .toList(),
      );

      // 2026-12-21 closed at 18,450; minus 150 on Dec 31 => 18,300 closing.
      expect(dec31.closingCarryPaisa, 1830000);
      expect(jan01.carryForwardPaisa, dec31.closingCarryPaisa);
      expect(jan01.dayJomaPaisa, 50000);
      expect(jan01.closingCarryPaisa, 1880000);

      // Book cash: 2,850 on Dec 21 - 150 on Dec 31 = 2,700; + 500 on Jan 1 = 3,200.
      final dec31Cash = LedgerCalculator.computeBookCashPaisa(
        upToDateKey: '2026-12-31',
        profile: DemoSeedData.profile,
        allMonthSummaries: summaries,
        currentMonthEntries: entries
            .where((e) => e.monthKey == '2026-12')
            .toList(),
      );
      final jan01Cash = LedgerCalculator.computeBookCashPaisa(
        upToDateKey: '2027-01-01',
        profile: DemoSeedData.profile,
        allMonthSummaries: summaries,
        currentMonthEntries: entries
            .where((e) => e.monthKey == '2027-01')
            .toList(),
      );
      expect(dec31Cash, 270000);
      expect(jan01Cash, 320000);
    });

    test('leap year daysInMonth handles 2028-02 (29 days) vs 2027-02 (28 days)', () {
      expect(DateKey.daysInMonth(2028, 2), 29);
      expect(DateKey.daysInMonth(2027, 2), 28);
      expect(DateKey.shiftDays('2026-12-31', 1), '2027-01-01');
      expect(DateKey.shiftDays('2028-02-28', 1), '2028-02-29');
      expect(DateKey.shiftDays('2028-02-29', 1), '2028-03-01');
    });

    test('buildShelfMonths returns older months with entries oldest->newest + current last', () {
      const summaries = [
        MonthSummary(monthKey: '2026-08', entryCount: 2),
        MonthSummary(monthKey: '2026-09', entryCount: 0), // deleted -> excluded
        MonthSummary(monthKey: '2026-10', entryCount: 4),
        MonthSummary(monthKey: '2026-11', entryCount: 4),
        MonthSummary(monthKey: '2026-12', entryCount: 8),
        MonthSummary(monthKey: '2027-02', entryCount: 1), // future -> excluded
      ];

      expect(
        LedgerCalculator.buildShelfMonths(
          currentMonthKey: '2027-01',
          summaries: summaries,
        ),
        ['2026-08', '2026-10', '2026-11', '2026-12', '2027-01'],
      );
    });
  });

  group('Widget rollover tests with clockProvider override', () {
    testWidgets(
      '2027-01-01 shows জানুয়ারি ২০২৭, ১ / ৩১, shelf অক্টো..জানু, carry ১৮,৪৫০, and Milan book cash ২,৮৫০',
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
              clockProvider.overrideWithValue(() => DateTime(2027, 1, 1, 10)),
              authRepositoryProvider.overrideWithValue(authRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Cover shows Jan 2027, page 1/31, and 4 shelf tiles ending in জানু.
        expect(find.text('জানুয়ারি ২০২৭'), findsOneWidget);
        expect(find.text('১ / ৩১'), findsOneWidget);
        expect(find.byKey(const ValueKey('shelf_2026-10')), findsOneWidget);
        expect(find.byKey(const ValueKey('shelf_2026-11')), findsOneWidget);
        expect(find.byKey(const ValueKey('shelf_2026-12')), findsOneWidget);
        expect(find.byKey(const ValueKey('shelf_2027-01')), findsOneWidget);
        expect(find.text('জানু'), findsOneWidget);

        // Open Today's page (2027-01-01) -> carry equals 31 Dec 2026 closing (১৮,৪৫০).
        await tester.tap(find.text('আজকের পাতা খুলুন'));
        await tester.pumpAndSettle();
        expect(find.text('আজকের পাতা'), findsOneWidget);
        expect(find.text('পাতা ১'), findsOneWidget);
        expect(find.text('১৮,৪৫০'), findsNWidgets(2)); // carry + closing

        // Milan across year boundary -> জানুয়ারি ২০২৭ · হাতে নগদ and book cash ৳ ২,৮৫০.
        await tester.tap(find.text('মিলান'));
        await tester.pumpAndSettle();
        expect(find.text('জানুয়ারি ২০২৭ · হাতে নগদ'), findsOneWidget);
        expect(find.text('৳ ২,৮৫০'), findsOneWidget);
      },
    );

    testWidgets('Leap year 2028-02-29 shows ফেব্রুয়ারি ২০২৮ and ২৯ / ২৯ on Cover', (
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
            clockProvider.overrideWithValue(() => DateTime(2028, 2, 29, 11)),
            authRepositoryProvider.overrideWithValue(authRepo),
          ],
          child: const LalKhataApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ফেব্রুয়ারি ২০২৮'), findsOneWidget);
      expect(find.text('২৯ / ২৯'), findsOneWidget);
    });

    testWidgets(
      'Shelf with 6 months scrolls sideways oldest->newest with current month last',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        final ledgerRepo = InMemoryLedgerRepository(
          entries: const [],
          summaries: const [
            MonthSummary(monthKey: '2026-08', entryCount: 1),
            MonthSummary(monthKey: '2026-09', entryCount: 2),
            MonthSummary(monthKey: '2026-10', entryCount: 3),
            MonthSummary(monthKey: '2026-11', entryCount: 4),
            MonthSummary(monthKey: '2026-12', entryCount: 5),
          ],
        );
        addTearDown(authRepo.dispose);
        addTearDown(ledgerRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              clockProvider.overrideWithValue(() => DateTime(2027, 1, 1, 9)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // All 6 shelf tiles exist in oldest -> newest order.
        final shelfKeys = [
          'shelf_2026-08',
          'shelf_2026-09',
          'shelf_2026-10',
          'shelf_2026-11',
          'shelf_2026-12',
          'shelf_2027-01',
        ];
        final xPositions = <double>[];
        for (final key in shelfKeys) {
          final finder = find.byKey(ValueKey(key));
          expect(finder, findsOneWidget);
          xPositions.add(tester.getTopLeft(finder).dx);
        }
        // Strictly left-to-right (oldest -> newest, current last).
        for (var i = 1; i < xPositions.length; i++) {
          expect(xPositions[i], greaterThan(xPositions[i - 1]));
        }

        // Scroll sideways to bring oldest month (আগ) into view cleanly.
        await tester.drag(
          find.byKey(const ValueKey('cover_shelf_scroll')),
          const Offset(250, 0),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Midnight / app-resume rollover updates Cover, Today page, Write default date, and Milan without restart',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        var currentNow = DateTime(2026, 12, 31, 23, 59, 55);
        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              clockProvider.overrideWithValue(() => currentNow),
              authRepositoryProvider.overrideWithValue(authRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. On Cover before midnight: 31 Dec 2026.
        expect(find.text('ডিসেম্বর ২০২৬'), findsOneWidget);
        expect(find.text('৩১ / ৩১'), findsOneWidget);

        // Open Today's page (31 Dec), then open Write (defaults to page 31).
        await tester.tap(find.text('আজকের পাতা খুলুন'));
        await tester.pumpAndSettle();
        expect(find.text('পাতা ৩১'), findsOneWidget);

        await tester.tap(find.text('লিখুন'));
        await tester.pumpAndSettle();
        expect(find.text('পাতা ৩১ · আজ'), findsOneWidget);

        // Simulate valid Flutter lifecycle background -> foreground transition on 2027-01-01!
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        currentNow = DateTime(2027, 1, 1, 0, 0, 5);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        // Write screen default date rolled forward to 1 Jan 2027!
        expect(find.text('পাতা ১ · আজ'), findsOneWidget);

        // Close Write -> Today's page also rolled forward to 1 Jan 2027!
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
        expect(find.text('আজকের পাতা'), findsOneWidget);
        expect(find.text('পাতা ১'), findsOneWidget);
        expect(find.text('১৮,৪৫০'), findsNWidgets(2));

        // Milan updated to Jan 2027.
        await tester.tap(find.text('মিলান'));
        await tester.pumpAndSettle();
        expect(find.text('জানুয়ারি ২০২৭ · হাতে নগদ'), findsOneWidget);

        // Cover updated to Jan 2027, page 1/31.
        await tester.tap(find.text('খাতা'));
        await tester.pumpAndSettle();
        expect(find.text('জানুয়ারি ২০২৭'), findsOneWidget);
        expect(find.text('১ / ৩১'), findsOneWidget);

        // Also verify automatic midnight timer rollover without lifecycle resume!
        currentNow = DateTime(2027, 1, 2, 0, 0, 1);
        await tester.pump(const Duration(hours: 24));
        await tester.pumpAndSettle();
        expect(find.text('২ / ৩১'), findsOneWidget);
      },
    );

    testWidgets(
      'Regression: Today page advances directly on day rollover without Write screen open',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        var currentNow = DateTime(2026, 12, 21, 23, 55);
        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              clockProvider.overrideWithValue(() => currentNow),
              authRepositoryProvider.overrideWithValue(authRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Open Today's page (21 Dec) directly — do NOT open Write on top.
        await tester.tap(find.text('আজকের পাতা খুলুন'));
        await tester.pumpAndSettle();
        expect(find.text('আজকের পাতা'), findsOneWidget);
        expect(find.text('পাতা ২১'), findsOneWidget);

        // Background -> advance clock to 22 Dec -> resume.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        currentNow = DateTime(2026, 12, 22, 8, 30);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        // LedgerPageScreen itself must advance from /page/2026-12-21 to /page/2026-12-22.
        expect(find.text('আজকের পাতা'), findsOneWidget);
        expect(find.text('পাতা ২২'), findsOneWidget);
        expect(find.text('পূর্বের জের'), findsOneWidget);
        expect(find.text('১৮,৪৫০'), findsAtLeastNWidgets(1));
      },
    );
  });
}
