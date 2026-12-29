// The mobile field at sign-up: a number, and nothing that is not a number.
//
// The check is the same one the screen runs, kept beside it so a change in one
// place cannot quietly loosen the other. The field used to take anything that
// was not empty, and the index then skipped the value.
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/auth_page.dart';

void main() {
  test('a number as it is written here is accepted', () {
    expect(isMobileNumber('01094517814'), isTrue);
    expect(isMobileNumber('+201094517814'), isTrue);
    expect(isMobileNumber('+20 109 451 7814'), isTrue);
    expect(isMobileNumber('0109 451 7814'), isTrue);
    expect(isMobileNumber('  01094517814  '), isTrue);
    expect(mobileNumber.hasMatch('+201094517814'), isTrue);
  });

  test('letters, symbols and short numbers are refused', () {
    expect(isMobileNumber('abc'), isFalse);
    expect(isMobileNumber('0109451781a'), isFalse);
    expect(isMobileNumber('0109-451-7814'), isFalse);
    expect(isMobileNumber('+'), isFalse);
    expect(isMobileNumber(''), isFalse);
    expect(isMobileNumber('   '), isFalse);
    expect(isMobileNumber('1234567'), isFalse);
    expect(isMobileNumber('1234567890123456'), isFalse);
    expect(mobileNumber.hasMatch('abc'), isFalse);
  });
}
