// The notification half that can be checked without a phone: the channel's
// own settings, the icon the build has to carry, and what a tapped payload
// points at. The rest needs a device - the shade, the sound, the settings
// screen - and is listed as untested in the report.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:m_shaban_app/notify.dart';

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
}
