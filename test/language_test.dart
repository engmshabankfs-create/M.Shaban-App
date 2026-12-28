// The words a student reads when something goes wrong, in the language the app
// is running in. Two places carry them: the tool screen's failure card, and the
// phone's notification about a new version or a new tool.
//
//   flutter test test/language_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/notify.dart';
import 'package:m_shaban_app/strings.dart';
import 'package:m_shaban_app/updates_watch.dart';

void main() {
  group('the tool failure card', () {
    test('speaks English when the app is English', () {
      final en = S(false);
      expect(en.pageNotOpening, 'The page is not opening');
      expect(en.pageNotOpeningAfter('20'),
          'The page did not open within 20 seconds');
      expect(en.webviewMissing,
          'If WebView2 is not installed the app cannot show the page.');
    });

    test('speaks Arabic when the app is Arabic', () {
      final ar = S(true);
      expect(ar.pageNotOpening, 'الصفحة لا تُفتح');
      expect(ar.pageNotOpeningAfter('20'), 'الصفحة لا تُفتح خلال 20 ثانية');
      expect(ar.webviewMissing,
          'إذا لم يكن WebView2 مثبّتًا فلن يعرض التطبيق الصفحة.');
    });

    test('neither language leaks the other', () {
      expect(S(false).pageNotOpening, isNot(contains('الصفحة')));
      expect(S(true).pageNotOpening, isNot(contains('page')));
    });
  });

  group('the notification channel', () {
    test('is named in the language the app is in', () {
      expect(newsChannel(true).name, 'أخبار M.Shaban');
      expect(newsChannel(false).name, 'M.Shaban news');
      expect(newsChannel(false).description, 'A new version of the app, or a new tool');
    });

    test('keeps one id, so the phone never shows two rows', () {
      expect(newsChannel(true).id, newsChannel(false).id);
      expect(newsChannel(true).id, kNewsChannelId);
    });
  });

  group('the notification text', () {
    test('an update', () {
      final ar = updateNewsText(ar: true, version: '1.3.42');
      final en = updateNewsText(ar: false, version: '1.3.42');
      expect(ar.title, 'التطبيق اتحدّث');
      expect(ar.body, 'نزّل النسخة الجديدة عشان الأدوات الجديدة توصلك.');
      expect(en.title, 'The app has been updated');
      expect(en.body, 'Download the new version to get the new tools.');
      expect(en.body, isNot(contains('الإصدار')));
    });

    test('a new tool, one and more than one', () {
      final one = toolNewsText(ar: true, names: 'ESP', count: 1);
      final many = toolNewsText(ar: true, names: 'ESP، HAP', count: 2);
      expect(one.body, 'ESP اتضافت.');
      expect(many.body, 'ESP، HAP اتضافوا.');

      final oneEn = toolNewsText(ar: false, names: 'ESP', count: 1);
      final manyEn = toolNewsText(ar: false, names: 'ESP, HAP', count: 2);
      expect(oneEn.title, 'A new tool in M.Shaban');
      expect(oneEn.body, 'ESP was added.');
      expect(manyEn.body, 'ESP, HAP were added.');
    });
  });
}
