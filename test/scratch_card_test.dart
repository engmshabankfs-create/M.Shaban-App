import 'dart:typed_data';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/main.dart';
import 'package:m_shaban_app/subscriptions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('which card widgets are on the shelf', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final subs = Subscriptions()..assumeOnlineForTest = true;
    subs.seedForTest(
      Subscriber(
          username: 's', email: 's@e.com', name: 'طالب', active: true,
          until: '2099-12-31', idToken: 'x', packages: const ['hvac']),
      const [
        Course(id: 'c1', title: 'سباكة', description: '', cover: '', lessons: 5, order: 1, package: 'hvac'),
        Course(id: 'c2', title: 'فير', description: '', cover: 'assets/sections/fire.jpg', lessons: 10, order: 2, package: 'fire'),
      ],
    );
    await tester.pumpWidget(AppScope(
      state: AppState(),
      child: MaterialApp(home: Directionality(
        textDirection: TextDirection.rtl,
        child: SubscriptionsPage(subscriptions: subs),
      )),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    for (final label in ['فير', 'سباكة']) {
      final el = find.text(label).evaluate().first;
      final chain = <String>[];
      el.visitAncestorElements((a) {
        final n = a.widget.runtimeType.toString();
        if (n.contains('Course') || n.contains('Card') || n.contains('Tile') || n.contains('SizedBox') || n.contains('AspectRatio')) chain.add(n);
        return chain.length < 12;
      });
      // ignore: avoid_print
      print('CHAIN $label: $chain');
    }
    final types = <String>{};
    for (final w in tester.allWidgets) {
      final n = w.runtimeType.toString();
      if (n.contains('CourseTile') || n.contains('catalogCard') || n.contains('PackagePage')) types.add(n);
    }
    // ignore: avoid_print
    print('CARD TYPES: $types');
    final fire = find.text('فير');
    // ignore: avoid_print
    print('fire texts: ${fire.evaluate().length}');
    for (final e in fire.evaluate()) {
      final box = e.renderObject as RenderBox?;
      // ignore: avoid_print
      print('fire at ${box?.localToGlobal(Offset.zero)} size ${box?.size}');
    }
    final sab = find.text('سباكة');
    for (final e in sab.evaluate()) {
      final box = e.renderObject as RenderBox?;
      // ignore: avoid_print
      print('سباكة at ${box?.localToGlobal(Offset.zero)} size ${box?.size}');
    }
  });
}
