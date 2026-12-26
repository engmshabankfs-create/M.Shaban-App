// The three things he saw on 1.3.37, at the size he saw them: a phone, light.
//
//   SHOTS=/some/dir flutter test test/subs_fix_shots_test.dart --no-pub
//
// The data is his real data, as Firestore holds it today: six courses and three
// packages, every `cover` field an empty string. Nothing here is dressed up to
// look better than the app.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/subscriptions.dart';
import 'package:m_shaban_app/theme.dart';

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
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final bytes =
      await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  Directory(dir).createSync(recursive: true);
  File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

Future<void> _fonts() async {
  final arabic = File('assets/SFArabic-Semibold.ttf');
  if (arabic.existsSync()) {
    final bytes = await arabic.readAsBytes();
    for (final family in const ['Roboto', 'SFArabic']) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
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

/// Exactly what the project holds: the three packages and the six courses,
/// with the covers empty because that is what the cover field says today.
const _packages = <Package>[
  Package(id: 'fire', title: 'fier', description: '', cover: '', order: 0),
  Package(id: 'medo', title: 'medo', description: '', cover: '', order: 0),
  Package(id: 'plu', title: 'سباكه', description: '', cover: '', order: 0),
];

const _courses = <Course>[
  Course(id: 'cmxyr09tq', title: 'fire', description: '', cover: '', lessons: 10, order: 0, package: 'fire'),
  Course(id: 'cmy4ad1l2', title: 'كوره', description: '', cover: '', lessons: 0, order: 0, package: 'fire'),
  Course(id: 'cmy4adkw6', title: 'ملعب', description: '', cover: '', lessons: 0, order: 0, package: 'fire'),
  Course(id: 'cmxzx8vjz', title: 'medo', description: '', cover: '', lessons: 0, order: 0, package: 'medo'),
  Course(id: 'cmy4a90sf', title: 'سباكه', description: '', cover: '', lessons: 0, order: 0, package: 'plu'),
  Course(id: 'cmy4agcj9', title: 'سبكا', description: '', cover: '', lessons: 0, order: 0, package: 'plu'),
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

Future<void> _render(WidgetTester tester, Subscriptions subs, String name) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.runAsync(_fonts);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (context, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    theme: buildTheme(false),
    home: RepaintBoundary(
      key: _shotKey,
      child: SubscriptionsPage(subscriptions: subs),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.runAsync(() async {
    final ctx = tester.element(find.byType(Scaffold).first);
    await precacheImage(const AssetImage('assets/logo.png'), ctx);
    for (final p in const [
      'assets/photos/fire.jpg',
      'assets/photos/plumbing.jpg',
      'assets/photos/hvac.jpg',
    ]) {
      await precacheImage(AssetImage(p), ctx);
    }
  });
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 400));
  await _shot(tester, name);
}

void main() {
  testWidgets('signed out, the catalog', (tester) async {
    final subs = _Seeded();
    subs.seedCatalogForTest(_packages, _courses);
    await _render(tester, subs, 'fix_signedout');
  });

  testWidgets('signed in, no covers', (tester) async {
    final subs = _Seeded();
    subs.seedForTest(_sub(packages: const ['fire', 'plu']), _courses,
        packageList: _packages);
    await _render(tester, subs, 'fix_signedin');
  });
}
