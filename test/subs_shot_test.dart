// Renders the Subscriptions sign-in screen at phone and desktop size, in both
// themes, so it can be looked at before anything is built or published.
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
import 'package:m_shaban_app/settings_page.dart';
import 'package:m_shaban_app/subscriptions.dart';
import 'package:m_shaban_app/theme.dart';

Future<void> _loadFonts() async {
  // The app's own typeface, declared in pubspec: the test renders with the
  // same face the app uses, so Arabic is judged as it will look.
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

const _cardAssets = <String>[
  'assets/icon_esp.png',
  'assets/icon_sprinkler.png',
  'assets/icon_unit.png',
  'assets/icon_ai.png',
  'assets/icon_hap.png',
  'assets/icon_cooling.png',
  'assets/header_lockup.png',
  'assets/header_lockup_dark.png',
  'assets/intro_name.png',
  'assets/intro_name_dark.png',
  'assets/logo.png',
  'assets/logo_dark.png',
];

Future<void> _precache(WidgetTester tester, Finder root) async {
  await tester.runAsync(() async {
    for (final p in _cardAssets) {
      try {
        await precacheImage(AssetImage(p), tester.element(root));
      } catch (_) {}
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));
  });
}

Future<void> _save(WidgetTester tester, Key key, String name) async {
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final data = await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

Future<void> _shot(WidgetTester tester, Size size, bool dark, String name) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_loadFonts);

  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        theme: buildTheme(dark),
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        ),
        home: const SubscriptionsPage(ar: true),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await _save(tester, key, name);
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

/// The phone shell, so the five-slot bar can be seen in place.
Future<void> _nav(WidgetTester tester, bool dark, String name) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_loadFonts);

  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: AppScope(
        state: _state(dark: dark),
        child: MaterialApp(
          theme: buildTheme(dark),
          debugShowCheckedModeBanner: false,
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
  await tester.pump(const Duration(milliseconds: 400));
  await _save(tester, key, name);
}

/// Settings, where the subscriptions row now lives.
Future<void> _settings(WidgetTester tester, bool dark, String name) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_loadFonts);

  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: AppScope(
        state: _state(dark: dark),
        child: MaterialApp(
          theme: buildTheme(dark),
          debugShowCheckedModeBanner: false,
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
  await tester.pump(const Duration(milliseconds: 300));
  await _save(tester, key, name);
}


/// A subscriber with a course list, filled directly so the list can be
/// rendered without a network or an account.
Subscriptions _seeded({
  required List<Course> courses,
  List<Package> packages = const <Package>[],
}) {
  final subs = Subscriptions();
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
    courses,
    packageList: packages,
  );
  return subs;
}

const _twoPackages = <Package>[
  Package(
    id: 'plumbing',
    title: 'باكدج السباكة',
    description: 'من مواسير التغذية للصرف، حسابات وأكواد وتنفيذ.',
    cover: '',
    order: 1,
  ),
  Package(
    id: 'hvac',
    title: 'باكدج التكييف',
    description: 'حساب الأحمال واختيار الوحدة وتركيب الشبكة.',
    cover: '',
    order: 2,
  ),
];

const _twoCourses = <Course>[
  Course(
    id: 'hvac-basics',
    package: 'hvac',
    title: 'أساسيات التكييف',
    description: 'من حساب الأحمال لاختيار الوحدة، خطوة بخطوة مع أمثلة من شغل حقيقي.',
    cover: 'assets/photos/hvac.jpg',
    lessons: 12,
    order: 1,
  ),
  Course(
    id: 'fire',
    package: 'hvac',
    title: 'مكافحة الحريق',
    description: 'شبكة الرشاشات والمضخات وحساباتها.',
    cover: 'assets/photos/fire.jpg',
    lessons: 8,
    order: 2,
  ),
];

Future<void> _coursesShot(
  WidgetTester tester,
  Size size,
  bool dark,
  List<Course> courses,
  String name, {
  List<Package> packages = _twoPackages,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_loadFonts);

  final key = GlobalKey();
  final subs = _seeded(courses: courses, packages: packages);
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        theme: buildTheme(dark),
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        ),
        home: SubscriptionsPage(ar: true, subscriptions: subs),
      ),
    ),
  );
  await tester.pump();
  await _precache(tester, find.byType(SubscriptionsPage));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await _save(tester, key, name);
}

/// One package opened, showing the courses inside it.
Future<void> _insideShot(WidgetTester tester, bool dark, String name) async {
  tester.view.physicalSize = const Size(360, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_loadFonts);

  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        theme: buildTheme(dark),
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        ),
        home: PackagePage(
          ar: true,
          packageId: 'hvac',
          title: 'باكدج التكييف',
          courses: _twoCourses,
          subs: _seeded(courses: _twoCourses, packages: _twoPackages),
        ),
      ),
    ),
  );
  await tester.pump();
  await _precache(tester, find.byType(PackagePage));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await _save(tester, key, name);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final dark in [false, true]) {
    final tag = dark ? 'dark' : 'light';
    testWidgets('subscriptions phone $tag', (tester) async {
      await _shot(tester, const Size(360, 780), dark, 'subs_phone_$tag');
    });
    testWidgets('subscriptions desktop $tag', (tester) async {
      await _shot(tester, const Size(1100, 720), dark, 'subs_desktop_$tag');
    });
    testWidgets('phone nav $tag', (tester) async {
      await _nav(tester, dark, 'subs_nav_phone_$tag');
    });
    testWidgets('course list phone $tag', (tester) async {
      await _coursesShot(tester, const Size(360, 900), dark, _twoCourses,
          'subs_courses_phone_$tag');
    });
    testWidgets('course list empty phone $tag', (tester) async {
      await _coursesShot(tester, const Size(360, 780), dark, const <Course>[],
          'subs_empty_phone_$tag', packages: const <Package>[]);
    });
    testWidgets('course list desktop $tag', (tester) async {
      await _coursesShot(tester, const Size(1100, 760), dark, _twoCourses,
          'subs_courses_desktop_$tag');
    });
    testWidgets('package inside phone $tag', (tester) async {
      await _insideShot(tester, dark, 'subs_inside_phone_$tag');
    });
    testWidgets('settings with subscriptions $tag', (tester) async {
      await _settings(tester, dark, 'subs_settings_$tag');
    });
  }
}
