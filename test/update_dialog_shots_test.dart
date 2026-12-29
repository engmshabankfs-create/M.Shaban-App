// Renders the two windows that sit beside the update prompt: the download
// window with its bar, and the install window with its own. Real widgets, real
// colours, no mockup.
//
// Rewritten on today's widgets: the windows are built directly with the state
// they are given in the running app, so the shot does not depend on GitHub, on
// a local server, or on the version this build carries.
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
  final data = await tester.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

/// The phone-shaped surface the windows are drawn on.
void _phoneSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2000);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _frame({
  required Key key,
  required bool dark,
  required Widget child,
}) =>
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        theme: buildTheme(dark),
        debugShowCheckedModeBanner: false,
        builder: (context, inner) => Directionality(
          textDirection: TextDirection.rtl,
          child: inner!,
        ),
        home: Scaffold(
          backgroundColor:
              dark ? const Color(0xFF11161D) : const Color(0xFFF4F6FA),
          body: Center(child: child),
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the download window, light and dark', (tester) async {
    await tester.runAsync(_loadFonts);
    _phoneSurface(tester);
    for (final dark in <bool>[false, true]) {
      final key = GlobalKey();
      final progress = ValueNotifier<int>(42);
      addTearDown(progress.dispose);
      await tester.pumpWidget(_frame(
        key: key,
        dark: dark,
        child: UpdateDownloadScreen(ar: true, progress: progress),
      ));
      await tester.pump(const Duration(milliseconds: 200));

      // The window says what is happening and how far it has got.
      expect(find.textContaining('42'), findsOneWidget);
      await _save(tester, key,
          'download_${dark ? 'dark' : 'light'}');
    }
  });

  testWidgets('the install window, light and dark', (tester) async {
    await tester.runAsync(_loadFonts);
    _phoneSurface(tester);
    for (final dark in <bool>[false, true]) {
      final key = GlobalKey();
      final state = UpdateProgress(() {});
      await tester.pumpWidget(_frame(
        key: key,
        dark: dark,
        child: UpdateProgressScreen(
          ar: true,
          from: '1.3.45',
          to: '1.3.46',
          state: state,
        ),
      ));
      await tester.pump(const Duration(milliseconds: 200));

      // The install window is the one that says the installer is opening.
      expect(find.byType(UpdateProgressScreen), findsOneWidget);
      await _save(tester, key, 'install_${dark ? 'dark' : 'light'}');
    }
  });
}
