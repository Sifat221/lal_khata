import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/core/config/platform_capabilities.dart';
import 'package:lal_khata/core/data/demo_seed_data.dart';
import 'package:lal_khata/core/routing/app_router.dart';
import 'package:lal_khata/core/utils/bangla_formatters.dart';
import 'package:lal_khata/core/utils/date_key.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/auth/presentation/auth_screen.dart';
import 'package:lal_khata/features/auth/presentation/welcome_screen.dart';
import 'package:lal_khata/features/baki/data/baki_repository.dart';
import 'package:lal_khata/features/baki/domain/baki_models.dart';
import 'package:lal_khata/features/baki/presentation/baki_providers.dart';
import 'package:lal_khata/features/bazar_list/data/bazar_list_repository.dart';
import 'package:lal_khata/features/bazar_list/domain/bazar_list_models.dart';
import 'package:lal_khata/features/bazar_list/presentation/bazar_list_providers.dart';
import 'package:lal_khata/features/bazar_list/presentation/bazar_list_screen.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/domain/ledger_calculator.dart';
import 'package:lal_khata/features/ledger/domain/ledger_models.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_providers.dart';
import 'package:lal_khata/features/ledger/presentation/opening_balances_sheet.dart';
import 'package:lal_khata/features/milan/data/milan_repository.dart';
import 'package:lal_khata/features/milan/presentation/milan_providers.dart';
import 'package:lal_khata/features/month/presentation/month_summary_screen.dart';
import 'package:lal_khata/features/reminders/daily_reminder.dart';
import 'package:lal_khata/features/security/app_lock.dart';
import 'package:lal_khata/features/security/app_lock_screen.dart';
import 'package:lal_khata/features/write/presentation/write_entry_screen.dart';
import 'package:lal_khata/firebase_options.dart';
import 'package:lal_khata/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  int requestCalls = 0;
  int scheduleCalls = 0;
  int cancelCalls = 0;

  @override
  Future<bool> requestPermission() async {
    requestCalls++;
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
    scheduleCalls++;
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
  }
}

typedef _ViewportConfig = ({
  String name,
  Size size,
  double topPadding,
  double bottomPadding,
  bool expectCenteredColumn,
});

const List<_ViewportConfig> _layoutViewports = [
  (
    name: '360x640 compact',
    size: Size(360, 640),
    topPadding: 0,
    bottomPadding: 0,
    expectCenteredColumn: false,
  ),
  (
    name: '411x891 standard',
    size: Size(411, 891),
    topPadding: 0,
    bottomPadding: 0,
    expectCenteredColumn: false,
  ),
  (
    name: '390x844 notched iPhone',
    size: Size(390, 844),
    topPadding: 59,
    bottomPadding: 34,
    expectCenteredColumn: false,
  ),
  (
    name: '411x891 Android gesture nav',
    size: Size(411, 891),
    topPadding: 24,
    bottomPadding: 24,
    expectCenteredColumn: false,
  ),
  (
    name: '800x1280 tablet',
    size: Size(800, 1280),
    topPadding: 24,
    bottomPadding: 20,
    expectCenteredColumn: true,
  ),
  (
    name: '1280x800 desktop',
    size: Size(1280, 800),
    topPadding: 0,
    bottomPadding: 0,
    expectCenteredColumn: true,
  ),
];

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('1. Platform Matrix Capabilities (Android, iOS, Web)', () {
    test(
      'PlatformCapabilities factories match the Android / iOS / Web support matrix',
      () {
        const android = PlatformCapabilities.android();
        expect(android.isWeb, isFalse);
        expect(android.supportsAppLock, isTrue);
        expect(android.supportsDailyReminder, isTrue);
        expect(android.supportsScreenSecurity, isTrue);
        expect(android.supportsSmsLauncher, isTrue);
        expect(android.supportsPhysicalKeyboardKeypad, isFalse);
        expect(android.supportsSecureDekCaching, isTrue);

        const ios = PlatformCapabilities.ios();
        expect(ios.isWeb, isFalse);
        expect(ios.supportsAppLock, isTrue);
        expect(ios.supportsDailyReminder, isTrue);
        expect(ios.supportsScreenSecurity, isFalse);
        expect(ios.supportsSmsLauncher, isTrue);
        expect(ios.supportsPhysicalKeyboardKeypad, isFalse);
        expect(ios.supportsSecureDekCaching, isTrue);

        const web = PlatformCapabilities.web();
        expect(web.isWeb, isTrue);
        expect(web.supportsAppLock, isFalse);
        expect(web.supportsDailyReminder, isFalse);
        expect(web.supportsScreenSecurity, isFalse);
        expect(web.supportsSmsLauncher, isFalse);
        expect(web.supportsPhysicalKeyboardKeypad, isTrue);
        expect(web.supportsSecureDekCaching, isFalse);
      },
    );

    test(
      'GoogleSignIn clientId helper uses iosClientId only on iOS and returns null on Android/Web',
      () {
        final iosId = DefaultFirebaseOptions.ios.iosClientId;
        expect(iosId, isNotNull);
        expect(iosId, isNotEmpty);

        expect(
          FirebaseAuthRepository.resolveGoogleClientId(
            isWeb: false,
            platform: TargetPlatform.iOS,
            iosClientId: iosId,
          ),
          iosId,
        );
        expect(
          FirebaseAuthRepository.resolveGoogleClientId(
            isWeb: false,
            platform: TargetPlatform.android,
            iosClientId: iosId,
          ),
          isNull,
        );
        expect(
          FirebaseAuthRepository.resolveGoogleClientId(
            isWeb: true,
            platform: TargetPlatform.iOS,
            iosClientId: iosId,
          ),
          isNull,
        );
        expect(
          FirebaseAuthRepository.resolveGoogleClientId(
            isWeb: false,
            platform: TargetPlatform.iOS,
            iosClientId: '',
          ),
          isNull,
        );
      },
    );

    test(
      'MethodChannelScreenSecurityGateway is a safe no-op on iOS and tolerates MissingPluginException',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        var channelInvocations = 0;
        const channel = MethodChannel('com.lal_khata/screen_security');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              channelInvocations++;
              throw MissingPluginException('No implementation on host');
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        final gateway = MethodChannelScreenSecurityGateway();

        // MissingPluginException on non-iOS host must not throw.
        await expectLater(gateway.setSecureFlag(true), completes);
        expect(channelInvocations, 1);

        // On iOS, gateway skips the channel completely.
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          await expectLater(gateway.setSecureFlag(true), completes);
          expect(channelInvocations, 1);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    for (final platform in ['android', 'ios', 'web']) {
      testWidgets(
        'UI capabilities & native gateways behave per matrix on $platform',
        (tester) async {
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final caps = switch (platform) {
            'android' => const PlatformCapabilities.android(),
            'ios' => const PlatformCapabilities.ios(),
            _ => const PlatformCapabilities.web(),
          };
          final authRepo = DemoAuthRepository(
            initialUser: DemoAuthRepository.defaultDemoUser,
          );
          final ledgerRepo = InMemoryLedgerRepository();
          final bakiRepo = InMemoryBakiRepository(ledgerRepository: ledgerRepo);
          final spyAuth = _SpyLocalAuth();
          final spyScreenSec = _SpyScreenSecurity();
          final spyReminder = _SpyReminderGateway();
          addTearDown(() {
            authRepo.dispose();
            ledgerRepo.dispose();
            bakiRepo.dispose();
          });

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                platformCapabilitiesProvider.overrideWithValue(caps),
                clockProvider.overrideWithValue(
                  () => DateTime(2026, 12, 21, 10),
                ),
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

          // Open Cover Settings sheet.
          await tester.tap(find.byKey(const ValueKey('cover_name_row')));
          await tester.pumpAndSettle();

          if (platform == 'web') {
            expect(find.byKey(const ValueKey('app_lock_switch')), findsNothing);
            expect(find.byKey(const ValueKey('reminder_switch')), findsNothing);
            expect(spyAuth.supportCalls, 0);
            expect(spyScreenSec.calls, isEmpty);
          } else {
            expect(
              find.byKey(const ValueKey('app_lock_switch')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('reminder_switch')),
              findsOneWidget,
            );
            expect(spyAuth.supportCalls, greaterThanOrEqualTo(1));

            // Toggle App Lock ON: Android sets FLAG_SECURE; iOS skips screen_security.
            await tester.tap(find.byKey(const ValueKey('app_lock_switch')));
            await tester.pumpAndSettle();
            expect(spyAuth.authCalls, 1);
            if (platform == 'android') {
              expect(spyScreenSec.calls, contains(true));
            } else {
              expect(spyScreenSec.calls, isEmpty);
            }
          }

          // Backup download & restore rows are present on all platforms.
          expect(
            find.byKey(const ValueKey('settings_backup_download_row')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('settings_backup_restore_row')),
            findsOneWidget,
          );

          // Close settings sheet.
          Navigator.of(
            tester.element(find.byKey(const ValueKey('lang_bn_btn'))),
          ).pop();
          await tester.pumpAndSettle();

          // Check Baki SMS button visibility & polite reminder availability.
          await tester.tap(find.text('আজকের পাতা খুলুন'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('বাকি'));
          await tester.pumpAndSettle();

          if (platform == 'web') {
            expect(find.text('তাগাদা পাঠান'), findsNothing);
          } else {
            expect(find.text('তাগাদা পাঠান'), findsOneWidget);
          }
          expect(find.text('মনে করিয়ে দিন'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('4. Web Regression (Midnight Rollover & Browser Back Routing)', () {
    testWidgets(
      'Web tab open across midnight advances Today page via both midnight timer and visibility resume',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        var currentNow = DateTime(2026, 12, 21, 23, 59, 55);
        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              platformCapabilitiesProvider.overrideWithValue(
                const PlatformCapabilities.web(),
              ),
              clockProvider.overrideWithValue(() => currentNow),
              authRepositoryProvider.overrideWithValue(authRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Open Today's page (21 Dec) and leave the tab visible across midnight.
        await tester.tap(find.text('আজকের পাতা খুলুন'));
        await tester.pumpAndSettle();
        expect(find.text('আজকের পাতা'), findsOneWidget);
        expect(find.text('পাতা ২১'), findsOneWidget);

        // (a) Automatic midnight timer fires with NO lifecycle change -> moves to 22 Dec!
        currentNow = DateTime(2026, 12, 22, 0, 0, 5);
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
        expect(find.text('আজকের পাতা'), findsOneWidget);
        expect(find.text('পাতা ২২'), findsOneWidget);
        expect(find.text('১৮,৪৫০'), findsAtLeastNWidgets(2));

        // (b) Browser tab hidden (resumed -> inactive -> hidden) across midnight
        // and made visible again (hidden -> inactive -> resumed) -> moves to 23 Dec!
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        currentNow = DateTime(2026, 12, 23, 9, 15);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(find.text('আজকের পাতা'), findsOneWidget);
        expect(find.text('পাতা ২৩'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Web Back from /baki goes to Today page, Back again leaves to /cover, and is never trapped by PopScope',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        addTearDown(authRepo.dispose);

        final container = ProviderContainer(
          overrides: [
            platformCapabilitiesProvider.overrideWithValue(
              const PlatformCapabilities.web(),
            ),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
            authRepositoryProvider.overrideWithValue(authRepo),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        final router = container.read(appRouterProvider);

        // Cover -> Today (/page/2026-12-21) -> Baki (/baki)
        await tester.tap(find.text('আজকের পাতা খুলুন'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('বাকি'));
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          '/baki',
        );

        // 1st Back from /baki -> Today's page (/page/2026-12-21)
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          '/page/2026-12-21',
        );
        expect(find.text('আজকের পাতা'), findsOneWidget);

        // 2nd Back from Today's page -> leaves shell to /cover
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          '/cover',
        );
        expect(find.text('আজকের পাতা খুলুন'), findsOneWidget);

        // On /cover, no blocking PopScope remains so a further Back is not trapped.
        expect(find.byType(PopScope), findsNothing);
        expect(router.canPop(), isFalse);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          '/cover',
        );

        // Also check /milan -> Back -> Today -> Back -> /cover.
        router.go('/milan');
        await tester.pumpAndSettle();
        expect(router.routerDelegate.currentConfiguration.uri.path, '/milan');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          '/page/2026-12-21',
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(router.routerDelegate.currentConfiguration.uri.path, '/cover');
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('5. Layout Parity Matrix (6 Viewports x 2 Text Scales, All Screens & Sheets)', () {
    /// Scrolls the deepest scrollable (if any) to its maximum extent when needed
    /// so bottom primary buttons are visible, then asserts the widget stays
    /// completely clear of top/bottom system bar insets.
    Future<void> expectPrimaryButtonClearOfSystemBars(
      WidgetTester tester,
      Finder finder, {
      required _ViewportConfig viewport,
      required String label,
    }) async {
      // Lazy ListViews (e.g., Milan, MonthSummary) may not have built the
      // bottom CTA yet until scrolled.
      if (finder.evaluate().isEmpty) {
        final scrollables = find.byType(Scrollable);
        if (scrollables.evaluate().isNotEmpty) {
          await tester.scrollUntilVisible(
            finder,
            200,
            scrollable: scrollables.last,
            maxScrolls: 15,
          );
          await tester.pumpAndSettle();
        }
      }
      expect(finder, findsAtLeastNWidgets(1), reason: '$label button missing');
      final target = finder.first;
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();

      // If still near the bottom edge inside a scrollable, scroll to the very
      // end so we test the actual reachable clearance above the bottom bar.
      final safeBottom = viewport.size.height - viewport.bottomPadding;
      final safeTop = viewport.topPadding;
      if (tester.getRect(target).bottom > safeBottom + 0.5) {
        final scrollables = find.byType(Scrollable);
        if (scrollables.evaluate().isNotEmpty) {
          final state = tester.state<ScrollableState>(scrollables.last);
          state.position.jumpTo(state.position.maxScrollExtent);
          await tester.pumpAndSettle();
        }
      }

      final rect = tester.getRect(target);
      expect(
        rect.top,
        greaterThanOrEqualTo(safeTop - 0.5),
        reason:
            '$label clipped under top system bar on ${viewport.name}: top=${rect.top}, safeTop=$safeTop',
      );
      expect(
        rect.bottom,
        lessThanOrEqualTo(safeBottom + 0.5),
        reason:
            '$label hidden under bottom system bar on ${viewport.name}: bottom=${rect.bottom}, safeBottom=$safeBottom',
      );
    }

    for (final viewport in _layoutViewports) {
      for (final scale in [1.0, 1.5]) {
        testWidgets(
          'Every screen & sheet renders cleanly with primary buttons clear of system bars (${viewport.name}, scale $scale)',
          (tester) async {
            tester.view.physicalSize = viewport.size;
            tester.view.devicePixelRatio = 1.0;
            tester.view.padding = FakeViewPadding(
              top: viewport.topPadding,
              bottom: viewport.bottomPadding,
            );
            tester.view.viewPadding = FakeViewPadding(
              top: viewport.topPadding,
              bottom: viewport.bottomPadding,
            );
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(() {
              tester.platformDispatcher.clearTextScaleFactorTestValue();
              tester.view.reset();
            });

            final authRepo = DemoAuthRepository(
              initialUser: DemoAuthRepository.defaultDemoUser,
            );
            final ledgerRepo = InMemoryLedgerRepository();
            final bakiRepo = InMemoryBakiRepository(
              ledgerRepository: ledgerRepo,
            );
            final milanRepo = InMemoryMilanRepository();
            final listRepo = InMemoryBazarListRepository(
              initialItems: [
                BazarListItem(
                  id: 'b1',
                  name: 'চাল',
                  estimatePaisa: 12000,
                  checked: true,
                  createdAt: DateTime(2026, 12, 21, 9),
                ),
              ],
            );
            final spyAuth = _SpyLocalAuth();
            final spyScreenSec = _SpyScreenSecurity();
            final spyReminder = _SpyReminderGateway();
            addTearDown(() {
              authRepo.dispose();
              ledgerRepo.dispose();
              bakiRepo.dispose();
              milanRepo.dispose();
              listRepo.dispose();
            });

            final overrides = <Override>[
              firebaseReadyProvider.overrideWithValue(false),
              platformCapabilitiesProvider.overrideWithValue(
                viewport.expectCenteredColumn
                    ? const PlatformCapabilities.web()
                    : const PlatformCapabilities.android(),
              ),
              clockProvider.overrideWithValue(
                () => DateTime(2026, 12, 21, 12),
              ),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
              bakiRepositoryProvider.overrideWithValue(bakiRepo),
              milanRepositoryProvider.overrideWithValue(milanRepo),
              bazarListRepositoryProvider.overrideWithValue(listRepo),
              localAuthGatewayProvider.overrideWithValue(spyAuth),
              screenSecurityGatewayProvider.overrideWithValue(spyScreenSec),
              dailyReminderGatewayProvider.overrideWithValue(spyReminder),
            ];

            Widget wrapStandalone(Widget screen) {
              return ProviderScope(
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
                  home: screen,
                ),
              );
            }

            // 1) Verify LalKhataApp centered desktop/tablet frame + Cover + bottom nav screens.
            await tester.pumpWidget(
              ProviderScope(
                key: UniqueKey(),
                overrides: overrides,
                child: const LalKhataApp(),
              ),
            );
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Cover overflow on ${viewport.name} s$scale',
            );
            if (viewport.expectCenteredColumn) {
              expect(
                tester
                    .getSize(find.byKey(const ValueKey('desktop_frame_column')))
                    .width,
                kWideFrameMaxWidth,
              );
            } else {
              expect(
                find.byKey(const ValueKey('desktop_frame_backdrop')),
                findsNothing,
              );
            }
            final coverOpenBtn = find.ancestor(
              of: find.text('আজকের পাতা খুলুন'),
              matching: find.byType(ElevatedButton),
            );
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              coverOpenBtn,
              viewport: viewport,
              label: 'Cover open today',
            );
            final coverFooter = find.byKey(const ValueKey('cover_credit_footer'));
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              coverFooter,
              viewport: viewport,
              label: 'Cover credit footer',
            );
            expect(
              tester.getRect(coverFooter).top,
              greaterThanOrEqualTo(tester.getRect(coverOpenBtn).bottom - 0.5),
              reason: 'Cover credit footer overlaps primary button on ${viewport.name} s$scale',
            );

            // 1b) Cover Settings sheet -> About sheet ("এই অ্যাপ সম্পর্কে")
            await tester.ensureVisible(find.byKey(const ValueKey('cover_name_row')));
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('cover_name_row')));
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Cover settings sheet overflow on ${viewport.name} s$scale',
            );
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              find.byKey(const ValueKey('settings_delete_account_row')),
              viewport: viewport,
              label: 'Settings delete row',
            );
            final aboutRow = find.byKey(const ValueKey('settings_about_row'));
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              aboutRow,
              viewport: viewport,
              label: 'Settings about row',
            );
            await tester.tap(aboutRow);
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'About sheet overflow on ${viewport.name} s$scale',
            );
            final aboutFooter = find.byKey(const ValueKey('about_credit_footer'));
            final aboutGithubBtn = find.byKey(const ValueKey('about_github_btn'));
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              aboutGithubBtn,
              viewport: viewport,
              label: 'About GitHub button',
            );
            expect(
              tester.getRect(aboutGithubBtn).top,
              greaterThanOrEqualTo(tester.getRect(aboutFooter).bottom - 0.5),
              reason: 'About GitHub button overlaps credit footer on ${viewport.name} s$scale',
            );
            Navigator.of(tester.element(aboutGithubBtn)).pop();
            await tester.pumpAndSettle();

            // 2) Today's page (inside real bottom-nav shell)
            await tester.ensureVisible(coverOpenBtn);
            await tester.pumpAndSettle();
            await tester.tap(coverOpenBtn);
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Today page overflow on ${viewport.name} s$scale',
            );
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              find.text('লিখুন'),
              viewport: viewport,
              label: 'Today write pill',
            );

            // 3) Date Jump & Search Sheet (opened via page badge)
            await tester.tap(find.byKey(const ValueKey('page_badge_btn')));
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'DateJump sheet overflow on ${viewport.name} s$scale',
            );
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              find.byKey(const ValueKey('date_jump_search_field')),
              viewport: viewport,
              label: 'DateJump search field',
            );
            Navigator.of(
              tester.element(
                find.byKey(const ValueKey('date_jump_search_field')),
              ),
            ).pop();
            await tester.pumpAndSettle();

            // 4) Baki screen + Add Person sheet + Settle sheet
            await tester.tap(find.text('বাকি'));
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Baki overflow on ${viewport.name} s$scale',
            );
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              find.text('টাকা পেলাম'),
              viewport: viewport,
              label: 'Baki settle button',
            );

            // 4b) Baki Add Person sheet
            await tester.tap(find.byIcon(Icons.add));
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Baki Add Person sheet overflow on ${viewport.name} s$scale',
            );
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              find.ancestor(
                of: find.text('সংরক্ষণ করুন'),
                matching: find.byType(ElevatedButton),
              ),
              viewport: viewport,
              label: 'Baki add person save',
            );
            Navigator.of(
              tester.element(find.text('সংরক্ষণ করুন')),
            ).pop();
            await tester.pumpAndSettle();

            // 4c) Baki Settle sheet
            await tester.tap(find.text('টাকা পেলাম'));
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Baki Settle sheet overflow on ${viewport.name} s$scale',
            );
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              find.byKey(const ValueKey('settle_confirm_btn')),
              viewport: viewport,
              label: 'Baki settle confirm',
            );
            Navigator.of(
              tester.element(
                find.byKey(const ValueKey('settle_confirm_btn')),
              ),
            ).pop();
            await tester.pumpAndSettle();

            // 5) Milan screen
            await tester.tap(find.text('মিলান'));
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Milan overflow on ${viewport.name} s$scale',
            );
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              find.ancestor(
                of: find.text('অজানা খরচ হিসেবে লিখুন'),
                matching: find.byType(ElevatedButton),
              ),
              viewport: viewport,
              label: 'Milan adjustment button',
            );

            // 6) Standalone full-screen routes & sheets with exact system bars:
            final standaloneCases = <({String name, Widget screen, Finder primaryBtn})>[
              (
                name: 'AuthScreen',
                screen: const AuthScreen(),
                primaryBtn: find.byKey(const ValueKey('auth_submit_btn')),
              ),
              (
                name: 'WelcomeScreen',
                screen: const WelcomeScreen(),
                primaryBtn: find.byKey(const ValueKey('welcome_submit_button')),
              ),
              (
                name: 'WriteEntryScreen',
                screen: const WriteEntryScreen(dateKey: '2026-12-21'),
                primaryBtn: find.byKey(const ValueKey('write_submit_btn')),
              ),
              (
                name: 'MonthSummaryScreen',
                screen: const MonthSummaryScreen(monthKey: '2026-12'),
                primaryBtn: find.byKey(
                  const ValueKey('month_open_first_page_btn'),
                ),
              ),
              (
                name: 'BazarListScreen',
                screen: const BazarListScreen(),
                primaryBtn: find.byKey(const ValueKey('bazar_finish_btn')),
              ),
              (
                name: 'AppLockScreen',
                screen: const AppLockScreen(),
                primaryBtn: find.byKey(const ValueKey('app_lock_unlock_btn')),
              ),
            ];

            for (final c in standaloneCases) {
              await tester.pumpWidget(wrapStandalone(c.screen));
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: '${c.name} overflow on ${viewport.name} s$scale',
              );
              await expectPrimaryButtonClearOfSystemBars(
                tester,
                c.primaryBtn,
                viewport: viewport,
                label: c.name,
              );
              if (c.name == 'AuthScreen') {
                final authFooter = find.byKey(
                  const ValueKey('auth_credit_footer'),
                );
                await expectPrimaryButtonClearOfSystemBars(
                  tester,
                  authFooter,
                  viewport: viewport,
                  label: 'Auth credit footer',
                );
                expect(
                  tester.getRect(authFooter).top,
                  greaterThanOrEqualTo(
                    tester.getRect(c.primaryBtn).bottom - 0.5,
                  ),
                  reason:
                      'Auth credit footer overlaps submit button on ${viewport.name} s$scale',
                );
              } else if (c.name == 'WelcomeScreen') {
                final welcomeFooter = find.byKey(
                  const ValueKey('welcome_credit_footer'),
                );
                await expectPrimaryButtonClearOfSystemBars(
                  tester,
                  welcomeFooter,
                  viewport: viewport,
                  label: 'Welcome credit footer',
                );
                expect(
                  tester.getRect(welcomeFooter).top,
                  greaterThanOrEqualTo(
                    tester.getRect(c.primaryBtn).bottom - 0.5,
                  ),
                  reason:
                      'Welcome credit footer overlaps submit button on ${viewport.name} s$scale',
                );
              }
            }

            // 7) Write SMS Paste sheet (opened from WriteEntryScreen)
            await tester.pumpWidget(
              wrapStandalone(const WriteEntryScreen(dateKey: '2026-12-21')),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('write_sms_paste_btn')));
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'SMS Paste sheet overflow on ${viewport.name} s$scale',
            );
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              find.byKey(const ValueKey('sms_paste_read_btn')),
              viewport: viewport,
              label: 'SMS paste read button',
            );

            // 8) Opening Balances Edit sheet & Bangla Amount Keypad sheet
            await tester.pumpWidget(
              wrapStandalone(
                Builder(
                  builder: (ctx) => Scaffold(
                    body: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ElevatedButton(
                            key: const ValueKey('open_opening_sheet_btn'),
                            onPressed: () => showOpeningBalancesEditSheet(
                              ctx,
                              currentProfile: DemoSeedData.profile,
                            ),
                            child: const Text('open'),
                          ),
                          ElevatedButton(
                            key: const ValueKey('open_keypad_sheet_btn'),
                            onPressed: () => showBanglaAmountKeypadSheet(
                              ctx,
                              title: 'হাতে নগদ',
                              initialPaisa: 25000,
                            ),
                            child: const Text('keypad'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            await tester.tap(
              find.byKey(const ValueKey('open_opening_sheet_btn')),
            );
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'OpeningBalances sheet overflow on ${viewport.name} s$scale',
            );
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              find.byKey(const ValueKey('opening_edit_save_btn')),
              viewport: viewport,
              label: 'Opening balances save',
            );
            Navigator.of(
              tester.element(
                find.byKey(const ValueKey('opening_edit_save_btn')),
              ),
            ).pop();
            await tester.pumpAndSettle();

            await tester.tap(
              find.byKey(const ValueKey('open_keypad_sheet_btn')),
            );
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'BanglaAmountKeypad sheet overflow on ${viewport.name} s$scale',
            );
            await expectPrimaryButtonClearOfSystemBars(
              tester,
              find.byKey(const ValueKey('opening_keypad_done')),
              viewport: viewport,
              label: 'Bangla keypad done',
            );
          },
        );
      }
    }
  });

  group('6. Data Parity (Concurrent Android + Web Writes, Locale & Timezone)', () {
    test(
      'Concurrent writes from two repository instances (Android + Web) keep monthSummaries == rebuild and Baki consistent',
      () async {
        final sharedFs = FakeFirebaseFirestore();
        const uid = 'cross-platform-user';

        // Client A = Android, Client B = Web, both connected to the same account.
        final androidLedger = FirestoreLedgerRepository(firestore: sharedFs);
        final androidBaki = FirestoreBakiRepository(firestore: sharedFs);
        final webLedger = FirestoreLedgerRepository(firestore: sharedFs);
        final webBaki = FirestoreBakiRepository(firestore: sharedFs);

        const profile = UserLedgerProfile(
          displayName: 'সিফাত',
          openingCashPaisa: 300000, // 3,000
          openingBkashPaisa: 400000, // 4,000
          openingCardPaisa: 0,
          openingDate: '2026-11-01',
        );
        androidLedger.saveProfile(uid, profile);

        // Interleave concurrent writes from Android & Web across 3 months (incl. year boundary).
        final a1 = androidLedger.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.joma,
            amountPaisa: 200000,
            description: 'নভেম্বর টিউশনি',
            category: null,
            source: PaymentSource.cash,
            date: '2026-11-15',
            monthKey: '2026-11',
            createdAt: DateTime(2026, 11, 15, 10),
          ),
        );
        final w1 = webLedger.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.khoroch,
            amountPaisa: 45000,
            description: 'নভেম্বর বাজার',
            category: EntryCategory.bazar,
            source: PaymentSource.cash,
            date: '2026-11-20',
            monthKey: '2026-11',
            createdAt: DateTime(2026, 11, 20, 14),
          ),
        );
        final a2 = androidLedger.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.khoroch,
            amountPaisa: 30000,
            description: 'ডিসেম্বর খাবার',
            category: EntryCategory.food,
            source: PaymentSource.bkash,
            date: '2026-12-21',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 21, 13),
          ),
        );
        final w2 = webLedger.addEntry(
          uid,
          LedgerEntry(
            id: '',
            type: EntryType.joma,
            amountPaisa: 150000,
            description: 'নতুন বছরের উপহার',
            category: null,
            source: PaymentSource.cash,
            date: '2027-01-01',
            monthKey: '2027-01',
            createdAt: DateTime(2027, 1, 1, 9),
          ),
        );

        // Android creates a Baki person; Web records a linked cash settlement;
        // Android edits that settlement; Web edits an earlier entry across a month boundary;
        // Android deletes an entry.
        androidBaki.addPersonWithTxn(
          uid: uid,
          name: 'তানভীর',
          phone: '01711111111',
          note: 'ধার',
          amountPaisa: 100000, // 1,000 pabo
          direction: BakiDirection.pabo,
          dateKey: '2026-12-10',
          now: DateTime(2026, 12, 10, 11),
        );
        await Future<void>.delayed(Duration.zero);

        final person = (await webBaki.watchPeople(uid).first).single;
        webBaki.addTxnToPerson(
          uid: uid,
          person: person,
          amountPaisa: 40000, // 400 received -> balance 600
          deltaPaisa: -40000,
          kind: BakiTxnKind.received,
          description: 'টাকা পেয়েছি',
          dateKey: '2026-12-21',
          now: DateTime(2026, 12, 21, 16),
          linkedLedgerEntry: LedgerEntry(
            id: '',
            type: EntryType.joma,
            amountPaisa: 40000,
            description: 'বাকি ফেরত · তানভীর',
            category: null,
            source: PaymentSource.cash,
            date: '2026-12-21',
            monthKey: '2026-12',
            createdAt: DateTime(2026, 12, 21, 16),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        final txnsBeforeEdit = await androidBaki
            .watchPersonTxns(uid, person.id)
            .first;
        final settleTxn = txnsBeforeEdit.firstWhere(
          (t) => t.kind == BakiTxnKind.received,
        );
        expect(settleTxn.ledgerEntryId, isNotNull);

        // Concurrent edits: Android edits linked Baki txn 400 -> 550 while Web
        // moves entry a2 from 2026-12-21 to 2027-01-02 and changes amount 300 -> 350,
        // and Android deletes entry w1.
        androidBaki.updateTxn(
          uid: uid,
          person: (await androidBaki.watchPeople(uid).first).single,
          previous: settleTxn,
          newAmountPaisa: 55000,
          newDescription: 'আংশিক পরিশোধ',
        );
        webLedger.updateEntry(
          uid,
          previous: a2,
          next: a2.copyWith(
            amountPaisa: 35000,
            date: '2027-01-02',
            monthKey: '2027-01',
          ),
        );
        androidLedger.deleteEntry(uid, w1);
        await Future<void>.delayed(Duration.zero);

        // Verify monthSummaries from BOTH clients equal a from-scratch rebuild!
        final rawEntriesSnap = await sharedFs
            .collection('users')
            .doc(uid)
            .collection('entries')
            .get();
        final allEntries = rawEntriesSnap.docs
            .map(LedgerEntry.fromFirestore)
            .toList();
        final rebuilt = LedgerCalculator.rebuildMonthSummaries(allEntries);

        final androidSummaries = (await androidLedger
                .watchMonthSummaries(uid)
                .first)
            .where((s) => s.entryCount != 0)
            .toList();
        final webSummaries = (await webLedger.watchMonthSummaries(uid).first)
            .where((s) => s.entryCount != 0)
            .toList();

        expect(androidSummaries, rebuilt);
        expect(webSummaries, rebuilt);

        // Verify Android and Web compute identical closing balance & book cash on 2027-01-02.
        final androidJanEntries = await androidLedger
            .watchMonthEntries(uid, '2027-01')
            .first;
        final webJanEntries = await webLedger
            .watchMonthEntries(uid, '2027-01')
            .first;
        final androidSnap = LedgerCalculator.computeDaySnapshot(
          dateKey: '2027-01-02',
          profile: profile,
          allMonthSummaries: androidSummaries,
          currentMonthEntries: androidJanEntries,
        );
        final webSnap = LedgerCalculator.computeDaySnapshot(
          dateKey: '2027-01-02',
          profile: profile,
          allMonthSummaries: webSummaries,
          currentMonthEntries: webJanEntries,
        );
        expect(androidSnap.carryForwardPaisa, webSnap.carryForwardPaisa);
        expect(androidSnap.closingCarryPaisa, webSnap.closingCarryPaisa);

        // Exact math sanity check:
        // Opening 7,000 + a1(2,000) + linkedBaki(550) + w2(1,500) - a2_edited(350) = 10,700
        expect(a1.amountPaisa, 200000);
        expect(w2.amountPaisa, 150000);
        expect(androidSnap.closingCarryPaisa, 1070000);

        // Book cash: opening 3,000 + a1(2,000) + linkedBaki(550) + w2(1,500) = 7,050
        final androidCash = LedgerCalculator.computeBookCashPaisa(
          upToDateKey: '2027-01-02',
          profile: profile,
          allMonthSummaries: androidSummaries,
          currentMonthEntries: androidJanEntries,
        );
        final webCash = LedgerCalculator.computeBookCashPaisa(
          upToDateKey: '2027-01-02',
          profile: profile,
          allMonthSummaries: webSummaries,
          currentMonthEntries: webJanEntries,
        );
        expect(androidCash, 705000);
        expect(webCash, 705000);

        // Verify Baki person balance matches recompute from txns on both clients (1000 - 550 = 450).
        final finalPerson = (await webBaki.watchPeople(uid).first).single;
        final finalTxns = await webBaki
            .watchPersonTxns(uid, finalPerson.id)
            .first;
        expect(finalPerson.netBalancePaisa, 45000);
        expect(
          finalPerson.netBalancePaisa,
          BakiCalculator.summarizePerson(finalTxns).netBalancePaisa,
        );
      },
    );

    test(
      'Money formatting, Bangla digits, and DateKey output are invariant across Intl.defaultLocale and UTC vs Asia/Dhaka instants',
      () {
        final previousLocale = Intl.defaultLocale;
        addTearDown(() => Intl.defaultLocale = previousLocale);

        Map<String, String> sampleUnder(String locale) {
          Intl.defaultLocale = locale;
          return {
            'whole': BanglaFormatters.formatPaisa(123456700, withSymbol: true),
            'frac': BanglaFormatters.formatPaisa(25050, withSymbol: true),
            'neg': BanglaFormatters.formatPaisa(-1845000, withSymbol: true),
            'zero': BanglaFormatters.formatPaisa(0, withSymbol: true),
            'raw': BanglaFormatters.formatRawAmountInput('99999999.99'),
            'parsed': '${BanglaFormatters.parseTakaToPaisa('১২,৩৪৫.৫০')}',
            'weekday': BanglaFormatters.formatWeekdayDayMonth('2026-12-21'),
            'monthYear': BanglaFormatters.formatMonthYear('2026-12'),
            'shortMonth': BanglaFormatters.formatShortMonth('2027-01'),
            'time': BanglaFormatters.formatTimeOfDay(21, 0),
          };
        }

        final baseline = sampleUnder('bn_BD');
        expect(baseline['whole'], '৳ ১২,৩৪,৫৬৭');
        expect(baseline['frac'], '৳ ২৫০.৫০');
        expect(baseline['neg'], '-৳ ১৮,৪৫০');
        expect(baseline['weekday'], 'সোমবার, ২১ ডিসেম্বর');
        expect(baseline['monthYear'], 'ডিসেম্বর ২০২৬');
        expect(baseline['time'], '৯:০০ রাত');

        for (final loc in ['en_US', 'de_DE', 'ar_SA', 'ja_JP']) {
          expect(
            sampleUnder(loc),
            baseline,
            reason: 'Formatter output drifted under Intl.defaultLocale=$loc',
          );
        }

        // Asia/Dhaka (UTC+6) vs UTC: DateKey reads calendar components directly
        // without toUtc() conversion, so local 00:30 and 23:45 in Dhaka produce
        // the exact same YYYY-MM-DD as UTC instants on the same calendar date.
        const dhakaOffset = Duration(hours: 6);
        final testDates = [
          (2026, 12, 24, 0, 30, '2026-12-24'),
          (2026, 12, 24, 23, 45, '2026-12-24'),
          (2026, 12, 31, 23, 59, '2026-12-31'),
          (2027, 1, 1, 0, 1, '2027-01-01'),
          (2028, 2, 29, 0, 15, '2028-02-29'),
        ];

        for (final (y, m, d, h, min, expectedKey) in testDates) {
          final localWall = DateTime(y, m, d, h, min);
          final utcSameWall = DateTime.utc(y, m, d, h, min);
          // Simulated Dhaka wall-clock built from UTC epoch + 6h offset:
          final dhakaEpochUtc = DateTime.utc(y, m, d, h, min)
              .subtract(dhakaOffset);
          final dhakaWall = dhakaEpochUtc.add(dhakaOffset);

          expect(DateKey.fromDateTime(localWall), expectedKey);
          expect(DateKey.fromDateTime(utcSameWall), expectedKey);
          expect(DateKey.fromDateTime(dhakaWall), expectedKey);
          expect(
            DateKey.monthFromDateTime(localWall),
            DateKey.monthFromDateTime(utcSameWall),
          );
          expect(
            DateKey.monthFromDateTime(dhakaWall),
            expectedKey.substring(0, 7),
          );
        }

        // daysBetween uses UTC midnight internally so DST / timezone offsets never skew it.
        expect(DateKey.daysBetween('2026-12-31', '2027-01-01'), 1);
        expect(DateKey.daysBetween('2028-02-28', '2028-03-01'), 2);
      },
    );
  });
}
