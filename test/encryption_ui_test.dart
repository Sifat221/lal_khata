import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/core/config/platform_capabilities.dart';
import 'package:lal_khata/core/crypto/khata_crypto.dart';
import 'package:lal_khata/core/crypto/recovery_code.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/encryption/data/dek_storage.dart';
import 'package:lal_khata/features/encryption/data/e2ee_envelope_repository.dart';
import 'package:lal_khata/features/encryption/presentation/encryption_providers.dart';
import 'package:lal_khata/features/encryption/presentation/encryption_screens.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_providers.dart';
import 'package:lal_khata/features/security/app_lock.dart';
import 'package:lal_khata/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SpyScreenSecurity implements ScreenSecurityGateway {
  final List<bool> calls = [];

  @override
  Future<void> setSecureFlag(bool enabled) async => calls.add(enabled);
}

class _AlwaysSupportedLocalAuth implements LocalAuthGateway {
  @override
  Future<bool> isDeviceSupported() async => true;

  @override
  Future<bool> authenticate({required String localizedReason}) async => true;
}

typedef _Vp = ({String name, Size size, double top, double bottom});

const List<_Vp> _matrixViewports = [
  (name: '360x640 compact', size: Size(360, 640), top: 0, bottom: 0),
  (name: '411x891 standard', size: Size(411, 891), top: 0, bottom: 0),
  (name: '390x844 notched iPhone', size: Size(390, 844), top: 59, bottom: 34),
  (name: '411x891 Android gesture', size: Size(411, 891), top: 24, bottom: 24),
  (name: '800x1280 tablet', size: Size(800, 1280), top: 24, bottom: 20),
  (name: '1280x800 desktop', size: Size(1280, 800), top: 0, bottom: 0),
];

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  KhataCryptoService fastCrypto() =>
      KhataCryptoService(defaultIterations: 1000, minIterations: 1000);

  group('Step 2 — Key Management, Recovery FLAG_SECURE, Unlock, Change & Reset', () {
    testWidgets(
      'Setup -> Recovery Code (with FLAG_SECURE & 2-group confirm) -> Unlocked -> Cached restart -> Change passphrase',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        final ledgerRepo = InMemoryLedgerRepository();
        final dekStorage = InMemoryDekStorage();
        final envRepo = InMemoryE2eeEnvelopeRepository();
        final spyScreenSec = _SpyScreenSecurity();
        addTearDown(() {
          authRepo.dispose();
          ledgerRepo.dispose();
        });

        final overrides = <Override>[
          e2eeEnabledProvider.overrideWithValue(true),
          platformCapabilitiesProvider.overrideWithValue(
            const PlatformCapabilities.android(),
          ),
          khataCryptoServiceProvider.overrideWithValue(fastCrypto()),
          dekStorageProvider.overrideWithValue(dekStorage),
          e2eeEnvelopeRepositoryProvider.overrideWithValue(envRepo),
          screenSecurityGatewayProvider.overrideWithValue(spyScreenSec),
          localAuthGatewayProvider.overrideWithValue(_AlwaysSupportedLocalAuth()),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
          authRepositoryProvider.overrideWithValue(authRepo),
          ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
        ];

        await tester.pumpWidget(
          ProviderScope(overrides: overrides, child: const LalKhataApp()),
        );
        await tester.pumpAndSettle();

        // 1) First-time user lands on PassphraseSetupScreen with warning banner.
        expect(find.byKey(const ValueKey('e2ee_setup_screen')), findsOneWidget);
        expect(find.textContaining('দুটোই হারিয়ে ফেললে'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('e2ee_setup_remember_switch')),
          findsOneWidget,
        );

        // Rejects short/all-digit/common passphrases.
        await tester.enterText(
          find.byKey(const ValueKey('e2ee_setup_pass_field')),
          '123456789012',
        );
        await tester.enterText(
          find.byKey(const ValueKey('e2ee_setup_confirm_field')),
          '123456789012',
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('e2ee_setup_continue_btn')),
        );
        await tester.tap(find.byKey(const ValueKey('e2ee_setup_continue_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('e2ee_setup_error')), findsOneWidget);

        // Use random passphrase suggestion -> proceeds to RecoveryCodeScreen.
        await tester.ensureVisible(
          find.byKey(const ValueKey('e2ee_suggest_pass_btn')),
        );
        await tester.tap(find.byKey(const ValueKey('e2ee_suggest_pass_btn')));
        await tester.pumpAndSettle();
        final suggestedPass = tester
            .widget<TextField>(
              find.byKey(const ValueKey('e2ee_setup_pass_field')),
            )
            .controller!
            .text;
        expect(suggestedPass.length, greaterThanOrEqualTo(12));

        await tester.ensureVisible(
          find.byKey(const ValueKey('e2ee_setup_continue_btn')),
        );
        await tester.tap(find.byKey(const ValueKey('e2ee_setup_continue_btn')));
        await tester.pumpAndSettle();

        // 2) On RecoveryCodeScreen: FLAG_SECURE enabled (Change D)!
        expect(
          find.byKey(const ValueKey('e2ee_recovery_screen')),
          findsOneWidget,
        );
        expect(spyScreenSec.calls.last, isTrue);

        final recText = tester
            .widget<SelectableText>(
              find.byKey(const ValueKey('e2ee_recovery_code_text')),
            )
            .data!;
        final groups = RecoveryCode.splitGroups(recText);
        expect(groups.length, 6);

        // Parse the two asked group numbers from the TextField labels (Bangla digits).
        final g1Label = tester
            .widget<TextField>(find.byKey(const ValueKey('e2ee_recovery_g1_field')))
            .decoration!
            .labelText!;
        final g2Label = tester
            .widget<TextField>(find.byKey(const ValueKey('e2ee_recovery_g2_field')))
            .decoration!
            .labelText!;
        int parseGroupIdx(String label) {
          final ascii = label
              .replaceAll('০', '0')
              .replaceAll('১', '1')
              .replaceAll('২', '2')
              .replaceAll('৩', '3')
              .replaceAll('৪', '4')
              .replaceAll('৫', '5')
              .replaceAll('৬', '6')
              .replaceAll('৭', '7')
              .replaceAll('৮', '8')
              .replaceAll('৯', '9');
          final m = RegExp(r'\d+').firstMatch(ascii)!;
          return int.parse(m.group(0)!) - 1;
        }

        await tester.enterText(
          find.byKey(const ValueKey('e2ee_recovery_g1_field')),
          groups[parseGroupIdx(g1Label)],
        );
        await tester.enterText(
          find.byKey(const ValueKey('e2ee_recovery_g2_field')),
          groups[parseGroupIdx(g2Label)],
        );
        final checkbox = find.byKey(
          const ValueKey('e2ee_recovery_saved_checkbox'),
        );
        await tester.ensureVisible(checkbox);
        await tester.tap(checkbox);
        await tester.pumpAndSettle();

        final finishBtn = find.byKey(
          const ValueKey('e2ee_recovery_finish_btn'),
        );
        await tester.ensureVisible(finishBtn);
        await tester.tap(finishBtn);
        await tester.pumpAndSettle();

        // 3) Unlocked directly onto Cover; FLAG_SECURE cleared since App Lock is OFF; DEK cached on mobile!
        expect(find.text('আজকের পাতা খুলুন'), findsOneWidget);
        expect(spyScreenSec.calls.last, isFalse);
        expect(dekStorage.hasStoredDek('demo-rafi'), isTrue);

        // 4) Open Cover Settings: toggle "এই ডিভাইসে মনে রাখুন" OFF -> wipes cached DEK; open Change Passphrase!
        await tester.tap(find.byKey(const ValueKey('cover_name_row')));
        await tester.pumpAndSettle();
        final rememberSwitch = find.byKey(
          const ValueKey('settings_e2ee_remember_switch'),
        );
        await tester.ensureVisible(rememberSwitch);
        await tester.tap(rememberSwitch);
        await tester.pumpAndSettle();
        expect(dekStorage.hasStoredDek('demo-rafi'), isFalse);

        final changeRow = find.byKey(
          const ValueKey('settings_change_passphrase_row'),
        );
        await tester.ensureVisible(changeRow);
        await tester.tap(changeRow);
        await tester.pumpAndSettle();

        const nextPass = 'লাল-কলম-সকাল-নদী-খাতা';
        await tester.enterText(
          find.byKey(const ValueKey('e2ee_change_current_field')),
          suggestedPass,
        );
        await tester.enterText(
          find.byKey(const ValueKey('e2ee_change_new_field')),
          nextPass,
        );
        await tester.enterText(
          find.byKey(const ValueKey('e2ee_change_confirm_field')),
          nextPass,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('e2ee_change_save_btn')),
        );
        await tester.tap(find.byKey(const ValueKey('e2ee_change_save_btn')));
        await tester.pumpAndSettle();
        expect(find.text('পাসফ্রেজ বদলানো হয়েছে'), findsOneWidget);

        // 5) Restart on a new device / with remember OFF -> lands on VaultUnlockScreen;
        // old passphrase fails, new passphrase unlocks!
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: overrides,
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('e2ee_unlock_screen')), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('e2ee_unlock_pass_field')),
          suggestedPass,
        );
        await tester.tap(find.byKey(const ValueKey('e2ee_unlock_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('e2ee_unlock_error')), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('e2ee_unlock_pass_field')),
          nextPass,
        );
        await tester.tap(find.byKey(const ValueKey('e2ee_unlock_btn')));
        await tester.pumpAndSettle();
        expect(find.text('আজকের পাতা খুলুন'), findsOneWidget);
      },
    );

    testWidgets(
      'Web hides remember-on-device toggle; Recovery Unlock re-wraps DEK; Double-confirm Reset wipes data',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final crypto = fastCrypto();
        final dek = crypto.generateDek();
        final recovery = RecoveryCode.generate();
        final env = await crypto.createKeyEnvelope(
          uid: 'demo-rafi',
          dek: dek,
          passphrase: 'initial-passphrase-one',
          recoveryCode: recovery,
        );

        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        final ledgerRepo = InMemoryLedgerRepository();
        final envRepo = InMemoryE2eeEnvelopeRepository()
          ..seedMetadata('demo-rafi', E2eeUserMetadata(envelope: env));
        final dekStorage = InMemoryDekStorage();
        addTearDown(() {
          authRepo.dispose();
          ledgerRepo.dispose();
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              e2eeEnabledProvider.overrideWithValue(true),
              platformCapabilitiesProvider.overrideWithValue(
                const PlatformCapabilities.web(),
              ),
              khataCryptoServiceProvider.overrideWithValue(crypto),
              dekStorageProvider.overrideWithValue(dekStorage),
              e2eeEnvelopeRepositoryProvider.overrideWithValue(envRepo),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Web hides remember-on-device toggle on Unlock screen!
        expect(find.byKey(const ValueKey('e2ee_unlock_screen')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('e2ee_unlock_remember_switch')),
          findsNothing,
        );

        // Navigate to Recovery Unlock -> unlock with recovery code & set new passphrase!
        await tester.tap(
          find.byKey(const ValueKey('e2ee_unlock_use_recovery_btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('e2ee_recovery_unlock_screen')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const ValueKey('e2ee_rec_unlock_code_field')),
          recovery,
        );
        await tester.enterText(
          find.byKey(const ValueKey('e2ee_rec_unlock_pass_field')),
          'recovered-passphrase-two',
        );
        await tester.enterText(
          find.byKey(const ValueKey('e2ee_rec_unlock_confirm_field')),
          'recovered-passphrase-two',
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('e2ee_rec_unlock_submit_btn')),
        );
        await tester.tap(
          find.byKey(const ValueKey('e2ee_rec_unlock_submit_btn')),
        );
        await tester.pumpAndSettle();
        expect(find.text('আজকের পাতা খুলুন'), findsOneWidget);
        expect(dekStorage.hasStoredDek('demo-rafi'), isFalse); // Never cached on Web!

        // Now test double-confirmed Reset from a fresh locked session:
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              e2eeEnabledProvider.overrideWithValue(true),
              platformCapabilitiesProvider.overrideWithValue(
                const PlatformCapabilities.web(),
              ),
              khataCryptoServiceProvider.overrideWithValue(crypto),
              dekStorageProvider.overrideWithValue(dekStorage),
              e2eeEnvelopeRepositoryProvider.overrideWithValue(envRepo),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('e2ee_unlock_reset_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('e2ee_reset_step1_btn')));
        await tester.pumpAndSettle();

        // Step 2 confirm button is disabled until exact keyword "মুছে ফেলুন" is entered.
        expect(
          tester
              .widget<ElevatedButton>(
                find.byKey(const ValueKey('e2ee_reset_step2_btn')),
              )
              .onPressed,
          isNull,
        );
        await tester.enterText(
          find.byKey(const ValueKey('e2ee_reset_keyword_field')),
          'মুছে ফেলুন',
        );
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('e2ee_reset_step2_btn')));
        await tester.pumpAndSettle();

        expect(envRepo.wipeCalls, 1);
        expect(find.byKey(const ValueKey('e2ee_setup_screen')), findsOneWidget);
      },
    );

    testWidgets(
      'Change D: RecoveryCodeScreen keeps FLAG_SECURE ON when leaving if App Lock is enabled',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        SharedPreferences.setMockInitialValues({kAppLockEnabledPrefsKey: true});
        final spySec = _SpyScreenSecurity();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              platformCapabilitiesProvider.overrideWithValue(
                const PlatformCapabilities.android(),
              ),
              localAuthGatewayProvider.overrideWithValue(
                _AlwaysSupportedLocalAuth(),
              ),
              screenSecurityGatewayProvider.overrideWithValue(spySec),
            ],
            child: MaterialApp(
              locale: const Locale('bn'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: RecoveryCodeScreen(
                recoveryCode: RecoveryCode.generate(),
                onBack: () {},
                onConfirmed: () async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(spySec.calls, contains(true));
        spySec.calls.clear();

        // Dispose RecoveryCodeScreen while App Lock is enabled -> must NOT clear FLAG_SECURE!
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        expect(spySec.calls, isNot(contains(false)));
      },
    );
  });

  group('Step 2 — Layout Matrix (6 Viewports x 2 Text Scales for All Encryption Screens)', () {
    for (final vp in _matrixViewports) {
      for (final scale in [1.0, 1.5]) {
        testWidgets(
          'All encryption screens & ChangePassphraseSheet render cleanly (${vp.name}, scale $scale)',
          (tester) async {
            tester.view.physicalSize = vp.size;
            tester.view.devicePixelRatio = 1.0;
            tester.view.padding = FakeViewPadding(
              top: vp.top,
              bottom: vp.bottom,
            );
            tester.view.viewPadding = FakeViewPadding(
              top: vp.top,
              bottom: vp.bottom,
            );
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(() {
              tester.platformDispatcher.clearTextScaleFactorTestValue();
              tester.view.reset();
            });

            final spySec = _SpyScreenSecurity();
            final overrides = <Override>[
              platformCapabilitiesProvider.overrideWithValue(
                const PlatformCapabilities.android(),
              ),
              screenSecurityGatewayProvider.overrideWithValue(spySec),
              localAuthGatewayProvider.overrideWithValue(
                _AlwaysSupportedLocalAuth(),
              ),
            ];

            Widget wrap(Widget child) => ProviderScope(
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
            );

            final screens = <({String name, Widget widget, Key ctaKey})>[
              (
                name: 'PassphraseSetup',
                widget: const PassphraseSetupScreen(),
                ctaKey: const ValueKey('e2ee_setup_continue_btn'),
              ),
              (
                name: 'RecoveryCode',
                widget: RecoveryCodeScreen(
                  recoveryCode: RecoveryCode.generate(),
                  onBack: () {},
                  onConfirmed: () async {},
                ),
                ctaKey: const ValueKey('e2ee_recovery_finish_btn'),
              ),
              (
                name: 'VaultUnlock',
                widget: VaultUnlockScreen(onUseRecoveryCode: () {}),
                ctaKey: const ValueKey('e2ee_unlock_btn'),
              ),
              (
                name: 'RecoveryUnlock',
                widget: RecoveryUnlockScreen(onBack: () {}),
                ctaKey: const ValueKey('e2ee_rec_unlock_submit_btn'),
              ),
              (
                name: 'ChangePassphraseSheet',
                widget: const Scaffold(body: ChangePassphraseSheet()),
                ctaKey: const ValueKey('e2ee_change_save_btn'),
              ),
            ];

            final safeBottom = vp.size.height - vp.bottom;
            for (final s in screens) {
              await tester.pumpWidget(wrap(s.widget));
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: '${s.name} overflow on ${vp.name} s$scale',
              );
              final btn = find.byKey(s.ctaKey);
              await tester.ensureVisible(btn);
              await tester.pumpAndSettle();
              final scrollables = find.byType(Scrollable);
              if (scrollables.evaluate().isNotEmpty &&
                  tester.getRect(btn).bottom > safeBottom + 0.5) {
                final st = tester.state<ScrollableState>(scrollables.last);
                st.position.jumpTo(st.position.maxScrollExtent);
                await tester.pumpAndSettle();
              }
              expect(
                tester.getRect(btn).bottom,
                lessThanOrEqualTo(safeBottom + 0.5),
                reason: '${s.name} CTA hidden under bottom bar on ${vp.name}',
              );
            }
          },
        );
      }
    }
  });
}
