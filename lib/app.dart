import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_messenger.dart';
import 'features/auth/presentation/auth_providers.dart';
import 'features/security/app_lock.dart';
import 'features/security/app_lock_screen.dart';
import 'l10n/app_localizations.dart';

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
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final activeLocale = widget.locale ?? ref.watch(appLocaleProvider);
    final isLocked = ref.watch(appLockProvider.select((s) => s.locked));

    return MaterialApp.router(
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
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
        if (!isLocked) return content;
        return Stack(
          fit: StackFit.expand,
          children: [
            content,
            const Positioned.fill(child: AppLockScreen()),
          ],
        );
      },
    );
  }
}
