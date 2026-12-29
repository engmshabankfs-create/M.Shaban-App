import 'dart:convert';
import 'dart:io';

import 'dart:developer' as developer;

import 'update_check.dart' show kAppVersion;

/// Which build this copy is, written to the account's own document every time
/// the app opens.
///
/// The admin screen shows the number beside each student, so a support call
/// starts with the version the student is actually running instead of a guess
/// from the last release. The write is an upsert on the account's document,
/// masked to these three fields: nothing else in the record is touched, and a
/// refused write costs nothing but the number staying as it was.
///
/// It is deliberately separate from the push token document, which carries the
/// same number but only exists once FCM has issued a token.
String appVersionDocUrl(String uid) =>
    'https://firestore.googleapis.com/v1/projects/mshaban-app/databases/'
    '(default)/documents/users/$uid';

/// Exactly the fields the body carries.
const String kAppVersionMask = 'updateMask.fieldPaths=appVersion'
    '&updateMask.fieldPaths=appPlatform'
    '&updateMask.fieldPaths=appVersionAt';

Map<String, dynamic> appVersionBody({
  required String version,
  required String platform,
  required DateTime at,
}) =>
    {
      'fields': {
        'appVersion': {'stringValue': version},
        'appPlatform': {'stringValue': platform},
        'appVersionAt': {'timestampValue': at.toUtc().toIso8601String()},
      },
    };

/// The platform as the admin reads it: one word, no spaces.
String appVersionPlatform() {
  if (Platform.isAndroid) return 'android';
  if (Platform.isWindows) return 'windows';
  if (Platform.isIOS) return 'ios';
  if (Platform.isMacOS) return 'macos';
  if (Platform.isLinux) return 'linux';
  return 'other';
}

/// Writes the build's number to `users/<uid>`. Silent: a phone with no
/// connection keeps working on the copy it has, and the next open writes it
/// again.
Future<int?> reportAppVersion({
  required String uid,
  required Future<String?> Function() idToken,
  String version = kAppVersion,
  String? platform,
  DateTime? at,
}) async {
  if (uid.isEmpty) return null;
  String? token;
  try {
    token = await idToken();
  } catch (_) {
    token = null;
  }
  if (token == null || token.isEmpty) return null;
  // A build that was not told its version (a plain `flutter test` run) has
  // nothing to report: '0.0.0' in the admin would be a lie, not a version.
  if (version.isEmpty || version == '0.0.0') return null;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.patchUrl(
        Uri.parse('${appVersionDocUrl(uid)}?$kAppVersionMask'));
    request.headers.contentType = ContentType.json;
    request.headers.set('Authorization', 'Bearer $token');
    request.write(jsonEncode(appVersionBody(
      version: version,
      platform: platform ?? appVersionPlatform(),
      at: at ?? DateTime.now(),
    )));
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  } catch (e) {
    developer.log('app version report failed: $e', name: 'app_version');
    return null;
  } finally {
    client.close(force: true);
  }
}
