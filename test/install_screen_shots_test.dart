// Renders the Windows install screen he chose (design 6), in the app's two
// languages: the real widget, the real font, the real mark - not a mockup.
//
//   flutter test test/install_screen_shots_test.dart --no-pub

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/install_screen.dart';
import 'package:m_shaban_app/theme.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader('SFArabic')
    ..addFont(rootBundle.load('assets/SFArabic-Semibold.ttf'));
  await loader.load();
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

void main() {
  setUpAll(_loadFonts);

  for (final ar in const [true, false]) {
    final name = ar ? 'windows-install-ar' : 'windows-install-en';
    testWidgets(name, (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(false),
        home: RepaintBoundary(
          key: const Key('shot'),
          child: InstallScreen(ar: ar, from: '1.3.38', to: '1.3.39'),
        ),
      ));
      // The mark is a real asset and the arc is mid-turn: give both the frames
      // they need before the picture is taken.
      await tester.runAsync(() async {
        await precacheImage(const AssetImage('assets/app_icon.png'),
            tester.element(find.byType(InstallScreen)));
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await _save(tester, const Key('shot'), name);
    });
  }
}
