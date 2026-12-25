// The profile write used to be a PATCH with no updateMask, which is a whole
// document replace: every field the body does not carry is deleted, and once
// the rules only allow name, email and phone, a record holding anything else
// would be refused. These checks keep the mask and the body tied together.
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/auth_service.dart';

void main() {
  const account = AuthUser(
    id: 'uid123',
    email: 'student@example.com',
    name: 'محمد',
    phone: '+201000000000',
  );

  test('the write names its three fields in the mask', () {
    final url = Uri.parse(AuthService.profilePatchUrl(account.id));
    final mask = url.queryParametersAll['updateMask.fieldPaths'];
    expect(mask, isNotNull, reason: 'no mask is a whole document replace');
    expect(mask, unorderedEquals(<String>['name', 'email', 'phone']));
    expect(url.path, endsWith('/users/uid123'));
    expect(url.host, 'firestore.googleapis.com');
  });

  test('the body carries exactly the fields the mask names', () {
    final body = AuthService.profilePatchBody(account) as Map;
    final fields = (body['fields'] as Map).keys.toSet();
    final url = Uri.parse(AuthService.profilePatchUrl(account.id));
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
}
