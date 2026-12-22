// Proves the anonymous read the catalog depends on, against the real project.
//
//   LIVE=1 flutter test test/catalog_live_test.dart
//
// Skipped without LIVE so a machine with no network never fails on it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/subscriptions.dart';

void main() {
  test('the live catalog reads with no token at all', () async {
    HttpOverrides.global = null;
    final subs = Subscriptions();
    await subs.loadCatalog();
    // ignore: avoid_print
    print('packages=${subs.catalogPackages.length} '
        'courses=${subs.catalogCourses.length} '
        'closed=${subs.catalogClosed} error=${subs.catalogErrorAr}');
    for (final p in subs.catalogPackages) {
      // ignore: avoid_print
      print('package ${p.id} "${p.title}" cover="${p.cover}" order=${p.order}');
    }
    for (final c in subs.catalogCourses) {
      // ignore: avoid_print
      print('course ${c.id} "${c.title}" package=${c.package} '
          'lessons=${c.lessons} cover="${c.cover}"');
    }
    expect(subs.catalogClosed, isFalse,
        reason: 'the rules refuse the anonymous read');
    expect(subs.catalogErrorAr, isNull, reason: 'the read failed');
    expect(subs.catalogPackages, isNotEmpty);
  }, skip: Platform.environment['LIVE'] == null ? 'set LIVE=1' : null);
}
