import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/domain/app_user.dart';
import '../../features/auth/presentation/auth_providers.dart';
import '../../features/auth/presentation/auth_screen.dart';
import '../../features/auth/presentation/welcome_screen.dart';
import '../../features/baki/presentation/baki_screen.dart';
import '../../features/bazar_list/presentation/bazar_list_screen.dart';
import '../../features/cover/presentation/cover_screen.dart';
import '../../features/ledger/data/ledger_repository.dart';
import '../../features/ledger/domain/ledger_models.dart';
import '../../features/ledger/presentation/ledger_page_screen.dart';
import '../../features/ledger/presentation/ledger_providers.dart';
import '../../features/milan/presentation/milan_screen.dart';
import '../../features/month/presentation/month_summary_screen.dart';
import '../../features/write/domain/write_prefill.dart';
import '../../features/write/presentation/write_entry_screen.dart';
import '../../l10n/app_localizations.dart';
import '../config/platform_capabilities.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/date_key.dart';

/// Bridges auth state and `users/{uid}` profile existence into [GoRouter]
/// and [LalKhataApp]'s startup splash so:
/// - A maroon splash stays visible until the first auth state resolves (no
///   flash of `/sign-in`).
/// - Existing users go straight to `/cover` (or preserved deep link) even on
///   offline cold start, and never return to `/welcome`.
/// - Brand-new users without `users/{uid}` redirect to `/welcome` once.
class RouterGateNotifier extends ChangeNotifier {
  RouterGateNotifier({
    required AuthRepository authRepo,
    required this.ledgerRepo,
    required this.onboardedStore,
  }) : _user = authRepo.currentUser,
       _authResolved = authRepo.currentUser != null {
    _authSub = authRepo.authStateChanges().listen(
      _onAuthChanged,
      onError: _onAuthError,
    );
    if (_user != null) {
      _subscribeProfile(_user!.uid);
    }
  }

  LedgerRepository ledgerRepo;
  final OnboardedUidStore onboardedStore;
  late final StreamSubscription<AppUser?> _authSub;
  StreamSubscription<UserLedgerProfile?>? _profileSub;

  void updateLedgerRepository(LedgerRepository next) {
    if (identical(ledgerRepo, next)) return;
    ledgerRepo = next;
    if (_user != null) {
      _subscribeProfile(_user!.uid);
    }
  }

  AppUser? _user;
  bool _authResolved;
  String? _profileUid;
  bool _profileResolved = false;
  bool _hasProfile = false;
  bool _knownOnboarded = false;
  bool _disposed = false;

  AppUser? get user => _user;
  bool get authResolved => _authResolved;
  bool get profileResolved => _profileResolved;
  bool get hasProfile => _hasProfile || _knownOnboarded;

  /// True once the initial auth state (and for signed-in users, either the
  /// cached profile check or persisted onboarded flag) is ready to route.
  bool get isStartupReady {
    if (!_authResolved) return false;
    if (_user == null) return true;
    return _profileResolved || _knownOnboarded;
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _onAuthChanged(AppUser? nextUser) {
    final prevUid = _user?.uid;
    _authResolved = true;
    _user = nextUser;
    if (nextUser == null) {
      _profileSub?.cancel();
      _profileSub = null;
      _profileUid = null;
      _profileResolved = false;
      _hasProfile = false;
      _knownOnboarded = false;
      _safeNotify();
      return;
    }

    if (prevUid != nextUser.uid || _profileSub == null) {
      _subscribeProfile(nextUser.uid);
    }
    _safeNotify();
  }

  void _onAuthError(Object error, StackTrace _) {
    // Only definitive credential errors invalidate the session; network errors
    // or timeouts keep the current user signed in.
    if (isDefinitiveCredentialError(error)) {
      _onAuthChanged(null);
    }
  }

  void _subscribeProfile(String uid) {
    _profileSub?.cancel();
    _profileUid = uid;
    _profileResolved = false;
    _hasProfile = false;
    _knownOnboarded = onboardedStore.isKnownSync(uid);

    unawaited(
      onboardedStore.isKnown(uid).then((known) {
        if (_disposed || _profileUid != uid) return;
        if (known && !_knownOnboarded) {
          _knownOnboarded = true;
          _safeNotify();
        }
      }),
    );

    _profileSub = ledgerRepo.watchProfile(uid).listen(
      (profile) {
        if (_disposed || _profileUid != uid) return;
        final exists = profile != null;
        if (exists) {
          _knownOnboarded = true;
          unawaited(onboardedStore.markOnboarded(uid));
        }
        final nextHasProfile = exists || _knownOnboarded;
        final changed = !_profileResolved || _hasProfile != nextHasProfile;
        _profileResolved = true;
        _hasProfile = nextHasProfile;
        if (changed) {
          _safeNotify();
        }
      },
      onError: (Object error, StackTrace _) {
        if (_disposed || _profileUid != uid) return;
        // Never sign out or force /welcome on transient offline/network errors.
        if (isDefinitiveCredentialError(error)) {
          _onAuthChanged(null);
          return;
        }
        if (_knownOnboarded && !_profileResolved) {
          _profileResolved = true;
          _hasProfile = true;
          _safeNotify();
        }
      },
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _authSub.cancel();
    _profileSub?.cancel();
    super.dispose();
  }
}

final routerGateProvider = Provider<RouterGateNotifier>((ref) {
  final authRepo = ref.watch(authRepositoryProvider);
  final onboardedStore = ref.watch(onboardedUidStoreProvider);
  final gate = RouterGateNotifier(
    authRepo: authRepo,
    ledgerRepo: ref.read(ledgerRepositoryProvider),
    onboardedStore: onboardedStore,
  );
  ref.listen<LedgerRepository>(
    ledgerRepositoryProvider,
    (_, next) => gate.updateLedgerRepository(next),
  );
  ref.onDispose(gate.dispose);
  return gate;
});

final appRouterProvider = Provider<GoRouter>((ref) {
  final gate = ref.watch(routerGateProvider);

  final router = GoRouter(
    initialLocation: '/cover',
    refreshListenable: gate,
    redirect: (context, state) {
      if (!gate.authResolved) {
        return null;
      }

      final isSignedIn = gate.user != null;
      final loc = state.matchedLocation;
      final onAuth = loc == '/sign-in' || loc == '/auth';
      final onWelcome = loc == '/welcome';

      if (!isSignedIn) {
        return loc == '/sign-in' ? null : '/sign-in';
      }

      if (gate.profileResolved && !gate.hasProfile) {
        return onWelcome ? null : '/welcome';
      }

      if ((gate.profileResolved || gate.hasProfile) &&
          gate.hasProfile &&
          (onAuth || onWelcome)) {
        return '/cover';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/sign-in',
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: '/auth',
        redirect: (context, state) => '/sign-in',
      ),
      GoRoute(
        path: '/welcome',
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: '/cover',
        builder: (context, state) => const CoverScreen(),
      ),
      GoRoute(
        path: '/month/:monthKey',
        builder: (context, state) {
          final String monthKey =
              state.pathParameters['monthKey'] ??
              DateKey.monthOf(ref.read<String>(todayDateKeyProvider));
          return MonthSummaryScreen(monthKey: monthKey);
        },
      ),
      GoRoute(
        path: '/list',
        builder: (context, state) => const BazarListScreen(),
      ),
      GoRoute(
        path: '/write',
        builder: (context, state) {
          final String date =
              state.uri.queryParameters['date'] ??
              ref.read<String>(todayDateKeyProvider);
          final String? editId = state.uri.queryParameters['edit'];
          final WritePrefill? prefill =
              state.extra is WritePrefill ? state.extra! as WritePrefill : null;
          return WriteEntryScreen(
            dateKey: date,
            editEntryId: editId,
            prefill: prefill,
          );
        },
      ),
      ShellRoute(
        builder: (context, state, child) => _LedgerShell(
          location: state.uri.path,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/page/:date',
            builder: (context, state) {
              final String date =
                  state.pathParameters['date'] ??
                  ref.read<String>(todayDateKeyProvider);
              return LedgerPageScreen(dateKey: date);
            },
          ),
          GoRoute(
            path: '/baki',
            builder: (context, state) => const BakiScreen(),
          ),
          GoRoute(
            path: '/milan',
            builder: (context, state) => const MilanScreen(),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Bottom navigation shell shared across Today (`/page/:date`), Baki (`/baki`),
/// and Hisab Milan (`/milan`), with `খাতা` returning to `/cover`.
class _LedgerShell extends ConsumerWidget {
  const _LedgerShell({required this.location, required this.child});

  final String location;
  final Widget child;

  int get _activeIndex {
    if (location.startsWith('/baki')) return 1;
    if (location.startsWith('/milan')) return 2;
    if (location.startsWith('/cover')) return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final today = ref.watch(todayDateKeyProvider);
    final isWeb = ref.watch(platformCapabilitiesProvider).isWeb;

    final tabs = [
      (
        iconBuilder: (Color color) => _OpenBookNavIcon(color: color),
        label: l10n.navToday,
      ),
      (
        iconBuilder: (Color color) => Icon(
          Icons.people_outline,
          size: 22,
          color: color,
        ),
        label: l10n.navBaki,
      ),
      (
        iconBuilder: (Color color) => Icon(
          Icons.check_circle_outline,
          size: 22,
          color: color,
        ),
        label: l10n.navMilan,
      ),
      (
        iconBuilder: (Color color) => _StackedBooksNavIcon(color: color),
        label: l10n.navKhata,
      ),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final target =
            (location.startsWith('/baki') || location.startsWith('/milan'))
            ? '/page/$today'
            : '/cover';
        if (isWeb) {
          context.replace(target);
        } else {
          context.go(target);
        }
      },
      child: Scaffold(
      body: child,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.paperDark,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 62),
            child: Row(
              children: [
                for (var i = 0; i < tabs.length; i++)
                  Expanded(
                    child: Semantics(
                      selected: i == _activeIndex,
                      button: true,
                      label: tabs[i].label,
                      child: InkWell(
                        onTap: () {
                          switch (i) {
                            case 0:
                              context.go('/page/$today');
                            case 1:
                              context.go('/baki');
                            case 2:
                              context.go('/milan');
                            case 3:
                              context.go('/cover');
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              tabs[i].iconBuilder(
                                i == _activeIndex
                                    ? AppColors.maroon
                                    : AppColors.muted,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tabs[i].label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.uiText(
                                  fontSize: 12,
                                  fontWeight: i == _activeIndex
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: i == _activeIndex
                                      ? AppColors.maroon
                                      : AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Crisp outlined open-book icon matching the mockup's "আজ" bottom nav tab.
class _OpenBookNavIcon extends StatelessWidget {
  const _OpenBookNavIcon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 22,
      height: 22,
      child: CustomPaint(painter: _OpenBookIconPainter(color)),
    );
  }
}

class _OpenBookIconPainter extends CustomPainter {
  const _OpenBookIconPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final left = RRect.fromRectAndRadius(
      Rect.fromLTWH(2.5, 4, 8.5, 13.5),
      const Radius.circular(1.5),
    );
    final right = RRect.fromRectAndRadius(
      Rect.fromLTWH(11, 4, 8.5, 13.5),
      const Radius.circular(1.5),
    );
    canvas.drawRRect(left, paint);
    canvas.drawRRect(right, paint);
    canvas.drawLine(const Offset(11, 4), const Offset(11, 18.5), paint);
  }

  @override
  bool shouldRepaint(covariant _OpenBookIconPainter old) => old.color != color;
}

/// Three horizontal stacked-volume bars matching the mockup's "খাতা" tab icon.
class _StackedBooksNavIcon extends StatelessWidget {
  const _StackedBooksNavIcon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 22,
      height: 22,
      child: CustomPaint(painter: _StackedBooksIconPainter(color)),
    );
  }
}

class _StackedBooksIconPainter extends CustomPainter {
  const _StackedBooksIconPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeJoin = StrokeJoin.round;

    for (var i = 0; i < 3; i++) {
      final top = 3.5 + i * 5.6;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(3, top, 16, 3.8),
          const Radius.circular(1.5),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StackedBooksIconPainter old) =>
      old.color != color;
}
