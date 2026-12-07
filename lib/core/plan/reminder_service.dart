import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Daily study reminder. Uses only the standard notification permission:
/// no exact-alarm permission, the OS may shift delivery by a few minutes.
/// Every call is best-effort and never throws, so tests and unsupported
/// platforms are safe.
class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  static const int _id = 4101;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Permission is asked explicitly from the plan page, not at launch.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  /// Asks the user for notification permission (runtime prompt).
  /// Returns true when notifications are allowed.
  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    try {
      await _init();
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        return await android.requestNotificationsPermission() ?? false;
      }
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (ios != null) {
        return await ios.requestPermissions(
              alert: true,
              badge: false,
              sound: true,
            ) ??
            false;
      }
    } catch (_) {}
    return false;
  }

  /// Schedules one notification every day at [hour]:[minute] local time.
  Future<bool> schedule({
    required int hour,
    required int minute,
    required String title,
    required String body,
    required String channelName,
  }) async {
    if (kIsWeb) return false;
    try {
      await _init();
      final now = tz.TZDateTime.now(tz.local);
      var first = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        hour,
        minute,
      );
      if (!first.isAfter(now)) first = first.add(const Duration(days: 1));
      await _plugin.zonedSchedule(
        id: _id,
        title: title,
        body: body,
        scheduledDate: first,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'study_reminder',
            channelName,
            importance: Importance.defaultImportance,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancel() async {
    if (kIsWeb) return;
    try {
      await _init();
      await _plugin.cancel(id: _id);
    } catch (_) {}
  }
}
