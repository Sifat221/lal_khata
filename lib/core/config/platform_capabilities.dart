import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, immutable, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Describes platform-gated capabilities across Android, iOS, and Web so
/// unsupported features are cleanly hidden and never crash, and tests can
/// override [platformCapabilitiesProvider] for any target platform.
@immutable
class PlatformCapabilities {
  const PlatformCapabilities({
    required this.isWeb,
    required this.supportsAppLock,
    required this.supportsDailyReminder,
    required this.supportsScreenSecurity,
    required this.supportsSmsLauncher,
    required this.supportsPhysicalKeyboardKeypad,
  });

  factory PlatformCapabilities.current() {
    if (kIsWeb) return const PlatformCapabilities.web();
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return const PlatformCapabilities.ios();
    }
    return const PlatformCapabilities.android();
  }

  const PlatformCapabilities.android()
    : isWeb = false,
      supportsAppLock = true,
      supportsDailyReminder = true,
      supportsScreenSecurity = true,
      supportsSmsLauncher = true,
      supportsPhysicalKeyboardKeypad = false;

  const PlatformCapabilities.ios()
    : isWeb = false,
      supportsAppLock = true,
      supportsDailyReminder = true,
      supportsScreenSecurity = false,
      supportsSmsLauncher = true,
      supportsPhysicalKeyboardKeypad = false;

  const PlatformCapabilities.web()
    : isWeb = true,
      supportsAppLock = false,
      supportsDailyReminder = false,
      supportsScreenSecurity = false,
      supportsSmsLauncher = false,
      supportsPhysicalKeyboardKeypad = true;

  const PlatformCapabilities.mobile()
    : isWeb = false,
      supportsAppLock = true,
      supportsDailyReminder = true,
      supportsScreenSecurity = true,
      supportsSmsLauncher = true,
      supportsPhysicalKeyboardKeypad = false;

  final bool isWeb;
  final bool supportsAppLock;
  final bool supportsDailyReminder;
  final bool supportsScreenSecurity;
  final bool supportsSmsLauncher;
  final bool supportsPhysicalKeyboardKeypad;
}

final platformCapabilitiesProvider = Provider<PlatformCapabilities>(
  (ref) => PlatformCapabilities.current(),
);
