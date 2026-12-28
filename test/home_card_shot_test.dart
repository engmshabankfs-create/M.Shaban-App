// The home screen with design 7, rendered from the real page.
//
//    flutter test test/home_card_shot_test.dart
//
// He picked design 7 - the card split in half, the two lines on one side and
// the picture on the other - and asked for the star to stay where it is.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/home_page.dart';
import 'package:m_shaban_app/main.dart';
import 'package:m_shaban_app/theme.dart';
import 'package:m_shaban_app/tools_data.dart';

Future<void> _fonts() async {
  final icons = File(
      '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
    await l.load();
  }
  for (final f in const [
    'assets/SFArabic-Semibold.ttf',
    'assets/SFArabic-Regular.ttf'
  ]) {
    final file = File(f);
    if (!file.existsSync()) continue;
    final bytes = await file.readAsBytes();
    for (final family in const ['SFArabic', 'Roboto']) {
      final l = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await l.load();
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('home with design 7', (t) async {
    t.view.physicalSize = const Size(1100, 760);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.runAsync(_fonts);
    final state = AppState();
    state.ready = true;
    state.onboarded = true;
    state.ar = true;
    state.dark = false;
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: AppScope(
          state: state,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'SFArabic'),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                backgroundColor: const Color(0xFFF2F2F7),
                body: HomePage(
                onOpenTool: (ToolInfo t) {},
                onOpenNotifications: () {},
                onOpenQuick: (QuickTool q) {},
                onAccount: () {},
                showAccount: false,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)));
    await t.pump(const Duration(milliseconds: 100));
    final b = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
    final img = await t.runAsync(() => b.toImage(pixelRatio: 2));
    final data = await t.runAsync(
        () => img!.toByteData(format: ui.ImageByteFormat.png));
    final dir = Directory('test/shots')..createSync(recursive: true);
    File('${dir.path}/home-design7.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  });
}
