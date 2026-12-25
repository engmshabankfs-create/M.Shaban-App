import 'dart:io';

import 'package:flutter/foundation.dart';

/// Where WebView2 keeps its data, and therefore where Chromium writes the
/// media it plays. The player wipes these when it closes and every start
/// sweeps them, so a crash, a power cut or a killed process leaves no lesson
/// behind.
List<String> webView2Folders() {
  final sep = Platform.pathSeparator;
  final local = Platform.environment['LOCALAPPDATA'];
  return <String>[
    if (local != null && local.trim().isNotEmpty)
      '$local${sep}M.Shaban${sep}WebView2',
    '${Directory.systemTemp.path}${sep}M.Shaban-WebView2',
  ];
}

/// Anything an older build, or a session that ended badly, left behind.
///
/// Before 1.3.17 the Windows player decrypted the whole lesson into
/// `%TEMP%\mshaban_lesson_*` whenever WebView2 could not run, and the delete
/// failed while the machine's own player still held the file. Those copies are
/// lessons sitting on a disk. The WebView2 folders are the other place a byte
/// of the lesson can end up: they hold Chromium's cache.
Future<void> sweepLeftoverLessons() async {
  if (!Platform.isWindows) return;
  final dirs = <String>[
    ...webView2Folders(),
  ];
  try {
    final temp = Directory.systemTemp;
    if (await temp.exists()) {
      await for (final entry in temp.list(followLinks: false)) {
        final name = entry.path.split(Platform.pathSeparator).last;
        if (name.startsWith('mshaban_lesson_')) dirs.add(entry.path);
      }
    }
  } catch (e) {
    debugPrint('[player] sweep listing failed: $e');
  }
  for (final path in dirs) {
    try {
      final dir = Directory(path);
      if (!await dir.exists()) continue;
      await dir.delete(recursive: true);
      debugPrint('[player] swept $path');
    } catch (e) {
      // Held by a process that is still open: the next start gets it.
      debugPrint('[player] not swept: $path ($e)');
    }
  }
}
