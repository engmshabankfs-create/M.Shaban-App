// The notification half that can be checked without a phone: the channel's
// own settings, the icon the build has to carry, and what a tapped payload
// points at. The rest needs a device - the shade, the sound, the settings
// screen - and is listed as untested in the report.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:m_shaban_app/notify.dart';
import 'package:m_shaban_app/push.dart';

void main() {
  test('the status-bar icon is a silhouette the build carries', () {
    expect(kNotificationIcon, 'ic_notification');
    // The workflow copies this file into android/app/src/main/res/drawable.
    final f = File('assets/ic_notification.png');
    expect(f.existsSync(), isTrue, reason: 'the build copies this file');
    expect(f.lengthSync(), greaterThan(500));
  });

  test('the news is on a new channel with its sound and importance set', () {
    // Android freezes a channel at creation, so the id had to change: a phone
    // that already has the old one can never be given a sound on it.
    expect(kNewsChannelId, isNot('ms_news'));
    expect(kNewsChannel.playSound, isTrue);
    expect(kNewsChannel.enableVibration, isTrue);
    expect(kNewsChannel.importance, Importance.high);
    expect(kNewsChannel.id, kNewsChannelId);
  });

  test('the Windows toast id is the one the installer stamps on the shortcut',
      () {
    expect(kWindowsAppUserModelId, 'com.mshaban.m_shaban_app');
    // Windows drops a toast whose App User Model ID has no Start Menu shortcut
    // carrying it, with no error anywhere. The installer and the app have to
    // name the same id, so the build file is read here rather than trusted.
    final workflow = File('.github/workflows/build-apk.yml').readAsStringSync();
    final stamps = RegExp(r'AppUserModelID: "([^"]+)"')
        .allMatches(workflow)
        .map((m) => m.group(1))
        .toSet();
    expect(stamps, contains(kWindowsAppUserModelId),
        reason: 'the shortcut and the app must name one id');
    // The plugin's activation key: a GUID, fixed for the life of the app.
    expect(
        RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
            .hasMatch(kWindowsToastGuid),
        isTrue);
  });

  test('a payload points at one thing, and an unknown one points nowhere', () {
    expect(routePayload('update').target, NotificationTarget.update);
    expect(routePayload('tools').target, NotificationTarget.tools);
    final one = routePayload('tool:esp-pwa');
    expect(one.target, NotificationTarget.tool);
    expect(one.toolId, 'esp-pwa');
    for (final bad in <String>['', 'tool:', 'tool', 'UPDATE', 'nonsense']) {
      expect(routePayload(bad).target, NotificationTarget.unknown, reason: bad);
      expect(routePayload(bad).toolId, isNull, reason: bad);
    }
  });

  test('a notice payload also says which message the tap was for', () {
    expect(routePayload('notices').target, NotificationTarget.notices);
    expect(routePayload('notices').toolId, isNull);
    final one = routePayload('notices:admin-42');
    expect(one.target, NotificationTarget.notices);
    expect(one.toolId, 'admin-42');
  });

  test('a pushed message keeps its own id, so a retry leaves one row', () {
    expect(pushPayload({'route': 'notices', 'notice_id': 'admin-42'}),
        'notices:admin-42');
    expect(pushPayload({'route': 'notices'}), 'notices');
    expect(pushPayload({'route': 'update', 'notice_id': 'x'}), 'update');
    expect(pushPayload({}), isNull);
  });
}
