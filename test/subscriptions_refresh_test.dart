// The refresh button on the empty-package card: it must re-read the
// subscription document itself, not only the course lists.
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
    expect(subs.errorAr, isNull);

    await tester.binding.setSurfaceSize(const Size(420, 900));
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(true),
      home: SubscriptionsPage(subscriptions: subs),
    ));
    await tester.pump();
    await tester.pump();

    expect(find.text('مفيش باكدج مفتوح لسه'), findsOneWidget);
    expect(find.text('كلم خدمة العملاء'), findsOneWidget);
    expect(find.text('تحديث'), findsOneWidget);

    await tester.tap(find.text('تحديث'));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    });
    await tester.pump();

    // The subscription read was attempted. Without a reachable server it comes
    // back as an error on the subscription itself; the old button never touched
    // this field, because it only re-read the course lists.
    expect(subs.errorAr, isNotNull);
    expect(subs.busy, isFalse);

    await tester.binding.setSurfaceSize(null);
  });
}
