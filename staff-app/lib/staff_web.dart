import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle, SystemNavigator, Clipboard, ClipboardData;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import 'installer.dart';
import 'shell_words.dart';
import 'version.dart';

/// The staff page, inside the app.
///
/// The page is `staff/src` built by `staff/build.py` into one self-contained
/// index.html - the same file the Windows staff build runs - and it is served
/// from `assets/staff/` under an https asset origin, exactly as the student app
/// serves his web tools (lib/tool_webview.dart there). The page therefore gets
/// a real https origin: its localStorage keeps the staff member signed in
/// between launches, no cleartext exception is needed, and nothing is fetched
/// from the network except Firebase and GitHub.
class StaffWebPage extends StatefulWidget {
  const StaffWebPage({super.key});

  static const String host = 'staff.appassets.androidplatform.net';
  static const String assetRoot = 'assets/staff';

  static Uri get startUri => Uri.parse('https://$host/index.html');

  /// The bundled file that answers a request, or null when the request is not
  /// for this app's own origin (so it goes to the network as usual).
  static String? assetPathFor(Uri uri) {
    if (uri.host != host) return null;
    var path = uri.path;
    if (path.isEmpty || path == '/') path = '/index.html';
    return '$assetRoot$path';
  }

  @override
  State<StaffWebPage> createState() => _StaffWebPageState();
}

class _StaffWebPageState extends State<StaffWebPage> {
  InAppWebViewController? _controller;
  bool _loading = true;
  bool _failed = false;
  Timer? _stuck;

  /// The script the app adds to the page, with this build's version and its
  /// own release tag filled in. Null until the asset is read: the webview is
  /// not created before it, because a user script cannot be added afterwards.
  String? _shim;

  @override
  void initState() {
    super.initState();
    _loadShim();
    // A page that never reports back must not leave a spinner for ever.
    _stuck = Timer(const Duration(seconds: 25), () {
      if (!mounted || !_loading) return;
      if (_controller != null) {
        setState(() => _loading = false);
        return;
      }
      setState(() {
        _loading = false;
        _failed = true;
      });
    });
  }

  Future<void> _loadShim() async {
    String script;
    try {
      script = await rootBundle.loadString('assets/shim.js');
    } catch (_) {
      script = '';
    }
    script = script
        .replaceAll('__RELEASE_API__', kStaffApkReleaseApi)
        .replaceAll('__APP_VERSION__', kAppVersion);
    if (!mounted) return;
    setState(() => _shim = script);
  }

  @override
  void dispose() {
    _stuck?.cancel();
    super.dispose();
  }

  /// The language the page is in right now, so the app's own cards speak it.
  Future<ShellWords> _words() async {
    try {
      final raw = await _controller?.evaluateJavascript(
        source:
            "(typeof state !== 'undefined' && state.prefs && state.prefs.lang) || 'ar'",
      );
      return ShellWords(!(raw ?? '').contains('en'));
    } catch (_) {
      return const ShellWords(true);
    }
  }

  Future<WebResourceResponse?> _serve(WebResourceRequest request) async {
    final assetPath = StaffWebPage.assetPathFor(request.url);
    if (assetPath == null) return null;
    try {
      final data = await rootBundle.load(assetPath);
      return WebResourceResponse(
        contentType: _contentType(assetPath),
        data: data.buffer.asUint8List(),
        headers: {'Access-Control-Allow-Origin': '*'},
      );
    } catch (_) {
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
    if (path.endsWith('.svg')) return 'image/svg+xml';
    if (path.endsWith('.json') || path.endsWith('.webmanifest')) {
      return 'application/json';
    }
    return 'application/octet-stream';
  }

  /// Android's back button: a card the page has open closes first, otherwise
  /// back leaves the app - the page is one screen, so there is nowhere else
  /// to go.
  Future<void> _onBack() async {
    final controller = _controller;
    if (controller != null) {
      try {
        final raw = await controller.evaluateJavascript(
          source: "(function () { if (typeof state !== 'undefined' && state.modal) "
              '{ state.modal = null; render(); return "handled"; } return "no"; })()',
        );
        if ((raw ?? '').contains('handled')) return;
      } catch (_) {}
    }
    await SystemNavigator.pop();
  }

  void _retry() {
    setState(() {
      _failed = false;
      _loading = true;
    });
    _stuck?.cancel();
    _stuck = Timer(const Duration(seconds: 25), () {
      if (mounted && _loading) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    });
    final controller = _controller;
    if (controller != null) {
      controller.reload();
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shim = _shim;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _onBack();
      },
      child: Scaffold(
        backgroundColor: dark ? const Color(0xFF101014) : Colors.white,
        body: SafeArea(
          bottom: false,
          child: Stack(
          children: [
            if (shim != null)
              InAppWebView(
                initialUrlRequest:
                    URLRequest(url: WebUri(StaffWebPage.startUri.toString())),
                initialSettings: InAppWebViewSettings(
                  javaScriptEnabled: true,
                  domStorageEnabled: true,
                  databaseEnabled: true,
                  useShouldInterceptRequest: true,
                  transparentBackground: false,
                  supportZoom: false,
                  useWideViewPort: false,
                  loadWithOverviewMode: false,
                  allowFileAccess: false,
                  allowFileAccessFromFileURLs: false,
                  allowUniversalAccessFromFileURLs: false,
                  mediaPlaybackRequiresUserGesture: true,
                ),
                initialUserScripts: UnmodifiableListView<UserScript>([
                  UserScript(
                    source: shim,
                    injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                  ),
                ]),
                shouldInterceptRequest: (controller, request) async =>
                    _serve(request),
                // Every link that leaves the page is the system's, not the
                // app's: the support screen points at WhatsApp, Telegram and
                // mail, and a staff member tapping one expects the app it
                // belongs to - not the staff page replaced by a web page.
                shouldOverrideUrlLoading: (controller, action) async {
                  final uri = action.request.url;
                  if (uri == null) return NavigationActionPolicy.ALLOW;
                  if (uri.host == StaffWebPage.host) {
                    return NavigationActionPolicy.ALLOW;
                  }
                  try {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  } catch (_) {}
                  return NavigationActionPolicy.CANCEL;
                },
                onWebViewCreated: (controller) {
                  _controller = controller;
                  controller.addJavaScriptHandler(
                    handlerName: 'msCopy',
                    callback: (args) async {
                      // The page's own copy (navigator.clipboard) is not
                      // reliable inside a WebView, and a copy that says it
                      // copied without copying is worse than none.
                      final text = args.isNotEmpty ? '${args[0]}' : '';
                      if (text.isEmpty) return null;
                      await Clipboard.setData(ClipboardData(text: text));
                      return null;
                    },
                  );
                  controller.addJavaScriptHandler(
                    handlerName: 'msInstall',
                    callback: (args) async {
                      if (!mounted) return null;
                      final url = args.isNotEmpty ? '${args[0]}' : '';
                      final version = args.length > 1 ? '${args[1]}' : '';
                      if (url.isEmpty) return null;
                      final w = await _words();
                      if (!mounted) return null;
                      await Installer.start(
                        context,
                        url: url,
                        version: version,
                        w: w,
                      );
                      return null;
                    },
                  );
                },
                onLoadStop: (controller, url) async {
                  _stuck?.cancel();
                  if (mounted && _loading) setState(() => _loading = false);
                },
                onProgressChanged: (controller, progress) {
                  if (progress >= 100 && mounted && _loading) {
                    _stuck?.cancel();
                    setState(() => _loading = false);
                  }
                },
                onReceivedError: (controller, request, error) {
                  if (request.isForMainFrame == true && mounted) {
                    setState(() {
                      _loading = false;
                      _failed = true;
                    });
                  }
                },
              ),
            if (_loading)
              Positioned.fill(
                child: ColoredBox(
                  color: dark ? const Color(0xFF101014) : Colors.white,
                  child: const Center(
                    child: SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    ),
                  ),
                ),
              ),
            if (_failed)
              Positioned.fill(
                child: ColoredBox(
                  color: dark ? const Color(0xFF101014) : Colors.white,
                  child: Center(
                    child: Builder(
                      builder: (context) {
                        const w = ShellWords(true);
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.error_outline_rounded, size: 30),
                            const SizedBox(height: 10),
                            Text(w.pageError),
                            const SizedBox(height: 12),
                            FilledButton.tonal(
                              onPressed: _retry,
                              child: Text(w.retry),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
        ),
      ),
    );
  }
}
