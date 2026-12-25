import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/platform_capabilities.dart';
import '../auth/presentation/auth_providers.dart';

/// Abstraction over `local_auth` so App Lock logic can be unit & widget tested.
abstract interface class LocalAuthGateway {
  /// Returns true only when the device actually has a screen lock (PIN/pattern/
  /// passcode) or enrolled biometrics available.
  Future<bool> isDeviceSupported();

  /// Triggers system authentication accepting biometrics, PIN, pattern, or passcode.
  Future<bool> authenticate({required String localizedReason});
}

class PlatformLocalAuthGateway implements LocalAuthGateway {
  PlatformLocalAuthGateway({LocalAuthentication? localAuth})
    : _injectedAuth = localAuth;

  final LocalAuthentication? _injectedAuth;
  LocalAuthentication? _lazyAuth;

  LocalAuthentication get _instance =>
      _injectedAuth ?? (_lazyAuth ??= LocalAuthentication());

  @override
  Future<bool> isDeviceSupported() async {
    if (kIsWeb) return false;
    try {
      return await _instance.isDeviceSupported();
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticate({required String localizedReason}) async {
    if (kIsWeb) return false;
    try {
      return await _instance.authenticate(
        localizedReason: localizedReason,
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }
}

/// Duration after which returning from background triggers the lock screen.
const Duration kAppLockBackgroundThreshold = Duration(seconds: 30);

const String kAppLockEnabledPrefsKey = 'lal_khata_app_lock_enabled';

@immutable
class AppLockState {
  const AppLockState({
    this.initialized = false,
    this.deviceSupported = false,
    this.enabled = false,
    this.locked = false,
    this.authFailed = false,
    this.backgroundedAt,
  });

  final bool initialized;
  final bool deviceSupported;
  final bool enabled;
  final bool locked;
  final bool authFailed;
  final DateTime? backgroundedAt;

  static const Object _unset = Object();

  AppLockState copyWith({
    bool? initialized,
    bool? deviceSupported,
    bool? enabled,
    bool? locked,
    bool? authFailed,
    Object? backgroundedAt = _unset,
  }) {
    return AppLockState(
      initialized: initialized ?? this.initialized,
      deviceSupported: deviceSupported ?? this.deviceSupported,
      enabled: enabled ?? this.enabled,
      locked: locked ?? this.locked,
      authFailed: authFailed ?? this.authFailed,
      backgroundedAt: identical(backgroundedAt, _unset)
          ? this.backgroundedAt
          : backgroundedAt as DateTime?,
    );
  }
}

/// Abstraction over Android `FLAG_SECURE` so Recents preview is hidden only
/// while App Lock is turned ON (and screenshots stay enabled when OFF).
abstract interface class ScreenSecurityGateway {
  Future<void> setSecureFlag(bool enabled);
}

class MethodChannelScreenSecurityGateway implements ScreenSecurityGateway {
  static const MethodChannel _channel = MethodChannel(
    'com.lal_khata/screen_security',
  );

  @override
  Future<void> setSecureFlag(bool enabled) async {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS) return;
    try {
      await _channel.invokeMethod<void>('setSecureFlag', {'enabled': enabled});
    } on MissingPluginException {
      // Safe no-op on iOS, desktop, or tests without a native handler.
    } on PlatformException {
      // Ignore platform errors to avoid breaking lock flow.
    }
  }
}

final screenSecurityGatewayProvider = Provider<ScreenSecurityGateway>((ref) {
  return MethodChannelScreenSecurityGateway();
});

final localAuthGatewayProvider = Provider<LocalAuthGateway>((ref) {
  return PlatformLocalAuthGateway();
});

class AppLockNotifier extends Notifier<AppLockState> {
  bool _authenticating = false;

  @override
  AppLockState build() {
    final caps = ref.watch(platformCapabilitiesProvider);
    if (!caps.supportsAppLock) {
      return const AppLockState(
        initialized: true,
        deviceSupported: false,
        enabled: false,
        locked: false,
      );
    }
    unawaited(initialize());
    return const AppLockState();
  }

  Future<void> initialize() async {
    final caps = ref.read(platformCapabilitiesProvider);
    if (!caps.supportsAppLock) return;
    final gateway = ref.read(localAuthGatewayProvider);
    final supported = await gateway.isDeviceSupported();
    var savedEnabled = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      savedEnabled = prefs.getBool(kAppLockEnabledPrefsKey) ?? false;
    } catch (_) {
      savedEnabled = false;
    }

    final effectiveEnabled = supported && savedEnabled;
    state = state.copyWith(
      initialized: true,
      deviceSupported: supported,
      enabled: effectiveEnabled,
      locked: effectiveEnabled,
      authFailed: false,
      backgroundedAt: null,
    );
    if (caps.supportsScreenSecurity) {
      unawaited(
        ref.read(screenSecurityGatewayProvider).setSecureFlag(effectiveEnabled),
      );
    }
  }

  /// Refreshes whether the phone currently has screen lock / biometrics enabled.
  Future<void> refreshSupport() async {
    final caps = ref.read(platformCapabilitiesProvider);
    if (!caps.supportsAppLock) return;
    final supported = await ref
        .read(localAuthGatewayProvider)
        .isDeviceSupported();
    if (!supported && state.enabled) {
      await _persistEnabled(false);
      state = state.copyWith(
        deviceSupported: false,
        enabled: false,
        locked: false,
        authFailed: false,
        backgroundedAt: null,
      );
      if (caps.supportsScreenSecurity) {
        unawaited(ref.read(screenSecurityGatewayProvider).setSecureFlag(false));
      }
    } else {
      state = state.copyWith(deviceSupported: supported);
    }
  }

  Future<void> _persistEnabled(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kAppLockEnabledPrefsKey, value);
    } catch (_) {
      // Ignore storage failure in unsupported test harnesses.
    }
  }

  /// Toggles App Lock. Turning it ON requires passing device authentication first.
  Future<bool> setEnabled(bool next, {required String reason}) async {
    final caps = ref.read(platformCapabilitiesProvider);
    if (!caps.supportsAppLock || !state.deviceSupported) return false;
    if (next == state.enabled) return true;

    if (next) {
      _authenticating = true;
      try {
        final ok = await ref
            .read(localAuthGatewayProvider)
            .authenticate(localizedReason: reason);
        if (!ok) {
          return false;
        }
      } finally {
        _authenticating = false;
      }
      await _persistEnabled(true);
      state = state.copyWith(
        enabled: true,
        locked: false,
        authFailed: false,
        backgroundedAt: null,
      );
      if (caps.supportsScreenSecurity) {
        unawaited(ref.read(screenSecurityGatewayProvider).setSecureFlag(true));
      }
      return true;
    }

    await _persistEnabled(false);
    state = state.copyWith(
      enabled: false,
      locked: false,
      authFailed: false,
      backgroundedAt: null,
    );
    if (caps.supportsScreenSecurity) {
      unawaited(ref.read(screenSecurityGatewayProvider).setSecureFlag(false));
    }
    return true;
  }

  /// Clears lock state without prompting (used on account deletion).
  Future<void> disableSilently() async {
    final caps = ref.read(platformCapabilitiesProvider);
    if (!caps.supportsAppLock) return;
    await _persistEnabled(false);
    state = state.copyWith(
      enabled: false,
      locked: false,
      authFailed: false,
      backgroundedAt: null,
    );
    if (caps.supportsScreenSecurity) {
      unawaited(ref.read(screenSecurityGatewayProvider).setSecureFlag(false));
    }
  }

  /// Called when the app moves into background (`AppLifecycleState.paused`).
  void onBackgrounded([DateTime? now]) {
    if (!state.enabled || state.locked || _authenticating) return;
    final timestamp = now ?? ref.read(clockProvider)();
    state = state.copyWith(backgroundedAt: timestamp);
  }

  /// Called when the app returns to foreground (`AppLifecycleState.resumed`).
  /// Locks only when more than 30 seconds elapsed since backgrounding.
  void onResumed([DateTime? now]) {
    if (_authenticating) return;
    final bg = state.backgroundedAt;
    if (!state.enabled || bg == null) {
      if (bg != null) {
        state = state.copyWith(backgroundedAt: null);
      }
      return;
    }

    final timestamp = now ?? ref.read(clockProvider)();
    final elapsed = timestamp.difference(bg);
    if (elapsed > kAppLockBackgroundThreshold) {
      state = state.copyWith(
        locked: true,
        authFailed: false,
        backgroundedAt: null,
      );
    } else {
      state = state.copyWith(backgroundedAt: null);
    }
  }

  /// Prompts system auth to unlock the lock screen.
  Future<bool> unlock({required String reason}) async {
    if (!state.locked) return true;
    _authenticating = true;
    try {
      final ok = await ref
          .read(localAuthGatewayProvider)
          .authenticate(localizedReason: reason);
      if (ok) {
        state = state.copyWith(
          locked: false,
          authFailed: false,
          backgroundedAt: null,
        );
        return true;
      }
      state = state.copyWith(authFailed: true);
      return false;
    } finally {
      _authenticating = false;
    }
  }
}

final appLockProvider = NotifierProvider<AppLockNotifier, AppLockState>(
  AppLockNotifier.new,
);
