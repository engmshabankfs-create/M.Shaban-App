// The profile write used to be a PATCH with no updateMask, which is a whole
// document replace: every field the body does not carry is deleted, and once
// the rules only allow name, email and phone, a record holding anything else
// would be refused. Then it carried an empty phone, which the rules refuse
// outright - the whole request with it, name and email included. These checks
// keep the mask, the body and the fields that have a value tied together.
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/auth_service.dart';

void main() {
  const account = AuthUser(
    id: 'uid123',
    email: 'student@example.com',
    name: 'محمد',
    phone: '+201000000000',
  );
  const noPhone = AuthUser(
    id: 'uid456',
    email: 'student@example.com',
    name: 'محمد شعبان',
    phone: '',
  );

  test('the write names its three fields in the mask', () {
    final url = Uri.parse(AuthService.profilePatchUrl(account));
    final mask = url.queryParametersAll['updateMask.fieldPaths'];
    expect(mask, isNotNull, reason: 'no mask is a whole document replace');
    expect(mask, unorderedEquals(<String>['name', 'email', 'phone']));
    expect(url.path, endsWith('/users/uid123'));
    expect(url.host, 'firestore.googleapis.com');
  });

  test('the body carries exactly the fields the mask names', () {
    final body = AuthService.profilePatchBody(account) as Map;
    final fields = (body['fields'] as Map).keys.toSet();
    final url = Uri.parse(AuthService.profilePatchUrl(account));
    final mask = url.queryParametersAll['updateMask.fieldPaths']!.toSet();
    expect(fields, mask, reason: 'a field in one and not the other is a bug');
    expect(fields, <String>{'name', 'email', 'phone'});
  });

  test('the values are the account its own', () {
    final fields = (AuthService.profilePatchBody(account) as Map)['fields'] as Map;
    expect((fields['name'] as Map)['stringValue'], 'محمد');
    expect((fields['email'] as Map)['stringValue'], 'student@example.com');
    expect((fields['phone'] as Map)['stringValue'], '+201000000000');
  });

  test('an account with no mobile writes the name and the address only', () {
    final url = Uri.parse(AuthService.profilePatchUrl(noPhone));
    final mask = url.queryParametersAll['updateMask.fieldPaths'];
    expect(mask, unorderedEquals(<String>['name', 'email']),
        reason: 'an empty phone in the request is refused with all of it');
    final fields =
        (AuthService.profilePatchBody(noPhone) as Map)['fields'] as Map;
    expect(fields.keys.toSet(), <String>{'name', 'email'});
    expect((fields['name'] as Map)['stringValue'], 'محمد شعبان');
    expect((fields['email'] as Map)['stringValue'], 'student@example.com');
  });

  test('nothing to write leaves an empty write, never a whole replace', () {
    const bare = AuthUser(id: 'uid789', email: '', name: '', phone: '');
    expect(AuthService.profileFields(bare), isEmpty);
    expect((AuthService.profilePatchBody(bare) as Map)['fields'], isEmpty);
  });
}
