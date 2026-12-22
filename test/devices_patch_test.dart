// The write that registers a device has to match the published rule exactly:
// the update mask names one field, and the body carries that one field.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/subscriptions.dart';

void main() {
  test('the mask names devices and nothing else', () {
    final url = devicesPatchUrl('student@subscribers.mshaban.app');
    expect(url, contains('documents/subscriptions/student@subscribers.mshaban.app'));
    expect(url, contains('updateMask.fieldPaths=devices'));
    expect(url, isNot(contains('active')));
    expect(url, isNot(contains('packages')));
  });

  test('the body carries devices and nothing else', () {
    final body = devicesPatchBody(<String>['a' * 32, 'b' * 32]);
    expect(body.keys, <String>['fields']);
    final fields = body['fields'] as Map<String, dynamic>;
    expect(fields.keys, <String>['devices']);
    final values = ((fields['devices'] as Map)['arrayValue'] as Map)['values'] as List;
    expect(values, hasLength(2));
    expect((values.first as Map)['stringValue'], 'a' * 32);
    final decoded = jsonDecode(jsonEncode(body)) as Map<String, dynamic>;
    expect(decoded.keys, <String>['fields']);
  });
}
