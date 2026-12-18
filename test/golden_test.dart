import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/main.dart';
import 'package:m_shaban_app/units.dart';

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

void main() {
  setUpAll(() async {
    await _loadFonts();
    await UnitsRepo.load();
  });

  testWidgets('splash and home screenshots', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MSApp());
    await tester.pump(const Duration(milliseconds: 50));
    await _settleImages(tester);
    await tester.pump(const Duration(milliseconds: 200));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/splash.png'),
    );

    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
    await _settleImages(tester);
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/home.png'),
    );

    // Sanity: the home screen really shows the six tools.
    expect(find.text('محوّل الوحدات العملاق'), findsOneWidget);
    expect(find.text('قريباً'), findsNWidgets(5));

    // Converter screen: bar -> psi with a real value.
    await tester.tap(find.text('محوّل الوحدات العملاق'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '2.5');
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/converter.png'),
    );

    final out = Directory('screenshots')..createSync(recursive: true);
    stdout.writeln('screenshots dir: ${out.absolute.path}');
  });
}
