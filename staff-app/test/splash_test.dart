import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff/splash_screen.dart';

void main() {
  testWidgets('the opening runs its full three seconds and then hands over',
      (tester) async {
    var done = 0;
    // the images are decoded for real, then the animation is driven by pumps
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
        home: SplashScreen(onDone: () => done++),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2500));
    expect(done, 0, reason: 'it must not hand over before its three seconds');

    await tester.pump(const Duration(milliseconds: 700));
    expect(done, 1, reason: 'it hands over once the three seconds are up');

    await tester.pump(const Duration(seconds: 3));
    expect(done, 1, reason: 'and only once');
  });
}
