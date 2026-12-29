// An account deleted on the server must not keep working on the device.
//
// The bug this covers: a student was deleted from the admin side - the document,
// the sign-in account and the passcode all went - and the app still opened onto
// his screens, because the opening trusted the keys stored on the device and
// swallowed every failed check. These checks drive the opening against a stand-in
// server: an account that is gone signs out, and an unreachable server does not.
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _uid = 'uid-deleted-account';

/// A service whose server is the test: the refresh endpoint and the account's
/// own document answer with what each check gives it.
class _Server extends AuthService {
  _Server({required this.onRefresh, required this.onDocument})
      : super(store: const FlutterSecureStorage());

  final Future<HttpAnswer> Function() onRefresh;
  final Future<HttpAnswer> Function() onDocument;

  @override
  Future<HttpAnswer> send(
    String method,
    String url, {
    Map<String, dynamic>? body,
    String? token,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    if (url.contains('securetoken.googleapis.com')) return onRefresh();
    if (url.contains('/users/')) return onDocument();
    throw const SocketException('no server for this call in the test');
  }
}

void _storedAccount() {
  FlutterSecureStorage.setMockInitialValues(<String, String>{
    'ms_auth_email': 'student@example.com',
    'ms_auth_name': 'محمد شعبان',
    'ms_auth_phone': '+201094517814',
    'ms_auth_uid': _uid,
    'ms_auth_refresh': 'refresh-token',
  });
}

Future<Map<String, String?>> _stored() async {
  const store = FlutterSecureStorage();
  return <String, String?>{
    'ms_auth_email': await store.read(key: 'ms_auth_email'),
    'ms_auth_name': await store.read(key: 'ms_auth_name'),
    'ms_auth_uid': await store.read(key: 'ms_auth_uid'),
    'ms_auth_refresh': await store.read(key: 'ms_auth_refresh'),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('a refresh refused for a deleted account signs out and clears the keys',
      () async {
    _storedAccount();
    final auth = _Server(
      onRefresh: () async => const HttpAnswer(400,
          '{"error":{"code":400,"message":"USER_NOT_FOUND"}}'),
      onDocument: () async => throw StateError('the document is never read'),
    );

    await auth.init();

    expect(auth.user, isNull, reason: 'a deleted account is not signed in');
    expect(auth.accountGone, isTrue);
    final left = await _stored();
    expect(left['ms_auth_email'], isNull, reason: 'the keys go with it');
    expect(left['ms_auth_refresh'], isNull);
    expect(left['ms_auth_uid'], isNull);
  });

  test('an unreachable server opens the app offline, exactly as before',
      () async {
    _storedAccount();
    final auth = _Server(
      onRefresh: () async => throw const SocketException('no network'),
      onDocument: () async => throw StateError('the document is never read'),
    );

    await auth.init();

    expect(auth.user, isNotNull, reason: 'offline is not a deleted account');
    expect(auth.user!.email, 'student@example.com');
    expect(auth.accountGone, isFalse);
    final left = await _stored();
    expect(left['ms_auth_refresh'], 'refresh-token',
        reason: 'nothing is cleared for a server that could not answer');
  });

  test('a live session whose account document is gone signs out', () async {
    _storedAccount();
    final auth = _Server(
      onRefresh: () async => const HttpAnswer(
          200, '{"id_token":"id-token","refresh_token":"refresh-token"}'),
      onDocument: () async => const HttpAnswer(404, '{"error":{"code":404}}'),
    );

    await auth.init();

    expect(auth.user, isNull);
    expect(auth.accountGone, isTrue);
    final left = await _stored();
    expect(left['ms_auth_email'], isNull);
    expect(left['ms_auth_uid'], isNull);
  });

  test('a live session with its document there opens as usual', () async {
    _storedAccount();
    final auth = _Server(
      onRefresh: () async => const HttpAnswer(
          200, '{"id_token":"id-token","refresh_token":"refresh-token"}'),
      onDocument: () async => const HttpAnswer(
          200,
          '{"fields":{"name":{"stringValue":"محمد شعبان"},'
              '"email":{"stringValue":"student@example.com"},'
              '"phone":{"stringValue":"+201094517814"}}}'),
    );

    await auth.init();

    expect(auth.user, isNotNull);
    expect(auth.user!.name, 'محمد شعبان');
    expect(auth.accountGone, isFalse);
  });
}
