// Renders the update prompt and the failure card, at phone size, so the result
// can be looked at before anything is built or published. Not part of the app.
//
//   flutter test test/update_shots_test.dart --dart-define=APP_VERSION=1.3.6

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/theme.dart';
import 'package:m_shaban_app/update_check.dart';

late HttpServer _server;

Future<void> _loadFonts() async {
  final loader = FontLoader('SFArabic')
    ..addFont(rootBundle.load('assets/SFArabic-Semibold.ttf'));
  await loader.load();
  final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/'
      'artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final bytes = await icons.readAsBytes();
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await l.load();
  }
}

Future<void> _save(WidgetTester tester, Key key, String name) async {
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final data =
      await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

Future<void> _letItRun(WidgetTester tester, {int rounds = 40}) async {
  for (var i = 0; i < rounds; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(() async {
    HttpOverrides.global = null;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      if (request.uri.path == '/release') {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'tag_name': 'apk-latest',
          'body': 'version: 9.9.9\nwindows-version: 9.9.9\n',
          'assets': [
            {
              'name': 'M.Shaban.apk',
              'size': 32,
              'browser_download_url':
                  'http://127.0.0.1:${_server.port}/M.Shaban.apk',
            },
            {
              'name': 'M.Shaban-Setup.exe',
              'size': 32,
              'browser_download_url':
                  'http://127.0.0.1:${_server.port}/M.Shaban-Setup.exe',
            },
          ],
        }));
      } else {
        request.response.statusCode = HttpStatus.internalServerError;
      }
      await request.response.close();
    });
    releaseApiUrl = 'http://127.0.0.1:${_server.port}/release';
  });

  tearDownAll(() async {
    await _server.close(force: true);
  });

  Future<void> shoot(WidgetTester tester, TargetPlatform platform,
      String tag, bool dark) async {
    debugDefaultTargetPlatformOverride = platform;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);

    final nav = GlobalKey<NavigatorState>();
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        navigatorKey: nav,
        theme: buildTheme(dark),
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        ),
        home: Scaffold(
          backgroundColor: dark ? const Color(0xFF11161D) : const Color(0xFFF4F6FA),
        ),
      ),
    ));

    await tester.runAsync(() async {
      unawaited(maybeShowAppUpdate(nav.currentContext!, ar: true));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await _letItRun(tester, rounds: 8);
    await _save(tester, key, 'update_prompt_${tag}_${dark ? 'dark' : 'light'}');

    // The download fails against this server, which is the card that matters
    // most: the reason, the retry, and the way to the download page.
    await tester.tap(find.text('تحديث من التطبيق'));
    await _letItRun(tester);
    await _save(tester, key, 'update_retry_${tag}_${dark ? 'dark' : 'light'}');

    // Close it so the next shot starts clean.
    await tester.tap(find.text('بعد كده'));
    await _letItRun(tester, rounds: 12);
    debugDefaultTargetPlatformOverride = null;
  }

  testWidgets('update cards, phone', (tester) async {
    await shoot(tester, TargetPlatform.android, 'android', false);
  });

  testWidgets('update cards, phone dark', (tester) async {
    await shoot(tester, TargetPlatform.android, 'android', true);
  });

  testWidgets('update cards, windows', (tester) async {
    await shoot(tester, TargetPlatform.windows, 'windows', false);
  });
}
