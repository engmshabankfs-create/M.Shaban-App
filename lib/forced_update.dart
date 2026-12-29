// The forced update: the one screen a build cannot walk away from.
//
// This is a second way to the same goal as the update window in
// update_check.dart, and it is a separate path on purpose. That window asks
// GitHub about a release, decides whether it is optional, downloads the file
// and hands it to the installer; if any of that breaks, this still has to work.
// So nothing here is shared with it: a different source (the settings document
// in the database), a different read, a different screen, its own timer and its
// own place in the app's life. The only thing the two have in common is the
// palette every screen uses.
//
// How a send works: the admin writes a counter (`seq`) into the settings
// document. A device shows the screen when that number is bigger than the last
// one it was shown, and for no other reason. Nothing here compares versions and
// nothing here shows anything on its own: one press in the admin panel, one
// screen, on every device that has not seen that number yet.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';

/// The settings document the admin writes, one pair of fields per app:
/// `studentSeq` / `studentVersion` / `studentSentAt` for this app, and the
/// `staff…` fields for the other one. The counter is the only thing that
/// decides anything here.
const String kForcedUpdateDocument = 'settings/forcedUpdate';

/// This build's own version, passed in by CI the same way the update window
/// gets it. Its own constant rather than an import from update_check.dart: the
/// two paths share no code.
const String kForcedOwnVersion =
    String.fromEnvironment('APP_VERSION', defaultValue: '');

/// The three files at the release's own stable addresses. A link either
/// downloads the file or it does not; nothing here reads or parses a release.
const String kForcedApkUrl =
    'https://github.com/engmshabankfs-create/M.Shaban-App/releases/download/'
    'apk-latest/M.Shaban.apk';
const String kForcedSetupUrl =
    'https://github.com/engmshabankfs-create/M.Shaban-App/releases/download/'
    'apk-latest/M.Shaban-Setup.exe';
const String kForcedPortableUrl =
    'https://github.com/engmshabankfs-create/M.Shaban-App/releases/download/'
    'apk-latest/M.Shaban-Windows-x64.zip';

/// Where a student goes when the update will not work for him: the same number
/// the app's other support buttons open, with no message written for him.
const String kForcedSupportUrl = 'https://wa.me/201094517814';

/// Where the app keeps the last `seq` it put in front of him.
const String kForcedSeqKey = 'ms_forced_update_seq';

/// What the settings document says.
class ForcedUpdate {
  const ForcedUpdate({
    required this.seq,
    this.version = '',
    this.at,
  });

  /// The counter. One press, one number.
  final int seq;

  /// The version the send names. It is never a condition and never on the
  /// screen: no version number is shown to a student anywhere in this app. It
  /// goes to the log, where it is useful and invisible.
  final String version;

  /// When the send was made, when the document says.
  final DateTime? at;
}

/// One GET of the settings document, as the app makes it. A test stands in for
/// the server by replacing this, and nothing else in the app calls it.
Future<(int, String)> Function(Uri url, String token) forcedUpdateFetch =
    _realForcedFetch;

Future<(int, String)> _realForcedFetch(Uri url, String token) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final request = await client.getUrl(url);
    request.headers.set('Authorization', 'Bearer $token');
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    return (response.statusCode, body);
  } finally {
    client.close(force: true);
  }
}

/// Whether this copy is at or past the version a send named.
///
/// A copy on the named version has done what the send asked for, and so has one
/// that is ahead of it: the numbering restarts at 0.0.1, and a device sitting on
/// a build that only looks older must never be locked on this screen forever.
/// Only a copy that is behind the named version stays there.
///
/// The comparison is by number, not by text - "0.0.10" is newer than "0.0.9",
/// which a string compare gets backwards. When either side cannot be read as
/// numbers the two are compared as text, so an odd value still behaves the way
/// it used to.
bool sameVersion(String wanted, String own) {
  final w = _versionNumbers(wanted);
  final o = _versionNumbers(own);
  if (w.isEmpty || o.isEmpty) return wanted.trim() == own.trim();
  for (var i = 0; i < 3; i++) {
    final left = i < w.length ? w[i] : 0;
    final right = i < o.length ? o[i] : 0;
    if (left != right) return right > left;
  }
  return true;
}

/// The numbers in a version string: "1.3.47+166" reads as [1, 3, 47]. Empty
/// when there is nothing readable in it.
List<int> _versionNumbers(String v) {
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

/// The document's own address.
Uri forcedUpdateUrl() => Uri.parse(
    'https://firestore.googleapis.com/v1/projects/mshaban-app/databases/'
    '(default)/documents/$kForcedUpdateDocument');

/// Reads the settings document. Null when there is nothing to act on: no
/// document, no answer, no network, no number, or a send addressed to another
/// account. The app then carries on exactly as it was, which is what an
/// unreachable server has to mean.
Future<ForcedUpdate?> readForcedUpdate({String? token}) async {
  if (token == null || token.isEmpty) return null;
  try {
    final (status, body) = await forcedUpdateFetch(forcedUpdateUrl(), token);
    if (status != 200) return null;
    final json = jsonDecode(body) as Map<String, dynamic>;
    final fields = (json['fields'] as Map?) ?? const {};
    final seqField = fields['studentSeq'];
    final seq =
        seqField is Map ? int.tryParse('${seqField['integerValue']}') : null;
    if (seq == null) return null;
    String text(String key) {
      final f = fields[key];
      return f is Map ? '${f['stringValue'] ?? ''}' : '';
    }

    final at = fields['studentSentAt'];
    return ForcedUpdate(
      seq: seq,
      version: text('studentVersion'),
      at: at is Map ? DateTime.tryParse('${at['timestampValue'] ?? ''}') : null,
    );
  } catch (_) {
    return null;
  }
}

/// The number this device has stored, and whether it could be read at all.
///
/// A null value with `true` means the device has never been told a number - the
/// first time the app opens on it. `false` means the store could not be read,
/// which is not the same thing and must not be treated as a starting point.
Future<(int?, bool)> storedForcedSeq() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getInt(kForcedSeqKey), true);
  } catch (_) {
    return (null, false);
  }
}

/// The last number this device was shown, zero when it has none.
Future<int> lastForcedSeq() async => (await storedForcedSeq()).$1 ?? 0;

/// Records a number as shown, so the same press does not come back.
Future<void> rememberForcedSeq(int seq) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(kForcedSeqKey, seq);
  } catch (_) {}
}

/// Whether this Windows copy was put there by the installer, which installs
/// into `%LOCALAPPDATA%\Programs\M.Shaban`. Anything else is a copy somebody
/// unzipped wherever they liked, and that one updates from the portable zip.
bool windowsCopyIsInstalled(String executable, {String? localAppData}) {
  final local = (localAppData ?? Platform.environment['LOCALAPPDATA'] ?? '')
      .toLowerCase()
      .replaceAll('/', r'\');
  if (local.isEmpty) return true; // the common case, and the safe one
  final exe = executable.toLowerCase().replaceAll('/', r'\');
  return exe.startsWith('$local\\programs\\m.shaban');
}

/// The file this copy should download: the APK on a phone, the installer on an
/// installed Windows copy, the portable zip on a copy somebody unzipped.
String forcedUpdateUrlFor({
  required bool windows,
  String executable = '',
  String? localAppData,
}) {
  if (!windows) return kForcedApkUrl;
  return windowsCopyIsInstalled(executable, localAppData: localAppData)
      ? kForcedSetupUrl
      : kForcedPortableUrl;
}

/// True while the screen is up, so the timer and the resume cannot stack two.
bool forcedUpdateOnScreen = false;

/// Checks the settings document and, when it carries a number this device has
/// not seen, puts the screen in front of everything. Returns true when it did.
///
/// The counter is the only condition. Nothing else decides this screen.
Future<bool> checkForcedUpdate(
  BuildContext context, {
  required Future<String?> Function() token,
  required bool ar,
  bool? windows,
  String? executable,
  String ownVersion = kForcedOwnVersion,
}) async {
  if (forcedUpdateOnScreen) return false;
  if (!context.mounted) return false;
  ForcedUpdate? update;
  try {
    update = await readForcedUpdate(token: await token());
  } catch (_) {
    update = null;
  }
  if (update == null || !context.mounted) return false;
  final (seen, couldRead) = await storedForcedSeq();
  if (!couldRead) return false; // no baseline this time; it tries again later
  if (seen == null) {
    // The first time the app opens on this device, the number that is already
    // there is where it starts: that send was not addressed to it - the device
    // has just installed the build. Nothing is shown, and nothing is lost.
    await rememberForcedSeq(update.seq);
    return false;
  }
  if (update.seq <= seen) return false;
  // The send is done only when this copy is exactly the version it named -
  // after the update has been downloaded, the old copy uninstalled and the new
  // one installed. A copy ahead of it is not done either: the number in the
  // document is the one that counts, in both directions. Pressing the button
  // does not end the send; opening again on the matching build does.
  final wanted = update.version;
  if (wanted.isNotEmpty &&
      ownVersion.isNotEmpty &&
      sameVersion(wanted, ownVersion)) {
    await rememberForcedSeq(update.seq);
    return false;
  }
  final onWindows = windows ?? !Platform.isAndroid;
  forcedUpdateOnScreen = true;
  try {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ForcedUpdatePage(
          update: update!,
          ar: ar,
          url: forcedUpdateUrlFor(
            windows: onWindows,
            executable: executable ?? Platform.resolvedExecutable,
          ),
        ),
      ),
    );
  } finally {
    forcedUpdateOnScreen = false;
  }
  return true;
}

/// The confirmation the update button opens: what has to happen, in the order
/// it has to happen, and a box he has to tick before anything downloads. The
/// continue button does nothing until it is ticked; cancel puts him back on the
/// screen he came from, which stays exactly as it was.
class ForcedUpdateConfirm extends StatefulWidget {
  const ForcedUpdateConfirm({super.key, required this.ar});

  final bool ar;

  @override
  State<ForcedUpdateConfirm> createState() => _ForcedUpdateConfirmState();
}

class _ForcedUpdateConfirmState extends State<ForcedUpdateConfirm> {
  bool _agreed = false;

  @override
  Widget build(BuildContext context) {
    final ar = widget.ar;
    final c = AppColors(Theme.of(context).brightness == Brightness.dark);
    return AlertDialog(
      backgroundColor: c.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        ar ? 'قبل ما تنزّل' : 'Before you download',
        style: TextStyle(
            fontSize: 15, fontWeight: FontWeight.w800, color: c.text),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            ar
                ? 'النسخة الجديدة هتتنزّل الأول. بعد ما التنزيل يخلص، الغي تثبيت النسخة اللي انت عليها دلوقتي، وبعد كده ثبّت النسخة الجديدة.'
                : 'The new version downloads first. When it has finished, uninstall the version you are on now, then install the new one.',
            style: TextStyle(fontSize: 12.5, height: 1.7, color: c.secondary),
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: () => setState(() => _agreed = !_agreed),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Checkbox(
                    value: _agreed,
                    onChanged: (v) => setState(() => _agreed = v ?? false),
                    activeColor: kBlue,
                  ),
                  Expanded(
                    child: Text(
                      ar
                          ? 'أيوه، فهمت ومتابع'
                          : 'Yes, I understand and will continue',
                      style: TextStyle(fontSize: 12.5, color: c.text),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(ar ? 'إلغاء' : 'Cancel',
              style: TextStyle(fontSize: 12.5, color: c.secondary)),
        ),
        FilledButton(
          // Nothing to press until he has said he understands.
          onPressed: _agreed ? () => Navigator.of(context).pop(true) : null,
          style: FilledButton.styleFrom(
            backgroundColor: kBlue,
            disabledBackgroundColor: c.separator,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Text(
            ar ? 'متابعة' : 'Continue',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

/// The two versions this screen is about: the copy in his hand and the one the
/// send named. Two labelled rows, not one sentence: a sentence with two numbers
/// in it reads backwards in Arabic, and the number is the whole point of this
/// line.
class _ForcedVersions extends StatelessWidget {
  const _ForcedVersions({
    required this.ar,
    required this.from,
    required this.to,
  });

  final bool ar;
  final String from;
  final String to;

  Widget _row(AppColors c, String label, String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12.5, color: c.secondary),
        ),
        const SizedBox(width: 12),
        // Left to right whatever the app's direction is: a version is a
        // number, not a word.
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: c.text,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = from.trim();
    final t = to.trim();
    if (f.isEmpty && t.isEmpty) return const SizedBox.shrink();
    final c = AppColors(Theme.of(context).brightness == Brightness.dark);
    final rows = <Widget>[
      if (f.isNotEmpty) _row(c, ar ? 'الإصدار الحالي' : 'Your version', f),
      if (f.isNotEmpty && t.isNotEmpty) const SizedBox(height: 7),
      if (t.isNotEmpty) _row(c, ar ? 'الإصدار الجديد' : 'The new version', t),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: kBlue.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: rows),
    );
  }
}

/// The screen itself: full, opaque, and with no way back. Its one button opens
/// the right file for this copy.
///
/// There is no second state and no second button: a press in the admin panel is
/// a press, and the only thing that ends this screen is the update.
class ForcedUpdatePage extends StatefulWidget {
  const ForcedUpdatePage({
    super.key,
    required this.update,
    required this.ar,
    required this.url,
    this.launch,
    this.launchSupport,
  });

  final ForcedUpdate update;
  final bool ar;
  final String url;

  /// For a test: what opening the link does.
  final Future<bool> Function(Uri url)? launch;

  /// For a test: what opening the support link does.
  final Future<bool> Function(Uri url)? launchSupport;

  @override
  State<ForcedUpdatePage> createState() => _ForcedUpdatePageState();
}

class _ForcedUpdatePageState extends State<ForcedUpdatePage> {
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    // The numbers go to the log, not to the screen: no version is shown to a
    // student anywhere in this app.
    debugPrint('[forced-update] shown seq=${widget.update.seq} '
        'version=${widget.update.version} own=$kForcedOwnVersion');
  }

  Future<void> _open() async {
    // Nothing downloads until he has read the order and ticked the box.
    final agreed = await showDialog<bool>(
      context: context,
      builder: (_) => ForcedUpdateConfirm(ar: widget.ar),
    );
    if (agreed != true || !mounted) return;
    final launch = widget.launch ??
        (Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);
    var ok = false;
    try {
      ok = await launch(Uri.parse(widget.url));
    } catch (_) {
      ok = false;
    }
    // Opening the link is not updating: the number is recorded when the app
    // next opens on the new build, not here. Otherwise one press would be
    // enough to make the update stop being forced.
    if (!ok && mounted) setState(() => _failed = true);
  }

  /// Opens the support chat. Nothing is written for him: an empty chat, the
  /// same as the other support buttons in the app.
  Future<void> _support() async {
    final open = widget.launchSupport ??
        (Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);
    try {
      await open(Uri.parse(kForcedSupportUrl));
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.ar;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppColors(dark);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: c.page,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        color: kBlue.withValues(alpha: dark ? 0.18 : 0.10),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.system_update_rounded,
                          size: 40, color: kBlue),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    ar ? 'لازم تحدّث التطبيق' : 'Update the app',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: c.text,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    ar
                        ? 'نزّل النسخة الجديدة عشان تكمّل. التطبيق مش هيفتح غير بعد ما التحديث يخلص.'
                        : 'Download the new version to carry on. The app will not open until the update is done.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.7,
                      color: c.secondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: _ForcedVersions(
                      ar: ar,
                      from: kForcedOwnVersion,
                      to: widget.update.version,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 50,
                    child: FilledButton(
                      onPressed: _open,
                      style: FilledButton.styleFrom(
                        backgroundColor: kBlue,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        ar ? 'تحديث' : 'Update',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: _support,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.text,
                        side: BorderSide(color: c.separator),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        ar ? 'تواصل مع الدعم الفني' : 'Contact support',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        // The colour is on the label itself: the button's own
                        // foreground is a theme value, and the label went
                        // missing in English when the theme was mid-change.
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: c.text,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    ar
                        ? 'دوس تحديث ونزّل النسخة الجديدة، وبعدين الغي تثبيت النسخة الحالية، وبعد كده ثبّت النسخة اللي نزّلتها.'
                        : 'Press Update and download the new version, then uninstall the version you have, then install the one you downloaded.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.7,
                      fontWeight: FontWeight.w800,
                      color: c.text,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    ar
                        ? 'تقدر تسجّل بنفس الإيميل أو تعمل حساب جديد، مفيش مشكلة.'
                        : 'You can sign in with the same email, or create a new account — either is fine.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.7,
                      color: c.secondary,
                    ),
                  ),
                  if (_failed) ...[
                    const SizedBox(height: 12),
                    Text(
                      ar
                          ? 'مش قادرين نفتح المتصفح — افتح صفحة التنزيل من أي متصفح'
                          : 'We could not open the browser — open the download page in any browser',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: kRed),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
