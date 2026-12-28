import 'dart:io';

import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'dart_log.dart';

/// The phone's own notifications: one channel for news about the app, and the
/// permission ask that Android 13 and later require before anything can be
/// posted. Nothing here talks to a server - these are local notifications,
/// raised by the app itself when its own check finds something new.

/// The universal APK, the file the download page serves under a fixed name.
const String kApkDownloadUrl =
    'https://github.com/engmshabankfs-create/M.Shaban-app/releases/download/'
    'apk-latest/M.Shaban.apk';

const String kNewsChannelId = 'ms_news_v2';
const String kNewsChannelName = 'أخبار M.Shaban';
const String kNewsChannelDesc = 'نسخة جديدة من التطبيق أو أداة جديدة';

/// Windows identifies a toast sender by an App User Model ID, and it only
/// shows a toast when a Start Menu shortcut carries the same id. This is that
/// id: the installer stamps it on the shortcut (see installer.iss in the
/// build), and the app hands it to the notification plugin. The GUID is the
/// plugin's own registration key for the tap callback; both are fixed for the
/// life of the app, because changing either orphans every toast already sent.
const String kWindowsAppUserModelId = 'com.mshaban.m_shaban_app';
const String kWindowsToastGuid = '2f6b0f3a-9c4d-4f27-8f5e-1b7a6d3c8e21';

/// Windows has no notification permission to ask for: a toast either has a
/// matching shortcut or it is dropped.
bool get _windows => Platform.isWindows;

/// Where the news can be posted at all.
bool get notificationsSupported => Platform.isAndroid || Platform.isWindows;

/// The id the news used to be posted on. Kept only so it can be deleted.
const String _oldChannelId = 'ms_news';

/// The status-bar icon: one white silhouette on a clear background, which is
/// the only shape Android 8 and later draws. The launcher icon is a colour
/// bitmap, and a colour bitmap in the status bar comes out as a grey blob.
const String kNotificationIcon = 'ic_notification';

/// The channel, with its sound and its importance spelled out.
///
/// Android freezes a channel the moment it is created: importance, sound and
/// vibration can never be changed afterwards. The old channel was made without
/// them, so a phone that has it can never be given a sound - the only way is a
/// new id. The old one is deleted on the way, so the phone's own settings list
/// does not end up showing two of the same thing.
/// The channel in the language the app is running in. Its name is what the
/// phone's own settings show, so an English app must not leave an Arabic row
/// there; Android lets the name and the description be set again under the
/// same id, which is what this does on every start.
AndroidNotificationChannel newsChannel(bool ar) => AndroidNotificationChannel(
      kNewsChannelId,
      ar ? kNewsChannelName : 'M.Shaban news',
      description:
          ar ? kNewsChannelDesc : 'A new version of the app, or a new tool',
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );

/// Kept for the tests and the places that need one without a language.
const AndroidNotificationChannel kNewsChannel = AndroidNotificationChannel(
  kNewsChannelId,
  kNewsChannelName,
  description: kNewsChannelDesc,
  importance: Importance.high,
  playSound: true,
  enableVibration: true,
  showBadge: true,
);

/// Android screens the app has to open itself. There is no API to turn the
/// notification permission back on from inside the app, and a phone that keeps
/// killing the background check only stops when the app is exempt from battery
/// optimisation - both live in the system settings, behind this channel.
const MethodChannel _settingsChannel = MethodChannel('m.shaban/abi');

/// What a notification payload points at. The payload is written by the app
/// that raises the notification and read back by the tap, so it is a plain
/// string with one meaning per shape.
enum NotificationTarget { update, tools, tool, notices, unknown }

class NotificationRoute {
  const NotificationRoute(this.target, [this.toolId]);

  final NotificationTarget target;
  final String? toolId;
}

/// `update` is the update card, `tools` is the tools tab, and `tool:<id>` is
/// one tool. Anything else is nothing the app knows, and a tap on it must not
/// throw or navigate somewhere random.
NotificationRoute routePayload(String payload) {
  if (payload == 'update')
    return const NotificationRoute(NotificationTarget.update);
  if (payload == 'tools')
    return const NotificationRoute(NotificationTarget.tools);
  if (payload == 'notices')
    return const NotificationRoute(NotificationTarget.notices);
  // "notices:<id>": the list, and which message inside it the tap came for.
  if (payload.startsWith('notices:') && payload.length > 8) {
    return NotificationRoute(NotificationTarget.notices, payload.substring(8));
  }
  if (payload.startsWith('tool:') && payload.length > 5) {
    return NotificationRoute(NotificationTarget.tool, payload.substring(5));
  }
  return const NotificationRoute(NotificationTarget.unknown);
}

/// Set by the app once it is built. A tap on a notification while the app is
/// open, and one that starts it, both land in the same place: the payload goes
/// here, and the app decides what it points at.
void Function(String payload)? onNotificationTap;

final FlutterLocalNotificationsPlugin _plugin =
    FlutterLocalNotificationsPlugin();

bool _ready = false;

/// Sets up the channel. Safe to call more than once, and safe in the
/// background isolate the periodic check runs in.
Future<void> initNotifications() async {
  if (!notificationsSupported || _ready) return;
  const android = AndroidInitializationSettings(kNotificationIcon);
  try {
    await _plugin.initialize(
      settings: InitializationSettings(
        android: Platform.isAndroid ? android : null,
        windows: _windows
            ? const WindowsInitializationSettings(
                appName: 'M.Shaban',
                appUserModelId: kWindowsAppUserModelId,
                guid: kWindowsToastGuid,
              )
            : null,
      ),
      // A tap is routed by payload. A new version can be installed from the
      // phone's notification shade even if the app itself never opens.
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload == null || payload.isEmpty) return;
        final handler = onNotificationTap;
        if (handler != null) {
          handler(payload);
          return;
        }
        if (payload == 'update') {
          launchUrl(
            Uri.parse(kApkDownloadUrl),
            mode: LaunchMode.externalApplication,
          ).catchError((_) => false);
        }
      },
    );
    if (!Platform.isAndroid) {
      _ready = true;
      return;
    }
    final impl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    // The language the app is in, read from the same preference the app writes.
    var ar = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      ar = prefs.getBool('ms_lang_ar') ?? true;
    } catch (_) {}
    await impl?.createNotificationChannel(newsChannel(ar));
    // The channel that could never carry a sound. Removing it also removes the
    // dead row from the phone's notification settings.
    try {
      await impl?.deleteNotificationChannel(channelId: _oldChannelId);
    } catch (_) {}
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
  // A Windows toast has no permission to check: it appears or it does not.
  if (_windows) return true;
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

/// The payload of the notification that started this launch.
///
/// When the app is closed, a tap does not arrive as a callback: Android starts
/// the app and the plugin holds the payload until somebody asks for it. Nobody
/// asked, so a tap on an update notice while the app was closed opened the app
/// and nothing else. This is the asking.
Future<String?> takeLaunchPayload() async {
  if (!notificationsSupported) return null;
  await initNotifications();
  try {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    final payload = details.notificationResponse?.payload;
    return (payload == null || payload.isEmpty) ? null : payload;
  } catch (e) {
    DartLog.line('dart: launch notification details failed: $e');
    return null;
  }
}

/// The app's own notification settings, where a refused permission can be
/// turned back on. Returns false when the phone will not open it.
Future<bool> openNotificationSettings() async {
  if (!Platform.isAndroid) return false;
  try {
    final ok =
        await _settingsChannel.invokeMethod<bool>('notificationSettings');
    return ok ?? false;
  } catch (e) {
    DartLog.line('dart: notification settings failed: $e');
    return false;
  }
}

/// Whether this app is exempt from Doze. Read only, no permission needed, and
/// it answers exactly one question: the OEM task killers are not in it.
Future<bool?> batteryExempt() async {
  if (!Platform.isAndroid) return null;
  try {
    return await _settingsChannel.invokeMethod<bool>('batteryExempt');
  } catch (e) {
    DartLog.line('dart: battery exempt read failed: $e');
    return null;
  }
}

/// The system's own one-tap exemption dialog for this app. False means the
/// dialog could not be opened, and the caller falls back to the list.
Future<bool> requestBatteryExemption() async {
  if (!Platform.isAndroid) return false;
  try {
    final ok = await _settingsChannel.invokeMethod<bool>('batteryRequest');
    return ok ?? false;
  } catch (e) {
    DartLog.line('dart: battery request failed: $e');
    return false;
  }
}

/// Who made the phone. Only used to decide whether to mention the one setting
/// Android gives no way to ask for.
Future<String> deviceManufacturer() async {
  if (!Platform.isAndroid) return '';
  try {
    return await _settingsChannel.invokeMethod<String>('manufacturer') ?? '';
  } catch (_) {
    return '';
  }
}

/// The screen some phones keep their autostart switch on. There is no API for
/// it and no dialog: this is the most any app can do.
Future<bool> openAutostartSettings() async {
  if (!Platform.isAndroid) return false;
  try {
    final ok = await _settingsChannel.invokeMethod<bool>('autostartSettings');
    return ok ?? false;
  } catch (_) {
    return false;
  }
}

/// The screen where this app can be exempted from battery optimisation, which
/// is what a background check needs to run at all on phones that manage it.
Future<bool> openBatterySettings() async {
  if (!Platform.isAndroid) return false;
  try {
    final ok = await _settingsChannel.invokeMethod<bool>('batterySettings');
    return ok ?? false;
  } catch (e) {
    DartLog.line('dart: battery settings failed: $e');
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
  if (!notificationsSupported) return;
  await initNotifications();
  const details = NotificationDetails(
    windows: WindowsNotificationDetails(),
    android: AndroidNotificationDetails(
      kNewsChannelId,
      kNewsChannelName,
      channelDescription: kNewsChannelDesc,
      icon: kNotificationIcon,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      category: AndroidNotificationCategory.recommendation,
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
