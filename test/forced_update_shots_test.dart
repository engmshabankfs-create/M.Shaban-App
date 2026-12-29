// The forced-update screen as it really is, in both languages and both themes,
// for the report. Not part of the app.
//
//   SHOTS=/some/dir flutter test test/forced_update_shots_test.dart

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/forced_update.dart';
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
  final root = Platform.environment['FLUTTER_ROOT'];
  for (final path in <String>[
    if (root != null)
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/tmp/sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]) {
    final icons = File(path);
    if (icons.existsSync()) {
      final bytes = await icons.readAsBytes();
      final l = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await l.load();
      break;
    }
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOTS'] ?? 'test/shots';
  final boundary =
      _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final bytes = await tester
      .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  Directory(dir).createSync(recursive: true);
  File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the forced-update screen, both languages and themes',
      (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_fonts);

    for (final ar in <bool>[true, false]) {
      for (final dark in <bool>[false, true]) {
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
          home: Directionality(
            textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
            child: RepaintBoundary(
              key: _key,
              child: ForcedUpdatePage(
                update: const ForcedUpdate(seq: 3, version: '1.3.46'),
                ar: ar,
                url: kForcedApkUrl,
                launch: (Uri url) async => true,
              ),
            ),
          ),
        ));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await _shot(tester, 'forced-${ar ? 'ar' : 'en'}-${dark ? 'dark' : 'light'}');

        // The confirmation the update button opens, over the screen it came
        // from.
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
          home: Directionality(
            textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
            child: RepaintBoundary(
              key: _key,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(
                      color: AppColors(dark).page,
                    ),
                  ),
                  Positioned.fill(
                    child: ColoredBox(
                        color: Colors.black.withValues(alpha: 0.42)),
                  ),
                  Center(child: ForcedUpdateConfirm(ar: ar)),
                ],
              ),
            ),
          ),
        ));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await _shot(tester,
            'confirm-${ar ? 'ar' : 'en'}-${dark ? 'dark' : 'light'}');
      }
    }
  });
}
