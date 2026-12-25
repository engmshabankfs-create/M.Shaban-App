// The subscription used to be decided by `active` alone, so a student whose
// term ended months ago kept every course while the flag still said true. The
// date decides now, on its own: no field has to be flipped for a term to end.
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/subscriptions.dart';

Subscriber sub({bool active = true, String? until}) => Subscriber(
      username: 'student',
      email: 'student@example.com',
      name: 'student',
      active: active,
      until: until,
      idToken: 'token',
    );

void main() {
  // A fixed clock, so the answer is the date and not the day the test runs.
  final now = DateTime(2026, 12, 25, 9, 0);

  test('a term that has passed blocks the account, even while active is true',
      () {
    final s = sub(active: true, until: '2026-06-30');
    expect(s.active, isTrue, reason: 'the flag is untouched');
    expect(s.expiredAt(now), isTrue);
    expect(s.openAt(now), isFalse, reason: 'the date closes it on its own');
  });

  test('a term still running lets him in', () {
    expect(sub(until: '2027-06-30').openAt(now), isTrue);
    expect(sub(until: '2026-12-31').openAt(now), isTrue);
  });

  test('active false blocks as it always did, whatever the date says', () {
    expect(sub(active: false, until: '2027-06-30').openAt(now), isFalse);
    expect(sub(active: false, until: null).openAt(now), isFalse);
  });

  test('no until at all means open', () {
    expect(sub(until: null).expiry, isNull);
    expect(sub(until: null).openAt(now), isTrue);
    expect(sub(until: '').openAt(now), isTrue);
    expect(sub(until: '   ').openAt(now), isTrue);
  });

  test('an until this app cannot read never locks anyone out', () {
    for (final bad in <String>[
      'next week',
      '2026-13-45',
      '2026-02-30',
      '2026-00-00',
      '31/12/2026',
      'soon',
      '٢٠٢٦-١٢-٣١',
      '2026',
    ]) {
      final s = sub(until: bad);
      expect(s.expiry, isNull, reason: bad);
      expect(s.openAt(now), isTrue, reason: bad);
    }
  });

  test('a plain date is his whole last day', () {
    // 25 December is the date he was given: the 25th is still his.
    expect(sub(until: '2026-12-25').openAt(DateTime(2026, 12, 25, 0, 1)), isTrue);
    expect(sub(until: '2026-12-25').openAt(DateTime(2026, 12, 25, 23, 59)), isTrue);
    expect(sub(until: '2026-12-25').expiry, DateTime(2026, 12, 26));
    // The next day, he is out - and so is he the day after a date already past.
    expect(sub(until: '2026-12-25').openAt(DateTime(2026, 12, 26, 0, 0)), isFalse);
    expect(sub(until: '2026-12-24').openAt(now), isFalse);
  });

  test('a value that carries a time runs out at that moment', () {
    // Compared as instants, so this reads the same on any device clock.
    final u = DateTime.utc(2026, 12, 25, 9, 0);
    expect(sub(until: '2026-12-25T08:00:00Z').openAt(u), isFalse);
    expect(sub(until: '2026-12-25T10:00:00Z').openAt(u), isTrue);
    expect(sub(until: '2026-12-25T09:00:00Z').openAt(u), isFalse,
        reason: 'the moment itself is out');
  });

  test('the app-wide check follows the date, not the flag', () {
    final s = Subscriptions();
    s.me = sub(until: '2020-01-01');
    expect(s.active, isFalse, reason: 'expired, though active is true');
    s.me = sub(until: null);
    expect(s.active, isTrue);
    s.me = sub(active: false);
    expect(s.active, isFalse);
    s.me = null;
    expect(s.active, isFalse);
  });

  test('the check the player makes before the first byte refuses an expired term',
      () async {
    final s = Subscriptions()..assumeOnlineForTest = true;
    s.me = sub(until: '2020-01-01');
    expect(await s.refresh(), isFalse);
    s.me = sub(until: '2099-01-01');
    expect(await s.refresh(), isTrue);
    s.me = sub(active: false, until: '2099-01-01');
    expect(await s.refresh(), isFalse);
  });

  test('copyWith keeps the date', () {
    final s = sub(until: '2026-06-30');
    expect(s.copyWith(active: false).until, '2026-06-30');
    expect(s.copyWith(name: 'x').until, '2026-06-30');
  });
}
