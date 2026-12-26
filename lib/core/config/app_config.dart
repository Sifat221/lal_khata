import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb, kReleaseMode;

import '../../firebase_options.dart';

/// Compile-time flags passed via `--dart-define`.
abstract final class AppConfig {
  static const bool useEmulator = bool.fromEnvironment(
    'USE_EMULATOR',
    defaultValue: false,
  );

  static const bool demoMode = bool.fromEnvironment(
    'DEMO_MODE',
    defaultValue: false,
  );

  static const String emulatorHostOverride = String.fromEnvironment(
    'EMULATOR_HOST',
    defaultValue: '',
  );

  static const String fakeToday = String.fromEnvironment(
    'FAKE_TODAY',
    defaultValue: '',
  );

  static const int authEmulatorPort = 9099;
  static const int firestoreEmulatorPort = 8080;

  /// Resolves debug-only runtime flags. Release builds always ignore
  /// `USE_EMULATOR` and `DEMO_MODE`.
  static ({bool useEmulator, bool demoMode}) resolveRuntimeFlags({
    required bool isReleaseMode,
    required bool useEmulatorFlag,
    required bool demoModeFlag,
  }) {
    if (isReleaseMode) {
      return (useEmulator: false, demoMode: false);
    }
    return (useEmulator: useEmulatorFlag, demoMode: demoModeFlag);
  }

  static bool get effectiveUseEmulator => resolveRuntimeFlags(
    isReleaseMode: kReleaseMode,
    useEmulatorFlag: useEmulator,
    demoModeFlag: demoMode,
  ).useEmulator;

  static bool get effectiveDemoMode => resolveRuntimeFlags(
    isReleaseMode: kReleaseMode,
    useEmulatorFlag: useEmulator,
    demoModeFlag: demoMode,
  ).demoMode;

  static String resolveEmulatorHost() {
    if (emulatorHostOverride.isNotEmpty) {
      return emulatorHostOverride;
    }
    if (kIsWeb) return 'localhost';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return '10.0.2.2';
    }
    return 'localhost';
  }
}

/// Initializes Firebase when configured or when `USE_EMULATOR=true` (non-release).
///
/// Never blocks or crashes when credentials have not been configured yet;
/// returns `false` so the app gracefully uses the in-memory preview mode.
class AppBootstrap {
  static Future<bool> initFirebase() async {
    final flags = AppConfig.resolveRuntimeFlags(
      isReleaseMode: kReleaseMode,
      useEmulatorFlag: AppConfig.useEmulator,
      demoModeFlag: AppConfig.demoMode,
    );

    if (flags.demoMode) {
      return false;
    }

    final shouldUseFirebase =
        DefaultFirebaseOptions.isConfigured || flags.useEmulator;
    if (!shouldUseFirebase) {
      return false;
    }

    try {
      final options = DefaultFirebaseOptions.isConfigured
          ? DefaultFirebaseOptions.currentPlatform
          : DefaultFirebaseOptions.emulatorOptions;

      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: options);
      }

      if (flags.useEmulator) {
        final host = AppConfig.resolveEmulatorHost();
        await FirebaseAuth.instance.useAuthEmulator(
          host,
          AppConfig.authEmulatorPort,
        );
        FirebaseFirestore.instance.useFirestoreEmulator(
          host,
          AppConfig.firestoreEmulatorPort,
        );
      }

      if (kIsWeb) {
        await setWebAuthPersistenceSafely(
          () => FirebaseAuth.instance.setPersistence(Persistence.LOCAL),
        );
        await enableWebPersistenceSafely(() {
          // cloud_firestore_web 4.x exposes multi-tab IndexedDB persistence via
          // enablePersistence(synchronizeTabs: true); fall back to online-only
          // memory cache if IndexedDB is unavailable (e.g., private browsing).
          // ignore: deprecated_member_use
          return FirebaseFirestore.instance.enablePersistence(
            const PersistenceSettings(synchronizeTabs: true),
          );
        });
      } else {
        FirebaseFirestore.instance.settings = Settings(
          persistenceEnabled: true,
          cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
          sslEnabled: !flags.useEmulator,
        );
      }

      return true;
    } catch (_) {
      return false;
    }
  }

  /// Attempts to set Firebase Auth `Persistence.LOCAL` on web so sessions
  /// survive page refreshes, browser restarts, and installed-PWA launches,
  /// without crashing startup if browser storage is restricted.
  static Future<bool> setWebAuthPersistenceSafely(
    Future<void> Function() setPersistence,
  ) async {
    try {
      await setPersistence();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Attempts to enable web multi-tab IndexedDB persistence and cleanly falls
  /// back to online-only memory cache if IndexedDB is unavailable (e.g. private
  /// browsing) without crashing startup.
  static Future<bool> enableWebPersistenceSafely(
    Future<void> Function() enablePersistence,
  ) async {
    try {
      await enablePersistence();
      return true;
    } catch (_) {
      return false;
    }
  }
}
