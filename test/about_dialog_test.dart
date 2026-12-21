// The About dialog, after the graphics row was removed and the description
// made general. Not part of the app.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/main.dart' show AppScope, AppState;
import 'package:m_shaban_app/settings_page.dart';
import 'package:m_shaban_app/theme.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader('SFArabic');
  loader.addFont(rootBundle.load('assets/SFArabic-Semibold.ttf'));
  await loader.load();
  final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/'
      'material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final bytes = await icons.readAsBytes();
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await l.load();
  }
}

Future<void> _save(WidgetTester tester, Key key, String name) async {
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final data =
      await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

AppState _state(bool dark, bool ar) {
  final state = AppState();
  state.ready = true;
  state.onboarded = true;
  state.ar = ar;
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
    for (final ar in [true, false]) {
      testWidgets('about dialog ${ar ? 'ar' : 'en'} ${dark ? 'dark' : 'light'}',
          (tester) async {
        tester.view.physicalSize = const Size(360, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.runAsync(_loadFonts);

        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: AppScope(
              state: _state(dark, ar),
              child: MaterialApp(
                theme: buildTheme(dark),
                debugShowCheckedModeBanner: false,
                home: const Scaffold(body: SettingsPage(showLockup: false)),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pump();

        final aboutRow = find.text(ar ? 'عن التطبيق' : 'About');
        await tester.scrollUntilVisible(aboutRow, 200,
            scrollable: find.byType(Scrollable).first);
        await tester.tap(aboutRow);
        await tester.pumpAndSettle();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        // ignore: avoid_print
        print('DIALOGS ' + find.byType(AlertDialog).evaluate().length.toString() + ' TEXTS ' + tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').take(25).join(' | '));

        // The removed row must not come back, and the description must not
        // name any discipline.
        expect(find.textContaining('كرت الشاشة'), findsNothing);
        expect(find.textContaining('Graphics'), findsNothing);
        expect(find.textContaining('HVAC'), findsNothing);
        expect(find.textContaining('سباكة'), findsNothing);
        expect(
            find.textContaining(ar ? 'تطبيق أدوات هندسية' : 'An engineering tools app'),
            findsOneWidget);

        await _save(tester, key, 'about_${ar ? 'ar' : 'en'}_${dark ? 'dark' : 'light'}');
      });
    }
  }
}
