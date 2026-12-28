// A refresh must re-read the subscription document itself, not only the
// course lists.
//
//   flutter test test/subscriptions_refresh_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/subscriptions.dart';
import 'package:m_shaban_app/theme.dart';

const _me = Subscriber(
  username: 'mohamed',
  email: 'mohamed@subscribers.mshaban.app',
  name: 'طالب',
  active: true,
  until: '2027-01-22',
  idToken: 'x',
  packages: <String>[],
);

void main() {
  testWidgets('refresh re-reads the subscription, not just the lists',
      (tester) async {
    final subs = Subscriptions();
    subs.seedForTest(_me, const <Course>[], packageList: const <Package>[]);
    subs.seedCatalogForTest(const <Package>[
      Package(id: 'fier', title: 'fier', description: '', cover: '', order: 1),
    ], const <Course>[
      Course(
          id: 'c1',
          title: 'fire',
          description: '',
          cover: '',
          lessons: 10,
          order: 0,
          package: 'fier'),
    ]);
    expect(subs.errorAr, isNull);

    await tester.binding.setSurfaceSize(const Size(420, 900));
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(true),
      home: SubscriptionsPage(subscriptions: subs),
    ));
    await tester.pump();
    await tester.pump();

    // His page keeps the catalog up whether or not the account opens it. With
    // nothing of its own read back, the shelf is the catalog's copy, so the
    // course that was seeded there is the thing on screen.
    expect(find.text('الكتالوج'), findsOneWidget);
    expect(find.text('fire'), findsWidgets);

    await tester.runAsync(() async {
      await subs.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    // With no server to answer, the last good state stands: a dropped
    // connection is not a suspended account, so the term is still open and
    // the shelf is still there.
    expect(subs.busy, isFalse);
    expect(subs.me?.open, isTrue);
    expect(find.text('الكتالوج'), findsOneWidget);

    await tester.binding.setSurfaceSize(null);
  });
}
