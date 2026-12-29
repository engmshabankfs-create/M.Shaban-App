// The name field at sign-up: two words at least, in Arabic or in English
// letters, and nothing that is not a name.
//
// The checks are the same ones the screen runs, kept beside it so a change in
// one place cannot quietly loosen the other.
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/auth_page.dart';

void main() {
  test('a first name and a family name are accepted', () {
    expect(isPersonName('أحمد علي'), isTrue);
    expect(isPersonName('محمد شعبان محمد'), isTrue);
    expect(isPersonName('عبد الرحمن محمد'), isTrue);
    // A hyphen inside a word does not split it, so this is two words.
    expect(isPersonName('عبد-الرحمن محمد'), isTrue);
    expect(isPersonName('Ahmed Ali'), isTrue);
    expect(isPersonName('Abd-Elrahman Mohamed'), isTrue);
    // Extra spaces are not words of their own.
    expect(isPersonName('  أحمد   علي  '), isTrue);
    expect(personNameWords('  أحمد   علي  '), 2);
  });

  test('one word is not a name', () {
    expect(isPersonName('أحمد'), isFalse);
    expect(isPersonName('Ahmed'), isFalse);
    expect(isPersonName('عبد-الرحمن'), isFalse);
    expect(personNameWords('أحمد'), 1);
    expect(personNameWords(''), 0);
    expect(personNameWords('  '), 0);
    expect(personNameWords('أحمد --'), 1);
  });

  test('an empty name, digits or symbols are refused', () {
    expect(personName.hasMatch(''), isFalse);
    expect(personName.hasMatch('Ahmed 2'), isFalse);
    expect(personName.hasMatch('أحمد 2'), isFalse);
    expect(personName.hasMatch('Ahmed@Ali'), isFalse);
    expect(personName.hasMatch('أحمد!'), isFalse);
    expect(personName.hasMatch('  '), isFalse);
    expect(isPersonName('Ahmed 2'), isFalse);
    expect(isPersonName('أحمد@علي'), isFalse);
    expect(isPersonName(''), isFalse);
  });
}
