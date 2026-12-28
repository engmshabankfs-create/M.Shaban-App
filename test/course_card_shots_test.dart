// The course card he picked (design 2): the cover across the top, the name and
// the state under it, in the three states a course can be in.
//
//    flutter test test/course_card_shots_test.dart
//
// The shots land in test/shots/.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/lesson_position.dart';
import 'package:m_shaban_app/main.dart';
import 'package:m_shaban_app/subscriptions.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Material icon font, so the locks in the badge are drawn in the shot
/// instead of the empty boxes the harness shows without it.
Future<void> _icons() async {
  const path =
      '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  final file = File(path);
  if (!file.existsSync()) return;
  final bytes = await file.readAsBytes();
  final loader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

Future<void> _fonts() async {
  for (final f in const [
    'assets/SFArabic-Semibold.ttf',
    'assets/SFArabic-Regular.ttf'
  ]) {
    final file = File(f);
    if (!file.existsSync()) continue;
    final bytes = await file.readAsBytes();
    for (final family in const ['SFArabic', 'Roboto']) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
  }
}

Subscriber _sub({bool active = true}) => Subscriber(
      username: 'student',
      email: 'student@example.com',
      name: 'طالب',
      active: active,
      until: '2099-12-31',
      idToken: 'x',
      packages: const ['hvac'],
    );

const _courses = <Course>[
  Course(
    id: 'c1',
    title: 'سباكة',
    description: '',
    cover: '',
    lessons: 5,
    order: 1,
    package: 'hvac',
  ),
  Course(
    id: 'c2',
    title: 'فير',
    description: '',
    cover: 'assets/sections/fire.jpg',
    lessons: 10,
    order: 2,
    package: 'fire',
    presenter: 'م. محمد شعبان',
  ),
  Course(
    id: 'c3',
    title: 'كوره',
    description: '',
    cover: '',
    lessons: 0,
    order: 3,
    package: 'hvac',
  ),
];

Future<void> _render(WidgetTester tester, {required bool open}) async {
  tester.view.physicalSize = const Size(390, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_fonts);
  await tester.runAsync(_icons);

  // Two lessons of «سباكة» have been watched, so its card shows a progress
  // that is not zero.
  SharedPreferences.setMockInitialValues(<String, Object>{});
  await tester.runAsync(() => LessonPosition.markWatched('c1|lesson-1.mshv'));
  await tester.runAsync(() => LessonPosition.markWatched('c1|lesson-2.mshv'));

  final subs = Subscriptions()..assumeOnlineForTest = true;
  subs.seedForTest(_sub(active: open), _courses, packageList: const [
    Package(
        id: 'hvac', title: 'سباكة', description: '', cover: '', order: 1),
    Package(id: 'fire', title: 'فير', description: '', cover: '', order: 2),
  ]);

  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: AppScope(
        state: AppState(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SubscriptionsPage(subscriptions: subs),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
  // A real picture has to be decoded before it can be drawn: without this the
  // banner is an empty box in the test even though the app shows it.
  await tester.runAsync(() async {
    final ctx = tester.element(find.byType(Scaffold).first);
    await precacheImage(const AssetImage('assets/sections/fire.jpg'), ctx);
  });
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));

  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final data =
      await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/course-card-${open ? 'open' : 'locked'}.png')
      .writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the cards, an open account', (tester) async {
    await _render(tester, open: true);
    expect(find.text('سباكة'), findsWidgets);
    expect(find.text('مفتوح'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the cards, a locked account', (tester) async {
    await _render(tester, open: false);
    expect(find.text('مقفول'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
