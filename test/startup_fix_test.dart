// The three launch fixes, each checked by behaviour rather than by reading the
// code: the opening ends when its animation ends, the app paints before the
// storage reads finish, and a hung Windows Hello check cannot stop the start.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/lock_service.dart';
import 'package:m_shaban_app/main.dart';
import 'package:m_shaban_app/splash_screen.dart';
import 'package:m_shaban_app/theme.dart';

class _HangingBiometrics implements Biometrics {
  @override
  Future<bool> isAvailable() => Completer<bool>().future; // never answers
  @override
  Future<bool> authenticate(String reason) async => false;
}

class _ThrowingBiometrics implements Biometrics {
  @override
  Future<bool> isAvailable() async => throw StateError('no Windows Hello');
  @override
  Future<bool> authenticate(String reason) async => false;
}

class _SlowState extends AppState {
  _SlowState() : super(lock: LockService(biometrics: _HangingBiometrics(), store: MemoryLockStore()));

  bool started = false;

  @override
  Future<void> init() async {
    started = true;
    await Future<void>.delayed(const Duration(seconds: 2));
    ready = true;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the opening ends when its animation ends', (tester) async {
    var done = 0;
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(false),
      home: SplashScreen(onDone: () => done++),
    ));
    // The pictures decode first; give them real time, as on a cold start.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();

    await tester.pump(const Duration(milliseconds: 2500));
    expect(done, 0, reason: 'the opening was cut before it finished');

    await tester.pump(const Duration(milliseconds: 700));
    expect(done, 1, reason: 'the opening never reported that it finished');
  });

  testWidgets('the app paints the opening before the storage reads finish',
      (tester) async {
    final state = _SlowState();
    await tester.pumpWidget(MSApp(state: state));
    await tester.pump();

    expect(find.byType(SplashScreen), findsOneWidget,
        reason: 'the first frame must be the opening, not an empty window');
    expect(state.started, isTrue);
    expect(state.ready, isFalse);

    // Let the safety cap fire and the tree go, so the test leaves nothing
    // running behind it.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 7));
  });

  test('a hung biometrics check cannot stop the lock from loading', () async {
    final lock = LockService(
      biometrics: _HangingBiometrics(),
      store: MemoryLockStore(),
    );
    final watch = Stopwatch()..start();
    await lock.init();
    watch.stop();
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    expect(lock.biometricsAvailable, isFalse);
  });

  test('a failing biometrics check cannot stop the lock from loading', () async {
    final lock = LockService(
      biometrics: _ThrowingBiometrics(),
      store: MemoryLockStore(),
    );
    await lock.init();
    expect(lock.biometricsAvailable, isFalse);
    expect(lock.enabled, isFalse);
  });

  test('the lock still reads its own settings', () async {
    final store = MemoryLockStore()..values['lock_enabled'] = '1';
    final lock = LockService(biometrics: _ThrowingBiometrics(), store: store);
    await lock.init();
    expect(lock.enabled, isTrue);
  });

  test('fonts load', () async {
    final loader = FontLoader('SFArabic');
    loader.addFont(rootBundle.load('assets/SFArabic-Semibold.ttf'));
    await loader.load();
  });
}
