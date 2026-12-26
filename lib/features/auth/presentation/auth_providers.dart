import 'dart:async';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/widgets/app_messenger.dart';
import '../../../l10n/app_localizations_bn.dart';
import '../../../l10n/app_localizations_en.dart';
import '../data/auth_repository.dart';
import '../domain/app_user.dart';

export '../../../core/utils/app_clock.dart'
    show Clock, clockProvider, resolveClockNow, todayDateKeyProvider;

const String kOnboardedUidsPrefsKey = 'lal_khata_onboarded_uids';

/// Persists UIDs that have already completed `/welcome` onboarding on this
/// device so `/welcome` never reappears for an existing user across restarts
/// or offline cache misses. Cleared only on explicit account deletion.
class OnboardedUidStore {
  final Set<String> _known = {};
  bool _loaded = false;

  bool isKnownSync(String uid) => _known.contains(uid);

  Future<bool> isKnown(String uid) async {
    await _ensureLoaded();
    return _known.contains(uid);
  }

  Future<void> markOnboarded(String uid) async {
    if (uid.isEmpty) return;
    await _ensureLoaded();
    if (!_known.add(uid)) return;
    await _persist();
  }

  Future<void> forget(String uid) async {
    if (uid.isEmpty) return;
    await _ensureLoaded();
    if (!_known.remove(uid)) return;
    await _persist();
  }

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(kOnboardedUidsPrefsKey);
      if (saved != null) {
        _known.addAll(saved);
      }
    } catch (_) {
      // Ignore storage failure in minimal unit tests without prefs mock.
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(kOnboardedUidsPrefsKey, _known.toList());
    } catch (_) {
      // Ignore storage failure in minimal unit tests without prefs mock.
    }
  }
}

final onboardedUidStoreProvider = Provider<OnboardedUidStore>(
  (ref) => OnboardedUidStore(),
);

/// True when Firebase initialized successfully (configured or emulator mode).
final firebaseReadyProvider = Provider<bool>((ref) => false);

/// Active app locale (`bn` default, switchable to `en` from Cover settings).
class AppLocaleNotifier extends Notifier<Locale> {
  @override
  Locale build() => const Locale('bn');

  void setLocale(Locale locale) {
    state = locale;
  }
}

final appLocaleProvider = NotifierProvider<AppLocaleNotifier, Locale>(
  AppLocaleNotifier.new,
);

/// Monotonic counter bumped on every sign-out and account deletion so every
/// user-scoped stream/family provider tears down and drops cached data cleanly.
class SessionEpochNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() {
    state = state + 1;
  }
}

final sessionEpochProvider = NotifierProvider<SessionEpochNotifier, int>(
  SessionEpochNotifier.new,
);

/// Surfaces a localized snackbar whenever an offline Firestore write fails.
final writeErrorHandlerProvider = Provider<void Function(Object error)>((ref) {
  return (_) {
    final isBn = ref.read(appLocaleProvider).languageCode == 'bn';
    final l10n = isBn ? AppLocalizationsBn() : AppLocalizationsEn();
    showAppSnackBar(l10n.writeSaveError);
  };
});

/// Active authentication repository (Firebase or Demo fallback).
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final ready = ref.watch(firebaseReadyProvider);
  if (ready) {
    return FirebaseAuthRepository();
  }
  final demoRepo = DemoAuthRepository();
  ref.onDispose(demoRepo.dispose);
  return demoRepo;
});

/// Live stream of the signed-in user.
final authStateProvider = StreamProvider<AppUser?>((ref) {
  final repo = ref.watch(authRepositoryProvider);
  return repo.authStateChanges();
});

/// Synchronous view of the current user (falls back to repository cache while loading).
final currentUserProvider = Provider<AppUser?>((ref) {
  final asyncUser = ref.watch(authStateProvider);
  return asyncUser.maybeWhen(
    data: (user) => user,
    orElse: () => ref.read(authRepositoryProvider).currentUser,
  );
});

/// Controller for auth actions with loading/error states.
class AuthController extends AsyncNotifier<void> {
  bool _verifyingSession = false;

  @override
  FutureOr<void> build() {}

  /// Verifies the active persisted session in the background (non-blocking).
  /// Signs out ONLY on definitive credential invalidations
  /// (`user-token-expired`, `user-disabled`, `user-not-found`). Network errors,
  /// timeouts, and transient backend failures never sign the user out.
  Future<void> verifySessionIfSignedIn() async {
    if (_verifyingSession) return;
    final repo = ref.read(authRepositoryProvider);
    if (repo.currentUser == null) return;
    _verifyingSession = true;
    try {
      await repo.validateSession();
    } catch (error) {
      if (isDefinitiveCredentialError(error)) {
        try {
          await repo.signOut();
        } catch (_) {
          // Best-effort local sign-out even if remote cleanup fails.
        }
        ref.read(sessionEpochProvider.notifier).bump();
        final isBn = ref.read(appLocaleProvider).languageCode == 'bn';
        final l10n = isBn ? AppLocalizationsBn() : AppLocalizationsEn();
        showAppSnackBar(l10n.authSessionExpired);
      }
      // Network errors, timeouts, and other transient failures are ignored so
      // offline or flaky connections never sign the user out.
    } finally {
      _verifyingSession = false;
    }
  }

  Future<bool> signInWithEmail({
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref
          .read(authRepositoryProvider)
          .signInWithEmail(email: email, password: password);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref
          .read(authRepositoryProvider)
          .signUpWithEmail(name: name, email: email, password: password);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> signInWithGoogle() async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    });
    state = result;
    return !result.hasError;
  }

  Future<void> sendPasswordResetEmail(String email) async {
    await ref.read(authRepositoryProvider).sendPasswordResetEmail(email);
  }

  Future<bool> enterDemoMode() async {
    final repo = ref.read(authRepositoryProvider);
    if (repo is DemoAuthRepository) {
      state = const AsyncLoading();
      final result = await AsyncValue.guard(repo.enterDemoMode);
      state = result;
      return !result.hasError;
    }
    return false;
  }

  Future<void> signOut() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(authRepositoryProvider).signOut();
      ref.read(sessionEpochProvider.notifier).bump();
    });
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, void>(
  AuthController.new,
);
