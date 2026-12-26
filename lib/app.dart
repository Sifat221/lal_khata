import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/routing/app_router.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_messenger.dart';
import 'core/widgets/khata_splash_screen.dart';
import 'features/auth/presentation/auth_providers.dart';
import 'features/encryption/presentation/encryption_providers.dart';
import 'features/encryption/presentation/encryption_screens.dart';
import 'features/security/app_lock.dart';
import 'features/security/app_lock_screen.dart';
import 'l10n/app_localizations.dart';

/// Viewport width above which the ledger centres in a phone-width column
/// surrounded by a dark maroon backdrop (desktop & wide tablet web).
const double kWideViewportBreakpoint = 520;
const double kWideFrameMaxWidth = 480;

/// Enables mouse & trackpad drag scrolling and horizontal swipes on web/desktop.
class _KhataScrollBehavior extends MaterialScrollBehavior {
  const _KhataScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.unknown,
  };
}

class LalKhataApp extends ConsumerStatefulWidget {
  const LalKhataApp({super.key, this.locale});

  /// Optional explicit locale override (used in tests); when null, listens to
  /// [appLocaleProvider] (`bn` default, switchable from Cover settings).
  final Locale? locale;

  @override
  ConsumerState<LalKhataApp> createState() => _LalKhataAppState();
}

class _LalKhataAppState extends ConsumerState<LalKhataApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref.read(authControllerProvider.notifier).verifySessionIfSignedIn(),
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      ref.read(appLockProvider.notifier).onBackgrounded();
    } else if (state == AppLifecycleState.resumed) {
      ref.read(todayDateKeyProvider.notifier).refresh();
      ref.read(appLockProvider.notifier).onResumed();
      unawaited(
        ref.read(authControllerProvider.notifier).verifySessionIfSignedIn(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final gate = ref.watch(routerGateProvider);
    final activeLocale = widget.locale ?? ref.watch(appLocaleProvider);
    final isLocked = ref.watch(appLockProvider.select((s) => s.locked));
    final vaultState = ref.watch(encryptionVaultProvider);
    final needsVaultGate =
        ref.watch(e2eeEnabledProvider) &&
        (!vaultState.isUnlocked || vaultState.requiresMigration);

    return MaterialApp.router(
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _KhataScrollBehavior(),
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.build(),
      locale: activeLocale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      routerConfig: router,
      builder: (context, child) {
        final content = child ?? const SizedBox.shrink();
        final guarded = ListenableBuilder(
          listenable: gate,
          builder: (context, _) {
            final waitingForAuth = !gate.authResolved;
            final showVaultGate =
                !waitingForAuth && gate.user != null && needsVaultGate;
            final showSplash =
                waitingForAuth || (!showVaultGate && !gate.isStartupReady);
            if (!showSplash && !isLocked && !showVaultGate) {
              return content;
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                content,
                if (showSplash)
                  const Positioned.fill(child: KhataSplashScreen())
                else if (showVaultGate)
                  Positioned.fill(
                    child: Navigator(
                      pages: const [
                        MaterialPage<void>(child: EncryptionVaultGate()),
                      ],
                      onDidRemovePage: (_) {},
                    ),
                  )
                else if (isLocked)
                  const Positioned.fill(child: AppLockScreen()),
              ],
            );
          },
        );

        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth <= kWideViewportBreakpoint) {
              return guarded;
            }
            return ColoredBox(
              key: const ValueKey('desktop_frame_backdrop'),
              color: AppColors.maroonDark,
              child: Center(
                child: Container(
                  key: const ValueKey('desktop_frame_column'),
                  width: kWideFrameMaxWidth,
                  height: constraints.maxHeight,
                  decoration: BoxDecoration(
                    boxShadow: const [
                      BoxShadow(
                        color: AppColors.cardShadow,
                        blurRadius: 24,
                        spreadRadius: 2,
                      ),
                    ],
                    border: Border.symmetric(
                      vertical: BorderSide(
                        color: AppColors.gold.withValues(alpha: 0.28),
                        width: 1,
                      ),
                    ),
                  ),
                  child: ClipRect(
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        size: Size(kWideFrameMaxWidth, constraints.maxHeight),
                      ),
                      child: guarded,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
