// Two promises about the bell: the badge counts what is unread, not what is
// stored, and the page can empty itself in one tap.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:m_shaban_app/account_scope.dart';
import 'package:m_shaban_app/main.dart' show AppScope, AppState, RootShell;
import 'package:m_shaban_app/notices.dart';
import 'package:m_shaban_app/notifications_page.dart';
import 'package:m_shaban_app/theme.dart';

AppNotice _notice(String id, {bool read = false}) =>
    AppNotice(id: id, kind: NoticeKind.general, title: 'عنوان $id', body: 'نص')
      ..read = read;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountScope.secrets = MemorySecretStore();
    await AccountScope.use('u1');
  });

  testWidgets('the badge counts the unread ones, not the list',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = AppState()
      ..ready = true
      ..onboarded = true
      ..ar = true;
    state.notices.addAll(<AppNotice>[
      _notice('a'),
      _notice('b'),
      _notice('c', read: true),
    ]);
    expect(state.notices.length, 3);
    expect(state.unreadCount, 2);

    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: buildTheme(false),
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
          home: const RootShell(desktopOverride: false),
        ),
      ),
    );
    await tester.pump();

    final badge = find.byKey(const ValueKey('bell-badge'));
    expect(badge, findsOneWidget);
    expect((tester.widget<Text>(badge)).data, '2');

    // Reading them all takes the badge away entirely.
    state.markNoticesRead();
    await tester.pump();
    expect(find.byKey(const ValueKey('bell-badge')), findsNothing);
  });

  testWidgets('one tap clears every message, and the store with it',
      (tester) async {
    final state = AppState()..ar = true;
    state.notices.addAll(<AppNotice>[
      _notice('a'),
      _notice('b'),
      _notice('c', read: true),
    ]);

    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: buildTheme(false),
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
          home: const NotificationsPage(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('حذف جميع الرسائل'), findsOneWidget);
    await tester.tap(find.text('حذف جميع الرسائل'));
    await tester.pumpAndSettle();

    // It asks once: nothing is gone until the second tap.
    expect(find.text('هتتمسح كل الرسائل من الجرس، ومش هينفع ترجعها.'),
        findsOneWidget);
    expect(state.notices.length, 3);

    await tester.tap(find.text('حذف جميع الرسائل').last);
    await tester.pumpAndSettle();

    expect(state.notices, isEmpty);
    expect(state.unreadCount, 0);
    expect(find.text('لا توجد إشعارات بعد'), findsOneWidget);
    // The store is written empty, not left behind for the next launch.
    final stored = await AccountScope.getStringList('ms_notices');
    expect(stored, isEmpty);
  });
}
