// Setting a passcode: one window, two fields, and an eye on each.
//
//    flutter test test/passcode_dialog_test.dart
//
// The old flow asked twice in a row: a typo in the second window closed it and
// the first code was already gone. This pins the new one: both boxes in the
// same window, the eye shows what was typed, and a mismatch stays put.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/lock_screen.dart';
import 'package:m_shaban_app/strings.dart';

Future<void> _fonts() async {
  for (final f in const [
    'assets/SFArabic-Semibold.ttf',
    'assets/SFArabic-Regular.ttf'
  ]) {
    final file = File(f);
    if (!file.existsSync()) continue;
    final bytes = await file.readAsBytes();
    for (final family in const ['SFArabic', 'Roboto']) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
  }
}

String? result;
final GlobalKey shotKey = GlobalKey();

Future<void> _open(WidgetTester tester, {bool ar = true}) async {
  result = 'not set';
  final s = S(ar);
  await tester.pumpWidget(
    RepaintBoundary(
      key: shotKey,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Directionality(
          textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await askNewPasscode(
                      context,
                      s,
                      title: s.setPasscodeTitle,
                      confirmTitle: s.confirmPasscodeTitle,
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('both boxes are in the same window', (tester) async {
    await _open(tester);
    expect(find.byType(TextField), findsNWidgets(2),
        reason: 'the code and its confirmation, side by side in one window');
  });

  testWidgets('the eye shows the code, and hides it again', (tester) async {
    await _open(tester);
    TextField field(int i) => tester.widgetList<TextField>(find.byType(TextField))
        .elementAt(i);
    expect(field(0).obscureText, isTrue);
    expect(field(1).obscureText, isTrue);

    // One eye per box, the first one first.
    await tester.tap(find.byIcon(Icons.visibility_rounded).first);
    await tester.pump();
    expect(field(0).obscureText, isFalse, reason: 'the code is shown');
    expect(field(1).obscureText, isTrue, reason: 'the other box stays hidden');

    await tester.tap(find.byIcon(Icons.visibility_off_rounded).first);
    await tester.pump();
    expect(field(0).obscureText, isTrue, reason: 'hidden again');
  });

  testWidgets('a mismatch stays in the window, and says so', (tester) async {
    await _open(tester);
    final s = S(true);
    await tester.enterText(find.byType(TextField).at(0), '1234');
    await tester.enterText(find.byType(TextField).at(1), '1235');
    await tester.tap(find.widgetWithText(FilledButton, s.confirm));
    await tester.pump();

    expect(find.byType(TextField), findsNWidgets(2),
        reason: 'the window is still there, nothing he typed was thrown away');
    expect(find.text(s.passcodeMismatch), findsOneWidget);
    expect(result, 'not set');
  });

  testWidgets('a short code is refused with its own line', (tester) async {
    await _open(tester);
    final s = S(true);
    await tester.enterText(find.byType(TextField).at(0), '12');
    await tester.enterText(find.byType(TextField).at(1), '12');
    await tester.tap(find.widgetWithText(FilledButton, s.confirm));
    await tester.pump();
    // The hint is also the placeholder of the box, so the line shows twice:
    // once grey inside the box, once red under it.
    expect(find.text(s.passcodeHint), findsWidgets);
    expect(result, 'not set');
  });

  testWidgets('two equal codes give the code back', (tester) async {
    await _open(tester);
    final s = S(true);
    await tester.enterText(find.byType(TextField).at(0), '2468');
    await tester.enterText(find.byType(TextField).at(1), '2468');
    await tester.tap(find.widgetWithText(FilledButton, s.confirm));
    await tester.pumpAndSettle();
    expect(result, '2468');
  });

  testWidgets('cancel gives nothing back', (tester) async {
    await _open(tester);
    final s = S(true);
    await tester.tap(find.widgetWithText(TextButton, s.cancel));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });

  testWidgets('the window as it looks, in Arabic and English', (tester) async {
    tester.view.physicalSize = const Size(420, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_fonts);
    for (final ar in [true, false]) {
      await _open(tester, ar: ar);
      await tester.enterText(find.byType(TextField).at(0), '1234');
      await tester.enterText(find.byType(TextField).at(1), '1235');
      final s = S(ar);
      await tester.tap(find.widgetWithText(FilledButton, s.confirm));
      await tester.pump(const Duration(milliseconds: 100));
      final boundary =
          tester.renderObject<RenderRepaintBoundary>(find.byKey(shotKey));
      final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
      final data = await tester
          .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
      final dir = Directory('test/shots')..createSync(recursive: true);
      File('${dir.path}/passcode-dialog-${ar ? 'ar' : 'en'}.png')
          .writeAsBytesSync(data!.buffer.asUint8List());
      // Close it before the next language opens it again.
      await tester.tap(find.widgetWithText(TextButton, s.cancel));
      await tester.pumpAndSettle();
    }
  });
}
