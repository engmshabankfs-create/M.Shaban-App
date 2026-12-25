// The token document is the whole bridge between a phone and the sender: if
// its shape or its address is wrong, a push is sent to nothing.
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/push.dart';

void main() {
  test('a token is written where the sender reads', () {
    final url = tokenDocUrl('abc:123-XYZ');
    expect(url, contains('/projects/mshaban-app/'));
    expect(url, contains('/documents/tokens/abc:123-XYZ'));
  });

  test('the document carries what the sender needs to prune a device', () {
    final body = tokenDocBody(
      token: 'abc:123',
      uid: 'uid1',
      email: 'student@example.com',
      appVersion: '1.3.12',
      seen: DateTime.utc(2026, 12, 25, 9, 0),
    );
    final f = (body['fields'] as Map).cast<String, dynamic>();
    expect((f['token'] as Map)['stringValue'], 'abc:123');
    expect((f['platform'] as Map)['stringValue'], 'android');
    expect((f['appVersion'] as Map)['stringValue'], '1.3.12');
    expect((f['uid'] as Map)['stringValue'], 'uid1');
    expect((f['lastSeen'] as Map)['timestampValue'], '2026-12-25T09:00:00.000Z');
  });

  test('a token with no account still writes, without the account fields', () {
    final f = (tokenDocBody(
      token: 't',
      uid: null,
      email: '',
      appVersion: '1.3.12',
      seen: DateTime.utc(2026, 1, 1),
    )['fields'] as Map);
    expect(f.containsKey('uid'), isFalse);
    expect(f.containsKey('email'), isFalse);
    expect(f.containsKey('token'), isTrue);
  });

  test('the push channel is its own, with the silhouette icon', () {
    expect(kPushChannel.id, 'ms_push');
    expect(kPushChannel.playSound, isTrue);
    expect(kPushDetails.icon, 'ic_notification');
    expect(kPushChannelId, isNot('ms_news_v2'));
  });

  // The write's result used to go nowhere a phone could read. These pin the
  // three states apart, because a 403 and a missing session are not the same
  // thing and must not both end up as silence.
  group('the write result is a state', () {
    test('a refused write is denied, not an error', () {
      expect(pushOutcome(403, hadAccount: true), PushWrite.denied);
      expect(pushOutcome(401, hadAccount: true), PushWrite.denied);
    });

    test('no session is its own state', () {
      expect(pushOutcome(null, hadAccount: false), PushWrite.noaccount);
    });

    test('a request that never landed is an error', () {
      expect(pushOutcome(null, hadAccount: true), PushWrite.error);
      expect(pushOutcome(500, hadAccount: true), PushWrite.error);
    });

    test('a 2xx is ok', () {
      expect(pushOutcome(200, hadAccount: true), PushWrite.ok);
      expect(pushOutcome(204, hadAccount: true), PushWrite.ok);
    });

    test('the four words survive a round trip, and stay distinct', () {
      final words = <String>{};
      for (final w in PushWrite.values) {
        final word = pushWriteWord(w);
        words.add(word);
        expect(pushWriteFromWord(word), w);
      }
      expect(words.length, PushWrite.values.length);
    });

    test('a reason survives storage, separators and all', () {
      const why = 'init: [core/not-initialized] Firebase has not been created';
      final parts = ('error|1700000000000|$why').split('|');
      final detail = parts.length > 2 ? parts.sublist(2).join('|') : '';
      expect(detail, why);
      expect(parts.first, 'error');
      expect(int.tryParse(parts[1]), 1700000000000);
    });
  });
}
