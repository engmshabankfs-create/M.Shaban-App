import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// The staff app's own update, on Windows.
///
/// The page asks GitHub itself and shows the card; this is what the card's
/// button does on a real Windows build: the app downloads the installer the
/// release carries, checks it against the release's own size and digest, and
/// starts it. The installer is the one that asks for permission (it is a
/// per-machine install), installs, and brings the app back - the app never
/// installs anything itself, exactly as the student app does it.
class StaffSetup {
  const StaffSetup({
    required this.version,
    required this.url,
    required this.size,
    required this.digest,
  });

  final String version;
  final String url;
  final int size;

  /// "sha256:..." when GitHub reported one, empty otherwise.
  final String digest;
}

const String kStaffReleaseApi =
    'https://api.github.com/repos/engmshabankfs-create/M.Shaban-App/releases/tags/staff-latest';

/// The release's own record of the installer, so the download is checked
/// against what the release says rather than against what arrived.
Future<StaffSetup?> fetchStaffRelease() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final request = await client.getUrl(Uri.parse(kStaffReleaseApi));
    request.headers.set('Accept', 'application/vnd.github+json');
    request.headers.set('User-Agent', 'M.Shaban-Staff');
    final response = await request.close();
    if (response.statusCode != 200) return null;
    final text = await response.transform(utf8.decoder).join();
    final json = jsonDecode(text);
    if (json is! Map) return null;
    final body = '${json['body'] ?? ''}';
    final m = RegExp(r'version:\s*v?([0-9][0-9.]*)').firstMatch(body);
    final version = m?.group(1) ?? '';
    final assets = (json['assets'] as List?) ?? const [];
    for (final a in assets) {
      if (a is! Map) continue;
      final name = '${a['name'] ?? ''}';
      if (!name.toLowerCase().endsWith('.exe')) continue;
      return StaffSetup(
        version: version,
        url: '${a['browser_download_url'] ?? ''}',
        size: int.tryParse('${a['size'] ?? 0}') ?? 0,
        digest: '${a['digest'] ?? ''}',
      );
    }
    return null;
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

Directory _downloadDir() {
  final tmp = Directory.systemTemp.path;
  return Directory('$tmp\\mshaban-staff-update');
}

/// Downloads the installer, reporting 1..100, and returns it only when the
/// bytes are the ones the release named.
Future<File> downloadStaffInstaller(
  StaffSetup update, {
  required void Function(int percent) onProgress,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  final dir = _downloadDir();
  if (!await dir.exists()) await dir.create(recursive: true);
  final name = update.url.split('/').last;
  final file = File('${dir.path}\\$name');
  try {
    final request = await client.getUrl(Uri.parse(update.url));
    request.headers.set('User-Agent', 'M.Shaban-Staff');
    final response = await request.close();
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    final total = response.contentLength > 0 ? response.contentLength : update.size;
    final sink = file.openWrite();
    var got = 0;
    await for (final chunk in response) {
      sink.add(chunk);
      got += chunk.length;
      if (total > 0) onProgress(((got / total) * 100).clamp(0, 100).round());
    }
    await sink.flush();
    await sink.close();
    if (update.size > 0 && got != update.size) {
      throw const HttpException('the download is not the size the release names');
    }
    if (update.digest.startsWith('sha256:')) {
      final bytes = await file.readAsBytes();
      final actual = sha256.convert(bytes).toString();
      if (actual.toLowerCase() != update.digest.substring(7).toLowerCase()) {
        throw const HttpException('the download is not the file the release names');
      }
    }
    return file;
  } catch (_) {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
    rethrow;
  } finally {
    client.close(force: true);
  }
}

/// Starts the installer. It is the one that elevates and installs, and its
/// own post-install step opens the app again on the new version.
Future<bool> runStaffInstaller(File file) async {
  try {
    await Process.start(file.path, const [], mode: ProcessStartMode.detached);
    return true;
  } catch (_) {
    return false;
  }
}
