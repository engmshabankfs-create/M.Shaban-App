// Renders the update window he approved, in its two states and both themes:
// the first two days («تحديث متاح» with «تحديث لاحقاً»), and after them
// («تحديث مطلوب», nothing closes it). Real widget, real colours, no mockup.
//
// The app is told it is on 1.3.36 while the release says 1.3.37, which is
// exactly the situation the window exists for.
//
//   flutter test test/update_dialog_shots_test.dart --no-pub \
//     --dart-define=APP_VERSION=1.3.36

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

/// When GitHub says the release went out. The two-day rule is read from it, so
/// moving this date is moving the window between its two states.
DateTime _published = DateTime.now().toUtc();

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
  final data = await tester
      .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

Future<void> _letItRun(WidgetTester tester, {int rounds = 12}) async {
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
          'body': 'version: 1.3.37\nwindows-version: 1.3.37\n',
          'published_at': _published.toIso8601String(),
          'assets': [
            {
              'name': 'M.Shaban.apk',
              'size': 32,
              'browser_download_url':
                  'http://127.0.0.1:${_server.port}/M.Shaban.apk',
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

  Future<void> shoot(WidgetTester tester,
      {required bool dark, required bool optional}) async {
    _published = optional
        ? DateTime.now().toUtc()
        : DateTime.now().toUtc().subtract(const Duration(days: 3));
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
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
        home: Scaffold(backgroundColor: AppColors(dark).page),
      ),
    ));

    await tester.runAsync(() async {
      unawaited(maybeShowAppUpdate(nav.currentContext!, ar: true));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await _letItRun(tester);
    expect(find.text('تحديث من التطبيق'), findsOneWidget);
    await _save(tester, key,
        'dialog_${optional ? 'open' : 'mandatory'}_${dark ? 'dark' : 'light'}');

    // Close it so the next shot starts clean: «تحديث لاحقاً» in the first two
    // days, «تحميل خارجي» after them (nothing else closes that one).
    await tester.tap(find.text(optional ? 'تحديث لاحقاً' : 'تحميل خارجي'));
    await _letItRun(tester, rounds: 6);
    debugDefaultTargetPlatformOverride = null;
  }

  testWidgets('the window, first two days, light', (tester) async {
    await shoot(tester, dark: false, optional: true);
  });

  testWidgets('the window, first two days, dark', (tester) async {
    await shoot(tester, dark: true, optional: true);
  });

  testWidgets('the window, mandatory, light', (tester) async {
    await shoot(tester, dark: false, optional: false);
  });

  testWidgets('the window, mandatory, dark', (tester) async {
    await shoot(tester, dark: true, optional: false);
  });
}
