// Renders the settings screen as it really is, in both languages and both
// themes, for the report on the five changes. Not part of the app.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/main.dart' show AppScope, AppState;
import 'package:m_shaban_app/settings_page.dart';
import 'package:m_shaban_app/theme.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader('SFArabic')
    ..addFont(rootBundle.load('assets/SFArabic-Semibold.ttf'));
  await loader.load();
  final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/'
      'material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final bytes = await icons.readAsBytes();
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await l.load();
  }
}

const _assets = <String>[
  'assets/header_lockup.png',
  'assets/header_lockup_dark.png',
  'assets/logo.png',
  'assets/logo_dark.png',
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
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1.5));
  final data =
      await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

AppState _state({required bool ar, required bool dark}) {
  final state = AppState();
  state.ready = true;
  state.onboarded = true;
  state.ar = ar;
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

  Future<void> shot(
    WidgetTester tester, {
    required bool ar,
    required bool dark,
    required String name,
  }) async {
    // Tall enough for the whole list: the last two rows are the point of
    // the settings change.
    tester.view.physicalSize = const Size(430, 1500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);
    final state = _state(ar: ar, dark: dark);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: AppScope(
          state: state,
          child: MaterialApp(
            theme: buildTheme(dark),
            debugShowCheckedModeBanner: false,
            builder: (context, child) => Directionality(
              textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
              child: child!,
            ),
            home: Scaffold(
              body: SettingsPage(showLockup: false, onBack: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await _precache(tester, find.byType(SettingsPage));
    await tester.pump(const Duration(milliseconds: 400));
    await _save(tester, key, name);
  }

  testWidgets('settings arabic light', (tester) =>
      shot(tester, ar: true, dark: false, name: 'settings_ar_light'));
  testWidgets('settings arabic dark', (tester) =>
      shot(tester, ar: true, dark: true, name: 'settings_ar_dark'));
  testWidgets('settings english light', (tester) =>
      shot(tester, ar: false, dark: false, name: 'settings_en_light'));
  testWidgets('settings english dark', (tester) =>
      shot(tester, ar: false, dark: true, name: 'settings_en_dark'));
}
