// Renders the subscriptions page in its three states, from the real page and
// the real widgets - no mockups. The data is seeded, because there is no
// account and no network in a test.
//
//   SHOTS=/some/dir flutter test test/subscriptions_shots_test.dart

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/subscriptions.dart';

/// The page calls restore() on open; in a test there is no store and no
/// network, so the harness says "nothing to restore" and the seeded state
/// stays exactly as it was put there.
class _Seeded extends Subscriptions {
  @override
  Future<void> restore() async {
    checking = false;
    notifyListeners();
  }

  @override
  Future<void> checkIfDue({bool force = false}) async {}
}

final GlobalKey _shotKey = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOTS'];
  if (dir == null) return;
  final boundary =
      _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image =
      await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final bytes = await tester
      .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  Directory(dir).createSync(recursive: true);
  File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

/// The app's Arabic face, so the picture shows words and not empty boxes.
Future<void> _fonts() async {
  final arabic = File('assets/SFArabic-Semibold.ttf');
  if (arabic.existsSync()) {
    final bytes = await arabic.readAsBytes();
    final loader = FontLoader('Roboto')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }
  final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/'
      'artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final bytes = await icons.readAsBytes();
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await l.load();
  }
}

const _packages = <Package>[
  Package(id: 'fier', title: 'fier', description: '', cover: '', order: 3),
  Package(id: 'medo', title: 'medo', description: '', cover: '', order: 2),
  Package(id: 'sya7a', title: 'سياحه', description: '', cover: '', order: 1),
];

/// The six courses his file carries, in its order and with its numbers, and
/// its own wording left alone. The pictures are the photos the app already
/// ships: the real covers live in Firestore and a test has no network.
const _courses = <Course>[
  Course(
      id: 'c1',
      title: 'fire',
      description: '',
      cover: 'assets/photos/fire.jpg',
      lessons: 10,
      order: 0,
      package: 'fier'),
  Course(
      id: 'c2',
      title: 'كوره',
      description: '',
      cover: 'assets/sections/utilities.jpg',
      lessons: 0,
      order: 1,
      package: 'fier'),
  Course(
      id: 'c3',
      title: 'ملعب',
      description: '',
      cover: 'assets/photos/units.jpg',
      lessons: 0,
      order: 2,
      package: 'fier'),
  Course(
      id: 'c4',
      title: 'medo',
      description: '',
      cover: 'assets/photos/hvac.jpg',
      lessons: 0,
      order: 3,
      package: 'medo'),
  Course(
      id: 'c5',
      title: 'سياحه',
      description: '',
      cover: 'assets/photos/hero.jpg',
      lessons: 0,
      order: 4,
      package: 'sya7a'),
  Course(
      id: 'c6',
      title: 'سيدا',
      description: '',
      cover: 'assets/photos/pump.jpg',
      lessons: 0,
      order: 5,
      package: 'sya7a'),
];

Subscriber _sub({required List<String> packages}) => Subscriber(
      username: 'mohamed',
      email: 'student@example.com',
      name: 'محمد شعبان محمد',
      active: packages.isNotEmpty,
      until: '2026-12-27',
      idToken: 'x',
      packages: packages,
    );

Future<void> _render(WidgetTester tester, Subscriptions subs, String name,
    {Size size = const Size(1180, 900), bool darkTheme = false}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.runAsync(_fonts);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    // The app runs RTL in Arabic; without this the picture is mirrored and
    // nothing that starts at the right ends up there.
    builder: (context, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    theme: darkTheme
        ? ThemeData(
            colorSchemeSeed: const Color(0xFF0A84FF),
            useMaterial3: true,
            brightness: Brightness.dark,
          )
        : ThemeData(
            colorSchemeSeed: const Color(0xFF0A84FF),
            useMaterial3: true,
          ),
    home: RepaintBoundary(
      key: _shotKey,
      child: SubscriptionsPage(subscriptions: subs),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 400));
  // The pictures the app draws (his mark) need a real frame to decode, or the
  // plate comes out empty and the screenshot is not what he sees.
  await tester.runAsync(() async {
    final ctx = tester.element(find.byType(Scaffold).first);
    await precacheImage(const AssetImage('assets/logo.png'), ctx);
    await precacheImage(const AssetImage('assets/logo_dark.png'), ctx);
  });
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 400));
  await _shot(tester, name);
}

void main() {
  testWidgets('signed in, subscribed', (tester) async {
    final subs = _Seeded();
    subs.seedForTest(_sub(packages: const ['fier', 'sya7a']), _courses,
        packageList: _packages);
    await _render(tester, subs, 'subs_state_subscribed');
  });

  testWidgets('signed in, subscribed, dark', (tester) async {
    final subs = _Seeded();
    subs.seedForTest(_sub(packages: const ['fier', 'sya7a']), _courses,
        packageList: _packages);
    await _render(tester, subs, 'subs_state_subscribed_dark', darkTheme: true);
  });

  testWidgets('signed in, no subscription', (tester) async {
    final subs = _Seeded();
    subs.seedForTest(_sub(packages: const []), _courses, packageList: _packages);
    await _render(tester, subs, 'subs_state_nosub');
  });

  testWidgets('signed in, no subscription, dark', (tester) async {
    final subs = _Seeded();
    subs.seedForTest(_sub(packages: const []), _courses, packageList: _packages);
    await _render(tester, subs, 'subs_state_nosub_dark', darkTheme: true);
  });

  testWidgets('a card under the mouse', (tester) async {
    final subs = _Seeded();
    subs.seedForTest(_sub(packages: const []), _courses, packageList: _packages);
    await _render(tester, subs, 'subs_state_nosub');
    // The pointer over the second card: it lifts, grows a little and the
    // shadow deepens, and it settles back when the pointer leaves.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    // The tab and the card both say fire: the card is the later one.
    final card = tester.getCenter(find.text('fire').last);
    await mouse.moveTo(card);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 250));
    await _shot(tester, 'subs_state_hover');
  });

  testWidgets('a card under the mouse, dark', (tester) async {
    final subs = _Seeded();
    subs.seedForTest(_sub(packages: const []), _courses, packageList: _packages);
    await _render(tester, subs, 'subs_state_hover', darkTheme: true);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    final card = tester.getCenter(find.text('fire').last);
    await mouse.moveTo(card);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 250));
    await _shot(tester, 'subs_state_hover_dark');
  });

  testWidgets('signed out', (tester) async {
    final subs = _Seeded();
    subs.checking = false;
    subs.restored = true;
    subs.me = null;
    subs.courses = _courses;
    subs.packages = _packages;
    await _render(tester, subs, 'subs_state_signedout');
  });

  testWidgets('signed out, dark', (tester) async {
    final subs = _Seeded();
    subs.checking = false;
    subs.restored = true;
    subs.me = null;
    subs.courses = _courses;
    subs.packages = _packages;
    await _render(tester, subs, 'subs_state_signedout_dark', darkTheme: true);
  });
}
