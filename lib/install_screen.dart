import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'theme.dart';

/// The window that runs an update, in the app's own language: the mark, the
/// two versions, one line, a bar and a number.
///
/// It is a window the size of a window, not the whole screen. The first
/// version of this took the screen over and he said it frightened him: a full
/// screen with nothing on it reads as a crash, not as progress.
///
/// Two phases, both counted. The download is counted from the bytes that
/// arrived. The install is counted from what the installer has unpacked into
/// its own temporary folder, against the size of the copy on disk - a real
/// quantity, not a timer pretending to be one. Windows will not let an
/// installer replace a running program, so the app closes when the installer
/// needs it and the new build opens by itself.
class UpdateProgressScreen extends StatefulWidget {
  const UpdateProgressScreen({
    super.key,
    required this.ar,
    required this.from,
    required this.to,
    required this.state,
  });

  final bool ar;
  final String from;
  final String to;
  final UpdateProgress state;

  @override
  State<UpdateProgressScreen> createState() => _UpdateProgressScreenState();
}

class _UpdateProgressScreenState extends State<UpdateProgressScreen> {
  @override
  Widget build(BuildContext context) {
    final ar = widget.ar;
    final s = widget.state;
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 40),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF050B14), Color(0xFF0B2240), Color(0xFF123C6E)],
                stops: [0.0, 0.55, 1.0],
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 40,
                  offset: Offset(0, 16),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(26, 24, 26, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.all(6),
                        child: Image.asset(
                          'assets/logo.png',
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.system_update_alt_rounded,
                            size: 24,
                            color: Color(0xFF0B3A66),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              ar ? 'تحديث M.Shaban' : 'M.Shaban update',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'SFArabic',
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 3),
                            // Both numbers read left to right whatever the
                            // app's direction is: a version is a number.
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                '${widget.from}  →  ${widget.to}',
                                maxLines: 1,
                                style: TextStyle(
                                  fontFamily: 'SFArabic',
                                  fontSize: 12.5,
                                  color: Colors.white.withValues(alpha: 0.6),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  ValueListenableBuilder<bool>(
                    valueListenable: s.installing,
                    builder: (context, installing, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          installing
                              ? (ar ? 'بيتثبّت دلوقتي' : 'Installing now')
                              : (ar
                                  ? 'بيتحمّل التحديث'
                                  : 'Downloading the update'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'SFArabic',
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (installing)
                          ValueListenableBuilder<int?>(
                            valueListenable: s.install,
                            builder: (context, value, _) =>
                                _Bar(value: value, ar: ar),
                          )
                        else
                          ValueListenableBuilder<int>(
                            valueListenable: s.download,
                            builder: (context, value, _) =>
                                _Bar(value: value, ar: ar),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    ar
                        ? 'البرنامج هيقفل لوحده ويفتح على النسخة الجديدة.'
                        : 'The app closes by itself and opens on the new version.',
                    maxLines: 2,
                    style: TextStyle(
                      fontFamily: 'SFArabic',
                      fontSize: 12,
                      height: 1.6,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bar and its number. A null value is a phase that cannot be counted
/// yet, and it says so with an empty bar and no number rather than inventing
/// one.
class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.ar});

  final int? value;
  final bool ar;

  @override
  Widget build(BuildContext context) {
    final v = value;
    final shown = (v ?? 0).clamp(0, 100);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Same direction as the download window and the installer: the bar
        // fills the way the language reads.
        Directionality(
          textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: v == null ? null : shown / 100,
              minHeight: 8,
              backgroundColor: Colors.white.withValues(alpha: 0.16),
              color: const Color(0xFF7FC0FF),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            // Left to right: a percentage is a number, not a word.
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                v == null ? '—' : '$shown%',
                style: const TextStyle(
                  fontFamily: 'SFArabic',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const Spacer(),
            if (v == null)
              Text(
                ar ? 'بيبدأ…' : 'Starting…',
                style: TextStyle(
                  fontFamily: 'SFArabic',
                  fontSize: 11.5,
                  color: Colors.white.withValues(alpha: 0.55),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// The plain download window: the app stays in front and the bar counts the
/// bytes coming from GitHub. The install screen comes after it, not instead of
/// it, on both platforms.
class UpdateDownloadScreen extends StatelessWidget {
  const UpdateDownloadScreen({
    super.key,
    required this.ar,
    required this.progress,
  });

  final bool ar;
  final ValueNotifier<int> progress;

  @override
  Widget build(BuildContext context) {
    final c = AppColors(Theme.of(context).brightness == Brightness.dark);
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 30,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: c.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(Icons.download_rounded,
                        size: 26, color: c.accent),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  ar ? 'بينزّل التحديث…' : 'Downloading the update…',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: c.text,
                  ),
                ),
                const SizedBox(height: 16),
                ValueListenableBuilder<int>(
                  valueListenable: progress,
                  builder: (context, percent, _) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // The bar fills the way the language reads: from the
                      // right in Arabic, from the left in English, the same as
                      // the installer that takes over afterwards.
                      Directionality(
                        textDirection:
                            ar ? TextDirection.rtl : TextDirection.ltr,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: percent <= 0 ? null : percent / 100,
                            minHeight: 7,
                            backgroundColor: c.separator,
                            color: kBlue,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text('$percent%',
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // The one thing to know before the window goes away on its
                // own: nothing is being asked of him, and the app comes back.
                Text(
                  ar
                      ? 'سَيُغلق التطبيق ويُفتح تلقائيًا بعد اكتمال التحميل — لا حاجة لأي إجراء منك.'
                      : "The app will close and reopen on its own after the download. You don't need to do anything.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: c.text.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What the download window hands back: the number to feed, and the way to
/// close it.
class DownloadProgress {
  DownloadProgress(this._close);

  final void Function() _close;

  /// 0-100 while the file is coming down.
  final ValueNotifier<int> progress = ValueNotifier<int>(0);

  void close() => _close();
}

/// Opens the download window and hands back the handle that drives it.
Future<DownloadProgress> showUpdateDownload(
  BuildContext context, {
  required bool ar,
}) async {
  BuildContext? dialogContext;
  final state = DownloadProgress(() {
    final c = dialogContext;
    if (c != null && Navigator.of(c).canPop()) Navigator.of(c).pop();
  });
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      dialogContext = ctx;
      return UpdateDownloadScreen(ar: ar, progress: state.progress);
    },
  ));
  await Future<void>.delayed(const Duration(milliseconds: 60));
  return state;
}

/// What the window is told as the update runs, and the handle that closes it.
class UpdateProgress {
  UpdateProgress(this._close);

  final void Function() _close;

  /// 0-100 while the file is coming down.
  final ValueNotifier<int> download = ValueNotifier<int>(0);

  /// True once the download is done and the installer is running.
  final ValueNotifier<bool> installing = ValueNotifier<bool>(false);

  /// 0-100 while the installer works, or null while it cannot be counted.
  final ValueNotifier<int?> install = ValueNotifier<int?>(null);

  void close() => _close();
}

/// Opens the window and hands back the handle that drives it.
Future<UpdateProgress> showUpdateProgress(
  BuildContext context, {
  required bool ar,
  required String from,
  required String to,
}) async {
  BuildContext? dialogContext;
  final state = UpdateProgress(() {
    final c = dialogContext;
    if (c != null && Navigator.of(c).canPop()) Navigator.of(c).pop();
  });
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (ctx) {
      dialogContext = ctx;
      return UpdateProgressScreen(ar: ar, from: from, to: to, state: state);
    },
  ));
  // One frame, so the window is on screen before the first byte moves.
  await Future<void>.delayed(const Duration(milliseconds: 60));
  return state;
}

/// Deletes the files a Windows install had to rename out of the way
/// (`*.tmp` beside the exe): Inno renames what it cannot overwrite and the new
/// build clears them the first time it opens.
Future<void> cleanInstallLeftovers() async {
  if (!Platform.isWindows) return;
  try {
    final dir = File(Platform.resolvedExecutable).parent;
    for (final e in dir.listSync(followLinks: false)) {
      if (e is File && e.path.toLowerCase().endsWith('.tmp')) {
        try {
          await e.delete();
        } catch (_) {}
      }
    }
  } catch (_) {}
}
