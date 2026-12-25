import 'dart:io';

import 'package:flutter/foundation.dart';

/// Anything an older build left behind.
///
/// Before 1.3.17 the Windows player decrypted the whole lesson into
/// `%TEMP%\mshaban_lesson_*` whenever WebView2 could not run, and the delete
/// failed while the machine's own player still held the file. Those copies are
/// lessons sitting on a disk, so every start sweeps them: a crash, a killed
/// process, a power cut or an older build leaves nothing behind for long.
Future<void> sweepLeftoverLessons() async {
  if (!Platform.isWindows) return;
  try {
    final temp = Directory.systemTemp;
    if (!await temp.exists()) return;
    await for (final entry in temp.list(followLinks: false)) {
      final name = entry.path.split(Platform.pathSeparator).last;
      if (!name.startsWith('mshaban_lesson_')) continue;
      try {
        await entry.delete(recursive: true);
        debugPrint('[player] swept leftover ${entry.path}');
      } catch (e) {
        // Held by a player that is still open: the next start gets it.
        debugPrint('[player] leftover not swept: $e');
      }
    }
  } catch (e) {
    debugPrint('[player] sweep failed: $e');
  }
}
