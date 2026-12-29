// Renders the screens this batch changes, at phone size, so the result can be
// looked at before anything is built or published. Not part of the app.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/main.dart' show AppScope, AppState, RootShell;
import 'package:m_shaban_app/settings_page.dart';
import 'package:m_shaban_app/theme.dart';

Future<void> _loadFonts() async {
  // The app's own face. Cairo was bundled once and is not any more: the app
  // draws SFArabic, and a shot loaded with anything else is a shot of a font
  // the student never sees.
  final loader = FontLoader('SFArabic');
  for (final p in ['assets/SFArabic-Semibold.ttf']) {
    loader.addFont(rootBundle.load(p));
  }
  await loader.load();
  final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/'
      'material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final bytes = await icons.readAsBytes();
    final l = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.view(bytes.buffer)));
    await l.load();
  }
}

const _assets = <String>[
  'assets/header_lockup.png',
  'assets/header_lockup_dark.png',
  'assets/logo.png',
  'assets/logo_dark.png',
  'assets/intro_name.png',
  'assets/intro_name_dark.png',
];

Future<void> _precache(WidgetTester tester, Finder root) async {
  await tester.runAsync(() async {
    for (final p in _assets) {
      await precacheImage(AssetImage(p), tester.element(root));
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
  });
}

Future<void> _save(WidgetTester tester, Key key, String name) async {
  await tester.pump();
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final data = await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

AppState _state({required bool dark}) {
  final state = AppState();
  state.ready = true;
  state.onboarded = true;
  state.ar = true;
  state.dark = dark;
  state.auth.user = AuthUser(
    id: 'u1',
    email: 'eng.m.shaban.kfs@gmail.com',
    name: 'Mohamed Shaban',
    phone: '+201094517814',
  );
  return state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';

    testWidgets('hub header $tag', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.runAsync(_loadFonts);

      final state = _state(dark: dark);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: AppScope(
            state: state,
            child: MaterialApp(
              theme: buildTheme(dark),
              debugShowCheckedModeBanner: false,
              // The app runs in Arabic, so the page is laid out right to left.
              builder: (context, child) => Directionality(
                textDirection: TextDirection.rtl,
                child: child!,
              ),
              home: const RootShell(desktopOverride: false),
            ),
          ),
        ),
      );
      await tester.pump();
      await _precache(tester, find.byType(RootShell));
      await tester.pump();

      // The wordmark is out on its own beat: 1.35s to 2.10s of the 15s cycle.
      // 1.75s is the middle of that wipe, 3s is the rest the header holds.
      await tester.pump(const Duration(milliseconds: 1750));
      await _save(tester, key, 'hub_header_${tag}_mid');
      await tester.pump(const Duration(milliseconds: 1250));
      await _save(tester, key, 'hub_header_${tag}_rest');
    });

    testWidgets('settings $tag', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.runAsync(_loadFonts);

      final state = _state(dark: dark);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: AppScope(
            state: state,
            child: MaterialApp(
              theme: buildTheme(dark),
              debugShowCheckedModeBanner: false,
              // The app runs in Arabic, so the page is laid out right to left.
              builder: (context, child) => Directionality(
                textDirection: TextDirection.rtl,
                child: child!,
              ),
              home: const Scaffold(body: SettingsPage()),
            ),
          ),
        ),
      );
      await tester.pump();
      await _precache(tester, find.byType(SettingsPage));
      await tester.pump();
      await _save(tester, key, 'settings_${tag}');
    });
  }
}
