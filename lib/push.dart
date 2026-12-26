import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_scope.dart';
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

/// Called for a message that arrives while the app is open, so the bell can
/// carry it too. The background isolate cannot reach the app's list, so it
/// leaves the message in a device-level queue that the next start drains.
void Function(String title, String body, String? route, String? noticeId)?
    onPushNotice;

/// A tap that arrived before the app had anywhere to put it.
///
/// `getInitialMessage` answers once, and it can answer before the screen that
/// handles a tap exists: the app starts, push setup runs, and only later does
/// the shell build. When that happens the payload waits here instead of being
/// dropped, and the shell asks for it on its first frame.
String? _tapBeforeShell;

/// The tap that started this app, if the shell was not up in time. Read once.
String? takePushTapPayload() {
  final p = _tapBeforeShell;
  _tapBeforeShell = null;
  return p;
}

/// The tap payload for a message. The route is what decides the screen; the
/// id is which notice, so a tap can land on that one message inside the list.
String? pushPayload(Map<String, dynamic> data) {
  final route = data['route'];
  if (route is! String || route.isEmpty) return null;
  final id = data['notice_id'];
  if (route == 'notices' && id is String && id.isNotEmpty) {
    return 'notices:$id';
  }
  return route;
}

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

/// How this device's token stands, as the app can actually see it.
///
/// A student whose token was never stored gets no push at all, and nothing in
/// the app used to say so: the write's result went to a Windows-only log line
/// and stopped there. The result is kept now, on the device, and shown.
///
/// `noaccount` is not a failure - it is a device with no session, which is the
/// normal state before sign-in and after sign-out, and it reads differently on
/// screen so a student who signed out does not think push is broken.
enum PushWrite { ok, denied, noaccount, error }

/// The one place a write's result becomes a state, kept pure so the outcomes
/// can be tested without a phone.
PushWrite pushOutcome(int? status, {required bool hadAccount}) {
  if (!hadAccount) return PushWrite.noaccount;
  if (status == null) return PushWrite.error;
  if (status >= 200 && status < 300) return PushWrite.ok;
  if (status == 401 || status == 403) return PushWrite.denied;
  return PushWrite.error;
}

String pushWriteWord(PushWrite w) {
  switch (w) {
    case PushWrite.ok:
      return 'ok';
    case PushWrite.denied:
      return 'denied';
    case PushWrite.noaccount:
      return 'noaccount';
    case PushWrite.error:
      return 'error';
  }
}

PushWrite pushWriteFromWord(String w) {
  switch (w) {
    case 'ok':
      return PushWrite.ok;
    case 'denied':
      return PushWrite.denied;
    case 'noaccount':
      return PushWrite.noaccount;
    default:
      return PushWrite.error;
  }
}

/// Both keys are facts about the device, not the account: the state has to
/// outlive the account it describes, and the sign-out marker has to be
/// readable after the account is gone.
const String kPushStateKey = 'ms_push_state';
const String kPushPendingKey = 'ms_push_pending';
const String kPushSignOutKey = 'ms_push_signout';

class PushRecord {
  const PushRecord(this.state, this.at, [this.detail = '']);
  final PushWrite state;
  final DateTime at;

  /// Why, in the app's own words, when there is a why. Never a secret: it is
  /// an exception's message about the push setup, and it is what turns the row
  /// from "not registered" into "not registered because of this".
  final String detail;
}

Future<void> recordPushState(PushWrite w, {String? detail}) async {
  try {
    // The reason is the exception's own words, and nothing else: newlines and
    // the storage separator are flattened, anything shaped like an email
    // address or a Google API key is replaced, and the whole thing is capped.
    final why = (detail ?? '')
        .replaceAll(RegExp(r'[\r\n|]+'), ' ')
        .replaceAll(RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+'), '(email)')
        .replaceAll(RegExp(r'AIza[0-9A-Za-z_\-]{35}'), '(key)')
        .trim();
    final cut = why.length > 140 ? why.substring(0, 140) : why;
    await AccountScope.setDeviceString(kPushStateKey,
        '${pushWriteWord(w)}|${DateTime.now().millisecondsSinceEpoch}|$cut');
  } catch (_) {
    // A state that cannot be stored is not worth failing the app over.
  }
}

Future<PushRecord?> readPushState() async {
  try {
    final raw = await AccountScope.getDeviceString(kPushStateKey);
    if (raw == null || raw.isEmpty) return null;
    final parts = raw.split('|');
    final millis = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;
    final detail = parts.length > 2 ? parts.sublist(2).join('|') : '';
    return PushRecord(
      pushWriteFromWord(parts.first),
      DateTime.fromMillisecondsSinceEpoch(millis),
      detail,
    );
  } catch (_) {
    return null;
  }
}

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

/// Takes the token document back when the student signs out: a phone that is
/// no longer signed in must stop receiving that account's messages.
///
/// The status comes back because the caller has to know whether the document
/// is really gone: a delete that silently did nothing leaves a token behind
/// that the sender keeps writing to.
Future<int?> deleteTokenDoc(String token, String? idToken) async {
  if (idToken == null || idToken.isEmpty) return null;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.deleteUrl(Uri.parse(tokenDocUrl(token)));
    request.headers.set('Authorization', 'Bearer $idToken');
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  } catch (e) {
    DartLog.line('dart: push token delete failed: $e');
    return null;
  } finally {
    client.close(force: true);
  }
}

/// Whether this message is the student app's at all.
///
/// Both apps share one Firebase project and one sender. On 26 Dec a staff
/// release (staff-latest) was published and the sender pushed it to every
/// student device: the student app listed «M.Shaban Staff 1.8.3 / staff-latest»
/// in its notifications. The sender now stamps every message with the app it
/// is for, and anything stamped otherwise is dropped here, whatever the sender
/// does next.
bool _forStudentApp(RemoteMessage m) {
  final app = m.data['app'];
  if (app is! String || app.isEmpty) return true;
  return app == 'student';
}

/// Leaves one line for the bell, for the next start to collect.
Future<void> _rememberPush(RemoteMessage m) async {
  if (!_forStudentApp(m)) {
    DartLog.line('dart: push for another app ignored (${m.data['app']})');
    return;
  }
  final title = m.notification?.title ?? (m.data['title'] as String? ?? '');
  final body = m.notification?.body ?? (m.data['body'] as String? ?? '');
  if (title.isEmpty && body.isEmpty) return;
  try {
    final prefs = await SharedPreferences.getInstance();
    // The release itself sends the push, and Android draws it. This device has
    // now been told about that version, so the app's own check must stay quiet
    // about it - that second notification ten minutes later was this one.
    final announced = m.data['version'];
    if (m.data['route'] == 'update' &&
        announced is String &&
        announced.isNotEmpty) {
      await prefs.setString('ms_news_version', announced);
      DartLog.line('dart: push announced $announced, the local check stays quiet');
    }
    final list = prefs.getStringList(kPushPendingKey) ?? <String>[];
    // The admin screen's message carries its own id, and the same message can
    // arrive twice when a run is retried: one id means one row in the bell.
    final noticeId = m.data['notice_id'];
    list.add(jsonEncode(<String, String?>{
      'id': (noticeId is String && noticeId.isNotEmpty)
          ? noticeId
          : 'push-${m.messageId ?? DateTime.now().millisecondsSinceEpoch}',
      'title': title,
      'body': body,
      'route': m.data['route'],
    }));
    while (list.length > 20) {
      list.removeAt(0);
    }
    await prefs.setStringList(kPushPendingKey, list);
  } catch (e) {
    DartLog.line('dart: push notice not queued: $e');
  }
}

/// What the app does with a message in any state.
void _handle(RemoteMessage m, {required bool fromTap}) {
  if (!_forStudentApp(m)) {
    DartLog.line('dart: push for another app ignored (${m.data['app']})');
    return;
  }
  final payload = pushPayload(m.data);
  final noticeId = m.data['notice_id'] is String
      ? m.data['notice_id'] as String
      : null;
  if (fromTap) {
    if (payload != null && payload.isNotEmpty) {
      final handler = onNotificationTap;
      if (handler != null) {
        handler(payload);
      } else {
        // Nothing is listening yet: keep it for the first frame.
        _tapBeforeShell = payload;
      }
    }
    return;
  }
  // Foreground: Android draws nothing for a message the app is already showing,
  // so the app draws it on the push channel itself.
  final title = m.notification?.title ?? (m.data['title'] as String? ?? '');
  final body = m.notification?.body ?? (m.data['body'] as String? ?? '');
  if (title.isEmpty && body.isEmpty) return;
  final tell = onPushNotice;
  if (tell != null) tell(title, body, payload, noticeId);
  _local.show(
    id: (m.messageId ?? '').hashCode & 0x7fffffff,
    title: title,
    body: body,
    notificationDetails: const NotificationDetails(android: kPushDetails),
    payload: payload,
  );
}

/// The background isolate's entry point. A message that arrives while the app
/// is closed comes here, and it has to set up its own plugins first.
@pragma('vm:entry-point')
Future<void> pushBackgroundHandler(RemoteMessage message) async {
  // This isolate is a second Dart engine with no plugins behind it. Without
  // this line SharedPreferences throws MissingPluginException, the write below
  // is swallowed by its own catch, and the message never reaches the bell -
  // which is exactly what a notice that arrived while the app was closed did.
  DartPluginRegistrant.ensureInitialized();
  // The bell has to know about this message even when Android draws it, and
  // this isolate has no app to tell: the line waits in a device-level queue and
  // the next start moves it into the account's own list.
  await _rememberPush(message);
  // A message that carries a notification block is already drawn by Android
  // itself, and drawing it again here is the second copy that appeared under
  // the first in the shade. Only a data-only message needs this handler.
  if (message.notification != null) return;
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
    // This used to be a line in a Windows-only log and nothing else: on the
    // phone it looked exactly like a token that was never written, with no way
    // to tell the two apart. It is a state now, with the reason on it.
    DartLog.line('dart: push init failed: $e');
    await recordPushState(PushWrite.error, detail: 'init: $e');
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
      await _writeUntilLanded(token: token, uid: uid, email: email, idToken: idToken);
    } else {
      // No token from FCM means nothing was written and nothing will arrive.
      // That used to leave no trace at all.
      await recordPushState(PushWrite.error);
      DartLog.line('dart: push token: FCM returned none');
    }
    // FCM rotates a token on reinstall, restore, or on its own. The document
    // follows, and so does the state, so a device never goes silent without
    // saying so.
    messaging.onTokenRefresh.listen((fresh) async {
      await _writeUntilLanded(token: fresh, uid: uid, email: email, idToken: idToken);
    });
  } catch (e) {
    DartLog.line('dart: push setup failed: $e');
    await recordPushState(PushWrite.error, detail: 'setup: $e');
  }
}

/// Writes one token document and records what really happened to it.
Future<bool> _writeAndRecord({
  required String token,
  required String? uid,
  required String? email,
  required Future<String?> Function() idToken,
}) async {
  String? session;
  try {
    session = await idToken();
  } catch (e) {
    session = null;
    DartLog.line('dart: push token: no session: $e');
  }
  final had = session != null && session.isNotEmpty;
  final status = await writeToken(
    token: token,
    idToken: session,
    uid: uid,
    email: email,
  );
  await recordPushState(pushOutcome(status, hadAccount: had));
  DartLog.line('dart: push token written ($status)');
  return status != null && status >= 200 && status < 300;
}

/// Writes the token until the document really takes it.
///
/// The first attempt can fail for reasons that have nothing to do with the
/// phone being wrong: the session's idToken is being refreshed, the radio is
/// still waking up, the request times out. Giving up there left a device whose
/// document still named an older version, with nothing on the phone to say so
/// and no second try until the next launch. Five attempts over about a minute
/// covers a cold start on a slow connection.
Future<void> _writeUntilLanded({
  required String token,
  required String? uid,
  required String? email,
  required Future<String?> Function() idToken,
}) async {
  const waits = <Duration>[
    Duration(seconds: 3),
    Duration(seconds: 6),
    Duration(seconds: 12),
    Duration(seconds: 20),
    Duration(seconds: 30),
  ];
  for (var attempt = 0; attempt <= waits.length; attempt++) {
    final landed = await _writeAndRecord(
        token: token, uid: uid, email: email, idToken: idToken);
    if (landed) return;
    if (attempt == waits.length) break;
    DartLog.line('dart: push token not written, retrying in '
        '${waits[attempt].inSeconds}s');
    await Future<void>.delayed(waits[attempt]);
  }
  DartLog.line('dart: push token still not written after retries');
}

/// Signs this device out of push.
///
/// Two things have to happen and either can fail on its own: the token
/// document goes, and the token itself is invalidated. The invalidation is the
/// one that matters - a token that is still valid keeps receiving that
/// account's messages with no session on the phone - and it is the only one
/// that can be retried after the account is gone. So the marker goes down
/// first, and it is cleared only when the token is really dead.
Future<void> stopPush({required Future<String?> Function() idToken}) async {
  if (!Platform.isAndroid) return;
  String? token;
  try {
    token = await FirebaseMessaging.instance.getToken();
  } catch (e) {
    DartLog.line('dart: push sign-out: no token to read: $e');
  }
  final held = token;
  if (held != null && held.isNotEmpty) {
    try {
      await AccountScope.setDeviceString(kPushSignOutKey, held);
    } catch (_) {}
    // The document goes first, while a session still exists to delete it with.
    try {
      final status = await deleteTokenDoc(held, await idToken());
      DartLog.line('dart: push token deleted ($status)');
    } catch (e) {
      DartLog.line('dart: push token delete failed: $e');
    }
  }
  await recordPushState(PushWrite.noaccount);
  await flushPushSignOut();
}

/// Finishes a sign-out that did not finish: kills the token this device is
/// still holding, and clears the marker once it is really gone.
///
/// Called on sign-out, and again on every launch and every resume while the
/// marker is there. The app has no connectivity listener, so a device that was
/// offline at sign-out is retried at the next resume or launch.
Future<void> flushPushSignOut() async {
  if (!Platform.isAndroid) return;
  String? marker;
  try {
    marker = await AccountScope.getDeviceString(kPushSignOutKey);
  } catch (_) {
    return;
  }
  if (marker == null || marker.isEmpty) return;
  String? current;
  try {
    current = await FirebaseMessaging.instance.getToken();
  } catch (_) {}
  // A different token means FCM already replaced this one, and a replaced
  // token is dead: there is nothing left to invalidate.
  if (current != null && current.isNotEmpty && current != marker) {
    try {
      await AccountScope.removeDevice(kPushSignOutKey);
    } catch (_) {}
    return;
  }
  try {
    await FirebaseMessaging.instance.deleteToken();
    await AccountScope.removeDevice(kPushSignOutKey);
    DartLog.line('dart: push sign-out finished');
  } catch (e) {
    DartLog.line('dart: push sign-out still pending: $e');
  }
}
