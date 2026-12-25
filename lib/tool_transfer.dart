import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:share_plus/share_plus.dart';

import 'strings.dart';

/// Makes the tools' own print and download actions work inside the app.
///
/// A WebView cannot save a `blob:` or `data:` file by itself, and Android
/// ignores `window.print()`. Both actions used to end with nothing happening:
/// the page built the file, the app dropped it. A small script is injected
/// before any tool page loads and turns those two actions into calls to the
/// native side:
///
///  * `window.print()`                  -> [printPage] -> Android's print dialog
///  * `<a download>` with a blob/data   -> [receiveFile] -> a real file, then
///                                         the Android share sheet (save,
///                                         send, or print)
///  * a plain http(s) download link     -> [downloadUrl] -> the same share sheet
///
/// The tool pages are never modified, so every bundled tool - and any tool
/// added later - behaves the same way.
/// Thrown while streaming a download that grew past [ToolTransfer.maxDownloadBytes].
class _TooBig implements Exception {
  const _TooBig();
}

class ToolTransfer {
  ToolTransfer._();

  static const String _printHandler = 'msPrint';
  static const String _fileHandler = 'msFile';

  /// Injected into every page before its own code runs.
  static const String _shim = r'''
(function () {
  if (window.__msTransfer) return;
  window.__msTransfer = true;

  function bridge() {
    return (window.flutter_inappwebview && window.flutter_inappwebview.callHandler)
      ? window.flutter_inappwebview : null;
  }

  function send(name, mime, b64) {
    var b = bridge();
    if (!b || !b64) return false;
    try {
      b.callHandler('msFile', name || 'file', mime || '', b64);
      return true;
    } catch (e) {
      return false;
    }
  }

  function fromBlob(url, name, mime) {
    try {
      fetch(url).then(function (r) { return r.blob(); }).then(function (blob) {
        var reader = new FileReader();
        reader.onload = function () {
          var s = String(reader.result || '');
          var i = s.indexOf(',');
          if (i > 0) {
            send(name, mime || blob.type || 'application/octet-stream', s.slice(i + 1));
          }
        };
        reader.readAsDataURL(blob);
      })['catch'](function () {});
    } catch (e) {}
  }

  function fromData(url, name, mime) {
    var i = url.indexOf(',');
    if (i < 0) return;
    var head = url.slice(0, i);
    var body = url.slice(i + 1);
    var m = /^data:([^;,]+)/i.exec(head);
    var type = mime || (m ? m[1] : 'application/octet-stream');
    var b64 = body;
    if (!/;base64/i.test(head)) {
      try { b64 = btoa(unescape(encodeURIComponent(decodeURIComponent(body)))); } catch (e) { return; }
    }
    send(name, type, b64);
  }

  function take(url, name, mime) {
    if (!url) return false;
    if (url.indexOf('blob:') === 0) { fromBlob(url, name, mime); return true; }
    if (url.indexOf('data:') === 0) { fromData(url, name, mime); return true; }
    return false;
  }

  // The app has the last word on paper. A tool sets its own @page while it
  // prepares the print, and a rule that arrives later wins: this one is
  // appended at the moment of printing, so the page is A4 portrait with the
  // wide boards shrunk to fit instead of running off the sheet.
  // Printing is the site's, exactly. The site prints correctly, so the app
  // adds nothing to the paper: no page size, no column widths, no scaling.
  // The only app-side rules are the ones in tool_webview's injected CSS, and
  // those hide what the app itself put on the page, never the tool's report.
  // A page that prepares a print layout (the ESP report sets data-pm, its own
  // @page rule and a zoom to fit the sheet) undoes that the moment
  // window.print() returns. In a browser that return waits for the dialog to
  // close. In the app it comes back at once, so the page undid the report
  // before the paper was ever taken: what printed was the screen - the tool's
  // bar on top and the wide board's columns running into each other. The
  // prepared state is therefore put back the instant the page undoes it, and
  // the page is told when the job is done so it can undo for real.
  function printState() {
    var pm = document.body ? document.body.getAttribute('data-pm') : null;
    var pageRule = null;
    var styles = document.querySelectorAll('style');
    for (var i = 0; i < styles.length; i++) {
      var t = styles[i].textContent || '';
      if (t.indexOf('@page') >= 0) pageRule = t;
    }
    var root = document.querySelector('.esp-root');
    var zoom = root ? root.style.zoom : '';
    if (!pm && !pageRule) return null;
    return {
      pm: pm,
      pageRule: pageRule,
      zoom: zoom,
      hold: function () {
        if (pm && document.body.getAttribute('data-pm') !== pm) {
          if (window.__pmPrep) {
            try { window.__pmPrep(pm, {}); } catch (e) {}
          }
          if (document.body.getAttribute('data-pm') !== pm) {
            document.body.setAttribute('data-pm', pm);
          }
        }
        if (pageRule) {
          var found = false;
          var ss = document.querySelectorAll('style');
          for (var j = 0; j < ss.length; j++) {
            if ((ss[j].textContent || '').indexOf('@page') >= 0) found = true;
          }
          if (!found) {
            var st = document.createElement('style');
            st.setAttribute('data-ms-page', '1');
            st.textContent = pageRule;
            document.head.appendChild(st);
          }
        }
        var r = document.querySelector('.esp-root');
        if (r && zoom && r.style.zoom !== zoom) r.style.zoom = zoom;
      },
      release: function () {
        if (window.__pmUndo) {
          try { window.__pmUndo(); return; } catch (e) {}
        }
        try { document.body.removeAttribute('data-pm'); } catch (e) {}
        var mine = document.querySelectorAll('style[data-ms-page]');
        for (var k = 0; k < mine.length; k++) {
          if (mine[k].parentNode) mine[k].parentNode.removeChild(mine[k]);
        }
        var r = document.querySelector('.esp-root');
        if (r) r.style.zoom = '';
      },
    };
  }

  var nativePrint = window.print;
  window.print = function () {
    var b = bridge();
    if (!b) {
      try { nativePrint.call(window); } catch (e) {}
      return;
    }
    var state = null;
    try { state = printState(); } catch (e) {}
    var job = null;
    try { job = b.callHandler('msPrint'); } catch (e) {}
    if (state) {
      // The page's own undo runs as this function returns; these run after it,
      // in order, so the report the app renders is the prepared one.
      try { Promise.resolve().then(state.hold).then(state.hold); } catch (e) { state.hold(); }
    }
    var finish = function () {
      if (state) { try { state.release(); } catch (e) {} }
    };
    if (job && job.then) { job.then(finish, finish); } else { finish(); }
  };

  document.addEventListener('click', function (e) {
    var a = null;
    try { a = (e.target && e.target.closest) ? e.target.closest('a[download]') : null; } catch (err) {}
    if (!a) return;
    var href = a.getAttribute('href') || a.href || '';
    if (take(href, a.getAttribute('download'), a.getAttribute('type') || '')) {
      e.preventDefault();
    }
  }, true);

  var anchorDispatch = HTMLAnchorElement.prototype.dispatchEvent;
  HTMLAnchorElement.prototype.dispatchEvent = function (ev) {
    try {
      if (ev && ev.type === 'click' && this.hasAttribute('download')) {
        var dHref = this.getAttribute('href') || this.href || '';
        if (take(dHref, this.getAttribute('download'), this.getAttribute('type') || '')) {
          if (ev.preventDefault) ev.preventDefault();
          return true;
        }
      }
    } catch (e) {}
    return anchorDispatch.apply(this, arguments);
  };

  var anchorClick = HTMLAnchorElement.prototype.click;
  HTMLAnchorElement.prototype.click = function () {
    var href = this.getAttribute('href') || this.href || '';
    if (this.hasAttribute('download') &&
        take(href, this.getAttribute('download'), this.getAttribute('type') || '')) {
      return;
    }
    return anchorClick.apply(this, arguments);
  };

  var nativeOpen = window.open;
  window.open = function (url) {
    var u = url ? String(url) : '';
    if (u.indexOf('blob:') === 0 || u.indexOf('data:') === 0) {
      take(u, 'file', '');
      return null;
    }
    return nativeOpen.apply(window, arguments);
  };
})();
''';

  /// The script to hand to `initialUserScripts`.
  static UserScript get userScript => UserScript(
        source: _shim,
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: true,
      );

  /// Connects the page's print and download calls to the phone.
  static void attach(
    InAppWebViewController controller, {
    required S s,
    required void Function(String message) onMessage,
  }) {
    controller.addJavaScriptHandler(
      handlerName: _printHandler,
      callback: (args) async {
        await printPage(controller, s: s, onMessage: onMessage);
        return null;
      },
    );
    controller.addJavaScriptHandler(
      handlerName: _fileHandler,
      callback: (args) async {
        final name = args.isNotEmpty ? '${args[0]}' : 'file';
        final mime = args.length > 1 ? '${args[1]}' : '';
        final data = args.length > 2 ? '${args[2]}' : '';
        if (data.isEmpty) {
          onMessage(s.fileFailed);
          return null;
        }
        onMessage(s.fileSaving);
        try {
          final bytes = base64Decode(data);
          if (bytes.length > maxDownloadBytes) {
            onMessage(s.fileTooBig);
            return null;
          }
          await _shareBytes(name, mime, bytes, s: s, onMessage: onMessage);
        } on FormatException {
          onMessage(s.fileFailed);
        } catch (_) {
          onMessage(s.fileDiskFailed);
        }
        return null;
      },
    );
  }

  /// Android's own print dialog: print on paper, or save as PDF.
  static Future<void> printPage(
    InAppWebViewController controller, {
    required S s,
    required void Function(String message) onMessage,
  }) async {
    try {
      await controller.printCurrentPage();
    } catch (_) {
      onMessage(s.printFailed);
    }
  }

  /// The largest download this app will take. A tool file is a few megabytes;
  /// anything past this is not one, and a phone should say so instead of
  /// filling its memory and falling over.
  static int maxDownloadBytes = 200 * 1024 * 1024;

  /// A download the page pointed at over the network, rather than a blob it
  /// built itself.
  ///
  /// The body goes to the disk as it arrives, in chunks: a 40 MB drawing is
  /// never held in memory, and the cap stops a file that is not one of ours
  /// before it can hurt. Every failure has its own sentence - a dropped
  /// connection, a server that refused, a disk that could not take the file -
  /// because "could not save" told him nothing he could act on.
  static Future<void> downloadUrl(
    String url, {
    String? suggested,
    String? mime,
    required S s,
    required void Function(String message) onMessage,
  }) async {
    onMessage(s.fileSaving);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    File? file;
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        onMessage(s.fileServerFailed(response.statusCode));
        return;
      }
      if (response.contentLength > maxDownloadBytes) {
        onMessage(s.fileTooBig);
        return;
      }
      final name = (suggested != null && suggested.trim().isNotEmpty)
          ? suggested.trim()
          : _nameFromUrl(url, mime);
      file = await _newFile(name);
      final sink = file.openWrite();
      var written = 0;
      try {
        await for (final chunk in response) {
          written += chunk.length;
          if (written > maxDownloadBytes) throw const _TooBig();
          sink.add(chunk);
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
      await _shareFile(file, name, mime ?? '', s: s, onMessage: onMessage);
    } on _TooBig {
      if (file != null) {
        try {
          await file.delete();
        } catch (_) {}
      }
      onMessage(s.fileTooBig);
    } on SocketException {
      onMessage(s.fileNetworkFailed);
    } on HttpException {
      onMessage(s.fileNetworkFailed);
    } on FileSystemException {
      onMessage(s.fileDiskFailed);
    } catch (_) {
      onMessage(s.fileFailed);
    } finally {
      client.close(force: true);
    }
  }

  /// Writes the bytes to a real file and opens the Android share sheet, where
  /// he picks where it goes - Downloads, Drive, or an app that prints it.
  ///
  /// Windows has no share sheet that saves a file, so there the file goes
  /// straight into his Downloads folder and the path is shown instead.
  static Future<void> _shareBytes(
    String name,
    String mime,
    Uint8List bytes, {
    required S s,
    required void Function(String message) onMessage,
  }) async {
    final File file;
    try {
      file = await _writeFile(name, bytes);
    } catch (_) {
      onMessage(s.fileDiskFailed);
      return;
    }
    await _shareFile(file, name, mime, s: s, onMessage: onMessage);
  }

  /// The one place a written file is offered to the system, whether it arrived
  /// from a blob or over the network.
  ///
  /// Windows has no share sheet that saves a file, so there it goes straight
  /// into his Downloads folder and the path is shown. When Downloads refuses,
  /// the file is kept in the temporary folder and the message says exactly
  /// that - it never claims a folder the file is not in.
  static Future<void> _shareFile(
    File file,
    String name,
    String mime, {
    required S s,
    required void Function(String message) onMessage,
  }) async {
    if (Platform.isWindows) {
      final saved = await _saveToDownloads(name, file);
      if (saved != null) {
        onMessage('${s.fileSaved}\n${saved.path}');
        return;
      }
      onMessage('${s.fileNotInDownloads}\n${file.path}');
      return;
    }
    final ShareResult result;
    try {
      result = await _shareWithSystem(file, name, mime);
    } catch (_) {
      onMessage(s.fileNoApp);
      return;
    }
    onMessage(shareMessage(result.status, s));
  }

  /// What the sheet reported, as the one sentence he reads. Only a share the
  /// system calls a success may say the file was saved: a sheet that was
  /// dismissed, or one no app could take, says so instead.
  static String shareMessage(ShareResultStatus status, S s) => switch (status) {
        ShareResultStatus.success => s.fileSaved,
        ShareResultStatus.dismissed => s.fileNotSaved,
        // "unavailable" is the platform saying it could not read the outcome,
        // not that nothing could take the file: it gets its own sentence
        // rather than a claim in either direction.
        ShareResultStatus.unavailable => s.fileShareUnknown,
      };

  /// Stands in for the system sheet in a test.
  @visibleForTesting
  static Future<ShareResult> Function(File file, String name, String mime)?
      shareOverride;

  /// The call itself, kept apart so a test can stand in for the sheet.
  static Future<ShareResult> _shareWithSystem(
      File file, String name, String mime) {
    final override = shareOverride;
    if (override != null) return override(file, name, mime);
    return SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(
            file.path,
            mimeType: mime.isEmpty ? null : mime,
            name: _safeName(name),
          ),
        ],
        subject: _safeName(name),
      ),
    );
  }

  /// Windows: put the file where he expects to find it, and never overwrite a
  /// file that is already there.
  static Future<File?> _saveToDownloads(String name, File source) async {
    try {
      final home =
          Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
      if (home == null || home.isEmpty) return null;
      final dir = Directory('$home/Downloads');
      if (!await dir.exists()) await dir.create(recursive: true);
      final clean = _safeName(name);
      final dot = clean.lastIndexOf('.');
      final stem = dot > 0 ? clean.substring(0, dot) : clean;
      final ext = dot > 0 ? clean.substring(dot) : '';
      var file = File('${dir.path}/$clean');
      var n = 1;
      while (await file.exists()) {
        file = File('${dir.path}/$stem ($n)$ext');
        n++;
      }
      await source.copy(file.path);
      return file;
    } catch (_) {
      return null;
    }
  }

  static Future<File> _writeFile(String name, Uint8List bytes) async {
    final file = await _newFile(name);
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// A path in the temporary folder that nothing else is using: a second
  /// download of the same name never overwrites a file an app may still be
  /// reading from the first one.
  static Future<File> _newFile(String name) async {
    final dir = Directory('${Directory.systemTemp.path}/mshaban-tools');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final clean = _safeName(name);
    final dot = clean.lastIndexOf('.');
    final stem = dot > 0 ? clean.substring(0, dot) : clean;
    final ext = dot > 0 ? clean.substring(dot) : '';
    var file = File('${dir.path}/$clean');
    var n = 1;
    while (await file.exists()) {
      file = File('${dir.path}/$stem ($n)$ext');
      n++;
    }
    return file;
  }

  /// Deletes what earlier downloads left behind. Only files older than an hour
  /// go: a file handed to another app a moment ago may still be open, and a
  /// share sheet can sit on screen for a while.
  static Future<void> sweepToolTemp({
    Duration olderThan = const Duration(hours: 1),
  }) async {
    try {
      final dir = Directory('${Directory.systemTemp.path}/mshaban-tools');
      if (!await dir.exists()) return;
      final now = DateTime.now();
      await for (final entry in dir.list()) {
        try {
          final stat = await entry.stat();
          if (now.difference(stat.modified) > olderThan) {
            await entry.delete(recursive: true);
          }
        } catch (_) {}
      }
    } catch (_) {}
  }

  static String _safeName(String name) {
    var clean = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_').trim();
    if (clean.isEmpty || clean == '.' || clean == '..') clean = 'file';
    return clean;
  }

  static String _nameFromUrl(String url, String? mime) {
    try {
      final last = Uri.parse(url).pathSegments.last;
      if (last.isNotEmpty && last.contains('.')) return last;
    } catch (_) {}
    final ext = (mime != null && mime.contains('pdf')) ? 'pdf' : 'bin';
    return 'file.$ext';
  }
}
