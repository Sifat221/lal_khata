import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import 'date_key.dart';

typedef Clock = DateTime Function();

/// Resolves "now" using `--dart-define=FAKE_TODAY=YYYY-MM-DD` in debug builds
/// only. Release builds always ignore [fakeTodayOverride] and return real time.
DateTime resolveClockNow({
  required bool isDebugMode,
  required String fakeTodayOverride,
  Clock? systemClock,
}) {
  final realNow = (systemClock ?? DateTime.now)();
  if (isDebugMode && fakeTodayOverride.isNotEmpty) {
    try {
      final parsed = DateKey.parse(fakeTodayOverride.trim());
      return DateTime(
        parsed.year,
        parsed.month,
        parsed.day,
        realNow.hour,
        realNow.minute,
        realNow.second,
      );
    } catch (_) {
      // Fall back to real clock if FAKE_TODAY is malformed.
    }
  }
  return realNow;
}

/// Single source of truth for the current time across the app (Section 11.1).
final clockProvider = Provider<Clock>(
  (ref) => () => resolveClockNow(
    isDebugMode: kDebugMode,
    fakeTodayOverride: AppConfig.fakeToday,
  ),
);

/// Reactive notifier exposing today's ISO date key (`YYYY-MM-DD`) derived solely
/// from [clockProvider]. Automatically updates at local midnight via a timer
/// and whenever [refresh] is invoked (e.g., on `AppLifecycleState.resumed`).
class TodayDateNotifier extends Notifier<String> {
  Timer? _midnightTimer;

  @override
  String build() {
    ref.onDispose(() {
      _midnightTimer?.cancel();
      _midnightTimer = null;
    });
    final now = ref.watch(clockProvider)();
    _scheduleMidnightRollover(now);
    return DateKey.fromDateTime(now);
  }

  /// Re-evaluates [clockProvider] and updates [state] if the calendar day has
  /// changed, then reschedules the midnight timer.
  void refresh() {
    final now = ref.read(clockProvider)();
    final nextKey = DateKey.fromDateTime(now);
    if (nextKey != state) {
      state = nextKey;
    }
    _scheduleMidnightRollover(now);
  }

  void _scheduleMidnightRollover(DateTime now) {
    _midnightTimer?.cancel();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    var delay = nextMidnight.difference(now) + const Duration(milliseconds: 50);
    if (delay < const Duration(seconds: 1)) {
      delay = const Duration(seconds: 1);
    }
    _midnightTimer = Timer(delay, refresh);
  }
}

/// Today's ISO date key (`YYYY-MM-DD`), derived solely from [clockProvider] and
/// refreshed across midnight and app-resume boundaries.
final todayDateKeyProvider = NotifierProvider<TodayDateNotifier, String>(
  TodayDateNotifier.new,
);
