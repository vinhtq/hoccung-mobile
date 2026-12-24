import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../api/client.dart';

/// Daily reminders a parent turned on (backend GET /v1/reminders): scheduled on the iPad itself, no
/// push server. Replaced each time a learner's area opens; cleared in the parent area, so one child's
/// reminders don't stay on a shared tablet.
class ReminderService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static bool _asked = false;

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  static Future<bool> _init() async {
    if (!_supported) return false;
    if (_ready) return true;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // The permission is asked only once a parent turned reminders on (see sync).
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
    return true;
  }

  static Future<void> _ask() async {
    if (_asked) return;
    _asked = true;
    await _plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, sound: true);
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'reminders',
      'Nhắc học',
      channelDescription: 'Nhắc ôn bài mỗi ngày (bố mẹ bật trong hồ sơ của con)',
      importance: Importance.defaultImportance,
    ),
    iOS: DarwinNotificationDetails(),
  );

  /// Fetches the learner's reminders and schedules them; any failure is silent (it's a nicety).
  static Future<void> sync(ApiClient api) async {
    try {
      if (!await _init()) return;
      final r = await api.reminders();
      await _plugin.cancelAll();
      if (!r.on || r.items.isEmpty) return;
      await _ask();
      for (final (i, item) in r.items.indexed) {
        await _plugin.zonedSchedule(
          id: i + 1,
          scheduledDate: tz.TZDateTime.from(item.at, tz.UTC),
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: item.title,
          body: item.body,
        );
      }
    } catch (e) {
      debugPrint('reminders: $e');
    }
  }

  static Future<void> clear() async {
    try {
      if (await _init()) await _plugin.cancelAll();
    } catch (e) {
      debugPrint('reminders: $e');
    }
  }
}
