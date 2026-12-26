import 'dart:async';
import 'dart:convert';
import 'dart:collection';
import 'dart:io' show Directory, File, FileMode, Platform;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle, SystemNavigator, Clipboard, ClipboardData;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import 'biometrics.dart';
import 'installer.dart';
import 'splash_screen.dart';
import 'staff_server.dart';
import 'update_check.dart';
import 'shell_words.dart';
import 'update_watch.dart';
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

  /// Windows has no in-webview request interception here, so the page is
  /// served from the loopback instead (see staff_server.dart). Both origins
  /// are https or loopback-secure, which is what localStorage needs.
  static bool get onWindows => Platform.isWindows;

  static Uri get startUri => onWindows
      ? StaffServer.startUri
      : Uri.parse('https://$host/index.html');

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

class _StaffWebPageState extends State<StaffWebPage>
    with WidgetsBindingObserver {
  InAppWebViewController? _controller;
  bool _loading = true;

  /// The opening runs once per launch, for its whole three seconds, over the
  /// page while it loads. Nothing shortens it when the page is ready early and
  /// nothing waits for the page when it is slow: the two run side by side.
  bool _introDone = false;
  bool _failed = false;
  Timer? _stuck;

  /// The script the app adds to the page, with this build's version and its
  /// own release tag filled in. Null until the asset is read: the webview is
  /// not created before it, because a user script cannot be added afterwards.
  String? _shim;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (StaffWebPage.onWindows) unawaited(_startWindows());
    _loadShim();
    // The app asks about a new build itself, from the moment it opens, instead
    // of leaving that to a timer inside the page: the page's own check is one
    // quiet attempt a couple of seconds after it loads, and a phone that is
    // still waking up can miss it for half an hour.
    unawaited(_watchForUpdate());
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

  /// Starts the loopback server, asks it for the page, and checks that the
  /// thing the webview needs to draw it is on the machine. Everything it finds
  /// goes into a log beside the app and, when it fails, onto the screen.
  Future<void> _startWindows() async {
    final lines = <String>['--- ${DateTime.now().toIso8601String()} ---'];
    var error = '';
    try {
      await StaffServer.ensure();
      lines.add('server: ${StaffServer.ready ? 'listening on ${StaffServer.startUri}' : 'NOT RUNNING'}');
      if (StaffServer.lastError.isNotEmpty) lines.add('server note: ${StaffServer.lastError}');
      final test = await StaffServer.selfTest();
      lines.add('page fetch: ${test == null ? 'HTTP 200' : test}');
      if (test != null) error = test;
      try {
        final asset = await rootBundle.load('assets/staff/index.html');
        lines.add('page asset: ${asset.lengthInBytes} bytes');
      } catch (e) {
        lines.add('page asset: MISSING ($e)');
        if (error.isEmpty) error = 'the staff page is not inside the app ($e)';
      }
      final wv = _webView2Dir();
      lines.add('webview2: ${wv ?? 'NOT FOUND'}');
      if (wv == null && error.isEmpty) {
        error = 'WebView2 runtime is not installed. Install "Microsoft Edge WebView2 Runtime" and open the app again.';
      }
      if (error.isEmpty && !StaffServer.ready) error = 'the page server did not start';
    } catch (e) {
      error = '$e';
      lines.add('startup threw: $e');
    }
    _writeLog(lines);
    if (!mounted) return;
    setState(() {
      _winDetail = lines.join('\n');
      _winError = error.isEmpty ? null : error;
      _winReady = error.isEmpty;
    });
  }

  /// The folder WebView2 installs into, when it is there.
  static String? _webView2Dir() {
    const candidates = [
      r'C:\Program Files (x86)\Microsoft\EdgeWebView\Application',
      r'C:\Program Files\Microsoft\EdgeWebView\Application',
    ];
    for (final c in candidates) {
      try {
        if (Directory(c).existsSync()) return c;
      } catch (_) {}
    }
    return null;
  }

  static void _writeLog(List<String> lines) {
    try {
      final base = Platform.environment['LOCALAPPDATA'] ??
          Platform.environment['USERPROFILE'] ??
          Directory.systemTemp.path;
      final dir = Directory('$base\\M.Shaban Staff');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      File('${dir.path}\\startup.log').writeAsStringSync(
        '${lines.join('\n')}\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {}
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

  /// Downloads the installer and starts it, with a card that says what is
  /// happening. Nothing is installed here: the installer does that, after it
  /// has asked Windows for permission.
  Future<void> _installOnWindows(ShellWords w, String version) async {
    if (_installing) return;
    _installing = true;
    final progress = ValueNotifier<int>(0);
    try {
      final release = await fetchStaffRelease();
      if (release == null) {
        if (mounted) _toast(w.updateFailed);
        return;
      }
      if (mounted) {
        unawaited(showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: Text(w.updateTitle),
            content: ValueListenableBuilder<int>(
              valueListenable: progress,
              builder: (c, v, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(w.updateDownloading(version)),
                  const SizedBox(height: 14),
                  LinearProgressIndicator(value: v <= 0 ? null : v / 100),
                ],
              ),
            ),
          ),
        ));
      }
      final file = await downloadStaffInstaller(
        release,
        onProgress: (p) => progress.value = p,
      );
      final started = await runStaffInstaller(file);
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).maybePop();
      if (!started) _toast(w.updateFailed);
    } catch (_) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).maybePop();
        _toast(w.updateFailed);
      }
    } finally {
      _installing = false;
    }
  }

  bool _installing = false;

  /// Windows only: what the startup wrote down, and what went wrong when it
  /// went wrong. The page cannot open without the loopback server, so a
  /// failure has to be a sentence on the screen, not a spinner.
  bool _winReady = false;
  String? _winError;
  String _winDetail = '';
  Timer? _loadWatch;

  void _toast(String text) {
    try {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    } catch (_) {}
  }

  /// Whether the app is asking the release right now.
  bool _checking = false;

  /// When the last check finished: a resume a moment after the last one is
  /// not worth another request.
  DateTime? _checkedAt;

  StaffUpdate? _found;

  /// True from the moment the update was sent to Android's "install unknown
  /// apps" screen until the app comes back: the card must not be lost while
  /// he is granting the permission, and the download continues by itself once
  /// it is granted.
  bool _awaitingPermission = false;

  final Biometrics _biometrics = LocalAuthBiometrics();

  /// Writes the page's "locked" flag when the app leaves the foreground.
  ///
  /// The page locks itself on a visibility change, but a WebView can be
  /// destroyed while the app is in the background without ever firing one:
  /// this is the flag that survives that, so the next launch opens on the
  /// lock screen instead of the subscriber list.
  Future<void> _markLocked() async {
    final c = _controller;
    if (c == null) return;
    try {
      await c.evaluateJavascript(
          source: 'window.msStaffLockWrite && window.msStaffLockWrite()');
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      unawaited(_markLocked());
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    if (_awaitingPermission) {
      _awaitingPermission = false;
      unawaited(_resumePendingUpdate());
      return;
    }
    final last = _checkedAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 45)) {
      return;
    }
    unawaited(_watchForUpdate());
  }

  /// Back from the permission screen: finish what he started.
  ///
  /// The permission is granted now, so the download and the installer run
  /// without another tap. If it is still refused, the card comes back so he
  /// can grant it or ask for the update again - never a blank screen with
  /// nothing to press.
  Future<void> _resumePendingUpdate() async {
    final u = _found;
    if (u == null) {
      await _watchForUpdate();
      return;
    }
    if (!await Installer.canInstall()) {
      await _showUpdateInPage(u);
      return;
    }
    final w = await _words();
    if (!mounted) return;
    await Installer.start(context, url: u.url, version: u.version, w: w);
    if (mounted && !await Installer.canInstall()) {
      _awaitingPermission = true;
    }
  }

  /// One check with a few tries behind it, then the answer is put in the page.
  ///
  /// A failed request is retried (a phone that has just started, or a network
  /// that is not up yet, is exactly the case this exists for). Being up to
  /// date is not retried: the release was read and there is nothing newer.
  Future<void> _watchForUpdate() async {
    if (_checking) return;
    _checking = true;
    try {
      for (var attempt = 0; attempt < 4; attempt++) {
        try {
          final update = await findStaffUpdate();
          _checkedAt = DateTime.now();
          if (update == null) return;
          _found = update;
          if (await _showUpdateInPage(update)) return;
          // The page was not ready to be told; try again on the next attempt.
        } catch (_) {
          // Retried below.
        }
        if (attempt < 3) {
          await Future<void>.delayed(Duration(seconds: 3 + attempt * 6));
        }
      }
      _checkedAt = DateTime.now();
    } finally {
      _checking = false;
    }
  }

  /// Makes sure the page has the app's wiring.
  ///
  /// The shim is normally injected at document start. When it did not run -
  /// the one case where the page would read the wrong release, open a browser
  /// for an update, and ask WebAuthn for a fingerprint an Android WebView does
  /// not have - the very same script is run once the page is up.
  Future<bool> _wirePage() async {
    final controller = _controller;
    if (controller == null) return false;
    try {
      final raw = await controller.evaluateJavascript(
          source: 'String(!!window.__msStaffShim)');
      if ('${raw ?? ''}'.contains('true')) return true;
      final shim = _shim;
      if (shim == null || shim.isEmpty) return false;
      await controller.evaluateJavascript(source: shim);
      final again = await controller.evaluateJavascript(
          source: 'String(!!window.__msStaffShim)');
      return '${again ?? ''}'.contains('true');
    } catch (_) {
      return false;
    }
  }

  /// Puts the found build into the page's own state, so the card the staff
  /// member already knows is what appears - the page's words, the page's
  /// button, the page's own install path. False when the page has no state to
  /// write to yet.
  Future<bool> _showUpdateInPage(StaffUpdate update) async {
    final controller = _controller;
    if (controller == null) return false;
    final js = '(function () { try {'
        " if (typeof state === 'undefined' || typeof render !== 'function') return 'no';"
        ' state.update = { version: ${jsonEncode(update.version)},'
        ' url: ${jsonEncode(update.url)},'
        ' notes: ${jsonEncode(update.notes)} };'
        ' state.updateSeen = false;'
        ' render();'
        " return 'ok';"
        " } catch (e) { return 'err'; } })()";
    try {
      final raw = await controller.evaluateJavascript(source: js);
      return '${raw ?? ''}'.contains('ok');
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
            // The page is not created until the opening is over. Built at the
            // same time, the webview parses a 926 KB page underneath the
            // animation and the two compete for the same thread: the student
            // app's opening draws alone, which is why the same file was smooth
            // there and not here. Nothing about the page is lost by waiting
            // three seconds for it - it is not on screen until then anyway.
            if (shim != null && _introDone && (!StaffWebPage.onWindows || _winReady))
              InAppWebView(
                initialUrlRequest:
                    URLRequest(url: WebUri(StaffWebPage.startUri.toString())),
                initialSettings: InAppWebViewSettings(
                  javaScriptEnabled: true,
                  domStorageEnabled: true,
                  databaseEnabled: true,
                  useShouldInterceptRequest: !StaffWebPage.onWindows,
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
                shouldInterceptRequest: StaffWebPage.onWindows
                    ? null
                    : (controller, request) async => _serve(request),
                // Every link that leaves the page is the system's, not the
                // app's: the support screen points at WhatsApp, Telegram and
                // mail, and a staff member tapping one expects the app it
                // belongs to - not the staff page replaced by a web page.
                shouldOverrideUrlLoading: (controller, action) async {
                  final uri = action.request.url;
                  if (uri == null) return NavigationActionPolicy.ALLOW;
                  if (uri.host == StaffWebPage.host ||
                      (StaffWebPage.onWindows && uri.host == '127.0.0.1')) {
                    return NavigationActionPolicy.ALLOW;
                  }
                  try {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  } catch (_) {}
                  return NavigationActionPolicy.CANCEL;
                },
                onWebViewCreated: (controller) {
                  _controller = controller;
                  _loadWatch?.cancel();
                  _loadWatch = Timer(const Duration(seconds: 15), () {
                    if (!mounted || !_loading) return;
                    setState(() {
                      _winError = 'the page did not finish loading from ${StaffWebPage.startUri}';
                      _winDetail = 'page fetch before the webview: ok\nurl: ${StaffWebPage.startUri}';
                    });
                  });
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
                  // The page's lock screen asks for the phone's fingerprint
                  // here. An Android WebView has no WebAuthn platform
                  // authenticator, so the page's own check would always answer
                  // "no fingerprint on this device" - on a phone that has one.
                  controller.addJavaScriptHandler(
                    handlerName: 'msBio',
                    callback: (args) async {
                      final what = args.isNotEmpty ? '${args[0]}' : '';
                      if (what == 'available') {
                        return await _biometrics.isAvailable();
                      }
                      if (what == 'auth') {
                        final reason = args.length > 1 && '${args[1]}'.isNotEmpty
                            ? '${args[1]}'
                            : 'افتح قفل التطبيق';
                        return await _biometrics.authenticate(reason);
                      }
                      return false;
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
                      // Windows: the app downloads the installer the release
                      // carries and starts it. The installer is what asks for
                      // permission and what brings the app back, exactly as
                      // the student app's does.
                      if (StaffWebPage.onWindows) {
                        await _installOnWindows(w, version);
                        return null;
                      }
                      await Installer.start(
                        context,
                        url: url,
                        version: version,
                        w: w,
                      );
                      // Sent to the settings screen to allow installing? Then
                      // the app owes him the rest of the update the moment it
                      // comes back, not a lost card.
                      if (mounted && !await Installer.canInstall()) {
                        _awaitingPermission = true;
                      }
                      return null;
                    },
                  );
                },
                onLoadStop: (controller, url) async {
                  _stuck?.cancel();
                  if (mounted && _loading) setState(() => _loading = false);
                  // A page that has just loaded is the first moment the card
                  // can be written into it, and it is also the moment a check
                  // is worth making when the app found nothing yet.
                  await _wirePage();
                  final found = _found;
                  if (found != null) {
                    await _showUpdateInPage(found);
                  } else {
                    unawaited(_watchForUpdate());
                  }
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
            if (!_introDone)
              Positioned.fill(
                child: SplashScreen(
                  onDone: () {
                    if (mounted) setState(() => _introDone = true);
                  },
                ),
              ),
            if (_winError != null && _introDone)
              Positioned.fill(
                child: ColoredBox(
                  color: dark ? const Color(0xFF101014) : Colors.white,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline_rounded, size: 32),
                          const SizedBox(height: 12),
                          Text(
                            'الصفحة ما فتحتش. / The page did not open.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          SelectableText(_winError!, textAlign: TextAlign.center),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 10,
                            children: [
                              FilledButton.tonal(
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text:
                                      '$_winError\n\n$_winDetail\n\n'
                                      'url: ${StaffWebPage.startUri}\n'
                                      'webview2: ${_webView2Dir() ?? 'not found'}'));
                                },
                                child: const Text('نسخ التفاصيل / Copy details'),
                              ),
                              FilledButton.tonal(
                                onPressed: () {
                                  setState(() {
                                    _winError = null;
                                    _winReady = false;
                                    _winDetail = '';
                                  });
                                  unawaited(_startWindows());
                                },
                                child: const Text('حاول تاني / Retry'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_loading && _introDone && _winError == null)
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
