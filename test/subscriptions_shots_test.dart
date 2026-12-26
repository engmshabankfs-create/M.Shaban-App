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
  Package(
      id: 'fire',
      title: 'fier',
      description: '',
      cover: '',
      order: 1),
  Package(id: 'medo', title: 'medo', description: '', cover: '', order: 2),
  Package(id: 'plu', title: 'سباكه', description: '', cover: '', order: 3),
];

const _courses = <Course>[
  Course(
      id: 'c1',
      title: 'fire',
      description: '',
      cover: '',
      lessons: 10,
      order: 0,
      package: 'fire'),
  Course(
      id: 'c2',
      title: 'كوره',
      description: '',
      cover: '',
      lessons: 0,
      order: 1,
      package: 'fire'),
  Course(
      id: 'c3',
      title: 'ملعب',
      description: '',
      cover: '',
      lessons: 0,
      order: 2,
      package: 'fire'),
  Course(
      id: 'c4',
      title: 'سباكه',
      description: '',
      cover: '',
      lessons: 0,
      order: 3,
      package: 'plu'),
  Course(
      id: 'c5',
      title: 'مدو',
      description: '',
      cover: '',
      lessons: 0,
      order: 4,
      package: 'medo'),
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
    {Size size = const Size(1180, 760)}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.runAsync(_fonts);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    // The app runs RTL in Arabic; without this the picture is mirrored and
    // nothing that starts at the right ends up there.
    builder: (context, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    theme: ThemeData(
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
    subs.seedForTest(_sub(packages: const ['fire', 'plu']), _courses,
        packageList: _packages);
    await _render(tester, subs, 'subs_state_subscribed');
  });

  testWidgets('signed in, no subscription', (tester) async {
    final subs = _Seeded();
    subs.seedForTest(_sub(packages: const []), _courses, packageList: _packages);
    await _render(tester, subs, 'subs_state_nosub');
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
}
