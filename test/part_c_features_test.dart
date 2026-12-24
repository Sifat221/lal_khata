import 'dart:math' as math;

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/core/data/demo_seed_data.dart';
import 'package:lal_khata/core/widgets/ledger_animations.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/bazar_list/data/bazar_list_repository.dart';
import 'package:lal_khata/features/bazar_list/domain/bazar_list_models.dart';
import 'package:lal_khata/features/bazar_list/presentation/bazar_list_providers.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/domain/ledger_models.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_providers.dart';
import 'package:lal_khata/features/milan/data/milan_repository.dart';
import 'package:lal_khata/features/milan/domain/milan_models.dart';
import 'package:lal_khata/features/milan/presentation/milan_providers.dart';
import 'package:lal_khata/features/write/domain/mobile_money_sms_parser.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

ReconciliationRecord _rec(
  String date, {
  bool sealed = true,
  int adjustmentPaisa = 0,
}) {
  return ReconciliationRecord(
    date: date,
    monthKey: date.substring(0, 7),
    bookPaisa: 100000,
    countedPaisa: 100000,
    noteCounts: MilanCalculator.emptyCounts(),
    sealed: sealed,
    adjustmentPaisa: adjustmentPaisa,
    createdAt: DateTime(2026, 12, 21, 21),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('C1 — Page turn and seal animation logic', () {
    test('LedgerAnimationMath computes forward/backward page-turn angles, shadow, and seal drop', () {
      // Forward turn: incoming sits flat (0), outgoing sweeps 0 -> pi/2 as animation goes 1 -> 0.
      expect(
        LedgerAnimationMath.pageTurnAngleY(
          animationValue: 0.5,
          isIncoming: true,
          isForward: true,
        ),
        0.0,
      );
      expect(
        LedgerAnimationMath.pageTurnAngleY(
          animationValue: 1.0,
          isIncoming: false,
          isForward: true,
        ),
        0.0,
      );
      expect(
        LedgerAnimationMath.pageTurnAngleY(
          animationValue: 0.0,
          isIncoming: false,
          isForward: true,
        ),
        closeTo(math.pi / 2, 1e-9),
      );

      // Backward turn: outgoing sits flat (0), incoming sweeps pi/2 -> 0 as animation goes 0 -> 1.
      expect(
        LedgerAnimationMath.pageTurnAngleY(
          animationValue: 0.5,
          isIncoming: false,
          isForward: false,
        ),
        0.0,
      );
      expect(
        LedgerAnimationMath.pageTurnAngleY(
          animationValue: 0.0,
          isIncoming: true,
          isForward: false,
        ),
        closeTo(math.pi / 2, 1e-9),
      );
      expect(
        LedgerAnimationMath.pageTurnAngleY(
          animationValue: 1.0,
          isIncoming: true,
          isForward: false,
        ),
        0.0,
      );

      // Shadow strip invisible at rest, peaks mid-turn.
      expect(LedgerAnimationMath.turningEdgeShadowOpacity(0.0), 0.0);
      expect(LedgerAnimationMath.turningEdgeShadowOpacity(math.pi / 2), 0.0);
      expect(
        LedgerAnimationMath.turningEdgeShadowOpacity(math.pi / 4),
        greaterThan(0.1),
      );

      // Seal drop: 1.6x & 8 degrees -> 1.0x & 0 degrees.
      final start = LedgerAnimationMath.sealDropTransform(0.0);
      expect(start.scale, closeTo(1.6, 1e-9));
      expect(start.extraAngleRadians, closeTo(8.0 * math.pi / 180.0, 1e-9));

      final end = LedgerAnimationMath.sealDropTransform(1.0);
      expect(end.scale, closeTo(1.0, 1e-9));
      expect(end.extraAngleRadians, closeTo(0.0, 1e-9));
    });

    testWidgets(
      'MediaQuery.disableAnimations skips 3D page turn & seal drop animations cleanly',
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
                clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
                authRepositoryProvider.overrideWithValue(authRepo),
              ],
              child: const LalKhataApp(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('আজকের পাতা খুলুন'));
        await tester.pumpAndSettle();

        // Swipe right -> previous day uses SlideTransition fallback (no LedgerPageTurnTransition).
        await tester.fling(
          find.text('পূর্বের জের'),
          const Offset(300, 0),
          1000,
        );
        await tester.pump(const Duration(milliseconds: 80));
        expect(find.byType(LedgerPageTurnTransition), findsNothing);
        await tester.pumpAndSettle();
        expect(find.text('পাতা ২০'), findsOneWidget);

        // On Milan, stamping seal with disableAnimations=true shows stamp with no TweenAnimationBuilder drop.
        await tester.tap(find.text('মিলান'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('milan_inc_50')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('সিল দিন'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('milan_seal_stamped')), findsOneWidget);
        expect(find.byKey(const ValueKey('seal_drop_1')), findsNothing);
      },
    );
  });

  group('C2 — সিলের খাতা (Month Seal Summary, Day Circles & Streak)', () {
    test('computeSealStreak handles today, yesterday, gaps, and year rollover', () {
      expect(
        MilanCalculator.computeSealStreak(
          todayKey: '2026-12-21',
          records: const [],
        ),
        0,
      );

      // 3 consecutive days ending today (19, 20, 21)
      expect(
        MilanCalculator.computeSealStreak(
          todayKey: '2026-12-21',
          records: [
            _rec('2026-12-19'),
            _rec('2026-12-20'),
            _rec('2026-12-21'),
          ],
        ),
        3,
      );

      // 3 consecutive days ending yesterday (18, 19, 20; 21 not sealed yet)
      expect(
        MilanCalculator.computeSealStreak(
          todayKey: '2026-12-21',
          records: [
            _rec('2026-12-18'),
            _rec('2026-12-19'),
            _rec('2026-12-20'),
            _rec('2026-12-21', sealed: false),
          ],
        ),
        3,
      );

      // Gap breaks streak (17 sealed, 18 missing, 19 & 20 sealed -> 2)
      expect(
        MilanCalculator.computeSealStreak(
          todayKey: '2026-12-21',
          records: [
            _rec('2026-12-17'),
            _rec('2026-12-19'),
            _rec('2026-12-20'),
          ],
        ),
        2,
      );

      // Cross-year streak (2026-12-30, 2026-12-31, 2027-01-01 -> 3)
      expect(
        MilanCalculator.computeSealStreak(
          todayKey: '2027-01-01',
          records: [
            _rec('2026-12-30'),
            _rec('2026-12-31'),
            _rec('2027-01-01'),
          ],
        ),
        3,
      );
    });

    test('computeMonthSealSummary sums sealed days, days passed, and positive/negative adjustments', () {
      final records = [
        for (final d in [1, 2, 5, 8, 10, 14, 19, 20, 21])
          _rec(
            '2026-12-${d.toString().padLeft(2, '0')}',
            adjustmentPaisa: d == 5
                ? -5000 // -৳ 50 অজানা খরচ
                : d == 10
                ? -12000 // -৳ 120 অজানা খরচ
                : d == 14
                ? 30000 // +৳ 300 অজানা জমা
                : 0,
          ),
        // Unsealed day with an adjustment still counts toward monthly adjustments
        _rec('2026-12-12', sealed: false, adjustmentPaisa: -3000),
      ];

      final summary = MilanCalculator.computeMonthSealSummary(
        monthKey: '2026-12',
        todayKey: '2026-12-21',
        records: records,
      );
      expect(summary.daysInMonth, 31);
      expect(summary.daysPassed, 21);
      expect(summary.sealedDaysCount, 9);
      expect(summary.unknownExpensePaisa, 20000); // 50 + 120 + 30 = ৳ 200
      expect(summary.unknownIncomePaisa, 30000); // ৳ 300

      // Past month (Nov 2026): all 30 days passed.
      final pastSummary = MilanCalculator.computeMonthSealSummary(
        monthKey: '2026-11',
        todayKey: '2026-12-21',
        records: const [],
      );
      expect(pastSummary.daysInMonth, 30);
      expect(pastSummary.daysPassed, 30);
    });

    testWidgets(
      'Month Summary displays হিসাব মিলান table (৯ / ২১), 31 day circles navigating to pages, and Milan shows streak line',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final seededRecs = <String, ReconciliationRecord>{
          for (final d in [1, 2, 5, 8, 10, 14, 19, 20, 21])
            '2026-12-${d.toString().padLeft(2, '0')}': _rec(
              '2026-12-${d.toString().padLeft(2, '0')}',
              adjustmentPaisa: d == 5
                  ? -5000
                  : d == 14
                  ? 25000
                  : 0,
            ),
        };
        final milanRepo = InMemoryMilanRepository(initialRecords: seededRecs);
        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        addTearDown(milanRepo.dispose);
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
              authRepositoryProvider.overrideWithValue(authRepo),
              milanRepositoryProvider.overrideWithValue(milanRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Open খণ্ডের যোগফল -> scroll to হিসাব মিলান section.
        await tester.tap(find.byKey(const ValueKey('cover_volume_row')));
        await tester.pumpAndSettle();

        final sealedValue = find.byKey(const ValueKey('month_sealed_days_value'));
        await tester.scrollUntilVisible(sealedValue, 220);
        await tester.pumpAndSettle();

        expect(find.text('হিসাব মিলান'), findsOneWidget);
        expect(find.text('সিল দেওয়া দিন'), findsOneWidget);
        expect(find.text('৯ / ২১'), findsOneWidget);
        expect(find.text('অজানা খরচ'), findsOneWidget);
        expect(find.text('৳ ৫০'), findsOneWidget);
        expect(find.text('অজানা জমা'), findsOneWidget);
        expect(find.text('৳ ২৫০'), findsOneWidget);

        // Verify stamped, missed, and future day circles.
        final day14 = find.byKey(const ValueKey('seal_circle_stamped_2026-12-14'));
        await tester.scrollUntilVisible(day14, 180);
        expect(day14, findsOneWidget);
        expect(
          find.byKey(const ValueKey('seal_circle_missed_2026-12-15')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('seal_circle_future_2026-12-25')),
          findsOneWidget,
        );

        // Tap day 14 circle -> opens /page/2026-12-14.
        await tester.ensureVisible(day14);
        await tester.tap(find.byKey(const ValueKey('seal_day_2026-12-14')));
        await tester.pumpAndSettle();
        expect(find.text('পাতা ১৪'), findsOneWidget);

        // Navigate to Milan -> streak line shows "টানা ৩ দিন সিল দিয়েছেন" (19, 20, 21).
        await tester.tap(find.text('মিলান'));
        await tester.pumpAndSettle();
        expect(find.text('টানা ৩ দিন সিল দিয়েছেন'), findsOneWidget);
      },
    );
  });

  group('C3 — বাজারের ফর্দ (/list) & Prefilled Write Handoff', () {
    test('BazarListCalculator totals and 200-char prefilled description clamping', () {
      final items = [
        BazarListItem(
          id: '1',
          name: 'আলু',
          estimatePaisa: 6000,
          checked: true,
          createdAt: DateTime(2026, 12, 21, 9),
        ),
        BazarListItem(
          id: '2',
          name: 'পেঁয়াজ',
          estimatePaisa: 9000,
          checked: false,
          createdAt: DateTime(2026, 12, 21, 9, 1),
        ),
        BazarListItem(
          id: '3',
          name: 'ডাল',
          estimatePaisa: null,
          checked: true,
          createdAt: DateTime(2026, 12, 21, 9, 2),
        ),
      ];

      expect(BazarListCalculator.estimatedTotalPaisa(items), 15000);
      expect(BazarListCalculator.checkedTotalPaisa(items), 6000);
      expect(
        BazarListCalculator.buildPrefilledDescription(
          items.where((i) => i.checked).toList(),
        ),
        'আলু, ডাল',
      );

      // Long names joined exceed 200 chars -> cleanly truncated to 200.
      final longItems = List.generate(
        5,
        (i) => BazarListItem(
          id: 'l-$i',
          name: List.filled(60, 'আ').join(),
          checked: true,
          createdAt: DateTime(2026, 12, 21),
        ),
      );
      expect(
        BazarListCalculator.buildPrefilledDescription(longItems).length,
        200,
      );
    });

    test('FirestoreBazarListRepository persists listItems and deleteAllUserData deletes them', () async {
      final fakeFs = FakeFirebaseFirestore();
      final listRepo = FirestoreBazarListRepository(firestore: fakeFs);
      final ledgerRepo = FirestoreLedgerRepository(firestore: fakeFs);
      const uid = 'list-user-1';

      final a = listRepo.addItem(uid, name: 'চাল', estimatePaisa: 75000);
      final b = listRepo.addItem(uid, name: 'লবণ', estimatePaisa: null);
      await Future<void>.delayed(Duration.zero);

      final loaded = await listRepo.watchItems(uid).first;
      expect(loaded.length, 2);
      expect(loaded.first.estimatePaisa, 75000);
      expect(loaded.last.estimatePaisa, isNull);

      listRepo.toggleChecked(uid, itemId: a.id, checked: true);
      await Future<void>.delayed(Duration.zero);
      expect(
        (await listRepo.watchItems(uid).first)
            .firstWhere((i) => i.id == a.id)
            .checked,
        isTrue,
      );

      // Account deletion removes listItems collection too.
      ledgerRepo.saveProfile(uid, DemoSeedData.profile);
      await Future<void>.delayed(Duration.zero);
      await ledgerRepo.deleteAllUserData(uid);
      expect(
        (await fakeFs
                .collection('users')
                .doc(uid)
                .collection('listItems')
                .get())
            .docs,
        isEmpty,
      );
      expect(b.name, 'লবণ');
    });

    testWidgets(
      'Cover opens /list -> add items, check subset, finish opens prefilled Write, saving removes checked & keeps unchecked',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        final ledgerRepo = InMemoryLedgerRepository();
        final listRepo = InMemoryBazarListRepository();
        addTearDown(authRepo.dispose);
        addTearDown(ledgerRepo.dispose);
        addTearDown(listRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
              bazarListRepositoryProvider.overrideWithValue(listRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Cover has outlined gold button "বাজারের ফর্দ" above "আজকের পাতা খুলুন".
        final listBtn = find.byKey(const ValueKey('cover_bazar_list_btn'));
        expect(listBtn, findsOneWidget);
        expect(
          tester.getTopLeft(listBtn).dy,
          lessThan(tester.getTopLeft(find.text('আজকের পাতা খুলুন')).dy),
        );

        await tester.tap(listBtn);
        await tester.pumpAndSettle();

        // Full screen (no bottom nav) + empty state.
        expect(find.text('বাজারের ফর্দ'), findsOneWidget);
        expect(find.text('কী কিনবেন, লিখে রাখুন'), findsOneWidget);
        expect(find.text('ফর্দ ফাঁকা। কেনার জিনিস যোগ করুন।'), findsOneWidget);
        expect(find.text('মিলান'), findsNothing);

        // Finish button disabled while nothing checked.
        expect(
          tester
              .widget<ElevatedButton>(
                find.byKey(const ValueKey('bazar_finish_btn')),
              )
              .onPressed,
          isNull,
        );

        // Add "আলু" with ৳ ৬০ via Bangla keypad sheet.
        await tester.enterText(
          find.byKey(const ValueKey('bazar_item_name_field')),
          'আলু',
        );
        await tester.tap(find.byKey(const ValueKey('bazar_item_estimate_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('bazar_estimate_kp_6')));
        await tester.tap(find.byKey(const ValueKey('bazar_estimate_kp_0')));
        await tester.tap(find.byKey(const ValueKey('bazar_estimate_kp_done')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('bazar_item_add_btn')));
        await tester.pumpAndSettle();

        // Add "পেঁয়াজ" with ৳ ৯০.
        await tester.enterText(
          find.byKey(const ValueKey('bazar_item_name_field')),
          'পেঁয়াজ',
        );
        await tester.tap(find.byKey(const ValueKey('bazar_item_estimate_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('bazar_estimate_kp_9')));
        await tester.tap(find.byKey(const ValueKey('bazar_estimate_kp_0')));
        await tester.tap(find.byKey(const ValueKey('bazar_estimate_kp_done')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('bazar_item_add_btn')));
        await tester.pumpAndSettle();

        // Add "ডাল" without estimate.
        await tester.enterText(
          find.byKey(const ValueKey('bazar_item_name_field')),
          'ডাল',
        );
        await tester.tap(find.byKey(const ValueKey('bazar_item_add_btn')));
        await tester.pumpAndSettle();

        expect(find.text('আনুমানিক মোট ৳ ১৫০'), findsOneWidget);

        // Check আলু and ডাল (leave পেঁয়াজ unchecked).
        final items = await listRepo
            .watchItems(DemoAuthRepository.defaultDemoUser.uid)
            .first;
        final alu = items.firstWhere((i) => i.name == 'আলু');
        final dal = items.firstWhere((i) => i.name == 'ডাল');
        await tester.tap(find.byKey(ValueKey('bazar_check_${alu.id}')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('bazar_check_${dal.id}')));
        await tester.pumpAndSettle();

        // Tap "বাজার শেষ, খাতায় লিখুন" -> Write screen prefilled!
        await tester.tap(find.byKey(const ValueKey('bazar_finish_btn')));
        await tester.pumpAndSettle();

        expect(find.text('নতুন লেখা'), findsOneWidget);
        expect(find.text('৳ ৬০'), findsOneWidget);
        final descField = tester.widget<TextField>(
          find.byKey(const ValueKey('write_desc_field')),
        );
        expect(descField.controller?.text, 'আলু, ডাল');

        // Save -> returns to /list where checked items are removed & পেঁয়াজ stays!
        final saveBtn = find.byKey(const ValueKey('write_submit_btn'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(find.text('আলু'), findsNothing);
        expect(find.text('ডাল'), findsNothing);
        expect(find.text('পেঁয়াজ'), findsOneWidget);
        expect(find.text('আনুমানিক মোট ৳ ৯০'), findsOneWidget);

        // Verify saved ledger entry has category বাজার, type খরচ, amount 60 Tk.
        final decEntries = await ledgerRepo
            .watchMonthEntries(
              DemoAuthRepository.defaultDemoUser.uid,
              '2026-12',
            )
            .first;
        final bazarEntry = decEntries.firstWhere(
          (e) => e.description == 'আলু, ডাল',
        );
        expect(bazarEntry.type, EntryType.khoroch);
        expect(bazarEntry.category, EntryCategory.bazar);
        expect(bazarEntry.amountPaisa, 6000);
      },
    );
  });

  group('C4 — মেসেজ থেকে লিখুন (Paste-only bKash SMS Parser)', () {
    test('parseMobileMoneySms parses 8 realistic English bKash messages accurately', () {
      // 1. Received (money in, decimals, fee, balance)
      final received = parseMobileMoneySms(
        'You have received Tk 1,250.50 from 01712345678. Ref: freelance. Fee Tk 0.00. Balance Tk 8,450.50. TrxID 9AB12CD34E at 21/12/2026 14:30',
      );
      expect(
        received,
        const ParsedMobileMoneySms(
          type: EntryType.joma,
          amountPaisa: 125050,
          counterpartyNumber: '01712345678',
        ),
      );

      // 2. Send Money with fee (fee Tk 5.00 excluded, balance Tk 3,200.00 excluded)
      final sendMoney = parseMobileMoneySms(
        'Send Money Tk 500.00 to 01911223344 successful. Fee Tk 5.00. Balance Tk 3,200.00. TrxID 7LM45NO67P',
      );
      expect(
        sendMoney,
        const ParsedMobileMoneySms(
          type: EntryType.khoroch,
          amountPaisa: 50000,
          counterpartyNumber: '01911223344',
        ),
      );

      // 3. Cash Out with fee (fee Tk 18.50 excluded, balance excluded)
      final cashOut = parseMobileMoneySms(
        'Cash Out Tk 1,000.00 to 01611223344 successful. Fee Tk 18.50. Balance Tk 2,181.50. TrxID 6GH23IJ45K',
      );
      expect(
        cashOut,
        const ParsedMobileMoneySms(
          type: EntryType.khoroch,
          amountPaisa: 100000,
          counterpartyNumber: '01611223344',
        ),
      );

      // 4. Payment
      final payment = parseMobileMoneySms(
        'Payment of Tk 420.00 to 01799887766 is successful. Counter 1. Fee Tk 0.00. Balance Tk 1,761.50.',
      );
      expect(
        payment,
        const ParsedMobileMoneySms(
          type: EntryType.khoroch,
          amountPaisa: 42000,
          counterpartyNumber: '01799887766',
        ),
      );

      // 5. Mobile Recharge with ৳ symbol & no space
      final recharge = parseMobileMoneySms(
        'Mobile Recharge of ৳100 to 01511223344 is successful. Fee Tk 0.00. Balance Tk 1,661.50.',
      );
      expect(
        recharge,
        const ParsedMobileMoneySms(
          type: EntryType.khoroch,
          amountPaisa: 10000,
          counterpartyNumber: '01511223344',
        ),
      );

      // 6. Cash In
      final cashIn = parseMobileMoneySms(
        'Cash In Tk 2,000.00 from 01811223344 successful. Fee Tk 0.00. Balance Tk 10,450.50.',
      );
      expect(
        cashIn,
        const ParsedMobileMoneySms(
          type: EntryType.joma,
          amountPaisa: 200000,
          counterpartyNumber: '01811223344',
        ),
      );

      // 7. Utility Bill with fee & no counterparty mobile number
      final bill = parseMobileMoneySms(
        'Your DESCO Bill payment of Tk 1,500.75 is successful. Fee Tk 15.00. Balance Tk 145.75.',
      );
      expect(
        bill,
        const ParsedMobileMoneySms(
          type: EntryType.khoroch,
          amountPaisa: 150075,
          counterpartyNumber: null,
        ),
      );

      // 8. Refund tolerant of mixed case, extra spacing, ৳1250, and +88 prefix
      final refund = parseMobileMoneySms(
        '  rEfUnD   of   ৳1250   from  +8801712345678.   new   balance   ৳ 9,000.00  ',
      );
      expect(
        refund,
        const ParsedMobileMoneySms(
          type: EntryType.joma,
          amountPaisa: 125000,
          counterpartyNumber: '01712345678',
        ),
      );

      // Never picks Balance or Fee as the amount when no transaction amount exists.
      expect(
        parseMobileMoneySms('Fee Tk 15.00. Balance Tk 5,000.00.'),
        isNull,
      );
      expect(parseMobileMoneySms('Hello, no money here'), isNull);
    });

    testWidgets(
      'Write screen paste sheet handles invalid text and fills form from bKash SMS',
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

        await tester.tap(find.text('আজকের পাতা খুলুন'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('লিখুন'));
        await tester.pumpAndSettle();

        // Tap paste icon in header.
        await tester.tap(find.byKey(const ValueKey('write_sms_paste_btn')));
        await tester.pumpAndSettle();
        expect(find.text('মেসেজ থেকে লিখুন'), findsOneWidget);

        // Invalid text -> "মেসেজ থেকে টাকা পাওয়া যায়নি".
        await tester.enterText(
          find.byKey(const ValueKey('sms_paste_input')),
          'Balance Tk 4,000.00',
        );
        await tester.tap(find.byKey(const ValueKey('sms_paste_read_btn')));
        await tester.pumpAndSettle();
        expect(find.text('মেসেজ থেকে টাকা পাওয়া যায়নি'), findsOneWidget);

        // Paste valid received bKash SMS -> preview -> "ফর্মে নিন" -> fills Write form!
        await tester.enterText(
          find.byKey(const ValueKey('sms_paste_input')),
          'You have received Tk 1,250.50 from 01712345678. Fee Tk 0.00. Balance Tk 8,450.50.',
        );
        await tester.tap(find.byKey(const ValueKey('sms_paste_read_btn')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('sms_paste_preview')), findsOneWidget);
        expect(find.text('৳ ১,২৫০.৫০'), findsOneWidget);
        expect(find.text('01712345678'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('sms_paste_fill_btn')));
        await tester.pumpAndSettle();

        // Write form is prefilled with amount, description, and বিকাশ source.
        expect(find.text('৳ ১,২৫০.৫০'), findsOneWidget);
        final descField = tester.widget<TextField>(
          find.byKey(const ValueKey('write_desc_field')),
        );
        expect(descField.controller?.text, 'বিকাশ পেলাম 01712345678');
      },
    );
  });
}
