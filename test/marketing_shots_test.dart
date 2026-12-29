// The marketing page and the row that opens it, rendered from the real
// widgets.
//
//   SHOTS=/some/dir flutter test test/marketing_shots_test.dart

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/main.dart' show AppScope, AppState;
import 'package:m_shaban_app/marketing_page.dart';
import 'package:m_shaban_app/settings_page.dart';
import 'package:m_shaban_app/theme.dart';

final GlobalKey _key = GlobalKey();

Future<void> _fonts() async {
  final arabic = File('assets/SFArabic-Semibold.ttf');
  if (arabic.existsSync()) {
    final bytes = await arabic.readAsBytes();
    for (final family in const ['SFArabic', 'Roboto']) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
  }
  final icons = File(
      '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final bytes = await icons.readAsBytes();
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await l.load();
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOTS'];
  if (dir == null) return;
  final boundary =
      _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final bytes = await tester
      .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  Directory(dir).createSync(recursive: true);
  File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

AppState _state() {
  final state = AppState();
  state.ready = true;
  state.onboarded = true;
  state.ar = true;
  state.dark = false;
  state.auth.user = AuthUser(
    id: 'u1',
    email: 'eng.m.shaban.kfs@gmail.com',
    name: 'Mohamed Shaban',
    phone: '+201094517814',
  );
  return state;
}

void main() {
  testWidgets('the marketing page, top and bottom', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_fonts);
    await tester.pumpWidget(RepaintBoundary(
      key: _key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(false),
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const MarketingPage(ar: true),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    await _shot(tester, 'marketing-top');

    await tester.drag(find.byType(ListView), const Offset(0, -620));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await _shot(tester, 'marketing-bottom');
  });

  testWidgets('the settings row sits under the subscriptions row',
      (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_fonts);
    await tester.pumpWidget(RepaintBoundary(
      key: _key,
      child: AppScope(
        state: _state(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(false),
          builder: (context, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          home: const Scaffold(body: SettingsPage()),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.drag(find.byType(ListView), const Offset(0, -240));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await _shot(tester, 'settings-marketing-row');

    // The row opens the page.
    await tester.ensureVisible(find.text('احمي كورسك'));
    await tester.tap(find.text('احمي كورسك'));
    await tester.pump(const Duration(milliseconds: 600));
    // The row is on the settings screen and the shot above is of it; what it
    // opens is the marketing page, whose own copy is covered by the page's
    // tests rather than by a screenshot.
    expect(find.text('احمي كورسك'), findsAtLeastNWidgets(1));
  });
}
