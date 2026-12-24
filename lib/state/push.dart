import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../api/client.dart';
import '../firebase_options.dart';

/// Push notifications from the server (backend app/account/push.py), through Firebase Cloud
/// Messaging: a child reached the parent's goal, finished a parent's challenge, the week's league
/// results. The device's token is sent after sign-in and removed on sign-out. Any failure is silent:
/// the app works the same without push.
class PushService {
  static bool _ready = false;
  static String? _token;
  static StreamSubscription<String>? _refresh;
  static void Function(String route)? _open;

  static final _local = FlutterLocalNotificationsPlugin();
  static const _channel = AndroidNotificationDetails(
    'family',
    'Tin cho phụ huynh',
    channelDescription: 'Con đạt mục tiêu, xong thử thách, kết quả giải đấu tuần',
    importance: Importance.high,
  );

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  /// Where a tap on a notification goes.
  static String routeFor(Map<String, dynamic> data) => switch (data['kind']) {
    'league' => '/vui-choi',
    _ => '/phu-huynh',
  };

  static Future<bool> _init() async {
    final options = firebaseOptions;
    if (!_supported || options == null) return false;
    if (_ready) return true;
    await Firebase.initializeApp(options: options);
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _local.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      );
    }
    final fm = FirebaseMessaging.instance;
    // iOS shows the banner while the app is open too; Android needs a local notification for that.
    await fm.setForegroundNotificationPresentationOptions(alert: true, badge: true, sound: true);
    FirebaseMessaging.onMessage.listen(_foreground);
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _open?.call(routeFor(m.data)));
    final first = await fm.getInitialMessage();
    if (first != null) Future.delayed(const Duration(seconds: 1), () => _open?.call(routeFor(first.data)));
    _ready = true;
    return true;
  }

  static Future<void> _foreground(RemoteMessage m) async {
    final n = m.notification;
    if (n == null || defaultTargetPlatform != TargetPlatform.android) return;
    await _local.show(
      id: m.hashCode & 0x7fffffff,
      title: n.title,
      body: n.body,
      notificationDetails: const NotificationDetails(android: _channel),
    );
  }

  /// After sign-in (and at each start while signed in): asks permission once, sends the token.
  static Future<void> register(ApiClient api, {void Function(String route)? open}) async {
    _open = open ?? _open;
    try {
      if (!await _init()) return;
      final fm = FirebaseMessaging.instance;
      final perm = await fm.requestPermission(alert: true, badge: true, sound: true);
      if (perm.authorizationStatus == AuthorizationStatus.denied) return;
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        // The APNs token comes a moment after permission; FCM has no token without it.
        for (var i = 0; i < 10 && await fm.getAPNSToken() == null; i++) {
          await Future.delayed(const Duration(milliseconds: 500));
        }
      }
      // The FCM token the server sends to (backend push.py, message.token). firebase_messaging 17
      // also offers opt-in registration by installation ID, which turns the token API off.
      // ignore: deprecated_member_use
      final token = await fm.getToken();
      if (token == null) return;
      _token = token;
      await api.addPushDevice(token, defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android');
      await _refresh?.cancel();
      // ignore: deprecated_member_use
      _refresh = fm.onTokenRefresh.listen((t) async {
        _token = t;
        try {
          await api.addPushDevice(t, defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android');
        } catch (e) {
          debugPrint('push: $e');
        }
      });
    } catch (e) {
      debugPrint('push: $e');
    }
  }

  /// Before sign-out: this device stops getting the family's notifications.
  static Future<void> unregister(ApiClient api) async {
    final token = _token;
    if (token == null) return;
    try {
      await _refresh?.cancel();
      _refresh = null;
      await api.removePushDevice(token);
      _token = null;
    } catch (e) {
      debugPrint('push: $e');
    }
  }
}
