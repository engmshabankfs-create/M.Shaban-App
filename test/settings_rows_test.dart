// A settings row puts the arrow at the end of the row and the value beside it.
//
// The value used to be a Flexible, which keeps a share of the free space even
// when it does not use it: on a wide Windows window the arrow stopped in the
// middle of the row with the value beside it, instead of sitting at the row's
// end. These checks measure the arrow against the row it belongs to, at the
// size of a phone and at the size of a window, in both languages.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/main.dart' show AppScope, AppState;
import 'package:m_shaban_app/settings_page.dart';
import 'package:m_shaban_app/theme.dart';

AppState _state({required bool ar}) {
  final state = AppState();
  state.ready = true;
  state.onboarded = true;
  state.ar = ar;
  state.dark = false;
  state.auth.user = const AuthUser(
    id: 'u1',
    email: 'eng.m.shaban.kfs@gmail.com',
    name: 'محمد شعبان',
    phone: '+201094517814',
  );
  return state;
}

Widget _host(AppState state) => AppScope(
      state: state,
      child: MaterialApp(
        theme: buildTheme(false),
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Directionality(
          textDirection: state.ar ? TextDirection.rtl : TextDirection.ltr,
          child: child!,
        ),
        home: Scaffold(body: SettingsPage(showLockup: false, onBack: () {})),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final size in <String, Size>{
    'a phone': const Size(390, 900),
    'a window': const Size(1280, 900),
  }.entries) {
    for (final ar in <bool>[true, false]) {
      testWidgets(
          'the arrow ends the row on ${size.key} '
          '(${ar ? 'Arabic' : 'English'})', (tester) async {
        tester.view.physicalSize = size.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(_host(_state(ar: ar)));
        await tester.pump();

        final arrows = find.byIcon(Icons.chevron_right_rounded);
        expect(arrows, findsWidgets);
        final row = tester.getRect(find
            .ancestor(
                of: arrows.first, matching: find.byType(InkWell))
            .first);
        final arrow = tester.getRect(arrows.first);
        // The arrow sits at the row's own end: within a row's padding of it.
        final gap = ar ? arrow.left - row.left : row.right - arrow.right;
        expect(gap, lessThanOrEqualTo(16),
            reason: 'the arrow has to end the row, not float in it');
        // And the row is as wide as its card.
        expect(row.width, greaterThan(size.value.width - 60));
      });
    }
  }
}
