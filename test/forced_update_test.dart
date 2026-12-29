// The forced-update path: a different source, a different screen, and one
// decision made per device by a counter.
//
// The counter is the only condition. A send shows the screen on every device
// that has not seen that number yet, whatever version it names - and the screen
// cannot be walked out of. These checks hold that line.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:m_shaban_app/forced_update.dart';

const _doc = '{"fields":{"studentSeq":{"integerValue":"7"},'
    '"studentVersion":{"stringValue":"1.3.46"},'
    '"studentSentAt":{"timestampValue":"2026-12-29T15:00:00Z"},'
    '"staffSeq":{"integerValue":"41"}}}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // A screen left open by one test would keep the next one from opening.
    forcedUpdateOnScreen = false;
    forcedUpdateFetch = (Uri url, String token) async => (200, _doc);
  });

  tearDown(() {
    forcedUpdateFetch = (Uri url, String token) async => (0, '');
  });

  test('the document gives this app its own counter, not the other app\'s',
      () async {
    final update = await readForcedUpdate(token: 'token');
    expect(update, isNotNull);
    expect(update!.seq, 7, reason: 'the student app reads studentSeq only');
    expect(update.version, '1.3.46');
    expect(update.at, DateTime.utc(2026, 12, 29, 15));
  });

  test('a document with only the other app\'s fields is not a send', () async {
    forcedUpdateFetch = (Uri url, String token) async => (
          200,
          '{"fields":{"staffSeq":{"integerValue":"41"},'
              '"staffVersion":{"stringValue":"2.0.0"}}}'
        );
    expect(await readForcedUpdate(token: 'token'), isNull);
  });

  test('no answer, no document, no token: nothing happens', () async {
    expect(await readForcedUpdate(token: null), isNull);
    expect(await readForcedUpdate(token: ''), isNull);

    forcedUpdateFetch = (Uri url, String token) async => (404, '{}');
    expect(await readForcedUpdate(token: 'token'), isNull);

    forcedUpdateFetch =
        (Uri url, String token) async => throw const SocketException('offline');
    expect(await readForcedUpdate(token: 'token'), isNull);

    forcedUpdateFetch = (Uri url, String token) async => (403, '{"error":{}}');
    expect(await readForcedUpdate(token: 'token'), isNull,
        reason: 'a refused read is not a send');

    forcedUpdateFetch = (Uri url, String token) async => (200, '{"fields":{}}');
    expect(await readForcedUpdate(token: 'token'), isNull,
        reason: 'a document with no counter is not a send');
  });

  test('a copy on the named version or past it ends a send', () {
    // Inside one generation the numbers decide, exactly as before.
    expect(sameVersion('1.3.46', '1.3.46'), isTrue);
    expect(sameVersion(' 1.3.46 ', '1.3.46'), isTrue);
    expect(sameVersion('1.3.46', '1.3.47'), isTrue);
    expect(sameVersion('1.3.46', '1.3.45'), isFalse);
    expect(sameVersion('1.3.47', '1.3.46'), isFalse);
    // The numbering restarted at 0.0.1: a new-generation send holds an old
    // device (that is the migration), and never the other way round.
    expect(sameVersion('0.0.1', '1.3.47'), isFalse);
    expect(sameVersion('1.3.48', '0.0.1'), isTrue);
    expect(sameVersion('1.0.0', '0.0.9'), isTrue);
    // Inside the new generation the numbers decide again.
    expect(sameVersion('0.0.9', '0.0.10'), isTrue);
    expect(sameVersion('0.0.10', '0.0.9'), isFalse);
    expect(sameVersion('0.0.2', '0.0.1'), isFalse);
    // Nothing readable on either side: the old text comparison still decides.
    expect(sameVersion('abc', 'abc'), isTrue);
    expect(sameVersion('abc', 'abd'), isFalse);
  });

  test('each copy downloads the file that fits it', () {
    expect(forcedUpdateUrlFor(windows: false), kForcedApkUrl);
    expect(
        forcedUpdateUrlFor(
            windows: true,
            executable:
                r'C:\Users\m\AppData\Local\Programs\M.Shaban\m_shaban_app.exe',
            localAppData: r'C:\Users\m\AppData\Local'),
        kForcedSetupUrl);
    expect(
        forcedUpdateUrlFor(
            windows: true,
            executable: r'D:\Tools\M.Shaban\m_shaban_app.exe',
            localAppData: r'C:\Users\m\AppData\Local'),
        kForcedPortableUrl);
    expect(kForcedApkUrl, endsWith('/apk-latest/M.Shaban.apk'));
    expect(kForcedSetupUrl, endsWith('/apk-latest/M.Shaban-Setup.exe'));
    expect(kForcedPortableUrl, endsWith('/apk-latest/M.Shaban-Windows-x64.zip'));
  });

  testWidgets('a number this device has not seen puts the screen up',
      (tester) async {
    // A device that already has a starting point of its own.
    SharedPreferences.setMockInitialValues(<String, Object>{kForcedSeqKey: 5});
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return TextButton(
          onPressed: () => checkForcedUpdate(context,
              token: () async => 'token', ar: true, windows: false),
          child: const Text('check'),
        );
      }),
    ));
    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();

    expect(find.byType(ForcedUpdatePage), findsOneWidget);
    expect(find.text('لازم تحدّث التطبيق'), findsOneWidget);
    expect(find.text('تحديث'), findsOneWidget);
    expect(find.text('تم'), findsNothing, reason: 'there is no second way out');
    expect(await lastForcedSeq(), 5,
        reason: 'the number is recorded when he acts on it, not before');
  });

  testWidgets('a device opening for the first time takes the number as its start',
      (tester) async {
    // A brand-new install, after a send: it must not be told to update the
    // build it has just installed.
    var shown = 0;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return TextButton(
          onPressed: () async {
            if (await checkForcedUpdate(context,
                token: () async => 'token', ar: true, windows: false)) {
              shown++;
            }
          },
          child: const Text('check'),
        );
      }),
    ));
    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();

    expect(find.byType(ForcedUpdatePage), findsNothing,
        reason: 'the first open only records where it starts');
    expect(await lastForcedSeq(), 7, reason: 'the number is kept as the start');

    // One more press in the admin panel, and the screen is for this device too.
    forcedUpdateFetch = (Uri url, String token) async => (
          200,
          '{"fields":{"studentSeq":{"integerValue":"8"}}}'
        );
    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();
    expect(find.byType(ForcedUpdatePage), findsOneWidget);
  });

  testWidgets('a number already seen stays away', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{kForcedSeqKey: 7});
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return TextButton(
          onPressed: () => checkForcedUpdate(context,
              token: () async => 'token', ar: true, windows: false),
          child: const Text('check'),
        );
      }),
    ));
    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();
    expect(find.byType(ForcedUpdatePage), findsNothing);
  });

  testWidgets('a send that names an older version still locks: the counter rules',
      (tester) async {
    forcedUpdateFetch = (Uri url, String token) async => (
          200,
          '{"fields":{"studentSeq":{"integerValue":"2"},'
              '"studentVersion":{"stringValue":"1.0.0"}}}'
        );
    SharedPreferences.setMockInitialValues(<String, Object>{kForcedSeqKey: 1});
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return TextButton(
          onPressed: () => checkForcedUpdate(context,
              token: () async => 'token', ar: true, windows: false),
          child: const Text('check'),
        );
      }),
    ));
    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();
    expect(find.byType(ForcedUpdatePage), findsOneWidget);
    expect(find.text('تحديث'), findsOneWidget);
    expect(find.text('تم'), findsNothing);
  });

  testWidgets('the support button opens the chat with nothing written for him',
      (tester) async {
    Uri? opened;
    await tester.pumpWidget(MaterialApp(
      home: ForcedUpdatePage(
        update: const ForcedUpdate(seq: 5, version: '1.3.46'),
        ar: true,
        url: kForcedApkUrl,
        launch: (Uri url) async => true,
        launchSupport: (Uri url) async {
          opened = url;
          return true;
        },
      ),
    ));
    await tester.ensureVisible(find.text('تواصل مع الدعم الفني'));
    await tester.tap(find.text('تواصل مع الدعم الفني'));
    await tester.pumpAndSettle();
    expect(opened.toString(), 'https://wa.me/201094517814',
        reason: 'the chat opens with no prefilled message');
  });

  testWidgets('the screen carries the two lines he asked for', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ForcedUpdatePage(
        update: const ForcedUpdate(seq: 5, version: '1.3.46'),
        ar: false,
        url: kForcedApkUrl,
        launch: (Uri url) async => true,
        launchSupport: (Uri url) async => true,
      ),
    ));
    expect(
        find.text(
            'Press Update and download the new version, then uninstall the version you have, then install the one you downloaded.'),
        findsOneWidget);
    expect(
        find.text(
            'You can sign in with the same email, or create a new account — either is fine.'),
        findsOneWidget);
  });

  testWidgets('the update button asks first: the box has to be ticked',
      (tester) async {
    Uri? opened;
    await tester.pumpWidget(MaterialApp(
      home: ForcedUpdatePage(
        update: const ForcedUpdate(seq: 5, version: '1.3.46'),
        ar: true,
        url: kForcedApkUrl,
        launch: (Uri url) async {
          opened = url;
          return true;
        },
        launchSupport: (Uri url) async => true,
      ),
    ));
    await tester.tap(find.text('تحديث'));
    await tester.pumpAndSettle();

    expect(find.byType(ForcedUpdateConfirm), findsOneWidget);
    expect(find.text('أيوه، فهمت ومتابع'), findsOneWidget);

    // «متابعة» is dead until the box is ticked.
    FilledButton follow() =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'متابعة'));
    expect(follow().onPressed, isNull);
    await tester.tap(find.text('متابعة'));
    await tester.pumpAndSettle();
    expect(opened, isNull, reason: 'a dead button opens nothing');

    await tester.tap(find.text('أيوه، فهمت ومتابع'));
    await tester.pumpAndSettle();
    expect(follow().onPressed, isNotNull);
    await tester.tap(find.text('متابعة'));
    await tester.pumpAndSettle();
    expect(opened.toString(), kForcedApkUrl);
  });

  testWidgets('cancel puts him back on the screen with nothing opened',
      (tester) async {
    Uri? opened;
    await tester.pumpWidget(MaterialApp(
      home: ForcedUpdatePage(
        update: const ForcedUpdate(seq: 5, version: '1.3.46'),
        ar: true,
        url: kForcedApkUrl,
        launch: (Uri url) async {
          opened = url;
          return true;
        },
        launchSupport: (Uri url) async => true,
      ),
    ));
    await tester.tap(find.text('تحديث'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    expect(find.byType(ForcedUpdateConfirm), findsNothing);
    expect(find.byType(ForcedUpdatePage), findsOneWidget);
    expect(find.text('تحديث'), findsOneWidget);
    expect(opened, isNull);
  });

  testWidgets('the screen cannot be walked out of', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ForcedUpdatePage(
        update: const ForcedUpdate(seq: 7, version: '1.3.46'),
        ar: true,
        url: kForcedApkUrl,
        launch: (Uri url) async => true,
      ),
    ));
    expect(find.text('تحديث'), findsOneWidget);
    expect(find.text('تم'), findsNothing);
    // The number he is on and the one the send named are both on the screen:
    // he asked for the version to be back in front of him everywhere.
    expect(find.text('1.3.46'), findsOneWidget);
    expect(find.text('الإصدار الجديد'), findsOneWidget);
    final scope = tester
        .widgetList(find.byWidgetPredicate((w) => w is PopScope))
        .first;
    expect((scope as dynamic).canPop, isFalse);
  });

  testWidgets('the button opens the right link and the screen stays: opening a '
      'link is not updating', (tester) async {
    Uri? opened;
    await tester.pumpWidget(MaterialApp(
      home: ForcedUpdatePage(
        update: const ForcedUpdate(seq: 9, version: '1.3.46'),
        ar: false,
        url: kForcedSetupUrl,
        launch: (Uri url) async {
          opened = url;
          return true;
        },
      ),
    ));
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    // Nothing opens until the box is ticked.
    expect(opened, isNull);
    await tester.tap(find.text('Yes, I understand and will continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(opened.toString(), kForcedSetupUrl);
    expect(await lastForcedSeq(), 0,
        reason: 'the number is recorded when the app opens on the new build');
  });

  testWidgets('a copy ahead of the named version counts as done',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{kForcedSeqKey: 6});
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return TextButton(
          onPressed: () => checkForcedUpdate(context,
              token: () async => 'token',
              ar: true,
              windows: false,
              ownVersion: '1.3.47'),
          child: const Text('check'),
        );
      }),
    ));
    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();
    expect(find.byType(ForcedUpdatePage), findsNothing,
        reason: 'ahead of the named version means the send is already done');
    expect(await lastForcedSeq(), 7, reason: 'the send is done, so it is kept');
  });

  testWidgets('a copy that matches the named version records the send and '
      'shows nothing', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{kForcedSeqKey: 6});
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return TextButton(
          onPressed: () => checkForcedUpdate(context,
              token: () async => 'token',
              ar: true,
              windows: false,
              ownVersion: '1.3.46'),
          child: const Text('check'),
        );
      }),
    ));
    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();

    expect(find.byType(ForcedUpdatePage), findsNothing,
        reason: 'this copy is already on the version the send named');
    expect(await lastForcedSeq(), 7, reason: 'the send is done, so it is kept');
  });

  testWidgets('a copy still behind keeps the screen after the button',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{kForcedSeqKey: 6});
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return TextButton(
          onPressed: () => checkForcedUpdate(context,
              token: () async => 'token',
              ar: true,
              windows: false,
              ownVersion: '1.3.45'),
          child: const Text('check'),
        );
      }),
    ));
    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();
    expect(find.byType(ForcedUpdatePage), findsOneWidget);
    expect(await lastForcedSeq(), 6, reason: 'nothing recorded until it is done');
  });

  testWidgets('a browser that will not open leaves the screen up and says so',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ForcedUpdatePage(
        update: const ForcedUpdate(seq: 11, version: '1.3.46'),
        ar: false,
        url: kForcedApkUrl,
        launch: (Uri url) async => false,
      ),
    ));
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, I understand and will continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('We could not open the browser — open the download page in any browser'),
        findsOneWidget);
    expect(await lastForcedSeq(), 0);
  });

  testWidgets('an old device is held by a 0.0.1 send, and the same number '
      'releases it once 0.0.1 is installed', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{kForcedSeqKey: 6});
    forcedUpdateFetch = (Uri url, String token) async =>
        (200, _doc.replaceAll('"1.3.46"', '"0.0.1"'));
    var own = '1.3.47';
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return TextButton(
          onPressed: () => checkForcedUpdate(context,
              token: () async => 'token',
              ar: true,
              windows: false,
              ownVersion: own),
          child: const Text('check'),
        );
      }),
    ));

    // The migration: 1.3.47 is held by a send that names 0.0.1.
    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();
    expect(find.byType(ForcedUpdatePage), findsOneWidget,
        reason: 'the old generation is held by a new-generation send');
    expect(await lastForcedSeq(), 6, reason: 'nothing recorded until it is done');

    // He installs 0.0.1 and opens it again; the document still carries the
    // same send.
    own = '0.0.1';
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();
    expect(find.byType(ForcedUpdatePage), findsNothing,
        reason: 'this copy is the version the send named');
    expect(await lastForcedSeq(), 7, reason: 'the send is done, so it is kept');
  });

  testWidgets('a 0.0.1 device is not held by a new send that names 1.3.48',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{kForcedSeqKey: 6});
    forcedUpdateFetch = (Uri url, String token) async =>
        (200, _doc.replaceAll('"1.3.46"', '"1.3.48"'));
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return TextButton(
          onPressed: () => checkForcedUpdate(context,
              token: () async => 'token',
              ar: true,
              windows: false,
              ownVersion: '0.0.1'),
          child: const Text('check'),
        );
      }),
    ));
    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();
    expect(find.byType(ForcedUpdatePage), findsNothing,
        reason: 'an old-generation send never holds a new-generation device');
    expect(await lastForcedSeq(), 7, reason: 'the send is over for this device');
  });
}
