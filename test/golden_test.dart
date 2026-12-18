import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/main.dart';
import 'package:m_shaban_app/units.dart';

/// Renders the app's screens to PNG files under `screenshots/`.
///
/// Run with:
///   flutter test test/golden_test.dart
///
/// The files land in `screenshots/` (splash.png, home.png, converter.png).
final GlobalKey _shotKey = GlobalKey();

Future<void> _loadFonts() async {
  final loader = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/Cairo-SemiBold.ttf'))
    ..addFont(rootBundle.load('assets/Cairo-Bold.ttf'));
  await loader.load();

  // Material icons, so the icon glyphs render in the screenshots too.
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final file = File(
        '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (file.existsSync()) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(
          Future<ByteData>.value(ByteData.sublistView(file.readAsBytesSync())),
        );
      await icons.load();
    }
  }
}

Future<void> _settleImages(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final path in <String>[
      'assets/logo.png',
      'assets/icon_esp.png',
      'assets/icon_sprinkler.png',
      'assets/icon_unit.png',
      'assets/icon_ai.png',
      'assets/icon_hap.png',
      'assets/icon_cooling.png',
    ]) {
      final data = await rootBundle.load(path);
      await precacheImage(
        MemoryImage(data.buffer.asUint8List()),
        tester.element(find.byType(MaterialApp)),
      );
    }
  });
  await tester.pump();
}

Future<void> _capture(WidgetTester tester, String name) async {
  final boundary =
      _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('screenshots')..createSync(recursive: true);
    File('${dir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    await _loadFonts();
    await UnitsRepo.load();
  });

  testWidgets('render splash, home and converter screens', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      RepaintBoundary(key: _shotKey, child: const MSApp()),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await _settleImages(tester);
    await tester.pump(const Duration(milliseconds: 200));
    await _capture(tester, 'splash');

    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
    await _settleImages(tester);
    await tester.pumpAndSettle();
    await _capture(tester, 'home');

    // The home screen really shows the six tools, five of them still to come.
    expect(find.text('محوّل الوحدات العملاق'), findsOneWidget);
    expect(find.text('قريباً'), findsNWidgets(5));

    // Converter screen: bar -> psi with a real value.
    await tester.tap(find.text('محوّل الوحدات العملاق'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '2.5');
    await tester.pumpAndSettle();
    await _capture(tester, 'converter');

    // 2.5 bar = 36.259434 psi, so the converter really converted.
    expect(find.text('36.259434'), findsAtLeastNWidgets(1));
  });
}
