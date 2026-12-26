import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'play_protect_guide.dart';

import 'installed_package.dart';
import 'theme.dart';

/// The download page, the one place a failed update can always fall back to:
/// it carries all three files under the same names.
const String kDownloadPageUrl =
    'https://engmshabankfs-create.github.io/M.Shaban/app/';

/// The version this build was made from. CI passes the pubspec version with
/// --dart-define=APP_VERSION=..., so the app can tell whether the release on
/// GitHub is newer than what is installed.
const String kAppVersion =
    String.fromEnvironment('APP_VERSION', defaultValue: '0.0.0');

/// His releases live under one moving tag, so the version is read from the
/// release notes ("version: 1.2.0") rather than from the tag name.
const String _releaseApiDefault =
    'https://api.github.com/repos/engmshabankfs-create/M.Shaban-App/releases/tags/apk-latest';

/// Where the release is read from. Only a test ever changes it; the app always
/// asks GitHub.
String releaseApiUrl = _releaseApiDefault;

/// One newer build of the app, as GitHub describes it.
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.url,
    required this.size,
    this.digest,
  });

  final String version;
  final String url;
  final int size;

  /// GitHub's own sha256 of the asset ("sha256:abc..."), when it publishes
  /// one. Used to check the file before anything is launched.
  final String? digest;
}

// Flutter's own platform, not dart:io's: the same answer on a real phone and
// on a real Windows machine, and one a widget test can stand in for.
bool get _onAndroid => defaultTargetPlatform == TargetPlatform.android;
bool get _onWindows => defaultTargetPlatform == TargetPlatform.windows;

/// Asks GitHub whether a newer build exists for this platform. Null means
/// nothing to do: no newer version, another platform, or the check could not
/// be made - the app never bothers him about a failed check.
Future<AppUpdate?> findAppUpdate() async {
  if (!_onAndroid && !_onWindows) return null;
  // Without a known version there is nothing to compare against, so the app
  // stays quiet instead of offering the build it is already running.
  if (!_knowsOwnVersion) return null;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final request = await client.getUrl(Uri.parse(releaseApiUrl));
    request.headers.set('Accept', 'application/vnd.github+json');
    request.headers.set('User-Agent', 'M.Shaban-App');
    final response = await request.close();
    if (response.statusCode != 200) return null;
    final body = await response.transform(utf8.decoder).join();
    final json = jsonDecode(body) as Map<String, dynamic>;
    final version = _versionOf(json, windows: _onWindows);
    if (version == null || _compare(version, kAppVersion) <= 0) return null;
    final assets = <Map<String, dynamic>>[];
    for (final asset in (json['assets'] as List? ?? const [])) {
      if (asset is Map<String, dynamic>) assets.add(asset);
    }
    final abis = await _deviceAbis() ?? _abisFromDart();
    final chosen = _pickAsset(assets, abis: abis);
    if (chosen == null) return null;
    final url = chosen['browser_download_url'] as String?;
    if (url == null || url.isEmpty) return null;
    return AppUpdate(
      version: version,
      url: url,
      size: (chosen['size'] as num?)?.toInt() ?? 0,
      digest: chosen['digest'] as String?,
    );
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// Android's own answer about this device: Build.SUPPORTED_ABIS, most
/// preferred first. Null when it cannot be asked (another platform, or a
/// build without the channel).
const MethodChannel _abiChannel = MethodChannel('m.shaban/abi');

Future<List<String>?> _deviceAbis() async {
  if (!_onAndroid) return null;
  try {
    final raw = await _abiChannel.invokeMethod<List<Object?>>('supportedAbis');
    if (raw == null) return null;
    final out = <String>[];
    for (final a in raw) {
      if (a is String && a.isNotEmpty) out.add(a.toLowerCase());
    }
    return out.isEmpty ? null : out;
  } catch (_) {
    return null;
  }
}

/// The same question asked of Dart itself, for when the channel is not there.
List<String> _abisFromDart() {
  try {
    switch (Abi.current()) {
      case Abi.androidArm64:
        return const ['arm64-v8a'];
      case Abi.androidArm:
        return const ['armeabi-v7a'];
      case Abi.androidX64:
        return const ['x86_64'];
      case Abi.androidIA32:
        return const ['x86'];
      default:
        return const [];
    }
  } catch (_) {
    return const [];
  }
}

/// The file that fits this machine. A phone gets the build for its own
/// The one file every phone installs: M.Shaban.apk carries both arm64-v8a and
/// armeabi-v7a, so there is nothing to choose and nothing to infer. It used to
/// prefer the per-architecture files and fall back to this one, and that branch
/// is what left his phone on a build the universal file could not replace.
Map<String, dynamic>? _pickAsset(
  List<Map<String, dynamic>> assets, {
  List<String> abis = const [],
}) {
  final wanted = _onWindows ? 'm.shaban-setup.exe' : 'm.shaban.apk';
  for (final asset in assets) {
    if ((asset['name'] as String? ?? '').toLowerCase() == wanted) return asset;
  }
  if (_onWindows) return null;
  for (final asset in assets) {
    if ((asset['name'] as String? ?? '').toLowerCase().endsWith('.apk')) {
      return asset;
    }
  }
  return null;
}

/// The newest published version, read straight from the release notes.
///
/// The news check uses this so a notification never depends on the site's
/// version.json being edited by hand. Null when GitHub cannot be reached.
Future<String?> latestReleaseVersion() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final request = await client.getUrl(Uri.parse(releaseApiUrl));
    request.headers.set('Accept', 'application/vnd.github+json');
    request.headers.set('User-Agent', 'M.Shaban-App');
    final response = await request.close();
    if (response.statusCode != 200) return null;
    final body = await response.transform(utf8.decoder).join();
    final json = jsonDecode(body) as Map<String, dynamic>;
    return _versionOf(json, windows: false);
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

String? _versionOf(Map<String, dynamic> release, {required bool windows}) {
  final notes = release['body'] as String? ?? '';
  // Each platform reads its own line, so a Windows-only build can never show
  // up as an Android update, or the other way round. The plain "version:"
  // line belongs to the phone.
  final pattern = windows
      ? r'windows-version:\s*v?([0-9]+(?:\.[0-9]+)*)'
      : r'version:\s*v?([0-9]+(?:\.[0-9]+)*)';
  final fromNotes = RegExp(pattern, caseSensitive: false).firstMatch(notes);
  if (fromNotes != null) return fromNotes.group(1);
  if (windows) return null;
  final tag = release['tag_name'] as String? ?? '';
  final fromTag = RegExp(r'v?([0-9]+\.[0-9]+\.[0-9]+)').firstMatch(tag);
  return fromTag?.group(1);
}

/// The numbers in a version string: "1.2.3+45" reads as [1, 2, 3]. Empty
/// when the string carries nothing readable.
List<int> _parseVersion(String v) {
  final core = v.split('+').first.split('-').first.trim();
  if (core.isEmpty) return const [];
  final out = <int>[];
  for (final part in core.split('.')) {
    final n = int.tryParse(part.trim());
    if (n == null) return const [];
    out.add(n);
  }
  return out;
}

/// True only when the build really knows its own version. A build made
/// without the version define reads as 0.0.0, and such a build must never
/// announce an update it cannot actually compare.
bool get _knowsOwnVersion {
  final parts = _parseVersion(kAppVersion);
  return parts.isNotEmpty && parts.any((n) => n > 0);
}

/// 1 when [a] is newer than [b], -1 when older, 0 when the same or when
/// either side cannot be read.
int _compare(String a, String b) {
  final left = _parseVersion(a);
  final right = _parseVersion(b);
  if (left.isEmpty || right.isEmpty) return 0;
  for (var i = 0; i < 3; i++) {
    final l = i < left.length ? left[i] : 0;
    final r = i < right.length ? right[i] : 0;
    if (l != r) return l > r ? 1 : -1;
  }
  return 0;
}

/// Where the new build is put: the phone's own cache on Android, his
/// Downloads folder on Windows so he can find it after closing the app.
Directory _targetDir() {
  if (_onWindows) {
    final home =
        Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) return Directory('$home/Downloads');
  }
  return Directory('${Directory.systemTemp.path}/updates');
}

/// The update already on the phone for this version, when it is still the one
/// the release published.
///
/// A download is never repeated for nothing: a failed install, «حاول تاني», or
/// the next launch reuse the same file, checked against the release's size and
/// sha256 before it is trusted. A file for another version, or one that no
/// longer matches, is deleted here so the download starts clean.
Future<File?> cachedUpdate(AppUpdate update) async {
  try {
    final dir = _targetDir();
    final name = _onWindows
        ? 'M.Shaban-Setup-${update.version}.exe'
        : 'M.Shaban-${update.version}.apk';
    final file = File('${dir.path}/$name');
    if (!await file.exists()) return null;
    if (await file.length() == 0) return null;
    final ok = _onWindows
        ? await _looksLikeTheRelease(file, update)
        : await _apkMatchesRelease(file, update);
    if (!ok) {
      try {
        await file.delete();
      } catch (_) {}
      return null;
    }
    return file;
  } catch (_) {
    return null;
  }
}

/// Downloads the new build and reports 1..100 as it goes.
Future<File> downloadAppUpdate(
  AppUpdate update, {
  required void Function(int percent) onProgress,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final request = await client.getUrl(Uri.parse(update.url));
    request.headers.set('User-Agent', 'M.Shaban-App');
    final response = await request.close();
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    final total =
        response.contentLength > 0 ? response.contentLength : update.size;
    final dir = _targetDir();
    if (!await dir.exists()) await dir.create(recursive: true);
    final name = _onWindows
        ? 'M.Shaban-Setup-${update.version}.exe'
        : 'M.Shaban-${update.version}.apk';
    final file = File('${dir.path}/$name');
    final sink = file.openWrite();
    var received = 0;
    var shown = 0;
    try {
      await for (final chunk in response) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          final percent = ((received * 100) ~/ total).clamp(1, 100).toInt();
          if (percent != shown) {
            shown = percent;
            onProgress(percent);
          }
        }
      }
    } finally {
      await sink.flush();
      await sink.close();
    }
    if (received == 0) throw const HttpException('empty download');
    onProgress(100);
    return file;
  } finally {
    client.close(force: true);
  }
}

/// The channel the generated MainActivity answers on: the abi questions and
/// the update session both live there.
const MethodChannel _native = MethodChannel('m.shaban/abi');

/// True when the downloaded APK is the one the release published: same size,
/// and the same sha256 when GitHub gives one. A download that was cut short
/// fails here with a sentence instead of inside the installer.
Future<bool> _apkMatchesRelease(File file, AppUpdate update) async {
  try {
    final length = await file.length();
    if (update.size > 0 && length != update.size) return false;
    final digest = update.digest;
    if (digest != null && digest.startsWith('sha256:')) {
      // Streamed, not held in memory: the APK is over sixty megabytes.
      final actual = await sha256.bind(file.openRead()).first;
      if (actual.toString().toLowerCase() !=
          digest.substring(7).toLowerCase()) {
        return false;
      }
    }
    return true;
  } catch (_) {
    return false;
  }
}

/// Hands the APK to the phone's own installer.
///
/// The file is copied where the app's FileProvider serves it, and the installer
/// is opened on that content:// URI: the system runs the install itself, which
/// is the path that works whether he confirms with a fingerprint or with the
/// PIN. A PackageInstaller session used to be committed here instead, and it
/// was the session that failed at the PIN step with a status nobody could
/// read.
///
/// Null when the installer opened; the reason when it could not be.
Future<String?> _commitToInstaller(File file) async {
  try {
    await _native.invokeMethod<bool>('installApk', {'path': file.path});
    return null;
  } on PlatformException catch (e) {
    return e.message ?? e.code;
  } catch (_) {
    return 'INSTALL_FAILED: the installer did not open';
  }
}

/// Deletes downloads an earlier update left behind. The installer reads its own
/// copy from the app's folder, so nothing in this one is needed twice. Android
/// only: on Windows the folder is his Downloads.
Future<void> sweepOldUpdates({
  Duration olderThan = const Duration(days: 1),
}) async {
  if (!_onAndroid) return;
  try {
    final dir = _targetDir();
    if (!await dir.exists()) return;
    final now = DateTime.now();
    await for (final entry in dir.list()) {
      try {
        // The file for the version on offer is what a retry installs from, so
        // only files past their day are cleared.
        final stat = await entry.stat();
        if (now.difference(stat.modified) > olderThan) {
          await entry.delete(recursive: true);
        }
      } catch (_) {}
    }
  } catch (_) {}
}

class _Words {
  const _Words(this.ar, this.windows);
  final bool ar;
  final bool windows;

  String get title => ar ? 'تحديث مطلوب' : 'Update required';
  String body(String v) {
    if (windows) {
      return ar
          ? 'الإصدار ($v) لازم يتثبّت الأول، والبرنامج مش هيشتغل قبل كده. '
              'هنزّله وأفتح المثبت على طول، كمّل خطوات التثبيت والبرنامج '
              'هيرجع يفتح لوحده.'
          : 'Version $v has to be installed first; the app does not work '
              'until it is. It downloads and the installer opens by itself; '
              'finish the steps and the app reopens.';
    }
    return ar
        ? 'الإصدار ($v) لازم يتثبّت الأول، والتطبيق مش هيشتغل قبل كده. '
            'دوس تحديث وهو هينزّل ويثبّت لوحده.'
        : 'Version $v has to be installed first; the app does not work until '
            'it is. Tap Update and it downloads and installs by itself.';
  }

  String get update => ar ? 'تحديث الآن' : 'Update now';
  String get retry => ar ? 'حاول تاني' : 'Try again';
  String get closeForNow => ar ? 'بعد كده' : 'Not now';
  String get stillOld => ar
      ? 'التطبيق مش هيشتغل غير بعد ما التحديث يتم. جرّب تاني لما النت يرجع.'
      : 'The app does not work until the update goes through. Try again when '
          'the connection is back.';
  String get downloadHere => ar
      ? 'حمّل النسخة من هنا'
      : 'Download the build from here';
  String get downloading => ar ? 'بينزّل التحديث…' : 'Downloading the update…';
  String get downloadFailed => ar
      ? 'تعذّر تنزيل التحديث، يُرجى المحاولة مرة أخرى'
      : 'Could not download the update';
  String get installFailed => ar
      ? 'نُزّل التحديث لكن تعذّر فتح المثبّت'
      : 'Downloaded, but the installer did not open';
  String get badFile => ar
      ? 'ملف التحديث غير مطابق للمنشور، وقد حُذف ولن يُثبّت'
      : 'The downloaded file did not match the release; it was deleted';
  String installFailedWith(String reason) => ar
      ? 'التثبيت مرفوض من النظام: $reason'
      : 'Android refused the install: $reason';
  String get opening => ar ? 'بيفتح المثبت…' : 'Opening the installer…';
}

/// True when the machine has a network interface up at all. Deliberately
/// cheap and local: no radio, no request, and false on any error.
Future<bool> _hasConnection() async {
  try {
    final interfaces = await NetworkInterface.list(
      includeLoopback: false,
      type: InternetAddressType.any,
    ).timeout(const Duration(seconds: 2));
    for (final interface in interfaces) {
      if (interface.addresses.isNotEmpty) return true;
    }
    return false;
  } catch (_) {
    return false;
  }
}

/// The check the app runs by itself, on both platforms: once, two seconds
/// after the app is up (not while the opening is still playing), then every
/// half hour for as long as it stays open. Nothing here needs a tap - the one
/// place he could have pressed was Settings, and that is exactly how a
/// published version went unnoticed. Returns the timers so whoever started
/// them can stop them again.
List<Timer> startUpdateChecks(
  BuildContext? Function() context, {
  required bool Function(BuildContext) arOf,
  void Function(AppUpdate update)? onFound,
}) {
  void check() {
    final c = context();
    if (c == null || !c.mounted) return;
    unawaited(maybeShowAppUpdate(c, ar: arOf(c), onFound: onFound));
  }

  return [
    Timer(const Duration(seconds: 2), check),
    Timer.periodic(const Duration(minutes: 30), (_) => check()),
  ];
}

/// Called once when the app opens, after the first frame. Offline it does
/// nothing at all - no check, no spinner, no message - and it only ever
/// speaks up when a newer build is waiting.
/// True while the update prompt is on screen. The check runs on a timer, so
/// this is what keeps it from stacking a second copy on top of the first.
bool _promptOpen = false;

Future<void> maybeShowAppUpdate(BuildContext context,
    {required bool ar, void Function(AppUpdate update)? onFound}) async {
  if (!_onAndroid && !_onWindows) return;
  if (_promptOpen) return;
  if (!await _hasConnection()) return;
  final update = await findAppUpdate();
  if (update == null || !context.mounted) return;
  // The bell keeps it too, so an update he closed the card on is still waiting
  // for him where every other piece of news waits.
  onFound?.call(update);
  _promptOpen = true;
  try {
    final w = _Words(ar, _onWindows);
    // There is no "later" any more: the app is on the old build until this is
    // done, and the one tap that starts it is the only choice offered.
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (context) => PopScope(
        canPop: false,
        child: _UpdateCard(update: update, w: w),
      ),
    );
    if (!context.mounted) return;
    await _downloadAndInstall(context, update, w);
  } finally {
    _promptOpen = false;
  }
}

Future<void> _downloadAndInstall(
  BuildContext context,
  AppUpdate update,
  _Words w,
) async {
  // A failed download is not the end of the update: it is one attempt that
  // says what went wrong and offers the same thing again, with the app still
  // on the old build and the reason in front of him.
  while (true) {
    final failure = await _attemptUpdate(context, update, w);
    if (failure == null) return;
    if (!context.mounted) return;
    final again = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (context) => PopScope(
        canPop: false,
        child: _RetryCard(message: failure, w: w),
      ),
    );
    if (again != true || !context.mounted) return;
  }
}

/// One attempt: download, check the file, then hand it to the installer.
/// Null when it got as far as it can - the installer is opening, or the app is
/// closing to let it work - and the sentence to show when it did not.
Future<String?> _attemptUpdate(
  BuildContext context,
  AppUpdate update,
  _Words w,
) async {
  final progress = ValueNotifier<int>(0);
  final navigator = Navigator.of(context, rootNavigator: true);
  var closed = false;
  final dialog = showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: _Card(
        children: [
          const _CardIcon(icon: Icons.download_rounded),
          const SizedBox(height: 14),
          _CardTitle(text: w.downloading),
          const SizedBox(height: 16),
          ValueListenableBuilder<int>(
            valueListenable: progress,
            builder: (context, percent, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: percent <= 0 ? null : percent / 100,
                    minHeight: 7,
                    backgroundColor: AppColors(
                            Theme.of(context).brightness == Brightness.dark)
                        .separator,
                    color: kBlue,
                  ),
                ),
                const SizedBox(height: 10),
                Text('$percent%',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    ),
  ).whenComplete(() => closed = true);

  Future<void> closeProgress() async {
    if (!closed) {
      closed = true;
      navigator.pop();
    }
    await dialog;
  }

  try {
    // A file that already downloaded for this version is the file: nothing is
    // fetched twice because an install was refused or he tapped retry.
    final cached = await cachedUpdate(update);
    final file = cached ??
        await downloadAppUpdate(
          update,
          onProgress: (percent) => progress.value = percent,
        );
    await closeProgress();
    if (!context.mounted) return null;
    if (_onWindows) {
      // He already tapped update, so that tap is the consent: check the file
      // against the release, start the installer, and close the app so the
      // installer can replace its files. UAC and SmartScreen stay exactly as
      // Windows shows them; nothing is suppressed or elevated here.
      if (!await _looksLikeTheRelease(file, update)) {
        try {
          await file.delete();
        } catch (_) {}
        return w.badFile;
      }
      if (!await _launchInstaller(file)) return w.installFailed;
      await Future<void>.delayed(const Duration(milliseconds: 600));
      exit(0);
    }
    // A phone that installed the old split build cannot take one universal
    // APK over it, whatever the version code says. Saying so is the difference
    // between a plain instruction and the installer's generic failure.
    final splits = await installedSplits();
    if (splits.isNotEmpty) {
      if (!context.mounted) return null;
      await showSplitReinstall(context, ar: w.ar);
      return null;
    }
    if (!context.mounted) return null;
    // The two Google screens come before the installer, so he already knows
    // the taps he is about to make. Nothing opens until he taps OK.
    if (!await showPlayProtectGuide(context, ar: w.ar)) return null;
    if (!context.mounted) return null;
    // Checked against the release before the system is asked to install it:
    // the same size and sha256 Windows already checks, so a download that was
    // cut short never reaches the installer.
    if (!await _apkMatchesRelease(file, update)) {
      try {
        await file.delete();
      } catch (_) {}
      return w.badFile;
    }
    final refused = await _commitToInstaller(file);
    // The file stays on the phone on purpose: the installer reads its own copy
    // from the app's folder, and a refused install or a retry reuses this one
    // instead of downloading sixty megabytes again.
    if (refused != null) return w.installFailedWith(refused);
    // The system is running the install now, and it says anything it has to
    // say in its own screen. Nothing is waited on here: the version check on
    // the next open is what speaks if it did not go through.
    return null;
  } catch (_) {
    await closeProgress();
    return w.downloadFailed;
  } finally {
    progress.dispose();
  }
}

/// True when the file on disk is the one the release published: same size,
/// same sha256 when GitHub gives one, and a real Windows executable.
Future<bool> _looksLikeTheRelease(File file, AppUpdate update) async {
  try {
    final length = await file.length();
    if (update.size > 0 && length != update.size) return false;
    final raf = await file.open();
    try {
      final head = await raf.read(2);
      if (head.length < 2 || head[0] != 0x4D || head[1] != 0x5A) return false;
    } finally {
      await raf.close();
    }
    final digest = update.digest;
    if (digest != null && digest.startsWith('sha256:')) {
      final bytes = await file.readAsBytes();
      final actual = sha256.convert(bytes).toString();
      if (actual.toLowerCase() != digest.substring(7).toLowerCase()) {
        return false;
      }
    }
    return true;
  } catch (_) {
    return false;
  }
}

/// Starts the installer for him. An installed copy updates in place; a
/// portable folder is updated in place too, by pointing the installer at the
/// folder the app is running from. The installer brings the app back after it
/// finishes (its own post-install step).
Future<bool> _launchInstaller(File file) async {
  try {
    final dir = File(Platform.resolvedExecutable).parent.path;
    final installed = File('$dir\\unins000.exe').existsSync();
    final args = installed ? <String>[] : <String>['/DIR=$dir'];
    await Process.start(file.path, args, mode: ProcessStartMode.detached);
    return true;
  } catch (_) {
    return false;
  }
}

/// The update prompt, in the app's own language: a rounded card with the
/// icon, the version in a small pill, two lines about it, and one clear button
/// beside a quiet way out.
class _UpdateCard extends StatelessWidget {
  const _UpdateCard({required this.update, required this.w});

  final AppUpdate update;
  final _Words w;

  @override
  Widget build(BuildContext context) {
    return _Card(
      children: [
        const _CardIcon(icon: Icons.system_update_alt_rounded),
        const SizedBox(height: 14),
        _CardTitle(text: w.title),
        const SizedBox(height: 8),
        Center(child: _VersionPill(version: update.version)),
        const SizedBox(height: 12),
        Text(
          w.body(update.version),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            height: 1.6,
            color: AppColors(Theme.of(context).brightness == Brightness.dark)
                .secondary,
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 46,
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: kBlue,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              w.update,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// What he sees when the update itself fails: the reason, one button to try
/// the same thing again, and a quiet way out so a dead connection is never a
/// dead app. The next check brings the prompt straight back.
class _RetryCard extends StatelessWidget {
  const _RetryCard({required this.message, required this.w});

  final String message;
  final _Words w;

  @override
  Widget build(BuildContext context) {
    final c = AppColors(Theme.of(context).brightness == Brightness.dark);
    return _Card(
      children: [
        const _CardIcon(icon: Icons.error_outline_rounded),
        const SizedBox(height: 14),
        _CardTitle(text: message),
        const SizedBox(height: 10),
        Text(
          w.stillOld,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, height: 1.6, color: c.secondary),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 46,
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: kBlue,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              w.retry,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 44,
          child: OutlinedButton(
            onPressed: () {
              launchUrl(
                Uri.parse(kDownloadPageUrl),
                mode: LaunchMode.externalApplication,
              ).catchError((_) => false);
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: kBlue,
              side: BorderSide(color: kBlue.withValues(alpha: 0.5)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              w.downloadHere,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(height: 2),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            w.closeForNow,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: c.secondary,
            ),
          ),
        ),
      ],
    );
  }
}

/// The card every one of these dialogs sits in.
class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppColors(dark);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.45 : 0.12),
                blurRadius: 30,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _CardIcon extends StatelessWidget {
  const _CardIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          color: kBlue.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: kBlue, size: 27),
      ),
    );
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = AppColors(Theme.of(context).brightness == Brightness.dark);
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 16.5,
        fontWeight: FontWeight.w700,
        color: c.text,
      ),
    );
  }
}

class _VersionPill extends StatelessWidget {
  const _VersionPill({required this.version});

  final String version;

  @override
  Widget build(BuildContext context) {
    final c = AppColors(Theme.of(context).brightness == Brightness.dark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: c.page,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.separator),
      ),
      child: Text(
        version,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: c.accent,
        ),
      ),
    );
  }
}
