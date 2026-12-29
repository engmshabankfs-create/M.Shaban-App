import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/update_check.dart';

/// Run with the version the app is built with, or the check has nothing to
/// compare against and stays quiet by design:
///   flutter test test/update_flow_test.dart --dart-define=APP_VERSION=1.3.6
///
/// Drives the real update flow against a local stand-in for the release:
/// nothing is tapped to start the check, the prompt offers no way to wave the
/// update away, and a download that fails leaves him with a reason, a retry
/// and the download page instead of a dead screen.

late HttpServer _server;

String _published = '9.9.9';
bool _serveFile = false;

String _releaseJson() {
  final port = _server.port;
  return jsonEncode({
    'tag_name': 'apk-latest',
    'body': 'version: $_published\nwindows-version: $_published\n',
    'assets': [
      {
        'name': 'M.Shaban.apk',
        'size': 32,
        'browser_download_url': 'http://127.0.0.1:$port/M.Shaban.apk',
      },
      {
        'name': 'M.Shaban-Setup.exe',
        'size': 32,
        'browser_download_url': 'http://127.0.0.1:$port/M.Shaban-Setup.exe',
      },
    ],
  });
}

void main() {
  setUpAll(() async {
    // flutter_test blocks real sockets; this flow is real network code, so the
    // block comes off and a local server answers in place of GitHub.
    HttpOverrides.global = null;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      if (request.uri.path == '/release') {
        request.response.headers.contentType = ContentType.json;
        request.response.write(_releaseJson());
      } else if (_serveFile) {
        request.response.add(List<int>.filled(32, 7));
      } else {
        // The download that fails: the reason the retry card exists.
        request.response.statusCode = HttpStatus.internalServerError;
      }
      await request.response.close();
    });
    releaseApiUrl = 'http://127.0.0.1:${_server.port}/release';
  });

  tearDownAll(() async {
    await _server.close(force: true);
  });

  setUp(() {
    _published = '9.9.9';
    _serveFile = false;
  });

  // Real socket work needs real time; frames need pumps. Alternate the two so
  // the flow can finish and the dialogs can build.
  Future<void> letItRun(WidgetTester tester, {int rounds = 40}) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('opens on its own, no way out, and a failed download is not a dead end',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final nav = GlobalKey<NavigatorState>();
    var launched = '';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        if (call.method == 'launch') {
          launched = (call.arguments as Map)['url'] as String;
        }
        return true;
      },
    );

    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      home: const Scaffold(body: SizedBox()),
    ));

    // Exactly what the app does when it opens: nothing was tapped. Not
    // awaited - it stays on the dialog until the flow finishes.
    await tester.runAsync(() async {
      unawaited(maybeShowAppUpdate(nav.currentContext!, ar: true));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await letItRun(tester, rounds: 6);

    expect(find.text('تحديث متاح'), findsOneWidget);
    expect(find.text('9.9.9'), findsOneWidget);
    expect(find.text('تحديث من التطبيق'), findsOneWidget);
    // The whole point of the change: no way to wave the update away.
    expect(find.text('بعدين'), findsNothing);
    expect(find.text('Not now'), findsNothing);

    // The one tap starts it; the download fails against this server.
    await tester.tap(find.text('تحديث من التطبيق'));
    await letItRun(tester);

    expect(find.text('تعذّر تنزيل التحديث، يُرجى المحاولة مرة أخرى'), findsOneWidget);
    expect(find.text('حاول تاني'), findsOneWidget);
    expect(find.text('حمّل النسخة من هنا'), findsOneWidget);
    expect(find.text('التطبيق هيفضل على النسخة القديمة لحد ما التحديث يتم.'),
        findsOneWidget);

    // The fallback button opens the download page itself, in the browser.
    await tester.tap(find.text('حمّل النسخة من هنا'));
    await tester.pump();
    expect(launched, 'https://engmshabankfs-create.github.io/M.Shaban/app/');

    // And the quiet way out closes the card without pretending anything
    // happened; the next check brings the prompt straight back.
    await tester.tap(find.text('بعد كده'));
    await letItRun(tester, rounds: 12);
    expect(find.text('حمّل النسخة من هنا'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a phone already on the published version is left alone',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    _published = '1.3.6';
    final update = await tester.runAsync(findAppUpdate);
    expect(update, isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a newer published version is picked up, with its file',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final update = await tester.runAsync(findAppUpdate);
    expect(update, isNotNull);
    expect(update!.version, '9.9.9');
    expect(update.url.endsWith('/M.Shaban.apk'), isTrue);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Windows reads its own version line and takes the installer',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    _published = '9.9.9';
    final update = await tester.runAsync(findAppUpdate);
    expect(update, isNotNull);
    expect(update!.url.endsWith('/M.Shaban-Setup.exe'), isTrue);
    debugDefaultTargetPlatformOverride = null;
  });
  testWidgets('the app starts the check by itself, two seconds after it is up',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      home: const Scaffold(body: SizedBox()),
    ));
    // What RootShell starts when the app opens. Nobody taps anything.
    final timers =
        startUpdateChecks(() => nav.currentContext, arOf: (_) => true);
    addTearDown(() {
      for (final t in timers) {
        t.cancel();
      }
    });

    // Not while the app is still opening.
    await tester.pump(const Duration(milliseconds: 1500));
    await letItRun(tester, rounds: 4);
    expect(find.text('تحديث متاح'), findsNothing);

    // Two seconds in, it comes up on its own.
    await tester.pump(const Duration(milliseconds: 700));
    await letItRun(tester, rounds: 10);
    expect(find.text('تحديث متاح'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}
