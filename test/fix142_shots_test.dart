// The two fixes of 1.3.42, rendered from the real widgets and asserted.
//
//   1. The update window: «تحميل خارجي» is not a way out of a mandatory one,
//      and it still is a way out while the release is optional.
//   2. The shelf: an account whose term is over sees every course and opens
//      none of them, and tapping one brings the contact sheet.
//
//   SHOTS=/some/dir flutter test test/fix142_shots_test.dart

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/subscriptions.dart';
import 'package:m_shaban_app/update_check.dart';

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

Future<void> _fonts() async {
  final arabic = File('assets/SFArabic-Semibold.ttf');
  if (arabic.existsSync()) {
    final bytes = await arabic.readAsBytes();
    for (final family in const ['SFArabic', 'Roboto']) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
  }
  final icons = File(
      '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final bytes = await icons.readAsBytes();
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await l.load();
  }
}

/// No store, no network: the seeded state stays exactly as it was put there.
class _Seeded extends Subscriptions {
  @override
  Future<void> restore() async {
    checking = false;
    notifyListeners();
  }

  @override
  Future<void> checkIfDue({bool force = false}) async {}

  @override
  Future<void> loadCatalog() async {}

  /// The button is pressed while the read is in the air; the test holds the
  /// answer so the wait can be photographed.
  Completer<bool>? hold;

  @override
  Future<bool> reloadNow() async {
    notifyListeners();
    final gate = hold;
    if (gate == null) return true;
    return gate.future;
  }
}

const _packages = <Package>[
  Package(id: 'fier', title: 'fier', description: '', cover: '', order: 3),
  Package(id: 'medo', title: 'medo', description: '', cover: '', order: 2),
  Package(id: 'sya7a', title: 'سياحه', description: '', cover: '', order: 1),
];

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

/// The account he reported: `active` still true, the last day gone, two
/// packages on the document - and an empty course list, which is exactly what
/// 1.3.41 left behind for it.
Subscriber _expired() => Subscriber(
      username: 'mohamed',
      email: 'student@example.com',
      name: 'محمد شعبان محمد',
      active: true,
      until: _day(-1),
      idToken: 'x',
      packages: const ['fier', 'sya7a'],
    );

Future<void> _renderSubs(WidgetTester tester, Subscriptions subs) async {
  await tester.binding.setSurfaceSize(const Size(1180, 940));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.runAsync(_fonts);
  // The boundary goes round the app, not round the page: the contact sheet
  // lives in the Navigator's overlay, and a boundary inside it would photograph
  // the page and miss the sheet.
  await tester.pumpWidget(RepaintBoundary(
    key: _shotKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      theme: ThemeData(
          colorSchemeSeed: const Color(0xFF0A84FF), useMaterial3: true),
      home: SubscriptionsPage(subscriptions: subs),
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
}

/// Puts the update window on screen over a plain page, the way the app opens
/// it, and leaves it there for the test to press.
Future<void> _renderUpdate(WidgetTester tester, AppUpdate update,
    {bool ar = true}) async {
  await tester.binding.setSurfaceSize(const Size(1180, 760));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.runAsync(_fonts);
  // Again the boundary is round the app: the window is a route of its own.
  await tester.pumpWidget(RepaintBoundary(
    key: _shotKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, child) => Directionality(
        textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
        child: child!,
      ),
      theme: ThemeData(
          colorSchemeSeed: const Color(0xFF0A84FF), useMaterial3: true),
      home: Builder(
        builder: (context) => Scaffold(
          backgroundColor: const Color(0xFFF2F4F8),
          body: Center(
            child: ElevatedButton(
              onPressed: () => promptForUpdate(context, update, ar: ar),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

AppUpdate _update({required Duration age}) => AppUpdate(
      // A published build of the generation the app is on: the numbering
      // restarted at 0.0.1, so a 1.3.x number here would be an older
      // generation and the window would rightly not open at all.
      version: '0.0.2',
      url: 'https://example.invalid/M.Shaban-Setup.exe',
      size: 31043551,
      published: DateTime.now().toUtc().subtract(age),
    );

void main() {
  setUp(() {
    // The external button asks the platform to open a browser; a test has no
    // platform, so the answer is "yes" and nothing leaves the machine.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'),
            (call) async => true);
  });

  testWidgets('an expired account sees the whole shelf, all of it locked',
      (tester) async {
    final subs = _Seeded();
    subs.seedForTest(_expired(), const <Course>[]);
    // What a visitor reads with no token: the same six courses.
    subs.seedCatalogForTest(_packages, _courses);
    await _renderSubs(tester, subs);

    // The sentence the section used to show instead of the shelf is gone.
    expect(find.text('مفيش كورسات على السيرفر لسه'), findsNothing);
    for (final c in _courses) {
      expect(find.text(c.title), findsWidgets, reason: c.title);
    }
    await _shot(tester, 'fix142-expired-shelf');

    // The card opens the contact sheet, not the course: there is no player
    // and no file picker in the tree.
    await tester.tap(find.text('fire').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('تواصل مع خدمة العملاء'), findsOneWidget);
    expect(find.text('01094517814'), findsOneWidget);
    await _shot(tester, 'fix142-expired-sheet');
  });

  testWidgets('the notice says the term ended and carries the way to renew',
      (tester) async {
    final subs = _Seeded();
    subs.seedForTest(_expired(), const <Course>[]);
    subs.seedCatalogForTest(_packages, _courses);
    await _renderSubs(tester, subs);

    expect(find.textContaining('اشتراكك خلص، فالكورسات كلها مقفولة'),
        findsOneWidget);
    expect(find.text('اشتراكك خلص'), findsOneWidget);
    expect(find.text('اشترك'), findsOneWidget);
    await _shot(tester, 'fix142-expired-notice');

    // The notice's button is the sheet, the same as the card's.
    await tester.tap(find.text('اشترك'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('تواصل مع خدمة العملاء'), findsOneWidget);
  });

  testWidgets('«تحديث» in the bar shows the wait where the button was',
      (tester) async {
    final subs = _Seeded();
    subs.seedForTest(_expired(), const <Course>[]);
    subs.seedCatalogForTest(_packages, _courses);
    subs.hold = Completer<bool>();
    await _renderSubs(tester, subs);

    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.refresh_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // The button became the wait: no icon, one spinner in the bar.
    expect(find.byIcon(Icons.refresh_rounded), findsNothing);
    expect(
        find.descendant(
            of: find.byType(AppBar),
            matching: find.byType(CircularProgressIndicator)),
        findsOneWidget);
    await _shot(tester, 'fix142-refresh-running');

    subs.hold!.complete(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
  });

  testWidgets('a mandatory window comes back after «تحميل خارجي»',
      (tester) async {
    final update = _update(age: const Duration(days: 3));
    expect(update.optional, isFalse);
    await _renderUpdate(tester, update);

    expect(find.text('تحديث من التطبيق'), findsOneWidget);
    expect(find.text('تحميل خارجي'), findsOneWidget);
    // No way out but the update: the later button is not on the card.
    expect(find.text('تحديث لاحقاً'), findsNothing);
    await _shot(tester, 'fix142-update-mandatory');

    await tester.tap(find.text('تحميل خارجي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Still in front of him, and still with the one way forward.
    expect(find.text('تحديث من التطبيق'), findsOneWidget);
    expect(find.text('تحميل خارجي'), findsOneWidget);
    expect(find.text('تحديث لاحقاً'), findsNothing);
    await _shot(tester, 'fix142-update-mandatory-again');
  });

  testWidgets('an optional window closes with «تحميل خارجي»', (tester) async {
    final update = _update(age: const Duration(hours: 2));
    expect(update.optional, isTrue);
    await _renderUpdate(tester, update);

    expect(find.text('تحديث من التطبيق'), findsOneWidget);
    await tester.tap(find.text('تحميل خارجي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('تحديث من التطبيق'), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });
}
