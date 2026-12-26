import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/update_check.dart';

/// The phone installs its own update through a PackageInstaller session: the
/// bytes go into the system's session, the system answers with its own reason,
/// and the download on the phone is deleted the moment the session has its
/// copy. None of that can run in a test, so the channel the generated
/// MainActivity answers on is stood in for and the flow is driven for real.
///
///   flutter test test/update_install_test.dart --dart-define=APP_VERSION=1.3.21

late HttpServer _server;

const int _apkBytes = 32;

String _releaseJson() {
  final port = _server.port;
  return jsonEncode({
    'tag_name': 'apk-latest',
    'body': 'version: 9.9.9\nwindows-version: 9.9.9\n',
    'assets': [
      {
        'name': 'M.Shaban.apk',
        'size': _apkBytes,
        'browser_download_url': 'http://127.0.0.1:$port/M.Shaban.apk',
      },
    ],
  });
}

Directory get _updateDir => Directory('${Directory.systemTemp.path}/updates');

/// How many times the APK itself was fetched: the whole point of keeping the
/// file is that this does not grow on a retry.
int _downloads = 0;

void main() {
  setUpAll(() async {
    // flutter_test blocks real sockets; this flow is real network code, so the
    // block comes off and a local server answers in place of GitHub.
    HttpOverrides.global = null;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      if (request.uri.path == '/M.Shaban.apk') _downloads++;
      if (request.uri.path == '/release') {
        request.response.headers.contentType = ContentType.json;
        request.response.write(_releaseJson());
      } else {
        request.response.add(List<int>.filled(_apkBytes, 7));
      }
      await request.response.close();
    });
    releaseApiUrl = 'http://127.0.0.1:${_server.port}/release';
  });

  tearDownAll(() async {
    await _server.close(force: true);
  });

  setUp(() {
    if (_updateDir.existsSync()) _updateDir.deleteSync(recursive: true);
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

  testWidgets('the APK goes to the system installer, and the file stays',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('m.shaban/abi'),
      (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'installApk':
            return true;
          case 'installOutcome':
            return 'ok';
          case 'installedSplits':
            return <String>[];
        }
        return null;
      },
    );

    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      home: const Scaffold(body: SizedBox()),
    ));

    // Exactly what the app does when it opens: nothing was tapped.
    await tester.runAsync(() async {
      unawaited(maybeShowAppUpdate(nav.currentContext!, ar: true));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await letItRun(tester, rounds: 6);
    expect(find.text('تحديث مطلوب'), findsOneWidget);

    // The one tap starts it: download, check, then the guide before the
    // installer's own screens.
    await tester.tap(find.text('تحديث الآن'));
    await letItRun(tester, rounds: 40);

    for (var i = 0; i < 8; i++) {
      final next = find.text('التالي');
      if (next.evaluate().isEmpty) break;
      await tester.tap(next, warnIfMissed: true);
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
    }
    expect(find.text('حسنًا، فهمت'), findsOneWidget);
    await tester.tap(find.text('حسنًا، فهمت'));
    await letItRun(tester, rounds: 20);

    // The APK was handed to the phone's own installer: that is the call, and
    // nothing waits on a session's broadcast any more.
    expect(calls, contains('installApk'));
    expect(calls, isNot(contains('installOutcome')));
    // The installer is running the install, so no failure card is put over it.
    expect(find.text('حاول تاني'), findsNothing);
    expect(find.text('بعد كده'), findsNothing);
    // The file stays: a refused install or a retry installs from this one.
    final kept = _updateDir.existsSync()
        ? _updateDir.listSync().whereType<File>().toList()
        : const <File>[];
    expect(kept, hasLength(1));
    expect(kept.single.lengthSync(), _apkBytes);

    // A second attempt reuses it: the server is not asked for the APK again.
    final before = _downloads;
    await tester.runAsync(() async {
      unawaited(maybeShowAppUpdate(nav.currentContext!, ar: true));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await letItRun(tester, rounds: 6);
    await tester.tap(find.text('تحديث الآن'));
    await letItRun(tester, rounds: 40);
    for (var i = 0; i < 8; i++) {
      final next = find.text('التالي');
      if (next.evaluate().isEmpty) break;
      await tester.tap(next, warnIfMissed: true);
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
    }
    final ok = find.text('حسنًا، فهمت');
    if (ok.evaluate().isNotEmpty) await tester.tap(ok);
    await letItRun(tester, rounds: 20);
    expect(_downloads, before, reason: 'the second attempt must not download again');

    debugDefaultTargetPlatformOverride = null;
  });
}
