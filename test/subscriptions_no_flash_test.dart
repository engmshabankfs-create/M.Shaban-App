// Proves the subscriptions section never draws the sign-in form while it is
// still checking for a stored session: the branded loading screen is on screen
// for the whole check, and the form appears only after the check says there is
// no session.
//
//   flutter test test/subscriptions_no_flash_test.dart
//
// Set SHOTS=/some/dir to also write PNG frames of what the section shows.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/subscriptions.dart';

/// A section whose session check only finishes when the test says so.
class _SlowSubs extends Subscriptions {
  final Completer<void> gate = Completer<void>();

  @override
  Future<void> restore() async {
    checking = true;
    notifyListeners();
    await gate.future;
    checking = false;
    notifyListeners();
  }
}

final GlobalKey _shotKey = GlobalKey();

Future<void> _shot(String name) async {
  final dir = Platform.environment['SHOTS'];
  if (dir == null) return;
  final boundary =
      _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 2);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  Directory(dir).createSync(recursive: true);
  File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  testWidgets('the sign-in form is never drawn while the session is checked',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 760));
    final subs = _SlowSubs();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: RepaintBoundary(
        key: _shotKey,
        child: SubscriptionsPage(subscriptions: subs),
      ),
    ));

    // The very first frame: the check has started and nothing is known yet.
    await tester.pump();
    expect(find.byType(TextField), findsNothing,
        reason: 'the sign-in form must not exist before the check finishes');
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('بنتأكد من حسابك…'), findsOneWidget);
    await tester.runAsync(() => _shot('subs_checking_0'));

    // Twenty more frames while the check is still in flight: still no form.
    for (var i = 1; i <= 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(TextField), findsNothing,
          reason: 'frame $i drew the sign-in form before the check finished');
    }
    await tester.runAsync(() => _shot('subs_checking_20'));

    // The check comes back with no session: now, and only now, the form.
    subs.gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsWidgets);
    expect(find.text('بنتأكد من حسابك…'), findsNothing);
    await tester.runAsync(() => _shot('subs_signin_after_check'));

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('a restored session goes straight to the account, no form',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 760));
    final subs = _SlowSubs();
    subs.seedForTest(
      const Subscriber(
        username: 'mohamed',
        email: 'mohamed@subscribers.mshaban.app',
        name: 'Mohamed',
        active: true,
        until: '',
        idToken: 'x',
        packages: <String>['full'],
      ),
      const <Course>[],
    );
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: SubscriptionsPage(subscriptions: subs),
    ));
    await tester.pump();
    expect(find.byType(TextField), findsNothing);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(TextField), findsNothing,
          reason: 'a signed-in student must never see the sign-in form');
    }
    await tester.binding.setSurfaceSize(null);
  });
}
