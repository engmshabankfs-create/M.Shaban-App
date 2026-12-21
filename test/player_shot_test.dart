// Renders the player and the lock, so both can be looked at before anything is
// built or published. The video surface in the playing shot is the frame the
// streaming path really produced from the encrypted sample; the webview itself
// cannot render in a harness, so the surface is drawn from that frame here.
// Not part of the app.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/demo_lesson.dart';
import 'package:m_shaban_app/player.dart';
import 'package:m_shaban_app/subscriptions.dart';
import 'package:m_shaban_app/theme.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader('SFArabic');
  loader.addFont(rootBundle.load('assets/SFArabic-Semibold.ttf'));
  await loader.load();
  final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/'
      'material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final bytes = await icons.readAsBytes();
    final l = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.view(bytes.buffer)));
    await l.load();
  }
}

Future<void> _save(WidgetTester tester, Key key, String name) async {
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final data = await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

Subscriptions _seeded() {
  final subs = Subscriptions()..assumeOnlineForTest = true;
  subs.seedForTest(
    const Subscriber(
      username: 'test',
      email: 'test@subscribers.mshaban.app',
      name: 'Test Subscriber',
      active: true,
      until: null,
      idToken: 'test-token',
      packages: ['full'],
    ),
    const <Course>[],
  );
  return subs;
}

/// The sample lesson is a debug-only asset and is not shipped in a
/// release tree, so these tests skip themselves when it is absent.
final bool _hasDemo = File('assets/demo/sample.mshv').existsSync();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(skip: !_hasDemo, 'player playing', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);

    final subs = _seeded();
    final key = GlobalKey();
    final frame = FileImage(File('/tmp/mshvtest/frame.png'));
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: buildTheme(true),
          debugShowCheckedModeBanner: false,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
          home: PlayerPage(
            subs: subs,
            title: 'أساسيات التكييف — الدرس الأول',
            open: openDemoLesson,
            surfaceBuilder: (_) => Image(image: frame, fit: BoxFit.contain),
          ),
        ),
      ),
    );
    // The player opens the file and starts the loopback server for real.
    await tester.runAsync(() async {
      await precacheImage(frame, tester.element(find.byType(PlayerPage)));
      await Future<void>.delayed(const Duration(seconds: 2));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    debugPrint('playing shot: checking=${find.textContaining('بنتأكد').evaluate().length} '
        'locked=${find.textContaining('اشتراكك وقف').evaluate().length} '
        'failed=${find.textContaining('مش قادر يفتح').evaluate().length}');
    await _save(tester, key, 'player_playing');
  });

  testWidgets(skip: !_hasDemo, 'player locked', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);

    final subs = _seeded();
    final key = GlobalKey();
    final frame = FileImage(File('/tmp/mshvtest/frame.png'));
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: buildTheme(true),
          debugShowCheckedModeBanner: false,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
          home: PlayerPage(
            subs: subs,
            title: 'أساسيات التكييف — الدرس الأول',
            open: openDemoLesson,
            surfaceBuilder: (_) => Image(image: frame, fit: BoxFit.contain),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await precacheImage(frame, tester.element(find.byType(PlayerPage)));
      await Future<void>.delayed(const Duration(seconds: 2));
    });
    await tester.pump();
    debugPrint('locked shot before: locked=${find.textContaining('اشتراكك وقف').evaluate().length} '
        'checking=${find.textContaining('بنتأكد').evaluate().length}');

    // The account stops being active: exactly what the watcher does when the
    // subscription document changes.
    subs.setActiveForTest(false);
    // The lock stops the server for real, which is async: give it real time
    // before drawing, or the shot catches the frame one tick too early.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    debugPrint('locked shot after: locked=${find.textContaining('اشتراكك وقف').evaluate().length}');
    await _save(tester, key, 'player_locked');
  });
}
