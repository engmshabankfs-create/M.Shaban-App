// The name field at sign-up: letters in Arabic or in English, and nothing
// that is not a name.
//
// The check is the same one the screen runs, kept beside it so a change in one
// place cannot quietly loosen the other.
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/auth_page.dart';

void main() {
  test('an Arabic name is accepted', () {
    expect(personName.hasMatch('أحمد'), isTrue);
    expect(personName.hasMatch('محمد شعبان محمد'), isTrue);
    expect(personName.hasMatch('عبد-الرحمن'), isTrue);
  });

  test('an English name is accepted', () {
    expect(personName.hasMatch('Ahmed'), isTrue);
    expect(personName.hasMatch('Ahmed Ali'), isTrue);
    expect(personName.hasMatch('Abd-Elrahman Mohamed'), isTrue);
  });

  test('an empty name, digits or symbols are refused', () {
    expect(personName.hasMatch(''), isFalse);
    expect(personName.hasMatch('Ahmed 2'), isFalse);
    expect(personName.hasMatch('أحمد 2'), isFalse);
    expect(personName.hasMatch('Ahmed@Ali'), isFalse);
    expect(personName.hasMatch('أحمد!'), isFalse);
    expect(personName.hasMatch('  '), isFalse);
  });
}
