import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' show Persistence;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/core/config/app_config.dart';
import 'package:lal_khata/core/data/demo_seed_data.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/domain/app_user.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/auth/presentation/auth_screen.dart';
import 'package:lal_khata/features/auth/presentation/welcome_screen.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/domain/ledger_models.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Controllable fake auth repository that simulates cold-start async session
/// restoration (as happens on web IndexedDB / mobile restart) and configurable
/// `validateSession()` errors (offline network errors vs account deleted).
class _SessionFakeAuthRepo implements AuthRepository {
  _SessionFakeAuthRepo({
    AppUser? syncInitialUser,
    this.validateError,
  }) : _current = syncInitialUser;

  final _ctrl = StreamController<AppUser?>.broadcast();
  AppUser? _current;
  Object? validateError;
  int signOutCalls = 0;
  int validateCalls = 0;

  void emitAuth(AppUser? user) {
    _current = user;
    if (!_ctrl.isClosed) _ctrl.add(user);
  }

  void emitAuthError(Object error) {
    if (!_ctrl.isClosed) _ctrl.addError(error);
  }

  @override
  Stream<AppUser?> authStateChanges() => _ctrl.stream;

  @override
  AppUser? get currentUser => _current;

  @override
  Future<void> validateSession() async {
    validateCalls++;
    if (validateError != null) {
      throw validateError!;
    }
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final user = AppUser(uid: 'u-email', email: email, displayName: 'রাফি');
    emitAuth(user);
    return user;
  }

  @override
  Future<AppUser> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    final user = AppUser(uid: 'u-new', email: email, displayName: name);
    emitAuth(user);
    return user;
  }

  @override
  Future<AppUser> signInWithGoogle() async {
    const user = AppUser(
      uid: 'u-google',
      email: 'rafi@lalkhata.app',
      displayName: 'রাফি',
      providerKind: AuthProviderKind.google,
    );
    emitAuth(user);
    return user;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {
    signOutCalls++;
    emitAuth(null);
  }

  @override
  Future<void> reauthenticateWithPassword(String password) async {}

  @override
  Future<void> reauthenticateWithGoogle() async {}

  @override
  Future<void> deleteAccount() async => emitAuth(null);

  void dispose() => _ctrl.close();
}

/// Simulates a cached ledger whose profile stream can optionally emit an
/// offline/transient Firestore error after onboarding.
class _OfflineErrorProfileLedgerRepo extends InMemoryLedgerRepository {
  _OfflineErrorProfileLedgerRepo({
    super.seedUid,
    super.profile,
    super.omitProfile,
    this.failProfileStream = false,
  });

  bool failProfileStream;

  @override
  Stream<UserLedgerProfile?> watchProfile(String uid) {
    if (failProfileStream) {
      return Stream<UserLedgerProfile?>.error(Exception('unavailable'));
    }
    return super.watchProfile(uid);
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Job A — Credential Error Classification & Web Persistence', () {
    test(
      'isDefinitiveCredentialError matches ONLY user-token-expired, user-disabled, user-not-found',
      () {
        expect(
          isDefinitiveCredentialError(const AuthFailure('user-token-expired')),
          isTrue,
        );
        expect(
          isDefinitiveCredentialError(const AuthFailure('user-disabled')),
          isTrue,
        );
        expect(
          isDefinitiveCredentialError(const AuthFailure('user-not-found')),
          isTrue,
        );

        // Network errors, timeouts, and transient backend failures must NEVER sign out.
        expect(
          isDefinitiveCredentialError(
            const AuthFailure('network-request-failed'),
          ),
          isFalse,
        );
        expect(
          isDefinitiveCredentialError(const AuthFailure('too-many-requests')),
          isFalse,
        );
        expect(
          isDefinitiveCredentialError(TimeoutException('timed out')),
          isFalse,
        );
        expect(
          isDefinitiveCredentialError(Exception('unavailable')),
          isFalse,
        );
      },
    );

    test(
      'Web explicitly sets Persistence.LOCAL safely at bootstrap and before sign-in; skipped on mobile',
      () async {
        final recorded = <Persistence>[];

        // Bootstrap helper calls setter and survives storage errors gracefully.
        expect(
          await AppBootstrap.setWebAuthPersistenceSafely(() async {
            recorded.add(Persistence.LOCAL);
          }),
          isTrue,
        );
        expect(recorded, [Persistence.LOCAL]);

        expect(
          await AppBootstrap.setWebAuthPersistenceSafely(
            () async => throw StateError('storage blocked'),
          ),
          isFalse,
        );

        // On web, ensureWebLocalPersistence invokes Persistence.LOCAL.
        final webCalls = <Persistence>[];
        final webRepo = FirebaseAuthRepository(
          auth: null,
          isWebOverride: true,
          webPersistenceSetter: (p) async => webCalls.add(p),
        );
        await webRepo.ensureWebLocalPersistence();
        expect(webCalls, [Persistence.LOCAL]);

        // Even if browser storage throws in strict private mode, it must not throw.
        final privateWebRepo = FirebaseAuthRepository(
          auth: null,
          isWebOverride: true,
          webPersistenceSetter: (_) async => throw StateError('blocked'),
        );
        await expectLater(privateWebRepo.ensureWebLocalPersistence(), completes);

        // On mobile, ensureWebLocalPersistence is a no-op (native Firebase persists automatically).
        final mobileCalls = <Persistence>[];
        final mobileRepo = FirebaseAuthRepository(
          auth: null,
          isWebOverride: false,
          webPersistenceSetter: (p) async => mobileCalls.add(p),
        );
        await mobileRepo.ensureWebLocalPersistence();
        expect(mobileCalls, isEmpty);
      },
    );
  });

  group('Job A — Sign In Once (Startup Splash, Restart, Offline & Account Revocation)', () {
    const existingUser = AppUser(
      uid: 'persisted-user-1',
      email: 'rafi@lalkhata.app',
      displayName: 'রাফি',
    );

    testWidgets(
      'Restart simulation: shows maroon splash until auth resolves, lands on Cover, NEVER flashes Sign-in or Welcome',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final authRepo = _SessionFakeAuthRepo(syncInitialUser: null);
        final ledgerRepo = InMemoryLedgerRepository(
          seedUid: existingUser.uid,
          profile: DemoSeedData.profile,
        );
        addTearDown(authRepo.dispose);
        addTearDown(ledgerRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pump();

        // While first auth state is pending: maroon splash is shown, NO sign-in flash!
        expect(find.byKey(const ValueKey('khata_startup_splash')), findsOneWidget);
        expect(find.byType(AuthScreen), findsNothing);
        expect(find.byType(WelcomeScreen), findsNothing);

        // Persisted session restores from local storage -> Cover opens directly!
        authRepo.emitAuth(existingUser);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('khata_startup_splash')), findsNothing);
        expect(find.byType(AuthScreen), findsNothing);
        expect(find.byType(WelcomeScreen), findsNothing);
        expect(find.text('আজকের পাতা খুলুন'), findsOneWidget);
        expect(find.text('রাফি'), findsOneWidget);

        // Simulate a second cold restart (brand-new ProviderScope + LalKhataApp):
        final authRepo2 = _SessionFakeAuthRepo(syncInitialUser: existingUser);
        addTearDown(authRepo2.dispose);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
              authRepositoryProvider.overrideWithValue(authRepo2),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AuthScreen), findsNothing);
        expect(find.byType(WelcomeScreen), findsNothing);
        expect(find.text('আজকের পাতা খুলুন'), findsOneWidget);
      },
    );

    testWidgets(
      'Offline cold start opens Cover from cached data and NEVER signs out on network error or timeout',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        // Pre-seed that this user already completed onboarding on this device.
        SharedPreferences.setMockInitialValues({
          kOnboardedUidsPrefsKey: [existingUser.uid],
        });

        final authRepo = _SessionFakeAuthRepo(
          syncInitialUser: existingUser,
          validateError: const AuthFailure('network-request-failed'),
        );
        final ledgerRepo = _OfflineErrorProfileLedgerRepo(
          seedUid: existingUser.uid,
          profile: DemoSeedData.profile,
          failProfileStream: false,
        );
        addTearDown(authRepo.dispose);
        addTearDown(ledgerRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Background check ran, saw network-request-failed, and kept user signed in on Cover.
        expect(authRepo.validateCalls, greaterThanOrEqualTo(1));
        expect(authRepo.signOutCalls, 0);
        expect(find.byType(AuthScreen), findsNothing);
        expect(find.byType(WelcomeScreen), findsNothing);
        expect(find.text('আজকের পাতা খুলুন'), findsOneWidget);
        expect(find.text('রাফি'), findsOneWidget);

        // App resume with a TimeoutException also must NOT sign out.
        authRepo.validateError = TimeoutException('offline timeout');
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(authRepo.signOutCalls, 0);
        expect(find.text('আজকের পাতা খুলুন'), findsOneWidget);

        // Even if the Firestore profile stream transiently fails while offline
        // for a previously onboarded user, /welcome never reappears.
        final offlineErrRepo = _OfflineErrorProfileLedgerRepo(
          seedUid: existingUser.uid,
          omitProfile: true,
          failProfileStream: true,
        );
        addTearDown(offlineErrRepo.dispose);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(offlineErrRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(WelcomeScreen), findsNothing);
        expect(find.byType(AuthScreen), findsNothing);
        expect(find.text('আজকের পাতা খুলুন'), findsOneWidget);
      },
    );

    testWidgets(
      'Brand-new user sees /welcome once; explicit sign-out returns cleanly to /sign-in',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const brandNewUser = AppUser(
          uid: 'brand-new-uid',
          email: 'new@lalkhata.app',
          displayName: '',
        );
        final authRepo = _SessionFakeAuthRepo(syncInitialUser: brandNewUser);
        final ledgerRepo = InMemoryLedgerRepository(
          seedUid: brandNewUser.uid,
          omitProfile: true,
          entries: const [],
          summaries: const [],
        );
        addTearDown(authRepo.dispose);
        addTearDown(ledgerRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
              authRepositoryProvider.overrideWithValue(authRepo),
              ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Brand-new user lands on /welcome.
        expect(find.byType(WelcomeScreen), findsOneWidget);

        // Complete onboarding -> lands on Cover.
        await tester.enterText(
          find.byKey(const ValueKey('welcome_name_field')),
          'নতুন ইউজার',
        );
        final submitBtn = find.byKey(const ValueKey('welcome_submit_button'));
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(find.byType(WelcomeScreen), findsNothing);
        expect(find.text('আজকের পাতা খুলুন'), findsOneWidget);
        expect(find.text('নতুন ইউজার'), findsOneWidget);

        // Explicit sign-out tap from Cover settings returns to /sign-in.
        await tester.tap(find.byKey(const ValueKey('cover_name_row')));
        await tester.pumpAndSettle();
        final signOutBtn = find.byKey(const ValueKey('cover_sign_out_btn'));
        await tester.ensureVisible(signOutBtn);
        await tester.tap(signOutBtn);
        await tester.pumpAndSettle();

        expect(authRepo.signOutCalls, 1);
        expect(find.byType(AuthScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Account deleted or disabled elsewhere degrades gracefully to /sign-in with Bangla notice',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        for (final code in ['user-not-found', 'user-disabled', 'user-token-expired']) {
          final authRepo = _SessionFakeAuthRepo(
            syncInitialUser: existingUser,
            validateError: AuthFailure(code),
          );
          final ledgerRepo = InMemoryLedgerRepository(
            seedUid: existingUser.uid,
            profile: DemoSeedData.profile,
          );
          addTearDown(authRepo.dispose);
          addTearDown(ledgerRepo.dispose);

          await tester.pumpWidget(
            ProviderScope(
              key: UniqueKey(),
              overrides: [
                clockProvider.overrideWithValue(
                  () => DateTime(2026, 12, 21, 10),
                ),
                authRepositoryProvider.overrideWithValue(authRepo),
                ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
              ],
              child: const LalKhataApp(),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            authRepo.signOutCalls,
            1,
            reason: '$code must sign out cleanly',
          );
          expect(
            find.byType(AuthScreen),
            findsOneWidget,
            reason: '$code must route back to sign-in',
          );
          expect(
            find.text('আপনার সেশন শেষ হয়ে গেছে। আবার প্রবেশ করুন।'),
            findsOneWidget,
            reason: '$code must show localized Bangla session-expired snackbar',
          );
        }
      },
    );
  });
}
