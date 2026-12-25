// Renders the home header in the three shapes the bell has to sit right in:
// Arabic right-to-left, English left-to-right, and a narrow desktop window.
// Not part of the app.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/main.dart' show AppScope, AppState, RootShell;
import 'package:m_shaban_app/notices.dart';
import 'package:m_shaban_app/notifications_page.dart';
import 'package:m_shaban_app/settings_page.dart';
import 'package:m_shaban_app/theme.dart';

Future<void> _loadFonts() async {
  // The one face the app ships: declared in pubspec, so the test bundle has
  // it, and the same one buildTheme names.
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
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1.5));
  final data =
      await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

AppState _state({required bool ar}) {
  final state = AppState();
  state.ready = true;
  state.onboarded = true;
  state.ar = ar;
  state.dark = false;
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
    required Size size,
    required bool ar,
    required String name,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);

    final state = _state(ar: ar);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: AppScope(
          state: state,
          child: MaterialApp(
            theme: buildTheme(false),
            debugShowCheckedModeBanner: false,
            builder: (context, child) => Directionality(
              textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
              child: child!,
            ),
            home: const RootShell(desktopOverride: true),
          ),
        ),
      ),
    );
    await tester.pump();
    await _precache(tester, find.byType(RootShell));
    await tester.pump();
    // Past the lockup's own animation, so the header is the resting one.
    await tester.pump(const Duration(milliseconds: 3000));
    await _save(tester, key, name);
  }

  testWidgets('arabic desktop', (tester) => shot(tester,
      size: const Size(1280, 720), ar: true, name: 'header_bell_ar'));
  testWidgets('english desktop', (tester) => shot(tester,
      size: const Size(1280, 720), ar: false, name: 'header_bell_en'));
  testWidgets('narrow desktop', (tester) => shot(tester,
      size: const Size(720, 620), ar: true, name: 'header_bell_narrow'));

  Future<void> settingsShot(
    WidgetTester tester, {
    required bool ar,
    required String name,
  }) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);
    final state = _state(ar: ar);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: AppScope(
          state: state,
          child: MaterialApp(
            theme: buildTheme(false),
            debugShowCheckedModeBanner: false,
            // The language comes from the live state, not from a captured
            // variable, so a switch rebuilds the header the way the app does.
            builder: (context, child) => Directionality(
              textDirection: AppScope.of(context).ar
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              child: child!,
            ),
            home: Scaffold(body: SettingsPage(showLockup: false, onBack: () {})),
          ),
        ),
      ),
    );
    await tester.pump();
    await _precache(tester, find.byType(SettingsPage));
    await tester.pump(const Duration(milliseconds: 400));
    await _save(tester, key, name);
  }

  Future<void> noticesShot(
    WidgetTester tester, {
    required bool ar,
    required String name,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);
    final state = _state(ar: ar);
    state.notices.addAll(<AppNotice>[
      AppNotice(
          id: 'n1',
          kind: NoticeKind.general,
          title: ar ? 'رسالة من خدمة العملاء' : 'A message from support',
          body: ar ? 'تم تجديد اشتراكك شهر.' : 'Your subscription is renewed.'),
      AppNotice(
          id: 'n2',
          kind: NoticeKind.tool,
          title: ar ? 'أداة جديدة' : 'A new tool',
          body: ar ? 'حاسبة الضغط الإستاتيكي اتضافت.' : 'ESP calculator is in.'),
      AppNotice(
          id: 'n3',
          kind: NoticeKind.general,
          title: ar ? 'رسالة قديمة' : 'An older message',
          body: ar ? 'اتقريت خلاص.' : 'Already read.')
        ..read = true,
    ]);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: AppScope(
          state: state,
          child: MaterialApp(
            theme: buildTheme(false),
            debugShowCheckedModeBanner: false,
            builder: (context, child) => Directionality(
              textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
              child: child!,
            ),
            home: const NotificationsPage(),
          ),
        ),
      ),
    );
    await tester.pump();
    await _precache(tester, find.byType(NotificationsPage));
    await tester.pump(const Duration(milliseconds: 400));
    await _save(tester, key, name);
  }

  testWidgets('notices arabic', (tester) =>
      noticesShot(tester, ar: true, name: 'notices_page_ar'));
  testWidgets('notices english', (tester) =>
      noticesShot(tester, ar: false, name: 'notices_page_en'));

  /// The same screen after the language is switched back and forth on the
  /// running app: the way back must sit where it sat, not drift.
  testWidgets('settings header after switching language twice', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);
    final state = _state(ar: true);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: AppScope(
          state: state,
          child: MaterialApp(
            theme: buildTheme(false),
            debugShowCheckedModeBanner: false,
            builder: (context, child) => Directionality(
              textDirection: AppScope.of(context).ar
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              child: child!,
            ),
            home: Scaffold(body: SettingsPage(showLockup: false, onBack: () {})),
          ),
        ),
      ),
    );
    await tester.pump();
    await _precache(tester, find.byType(SettingsPage));
    for (final v in <bool>[false, true, false, true]) {
      state.ar = v;
      state.notifyListeners();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
    await _save(tester, key, 'settings_back_toggled');
  });

  testWidgets('settings header arabic', (tester) =>
      settingsShot(tester, ar: true, name: 'settings_back_ar'));
  testWidgets('settings header english', (tester) =>
      settingsShot(tester, ar: false, name: 'settings_back_en'));
}
