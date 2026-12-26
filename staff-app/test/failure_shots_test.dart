// Renders the app's one failure screen, so what he sees when the page does not
// open can be looked at without a Windows machine. Not part of the app.
//
//   flutter test test/failure_shots_test.dart

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:staff/failure_view.dart';

Future<void> _loadFonts() async {
  // The staff app has no Arabic font of its own (Android supplies one); the
  // student app's font is used here only so the picture shows Arabic letters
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
  final data = await tester
      .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  // ignore: avoid_print
  print('SHOT $name');
}

const String _reason =
    'WebView2 is on the machine, but it cannot create its data folder. '
    'The details name the folders it tried and why each one failed.';

Future<void> _shot(WidgetTester tester, bool dark, String name) async {
  final key = GlobalKey();
  tester.view.physicalSize = const Size(1100, 700);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_loadFonts);
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        theme: ThemeData(
          colorSchemeSeed: const Color(0xFF0A84FF),
          useMaterial3: true,
          brightness: dark ? Brightness.dark : Brightness.light,
        ),
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: PageFailureView(
            dark: dark,
            reason: _reason,
            onCopy: () {},
            onRetry: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
  await _save(tester, key, name);
}

void main() {
  testWidgets('the failure screen, light', (tester) async {
    await _shot(tester, false, 'staff_failure_light');
  });

  testWidgets('the failure screen, dark', (tester) async {
    await _shot(tester, true, 'staff_failure_dark');
  });
}
