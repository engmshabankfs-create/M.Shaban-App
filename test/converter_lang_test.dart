// The converter in both of its own languages, inside the app. Not part of the
// app.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/converter_page.dart';
import 'package:m_shaban_app/main.dart' show AppScope, AppState;
import 'package:m_shaban_app/theme.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader('SFArabic');
  loader.addFont(rootBundle.load('assets/SFArabic-Semibold.ttf'));
  await loader.load();
  final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/'
      'material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final bytes = await icons.readAsBytes();
    final l = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.view(bytes.buffer)));
    await l.load();
  }
}

Future<void> _save(WidgetTester tester, Key key, String name) async {
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final data = await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

AppState _state(bool dark) {
  final state = AppState();
  state.ready = true;
  state.onboarded = true;
  state.ar = true; // the app is Arabic; the tool must not follow it
  state.dark = dark;
  state.auth.user = AuthUser(
    id: 'u1',
    email: 'eng.m.shaban.kfs@gmail.com',
    name: 'Mohamed Shaban',
    phone: '+201094517814',
  );
  state.auth.ready = true;
  return state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final dark in [false, true]) {
    testWidgets('converter both languages ${dark ? 'dark' : 'light'}', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.runAsync(_loadFonts);

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: AppScope(
            state: _state(dark),
            child: MaterialApp(
              theme: buildTheme(dark),
              debugShowCheckedModeBanner: false,
              home: const ConverterPage(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _save(tester, key, 'converter_en_${dark ? 'dark' : 'light'}');

      // The tool's own switch: it must not touch the app's language.
      await tester.tap(find.byIcon(Icons.translate_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _save(tester, key, 'converter_ar_${dark ? 'dark' : 'light'}');
    });
  }
}
