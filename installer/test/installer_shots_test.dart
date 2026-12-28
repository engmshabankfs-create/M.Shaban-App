// The installer window as it is drawn, in its three states and both
// languages: the same widget the Windows build shows, painted at the size the
// design was approved at (900 x 560).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_installer/installer_window.dart';

/// The app's own typeface, so the shots are drawn in the hand the window is
/// really written in and not in the test runner's placeholder.
Future<void> _fonts() async {
  final file = File('assets/SFArabic-Semibold.ttf');
  if (!file.existsSync()) return;
  final bytes = await file.readAsBytes();
  final loader = FontLoader('SFArabic')
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

Future<void> _shot(
  WidgetTester tester, {
  required bool ar,
  required InstallPhase phase,
  required String name,
}) async {
  tester.view.physicalSize = const Size(windowWidth, windowHeight);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_fonts);

  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFFDDE3EA),
          body: Center(
            child: InstallerWindow(ar: ar, phase: phase, progress: 0.62),
          ),
        ),
      ),
    ),
  );
  // One frame for the layout, then a real moment for the mark's image to
  // decode (it arrives a frame late, and a blank title bar is not the window
  // the design drew), then the frame that is kept. Never pumpAndSettle: the
  // gear turns for as long as the window says it is installing, so a settled
  // frame would never come.
  await tester.pump(const Duration(milliseconds: 240));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await tester.pump(const Duration(milliseconds: 16));

  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final data = await tester
      .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('installing, in Arabic and in English', (tester) async {
    await _shot(
      tester,
      ar: true,
      phase: InstallPhase.installing,
      name: 'installer-installing-ar',
    );
    expect(find.text('جارٍ التجهيز'), findsOneWidget);
    expect(find.text('62'), findsOneWidget);

    await _shot(
      tester,
      ar: false,
      phase: InstallPhase.installing,
      name: 'installer-installing-en',
    );
    expect(find.text('SETTING UP'), findsOneWidget);
    expect(find.text('Installing \u2066M.Shaban\u2069'), findsOneWidget);
  });

  testWidgets('completed, in Arabic and in English', (tester) async {
    await _shot(
      tester,
      ar: true,
      phase: InstallPhase.completed,
      name: 'installer-completed-ar',
    );
    expect(find.text('كل شيء جاهز'), findsOneWidget);

    await _shot(
      tester,
      ar: false,
      phase: InstallPhase.completed,
      name: 'installer-completed-en',
    );
    expect(find.text('You\u2019re all set'), findsOneWidget);
  });

  testWidgets('failed, in Arabic and in English', (tester) async {
    await _shot(
      tester,
      ar: true,
      phase: InstallPhase.failed,
      name: 'installer-failed-ar',
    );
    expect(find.text('حدث خطأ'), findsOneWidget);
    expect(find.text('حاول مرة أخرى'), findsOneWidget);

    await _shot(
      tester,
      ar: false,
      phase: InstallPhase.failed,
      name: 'installer-failed-en',
    );
    expect(find.text('Something went wrong'), findsOneWidget);
  });
}
