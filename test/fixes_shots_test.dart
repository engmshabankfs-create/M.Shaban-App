// Renders the five fixes from the real widgets - no mockups. The data is
// seeded, because there is no account and no network in a test.
//
//   SHOTS=/some/dir flutter test test/fixes_shots_test.dart

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/home_page.dart';
import 'package:m_shaban_app/strings.dart';
import 'package:m_shaban_app/subscriptions.dart';
import 'package:m_shaban_app/tools_data.dart';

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
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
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
  // The real icon font, from the SDK: without it every icon in the picture is
  // a row of boxes and the render is not what he sees.
  final icons = File(
      '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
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

/// The six courses that are really on the server today: every cover empty,
/// which is exactly the state the page has to render as its default.
const _courses = <Course>[
  Course(
      id: 'c1',
      title: 'fire',
      description: '',
      cover: '',
      lessons: 10,
      order: 0,
      package: 'fier'),
  Course(
      id: 'c2',
      title: 'كوره',
      description: '',
      cover: '',
      lessons: 0,
      order: 1,
      package: 'fier'),
  Course(
      id: 'c3',
      title: 'ملعب',
      description: '',
      cover: '',
      lessons: 0,
      order: 2,
      package: 'fier'),
  Course(
      id: 'c4',
      title: 'medo',
      description: '',
      cover: '',
      lessons: 0,
      order: 3,
      package: 'medo'),
  Course(
      id: 'c5',
      title: 'سباكه',
      description: '',
      cover: '',
      lessons: 0,
      order: 4,
      package: 'sya7a'),
  Course(
      id: 'c6',
      title: 'سبكا',
      description: '',
      cover: '',
      lessons: 0,
      order: 5,
      package: 'sya7a'),
];

String _day(int offset) {
  final d = DateTime.now().add(Duration(days: offset));
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '${d.year}-$m-$day';
}

Subscriber _sub({required List<String> packages, String? until}) => Subscriber(
      username: 'mohamed',
      email: 'student@example.com',
      name: 'محمد شعبان محمد',
      active: packages.isNotEmpty,
      until: until ?? _day(0),
      idToken: 'x',
      packages: packages,
    );

Future<void> _renderSubs(WidgetTester tester, Subscriptions subs, String name,
    {Size size = const Size(1180, 940)}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.runAsync(_fonts);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (context, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    theme: ThemeData(colorSchemeSeed: const Color(0xFF0A84FF), useMaterial3: true),
    home: RepaintBoundary(
      key: _shotKey,
      child: SubscriptionsPage(subscriptions: subs),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 400));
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
  testWidgets('stats and covers, last day of the term', (tester) async {
    final subs = _Seeded();
    // His shelf: fier and sya7a. Five courses of six, two packages of three,
    // ten lessons, and today is the last day the account is open.
    subs.seedForTest(
        _sub(packages: const ['fier', 'sya7a']), _courses,
        packageList: _packages);
    await _renderSubs(tester, subs, 'fixes-stats-last-day');
  });

  testWidgets('the my-courses chip narrows the shelf', (tester) async {
    final subs = _Seeded();
    subs.seedForTest(
        _sub(packages: const ['fier', 'sya7a']), _courses,
        packageList: _packages);
    await tester.binding.setSurfaceSize(const Size(1180, 940));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(_fonts);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      theme:
          ThemeData(colorSchemeSeed: const Color(0xFF0A84FF), useMaterial3: true),
      home: RepaintBoundary(
        key: _shotKey,
        child: SubscriptionsPage(subscriptions: subs),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(() async {
      final ctx = tester.element(find.byType(Scaffold).first);
      await precacheImage(const AssetImage('assets/logo.png'), ctx);
      await precacheImage(const AssetImage('assets/logo_dark.png'), ctx);
    });
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('كورساتي'));
    await tester.pump(const Duration(milliseconds: 400));
    await _shot(tester, 'fixes-my-courses');
  });

  testWidgets('an unreadable date is a dash, not a zero', (tester) async {
    final subs = _Seeded();
    subs.seedForTest(
        _sub(packages: const ['fier'], until: 'not-a-date'), _courses,
        packageList: _packages);
    await _renderSubs(tester, subs, 'fixes-unreadable-date');
  });

  testWidgets('a term that has run out counts nothing', (tester) async {
    final subs = _Seeded();
    subs.seedForTest(
        _sub(packages: const ['fier'], until: _day(-2)), _courses,
        packageList: _packages);
    await _renderSubs(tester, subs, 'fixes-expired');
  });

  testWidgets('the tool card lifts under the pointer', (tester) async {
    await tester.binding.setSurfaceSize(const Size(760, 460));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(_fonts);
    final s = const S(true);
    final tool = kCards.first;
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      theme:
          ThemeData(colorSchemeSeed: const Color(0xFF0A84FF), useMaterial3: true),
      home: Scaffold(
        body: RepaintBoundary(
          key: _shotKey,
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 320,
                  height: 190,
                  child: ToolCard(
                    tool: tool,
                    s: s,
                    dark: false,
                    onTap: () {},
                    favorite: false,
                    onStar: () {},
                  ),
                ),
                const SizedBox(width: 24),
                SizedBox(
                  key: const ValueKey('lifted'),
                  width: 320,
                  height: 190,
                  child: ToolCard(
                    tool: tool,
                    s: s,
                    dark: false,
                    onTap: () {},
                    favorite: true,
                    onStar: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      final ctx = tester.element(find.byType(Scaffold).first);
      await precacheImage(AssetImage(tool.photo), ctx);
    });
    await tester.pump(const Duration(milliseconds: 200));
    // A real mouse, over the right-hand card: that is the only way this
    // animation happens at all.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey('lifted'))));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump(const Duration(milliseconds: 200));
    await _shot(tester, 'fixes-tool-hover');
  });
}
