import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/chat/live_chat_screen.dart';
import '../main.dart' show navigatorKey;
import 'api.dart';
import 'firebase_options.dart';
import 'notifications.dart';

/// Android channel for server pushes. The website sends with the same id (lib/fcm-server.ts).
const pushChannelId = 'dw_alerts';

/// Instant push notifications through Firebase Cloud Messaging, like WhatsApp: they arrive within
/// seconds even when the app is closed, show in the notification bar and as a dot/number on the
/// app icon, and open the right screen when tapped. The 15-minute background check
/// (lib/core/notifications.dart) stays as a backup and stops showing duplicates while this works.
class AppPush {
  AppPush._();

  static bool _started = false;
  static String? _token;

  /// After sign-in (idempotent). Never throws: push is a bonus.
  static Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: firebaseAndroidOptions);
      await _createChannel();
      final fm = FirebaseMessaging.instance;
      await fm.setAutoInitEnabled(true);

      AppNotifications.onTap = openPath;
      // Open app: Android does not draw FCM notifications itself, so show it here.
      FirebaseMessaging.onMessage.listen(_showForeground);
      // Tapped while the app was in the background.
      FirebaseMessaging.onMessageOpenedApp.listen((m) => openPath(m.data['url'] as String?));
      // Tapped while the app was closed: it starts from the notification.
      final initial = await fm.getInitialMessage();
      if (initial != null) openPath(initial.data['url'] as String?);

      fm.onTokenRefresh.listen((t) => unawaited(_register(t)));
      final token = await fm.getToken();
      if (token != null) await _register(token);
    } catch (_) {
      _started = false; // try again next time the home screen opens
      await _setActive(false);
    }
  }

  static Future<void> _register(String token) async {
    _token = token;
    var enabled = false;
    try {
      final info = await PackageInfo.fromPlatform();
      final res = await ApiClient.instance.post('/api/app/push-token', {'token': token, 'appVersion': info.version});
      enabled = res['enabled'] == true;
    } catch (_) {
      enabled = false;
    }
    await _setActive(enabled);
  }

  static Future<void> _setActive(bool on) async {
    try {
      await (await SharedPreferences.getInstance()).setBool(AppNotifications.pushActiveKey, on);
    } catch (_) {}
  }

  /// Sign-out on this phone: the server stops sending to it, and the token is replaced so a
  /// stale copy can never reach the next player who signs in here. Call BEFORE clearing the session.
  static Future<void> signOut() async {
    final token = _token;
    _token = null;
    _started = false;
    await _setActive(false);
    try {
      if (token != null) await ApiClient.instance.delete('/api/app/push-token', {'token': token}).timeout(const Duration(seconds: 5));
    } catch (_) {}
    try {
      if (Firebase.apps.isNotEmpty) await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  static Future<void> _createChannel() async {
    final plugin = await AppNotifications.plugin();
    await plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(
          const AndroidNotificationChannel(
            pushChannelId,
            'Messages & updates',
            description: 'Agent replies, request approvals, rewards and offers',
            importance: Importance.high,
            showBadge: true,
          ),
        );
  }

  static Future<void> _showForeground(RemoteMessage m) async {
    final n = m.notification;
    if (n == null) return;
    try {
      final plugin = await AppNotifications.plugin();
      final tag = m.data['tag'] as String?;
      await plugin.show(
        (tag ?? m.messageId ?? '${DateTime.now().millisecondsSinceEpoch}').hashCode & 0x7fffffff,
        n.title,
        n.body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            pushChannelId,
            'Messages & updates',
            channelDescription: 'Agent replies, request approvals, rewards and offers',
            importance: Importance.high,
            priority: Priority.high,
            color: const Color(0xFFF5C451),
            tag: tag,
            styleInformation: BigTextStyleInformation(n.body ?? ''),
          ),
        ),
        payload: m.data['url'] as String?,
      );
    } catch (_) {}
  }

  /// Opens the screen a notification points at. Chat pushes open Live Chat; anything else just
  /// brings the app to its home screen.
  static void openPath(String? path) {
    if (!isChatPath(path)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      navigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => const LiveChatScreen()));
    });
  }
}

/// "/?chat=help" or "/?chat=support" (lib/push-messages.ts on the website).
bool isChatPath(String? path) {
  if (path == null || path.isEmpty) return false;
  final uri = Uri.tryParse(path);
  return uri != null && uri.queryParameters.containsKey('chat');
}
