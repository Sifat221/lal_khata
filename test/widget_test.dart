import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/auth/presentation/auth_screen.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_providers.dart';
import 'package:lal_khata/l10n/app_localizations_bn.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Future<void> enterDemoToCover(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          firebaseReadyProvider.overrideWithValue(false),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12, 0)),
        ],
        child: const LalKhataApp(),
      ),
    );
    await tester.pumpAndSettle();

    final demoBtn = find.byKey(const ValueKey('auth_demo_btn'));
    await tester.ensureVisible(demoBtn);
    await tester.tap(demoBtn);
    await tester.pumpAndSettle();
  }

  test('clockProvider FAKE_TODAY applies in debug builds and is ignored in release builds', () {
    final realDate = DateTime(2026, 12, 23, 9, 30);

    final debugNow = resolveClockNow(
      isDebugMode: true,
      fakeTodayOverride: '2026-12-21',
      systemClock: () => realDate,
    );
    expect(debugNow.year, 2026);
    expect(debugNow.month, 12);
    expect(debugNow.day, 21);

    final releaseNow = resolveClockNow(
      isDebugMode: false,
      fakeTodayOverride: '2026-12-21',
      systemClock: () => realDate,
    );
    expect(releaseNow, realDate);
  });

  testWidgets(
    'FAKE_TODAY=2026-12-21 via clockProvider renders পাতা ২১ / ৩১, carry ১৩,৮৫০, closing ১৮,৪৫০',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      DateTime fakeClock() => resolveClockNow(
        isDebugMode: true,
        fakeTodayOverride: '2026-12-21',
        systemClock: () => DateTime(2026, 12, 23, 14, 0),
      );
      final authRepo = DemoAuthRepository(
        initialUser: DemoAuthRepository.defaultDemoUser,
      );
      addTearDown(authRepo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            firebaseReadyProvider.overrideWithValue(false),
            clockProvider.overrideWithValue(fakeClock),
            authRepositoryProvider.overrideWithValue(authRepo),
          ],
          child: const LalKhataApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('২১ / ৩১'), findsOneWidget);
      expect(find.text('ডিসেম্বর ২০২৬'), findsOneWidget);

      await tester.tap(find.text('আজকের পাতা খুলুন'));
      await tester.pumpAndSettle();

      expect(find.text('আজকের পাতা'), findsOneWidget);
      expect(find.text('সোমবার, ২১ ডিসেম্বর'), findsOneWidget);
      expect(find.text('১৩,৮৫০'), findsOneWidget);
      expect(find.text('১৮,৪৫০'), findsOneWidget);
    },
  );

  test('Bangla Firebase Auth error table maps all section 12.1 error codes', () {
    final l10n = AppLocalizationsBn();
    expect(
      localizeAuthError(l10n, const AuthFailure('invalid-email')),
      'ইমেইল ঠিকানাটি সঠিক নয়',
    );
    expect(
      localizeAuthError(l10n, const AuthFailure('user-disabled')),
      'এই অ্যাকাউন্টটি নিষ্ক্রিয় করা হয়েছে',
    );
    expect(
      localizeAuthError(l10n, const AuthFailure('user-not-found')),
      'এই ইমেইলে কোনো খাতা পাওয়া যায়নি',
    );
    expect(
      localizeAuthError(l10n, const AuthFailure('wrong-password')),
      'ইমেইল বা পাসওয়ার্ড ভুল হয়েছে',
    );
    expect(
      localizeAuthError(l10n, const AuthFailure('invalid-credential')),
      'ইমেইল বা পাসওয়ার্ড ভুল হয়েছে',
    );
    expect(
      localizeAuthError(l10n, const AuthFailure('email-already-in-use')),
      'এই ইমেইল দিয়ে আগেই খাতা খোলা আছে',
    );
    expect(
      localizeAuthError(l10n, const AuthFailure('weak-password')),
      'পাসওয়ার্ডটি খুবই দুর্বল — কমপক্ষে ৬ অক্ষর দিন',
    );
    expect(
      localizeAuthError(l10n, const AuthFailure('too-many-requests')),
      'অনেকবার চেষ্টা করা হয়েছে, কিছুক্ষণ পরে আবার চেষ্টা করুন',
    );
    expect(
      localizeAuthError(l10n, const AuthFailure('network-request-failed')),
      'ইন্টারনেট সংযোগ নেই, পরে আবার চেষ্টা করুন',
    );
    expect(localizeAuthError(l10n, const AuthFailure('cancelled')), isNull);
  });

  testWidgets(
    '/welcome redirect triggers when users/{uid} is missing and creates profile',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final authRepo = DemoAuthRepository(
        initialUser: DemoAuthRepository.defaultDemoUser,
      );
      final ledgerRepo = InMemoryLedgerRepository(
        omitProfile: true,
        entries: const [],
        summaries: const [],
      );
      addTearDown(authRepo.dispose);
      addTearDown(ledgerRepo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            firebaseReadyProvider.overrideWithValue(false),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12, 0)),
            authRepositoryProvider.overrideWithValue(authRepo),
            ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
          ],
          child: const LalKhataApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Redirected to /welcome because users/{uid} is missing.
      expect(find.text('স্বাগতম'), findsOneWidget);
      expect(find.text('হাতে নগদ'), findsOneWidget);
      expect(find.text('বিকাশ'), findsOneWidget);
      expect(find.text('কার্ড'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('welcome_name_field')),
        'সাদমান',
      );
      await tester.enterText(
        find.byKey(const ValueKey('welcome_cash_field')),
        '1500',
      );
      await tester.enterText(
        find.byKey(const ValueKey('welcome_bkash_field')),
        '500',
      );
      await tester.enterText(
        find.byKey(const ValueKey('welcome_card_field')),
        '200',
      );

      final startBtn = find.byKey(const ValueKey('welcome_submit_button'));
      await tester.ensureVisible(startBtn);
      await tester.tap(startBtn);
      await tester.pumpAndSettle();

      // Redirects to /cover with the newly created profile name.
      expect(find.text('সাদমান'), findsOneWidget);
      expect(find.text('আজকের পাতা খুলুন'), findsOneWidget);
    },
  );

  testWidgets(
    'Auth supports forgot password dialog and sign-up mode; Cover sheet switches language and signs out',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            firebaseReadyProvider.overrideWithValue(false),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12, 0)),
          ],
          child: const LalKhataApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Forgot password dialog works.
      expect(find.text('পাসওয়ার্ড ভুলে গেছেন?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('auth_forgot_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('reset_email_field')),
        'rafi@lalkhata.app',
      );
      await tester.tap(find.byKey(const ValueKey('reset_send_btn')));
      await tester.pumpAndSettle();
      expect(
        find.text('পাসওয়ার্ড রিসেট লিংক আপনার ইমেইলে পাঠানো হয়েছে'),
        findsOneWidget,
      );

      // Toggle sign-up mode ("নতুন খাতা খুলুন").
      await tester.tap(find.byKey(const ValueKey('auth_toggle_mode_btn')));
      await tester.pumpAndSettle();
      expect(find.text('নতুন খাতা খুলুন'), findsNWidgets(2)); // heading + button

      // Wait for reset SnackBar to dismiss before tapping demo button below it.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Enter demo mode -> Cover.
      final demoBtn = find.byKey(const ValueKey('auth_demo_btn'));
      await tester.ensureVisible(demoBtn);
      await tester.tap(demoBtn);
      await tester.pumpAndSettle();

      // Long-press Cover title in debug mode opens "Load demo data" dialog.
      await tester.longPress(find.byKey(const ValueKey('cover_title_gesture')));
      await tester.pumpAndSettle();
      expect(find.text('ডেমো ডেটা লোড করবেন?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('confirm_load_demo_btn')));
      await tester.pumpAndSettle();

      // Tap name row -> bottom sheet with বাংলা/English switch & বেরিয়ে যান.
      await tester.tap(find.byKey(const ValueKey('cover_name_row')));
      await tester.pumpAndSettle();
      expect(find.text('বাংলা'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('বেরিয়ে যান'), findsOneWidget);

      // Switch to English -> Cover updates live.
      await tester.tap(find.byKey(const ValueKey('lang_en_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Sign Out'), findsOneWidget);

      // Switch back to Bangla, then sign out.
      await tester.tap(find.byKey(const ValueKey('lang_bn_btn')));
      await tester.pumpAndSettle();
      final signOutBtn = find.byKey(const ValueKey('cover_sign_out_btn'));
      await tester.ensureVisible(signOutBtn);
      await tester.tap(signOutBtn);
      await tester.pumpAndSettle();
      expect(find.text('খাতায় প্রবেশ করুন'), findsOneWidget);
    },
  );

  testWidgets(
    'Today page + Write create/edit/delete + tomorrow swipe cap work end-to-end',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await enterDemoToCover(tester);

      // Verify Cover (Screenshot 1).
      expect(find.text('রাফি'), findsOneWidget);
      expect(find.text('ডিসেম্বর ২০২৬'), findsOneWidget);
      expect(find.text('২১ / ৩১'), findsOneWidget);

      // Open Today's page (Screenshot 2).
      await tester.tap(find.text('আজকের পাতা খুলুন'));
      await tester.pumpAndSettle();

      expect(find.text('আজকের পাতা'), findsOneWidget);
      expect(find.text('পাতা ২১'), findsOneWidget);
      expect(find.text('১৩,৮৫০'), findsOneWidget);
      expect(find.text('৫,০০০'), findsNWidgets(2));
      expect(find.text('৪০০'), findsOneWidget);
      expect(find.text('১৮,৪৫০'), findsOneWidget);

      // Swipe to delete "চা-সিঙ্গারা" then Undo.
      await tester.drag(find.text('চা-সিঙ্গারা'), const Offset(-350, 0));
      await tester.pumpAndSettle();
      expect(find.text('৩৭০'), findsOneWidget);
      await tester.tap(find.text('ফিরিয়ে আনুন'));
      await tester.pumpAndSettle();
      expect(find.text('৪০০'), findsOneWidget);

      // Tap "লিখুন" -> create ৳ ২৫০ entry.
      await tester.tap(find.text('লিখুন'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('write_desc_field')),
        'রাতের খাবার',
      );
      await tester.tap(find.byKey(const ValueKey('keypad_2')));
      await tester.tap(find.byKey(const ValueKey('keypad_5')));
      await tester.tap(find.byKey(const ValueKey('keypad_0')));
      await tester.pump();
      expect(find.text('৳ ২৫০'), findsOneWidget);

      final submitBtn = find.byKey(const ValueKey('write_submit_btn'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(find.text('রাতের খাবার'), findsOneWidget);
      expect(find.text('৬৫০'), findsOneWidget);

      // Tap newly added entry -> opens Edit mode ("লেখা সম্পাদনা", "সংরক্ষণ করুন").
      await tester.tap(find.text('রাতের খাবার'));
      await tester.pumpAndSettle();
      expect(find.text('লেখা সম্পাদনা'), findsOneWidget);
      expect(find.text('সংরক্ষণ করুন'), findsOneWidget);

      // Delete from edit mode via confirm dialog.
      await tester.tap(find.byKey(const ValueKey('write_delete_btn')));
      await tester.pumpAndSettle();
      expect(find.text('লেখাটি মুছে ফেলবেন?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('write_delete_confirm_btn')));
      await tester.pumpAndSettle();
      expect(find.text('রাতের খাবার'), findsNothing);
      expect(find.text('৪০০'), findsOneWidget);

      // Swipe left once on the carry row -> tomorrow (22 Dec, empty state visible).
      await tester.fling(
        find.text('পূর্বের জের'),
        const Offset(-300, 0),
        1000,
      );
      await tester.pumpAndSettle();
      expect(find.text('পাতা ২২'), findsOneWidget);
      expect(find.text('এই পাতায় এখনো কোনো লেখা নেই'), findsOneWidget);

      // Swiping left again is capped at tomorrow.
      await tester.fling(
        find.text('পূর্বের জের'),
        const Offset(-300, 0),
        1000,
      );
      await tester.pumpAndSettle();
      expect(find.text('পাতা ২২'), findsOneWidget);
      expect(find.text('আগামীকালের পরের পাতা এখনো খোলা হয়নি'), findsOneWidget);
    },
  );

  testWidgets(
    'Baki verifies দেবো buttons (শোধ করলাম/আরও বাকি), keypad settle overpay guard, disabled তাগাদা, and long-press menu',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await enterDemoToCover(tester);
      await tester.tap(find.text('আজকের পাতা খুলুন'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('বাকি'));
      await tester.pumpAndSettle();

      // Totals match Screenshot 4.
      expect(find.text('৳ ২,৩০০'), findsOneWidget);
      expect(find.text('নিট: ১,৫০০ টাকা বেশি পাবেন'), findsOneWidget);

      // Open keypad settle sheet on তানভীর ভাই (due ৳ ১,২০০).
      await tester.tap(find.byKey(const ValueKey('baki_settle_person-tanvir')));
      await tester.pumpAndSettle();
      expect(find.text('সব টাকা মিটিয়ে দিন'), findsOneWidget);

      // Enter 2000 (> 1200) -> overpay error shown!
      await tester.tap(find.byKey(const ValueKey('settle_keypad_2')));
      await tester.tap(find.byKey(const ValueKey('settle_keypad_0')));
      await tester.tap(find.byKey(const ValueKey('settle_keypad_0')));
      await tester.tap(find.byKey(const ValueKey('settle_keypad_0')));
      await tester.pump();
      expect(find.text('বাকির চেয়ে বেশি লেখা যাবে না'), findsOneWidget);

      // Tap "সব টাকা মিটিয়ে দিন" -> fills exact ৳ ১,২০০, clears error.
      await tester.tap(find.byKey(const ValueKey('settle_full_btn')));
      await tester.pump();
      expect(find.text('বাকির চেয়ে বেশি লেখা যাবে না'), findsNothing);
      await tester.tap(find.text('বাতিল'));
      await tester.pumpAndSettle();

      // Expand সাদিয়া (no phone) -> তাগাদা পাঠান button is disabled.
      await tester.tap(find.text('সাদিয়া'));
      await tester.pumpAndSettle();
      final sadiaTagada = tester.widget<OutlinedButton>(
        find.byKey(const ValueKey('baki_tagada_person-sadia')),
      );
      expect(sadiaTagada.onPressed, isNull);

      // Expand মুদির দোকান (দেবো) -> buttons are "আরও বাকি" and "শোধ করলাম".
      await tester.ensureVisible(find.text('মুদির দোকান'));
      await tester.tap(find.text('মুদির দোকান'));
      await tester.pumpAndSettle();
      expect(find.text('আরও বাকি'), findsOneWidget);
      expect(find.text('শোধ করলাম'), findsOneWidget);

      // Long-press রাকিব -> shows সম্পাদনা, আর্কাইভ করুন, মুছে ফেলুন.
      await tester.ensureVisible(find.text('রাকিব'));
      await tester.longPress(find.text('রাকিব'));
      await tester.pumpAndSettle();
      expect(find.text('সম্পাদনা'), findsOneWidget);
      expect(find.text('আর্কাইভ করুন'), findsOneWidget);
      expect(find.text('মুছে ফেলুন'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('baki_menu_archive')));
      await tester.pumpAndSettle();
      expect(find.text('রাকিব'), findsNothing);
    },
  );

  testWidgets(
    'Hisab Milan matches via +50 stepper as well as unknown expense and stamps seal',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await enterDemoToCover(tester);
      await tester.tap(find.text('আজকের পাতা খুলুন'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('মিলান'));
      await tester.pumpAndSettle();

      // Screenshot 5 state.
      expect(find.text('৳ ২,৮৫০'), findsOneWidget);
      expect(find.text('৳ ২,৮০০'), findsOneWidget);
      expect(find.text('১৫টি নোট'), findsOneWidget);
      expect(find.text('৳ ৫০ কম পাওয়া গেছে'), findsOneWidget);

      // Add one ৳ ৫০ note -> counted rises to ৳ ২,৮৫০ -> হিসাব মিলেছে!
      await tester.tap(find.byKey(const ValueKey('milan_inc_50')));
      await tester.pumpAndSettle();
      expect(find.text('১৬টি নোট'), findsOneWidget);
      expect(find.text('হিসাব মিলেছে'), findsOneWidget);
      expect(find.text('সিল দিন'), findsOneWidget);

      // Stamp seal.
      await tester.tap(find.text('সিল দিন'));
      await tester.pumpAndSettle();
      expect(find.text('সিল দেওয়া হয়েছে'), findsOneWidget);
    },
  );

  for (final size in [const Size(360, 800), const Size(430, 932)]) {
    testWidgets(
      'Zero layout overflow at text scale 1.3 on ${size.width.toInt()}x${size.height.toInt()} across all screens',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.3),
            ),
            child: ProviderScope(
              overrides: [
                firebaseReadyProvider.overrideWithValue(false),
                clockProvider.overrideWithValue(
                  () => DateTime(2026, 12, 21, 12, 0),
                ),
              ],
              child: const LalKhataApp(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Auth -> Cover
        final demoBtn = find.byKey(const ValueKey('auth_demo_btn'));
        await tester.ensureVisible(demoBtn);
        await tester.tap(demoBtn);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Cover -> Today
        final openToday = find.text('আজকের পাতা খুলুন');
        await tester.ensureVisible(openToday);
        await tester.tap(openToday);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Today -> Write -> back
        await tester.tap(find.text('লিখুন'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();

        // Today -> Baki
        await tester.tap(find.text('বাকি'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Baki -> Milan
        await tester.tap(find.text('মিলান'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
