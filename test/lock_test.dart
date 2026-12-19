import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/lock_service.dart';
import 'package:m_shaban_app/main.dart';

void main() {
  test('passcode is stored as a salted hash and verifies', () async {
    final store = MemoryLockStore();
    final lock = LockService(biometrics: FakeBiometrics(), store: store);
    await lock.init();

    expect(lock.enabled, isFalse);
    expect(lock.hasPasscode, isFalse);

    await lock.setPasscode('4821');
    expect(lock.hasPasscode, isTrue);

    // The passcode itself is never stored, only a salt and a hash.
    final stored = store.values.values.join('|');
    expect(stored.contains('4821'), isFalse);
    expect(store.values['lock_salt'], isNotNull);
    expect(store.values['lock_hash'], isNotNull);

    expect(await lock.verifyPasscode('4821'), isTrue);
    expect(await lock.verifyPasscode('4822'), isFalse);
    expect(await lock.verifyPasscode(''), isFalse);
  });

  test('enable, persist and reload', () async {
    final store = MemoryLockStore();
    final first = LockService(biometrics: FakeBiometrics(), store: store);
    await first.init();
    await first.setPasscode('1234');
    await first.enable();

    final second = LockService(biometrics: FakeBiometrics(), store: store);
    await second.init();
    expect(second.enabled, isTrue);
    expect(await second.verifyPasscode('1234'), isTrue);

    await second.disable();
    final third = LockService(biometrics: FakeBiometrics(), store: store);
    await third.init();
    expect(third.enabled, isFalse);
  });

  test('biometrics availability and prompt', () async {
    final fake = FakeBiometrics(available: true, result: true);
    final lock = LockService(biometrics: fake, store: MemoryLockStore());
    await lock.init();
    expect(lock.biometricsAvailable, isTrue);
    expect(await lock.tryBiometric('unlock'), isTrue);
    expect(fake.prompts, 1);

    final none = FakeBiometrics(available: false);
    final noBio = LockService(biometrics: none, store: MemoryLockStore());
    await noBio.init();
    expect(noBio.biometricsAvailable, isFalse);
    expect(await noBio.tryBiometric('unlock'), isFalse);
    expect(none.prompts, 0);
  });

  test('a different passcode replaces the old one', () async {
    final lock =
        LockService(biometrics: FakeBiometrics(), store: MemoryLockStore());
    await lock.init();
    await lock.setPasscode('1111');
    await lock.setPasscode('2222');
    expect(await lock.verifyPasscode('1111'), isFalse);
    expect(await lock.verifyPasscode('2222'), isTrue);
  });

  testWidgets('the app asks for the fingerprint on launch and unlocks', (
    tester,
  ) async {
    final fake = FakeBiometrics(available: true, result: false);
    final state = AppState(
      lock: LockService(biometrics: fake, store: MemoryLockStore()),
    );
    await state.lock.setPasscode('1234');
    await state.lock.enable();

    await tester.pumpWidget(MSApp(state: state));
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    // The splash is gone and the app is locked.
    expect(find.text('التطبيق مقفول'), findsOneWidget);
    expect(find.text('أدوات التكييف'), findsNothing);

    // The fingerprint succeeds, so the app opens.
    fake.result = true;
    await tester.tap(find.text('افتح ببصمة الإصبع'));
    await tester.pumpAndSettle();
    expect(find.text('التطبيق مقفول'), findsNothing);
    expect(find.text('أدوات التكييف'), findsOneWidget);
  });

  testWidgets('the passcode unlocks when the fingerprint is refused', (
    tester,
  ) async {
    final fake = FakeBiometrics(available: true, result: false);
    final state = AppState(
      lock: LockService(biometrics: fake, store: MemoryLockStore()),
    );
    await state.lock.setPasscode('4321');
    await state.lock.enable();

    await tester.pumpWidget(MSApp(state: state));
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
    expect(find.text('التطبيق مقفول'), findsOneWidget);

    await tester.tap(find.text('استخدم الرقم السري'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '4321');
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();

    expect(find.text('التطبيق مقفول'), findsNothing);
    expect(find.text('أدوات التكييف'), findsOneWidget);
  });

  testWidgets('a device without a fingerprint still locks with the passcode', (
    tester,
  ) async {
    final fake = FakeBiometrics(available: false);
    final state = AppState(
      lock: LockService(biometrics: fake, store: MemoryLockStore()),
    );
    await state.lock.setPasscode('1111');
    await state.lock.enable();

    await tester.pumpWidget(MSApp(state: state));
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    expect(find.text('التطبيق مقفول'), findsOneWidget);
    // No fingerprint button when the phone has none enrolled.
    expect(find.text('افتح ببصمة الإصبع'), findsNothing);
    expect(find.text('استخدم الرقم السري'), findsOneWidget);
  });
}
