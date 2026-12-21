import 'package:flutter_test/flutter_test.dart';
import 'package:workmanager/workmanager.dart';

import 'package:m_shaban_app/updates_watch.dart';

/// The background check is one periodic job, and what it is registered with is
/// the whole behaviour: how often the phone is asked, and that opening the app
/// again does not restart the clock. These are the values the schedule is
/// created with, so a change to any of them is caught here rather than on his
/// phone.
void main() {
  group('the periodic check', () {
    test('runs every six hours', () {
      expect(newsTask.frequency, const Duration(hours: 6));
    });

    test('keeps the existing schedule when the app is opened again', () {
      expect(newsTask.policy, ExistingPeriodicWorkPolicy.keep);
    });

    test('only runs when the phone has a network', () {
      expect(newsTask.constraints.networkType, NetworkType.connected);
    });

    test('has one stable name, so it can never be stacked twice', () {
      expect(newsTask.uniqueName, 'ms-news-check');
      expect(newsTask.taskName, 'msNewsCheck');
    });
  });

  group('when the update notice is raised', () {
    test('a newer version than the one installed, not yet announced', () {
      expect(
        shouldAnnounce(latest: '1.1.96', seen: '1.1.95', installed: '1.1.95'),
        isTrue,
      );
    });

    test('the same version never repeats', () {
      expect(
        shouldAnnounce(latest: '1.1.95', seen: '1.1.95', installed: '1.1.90'),
        isFalse,
      );
    });

    test('an older published version is not news', () {
      expect(
        shouldAnnounce(latest: '1.1.90', seen: '1.1.95', installed: '1.1.95'),
        isFalse,
      );
    });

    test('the version already installed is not news', () {
      expect(
        shouldAnnounce(latest: '1.1.95', seen: '1.1.94', installed: '1.1.95'),
        isFalse,
      );
    });

    test('a first run with nothing remembered stays quiet', () {
      expect(
        shouldAnnounce(latest: '1.1.99', seen: null, installed: '1.1.90'),
        isFalse,
      );
    });

    test('an unreadable published version never announces anything', () {
      expect(
        shouldAnnounce(latest: 'unknown', seen: '1.1.95', installed: '1.1.95'),
        isFalse,
      );
    });
  });
}
