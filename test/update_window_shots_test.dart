// Renders the update window in both of its phases, from the real widget.
//
//   SHOTS=/some/dir flutter test test/update_window_shots_test.dart

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/install_screen.dart';

final GlobalKey _shotKey = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOTS'];
  if (dir == null) return;
  final boundary =
      _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final bytes = await tester
      .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  Directory(dir).createSync(recursive: true);
  File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

Future<void> _fonts() async {
  // The window asks for the app's own face by name, so the file has to be
  // registered under that name or every word comes out as a box.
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

Future<void> _render(
  WidgetTester tester,
  UpdateProgress state,
  String name, {
  bool ar = true,
}) async {
  // The app's own window, not the screen: the window is a window.
  await tester.binding.setSurfaceSize(const Size(1180, 760));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.runAsync(_fonts);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (context, child) => Directionality(
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      child: child!,
    ),
    theme: ThemeData(colorSchemeSeed: const Color(0xFF0A84FF), useMaterial3: true),
    home: RepaintBoundary(
      key: _shotKey,
      child: Stack(
        children: [
          // What sits behind the window: the app, dimmed the way the barrier
          // dims it.
          Container(color: const Color(0xFFF4F6FA)),
          Center(
            child: UpdateProgressScreen(
              ar: ar,
              from: '1.3.40',
              to: '1.3.41',
              state: state,
            ),
          ),
        ],
      ),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.runAsync(() async {
    final ctx = tester.element(find.byType(MaterialApp));
    await precacheImage(const AssetImage('assets/logo.png'), ctx);
  });
  await tester.pump(const Duration(milliseconds: 200));
  await _shot(tester, name);
}

void main() {
  testWidgets('downloading, with a number', (tester) async {
    final state = UpdateProgress(() {});
    state.download.value = 42;
    await _render(tester, state, 'update-window-downloading');
  });

  testWidgets('installing, at the hand-over', (tester) async {
    final state = UpdateProgress(() {});
    state.download.value = 100;
    state.install.value = 100;
    state.installing.value = true;
    await _render(tester, state, 'update-window-installing');
  });

  testWidgets('downloading, english', (tester) async {
    final state = UpdateProgress(() {});
    state.download.value = 7;
    await _render(tester, state, 'update-window-downloading-en', ar: false);
  });
}
