import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'diagnostics.dart';
import 'main.dart' show AppScope;
import 'strings.dart';
import 'theme.dart';
import 'theme_bridge.dart';
import 'tool_server.dart';
import 'tools_data.dart';
import 'tool_transfer.dart';

/// Shows one of his web tools inside the app, offline.
///
/// The files live in `assets/tools/<id>/` (downloaded from his site at build
/// time) and are served through a request interceptor under
/// `https://<id>.appassets.androidplatform.net/...` - the same idea as
/// Android's own WebViewAssetLoader. The page therefore gets a real https
/// origin: its localStorage keeps his saved settings between visits, no
/// cleartext exception is needed, and nothing ever leaves the phone.
///
/// Each tool gets its own sub-domain, so one tool's saved settings can never
/// overwrite another tool's.
class ToolWebViewPage extends StatefulWidget {
  const ToolWebViewPage({
    super.key,
    required this.title,
    required this.toolId,
  });

  final String title;

  /// Folder name under assets/tools/.
  final String toolId;

  /// Where the page is loaded from.
  static Uri startUri(String toolId) =>
      Uri.parse('https://$toolId.appassets.androidplatform.net/index.html');

  /// Maps a request to the bundled file that answers it, or null when the
  /// request is not for this tool's own origin (so it goes to the network as
  /// usual, e.g. a link he taps).
  static String? assetPathFor(String toolId, Uri uri) {
    final own = '$toolId.appassets.androidplatform.net';
    if (uri.host != own && uri.host != 'appassets.androidplatform.net') {
      return null;
    }
    var path = uri.path;
    if (path.isEmpty || path == '/') path = '/index.html';
    return 'assets/tools/$toolId$path';
  }

  @override
  State<ToolWebViewPage> createState() => _ToolWebViewPageState();
}

class _ToolWebViewPageState extends State<ToolWebViewPage> {
  InAppWebViewController? _controller;
  bool _loading = true;
  String? _error;

  /// On desktop the page is served from a loopback port, which has to be up
  /// before the webview asks for it.
  bool _serverReady = false;
  Timer? _stuck;

  /// WebView2 keeps its data in a folder. Left to itself it picks one beside
  /// the exe, and an installed app lives in Program Files, where it cannot
  /// write: the environment then never finishes, no controller is ever
  /// created, and the page sits there until the twenty-second timeout. This
  /// folder is his own, under LOCALAPPDATA, so the same install works.
  WebViewEnvironment? _environment;
  String _dataFolder = '';

  static bool get _onWindows => Platform.isWindows;

  @override
  void initState() {
    super.initState();
    if (_onWindows) {
      ToolServer.ensure().then((_) async {
        // Ask the server for the page before the webview does, so a failure
        // says what actually went wrong instead of a spinner.
        String? problem;
        try {
          final client = HttpClient()
            ..connectionTimeout = const Duration(seconds: 5);
          final request =
              await client.getUrl(ToolServer.startUri(widget.toolId));
          final response = await request.close();
          if (response.statusCode != 200) {
            final detail = await response.transform(utf8.decoder).join();
            problem = 'HTTP ${response.statusCode}'
                '${detail.trim().isEmpty ? '' : ' — ${detail.trim()} '}';
          } else {
            await response.drain<void>();
          }
          client.close(force: true);
        } catch (e) {
          problem = '$e';
        }
        if (_onWindows && problem == null) {
          try {
            final base = Platform.environment['LOCALAPPDATA'] ??
                Directory.systemTemp.path;
            final dir = Directory('$base\\M.Shaban\\webview');
            if (!await dir.exists()) await dir.create(recursive: true);
            _dataFolder = dir.path;
            Diagnostics.webViewFolder = _dataFolder;
            _environment = await WebViewEnvironment.create(
              settings: WebViewEnvironmentSettings(userDataFolder: _dataFolder),
            );
          } catch (e) {
            Diagnostics.webViewError = '$e';
            problem = 'WebView2: $e';
          }
        }
        if (!mounted) return;
        setState(() {
          _serverReady = true;
          if (problem != null) {
            _loading = false;
            _error = 'الصفحة مش جاية من السيرفر المحلي ($problem)\n'
                '${ToolServer.startUri(widget.toolId)}';
          }
        });
      }).catchError((e) {
        if (mounted) {
          setState(() {
            _serverReady = true;
            _loading = false;
            _error = 'مش قادر أشغّل السيرفر المحلي: $e';
          });
        }
      });
    } else {
      _serverReady = true;
    }
    // A page that never reports back must not leave him with a spinner for
    // ever: after this it says what happened and offers another try.
    _stuck = Timer(const Duration(seconds: 20), () {
      if (!mounted || !_loading) return;
      // A webview that exists is showing something: drop the spinner rather
      // than covering a page that is actually there.
      if (_controller != null) {
        setState(() => _loading = false);
        return;
      }
      setState(() {
        _loading = false;
        _error = _onWindows
            ? 'الصفحة مش بتفتح خلال 20 ثانية\n'
                '${ToolServer.startUri(widget.toolId)}\n'
                'لو WebView2 مش متسطّب، التطبيق مش هيعرض الصفحة.'
            : 'الصفحة مش بتفتح';
      });
    });
  }

  /// Tells the page whether this tool is starred, so the star it carries is
  /// filled or hollow.
  Future<void> _pushFav() async {
    final app = AppScope.of(context);
    final on = app.isFavorite(widget.toolId);
    final isCard = kCards.any((c) => c.id == widget.toolId);
    await _controller?.evaluateJavascript(
      source: 'window.__msSetFav && window.__msSetFav($on, $isCard)',
    );
  }

  /// Tells him what the app did with a file or a print job.
  void _say(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 13)),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// What the app hides inside every tool page, and why:
  ///  - the install and update banners: the app installs and updates itself;
  ///  - the force-refresh button: it reloads the page the app already carries;
  ///  - the page's own back arrow and home button: the app has its own back
  ///    control, and there is no site home to reach from inside the app;
  ///  - the brand block at the top: the logo belongs to the site, and the
  ///    app's own header already names the tool that is open.
  /// The brand block is removed with display:none, so no empty band is left
  /// where it used to sit. Print output keeps its own logo rules untouched.
  static const String _hideCss =
      '#btnInstall,#install-icon,#instWrap,#instTip,#installBtn,'
      '#msUpd,#msupd-js,#swi,#swi-js,.esp-mobfull,'

      '#refreshBtn,#btnRefresh,#homeBtn,#btnHome'
      '{display:none !important;}'
      '@media screen{'
      '.esp-logo,.brand,.profile-pic,'
      'header.page-head,#pageTitle,#title,h1[data-i18n="title"]'
      '{display:none !important;}}'
      // The install banner reserves its own height through --swh and the
      // swb-on class on <html>, so it is zeroed: no banner and no gap where
      // it used to be. The tool's own top bar stays as it is.
      'html{--swh:0px !important;}'
      'html.swb-on body{padding-bottom:0 !important;}'
      // The pages reserve 64px above the content for their own fixed top bar,
      // which is 42px tall. In the app that difference was an empty band under
      // the bar, so the content starts just below the bar instead.
      '@media screen{body{padding-top:calc(var(--ab-h,42px) + 8px) !important;}}';


  /// The same rules as a script, so they can run before the page paints.
  static final String _hideChrome = '''
    (function () {
      var id = 'mshaban-app-hide';
      function add() {
        if (document.getElementById(id)) return;
        var style = document.createElement('style');
        style.id = id;
        style.textContent = ${jsonEncode(_hideCss)};
        (document.head || document.documentElement).appendChild(style);
      }
      add();
      document.addEventListener('DOMContentLoaded', add);
      window.addEventListener('load', add);
      function msFavButton() {
        var bar = document.querySelector('#appbar .ab-end');
        if (!bar || document.getElementById('msFavBtn')) return;
        var b = document.createElement('button');
        b.type = 'button';
        b.id = 'msFavBtn';
        b.className = 'ab-item ab-round';
        b.style.cssText = 'display:flex;align-items:center;justify-content:center;';
        b.innerHTML = '<svg viewBox="0 0 24 24" width="17" height="17" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"><path d="M12 3.6l2.6 5.3 5.9.85-4.3 4.15 1.02 5.9L12 17l-5.22 2.8 1.02-5.9L3.5 9.75l5.9-.85z"/></svg>';
        b.addEventListener('click', function (e) {
          e.preventDefault();
          e.stopPropagation();
          try { window.flutter_inappwebview.callHandler('msFav'); } catch (err) {}
        });
        bar.insertBefore(b, bar.firstChild);
      }
      msFavButton();
      document.addEventListener('DOMContentLoaded', msFavButton);
      window.addEventListener('load', msFavButton);
      window.__msSetFav = function (on, isCard) {
        var b = document.getElementById('msFavBtn');
        if (!b) return;
        if (!isCard) { b.style.display = 'none'; return; }
        var svg = b.querySelector('svg');
        if (svg) svg.setAttribute('fill', on ? 'currentColor' : 'none');
        b.style.color = on ? '#FFB300' : '';
      };
      if (!window.__msBackWired) {
        window.__msBackWired = true;
        document.addEventListener('click', function (e) {
          var t = e.target && e.target.closest
            ? e.target.closest('.ios-back,#backBtn,#btnBack,a.back-btn')
            : null;
          if (!t) return;
          e.preventDefault();
          e.stopPropagation();
          try { window.flutter_inappwebview.callHandler('msBack'); } catch (err) {}
        }, true);
      }
    })();
  ''';

  /// Runs at document start, so a tool never flashes its banner or logo.
  static final UserScript hideChromeScript = UserScript(
    source: _hideChrome,
    injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
    forMainFrameOnly: true,
  );

  /// Ties the page's own light/dark switch to the app's theme, both ways.
  ///
  /// Every tool marks its theme on <html data-theme="dark"> (some also on
  /// <body>), so one observer covers them all: when the page changes it, the
  /// page tells Flutter; when Flutter changes it, __msApplyTheme presses the
  /// tool's own toggle button, so the page keeps its own state and its saved
  /// choice.
  static const String _themeJs = '''
    (function () {
      if (window.__msTheme) return;
      window.__msTheme = true;
      var BTN = '#themeBtn,#btnTheme,#themeToggle,.esp-themebtn';
      function isDark() {
        var d = document.documentElement;
        var b = document.body;
        var v = (d.getAttribute('data-theme') || (b && b.getAttribute('data-theme')) || '');
        if (v) return v.toLowerCase() === 'dark';
var cls = ((d.className || '') + ' ' + ((b && b.className) || '')).toLowerCase();
        if (/dark/.test(cls)) return true;
        if (/light/.test(cls)) return false;
        var bg = getComputedStyle(b || d).backgroundColor || '';
        var m = bg.match(/rgba?\\((\\d+),\\s*(\\d+),\\s*(\\d+)/);
        if (m) return (0.299 * +m[1] + 0.587 * +m[2] + 0.114 * +m[3]) < 128;
        return false;
      }
      function report() {
        var br = window.flutter_inappwebview;
        if (br && br.callHandler) {
          try { br.callHandler('msTheme', isDark()); } catch (e) {}
        }
      }
      window.__msApplyTheme = function (dark) {
        if (isDark() === !!dark) return;
        var btn = document.querySelector(BTN);
        if (btn) {
          btn.click();
        } else {
          document.documentElement.setAttribute('data-theme', dark ? 'dark' : 'light');
        }
      };
      var mo = new MutationObserver(report);
      mo.observe(document.documentElement, {attributes: true, attributeFilter: ['data-theme', 'class']});
      document.addEventListener('DOMContentLoaded', function () {
        if (document.body) {
          mo.observe(document.body, {attributes: true, attributeFilter: ['data-theme', 'class']});
        }
        report();
      });
window.addEventListener('load', report);
      // Tools flip their theme in more than one way, so the app is told on a
      // short beat as well as on every mutation.
      setInterval(report, 700);
    })();
  ''';

  static final UserScript themeScript = UserScript(
    source: _themeJs,
    injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
    forMainFrameOnly: true,
  );

  /// Sends the app's theme down to the page.
  void _pushTheme() {
    final controller = _controller;
    if (controller == null) return;
    controller.evaluateJavascript(
      source: 'window.__msApplyTheme && window.__msApplyTheme(${appDark.value})',
    );
  }

  @override
  void dispose() {
    _stuck?.cancel();
    appDark.removeListener(_pushTheme);
    super.dispose();
  }

  Future<WebResourceResponse?> _serve(WebResourceRequest request) async {
    final assetPath = ToolWebViewPage.assetPathFor(widget.toolId, request.url);
    if (assetPath == null) return null;
    try {
      final data = await rootBundle.load(assetPath);
      return WebResourceResponse(
        contentType: _contentType(assetPath),
        data: data.buffer.asUint8List(),
        headers: {'Access-Control-Allow-Origin': '*'},
      );
    } catch (_) {
      // A file that is not bundled: answer 404 instead of hitting the network.
      return WebResourceResponse(
        statusCode: 404,
        contentType: 'text/plain',
        data: Uint8List(0),
      );
    }
  }

  String _contentType(String path) {
    if (path.endsWith('.html')) return 'text/html';
    if (path.endsWith('.js')) return 'application/javascript';
    if (path.endsWith('.css')) return 'text/css';
    if (path.endsWith('.png')) return 'image/png';
    if (path.endsWith('.jpg') || path.endsWith('.jpeg')) return 'image/jpeg';
    if (path.endsWith('.svg')) return 'image/svg+xml';
    if (path.endsWith('.webmanifest')) return 'application/manifest+json';
    if (path.endsWith('.mp4')) return 'video/mp4';
    return 'application/octet-stream';
  }

  @override
  Widget build(BuildContext context) {
    final s = const S(true);
    final dark = Theme.of(context).brightness == Brightness.dark;
    // No app bar: the tool page carries its own header, and two headers
    // stacked on top of each other was the thing he asked to stop. The strip
    // behind the status bar takes the header's own colour so the two read as
    // one surface.
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF1C1C1E) : Colors.white,
      body: SafeArea(
        bottom: false,
        child: Stack(
        children: [
          if (_serverReady)
          InAppWebView(
            webViewEnvironment: _environment,
            initialUrlRequest: URLRequest(
              url: WebUri(_onWindows
                  ? ToolServer.startUri(widget.toolId).toString()
                  : ToolWebViewPage.startUri(widget.toolId).toString()),
            ),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              domStorageEnabled: true,
              databaseEnabled: true,
              useShouldInterceptRequest: !_onWindows,
              transparentBackground: false,
              supportZoom: false,
        useWideViewPort: false,
        loadWithOverviewMode: false,
              allowFileAccess: false,
              allowFileAccessFromFileURLs: false,
              allowUniversalAccessFromFileURLs: false,
              mediaPlaybackRequiresUserGesture: true,
              useOnDownloadStart: true,
            ),
            initialUserScripts: UnmodifiableListView<UserScript>(
              [ToolTransfer.userScript, hideChromeScript, themeScript],
            ),
            // Windows is served by ToolServer instead; the plugin there does
            // not intercept, which is why the tools never opened.
            shouldInterceptRequest: _onWindows
                ? null
                : (controller, request) async => _serve(request),
            onWebViewCreated: (controller) {
              _controller = controller;
              ToolTransfer.attach(
                controller,
                s: const S(true),
                onMessage: _say,
              );
              controller.addJavaScriptHandler(
                handlerName: 'msFav',
                callback: (args) async {
                  if (!mounted) return null;
                  await AppScope.of(context).toggleFavorite(widget.toolId);
                  await _pushFav();
                  return null;
                },
              );
              controller.addJavaScriptHandler(
                handlerName: 'msBack',
                callback: (args) {
                  if (mounted) Navigator.of(context).maybePop();
                  return null;
                },
              );
              controller.addJavaScriptHandler(
                handlerName: 'msTheme',
                callback: (args) {
                  final dark = args.isNotEmpty && args.first == true;
                  toolDark.value = dark;
                  return null;
                },
              );
              appDark.addListener(_pushTheme);
              _pushTheme();
            },
            onDownloadStartRequest: (controller, request) async {
              final url = request.url.toString();
              // A file the page built itself is handed over by the script.
              if (url.startsWith('blob:') || url.startsWith('data:')) return;
              await ToolTransfer.downloadUrl(
                url,
                suggested: request.suggestedFilename,
                mime: request.mimeType,
                s: const S(true),
                onMessage: _say,
              );
            },
            onLoadStop: (controller, url) async {
              _stuck?.cancel();
              // The page is in; anything that fails while decorating it must
              // not keep the app on the loading card over a page that did
              // load (this is what hid every tool on Windows).
              try {
                await controller.evaluateJavascript(source: _hideChrome);
              } catch (_) {}
              try {
                _pushTheme();
              } catch (_) {}
              try {
                await _pushFav();
              } catch (_) {}
              if (mounted) setState(() => _loading = false);
            },
            onProgressChanged: (controller, progress) {
              // A second way out of the spinner, for a webview whose load-stop
              // callback never arrives.
              if (progress >= 100 && mounted && _loading) {
                _stuck?.cancel();
                setState(() => _loading = false);
              }
            },
            onReceivedError: (controller, request, error) {
              if (request.isForMainFrame == true && mounted) {
                setState(() {
                  _loading = false;
                  _error = error.description;
                });
              }
            },
          ),
          if (_loading)
            _LoadingCard(title: widget.title, toolId: widget.toolId)
          else if (_error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        size: 34, color: kSecondary),
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: kSecondary),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _error = null;
                          _loading = true;
                        });
                        _controller?.reload();
                      },
                      child: Text(s.confirm),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown while a tool page is coming up: the tool's own name and icon,
/// never a bare spinner on a black screen.
class _LoadingCard extends StatelessWidget {
  const _LoadingCard({required this.title, required this.toolId});

  final String title;
  final String toolId;

  String get _icon {
    switch (toolId) {
      case 'esp-pwa':
        return 'assets/icon_esp.png';
      case 'hap-loads':
        return 'assets/icon_hap.png';
      case 'cooling-loads':
        return 'assets/icon_cooling.png';
      case 'sprinkler':
        return 'assets/icon_sprinkler.png';
      case 'ai':
        return 'assets/icon_ai.png';
      case 'unit-converter':
        return 'assets/icon_unit.png';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors(Theme.of(context).brightness == Brightness.dark);
    final icon = _icon;
    return Container(
      color: c.page,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.asset(icon, width: 56, height: 56, fit: BoxFit.cover),
            )
          else
            Icon(Icons.handyman_rounded, size: 40, color: c.secondary),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: c.text,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
          ),
        ],
      ),
    );
  }
}

