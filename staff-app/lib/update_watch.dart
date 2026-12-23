import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'version.dart';

/// One newer staff build, as the staff APK's own release describes it.
class StaffUpdate {
  const StaffUpdate({
    required this.version,
    required this.url,
    required this.notes,
  });

  final String version;
  final String url;
  final String notes;
}

List<int> _parts(String v) {
  final core = v.split('+').first.split('-').first.trim();
  final out = <int>[];
  for (final p in core.split('.')) {
    final n = int.tryParse(p.trim());
    if (n == null) return const <int>[];
    out.add(n);
  }
  return out;
}

/// Compares two dotted versions the way the page does: 1.2.10 is newer than
/// 1.2.9. Returns 0 when either side is not a version at all, so a release the
/// app cannot read is never treated as newer.
int compareVersions(String a, String b) {
  final x = _parts(a);
  final y = _parts(b);
  if (x.isEmpty || y.isEmpty) return 0;
  for (var i = 0; i < (x.length > y.length ? x.length : y.length); i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d > 0 ? 1 : -1;
  }
  return 0;
}

/// The release's own words, parsed. Null when it carries no version, no APK,
/// or nothing newer than [installed].
///
/// Pure on purpose: this is the decision the app makes on its own at launch,
/// so it is tested against the release's real shape without a network.
StaffUpdate? parseStaffRelease(Object? json, String installed) {
  if (json is! Map) return null;
  final body = '${json['body'] ?? ''}';
  final m = RegExp(r'version:\s*v?([0-9][0-9.]*)', caseSensitive: false)
      .firstMatch(body);
  final version = (m?.group(1) ??
          '${json['tag_name'] ?? ''}'.replaceFirst(RegExp('^v', caseSensitive: false), ''))
      .trim();
  if (version.isEmpty) return null;
  if (compareVersions(version, installed) <= 0) return null;
  var url = '';
  for (final asset in (json['assets'] as List? ?? const <Object>[])) {
    if (asset is! Map) continue;
    if ('${asset['name'] ?? ''}'.toLowerCase().endsWith('.apk')) {
      url = '${asset['browser_download_url'] ?? ''}';
      break;
    }
  }
  if (url.isEmpty) return null;
  return StaffUpdate(
    version: version,
    url: url,
    notes: '${json['name'] ?? ''}',
  );
}

/// Asks the staff APK's own release whether there is a newer build.
///
/// Throws when the release could not be read (no network, a refused request,
/// a body that is not JSON) so the caller can try again; returns null when the
/// release was read and there is simply nothing newer.
Future<StaffUpdate?> findStaffUpdate({String installed = kAppVersion}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final request = await client.getUrl(Uri.parse(kStaffApkReleaseApi));
    request.headers.set('Accept', 'application/vnd.github+json');
    request.headers.set('User-Agent', 'M.Shaban-Staff');
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    return parseStaffRelease(jsonDecode(body), installed);
  } finally {
    client.close(force: true);
  }
}
