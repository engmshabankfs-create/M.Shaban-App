// The backup passcode is the one plain secret the app sends to the server, so
// the request is pinned here: one field, named in the update mask, on the
// student's own subscriber document.

import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/subscriptions.dart';

void main() {
  const email = '01025951135@subscribers.mshaban.app';

  test('the write goes to applock, never to the subscriber document', () {
    final url = backupCodePatchUrl(email);
    expect(url, contains('/applock/$email'));
    // The staff build reads subscriptions; the passcode must not be there.
    expect(url, isNot(contains('/subscriptions/')));
    expect(url, isNot(contains('backupCode')));
  });

  test('the mask names code and updatedAt, and nothing else', () {
    final url = backupCodePatchUrl(email);
    final masks = RegExp('updateMask\\.fieldPaths=([a-zA-Z]+)')
        .allMatches(url)
        .map((m) => m.group(1))
        .toList();
    expect(masks, ['code', 'updatedAt']);
  });

  test('the body carries code and updatedAt only', () {
    final at = DateTime.utc(2026, 12, 23, 10, 0, 0);
    final body = backupCodePatchBody('1234', at: at);
    final fields = body['fields'] as Map<String, dynamic>;
    expect(fields.keys.toList(), ['code', 'updatedAt']);
    expect((fields['code'] as Map)['stringValue'], '1234');
    expect((fields['updatedAt'] as Map)['timestampValue'],
        '2026-12-23T10:00:00.000Z');
  });

  test('no signed-in subscriber means no write and no throw', () async {
    // No secure storage in a unit test, which is the same shape as a phone
    // that never signed in: the answer is false, not an exception.
    expect(await saveBackupCode('1234'), isFalse);
  });

  test('an empty code is never sent', () async {
    expect(await saveBackupCode('   '), isFalse);
  });
}
