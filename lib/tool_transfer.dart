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
          await _share(name, mime, bytes, s: s, onMessage: onMessage);
        } catch (_) {
          onMessage(s.fileFailed);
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

  /// A download the page pointed at over the network, rather than a blob it
  /// built itself.
  static Future<void> downloadUrl(
    String url, {
    String? suggested,
    String? mime,
    required S s,
    required void Function(String message) onMessage,
  }) async {
    onMessage(s.fileSaving);
    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('HTTP ${response.statusCode}', uri: Uri.parse(url));
      }
      final bytes = await consolidateHttpClientResponseBytes(response);
      final name = (suggested != null && suggested.trim().isNotEmpty)
          ? suggested.trim()
          : _nameFromUrl(url, mime);
      await _share(name, mime ?? '', bytes, s: s, onMessage: onMessage);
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
  static Future<void> _share(
    String name,
    String mime,
    Uint8List bytes, {
    required S s,
    required void Function(String message) onMessage,
  }) async {
    if (Platform.isWindows) {
      final saved = await _saveToDownloads(name, bytes);
      if (saved != null) {
        onMessage('${s.fileSaved}\n${saved.path}');
        return;
      }
    }
    final file = await _writeFile(name, bytes);
    await SharePlus.instance.share(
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
    onMessage(s.fileSaved);
  }

  /// Windows: put the file where he expects to find it, and never overwrite a
  /// file that is already there.
  static Future<File?> _saveToDownloads(String name, Uint8List bytes) async {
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
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } catch (_) {
      return null;
    }
  }

  static Future<File> _writeFile(String name, Uint8List bytes) async {
    final dir = Directory('${Directory.systemTemp.path}/mshaban-tools');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File('${dir.path}/${_safeName(name)}');
    await file.writeAsBytes(bytes, flush: true);
    return file;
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
