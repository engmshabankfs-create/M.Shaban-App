import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';

import 'play_protect_guide.dart';
import 'shell_words.dart';

/// Downloads the new staff APK and hands it to Android's installer.
///
/// This is the phone half of the update button on the staff page's own
/// settings screen: the page asks GitHub whether there is a newer build, and
/// when there is, the tap on its "تحديث" button lands here. The steps are the
/// student app's, in the same order, because the two apps update the same way
/// on the same phone: download with a progress card, say what Android is about
/// to ask, then open the installer.
class Installer {
  static const MethodChannel _channel = MethodChannel('m.shaban.staff/install');

  /// Whether Android lets this app install packages at all. True when the
  /// channel is not there (a platform without the question).
  static Future<bool> canInstall() async {
    try {
      final ok = await _channel.invokeMethod<bool>('canInstall');
      return ok ?? true;
    } catch (_) {
      return true;
    }
  }

  /// The system screen where "allow from this source" lives.
  static Future<bool> openInstallSettings() async {
    try {
      final ok = await _channel.invokeMethod<bool>('installSettings');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// One tap on the page's update button: everything from here on is the app's.
  static Future<void> start(
    BuildContext context, {
    required String url,
    required String version,
    required ShellWords w,
  }) async {
    if (!await canInstall()) {
      if (!context.mounted) return;
      await _askPermission(context, w);
      return;
    }
    if (!context.mounted) return;

    final progress = ValueNotifier<int>(0);
    var closed = false;
    late final Future<void> dialog;
    dialog = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _ProgressCard(progress: progress, w: w, version: version),
    );
    Future<void> closeProgress() async {
      if (!closed) {
        closed = true;
        if (Navigator.of(context, rootNavigator: true).canPop()) {
          Navigator.of(context, rootNavigator: true).pop();
        }
      }
      await dialog;
    }

    File file;
    try {
      file = await _download(url, version, (p) => progress.value = p);
    } catch (_) {
      await closeProgress();
      if (!context.mounted) return;
      await _say(context, w.downloadFailed);
      return;
    }
    await closeProgress();
    if (!context.mounted) return;

    final check = await _looksLikeApk(file, w);
    if (check != null) {
      try {
        await file.delete();
      } catch (_) {}
      if (!context.mounted) return;
      await _say(context, check);
      return;
    }

    // The two Google screens come before the installer, so he already knows
    // the taps he is about to make - the same guide the student app shows.
    if (!context.mounted) return;
    if (!await showPlayProtectGuide(context, ar: w.ar)) return;
    if (!context.mounted) return;

    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(w.installTitle),
        content: Text(w.installBody.replaceAll('{v}', version)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(w.later),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(w.install),
          ),
        ],
      ),
    );
    if (go != true) return;
    if (!context.mounted) return;
    try {
      final result = await OpenFilex.open(
        file.path,
        type: 'application/vnd.android.package-archive',
      );
      if (result.type != ResultType.done && context.mounted) {
        await _say(context, w.installFailed);
      }
    } catch (_) {
      if (context.mounted) await _say(context, w.installFailed);
    }
  }

  static Future<void> _askPermission(BuildContext context, ShellWords w) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(w.permTitle),
        content: Text(w.permBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(w.later),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(w.permOpen),
          ),
        ],
      ),
    );
    if (go != true) return;
    if (!await openInstallSettings()) {
      if (!context.mounted) return;
      await _say(context, w.permFailed);
    }
  }

  static Future<void> _say(BuildContext context, String message) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 13)),
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// The APK lands in the app's own temp folder, the same place the student app
  /// downloads to, so the installer's content URI is one open_filex already
  /// knows how to hand over.
  static Future<File> _download(
    String url,
    String version,
    void Function(int percent) onProgress,
  ) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set('User-Agent', 'M.Shaban-Staff');
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final total = response.contentLength > 0 ? response.contentLength : 0;
      final dir = Directory('${Directory.systemTemp.path}/updates');
      if (!await dir.exists()) await dir.create(recursive: true);
      final safe = version.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
      final file = File('${dir.path}/M.Shaban-Staff-$safe.apk');
      final sink = file.openWrite();
      var received = 0;
      var shown = 0;
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            final percent = ((received * 100) ~/ total).clamp(1, 100);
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

  /// Null when the file is a real APK; otherwise the words that explain what
  /// went wrong. A zip - which every APK is - starts with "PK".
  static Future<String?> _looksLikeApk(File file, ShellWords w) async {
    try {
      final length = await file.length();
      if (length < 1024) return w.emptyFile;
      final raf = await file.open();
      try {
        final head = await raf.read(2);
        if (head.length < 2 || head[0] != 0x50 || head[1] != 0x4B) {
          return w.notAnApk;
        }
      } finally {
        await raf.close();
      }
      return null;
    } catch (_) {
      return w.notAnApk;
    }
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.progress,
    required this.w,
    required this.version,
  });

  final ValueNotifier<int> progress;
  final ShellWords w;
  final String version;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
        child: Directionality(
          textDirection: w.ar ? TextDirection.rtl : TextDirection.ltr,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.system_update_alt_rounded,
                      size: 20, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${w.updateTitle} $version',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ValueListenableBuilder<int>(
                valueListenable: progress,
                builder: (context, value, _) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: value <= 0 ? null : value / 100,
                          minHeight: 8,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${w.downloading} $value%',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
