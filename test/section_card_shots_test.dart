// The tool card in a section screen, rendered from the real widget.
//
//    flutter test test/section_card_shots_test.dart
//
// The card used to be 171 tall with two fixed text boxes, and the second line
// of the English name was cut off. This renders the three tools whose English
// names are the longest, in both languages, and asserts nothing overflows.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/main.dart';
import 'package:m_shaban_app/section_page.dart';
import 'package:m_shaban_app/tools_data.dart';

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

AppState _state({required bool ar}) {
  final state = AppState();
  state.ready = true;
  state.onboarded = true;
  state.ar = ar;
  state.dark = false;
  return state;
}

Future<void> _render(WidgetTester tester, {required bool ar}) async {
  tester.view.physicalSize = const Size(390, 560);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_fonts);
  final hvac = kCards.firstWhere((t) => t.id == 'hvac');
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: AppScope(
        state: _state(ar: ar),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Directionality(
            textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
            child: SectionPage(tool: hvac),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 200));
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final data =
      await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/section-card-${ar ? 'ar' : 'en'}.png')
      .writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final hvac = kCards.firstWhere((t) => t.id == 'hvac');

  for (final ar in [false, true]) {
    testWidgets('section cards: ${ar ? 'Arabic' : 'English'}, nothing cut',
        (tester) async {
      await _render(tester, ar: ar);
      // A name that does not fit shows up as a Flutter overflow, which the
      // test binding records as an exception.
      expect(tester.takeException(), isNull,
          reason: 'the card must not overflow');
      for (final sub in hvac.sub) {
        expect(find.text(ar ? sub.ar : sub.en), findsWidgets);
      }
    });
  }
}
