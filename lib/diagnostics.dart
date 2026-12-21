import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'tool_server.dart';
import 'update_check.dart' show kAppVersion;

/// Frame times, kept so the opening can be judged by numbers instead of by
/// opinion. One entry per frame, in milliseconds.
class FrameStats {
  final List<double> _ms = <double>[];

  /// The opening is three seconds; a couple of hundred frames is plenty and
  /// keeps the list from growing for the rest of the session.
  static const int limit = 240;

  void add(FrameTiming timing) {
    if (_ms.length >= limit) return;
    _ms.add(timing.totalSpan.inMicroseconds / 1000.0);
  }

  int get count => _ms.length;

  double get average {
    if (_ms.isEmpty) return 0;
    var sum = 0.0;
    for (final v in _ms) {
      sum += v;
    }
    return sum / _ms.length;
  }

  double get worst {
    if (_ms.isEmpty) return 0;
    var m = 0.0;
    for (final v in _ms) {
      if (v > m) m = v;
    }
    return m;
  }

  String get firstTen =>
      _ms.take(10).map((v) => v.toStringAsFixed(1)).join(', ');

  String get summary =>
      'frames=$count average=${average.toStringAsFixed(1)}ms '
      'worst=${worst.toStringAsFixed(1)}ms';
}

/// The facts we need from his machine, written to one file he can send.
///
/// Two things made us ship the same two fixes twice without them landing: the
/// window does not come up maximised on his PC, and the opening is not smooth
/// there. Neither can be judged from here, so the build records what actually
/// happened - the window's bounds either side of the maximise call, the saved
/// state it started from, the graphics adapter Windows gave it, and how long
/// each frame of the opening took - and writes it where he can find it.
class Diagnostics {
  Diagnostics._();

  /// The frames of the opening, from the first paint.
  static final FrameStats opening = FrameStats();

  /// Every frame measured this session, for context.
  static final FrameStats session = FrameStats();

  static bool _hooked = false;
  static bool _startupWritten = false;

  /// What the Windows runner wrote beside the window state. Empty on Android
  /// or when the runner could not write it.
  static Map<String, String> window = <String, String>{};

  /// What the tool webview reported about its own setup: the folder WebView2
  /// keeps its data in, and the error if it could not be created. The tools
  /// are HTML, so this is the difference between a page that will not open and
  /// a page that cannot be shown.
  static String webViewFolder = '';
  static String webViewError = '';

  static void hook() {
    if (_hooked) return;
    _hooked = true;
    SchedulerBinding.instance.addTimingsCallback((List<FrameTiming> timings) {
      for (final t in timings) {
        opening.add(t);
        session.add(t);
      }
    });
  }

  /// Leaves the mark the Windows runner waits for: this app painted a frame.
  /// Absent after twelve seconds, the runner knows the window is empty and
  /// offers the support path itself.
  static void markPainted() {
    try {
      final dir = directory();
      if (dir == null) return;
      if (!dir.existsSync()) dir.createSync(recursive: true);
      File('${dir.path}\\painted.txt')
          .writeAsStringSync(DateTime.now().toIso8601String(), flush: true);
    } catch (_) {}
  }

  /// Captures the app's own surface a few seconds after it opens and writes it
  /// beside the diagnostics as `first-frame.png`.
  ///
  /// Windows only, once per run, and silent on any failure. It exists because
  /// a black window has two very different causes - the app painting black, or
  /// the app painting correctly onto a surface Windows never shows - and this
  /// file settles which one it is on the machine where it happens.
  static Future<void> captureWindowLater(GlobalKey key) async {
    if (Platform.isWindows == false) return;
    await Future<void>.delayed(const Duration(seconds: 4));
    try {
      final ctx = key.currentContext;
      if (ctx == null) return;
      final boundary = ctx.findRenderObject();
      if (boundary is! RenderRepaintBoundary) return;
      final image = await boundary.toImage(pixelRatio: 1.0);
      final data = await image.toByteData(format: ImageByteFormat.png);
      image.dispose();
      if (data == null) return;
      final dir = directory();
      if (dir == null) return;
      if (!dir.existsSync()) dir.createSync(recursive: true);
      File('${dir.path}\\first-frame.png')
          .writeAsBytesSync(data.buffer.asUint8List(), flush: true);
    } catch (_) {
      // A picture that cannot be taken is not worth a failure.
    }
  }

  /// Writes one line about a failure to `crash.txt` beside the diagnostics.
  ///
  /// Called from the framework's own error handler, so it must never throw and
  /// never wait: a release build has no console, and without this a startup
  /// failure leaves nothing behind but a window with nothing in it.
  static void noteError(String message, StackTrace? stack) {
    try {
      final dir = directory();
      if (dir == null) return;
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final file = File('${dir.path}\\crash.txt');
      final stamp = DateTime.now().toIso8601String();
      final first = message.split('\n').take(6).join(' | ');
      final trace = (stack ?? StackTrace.empty)
          .toString()
          .split('\n')
          .take(12)
          .join(' | ');
      file.writeAsStringSync(
        '$stamp  $first\n$trace\n\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // A diagnostics file is never worth failing over.
    }
  }

  static Directory? directory() {
    if (Platform.isWindows) {
      final base = Platform.environment['LOCALAPPDATA'];
      if (base == null || base.isEmpty) return null;
      return Directory('$base\\M.Shaban');
    }
    return null;
  }

  /// What happened when the runner's window facts were looked for. It goes into
  /// the diagnostics, so a missing file can never again read as "the window did
  /// not come up maximised".
  static String windowFactsNote = 'not looked for';
  static String windowFactsPath = '';

  /// Reads what the runner wrote before Flutter started.
  static Future<void> loadWindowFacts() async {
    window = <String, String>{};
    windowFactsNote = 'not windows';
    windowFactsPath = '';
    final dir = directory();
    if (dir == null) return;
    final path = '${dir.path}\\window-diag.txt';
    windowFactsPath = path;
    try {
      final file = File(path);
      if (!await file.exists()) {
        windowFactsNote = 'file missing';
        return;
      }
      final text = _decodeWindowFacts(await file.readAsBytes());
      if (text == null) {
        windowFactsNote = 'unreadable: not text in any known encoding';
        return;
      }
      var lines = 0;
      for (final line in text.split('\n')) {
        final i = line.indexOf('=');
        if (i <= 0) continue;
        window[line.substring(0, i).trim()] = line.substring(i + 1).trim();
        lines++;
      }
      windowFactsNote =
          lines == 0 ? 'read, but no key=value lines' : 'read $lines lines';
    } catch (e) {
      windowFactsNote = 'unreadable: $e';
    }
  }

  /// The runner writes plain ASCII. A file written by another build could be
  /// UTF-16, so both are accepted instead of a readable file being ignored.
  static String? _decodeWindowFacts(List<int> bytes) {
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return _utf16le(bytes.sublist(2));
    }
    if (bytes.length >= 8) {
      var zeros = 0;
      var pairs = 0;
      for (var i = 1; i < bytes.length; i += 2) {
        pairs++;
        if (bytes[i] == 0) zeros++;
      }
      if (pairs > 0 && zeros >= (pairs * 8) ~/ 10) return _utf16le(bytes);
    }
    try {
      return utf8.decode(bytes);
    } catch (_) {
      return null;
    }
  }

  static String _utf16le(List<int> bytes) {
    final units = <int>[];
    for (var i = 0; i + 1 < bytes.length; i += 2) {
      units.add(bytes[i] | (bytes[i + 1] << 8));
    }
    return String.fromCharCodes(units);
  }

  static bool get cameUpMaximised => window['zoomed'] == '1';

  static bool get hadSavedState => window['window_txt_existed'] == '1';

  static String get renderer {
    final adapter = window['adapter'];
    if (adapter == null || adapter.isEmpty) return 'unknown';
    return adapter;
  }

  static Map<String, String>? _tools;

  /// Asks the app's own server for each tool's page, exactly the way the
  /// webview asks for it. This is the question that matters when a tool will
  /// not open: if the server answers 200 here, the page is in the build and
  /// the trouble is the webview, not the files.
  static Future<void> _checkTools() async {
    if (_tools != null) return;
    final result = <String, String>{};
    try {
      await ToolServer.ensure();
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 4);
      for (final id in const [
        'esp-pwa',
        'hap-loads',
        'cooling-loads',
        'sprinkler',
        'ai',
      ]) {
        try {
          final request = await client.getUrl(ToolServer.startUri(id));
          final response =
              await request.close().timeout(const Duration(seconds: 8));
          var bytes = 0;
          await for (final chunk in response) {
            bytes += chunk.length;
          }
          result[id] = '${response.statusCode} $bytes bytes';
        } catch (e) {
          result[id] = 'failed: $e';
        }
      }
      client.close(force: true);
    } catch (e) {
      result['server'] = 'failed: $e';
    }
    _tools = result;
  }

  /// Writes the file and returns its path, or null when there is nothing to
  /// write on this platform.
  static Future<String?> write({required String reason}) async {
    final dir = directory();
    if (dir == null) return null;
    try {
      if (!await dir.exists()) await dir.create(recursive: true);
      await _checkTools();
      final file = File('${dir.path}\\diag.txt');
      final windowLine = window.isEmpty
          ? 'unknown'
          : (cameUpMaximised ? 'yes' : 'no');
      final savedLine = window.isEmpty
          ? 'unknown'
          : (hadSavedState ? 'yes' : 'no');
      final lines = <String>[
        'M. Shaban - diagnostics',
        'written: ${DateTime.now().toIso8601String()}',
        'reason: $reason',
        'app version: ${kAppVersion.isEmpty ? 'unknown' : kAppVersion}',
        'platform: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
        'processors: ${Platform.numberOfProcessors}',
        '',
        'window facts file: ${windowFactsPath.isEmpty ? 'not looked for' : windowFactsPath}',
        'window facts: $windowFactsNote',
        'window came up maximised: $windowLine',
        'saved window.txt existed: $savedLine',
        'saved window state: ${window['saved'] ?? 'none'}',
        'bounds before maximise: ${window['bounds_before'] ?? 'unknown'}',
        'bounds after maximise: ${window['bounds_after'] ?? 'unknown'}',
        'show_cmd: ${window['show_cmd'] ?? 'unknown'}',
        'screen: ${window['screen'] ?? 'unknown'}',
        'graphics adapter: $renderer',
        'webview2 runtime: ${window['webview2'] ?? 'unknown'}',
        'webview data folder: ${webViewFolder.isEmpty ? 'not set' : webViewFolder}',
        if (webViewError.isNotEmpty) 'webview error: $webViewError',
        'tools served by the app itself:',
        ..._tools!.entries.map((e) => '  ${e.key}: ${e.value}'),
        '',
        'opening ${opening.summary}',
        'opening first ten frames (ms): ${opening.firstTen}',
        'session ${session.summary}',
      ];
      await file.writeAsString(lines.join('\n'));
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// Called once, a few seconds in, so the opening has finished and its frames
  /// are counted.
  static void scheduleStartupWrite() {
    if (_startupWritten) return;
    _startupWritten = true;
    Timer(const Duration(seconds: 6), () {
      write(reason: 'startup');
    });
  }
}
