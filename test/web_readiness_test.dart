import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind, kPrimaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/core/config/app_config.dart';
import 'package:lal_khata/core/config/platform_capabilities.dart';
import 'package:lal_khata/core/data/demo_seed_data.dart';
import 'package:lal_khata/core/theme/app_colors.dart';
import 'package:lal_khata/core/widgets/bangla_keypad.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/domain/app_user.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/auth/presentation/auth_screen.dart';
import 'package:lal_khata/features/baki/data/baki_repository.dart';
import 'package:lal_khata/features/baki/presentation/baki_providers.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_providers.dart';
import 'package:lal_khata/features/reminders/daily_reminder.dart';
import 'package:lal_khata/features/security/app_lock.dart';
import 'package:lal_khata/l10n/app_localizations_bn.dart';
import 'package:material_ui/material_ui.dart';

class _SpyLocalAuth implements LocalAuthGateway {
  int supportCalls = 0;
  int authCalls = 0;
  @override
  Future<bool> isDeviceSupported() async {
    supportCalls++;
    return true;
  }

  @override
  Future<bool> authenticate({required String localizedReason}) async {
    authCalls++;
    return true;
  }
}

class _SpyScreenSecurity implements ScreenSecurityGateway {
  final List<bool> calls = [];
  @override
  Future<void> setSecureFlag(bool enabled) async => calls.add(enabled);
}

class _SpyReminderGateway implements DailyReminderGateway {
  int calls = 0;
  @override
  Future<bool> requestPermission() async {
    calls++;
    return true;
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
    calls++;
  }

  @override
  Future<void> cancel() async {
    calls++;
  }
}

class _PopupBlockedGoogleAuthRepo extends DemoAuthRepository {
  _PopupBlockedGoogleAuthRepo({super.initialUser});

  int deleteAccountCalls = 0;

  @override
  Future<void> reauthenticateWithGoogle() async {
    throw const AuthFailure('popup-blocked');
  }

  @override
  Future<void> deleteAccount() async {
    deleteAccountCalls++;
    await super.deleteAccount();
  }
}

class _DelayedRestoreAuthRepo extends DemoAuthRepository {
  _DelayedRestoreAuthRepo(this._restoredUser) : super(initialUser: null);

  final AppUser _restoredUser;
  final _ctrl = StreamController<AppUser?>.broadcast();

  void emitRestored() {
    if (!_ctrl.isClosed) _ctrl.add(_restoredUser);
  }

  @override
  Stream<AppUser?> authStateChanges() => _ctrl.stream;

  @override
  void dispose() {
    _ctrl.close();
    super.dispose();
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Web Platform Guards & Capabilities', () {
    testWidgets(
      'Web hides App Lock, Daily Reminder, and Baki SMS button while skipping native plugins and keeping SMS paste working',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        final ledgerRepo = InMemoryLedgerRepository();
        final bakiRepo = InMemoryBakiRepository(ledgerRepository: ledgerRepo);
        final spyAuth = _SpyLocalAuth();
        final spyScreenSec = _SpyScreenSecurity();
        final spyReminder = _SpyReminderGateway();
        addTearDown(authRepo.dispose);
        addTearDown(ledgerRepo.dispose);
        addTearDown(bakiRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              platformCapabilitiesProvider.overrideWithValue(
                const PlatformCapabilities.web(),
              ),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
              bakiRepositoryProvider.overrideWithValue(bakiRepo),
              localAuthGatewayProvider.overrideWithValue(spyAuth),
              screenSecurityGatewayProvider.overrideWithValue(spyScreenSec),
              dailyReminderGatewayProvider.overrideWithValue(spyReminder),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Native mobile plugins were never invoked on web.
        expect(spyAuth.supportCalls, 0);
        expect(spyScreenSec.calls, isEmpty);
        expect(spyReminder.calls, 0);

        // Open Cover settings: App Lock, Daily Reminder & Security section are hidden.
        await tester.tap(find.byKey(const ValueKey('cover_name_row')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('app_lock_switch')), findsNothing);
        expect(find.byKey(const ValueKey('reminder_switch')), findsNothing);
        expect(find.byKey(const ValueKey('reminder_time_row')), findsNothing);
        expect(find.text('নিরাপত্তা'), findsNothing);
        // Language, opening balance, sign out & delete stay visible.
        expect(find.byKey(const ValueKey('lang_bn_btn')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('settings_opening_balances_row')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('cover_sign_out_btn')), findsOneWidget);
        Navigator.of(tester.element(find.byKey(const ValueKey('lang_bn_btn'))))
            .pop();
        await tester.pumpAndSettle();

        // Open Today's page -> Write: paste-an-SMS button stays visible and works!
        await tester.tap(find.text('আজকের পাতা খুলুন'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('লিখুন'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('write_sms_paste_btn')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('write_sms_paste_btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('sms_paste_input')),
          'You have received Tk 250.00 from 01711111111. Fee Tk 0.00. Balance Tk 1,250.00.',
        );
        await tester.tap(find.byKey(const ValueKey('sms_paste_read_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('sms_paste_fill_btn')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('sms_paste_fill_btn')));
        await tester.pumpAndSettle();
        expect(find.text('৳ ২৫০'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();

        // Baki tab: "তাগাদা পাঠান" (sms:) button is hidden on web, while "টাকা পেলাম" remains.
        await tester.tap(find.text('বাকি'));
        await tester.pumpAndSettle();
        expect(find.text('তাগাদা পাঠান'), findsNothing);
        expect(find.text('টাকা পেলাম'), findsOneWidget);
      },
    );

    test(
      'Web popup-blocked auth error maps to Bangla guidance & persistence fallback handles IndexedDB failure cleanly',
      () async {
        final l10n = AppLocalizationsBn();
        final popupBlockedMsg = localizeAuthError(
          l10n,
          const AuthFailure('popup-blocked'),
        );
        expect(popupBlockedMsg, isNotNull);
        expect(popupBlockedMsg, contains('পপ-আপ'));
        expect(popupBlockedMsg, contains('ইমেইল'));

        expect(
          localizeAuthError(l10n, const AuthFailure('popup-closed-by-user')),
          isNull,
        );
        expect(
          localizeAuthError(l10n, const AuthFailure('cancelled-popup-request')),
          isNull,
        );

        // Multi-tab persistence helper succeeds when IndexedDB is available,
        // and falls back to online-only without throwing when IndexedDB fails.
        expect(
          await AppBootstrap.enableWebPersistenceSafely(() async {}),
          isTrue,
        );
        expect(
          await AppBootstrap.enableWebPersistenceSafely(
            () async => throw StateError('IndexedDB unavailable in private mode'),
          ),
          isFalse,
        );
      },
    );

    testWidgets(
      'Web Google re-auth popup-blocked on account delete aborts safely with zero data deleted',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const googleUser = AppUser(
          uid: 'demo-rafi',
          email: 'rafi@lalkhata.app',
          displayName: 'রাফি',
          providerKind: AuthProviderKind.google,
        );
        final authRepo = _PopupBlockedGoogleAuthRepo(initialUser: googleUser);
        final ledgerRepo = InMemoryLedgerRepository();
        addTearDown(authRepo.dispose);
        addTearDown(ledgerRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              platformCapabilitiesProvider.overrideWithValue(
                const PlatformCapabilities.web(),
              ),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('cover_name_row')));
        await tester.pumpAndSettle();
        final deleteRow = find.byKey(
          const ValueKey('settings_delete_account_row'),
        );
        await tester.ensureVisible(deleteRow);
        await tester.tap(deleteRow);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('delete_account_confirm_btn')),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('পপ-আপ ব্লক'), findsOneWidget);
        expect(authRepo.deleteAccountCalls, 0);
        expect(await ledgerRepo.watchProfile('demo-rafi').first, isNotNull);
        expect(
          await ledgerRepo.watchMonthEntries('demo-rafi', '2026-12').first,
          isNotEmpty,
        );
      },
    );
  });

  group('Desktop / Web Usability (480px frame, mouse drag, physical keyboard)', () {
    testWidgets(
      'Wide screen (1280x800) centres app in 480px column on dark maroon; phone (390x844) stays full-screen',
      (tester) async {
        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        addTearDown(authRepo.dispose);

        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              platformCapabilitiesProvider.overrideWithValue(
                const PlatformCapabilities.web(),
              ),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
              authRepositoryProvider.overrideWithValue(authRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        final backdrop = tester.widget<ColoredBox>(
          find.byKey(const ValueKey('desktop_frame_backdrop')),
        );
        expect(backdrop.color, AppColors.maroonDark);
        final columnSize = tester.getSize(
          find.byKey(const ValueKey('desktop_frame_column')),
        );
        expect(columnSize.width, kWideFrameMaxWidth);
        expect(tester.takeException(), isNull);

        // Resize to phone width -> full-screen (no desktop backdrop).
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('desktop_frame_backdrop')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Mouse drag swipes Today page to previous day & physical keyboard drives BanglaKeypad without hijacking TextField',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        final ledgerRepo = InMemoryLedgerRepository();
        addTearDown(authRepo.dispose);
        addTearDown(ledgerRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              platformCapabilitiesProvider.overrideWithValue(
                const PlatformCapabilities.web(),
              ),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Open Today's page (21 Dec) and swipe right with a MOUSE pointer to go to 20 Dec.
        await tester.tap(find.text('আজকের পাতা খুলুন'));
        await tester.pumpAndSettle();
        expect(find.text('পাতা ২১'), findsOneWidget);

        // Verify MaterialApp ScrollBehavior includes mouse & trackpad drag devices.
        final scrollBehavior = ScrollConfiguration.of(
          tester.element(find.byKey(const ValueKey('ledger_swipe_area'))),
        );
        expect(scrollBehavior.dragDevices, contains(PointerDeviceKind.mouse));
        expect(scrollBehavior.dragDevices, contains(PointerDeviceKind.trackpad));

        // Open Today's page (21 Dec) and swipe right with a MOUSE pointer to go to 20 Dec.
        final swipeRect = tester.getRect(
          find.byKey(const ValueKey('ledger_swipe_area')),
        );
        final swipeStart = Offset(swipeRect.center.dx - 80, swipeRect.bottom - 140);
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: kPrimaryButton,
        );
        await mouse.addPointer(location: swipeStart);
        await mouse.down(swipeStart);
        for (var i = 1; i <= 6; i++) {
          await mouse.moveBy(
            const Offset(40, 0),
            timeStamp: Duration(milliseconds: 16 * i),
          );
        }
        await mouse.up(timeStamp: const Duration(milliseconds: 112));
        await tester.pumpAndSettle();
        expect(find.text('পাতা ২০'), findsOneWidget);

        // Open Write screen and test physical keyboard input on BanglaKeypad.
        await tester.tap(find.text('লিখুন'));
        await tester.pumpAndSettle();

        // 1) Focus description TextField: physical digits must NOT alter keypad amount.
        final descFinder = find.byKey(const ValueKey('write_desc_field'));
        await tester.tap(descFinder);
        await tester.pump();
        await tester.enterText(descFinder, 'চা-বিস্কুট');
        await tester.sendKeyEvent(LogicalKeyboardKey.digit9);
        await tester.pump();
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('write_amount_display')))
              .data,
          '৳ ০',
        );

        // 2) Unfocus description -> physical keys 7, 5, ., 5, Backspace, Enter submit ৳ ৭৫!
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
        await tester.sendKeyEvent(LogicalKeyboardKey.period);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
        await tester.pump();
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('write_amount_display')))
              .data,
          '৳ ৭৫.৫',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pump();
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('write_amount_display')))
              .data,
          '৳ ৭৫',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        // Entry was saved via Enter and returned to page 20!
        expect(find.text('চা-বিস্কুট'), findsOneWidget);
        expect(find.text('৭৫'), findsAtLeastNWidgets(1));
      },
    );

    test('BanglaKeypad.classifyKeyEvent maps digits, numpad, Bangla digits, dot, Backspace, Enter', () {
      const zeroTs = Duration.zero;
      expect(
        BanglaKeypad.classifyKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.digit5,
            logicalKey: LogicalKeyboardKey.digit5,
            timeStamp: zeroTs,
          ),
        )?.digit,
        '5',
      );
      expect(
        BanglaKeypad.classifyKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.numpad3,
            logicalKey: LogicalKeyboardKey.numpad3,
            timeStamp: zeroTs,
          ),
        )?.digit,
        '3',
      );
      expect(
        BanglaKeypad.classifyKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.period,
            logicalKey: LogicalKeyboardKey.period,
            timeStamp: zeroTs,
          ),
        )?.kind,
        BanglaKeypadKeyKind.decimal,
      );
      expect(
        BanglaKeypad.classifyKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.backspace,
            logicalKey: LogicalKeyboardKey.backspace,
            timeStamp: zeroTs,
          ),
        )?.kind,
        BanglaKeypadKeyKind.backspace,
      );
      expect(
        BanglaKeypad.classifyKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.enter,
            logicalKey: LogicalKeyboardKey.enter,
            timeStamp: zeroTs,
          ),
        )?.kind,
        BanglaKeypadKeyKind.enter,
      );
    });
  });

  group('Web Deep-Link Refresh & Release Safety', () {
    testWidgets(
      'Router waits for async web auth hydration so /page/2026-12-21 is not lost on refresh',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final delayedAuth = _DelayedRestoreAuthRepo(
          DemoAuthRepository.defaultDemoUser,
        );
        final ledgerRepo = InMemoryLedgerRepository();
        addTearDown(delayedAuth.dispose);
        addTearDown(ledgerRepo.dispose);

        // Simulate browser refresh directly onto /page/2026-12-21.
        tester.binding.platformDispatcher.defaultRouteNameTestValue =
            '/page/2026-12-21';
        addTearDown(
          tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              platformCapabilitiesProvider.overrideWithValue(
                const PlatformCapabilities.web(),
              ),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
              authRepositoryProvider.overrideWithValue(delayedAuth),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pump();

        // Auth restores asynchronously from IndexedDB -> user stays on /page/2026-12-21!
        delayedAuth.emitRestored();
        await tester.pumpAndSettle();

        expect(find.text('আজকের পাতা'), findsOneWidget);
        expect(find.text('পাতা ২১'), findsOneWidget);
        expect(find.text('১৮,৪৫০'), findsOneWidget);
      },
    );

    test(
      'Web release safety: flags ignored in release mode & GoogleFonts runtime fetching disabled',
      () {
        final flags = AppConfig.resolveRuntimeFlags(
          isReleaseMode: true,
          useEmulatorFlag: true,
          demoModeFlag: true,
        );
        expect(flags.useEmulator, isFalse);
        expect(flags.demoMode, isFalse);

        final realClock = DateTime(2027, 5, 10, 14, 30);
        final resolved = resolveClockNow(
          isDebugMode: false,
          fakeTodayOverride: '2026-12-21',
          systemClock: () => realClock,
        );
        expect(resolved, realClock);
        expect(GoogleFonts.config.allowRuntimeFetching, isFalse);
        expect(DemoSeedData.profile.openingDate, '2026-10-01');
      },
    );
  });
}
