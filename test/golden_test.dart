import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/lock_screen.dart';
import 'package:m_shaban_app/main.dart';
import 'package:m_shaban_app/strings.dart';
import 'package:m_shaban_app/theme.dart';
import 'package:m_shaban_app/units.dart';

/// Renders the app's screens to PNG files under `screenshots/`.
///
///   flutter test test/golden_test.dart
///
/// Files: splash.png, home.png, converter.png, settings.png
final GlobalKey _shotKey = GlobalKey();

Future<void> _loadFonts() async {
  final loader = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/Cairo-SemiBold.ttf'))
    ..addFont(rootBundle.load('assets/Cairo-Bold.ttf'));
  await loader.load();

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

const List<String> _images = [
  'assets/logo.png',
  'assets/photos/hero.jpg',
  'assets/photos/hvac.jpg',
  'assets/photos/fire.jpg',
  'assets/photos/plumbing.jpg',
  'assets/photos/calc.jpg',
  'assets/photos/units.jpg',
  'assets/photos/tools.jpg',
  'assets/photos/pump.jpg',
  'assets/photos/ductsize.jpg',
];

Future<void> _settleImages(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final path in _images) {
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

  testWidgets('render splash, home, converter and settings', (tester) async {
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

    // Bottom of the home list: last cards + recently used, clear of the bar.
    await tester.drag(find.byType(ListView).first, const Offset(0, -1400));
    await tester.pumpAndSettle();
    await _capture(tester, 'home_bottom');
    await tester.drag(find.byType(ListView).first, const Offset(0, 1400));
    await tester.pumpAndSettle();

    // The home screen really shows his cards.
    expect(find.text('أدوات التكييف'), findsOneWidget);
    expect(find.text('محوّل الوحدات'), findsOneWidget);
    expect(find.text('الاستخدام الأخير'), findsOneWidget);

    // Converter: bar -> psi with a real value.
    await tester.tap(find.text('محوّل الوحدات'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '2.5');
    await tester.pumpAndSettle();
    await _capture(tester, 'converter');
    expect(find.text('36.259434'), findsAtLeastNWidgets(1));

    Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
    await tester.pumpAndSettle();

    // Settings tab.
    await tester.tap(find.text('الإعدادات').last);
    await tester.pumpAndSettle();
    await _capture(tester, 'settings');
    expect(find.text('قفل التطبيق ببصمة الإصبع'), findsOneWidget);

    final out = Directory('screenshots')..createSync(recursive: true);
    stdout.writeln('screenshots dir: ${out.absolute.path}');
  });

  testWidgets('render the lock screen', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      RepaintBoundary(
        key: _shotKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(false),
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: LockScreen(
            s: const S(true),
            biometricsAvailable: true,
            onBiometric: () {},
            onPasscode: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await _settleImages(tester);
    await tester.pumpAndSettle();
    await _capture(tester, 'lock');
  });
}
