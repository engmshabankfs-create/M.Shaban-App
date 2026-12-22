// Renders the subscriptions section in its three states, on a phone and in a
// desktop window, with real data and the app's own pictures.
//
//   SHOTS=/tmp/subs flutter test test/subs_design_shots_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/subscriptions.dart';
import 'package:m_shaban_app/theme.dart';

final GlobalKey _key = GlobalKey();

const _me = Subscriber(
  username: 'mohamed',
  email: 'mohamed@subscribers.mshaban.app',
  name: 'محمد شعبان محمد',
  active: true,
  until: '2027-01-22',
  idToken: 'x',
  packages: <String>['full'],
);

const _packages = <Package>[
  Package(
    id: 'hvac',
    title: 'باكدج التكييف الكامل',
    description: '',
    cover: 'assets/photos/hvac.jpg',
    order: 1,
  ),
  Package(
    id: 'fire',
    title: 'باكدج الحريق',
    description: '',
    cover: 'assets/photos/fire.jpg',
    order: 2,
  ),
];

const _courses = <Course>[
  Course(id: '1', title: 'حساب الأحمال HAP', description: '', cover: 'assets/photos/calc.jpg', lessons: 12, order: 1, package: 'hvac'),
  Course(id: '2', title: 'تصميم الدكتات واختيار المعدات', description: '', cover: 'assets/photos/ductsize.jpg', lessons: 9, order: 2, package: 'hvac'),
  Course(id: '3', title: 'ESP وضغط المراوح', description: '', cover: 'assets/photos/hvac.jpg', lessons: 7, order: 3, package: 'hvac'),
  Course(id: '4', title: 'رشاشات الحريق NFPA 13', description: '', cover: 'assets/photos/fire.jpg', lessons: 10, order: 4, package: 'fire'),
  Course(id: '5', title: 'مضخات الحريق وحساباتها', description: '', cover: 'assets/photos/pump.jpg', lessons: 6, order: 5, package: 'fire'),
];

Future<void> _shot(String name) async {
  final dir = Platform.environment['SHOTS'];
  if (dir == null) return;
  final boundary = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 2);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  Directory(dir).createSync(recursive: true);
  File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

Future<void> _render(
  WidgetTester tester, {
  required String name,
  required Size size,
  Subscriber? me,
  List<Course> courses = const <Course>[],
  List<Package> packages = const <Package>[],
}) async {
  final subs = Subscriptions();
  if (me != null) {
    subs.seedForTest(me, courses, packageList: packages);
  } else {
    // signed out: the check has finished and found no session
    subs.checking = false;
  }
  await tester.binding.setSurfaceSize(size);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildTheme(true),
    home: RepaintBoundary(
      key: _key,
      child: SubscriptionsPage(key: ValueKey(name), subscriptions: subs),
    ),
  ));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
  });
  await tester.pump(const Duration(milliseconds: 40));
  await tester.runAsync(() => _shot(name));
}

Future<void> _loadFonts() async {
  final loader = FontLoader('SFArabic')
    ..addFont(rootBundle.load('assets/SFArabic-Semibold.ttf'));
  await loader.load();
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final file = File(
        '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (file.existsSync()) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(Future<ByteData>.value(
            ByteData.sublistView(file.readAsBytesSync())));
      await icons.load();
    }
  }
}

void main() {
  testWidgets('subscriptions design frames', (tester) async {
    await _loadFonts();
    const phone = Size(420, 900);
    const desktop = Size(1280, 900);

    await _render(tester, name: 'mobile_signin', size: phone);
    await _render(tester,
        name: 'mobile_packages',
        size: phone,
        me: _me,
        courses: _courses,
        packages: _packages);
    await _render(tester,
        name: 'mobile_empty', size: phone, me: _me, courses: const <Course>[], packages: const <Package>[]);

    await _render(tester, name: 'desktop_signin', size: desktop);
    await _render(tester,
        name: 'desktop_packages',
        size: desktop,
        me: _me,
        courses: _courses,
        packages: _packages);
    await _render(tester,
        name: 'desktop_empty',
        size: desktop,
        me: _me,
        courses: const <Course>[],
        packages: const <Package>[]);

    await tester.binding.setSurfaceSize(null);
  });
}
