// The sign-up screen: every field is required, and each one says which it is.
//
// A sign-up that goes through with an empty field leaves an account nobody can
// reach and a document with nothing in it. None of these cases reach the
// network: the screen stops before it calls signUp.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/auth_page.dart';
import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/lock_service.dart';
import 'package:m_shaban_app/main.dart';

AppState _state() {
  final state = AppState(
    lock: LockService(biometrics: FakeBiometrics(), store: MemoryLockStore()),
    authService: AuthService(),
  );
  state.ready = true;
  state.ar = true;
  return state;
}

Widget _host(AppState state) => AppScope(
      state: state,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: AuthPage(auth: state.auth),
        ),
      ),
    );

/// Fills the four fields with what it is given, then presses the button.
Future<void> _signUp(
  WidgetTester tester, {
  String name = '',
  String phone = '',
  String email = '',
  String password = '',
}) async {
  await tester.pumpWidget(_host(_state()));
  await tester.pump();
  final fields = find.byType(TextField);
  expect(fields, findsNWidgets(4));
  if (name.isNotEmpty) await tester.enterText(fields.at(0), name);
  if (phone.isNotEmpty) await tester.enterText(fields.at(1), phone);
  if (email.isNotEmpty) await tester.enterText(fields.at(2), email);
  if (password.isNotEmpty) await tester.enterText(fields.at(3), password);
  final button = find.text('إنشاء الحساب');
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('an empty name stops the sign-up', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await _signUp(tester,
        phone: '01094517814',
        email: 'student@example.com',
        password: 'secret123');
    expect(find.text('اكتب اسمك الأول واسم العائلة'), findsOneWidget);
  });

  testWidgets('an empty email stops the sign-up', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await _signUp(tester,
        name: 'أحمد علي', phone: '01094517814', password: 'secret123');
    expect(find.text('اكتب إيميلك'), findsOneWidget);
  });

  testWidgets('an empty mobile stops the sign-up', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await _signUp(tester,
        name: 'أحمد علي',
        email: 'student@example.com',
        password: 'secret123');
    expect(find.text('اكتب رقم موبايلك'), findsOneWidget);
  });

  testWidgets('an empty password stops the sign-up', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await _signUp(tester,
        name: 'أحمد علي',
        phone: '01094517814',
        email: 'student@example.com');
    expect(find.text('اكتب كلمة المرور'), findsOneWidget);
  });

  testWidgets('one word is not a name, and letters are not a number',
      (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await _signUp(tester,
        name: 'أحمد',
        phone: '01094517814',
        email: 'student@example.com',
        password: 'secret123');
    expect(find.text('اكتب الاسم الأول واسم العائلة'), findsOneWidget);

    await _signUp(tester,
        name: 'أحمد علي',
        phone: 'abc',
        email: 'student@example.com',
        password: 'secret123');
    expect(find.text('اكتب رقم موبايل صحيح'), findsOneWidget);
  });
}
