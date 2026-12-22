import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:url_launcher/url_launcher.dart';

import 'dart_log.dart';

/// The phone's own notifications: one channel for news about the app, and the
/// permission ask that Android 13 and later require before anything can be
/// posted. Nothing here talks to a server - these are local notifications,
/// raised by the app itself when its own check finds something new.

/// The universal APK, the file the download page serves under a fixed name.
const String kApkDownloadUrl =
    'https://github.com/engmshabankfs-create/M.Shaban-App/releases/download/'
    'apk-latest/M.Shaban.apk';

const String kNewsChannelId = 'ms_news';
const String kNewsChannelName = 'أخبار M.Shaban';
const String kNewsChannelDesc = 'نسخة جديدة من التطبيق أو أداة جديدة';

final FlutterLocalNotificationsPlugin _plugin =
    FlutterLocalNotificationsPlugin();

bool _ready = false;

/// Sets up the channel. Safe to call more than once, and safe in the
/// background isolate the periodic check runs in.
Future<void> initNotifications() async {
  if (!Platform.isAndroid || _ready) return;
  const android = AndroidInitializationSettings('@mipmap/ic_launcher');
  try {
    await _plugin.initialize(
      settings: const InitializationSettings(android: android),
      // A tap on the update notice goes straight to the file. That way a new
      // version can be installed from the phone's notification shade even if
      // the app itself never opens.
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == 'update') {
          launchUrl(
            Uri.parse(kApkDownloadUrl),
            mode: LaunchMode.externalApplication,
          ).catchError((_) => false);
        }
      },
    );
    _ready = true;
  } catch (e) {
    // A phone that refuses the setup simply gets no notifications, and the
    // app keeps working exactly as before - but the reason is written down,
    // because a silent failure here is a notification nobody ever sees.
    DartLog.line('dart: notifications init failed: $e');
  }
}

/// Whether the app may post a notification right now.
Future<bool> notificationsAllowed() async {
  if (!Platform.isAndroid) return false;
  await initNotifications();
  try {
    final impl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final enabled = await impl?.areNotificationsEnabled();
    return enabled ?? false;
  } catch (_) {
    return false;
  }
}

/// Asks Android for the permission, once, when the person agrees to it.
Future<bool> askNotifications() async {
  if (!Platform.isAndroid) return false;
  await initNotifications();
  try {
    final impl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final granted = await impl?.requestNotificationsPermission();
    return granted ?? false;
  } catch (_) {
    return false;
  }
}

/// One notification, on the app's own channel. Silently does nothing when the
/// permission is off - the in-app notice still carries the same news.
Future<void> showNews({
  required int id,
  required String title,
  required String body,
  String? payload,
}) async {
  if (!Platform.isAndroid) return;
  await initNotifications();
  const details = NotificationDetails(
    android: AndroidNotificationDetails(
      kNewsChannelId,
      kNewsChannelName,
      channelDescription: kNewsChannelDesc,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    ),
  );
  try {
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  } catch (e) {
    DartLog.line('dart: notification $id was not shown: $e');
  }
}
