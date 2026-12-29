// Renders the update window at phone size, so the result can be looked at
// before anything is built or published. Not part of the app.
//
// Rewritten on today's window: the card is opened straight from the widget
// that draws it (promptForUpdate) with a release built here, so the shot does
// not depend on GitHub, on a local server, or on the version this build
// carries. The two states are the two the window really has: a release inside
// its first two days (it can be put off) and one past them (it cannot).
import 'dart:async';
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
  final data = await tester.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

/// A release built here: the window only reads the version, the link, the size
/// and the date, and none of those need GitHub.
AppUpdate _release({required bool optional}) => AppUpdate(
      version: '1.3.99',
      url: 'http://127.0.0.1:1/never',
      size: 50906891,
      published: DateTime.now()
          .toUtc()
          .subtract(optional ? const Duration(hours: 2) : const Duration(days: 4)),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> shoot(
    WidgetTester tester, {
    required bool dark,
    required bool optional,
    required TargetPlatform platform,
    required String tag,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    await tester.runAsync(_loadFonts);

    final key = GlobalKey();
    final nav = GlobalKey<NavigatorState>();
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
          backgroundColor:
              dark ? const Color(0xFF11161D) : const Color(0xFFF4F6FA),
        ),
      ),
    ));

    await tester.runAsync(() async {
      unawaited(promptForUpdate(nav.currentContext!, _release(optional: optional),
          ar: true));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // The one strong button in the window, in the app's own words.
    expect(find.text('تحديث من التطبيق'), findsOneWidget);
    // «تحديث لاحقاً» is only there while the release is inside its two days.
    expect(find.text('تحديث لاحقاً'),
        optional ? findsOneWidget : findsNothing);

    await _save(tester, key,
        'update_${optional ? 'optional' : 'mandatory'}_${tag}_${dark ? 'dark' : 'light'}');

    // Put it off (or leave the window that cannot be put off) so the test ends
    // with nothing on screen.
    if (optional) {
      await tester.tap(find.text('تحديث لاحقاً'));
      await tester.pumpAndSettle();
    }
    debugDefaultTargetPlatformOverride = null;
  }

  testWidgets('the window, first two days, phone light', (tester) async {
    await shoot(tester,
        dark: false,
        optional: true,
        platform: TargetPlatform.android,
        tag: 'phone');
  });

  testWidgets('the window, first two days, phone dark', (tester) async {
    await shoot(tester,
        dark: true,
        optional: true,
        platform: TargetPlatform.android,
        tag: 'phone');
  });

  testWidgets('the window, mandatory, phone light', (tester) async {
    await shoot(tester,
        dark: false,
        optional: false,
        platform: TargetPlatform.android,
        tag: 'phone');
  });

  testWidgets('the window on windows light', (tester) async {
    // A Windows build is never made mandatory until an update has been seen to
    // install on its own (kWindowsInstallProven), so its window is the one
    // with «تحديث لاحقاً» on it.
    await shoot(tester,
        dark: false,
        optional: true,
        platform: TargetPlatform.windows,
        tag: 'windows');
  });
}
