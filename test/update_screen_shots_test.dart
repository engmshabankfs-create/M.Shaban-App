// The update window as it is on Windows, in its two states: counting the
// download, and handing over to the installer.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/install_screen.dart';

Future<void> _icons() async {
  const path =
      '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  final file = File(path);
  if (!file.existsSync()) return;
  final bytes = await file.readAsBytes();
  final loader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

Future<void> _fonts() async {
  for (final f in const [
    'assets/SFArabic-Semibold.ttf',
    'assets/SFArabic-Regular.ttf'
  ]) {
    final file = File(f);
    if (!file.existsSync()) continue;
    final bytes = await file.readAsBytes();
    for (final family in const ['SFArabic', 'Roboto']) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
  }
}

Future<void> _render(
  WidgetTester tester, {
  required int download,
  required bool installing,
  int? install,
  required String name,
}) async {
  tester.view.physicalSize = const Size(900, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_fonts);
  await tester.runAsync(_icons);

  final state = UpdateProgress(() {});
  state.download.value = download;
  state.installing.value = installing;
  state.install.value = install;

  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: const Color(0xFF0A3A8A),
            body: Center(
              child: UpdateProgressScreen(
                ar: true,
                from: '1.3.41',
                to: '1.3.42',
                state: state,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 200));
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final data = await tester
      .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the plain download window, the same on both platforms',
      (tester) async {
    tester.view.physicalSize = const Size(900, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_fonts);
    await tester.runAsync(_icons);
    final progress = ValueNotifier<int>(37);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              backgroundColor: const Color(0xFF0A3A8A),
              body: Center(
                child: UpdateDownloadScreen(ar: true, progress: progress),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('بينزّل التحديث…'), findsOneWidget);
    expect(find.text('37%'), findsOneWidget);
    final boundary =
        tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
    final data = await tester
        .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
    final dir = Directory('test/shots')..createSync(recursive: true);
    File('${dir.path}/update-plain-download.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  });

  testWidgets('the window while the update downloads', (tester) async {
    await _render(tester, download: 42, installing: false, name: 'update-download');
    expect(find.text('بيتحمّل التحديث'), findsOneWidget);
    expect(find.text('42%'), findsOneWidget);
  });

  testWidgets('the window while the installer runs', (tester) async {
    await _render(
        tester, download: 100, installing: true, install: 63, name: 'update-install');
    expect(find.text('بيتثبّت دلوقتي'), findsOneWidget);
    expect(find.text('63%'), findsOneWidget);
  });

  testWidgets('the download window says the app comes back by itself',
      (tester) async {
    for (final ar in const [true, false]) {
      tester.view.physicalSize = const Size(900, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.runAsync(_fonts);
      await tester.runAsync(_icons);
      final progress = ValueNotifier<int>(37);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Directionality(
              textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
              child: Scaffold(
                backgroundColor: const Color(0xFF0A3A8A),
                body: Center(
                  child: UpdateDownloadScreen(ar: ar, progress: progress),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        find.text(ar
            ? 'سَيُغلق التطبيق ويُفتح تلقائيًا بعد اكتمال التحميل — لا حاجة لأي إجراء منك.'
            : "The app will close and reopen on its own after the download. "
                "You don't need to do anything."),
        findsOneWidget,
      );
      final boundary =
          tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
      final data = await tester
          .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
      final dir = Directory('test/shots')..createSync(recursive: true);
      File('${dir.path}/update-download-${ar ? 'ar' : 'en'}.png')
          .writeAsBytesSync(data!.buffer.asUint8List());
    }
  });
}
