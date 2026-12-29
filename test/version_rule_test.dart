// One rule for every version comparison in the app.
//
// The numbering restarted at 0.0.1, so 0.x has to rank above every 1.x: a device
// on the new generation must never be held by a send from the old one, and a
// device on the old generation must be held by a send from the new one - that is
// the migration. These are the cases that decide it.
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/version_rule.dart';

void main() {
  group('isAtOrPast: does a send end for this device', () {
    test('inside the old generation the numbers decide', () {
      expect(isAtOrPast('1.3.48', '1.3.47'), isFalse, reason: 'behind: locked');
      expect(isAtOrPast('1.3.47', '1.3.47'), isTrue, reason: 'on it: done');
      expect(isAtOrPast('1.3.47', '1.3.48'), isTrue, reason: 'ahead: done');
    });

    test('an old device is held by a new-generation send', () {
      expect(isAtOrPast('0.0.1', '1.3.47'), isFalse);
      expect(isAtOrPast('0.0.1', '1.3.44'), isFalse);
      expect(isAtOrPast('0.0.1', '1.0.0'), isFalse);
    });

    test('a new-generation device is never held by an old send', () {
      expect(isAtOrPast('1.3.48', '0.0.1'), isTrue);
      expect(isAtOrPast('1.3.47', '0.0.1'), isTrue);
      expect(isAtOrPast('1.0.0', '0.0.9'), isTrue);
    });

    test('inside the new generation the numbers decide', () {
      expect(isAtOrPast('0.0.2', '0.0.1'), isFalse);
      expect(isAtOrPast('0.0.1', '0.0.2'), isTrue);
      expect(isAtOrPast('0.0.1', '0.0.1'), isTrue);
      // Ten is newer than nine: the text comparison gets this backwards.
      expect(isAtOrPast('0.0.9', '0.0.10'), isTrue);
      expect(isAtOrPast('0.0.10', '0.0.9'), isFalse);
    });

    test('an unreadable side falls back to text', () {
      expect(isAtOrPast('', '0.0.1'), isFalse);
      expect(isAtOrPast('0.0.1', ''), isFalse);
      expect(isAtOrPast('abc', 'abc'), isTrue);
      expect(isAtOrPast('abc', 'abd'), isFalse);
    });

    test('build metadata is ignored', () {
      expect(isAtOrPast('0.0.1+3168', '0.0.1+3200'), isTrue);
      // The +N build number is not part of the comparison; the generation is.
      expect(isAtOrPast('1.3.47+166', '0.0.1+3168'), isTrue);
    });
  });

  group('isNewer: is this worth telling anyone about', () {
    test('a newer generation is always newer', () {
      expect(isNewer('0.0.1', '1.3.47'), isTrue);
      expect(isNewer('0.0.1', '1.3.48'), isTrue);
    });

    test('an older generation never is', () {
      expect(isNewer('1.3.48', '0.0.1'), isFalse);
      expect(isNewer('1.3.47', '0.0.1'), isFalse);
    });

    test('inside a generation the numbers decide', () {
      expect(isNewer('0.0.2', '0.0.1'), isTrue);
      expect(isNewer('0.0.1', '0.0.2'), isFalse);
      expect(isNewer('0.0.1', '0.0.1'), isFalse);
      expect(isNewer('1.3.48', '1.3.47'), isTrue);
    });

    test('nothing unreadable is ever newer', () {
      expect(isNewer('', '0.0.1'), isFalse);
      expect(isNewer('abc', '0.0.1'), isFalse);
    });
  });

  group('compareVersionStrings', () {
    test('reads numbers, not text', () {
      expect(compareVersionStrings('0.0.10', '0.0.9'), 1);
      expect(compareVersionStrings('0.0.9', '0.0.10'), -1);
      expect(compareVersionStrings('1.2', '1.2.0'), 0);
      expect(compareVersionStrings('1.2.0+5', '1.2.0'), 0);
    });

    test('null when a side cannot be read', () {
      expect(compareVersionStrings('', '1.0.0'), isNull);
      expect(compareVersionStrings('x.y', '1.0.0'), isNull);
    });
  });

  group('isNewerWithinGeneration: what may be offered to a device', () {
    test('never across generations, in either direction', () {
      // A device on 1.3.47 is not offered 0.0.1 by the window or the notice.
      expect(isNewerWithinGeneration('0.0.1', '1.3.47'), isFalse);
      // And a device on 0.0.1 is not offered a stale 1.3.x release.
      expect(isNewerWithinGeneration('1.3.48', '0.0.1'), isFalse);
      expect(isNewerWithinGeneration('1.3.47', '0.0.1'), isFalse);
    });

    test('inside a generation only a newer number is offered', () {
      expect(isNewerWithinGeneration('0.0.2', '0.0.1'), isTrue);
      expect(isNewerWithinGeneration('0.0.1', '0.0.1'), isFalse);
      expect(isNewerWithinGeneration('0.0.1', '0.0.2'), isFalse);
      expect(isNewerWithinGeneration('1.3.48', '1.3.47'), isTrue);
      expect(isNewerWithinGeneration('1.3.47', '1.3.48'), isFalse);
    });

    test('nothing unreadable is ever offered', () {
      expect(isNewerWithinGeneration('', '0.0.1'), isFalse);
      expect(isNewerWithinGeneration('abc', '0.0.1'), isFalse);
    });
  });
}
