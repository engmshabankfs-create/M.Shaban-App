// Renders the catalog as the section really draws it: the blue banner under
// the sign-in card, the catalog itself on a phone and in a desktop window, and
// what a visitor sees when the rules still refuse the anonymous read.
//
//   SHOTS=/tmp/catalog flutter test test/catalog_shots_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/subscriptions.dart';
import 'package:m_shaban_app/theme.dart';

final GlobalKey _key = GlobalKey();

const _packages = <Package>[
  Package(
    id: 'hvac',
    title: 'باكدج التكييف الكامل',
    description:
        'كل كورسات التكييف من أول حساب الأحمال لحد تسليم المشروع: تصميم الدكتات، اختيار المعدات، ESP وضغط المراوح، وكود PMI في التطبيق العملي.',
    cover: 'assets/photos/hvac.jpg',
    order: 1,
  ),
  Package(
    id: 'fire',
    title: 'باكدج الحريق',
    description:
        'كورسات مكافحة الحريق بالكود المصري و NFPA: رشاشات، مضخات، شبكات، وحسابات الضغط اللازمة للتسليم.',
    cover: 'assets/photos/fire.jpg',
    order: 2,
  ),
];

const _courses = <Course>[
  Course(
      id: '1',
      title: 'حساب الأحمال HAP',
      description: 'خطوة بخطوة في HAP من إدخال المسقط لحد تقرير الأحمال النهائي.',
      cover: 'assets/photos/calc.jpg',
      lessons: 12,
      order: 1,
      package: 'hvac'),
  Course(
      id: '2',
      title: 'تصميم الدكتات واختيار المعدات',
      description: 'حساب مقاسات الدكت، السرعات، واختيار المعدات من الكتالوجات.',
      cover: 'assets/photos/ductsize.jpg',
      lessons: 9,
      order: 2,
      package: 'hvac'),
  Course(
      id: '3',
      title: 'ESP وضغط المراوح',
      description: 'حساب المقاومة الكلية للشبكة واختيار المروحة المناسبة.',
      cover: 'assets/photos/hvac.jpg',
      lessons: 7,
      order: 3,
      package: 'hvac'),
  Course(
      id: '4',
      title: 'رشاشات الحريق NFPA 13',
      description: 'توزيع الرشاشات، المسافات، وتصريف التصميم على المسقط.',
      cover: 'assets/photos/fire.jpg',
      lessons: 10,
      order: 4,
      package: 'fire'),
  Course(
      id: '5',
      title: 'مضخات الحريق وحساباتها',
      description: 'اختيار المضخة، منحنى الأداء، وضبط الضغط على الشبكة.',
      cover: 'assets/photos/pump.jpg',
      lessons: 6,
      order: 5,
      package: 'fire'),
];

// The documents his project holds right now, read from Firestore over REST on
// 22 December 2026: one package called "fier" with no cover and no
// description, and one course inside it.
const _livePackages = <Package>[
  Package(id: 'fire', title: 'fier', description: '', cover: '', order: 1),
];

const _liveCourses = <Course>[
  Course(
      id: 'cmxyr09tq',
      title: 'fire',
      description: '',
      cover: '',
      lessons: 10,
      order: 0,
      package: 'fire'),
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

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
  });
  await tester.pump(const Duration(milliseconds: 40));
}

Future<void> _render(
  WidgetTester tester, {
  required String name,
  required Size size,
  required Widget home,
  double scroll = 0,
}) async {
  await tester.binding.setSurfaceSize(size);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildTheme(true),
    home: RepaintBoundary(key: _key, child: home),
  ));
  await _settle(tester);
  if (scroll > 0) {
    await tester.drag(
        find.byType(SingleChildScrollView).first, Offset(0, -scroll));
    await _settle(tester);
  }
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
  testWidgets('catalog frames', (tester) async {
    await _loadFonts();
    const phone = Size(420, 900);
    const desktop = Size(1280, 900);

    // Signed out: the sign-in card with the blue banner under it.
    for (final (name, size) in <(String, Size)>[
      ('signin_banner_mobile', phone),
      ('signin_banner_desktop', desktop),
    ]) {
      final subs = Subscriptions();
      subs.checking = false;
      await _render(tester,
          name: name,
          size: size,
          home: SubscriptionsPage(key: ValueKey(name), subscriptions: subs));
    }

    // The catalog with real documents.
    for (final (name, size) in <(String, Size)>[
      ('catalog_mobile', phone),
      ('catalog_desktop', desktop),
    ]) {
      final subs = Subscriptions();
      subs.seedCatalogForTest(_packages, _courses);
      await _render(tester,
          name: name,
          size: size,
          home: CatalogPage(key: ValueKey(name), ar: true, subs: subs));
    }

    // The same catalog further down the page, so the course rows and the one
    // button at the end of a package can be seen.
    final scrolled = Subscriptions();
    scrolled.seedCatalogForTest(_packages, _courses);
    await _render(tester,
        name: 'catalog_mobile_scrolled',
        size: phone,
        scroll: 620,
        home: CatalogPage(ar: true, subs: scrolled));

    final scrolledWide = Subscriptions();
    scrolledWide.seedCatalogForTest(_packages, _courses);
    await _render(tester,
        name: 'catalog_desktop_scrolled',
        size: desktop,
        scroll: 420,
        home: CatalogPage(ar: true, subs: scrolledWide));

    // What a visitor sees while the rules still refuse the anonymous read.
    final closed = Subscriptions();
    closed.catalogClosed = true;
    closed.catalogErrorAr = 'الكتالوج مش متاح للعرض دلوقتي';
    closed.catalogErrorEn = 'The catalog is not open for browsing right now';
    await _render(tester,
        name: 'catalog_closed_mobile',
        size: phone,
        home: CatalogPage(ar: true, subs: closed));

    // The catalog exactly as his live documents stand right now.
    final live = Subscriptions();
    live.seedCatalogForTest(_livePackages, _liveCourses);
    await _render(tester,
        name: 'catalog_live_mobile',
        size: phone,
        home: CatalogPage(ar: true, subs: live));

    await tester.binding.setSurfaceSize(null);
  });

  // The way in and the way back, on the real widgets: the banner opens the
  // catalog, and the one button at the end of a package returns to sign-in.
  testWidgets('the banner opens the catalog and its one button comes back',
      (tester) async {
    await _loadFonts();
    final subs = Subscriptions();
    // Signed out, with the session check already finished: this test is about
    // the banner and the catalog, not about storage.
    subs.restored = true;
    subs.checking = false;
    subs.seedCatalogForTest(_packages, _courses);
    await tester.binding.setSurfaceSize(const Size(420, 900));
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(true),
      home: SubscriptionsPage(subscriptions: subs),
    ));
    await _settle(tester);

    expect(find.text('مش عارف الباكدجات؟'), findsOneWidget);
    await tester.tap(find.text('مش عارف الباكدجات؟'));
    await _settle(tester);

    expect(find.text('الكتالوج'), findsOneWidget);
    expect(find.text('باكدج التكييف الكامل'), findsOneWidget);
    expect(find.text('حساب الأحمال HAP'), findsOneWidget);
    // One button per package, and no second button beside it.
    expect(find.text('اشترك'), findsNWidgets(2));
    expect(find.text('عندي كود'), findsNothing);

    await tester.tap(find.text('اشترك').first);
    await _settle(tester);
    expect(find.text('مش عارف الباكدجات؟'), findsOneWidget);

    await tester.binding.setSurfaceSize(null);
  });
}
