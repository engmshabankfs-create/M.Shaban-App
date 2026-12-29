// The number the admin reads beside an account: if its address or its shape is
// wrong, the admin shows nothing and support starts with a guess.
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/app_version_report.dart';

void main() {
  test('the number is written where the admin reads it', () {
    final url = appVersionDocUrl('uid-123');
    expect(url, contains('/projects/mshaban-app/'));
    expect(url, endsWith('/documents/users/uid-123'));
  });

  test('the mask names exactly the fields the body carries', () {
    final named = kAppVersionMask
        .split('&')
        .map((p) => p.replaceFirst('updateMask.fieldPaths=', ''))
        .toSet();
    expect(named, {'appVersion', 'appPlatform', 'appVersionAt'});
    final body = appVersionBody(
      version: '1.3.47',
      platform: 'android',
      at: DateTime.utc(2026, 12, 29, 16, 30),
    );
    expect((body['fields'] as Map).keys.toSet(), named);
  });

  test('the body carries the version, the platform and the time', () {
    final f = (appVersionBody(
      version: '1.3.47',
      platform: 'android',
      at: DateTime.utc(2026, 12, 29, 16, 30),
    )['fields'] as Map)
        .cast<String, dynamic>();
    expect((f['appVersion'] as Map)['stringValue'], '1.3.47');
    expect((f['appPlatform'] as Map)['stringValue'], 'android');
    expect((f['appVersionAt'] as Map)['timestampValue'],
        '2026-12-29T16:30:00.000Z');
  });

  test('nothing is written for an account with no id', () async {
    // No request is made: a uid-less write would land on a document nobody
    // reads, and the phone would spend a round trip on it.
    final status = await reportAppVersion(
      uid: '',
      idToken: () async => 'token',
      version: '1.3.47',
    );
    expect(status, isNull);
  });

  test('nothing is written with no session', () async {
    final status = await reportAppVersion(
      uid: 'uid-123',
      idToken: () async => null,
      version: '1.3.47',
    );
    expect(status, isNull);
  });

  test('a build that was never told its version reports nothing', () async {
    // A plain `flutter test` run has no APP_VERSION: '0.0.0' in the admin
    // would be a lie rather than a version.
    final status = await reportAppVersion(
      uid: 'uid-123',
      idToken: () async => 'token',
      version: '0.0.0',
    );
    expect(status, isNull);
  });
}
