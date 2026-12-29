// The five page bars with their way back, and the account row's number,
// rendered from the real widgets in Arabic.
//
//   SHOTS=/some/dir flutter test test/back_shots_test.dart

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/account_page.dart';
import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/lock_service.dart';
import 'package:m_shaban_app/main.dart' show AppScope, AppState;
import 'package:m_shaban_app/marketing_page.dart';
import 'package:m_shaban_app/notifications_page.dart';
import 'package:m_shaban_app/subscriptions.dart';
import 'package:m_shaban_app/welcome_page.dart';

final GlobalKey _key = GlobalKey();

Future<void> _fonts() async {
  final arabic = File('assets/SFArabic-Semibold.ttf');
  if (arabic.existsSync()) {
    final bytes = await arabic.readAsBytes();
    for (final family in const ['SFArabic', 'Roboto']) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
  }
  // The build's own Flutter, wherever it is: the renders drawn on the build
  // server came out with empty squares where the icons should be, because the
  // path was hard-coded to this machine.
  final root = Platform.environment['FLUTTER_ROOT'];
  for (final path in <String>[
    if (root != null)
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/tmp/sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]) {
    final icons = File(path);
    if (icons.existsSync()) {
      final bytes = await icons.readAsBytes();
      final l = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await l.load();
      break;
    }
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOTS'] ?? 'test/shots';
  final boundary =
      _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final bytes = await tester
      .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  Directory(dir).createSync(recursive: true);
  File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

AppState _state({required bool ar, bool dark = false}) {
  final state = AppState(
    lock: LockService(biometrics: FakeBiometrics(), store: MemoryLockStore()),
    authService: AuthService(),
  );
  state.ready = true;
  state.onboarded = true;
  state.permsAsked = true;
  state.locked = false;
  state.ar = ar;
  state.dark = dark;
  state.auth.user = const AuthUser(
    id: 'shot-uid',
    email: 'student@example.com',
    name: 'محمد شعبان',
    phone: '+201094517814',
  );
  state.auth.ready = true;
  return state;
}

Widget _host(AppState state, Widget page) {
  return AppScope(
    state: state,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
          brightness: state.dark ? Brightness.dark : Brightness.light),
      home: Directionality(
        textDirection: state.ar ? TextDirection.rtl : TextDirection.ltr,
        child: RepaintBoundary(key: _key, child: page),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the five bars and the account number, both languages',
      (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_fonts);

    for (final ar in <bool>[true, false]) {
      for (final dark in <bool>[false, true]) {
        final state = _state(ar: ar, dark: dark);
        final pages = <String, Widget>{
          'account': const AccountPage(),
          'bell': const NotificationsPage(),
          'marketing': MarketingPage(ar: ar),
          'language': const WelcomePage(editing: true),
          'package': PackagePage(
            ar: ar,
            packageId: 'p1',
            title: ar ? 'باكدج الحسابات' : 'Accounts package',
            courses: const <Course>[],
            subs: Subscriptions(),
          ),
        };
        for (final entry in pages.entries) {
          await tester.pumpWidget(_host(state, entry.value));
          await tester.pump();
          // The theme crossfades into place; the shot waits for it to land.
          await tester.pump(const Duration(milliseconds: 400));
          await _shot(tester,
              '${entry.key}-${ar ? 'ar' : 'en'}-${dark ? 'dark' : 'light'}');
        }
      }
    }
  });
}
