// The fingerprint must never be a trap: cancelling it lands on the passcode,
// and the sheet does not come back on its own.
// Not part of the app.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/lock_service.dart';
import 'package:m_shaban_app/main.dart' show AppGate, AppScope, AppState;
import 'package:m_shaban_app/theme.dart';

class _CancellingBiometrics implements Biometrics {
  int calls = 0;
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<bool> authenticate(String reason) async {
    calls++;
    return false; // the student tapped cancel
  }
}

class _AcceptingBiometrics implements Biometrics {
  int calls = 0;
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<bool> authenticate(String reason) async {
    calls++;
    return true;
  }
}

Future<AppState> _locked({required Biometrics biometrics, String passcode = '1234'}) async {
  final lock = LockService(biometrics: biometrics, store: MemoryLockStore());
  await lock.init();
  await lock.setPasscode(passcode);
  await lock.enable();
  final state = AppState(lock: lock);
  state.ready = true;
  state.onboarded = true;
  state.ar = true;
  state.auth.ready = true;
  state.auth.user = AuthUser(
    id: 'u1',
    email: 'eng.m.shaban.kfs@gmail.com',
    name: 'Mohamed Shaban',
    phone: '+201094517814',
  );
  state.locked = true;
  return state;
}

Widget _app(AppState state) => AppScope(
      state: state,
      child: MaterialApp(
        theme: buildTheme(false),
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        ),
        home: const AppGate(),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('cancelling the fingerprint asks for the passcode instead',
      (tester) async {
    final bio = _CancellingBiometrics();
    final state = await _locked(biometrics: bio);
    await tester.pumpWidget(_app(state));
    // The opening plays first; the lock is reached when it ends.
    await tester.pump(const Duration(seconds: 7));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump();

    expect(bio.calls, 1, reason: 'the fingerprint is offered once');
    expect(find.byType(TextField), findsOneWidget,
        reason: 'cancelling must land on the passcode, not the lock screen only');

    await tester.enterText(find.byType(TextField), '1234');
    await tester.tap(find.text('تأكيد'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();

    expect(state.locked, isFalse, reason: 'the passcode opens the app');
  });

  testWidgets('a cancelled fingerprint does not come back on resume',
      (tester) async {
    final bio = _CancellingBiometrics();
    final state = await _locked(biometrics: bio);
    await tester.pumpWidget(_app(state));
    // The opening plays first; the lock is reached when it ends.
    await tester.pump(const Duration(seconds: 7));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump();
    expect(bio.calls, 1);

    // The sheet closing, the app resuming: the case that used to re-prompt.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();

    expect(bio.calls, 1, reason: 'the fingerprint must not re-fire on its own');
  });

  testWidgets('the fingerprint still unlocks when it is given', (tester) async {
    final bio = _AcceptingBiometrics();
    final state = await _locked(biometrics: bio);
    await tester.pumpWidget(_app(state));
    // The opening plays first; the lock is reached when it ends.
    await tester.pump(const Duration(seconds: 7));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump();

    expect(bio.calls, 1);
    expect(state.locked, isFalse);
  });
}
