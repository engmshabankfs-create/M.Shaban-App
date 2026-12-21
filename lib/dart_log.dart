import 'dart:io';

/// One line at a time, written by Dart itself, so the last line in the file is
/// the step the app was in when it stopped.
///
/// Nothing here is buffered by Dart and nothing waits for the process to end:
/// each line is appended and flushed on the spot, which is the only reason a
/// crash still leaves a readable file behind. Windows only - that is the
/// machine this is for - and silent on any failure, because a log must never be
/// the reason the app fails to start.
class DartLog {
  static bool _started = false;
  static String? _path;

  static String? _file() {
    if (!Platform.isWindows) return null;
    if (_path != null) return _path;
    final base = Platform.environment['LOCALAPPDATA'];
    if (base == null || base.isEmpty) return null;
    final dir = Directory('$base\\M.Shaban');
    try {
      if (!dir.existsSync()) dir.createSync(recursive: true);
    } catch (_) {
      return null;
    }
    _path = '$base\\M.Shaban\\dart.log';
    return _path;
  }

  /// Writes one line, overwriting the file on the first line of the run.
  static void line(String text) {
    final path = _file();
    if (path == null) return;
    final stamp = DateTime.now().toIso8601String().substring(11, 23);
    try {
      File(path).writeAsStringSync(
        '$stamp  $text\n',
        mode: _started ? FileMode.append : FileMode.write,
        flush: true,
      );
      _started = true;
    } catch (_) {
      // A log line is never worth failing over.
    }
  }
}
