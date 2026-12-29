// The two places where the Arabic text ran past the edge of its rail.
//
// Both were found by rendering the app, not by reading it: the side rail's
// support row (28px) and a settings row (70px). These checks draw the same two
// screens at the same sizes, in Arabic, in both themes, and fail if anything
// overflows again.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/lock_service.dart';
import 'package:m_shaban_app/main.dart';
import 'package:m_shaban_app/settings_page.dart';
import 'package:m_shaban_app/splash_screen.dart';

class _SignedIn extends AuthService {
  _SignedIn() {
    user = const AuthUser(
      id: 'overflow-uid',
      email: 'student@example.com',
      name: 'Student',
      phone: '',
    );
    ready = true;
  }
}

AppState _arabicState({bool dark = false}) {
  final state = AppState(
    lock: LockService(biometrics: FakeBiometrics(), store: MemoryLockStore()),
    authService: _SignedIn(),
  );
  state.ready = true;
  state.onboarded = true;
  state.permsAsked = true;
  state.locked = false;
  state.ar = true;
  state.dark = dark;
  return state;
}

/// The opening decodes its pictures in real time and then runs its own three
/// seconds, so real time and frames are interleaved until it is done.
Future<void> _pastOpening(WidgetTester tester) async {
  var ms = 0;
  while (find.byType(SplashScreen).evaluate().isNotEmpty && ms < 12000) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 100));
    ms += 100;
  }
  await tester.pump(const Duration(milliseconds: 300));
}

/// Every overflow the framework reports while this widget is on screen.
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

  testWidgets('the side rail keeps its support row inside the rail',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MSApp(state: _arabicState()));
    await tester.pump();
    await _pastOpening(tester);

    // The rail is on screen with the support row in it.
    expect(find.text('تواصل مع الدعم'), findsOneWidget);
    expect(_overflows(tester), isEmpty,
        reason: 'the Arabic support row must fit the rail');
  });

  testWidgets('the settings rows fit, light and dark', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    for (final dark in <bool>[false, true]) {
      await tester.pumpWidget(MSApp(state: _arabicState(dark: dark)));
      await tester.pump();
      await _pastOpening(tester);

      await tester.tap(find.text('الإعدادات').last);
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(SettingsPage), findsOneWidget);
      expect(_overflows(tester), isEmpty,
          reason: 'no settings row may run past the rail (dark: $dark)');
    }
  });
}
