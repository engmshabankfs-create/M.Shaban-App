// The lesson does not outlive the term. These tests drive the real player: the
// term is read from the state the app already holds every half minute, and the
// subscription document is re-read on its own five-minute beat.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/mshv.dart';
import 'package:m_shaban_app/player.dart';
import 'package:m_shaban_app/subscriptions.dart';
import 'package:m_shaban_app/theme.dart';

/// A source the player can open without a lesson on disk: a valid header and a
/// body nothing ever reads, because the harness draws the surface itself.
MshvSource _fakeSource() {
  const bodyLength = 1024;
  final whole = Uint8List(40 + bodyLength);
  whole.setRange(0, 8, 'MSHVID01'.codeUnits);
  final data = ByteData.sublistView(whole);
  data.setUint16(8, 1, Endian.little);
  data.setUint16(10, 1, Endian.little);
  for (var i = 16; i < 32; i++) {
    whole[i] = i;
  }
  data.setUint64(32, bodyLength, Endian.little);
  return MshvSource.bytes(
    whole,
    MshvKey(key: Uint8List(32), iv: Uint8List(16)),
  );
}

Subscriber _sub({String? until, bool active = true}) => Subscriber(
      username: 'test',
      email: 'test@subscribers.mshaban.app',
      name: 'Test Subscriber',
      active: active,
      until: until,
      idToken: 'test-token',
      packages: const <String>['full'],
    );

Future<void> _open(WidgetTester tester, Subscriptions subs) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(false),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
      home: PlayerPage(
        subs: subs,
        title: 'درس',
        open: () async => _fakeSource(),
        surfaceBuilder: (_) => const ColoredBox(color: Colors.black),
      ),
    ),
  );
  // The player opens the source and starts the loopback server for real.
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// Time passes with the app in front: the fake clock for the timers, real time
/// for the reads they start.
Future<void> _play(WidgetTester tester, Duration total) async {
  var left = total;
  while (left > Duration.zero) {
    await tester.pump(const Duration(seconds: 30));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    left -= const Duration(seconds: 30);
  }
  await tester.pump();
}

/// Puts the player away, which cancels its timers and stops its server.
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
  // The capture lock is given back 450ms after the player closes, so the frame
  // behind it cannot be caught on the way out: let that land too.
  await tester.pump(const Duration(milliseconds: 700));
  await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)));
  await tester.pump();
}

bool _locked(WidgetTester tester) =>
    find.text('اشتراكك وقف').evaluate().isNotEmpty;

bool _playing(WidgetTester tester) =>
    find.textContaining('بنتأكد').evaluate().isEmpty && !_locked(tester);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the decision reads the term, not only the flag', () {
    final subs = Subscriptions()..assumeOnlineForTest = true;
    subs.seedForTest(_sub(), const <Course>[]);
    expect(lessonMayPlay(subs), isTrue);

    subs.seedForTest(_sub(until: '2020-01-01'), const <Course>[]);
    expect(lessonMayPlay(subs), isFalse, reason: 'the term has run out');

    subs.seedForTest(_sub(active: false), const <Course>[]);
    expect(lessonMayPlay(subs), isFalse, reason: 'the account is off');

    subs.seedForTest(_sub(until: '2099-12-31'), const <Course>[]);
    expect(lessonMayPlay(subs), isTrue);
  });

  testWidgets('a subscriber in good standing is never interrupted',
      (tester) async {
    final subs = Subscriptions()..assumeOnlineForTest = true;
    subs.seedForTest(_sub(until: '2099-12-31'), const <Course>[]);
    await _open(tester, subs);
    expect(_playing(tester), isTrue, reason: 'the lesson started');

    await _play(tester, const Duration(minutes: 6));
    expect(_locked(tester), isFalse);
    await _close(tester);
  });

  testWidgets('a term that ends mid-lesson stops it, with no network',
      (tester) async {
    final subs = Subscriptions()..assumeOnlineForTest = true;
    subs.seedForTest(_sub(until: '2099-12-31'), const <Course>[]);
    await _open(tester, subs);
    expect(_playing(tester), isTrue);

    // The term runs out while he is watching. Nothing notifies: only the date
    // the app already holds has changed.
    subs.me = _sub(until: '2020-01-01');
    await _play(tester, const Duration(seconds: 60));
    expect(_locked(tester), isTrue);
    await _close(tester);
  });

  testWidgets('an account switched off mid-lesson stops at once',
      (tester) async {
    final subs = Subscriptions()..assumeOnlineForTest = true;
    subs.seedForTest(_sub(until: '2099-12-31'), const <Course>[]);
    await _open(tester, subs);
    expect(_playing(tester), isTrue);

    subs.setActiveForTest(false);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 900)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_locked(tester), isTrue);
    await _close(tester);
  });

  testWidgets('a connection that dropped fails nobody', (tester) async {
    // Not the test shortcut: the five-minute check really runs, finds no
    // network, and must change nothing.
    final subs = Subscriptions();
    subs.seedForTest(_sub(until: '2099-12-31'), const <Course>[]);
    await _open(tester, subs);
    expect(_playing(tester), isTrue);

    await _play(tester, const Duration(minutes: 6));
    expect(_locked(tester), isFalse);
    expect(subs.me?.active, isTrue);
    await _close(tester);
  });
}
