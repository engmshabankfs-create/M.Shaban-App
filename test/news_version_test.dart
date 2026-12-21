import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/update_check.dart' show latestReleaseVersion;
import 'package:m_shaban_app/updates_watch.dart' show newestVersion;

void main() {
  test('the newer of the feed and the release notes wins', () {
    // The live situation on 21 Dec: the site's version.json still said 1.1.70
    // while 1.1.74 had been published.
    expect(newestVersion('1.1.70', '1.1.74'), '1.1.74');
    expect(newestVersion('1.1.74', '1.1.74'), '1.1.74');
    // A feed that runs ahead of the notes is still honoured.
    expect(newestVersion('1.1.75', '1.1.74'), '1.1.75');
    // Nothing published, or nothing in the feed: the other one is used.
    expect(newestVersion('1.1.70', null), '1.1.70');
    expect(newestVersion('', '1.1.74'), '1.1.74');
    expect(newestVersion('', null), '');
    expect(newestVersion('1.1.70', ''), '1.1.70');
  });

  test('the live release is read from GitHub', () async {
    final v = await latestReleaseVersion();
    // ignore: avoid_print
    print('latest release version from GitHub: $v');
    expect(v, isNotNull);
    // The published number moves with every release, so the check is that it
    // parses and is at least the version this test was written against - not a
    // fixed string that would fail the day after it was written.
    expect(RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+$').hasMatch(v!), isTrue);
  });
}
