// Renders the staff app's own update guide, so the layout can be looked at on
// two phone sizes. Not part of the app.
//
//   flutter test test/guide_shots_test.dart

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:staff/play_protect_guide.dart';

Future<void> _loadFonts() async {
  // The staff app has no Arabic font of its own (Android supplies one); the
  // student app's font is used here only so the pictures show Arabic letters
  // instead of boxes.
  final arabic = File('../assets/SFArabic-Semibold.ttf');
  if (arabic.existsSync()) {
    final bytes = await arabic.readAsBytes();
    final loader = FontLoader('Roboto')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }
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
  // ignore: avoid_print
  print('SHOT $name');
}

Future<void> _guide(WidgetTester tester, Size size, Key key, String prefix) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_loadFonts);
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        theme: ThemeData(colorSchemeSeed: const Color(0xFF0A84FF), useMaterial3: true),
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        ),
        home: Scaffold(
          backgroundColor: const Color(0xFFEDEFF4),
          body: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () => showPlayProtectGuide(ctx, ar: true),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.runAsync(() async {
    await precacheImage(const AssetImage('assets/playprotect_step1.jpg'),
        tester.element(find.byType(Scaffold)));
    await precacheImage(const AssetImage('assets/playprotect_step2.jpg'),
        tester.element(find.byType(Scaffold)));
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.tap(find.text('open'));
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 800));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await _save(tester, key, '${prefix}_guide_1');
  await tester.tap(find.text('التالي'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await _save(tester, key, '${prefix}_guide_2');
}

void main() {
  testWidgets('the guide on a 390x844 phone', (tester) async {
    await _guide(tester, const Size(390, 844), GlobalKey(), 'staff_390');
  });

  testWidgets('the guide on a 360x640 phone', (tester) async {
    await _guide(tester, const Size(360, 640), GlobalKey(), 'staff_360');
  });
}
