import 'package:flutter/foundation.dart' show immutable, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Describes platform-gated capabilities so web builds gracefully hide
/// mobile-only features (App Lock, Daily Reminder, Android FLAG_SECURE,
/// `sms:` launcher) and tests can simulate web cleanly via provider overrides.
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

  factory PlatformCapabilities.current() => const PlatformCapabilities(
    isWeb: kIsWeb,
    supportsAppLock: !kIsWeb,
    supportsDailyReminder: !kIsWeb,
    supportsScreenSecurity: !kIsWeb,
    supportsSmsLauncher: !kIsWeb,
    supportsPhysicalKeyboardKeypad: kIsWeb,
  );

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
