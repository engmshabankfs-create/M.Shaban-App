import 'package:flutter_test/flutter_test.dart';
import 'package:staff/update_watch.dart';

// The shape the release actually has (staff-apk-latest, read 2026-12-23).
Map<String, Object?> release(String version, {String apk = 'M.Shaban-Staff.apk'}) =>
    <String, Object?>{
      'name': 'M.Shaban Staff - latest build',
      'body': 'Staff app (Android) of the M.Shaban app: the staff build, the same\n'
          'screens and the same functions as the Windows version.\n'
          'version: $version\nstaff-version: $version\n\n'
          '**M.Shaban-Staff.apk** is the phone file.',
      'assets': <Object>[
        <String, Object?>{
          'name': apk,
          'browser_download_url':
              'https://github.com/engmshabankfs-create/M.Shaban-App/releases/'
                  'download/staff-apk-latest/$apk',
        },
      ],
    };

void main() {
  test('a newer release is offered with its own apk', () {
    final u = parseStaffRelease(release('1.2.2'), '1.2.1');
    expect(u, isNotNull);
    expect(u!.version, '1.2.2');
    expect(u.url, endsWith('M.Shaban-Staff.apk'));
  });

  test('the same version is not an update', () {
    expect(parseStaffRelease(release('1.2.1'), '1.2.1'), isNull);
  });

  test('an older release is not an update', () {
    expect(parseStaffRelease(release('1.1.9'), '1.2.1'), isNull);
  });

  test('1.2.10 is newer than 1.2.9', () {
    expect(compareVersions('1.2.10', '1.2.9'), 1);
    expect(parseStaffRelease(release('1.2.10'), '1.2.9')!.version, '1.2.10');
  });

  test('a release with no apk is not offered', () {
    final json = release('1.2.2', apk: 'M.Shaban-Setup.exe');
    expect(parseStaffRelease(json, '1.2.1'), isNull);
  });

  test('a body without a version line falls back to the tag name', () {
    final json = <String, Object?>{
      'tag_name': 'v1.3.0',
      'body': 'no version line here',
      'assets': <Object>[
        <String, Object?>{'name': 'M.Shaban-Staff.apk', 'browser_download_url': 'https://x/y.apk'},
      ],
    };
    expect(parseStaffRelease(json, '1.2.1')!.version, '1.3.0');
  });

  test('nothing readable means no offer', () {
    expect(parseStaffRelease(null, '1.2.1'), isNull);
    expect(parseStaffRelease(<String, Object?>{'body': ''}, '1.2.1'), isNull);
  });
}
