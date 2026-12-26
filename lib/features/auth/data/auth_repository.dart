import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../../../firebase_options.dart';
import '../domain/app_user.dart';

/// Firebase Auth error codes that definitively mean the persisted session is
/// no longer valid (revoked token, disabled account, or deleted elsewhere).
const Set<String> kDefinitiveCredentialErrorCodes = {
  'user-token-expired',
  'user-disabled',
  'user-not-found',
};

/// Returns true ONLY for definitive credential errors that require signing the
/// user out. Network errors, timeouts, and transient backend errors always
/// return false so offline / flaky connections never sign the user out.
bool isDefinitiveCredentialError(Object error) {
  if (error is AuthFailure) {
    return kDefinitiveCredentialErrorCodes.contains(error.code);
  }
  if (error is FirebaseAuthException) {
    return kDefinitiveCredentialErrorCodes.contains(error.code);
  }
  return false;
}

/// Authentication exception with a stable Firebase error code for localized UI display.
class AuthFailure implements Exception {
  const AuthFailure(this.code, [this.message]);

  final String code;
  final String? message;

  @override
  String toString() => 'AuthFailure($code: ${message ?? ''})';
}

abstract interface class AuthRepository {
  Stream<AppUser?> authStateChanges();
  AppUser? get currentUser;

  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  });

  Future<AppUser> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  });

  Future<AppUser> signInWithGoogle();

  Future<void> sendPasswordResetEmail(String email);

  Future<void> signOut();

  /// Checks whether the currently signed-in session is still valid on the
  /// server when online. Throws [AuthFailure] with a code in
  /// [kDefinitiveCredentialErrorCodes] if the account was deleted/disabled or
  /// the token was definitively invalidated; network/timeout failures must
  /// never cause sign-out.
  Future<void> validateSession();

  /// Re-authenticates an email/password user before destructive actions.
  Future<void> reauthenticateWithPassword(String password);

  /// Re-authenticates a Google user before destructive actions.
  Future<void> reauthenticateWithGoogle();

  /// Deletes the currently signed-in Auth user. Throws `AuthFailure('requires-recent-login')`
  /// if Firebase requires recent authentication.
  Future<void> deleteAccount();
}

/// Firebase Auth (Email + Google) repository.
///
/// Intentionally does NOT auto-create `users/{uid}` so first-time users are
/// routed to `/welcome` to enter their name and opening balances.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    FirebaseAuth? auth,
    GoogleSignIn? googleSignIn,
    bool? isWebOverride,
    this.webPersistenceSetter,
  }) : _injectedAuth = auth,
       _injectedGoogleSignIn = googleSignIn,
       _isWeb = isWebOverride ?? kIsWeb;

  final FirebaseAuth? _injectedAuth;
  final GoogleSignIn? _injectedGoogleSignIn;
  final bool _isWeb;
  final Future<void> Function(Persistence)? webPersistenceSetter;
  GoogleSignIn? _lazyGoogleSignIn;

  FirebaseAuth get _auth => _injectedAuth ?? FirebaseAuth.instance;

  /// Explicitly ensures `Persistence.LOCAL` on web before any sign-in (email,
  /// sign-up, or Google popup) so the session persists across reloads and
  /// installed-PWA launches. Safe no-op on mobile and resilient if storage is
  /// blocked in strict private mode.
  Future<void> ensureWebLocalPersistence() async {
    if (!_isWeb) return;
    try {
      final setter = webPersistenceSetter ?? _auth.setPersistence;
      await setter(Persistence.LOCAL);
    } catch (_) {
      // Fall back gracefully if browser storage restricts persistence.
    }
  }

  /// Resolves the explicit `clientId` passed to `GoogleSignIn` on iOS from
  /// [DefaultFirebaseOptions], keeping Android (`google-services.json`) and web
  /// (`signInWithPopup`) untouched.
  static String? resolveGoogleClientId({
    required bool isWeb,
    required TargetPlatform platform,
    String? iosClientId,
  }) {
    if (isWeb || platform != TargetPlatform.iOS) return null;
    if (iosClientId == null || iosClientId.isEmpty) return null;
    return iosClientId;
  }

  /// Lazily initialized only on non-web platforms so `google_sign_in_web` is
  /// never touched on web (web uses `FirebaseAuth.signInWithPopup` directly).
  GoogleSignIn get _google =>
      _injectedGoogleSignIn ??
      (_lazyGoogleSignIn ??= GoogleSignIn(
        clientId: resolveGoogleClientId(
          isWeb: kIsWeb,
          platform: defaultTargetPlatform,
          iosClientId: DefaultFirebaseOptions.currentPlatform.iosClientId,
        ),
      ));

  static AuthFailure _mapFirebaseAuthException(FirebaseAuthException e) {
    if (e.code == 'popup-closed-by-user' ||
        e.code == 'cancelled-popup-request') {
      return AuthFailure('cancelled', e.message);
    }
    return AuthFailure(e.code, e.message);
  }

  AppUser? _mapUser(User? user) {
    if (user == null) return null;
    final name = (user.displayName ?? '').trim();
    final providerIds = user.providerData.map((p) => p.providerId).toSet();
    final kind = providerIds.contains('password')
        ? AuthProviderKind.password
        : providerIds.contains('google.com')
        ? AuthProviderKind.google
        : AuthProviderKind.password;
    return AppUser(
      uid: user.uid,
      email: user.email ?? '',
      displayName: name,
      providerKind: kind,
    );
  }

  @override
  Stream<AppUser?> authStateChanges() => _auth.userChanges().map(_mapUser);

  @override
  AppUser? get currentUser => _mapUser(_auth.currentUser);

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      await ensureWebLocalPersistence();
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = _mapUser(cred.user);
      if (user == null) {
        throw const AuthFailure('user-not-found');
      }
      return user;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code, e.message);
    }
  }

  @override
  Future<AppUser> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      await ensureWebLocalPersistence();
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final firebaseUser = cred.user;
      if (firebaseUser == null) {
        throw const AuthFailure('signup-failed');
      }
      await firebaseUser.updateDisplayName(name.trim());
      await firebaseUser.reload();
      return _mapUser(_auth.currentUser) ??
          AppUser(
            uid: firebaseUser.uid,
            email: email.trim(),
            displayName: name.trim(),
          );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code, e.message);
    }
  }

  @override
  Future<AppUser> signInWithGoogle() async {
    try {
      await ensureWebLocalPersistence();
      final UserCredential cred;
      if (_isWeb) {
        cred = await _auth.signInWithPopup(GoogleAuthProvider());
      } else {
        final account = await _google.signIn();
        if (account == null) {
          throw const AuthFailure('cancelled');
        }
        final googleAuth = await account.authentication;
        final oauthCred = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );
        cred = await _auth.signInWithCredential(oauthCred);
      }
      final user = _mapUser(cred.user);
      if (user == null) {
        throw const AuthFailure('google-failed');
      }
      return user;
    } on FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code, e.message);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      if (!_isWeb && await _google.isSignedIn()) {
        await _google.signOut();
      }
    } catch (_) {
      // Ignore Google sign-out errors if not signed in via Google.
    }
    await _auth.signOut();
  }

  @override
  Future<void> validateSession() async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      await user.reload();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code, e.message);
    }
  }

  @override
  Future<void> reauthenticateWithPassword(String password) async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null || email.isEmpty) {
      throw const AuthFailure('user-not-found');
    }
    try {
      final cred = EmailAuthProvider.credential(
        email: email,
        password: password,
      );
      await user.reauthenticateWithCredential(cred);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code, e.message);
    }
  }

  @override
  Future<void> reauthenticateWithGoogle() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthFailure('user-not-found');
    }
    try {
      if (kIsWeb) {
        await user.reauthenticateWithPopup(GoogleAuthProvider());
      } else {
        final account = await _google.signIn();
        if (account == null) {
          throw const AuthFailure('cancelled');
        }
        final googleAuth = await account.authentication;
        final oauthCred = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );
        await user.reauthenticateWithCredential(oauthCred);
      }
    } on FirebaseAuthException catch (e) {
      throw _mapFirebaseAuthException(e);
    }
  }

  @override
  Future<void> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      await user.delete();
      try {
        if (!kIsWeb && await _google.isSignedIn()) {
          await _google.signOut();
        }
      } catch (_) {}
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code, e.message);
    }
  }
}

/// Offline / debug preview authentication repository.
class DemoAuthRepository implements AuthRepository {
  DemoAuthRepository({AppUser? initialUser}) : _current = initialUser;

  final _controller = StreamController<AppUser?>.broadcast();
  AppUser? _current;

  static const AppUser defaultDemoUser = AppUser(
    uid: 'demo-rafi',
    email: 'rafi@lalkhata.app',
    displayName: 'রাফি',
    isDemo: true,
    providerKind: AuthProviderKind.demo,
  );

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _current;
    yield* _controller.stream;
  }

  @override
  AppUser? get currentUser => _current;

  void _setUser(AppUser? user) {
    _current = user;
    if (!_controller.isClosed) {
      _controller.add(user);
    }
  }

  static String _uidForEmail(String email) {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty || normalized == defaultDemoUser.email) {
      return defaultDemoUser.uid;
    }
    return 'demo-$normalized';
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final trimmedEmail = email.trim().isEmpty
        ? defaultDemoUser.email
        : email.trim();
    final uid = _uidForEmail(trimmedEmail);
    final name = uid == defaultDemoUser.uid
        ? defaultDemoUser.displayName
        : trimmedEmail.split('@').first;
    final user = AppUser(
      uid: uid,
      email: trimmedEmail,
      displayName: name,
      isDemo: uid == defaultDemoUser.uid,
    );
    _setUser(user);
    return user;
  }

  @override
  Future<AppUser> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    final trimmedEmail = email.trim().isEmpty
        ? defaultDemoUser.email
        : email.trim();
    final uid = _uidForEmail(trimmedEmail);
    final user = AppUser(
      uid: uid,
      email: trimmedEmail,
      displayName: name.trim().isEmpty
          ? trimmedEmail.split('@').first
          : name.trim(),
      isDemo: uid == defaultDemoUser.uid,
    );
    _setUser(user);
    return user;
  }

  @override
  Future<AppUser> signInWithGoogle() async {
    const googleUser = AppUser(
      uid: 'demo-rafi',
      email: 'rafi@lalkhata.app',
      displayName: 'রাফি',
      isDemo: true,
      providerKind: AuthProviderKind.google,
    );
    _setUser(googleUser);
    return googleUser;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    if (!email.contains('@') || !email.contains('.')) {
      throw const AuthFailure('invalid-email');
    }
  }

  /// Signs directly into the seeded demo khata (debug builds only).
  Future<AppUser> enterDemoMode() async {
    _setUser(defaultDemoUser);
    return defaultDemoUser;
  }

  @override
  Future<void> signOut() async {
    _setUser(null);
  }

  @override
  Future<void> validateSession() async {}

  @override
  Future<void> reauthenticateWithPassword(String password) async {
    if (password.trim().isEmpty) {
      throw const AuthFailure('wrong-password');
    }
  }

  @override
  Future<void> reauthenticateWithGoogle() async {}

  @override
  Future<void> deleteAccount() async {
    _setUser(null);
  }

  void dispose() {
    _controller.close();
  }
}
