// Renders the opening screen at fixed points of its animation, so the frames
// can be looked at one by one.
//
//   flutter test test/splash_frames_test.dart
//
// Files go to the directory named by SPLASH_OUT (default /tmp/splash_frames).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/splash_screen.dart';

final GlobalKey _shotKey = GlobalKey();

Future<void> _loadFonts() async {
  final loader = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/Cairo-SemiBold.ttf'))
    ..addFont(rootBundle.load('assets/Cairo-Bold.ttf'));
  await loader.load();
}

void main() {
  testWidgets('opening frames', (tester) async {
    final out = Directory(
        Platform.environment['SPLASH_OUT'] ?? '/tmp/splash_frames');
    if (!out.existsSync()) out.createSync(recursive: true);

    await tester.binding.setSurfaceSize(const Size(420, 760));
    for (final dark in [false, true]) {
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dark ? ThemeData.dark() : ThemeData.light(),
        home: RepaintBoundary(
          key: _shotKey,
          child: SplashScreen(key: ValueKey(dark ? 'd' : 'l')),
        ),
      ));
      // let the pictures decode (real async work, not fake time)
      for (var i = 0; i < 25; i++) {
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 40));
        });
        await tester.pump(const Duration(milliseconds: 1));
      }
      var elapsed = 0;
      for (final p in [0.05, 0.18, 0.3, 0.45, 0.6, 0.75, 0.9]) {
        final target = (3000 * p).round();
        await tester.pump(Duration(milliseconds: target - elapsed));
        elapsed = target;
        await tester.runAsync(() async {
          final boundary = _shotKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final name =
              '${dark ? 'dark' : 'light'}_${(p * 100).round().toString().padLeft(3, '0')}.png';
          File('${out.path}/$name').writeAsBytesSync(
              bytes!.buffer.asUint8List(), flush: true);
        });
      }
    }
    await tester.binding.setSurfaceSize(null);
  });
}
