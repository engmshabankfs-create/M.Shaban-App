// The way back on a page's own bar, and the mobile number on the account page.
//
// Every one of these five screens left the back button to the bar's automatic
// leading, which follows the text direction and so put it on the right in
// Arabic. They draw it themselves now, on the end the language reads towards.
// The number under it was drawn inside an Arabic row, which turned the leading
// plus into a trailing one. Both are checked here at the size of a phone, in
// the four combinations of language and theme.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/account_page.dart';
import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/lock_service.dart';
import 'package:m_shaban_app/main.dart';
import 'package:m_shaban_app/marketing_page.dart';
import 'package:m_shaban_app/notifications_page.dart';
import 'package:m_shaban_app/subscriptions.dart';
import 'package:m_shaban_app/welcome_page.dart';

class _SignedIn extends AuthService {
  _SignedIn() {
    user = const AuthUser(
      id: 'back-uid',
      email: 'student@example.com',
      name: 'Student',
      phone: '+201094517814',
    );
    ready = true;
  }
}

AppState _state({required bool ar, bool dark = false}) {
  final state = AppState(
    lock: LockService(biometrics: FakeBiometrics(), store: MemoryLockStore()),
    authService: _SignedIn(),
  );
  state.ready = true;
  state.onboarded = true;
  state.permsAsked = true;
  state.locked = false;
  state.ar = ar;
  state.dark = dark;
  return state;
}

/// One page, alone, in the language and theme asked for.
Widget _host(AppState state, Widget page) {
  return AppScope(
    state: state,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
          brightness: state.dark ? Brightness.dark : Brightness.light),
      home: Directionality(
        textDirection: state.ar ? TextDirection.rtl : TextDirection.ltr,
        child: page,
      ),
    ),
  );
}

/// The five screens, each in the language it was asked for.
Map<String, Widget> _pages(AppState state) => <String, Widget>{
      'the account screen': const AccountPage(),
      'the bell': const NotificationsPage(),
      'protect your course': MarketingPage(ar: state.ar),
      'language and appearance': const WelcomePage(editing: true),
      'a package': PackagePage(
        ar: state.ar,
        packageId: 'p1',
        title: state.ar ? 'باكدج' : 'Package',
        courses: const <Course>[],
        subs: Subscriptions(),
      ),
    };

List<String> _overflows(WidgetTester tester) {
  final found = <String>[];
  Object? error = tester.takeException();
  while (error != null) {
    final text = error.toString();
    if (text.contains('overflowed')) found.add(text.split('\n').first);
    error = tester.takeException();
  }
  return found;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the way back sits on the end each language reads towards',
      (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    for (final ar in <bool>[true, false]) {
      for (final dark in <bool>[false, true]) {
        final state = _state(ar: ar, dark: dark);
        for (final entry in _pages(state).entries) {
          await tester.pumpWidget(_host(state, entry.value));
          await tester.pump();

          final back = find.descendant(
            of: find.byType(AppBar),
            matching: find.byIcon(Icons.arrow_back_rounded),
          );
          expect(back, findsOneWidget,
              reason: '${entry.key} has no way back in its bar');
          final x = tester.getCenter(back).dx;
          final middle = tester.view.physicalSize.width /
              tester.view.devicePixelRatio /
              2;
          // Far left in Arabic, far right in English.
          expect(ar ? x < middle : x > middle, isTrue,
              reason: '${entry.key}: the way back is on the wrong end '
                  '(ar: $ar, dark: $dark, x: $x, middle: $middle)');
          expect(_overflows(tester), isEmpty,
              reason: '${entry.key} overflows (ar: $ar, dark: $dark)');
        }
      }
    }
  });

  testWidgets('the mobile number is drawn left to right in Arabic',
      (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(_state(ar: true), const AccountPage()));
    await tester.pump();

    final number = tester.widget<Text>(find.text('+201094517814'));
    expect(number.textDirection, TextDirection.ltr,
        reason: 'a number is written left to right in every language');
  });
}
