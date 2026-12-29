// Renders the app's own screens with a candidate typeface bundled, at phone
// size, so a font can be chosen by looking at it rather than imagining it.
// Not part of the app, and not run by CI.
//
//   FONT_FAMILY="Cairo" FONT_TAG="cairo" \
//   FONT_FILES="assets/Cairo-Regular.ttf,assets/Cairo-SemiBold.ttf,assets/Cairo-Bold.ttf" \
//   flutter test test/font_shots_test.dart
//
// The Latin companion is loaded beside it when LATIN_FAMILY is set: Flutter
// falls through to it for the characters the Arabic face does not carry.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/main.dart' show AppScope, AppState, RootShell;
import 'package:m_shaban_app/theme.dart';

String _env(String key, String fallback) {
  final v = Platform.environment[key];
  return (v == null || v.trim().isEmpty) ? fallback : v.trim();
}

List<String> _files(String key, List<String> fallback) {
  final v = Platform.environment[key];
  if (v == null || v.trim().isEmpty) return fallback;
  return v.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
}

// The face the app draws, unless another one is named on the command line:
// the point of this file is a shot of a font, and the default has to be the
// font the student actually sees.
final String _family = _env('FONT_FAMILY', 'SFArabic');
final String _tag = _env('FONT_TAG', 'sfarabic');
final List<String> _fontFiles = _files('FONT_FILES', const [
  'assets/SFArabic-Semibold.ttf',
]);
final String? _latinFamily =
    (Platform.environment['LATIN_FAMILY'] ?? '').trim().isEmpty
        ? null
        : Platform.environment['LATIN_FAMILY']!.trim();
final List<String> _latinFiles = _files('LATIN_FILES', const []);

/// A font file from disk when the path is absolute (a candidate that is not
/// part of the app), otherwise an asset the build already carries.
Future<ByteData> _fontBytes(String path) async {
  final f = File(path);
  if (f.isAbsolute && f.existsSync()) {
    return ByteData.view((await f.readAsBytes()).buffer);
  }
  return rootBundle.load(path);
}

Future<void> _loadFonts() async {
  final loader = FontLoader(_family);
  for (final p in _fontFiles) {
    loader.addFont(_fontBytes(p));
  }
  await loader.load();
  final latinFamily = _latinFamily;
  if (latinFamily != null && _latinFiles.isNotEmpty) {
    final latin = FontLoader(latinFamily);
    for (final p in _latinFiles) {
      latin.addFont(_fontBytes(p));
    }
    await latin.load();
  }
  final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/'
      'material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final bytes = await icons.readAsBytes();
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await l.load();
  }
}

const _assets = <String>[
  'assets/header_lockup.png',
  'assets/header_lockup_dark.png',
  'assets/logo.png',
  'assets/logo_dark.png',
  'assets/intro_name.png',
  'assets/intro_name_dark.png',
];

AppState _state({required bool dark}) {
  final state = AppState();
  state.ready = true;
  state.onboarded = true;
  state.ar = true;
  state.dark = dark;
  state.auth.user = AuthUser(
    id: 'u1',
    email: 'eng.m.shaban.kfs@gmail.com',
    name: 'Mohamed Shaban',
    phone: '+201094517814',
  );
  return state;
}

Future<void> _precache(WidgetTester tester, Finder root) async {
  await tester.runAsync(() async {
    for (final p in _assets) {
      await precacheImage(AssetImage(p), tester.element(root));
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
  });
}

final double _scale =
    double.tryParse(Platform.environment['SHOT_SCALE'] ?? '') ?? 2.0;

Future<void> _save(WidgetTester tester, Key key, String name) async {
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: _scale));
  final data =
      await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/font_shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('home $mode $_tag', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.runAsync(_loadFonts);

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: AppScope(
            state: _state(dark: dark),
            child: MaterialApp(
              theme: buildTheme(dark, family: _family),
              debugShowCheckedModeBanner: false,
              builder: (context, child) => Directionality(
                textDirection: TextDirection.rtl,
                child: child!,
              ),
              home: const RootShell(desktopOverride: false),
            ),
          ),
        ),
      );
      await tester.pump();
      await _precache(tester, find.byType(RootShell));
      await tester.pump();
      // Past the wordmark's wipe, where the header holds still.
      await tester.pump(const Duration(milliseconds: 3000));
      await _save(tester, key, '${_tag}_home_$mode');
    });
  }
}
