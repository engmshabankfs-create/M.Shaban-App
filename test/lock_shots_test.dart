// Renders the app-lock section of the student app exactly as the current code
// draws it, so the staff build can be brought to the same shape. Not part of
// the app.
//
//   flutter test test/lock_shots_test.dart

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/lock_service.dart';
import 'package:m_shaban_app/lock_screen.dart';
import 'package:m_shaban_app/main.dart' show AppScope, AppState;
import 'package:m_shaban_app/settings_page.dart';
import 'package:m_shaban_app/strings.dart';
import 'package:m_shaban_app/theme.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader('SFArabic')
    ..addFont(rootBundle.load('assets/SFArabic-Semibold.ttf'));
  await loader.load();
  final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/'
      'artifacts/material_fonts/MaterialIcons-Regular.otf');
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
  // ignore: avoid_print
  print('SHOT $name boundary=${boundary.size} '
      'view=${tester.view.physicalSize}/${tester.view.devicePixelRatio}');
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final data =
      await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

Future<AppState> _state({bool enabled = false, bool passcode = false}) async {
  final lock = LockService(
    biometrics: FakeBiometrics(available: true),
    store: MemoryLockStore(),
  );
  await lock.init();
  if (passcode) await lock.setPasscode('1234');
  if (enabled) await lock.enable();
  final state = AppState(lock: lock);
  state.ready = true;
  state.onboarded = true;
  state.ar = true;
  return state;
}

Future<Key> _settings(WidgetTester tester, AppState state) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: AppScope(
        state: state,
        child: MaterialApp(
          theme: buildTheme(false),
          debugShowCheckedModeBanner: false,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
          home: const Scaffold(body: SettingsPage()),
        ),
      ),
    ),
  );
  await tester.pump();
  return key;
}

void main() {
  testWidgets('the lock section, off and on', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);

    // Off, nothing set yet.
    var key = await _settings(tester, await _state());
    await tester.scrollUntilVisible(find.text('الرقم السري الاحتياطي'), 250,
        scrollable: find.byType(Scrollable).first);
    // Back up a little so the group label and the switch are in the frame too.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 150));
    await tester.pump();
    await _save(tester, key, 'lock_section_off');

    // On, with a passcode: the row shows the dots.
    key = await _settings(tester, await _state(enabled: true, passcode: true));
    await tester.scrollUntilVisible(find.text('الرقم السري الاحتياطي'), 250,
        scrollable: find.byType(Scrollable).first);
    // Back up a little so the group label and the switch are in the frame too.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 150));
    await tester.pump();
    await _save(tester, key, 'lock_section_on');
  });

  testWidgets('turning the switch on asks for the backup passcode',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);

    final key = await _settings(tester, await _state());
    await tester.scrollUntilVisible(find.text('الرقم السري الاحتياطي'), 250,
        scrollable: find.byType(Scrollable).first);
    // Back up a little so the group label and the switch are in the frame too.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 150));
    await tester.pump();
    await tester.ensureVisible(find.byType(Switch).first);
    await tester.pump();
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await _save(tester, key, 'lock_ask_passcode');

    // Type four digits and confirm: the second box asks for the same number.
    await tester.enterText(find.byType(TextField).last, '1234');
    await tester.pump();
    await tester.tap(find.text('تأكيد').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await _save(tester, key, 'lock_confirm_passcode');
  });

  testWidgets('the backup passcode row opens the same box', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);

    final key =
        await _settings(tester, await _state(enabled: true, passcode: true));
    await tester.scrollUntilVisible(find.text('الرقم السري الاحتياطي'), 250,
        scrollable: find.byType(Scrollable).first);
    // Back up a little so the group label and the switch are in the frame too.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 150));
    await tester.pump();
    await tester.tap(find.text('الرقم السري الاحتياطي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await _save(tester, key, 'lock_change_passcode');
  });

  Future<void> pumpLock(WidgetTester tester, bool bio, Key key) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(false),
      home: LockScreen(
        s: S(true),
        biometricsAvailable: bio,
        onBiometric: () {},
        onPasscode: () {},
      ),
    ));
    await tester.pump();
    await tester.runAsync(() async {
      await precacheImage(const AssetImage('assets/logo.png'),
          tester.element(find.byType(LockScreen)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: buildTheme(false),
          debugShowCheckedModeBanner: false,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
          home: Scaffold(
            backgroundColor: kNavy,
            body: LockScreen(
              s: S(true),
              biometricsAvailable: bio,
              onBiometric: () {},
              onPasscode: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  testWidgets('the lock screen locked by fingerprint', (tester) async {
    final key = GlobalKey();
    await pumpLock(tester, true, key);
    await _save(tester, key, 'lock_screen_fingerprint');
  });

  testWidgets('the lock screen locked by passcode only', (tester) async {
    final key = GlobalKey();
    await pumpLock(tester, false, key);
    await _save(tester, key, 'lock_screen_passcode');
  });

  testWidgets('the passcode box on the lock screen', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_loadFonts);

    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: buildTheme(false),
          debugShowCheckedModeBanner: false,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
          home: Builder(
            builder: (context) => LockScreen(
              s: S(true),
              biometricsAvailable: true,
              onBiometric: () {},
              onPasscode: () => askPasscode(context, S(true),
                  title: S(true).enterPasscodeTitle),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('استخدم الرقم السري'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await _save(tester, key, 'lock_enter_passcode');
  });
}
