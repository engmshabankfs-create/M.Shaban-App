import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:m_shaban_app/account_scope.dart';
import 'package:m_shaban_app/lock_service.dart';
import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/main.dart' show AppState;

/// The app's own account, without the network: the id is all the scoping
/// needs, and init() must behave exactly as the real one does.
class _FakeAuth extends AuthService {
  _FakeAuth(this._who);

  final AuthUser? _who;

  @override
  Future<void> init() async {
    user = _who;
    ready = true;
    notifyListeners();
  }
}

AppState _stateFor(String? uid) => AppState(
      // The lock reads the device's fingerprint through a plugin, which no test
      // has: the fake answers at once, so init() is the app's own work only.
      lock: LockService(biometrics: FakeBiometrics(), store: MemoryLockStore()),
      authService: _FakeAuth(
        uid == null
            ? null
            : AuthUser(
                id: uid,
                email: '$uid@example.com',
                name: uid,
                phone: '',
              ),
      ),
    );

/// AppState.init() waits for a frame between its reads, so a plain test would
/// wait for ever: the frames are pumped here until the state says it is ready.
Future<void> _init(WidgetTester tester, AppState state) async {
  final done = state.init();
  for (var i = 0; i < 80 && !state.ready; i++) {
    await tester.pump(const Duration(milliseconds: 25));
  }
  await done;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('account A sets things, B starts empty, A gets its own back',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountScope.secrets = MemorySecretStore();

    final a = _stateFor('account-a');
    await _init(tester, a);
    expect(a.ar, isTrue, reason: 'a fresh account starts on the defaults');
    expect(a.themeMode, 'system');
    expect(a.favorites, isEmpty);

    await a.setLang(false);
    await a.setThemeMode('dark');
    await a.toggleFavorite('hap-loads');
    expect(a.favorites, contains('hap-loads'));

    final signedOut = _stateFor(null);
    await _init(tester, signedOut);
    expect(signedOut.ar, isTrue);
    expect(signedOut.themeMode, 'system');
    expect(signedOut.favorites, isEmpty);

    final b = _stateFor('account-b');
    await _init(tester, b);
    expect(b.ar, isTrue, reason: 'B must not inherit A language');
    expect(b.themeMode, 'system', reason: 'B must not inherit A look');
    expect(b.favorites, isEmpty, reason: 'B must not inherit A favourites');

    await b.setLang(true);
    await b.toggleFavorite('ai');

    final again = _stateFor('account-a');
    await _init(tester, again);
    expect(again.ar, isFalse, reason: 'A keeps its own language');
    expect(again.themeMode, 'dark', reason: 'A keeps its own look');
    expect(again.favorites, contains('hap-loads'));
    expect(again.favorites, isNot(contains('ai')));
  });

  test('device-level data attaches to the signed-in account once', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ms_lang_ar': false,
      'ms_theme': 'dark',
      'ms_iq_favs': <String>['q1', 'q2'],
    });
    AccountScope.secrets = MemorySecretStore();
    await AccountScope.secrets.write('ms_favorites', '["hap-loads"]');

    await AccountScope.use('first');
    await AccountScope.migrateLegacyOnce();
    expect(await AccountScope.getBool('ms_lang_ar'), isFalse);
    expect(await AccountScope.getString('ms_theme'), 'dark');
    expect(await AccountScope.getStringList('ms_iq_favs'), <String>['q1', 'q2']);
    expect(await AccountScope.readSecret('ms_favorites'), '["hap-loads"]');

    await AccountScope.use('second');
    expect(await AccountScope.getBool('ms_lang_ar'), isNull);
    expect(await AccountScope.getStringList('ms_iq_favs'), isNull);
    expect(await AccountScope.readSecret('ms_favorites'), isNull);
  });
}
