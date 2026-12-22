// The course session must not outlive the app account it was opened under.
//
// The bug this covers: sign in to the app, sign in to the subscriptions section
// with the course account, sign out of the app, sign in as somebody else, open
// the section, and the previous student's courses were still there. The course
// session is its own Firebase session, so nothing was dropping it.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/auth_service.dart';
import 'package:m_shaban_app/sub_session.dart';
import 'package:m_shaban_app/subscriptions.dart';

const _courseAccount = 'student@subscribers.mshaban.app';

Future<void> _seed({required String appAccount}) async {
  FlutterSecureStorage.setMockInitialValues(<String, String>{
    kSubTokenKey: 'refresh-token-of-the-course-account',
    kSubNameKey: _courseAccount,
    kSubAccountKey: appAccount,
  });
}

Future<Map<String, String?>> _stored() async {
  const store = FlutterSecureStorage();
  return <String, String?>{
    kSubTokenKey: await store.read(key: kSubTokenKey),
    kSubNameKey: await store.read(key: kSubNameKey),
    kSubAccountKey: await store.read(key: kSubAccountKey),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a session stored under another app account is dropped, not restored',
      () async {
    await _seed(appAccount: 'account-A');
    final subs = Subscriptions()..accountId = 'account-B';
    await subs.restore();

    expect(subs.me, isNull);
    expect(await _stored(), <String, String?>{
      kSubTokenKey: null,
      kSubNameKey: null,
      kSubAccountKey: null,
    });
  });

  test('a session stored under the same app account is left alone', () async {
    await _seed(appAccount: 'account-A');
    final subs = Subscriptions()..accountId = 'account-A';
    await subs.restore();

    // No network in a test, so nobody is signed in, but the session is not
    // wiped: it belongs to this account.
    final left = await _stored();
    expect(left[kSubTokenKey], isNotNull);
    expect(left[kSubNameKey], _courseAccount);
  });

  test('signing out of the app clears the course session too', () async {
    await _seed(appAccount: 'account-A');
    await AuthService().signOut();

    expect(await _stored(), <String, String?>{
      kSubTokenKey: null,
      kSubNameKey: null,
      kSubAccountKey: null,
    });
  });

  test('the device id is made once and kept across a sign-out', () async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    final first = await Subscriptions().deviceId();
    expect(first.length, 32);
    // The same installation asks again: the same id, not a new one.
    expect(await Subscriptions().deviceId(), first);
    // And signing out of the app does not make this a different machine.
    await AuthService().signOut();
    expect(await Subscriptions().deviceId(), first);
    const store = FlutterSecureStorage();
    expect(await store.read(key: kDeviceKey), first);
  });

  test('an open section lets go the moment the session is dropped', () async {
    await _seed(appAccount: 'account-A');
    final subs = Subscriptions()..accountId = 'account-A';
    subs.seedForTest(
      const Subscriber(
        username: 'student',
        email: _courseAccount,
        name: 'طالب',
        active: true,
        until: '2027-01-22',
        idToken: 'x',
        packages: <String>['full'],
      ),
      const <Course>[
        Course(
            id: '1',
            title: 'كورس',
            description: '',
            cover: '',
            lessons: 3,
            order: 1,
            package: 'full'),
      ],
    );
    expect(subs.active, isTrue);

    await AuthService().signOut();

    expect(subs.me, isNull);
    expect(subs.active, isFalse);
    subs.dispose();
  });
}
