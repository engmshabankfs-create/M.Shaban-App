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
    // The opening decodes its pictures before it moves at all, so the animation
    // clock only starts once they are here: real time for the decode, then the
    // frames are the animation's own three seconds.
    // Real time for the decode, animation time for the frames: the two are
    // interleaved until the opening says it is done.
    var animationMs = 0;
    while (done == 0 && animationMs < 12000) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 100));
      animationMs += 100;
    }
    expect(done, 1, reason: 'the opening never reported that it finished');
    expect(animationMs, greaterThanOrEqualTo(3000),
        reason: 'the opening was cut before its own three seconds');
  });

  testWidgets('the app paints the opening before the storage reads finish',
      (tester) async {
    final state = _SlowState();
    await tester.pumpWidget(MSApp(state: state));
    await tester.pump();

    expect(find.byType(SplashScreen), findsOneWidget,
        reason: 'the first frame must be the opening, not an empty window');
    // The reads now wait for the opening: nothing is read while it plays.
    expect(state.started, isFalse,
        reason: 'the opening paints before anything is read');

    // The opening finishes, and only then do the reads start: the app shows the
    // quiet loading screen until they land.
    var ms = 0;
    while (!state.started && ms < 12000) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 100));
      ms += 100;
    }
    expect(state.started, isTrue, reason: 'the reads start after the opening');
    expect(state.ready, isFalse, reason: 'a slow read still shows the loading');

    // Let the slow read land and the tree go, so nothing is left running.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2200)));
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
