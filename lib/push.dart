import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'dart_log.dart';
import 'notify.dart';
import 'update_check.dart' show kAppVersion;

/// Real push: a message the project sends to this phone through FCM.
///
/// Everything here is Android only. Windows has no FCM, and the news that
/// reaches a desktop is the local toast notify.dart raises.
///
/// Three states, one place: a message that arrives while the app is open is
/// drawn by the app itself (Android shows nothing for a foreground message), a
/// message that arrives while it is in the background is drawn by Android, and
/// a message that arrives while it is closed is drawn by Android and its tap
/// starts the app with the payload. The tap always ends in routePayload, the
/// same router the local notifications use.

const String kPushChannelId = 'ms_push';
const String kPushChannelName = 'رسائل M.Shaban';
const String kPushChannelDesc = 'رسالة من محمد شعبان';

const AndroidNotificationChannel kPushChannel = AndroidNotificationChannel(
  kPushChannelId,
  kPushChannelName,
  description: kPushChannelDesc,
  importance: Importance.high,
  playSound: true,
  enableVibration: true,
  showBadge: true,
);

const AndroidNotificationDetails kPushDetails = AndroidNotificationDetails(
  kPushChannelId,
  kPushChannelName,
  channelDescription: kPushChannelDesc,
  icon: kNotificationIcon,
  importance: Importance.high,
  priority: Priority.high,
  playSound: true,
  enableVibration: true,
);

final FlutterLocalNotificationsPlugin _local =
    FlutterLocalNotificationsPlugin();

/// One token document, written where the sender can read every device.
///
/// The document id is the token itself: the sender needs the list, and a
/// device that is reinstalled gets a new token and a new document. The fields
/// are what the sender needs to prune it - platform, the app version that
/// registered it, and when it was last seen.
String tokenDocUrl(String token) =>
    'https://firestore.googleapis.com/v1/projects/mshaban-app/databases/'
    '(default)/documents/tokens/$token';

Map<String, dynamic> tokenDocBody({
  required String token,
  required String? uid,
  required String? email,
  required String appVersion,
  required DateTime seen,
}) =>
    {
      'fields': {
        'token': {'stringValue': token},
        'platform': {'stringValue': 'android'},
        'appVersion': {'stringValue': appVersion},
        'lastSeen': {'timestampValue': seen.toUtc().toIso8601String()},
        if (uid != null && uid.isNotEmpty) 'uid': {'stringValue': uid},
        if (email != null && email.isNotEmpty) 'email': {'stringValue': email},
      },
    };

const String _tokenMask = 'updateMask.fieldPaths=token'
    '&updateMask.fieldPaths=platform'
    '&updateMask.fieldPaths=appVersion'
    '&updateMask.fieldPaths=lastSeen'
    '&updateMask.fieldPaths=uid'
    '&updateMask.fieldPaths=email';

/// Writes this device's token against the student. Returns the HTTP status, or
/// null when there was nothing to do.
Future<int?> writeToken({
  required String token,
  required String? idToken,
  required String? uid,
  required String? email,
}) async {
  if (idToken == null || idToken.isEmpty) return null;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request =
        await client.patchUrl(Uri.parse('${tokenDocUrl(token)}?$_tokenMask'));
    request.headers.contentType = ContentType.json;
    request.headers.set('Authorization', 'Bearer $idToken');
    request.write(jsonEncode(tokenDocBody(
      token: token,
      uid: uid,
      email: email,
      appVersion: kAppVersion,
      seen: DateTime.now(),
    )));
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  } catch (e) {
    DartLog.line('dart: push token write failed: $e');
    return null;
  } finally {
    client.close(force: true);
  }
}

/// Takes the token back when the student signs out: a phone that is no longer
/// signed in must stop receiving that account's messages.
Future<void> deleteToken(String token, String? idToken) async {
  if (idToken == null || idToken.isEmpty) return;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.deleteUrl(Uri.parse(tokenDocUrl(token)));
    request.headers.set('Authorization', 'Bearer $idToken');
    final response = await request.close();
    await response.drain<void>();
  } catch (e) {
    DartLog.line('dart: push token delete failed: $e');
  } finally {
    client.close(force: true);
  }
}

/// What the app does with a message in any state.
void _handle(RemoteMessage m, {required bool fromTap}) {
  final payload = m.data['route'];
  if (fromTap) {
    if (payload is String && payload.isNotEmpty) {
      final handler = onNotificationTap;
      if (handler != null) handler(payload);
    }
    return;
  }
  // Foreground: Android draws nothing for a message the app is already showing,
  // so the app draws it on the push channel itself.
  final title = m.notification?.title ?? (m.data['title'] as String? ?? '');
  final body = m.notification?.body ?? (m.data['body'] as String? ?? '');
  if (title.isEmpty && body.isEmpty) return;
  _local.show(
    id: (m.messageId ?? '').hashCode & 0x7fffffff,
    title: title,
    body: body,
    notificationDetails: const NotificationDetails(android: kPushDetails),
    payload: payload is String ? payload : null,
  );
}

/// The background isolate's entry point. A message that arrives while the app
/// is closed comes here, and it has to set up its own plugins first.
@pragma('vm:entry-point')
Future<void> pushBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  await initNotifications();
  await _local.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings(kNotificationIcon),
    ),
  );
  final impl = _local.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await impl?.createNotificationChannel(kPushChannel);
  await _local.show(
    id: (message.messageId ?? '').hashCode & 0x7fffffff,
    title: message.notification?.title ?? '',
    body: message.notification?.body ?? '',
    notificationDetails: const NotificationDetails(android: kPushDetails),
    payload: message.data['route'] as String?,
  );
}

/// Sets push up and registers this device. Called once, after the account is
/// known, so the token is written against the right student.
Future<void> startPush({
  required String? uid,
  required String? email,
  required Future<String?> Function() idToken,
}) async {
  if (!Platform.isAndroid) return;
  try {
    await Firebase.initializeApp();
  } catch (e) {
    DartLog.line('dart: push init failed: $e');
    return;
  }
  try {
    final messaging = FirebaseMessaging.instance;
    // The permission path is the app's own: the system dialog first, and the
    // bell's row is the way back when it was refused.
    await askNotifications();
    await messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
    FirebaseMessaging.onBackgroundMessage(pushBackgroundHandler);
    FirebaseMessaging.onMessage.listen((m) => _handle(m, fromTap: false));
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _handle(m, fromTap: true));
    // A tap that started the app from cold: the message is waiting here.
    final initial = await messaging.getInitialMessage();
    if (initial != null) _handle(initial, fromTap: true);

    final token = await messaging.getToken();
    if (token != null && token.isNotEmpty) {
      final status = await writeToken(
        token: token,
        idToken: await idToken(),
        uid: uid,
        email: email,
      );
      DartLog.line('dart: push token written ($status)');
    }
    // FCM rotates a token on reinstall, restore, or on its own. The document
    // follows, so a device never goes silent without saying so.
    messaging.onTokenRefresh.listen((fresh) async {
      await writeToken(
        token: fresh,
        idToken: await idToken(),
        uid: uid,
        email: email,
      );
    });
  } catch (e) {
    DartLog.line('dart: push setup failed: $e');
  }
}

/// Signs this device out of push.
Future<void> stopPush({required Future<String?> Function() idToken}) async {
  if (!Platform.isAndroid) return;
  try {
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null && token.isNotEmpty) {
      await deleteToken(token, await idToken());
    }
    await FirebaseMessaging.instance.deleteToken();
  } catch (e) {
    DartLog.line('dart: push sign-out failed: $e');
  }
}
