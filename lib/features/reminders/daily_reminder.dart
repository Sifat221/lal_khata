import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../core/config/platform_capabilities.dart';
import '../../core/utils/app_clock.dart';

const int kDailyReminderNotificationId = 1001;
const String kReminderEnabledPrefsKey = 'lal_khata_reminder_enabled';
const String kReminderHourPrefsKey = 'lal_khata_reminder_hour';
const String kReminderMinutePrefsKey = 'lal_khata_reminder_minute';

/// Abstraction over `flutter_local_notifications` for reliable daily scheduling
/// and clean unit/widget testing.
abstract interface class DailyReminderGateway {
  Future<bool> requestPermission();

  Future<void> scheduleDaily({
    required int hour,
    required int minute,
    required String title,
    required String body,
    String channelName = 'Daily Reminder',
    String channelDescription = 'Daily reminder notification',
  });

  Future<void> cancel();
}

class LocalNotificationReminderGateway implements DailyReminderGateway {
  LocalNotificationReminderGateway({
    FlutterLocalNotificationsPlugin? plugin,
    this.clock,
  }) : _injectedPlugin = plugin;

  final FlutterLocalNotificationsPlugin? _injectedPlugin;
  FlutterLocalNotificationsPlugin? _lazyPlugin;
  final Clock? clock;
  bool _initialized = false;
  static bool _tzInitialized = false;

  FlutterLocalNotificationsPlugin get _instance =>
      _injectedPlugin ?? (_lazyPlugin ??= FlutterLocalNotificationsPlugin());

  void _ensureTimeZone() {
    if (_tzInitialized) return;
    tz_data.initializeTimeZones();
    final now = clock?.call() ?? resolveClockNow(
      isDebugMode: false,
      fakeTodayOverride: '',
    );
    final offsetMs = now.timeZoneOffset.inMilliseconds;
    // Prefer Asia/Dhaka for UTC+06:00 (Bangladesh), otherwise match local offset.
    tz.Location? matched;
    if (offsetMs == const Duration(hours: 6).inMilliseconds) {
      matched = tz.timeZoneDatabase.locations['Asia/Dhaka'];
    }
    if (matched == null) {
      for (final loc in tz.timeZoneDatabase.locations.values) {
        if (loc.currentTimeZone.offset == offsetMs) {
          matched = loc;
          break;
        }
      }
    }
    tz.setLocalLocation(matched ?? tz.UTC);
    _tzInitialized = true;
  }

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    _ensureTimeZone();
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
      macOS: darwinInit,
    );
    await _instance.initialize(settings);
    _initialized = true;
  }

  @override
  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    try {
      await _ensureInitialized();
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _instance
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final granted = await androidPlugin?.requestNotificationsPermission();
        return granted ?? true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = _instance
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        final granted = await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> scheduleDaily({
    required int hour,
    required int minute,
    required String title,
    required String body,
    String channelName = 'Daily Reminder',
    String channelDescription = 'Daily reminder notification',
  }) async {
    if (kIsWeb) return;
    await _ensureInitialized();

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'lal_khata_daily_reminder',
        channelName,
        channelDescription: channelDescription,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: const DarwinNotificationDetails(),
    );

    await _instance.zonedSchedule(
      kDailyReminderNotificationId,
      title,
      body,
      scheduled,
      details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  @override
  Future<void> cancel() async {
    if (kIsWeb) return;
    try {
      await _ensureInitialized();
      await _instance.cancel(kDailyReminderNotificationId);
    } catch (_) {
      // Ignore cancel errors on unsupported platforms/test harnesses.
    }
  }
}

@immutable
class DailyReminderState {
  const DailyReminderState({
    this.enabled = false,
    this.hour = 21, // Default: ৯:০০ রাত
    this.minute = 0,
  });

  final bool enabled;
  final int hour;
  final int minute;

  DailyReminderState copyWith({bool? enabled, int? hour, int? minute}) {
    return DailyReminderState(
      enabled: enabled ?? this.enabled,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
    );
  }
}

final dailyReminderGatewayProvider = Provider<DailyReminderGateway>((ref) {
  return LocalNotificationReminderGateway(clock: ref.watch(clockProvider));
});

class DailyReminderNotifier extends Notifier<DailyReminderState> {
  @override
  DailyReminderState build() {
    final caps = ref.watch(platformCapabilitiesProvider);
    if (!caps.supportsDailyReminder) {
      return const DailyReminderState();
    }
    unawaited(_load());
    return const DailyReminderState();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool(kReminderEnabledPrefsKey) ?? false;
      final hour = prefs.getInt(kReminderHourPrefsKey) ?? 21;
      final minute = prefs.getInt(kReminderMinutePrefsKey) ?? 0;
      state = DailyReminderState(enabled: enabled, hour: hour, minute: minute);
    } catch (_) {
      // Keep defaults if prefs unavailable.
    }
  }

  Future<void> _save(DailyReminderState next) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(kReminderEnabledPrefsKey, next.enabled);
      await prefs.setInt(kReminderHourPrefsKey, next.hour);
      await prefs.setInt(kReminderMinutePrefsKey, next.minute);
    } catch (_) {}
  }

  /// Turns daily reminder ON (requesting notification permission first) or OFF.
  Future<bool> setEnabled(
    bool next, {
    required String title,
    required String body,
    String channelName = 'Daily Reminder',
    String channelDescription = 'Daily reminder notification',
  }) async {
    if (!ref.read(platformCapabilitiesProvider).supportsDailyReminder) {
      return false;
    }
    final gateway = ref.read(dailyReminderGatewayProvider);
    if (!next) {
      await gateway.cancel();
      final updated = state.copyWith(enabled: false);
      state = updated;
      await _save(updated);
      return true;
    }

    final permitted = await gateway.requestPermission();
    if (!permitted) {
      return false;
    }

    await gateway.scheduleDaily(
      hour: state.hour,
      minute: state.minute,
      title: title,
      body: body,
      channelName: channelName,
      channelDescription: channelDescription,
    );
    final updated = state.copyWith(enabled: true);
    state = updated;
    await _save(updated);
    return true;
  }

  Future<void> setTime({
    required int hour,
    required int minute,
    required String title,
    required String body,
    String channelName = 'Daily Reminder',
    String channelDescription = 'Daily reminder notification',
  }) async {
    if (!ref.read(platformCapabilitiesProvider).supportsDailyReminder) return;
    final updated = state.copyWith(hour: hour, minute: minute);
    state = updated;
    await _save(updated);
    if (updated.enabled) {
      await ref
          .read(dailyReminderGatewayProvider)
          .scheduleDaily(
            hour: hour,
            minute: minute,
            title: title,
            body: body,
            channelName: channelName,
            channelDescription: channelDescription,
          );
    }
  }

  Future<void> disableSilently() async {
    if (!ref.read(platformCapabilitiesProvider).supportsDailyReminder) return;
    await ref.read(dailyReminderGatewayProvider).cancel();
    final updated = state.copyWith(enabled: false);
    state = updated;
    await _save(updated);
  }
}

final dailyReminderProvider =
    NotifierProvider<DailyReminderNotifier, DailyReminderState>(
      DailyReminderNotifier.new,
    );
