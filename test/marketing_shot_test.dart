// «احمي كورسك» as it is drawn in the app, so the one line about the staff
// build can be pointed at by its place on the page.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/marketing_page.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the marketing page, with the staff line in place', (tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_fonts);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: MarketingPage(ar: true),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('نسخة الأدمن ليك'), findsOneWidget);
    expect(find.text('نسخة ستاف ليك'), findsNothing);
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
    final data =
        await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
    final dir = Directory('test/shots')..createSync(recursive: true);
    File('${dir.path}/marketing-staff-line.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  });
}
