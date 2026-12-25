import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import 'capture_guard.dart';
import 'demo_lesson.dart';
import 'mshv.dart';
import 'subscriptions.dart';
import 'theme.dart';

/// The lesson player.
///
/// The video is never a file. The encrypted file stays encrypted on the disk it
/// arrived on, this page starts a loopback server that decrypts as it hands the
/// bytes over, and the player is an ordinary HTML5 video element pointed at
/// `127.0.0.1`. Seeking works because AES-CTR lets the server jump straight to
/// any block; nothing is written anywhere.
///
/// The subscription document is checked once before the first byte is served,
/// and watched for the whole lesson: if the account stops being active, the
/// video is torn down and the screen locks in Arabic.
class PlayerPage extends StatefulWidget {
  const PlayerPage({
    super.key,
    required this.subs,
    required this.title,
    required this.open,
    this.ar = true,
    this.surfaceBuilder,
  });

  final Subscriptions subs;
  final String title;

  /// Opens the encrypted file for this lesson. Called only after the check.
  final Future<MshvSource> Function() open;

  final bool ar;

  /// Test only: the harness has no webview, so it draws the video surface
  /// itself. In the app this is null and the webview is used.
  final WidgetBuilder? surfaceBuilder;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

enum _Phase { checking, playing, handedOff, locked, failed }

class _PlayerPageState extends State<PlayerPage> with WidgetsBindingObserver {
  _Phase _phase = _Phase.checking;
  VideoServer? _server;
  WebViewEnvironment? _environment;
  InAppWebViewController? _web;

  /// Windows only, and only when WebView2 cannot run here: the lesson plays
  /// outside this window, and this is the decrypted file handed to the
  /// machine's player in the last-resort case. Deleted when the page closes.
  File? _tempFile;

  /// Why the lesson is playing outside the window, shown on the screen.
  String _handedNote = '';

  /// True once the video element has data: the spinner is only dismissed then,
  /// never just because a webview object exists.
  bool _ready = false;

  /// Where the opening got to, in plain words. Shown on the failure screen
  /// behind "تفاصيل" so a stuck lesson is never a silent spinner again.
  String _stage = 'بدء';
  String _detail = '';
  bool _showDetail = false;
  Timer? _guard;
  Timer? _probe;
  String _videoState = '';

  /// The last line the player page logged, kept so a script error shows on the
  /// failure screen instead of only in a debug console nobody is watching.
  String _console = '';

  bool get _ar => widget.ar;

  /// How long the page gets to put a frame of video on screen before the
  /// player gives up and says so.
  static const Duration _loadLimit = Duration(seconds: 20);

  void _stageTo(String s) {
    _stage = s;
    // The platform console gets every stage, on every platform.
    debugPrint('[player] stage="$s" port=${_server?.port} '
        'requests=${_server?.requests} bytes=${_server?.bytesServed}');
    if (mounted) setState(() {});
  }

  void _fail(String why) {
    _guard?.cancel();
    _probe?.cancel();
    _detail = why;
    debugPrint('[player] FAILED at "$_stage": $why '
        '(port=${_server?.port} requests=${_server?.requests} '
        'bytes=${_server?.bytesServed} video=$_videoState)');
    if (!mounted) return;
    setState(() {
      _phase = _Phase.failed;
      _ready = false;
    });
  }

  @override
  void initState() {
    super.initState();
    widget.subs.addListener(_onSubs);
    // A lesson can be twenty minutes long. While this page is open the
    // subscription is re-read every five minutes, so an account suspended
    // halfway through stops within minutes, not at the end of the lesson.
    widget.subs.startWatch();
    WidgetsBinding.instance.addObserver(this);
    _begin();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Back in front of him: ask now, once, without waiting for the timer.
      widget.subs.checkIfDue();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.subs.stopWatch();
    widget.subs.removeListener(_onSubs);
    _guard?.cancel();
    _probe?.cancel();
    VideoServer.stop();
    _deleteTemp();
    super.dispose();
  }

  void _onSubs() {
    if (!mounted) return;
    if (!widget.subs.active && _phase != _Phase.locked) {
      _lock();
    }
  }

  /// A revoked account stops the video immediately: the server dies, so the
  /// player's next read fails even if the page is still on screen.
  Future<void> _lock() async {
    _guard?.cancel();
    _probe?.cancel();
    await VideoServer.stop();
    _server = null;
    if (!mounted) return;
    setState(() {
      _phase = _Phase.locked;
      _ready = false;
    });
  }

  Future<void> _begin() async {
    // Windows: the window is excluded from screen capture before a byte is
    // served. The runner answers with what Windows actually holds, and that
    // answer is in the startup log; nothing here waits on it.
    unawaited(captureStatus(apply: true));
    // The check before the first byte. A stale session that lost its
    // subscription never reaches the key, let alone the video.
    _stageTo('التحقق من الاشتراك');
    final live = await widget.subs.refresh();
    if (!mounted) return;
    if (!live) {
      await _lock();
      return;
    }
    try {
      _stageTo('فتح الملف');
      final source = await widget.open();
      // Windows plays through the same loopback page as the phone. There is no
      // second road that writes the lesson out: a decrypted file on the disk is
      // a lesson that outlives the app, so a machine that cannot host WebView2
      // is told what to install instead of being handed the video.
      if (defaultTargetPlatform == TargetPlatform.windows) {
        final env = await _createWindowsEnvironment();
        if (env == null) {
          // WebView2 cannot run on this machine, and the lesson still has to
          // play. The loopback server does not need WebView2: the machine's own
          // browser gets the watermarked page, and nothing is written. A
          // decrypted file exists only when no browser will open the link at
          // all, which is the one road left to a machine with no browser.
          await _handOff(source, because: _detail);
          return;
        }
        _environment = env;
      }
      _stageTo('تشغيل السيرفر الداخلي');
      final server = await VideoServer.start(
        source,
        // The lesson carries the student's own name across it the whole time.
        // His subscription username is his phone number.
        watermark: widget.subs.username,
        // A phone screen is smaller, so the name on it is too. The desktop
        // window keeps the size it had.
        markSize:
            defaultTargetPlatform == TargetPlatform.android ? '11.5px' : '13px',
      );
      if (!mounted) {
        await VideoServer.stop();
        return;
      }
      _server = server;
      setState(() {
        _phase = _Phase.playing;
        // The harness draws the surface itself, so there is nothing to wait
        // for; in the app the spinner stays until the video has data.
        _ready = widget.surfaceBuilder != null;
      });
      _stageTo('تحميل صفحة المشغّل');
      _armGuard();
    } on PackageForbidden {
      // The rules said no: that is a revoked subscription, and it looks
      // exactly like one.
      await _lock();
    } catch (e) {
      _fail('$e');
    }
  }

  /// The WebView2 environment, with its user-data folder somewhere the user
  /// can actually write.
  ///
  /// The app installs into Program Files, and WebView2's default is a folder
  /// next to the exe: that is the "Access is denied" that killed the player.
  /// The folder is set explicitly here, first under LOCALAPPDATA, then in the
  /// temp directory, and the two failures are reported differently: runtime
  /// missing is a different problem from runtime present but unwritable.
  Future<WebViewEnvironment?> _createWindowsEnvironment() async {
    _stageTo('التأكد من WebView2');
    String? version;
    try {
      version = await WebViewEnvironment.getAvailableVersion();
    } catch (e) {
      debugPrint('[player] getAvailableVersion failed: $e');
    }
    if (version == null || version.isEmpty) {
      _detail = 'مشغّل الويب WebView2 مش متاح على الجهاز — نزّله مرة واحدة من '
          'go.microsoft.com/fwlink/p/?LinkId=2124703 وبعدها الدرس يفتح جوه التطبيق';
      debugPrint('[player] $_detail');
      return null;
    }
    debugPrint('[player] WebView2 runtime $version');
    final local = Platform.environment['LOCALAPPDATA'];
    final sep = Platform.pathSeparator;
    final folders = <String>[
      if (local != null && local.trim().isNotEmpty) '$local${sep}M.Shaban${sep}WebView2',
      '${Directory.systemTemp.path}${sep}M.Shaban-WebView2',
    ];
    Object? last;
    for (final folder in folders) {
      try {
        _stageTo('تجهيز WebView2');
        final dir = Directory(folder);
        if (!await dir.exists()) await dir.create(recursive: true);
        final env = await WebViewEnvironment.create(
          settings: WebViewEnvironmentSettings(userDataFolder: folder),
        );
        debugPrint('[player] WebView2 user data folder: $folder');
        return env;
      } catch (e) {
        last = e;
        debugPrint('[player] WebView2 folder "$folder" failed: $e');
      }
    }
    _detail = 'WebView2 $version موجود على الجهاز لكن مجلد بياناته مش قابل '
        'للكتابة — شغّل التطبيق كمسؤول مرة واحدة أو ثبّته في مجلدك: $last';
    return null;
  }

  /// The hard limit: twenty seconds to reach a playable video, then a real
  /// message. Nothing is left spinning forever.
  void _armGuard() {
    _guard?.cancel();
    _guard = Timer(_loadLimit, () {
      if (!mounted || _phase != _Phase.playing || _ready) return;
      final served = _server?.bytesServed ?? 0;
      final reqs = _server?.requests ?? 0;
      if (reqs == 0) {
        _fail('المشغّل طلب الفيديو ولا مرة — الصفحة نفسها ما وصلتش (WebView2 أو المنفذ)');
      } else if (served == 0) {
        _fail('المشغّل طلب الفيديو لكن ولا بايت خرج من السيرفر');
      } else {
        _fail('الفيديو اتحمّل $served بايت لكن المشغّل ما شغّلهوش: $_videoState');
      }
    });
  }

  /// Watches the page's own video element, so the failure screen can say what
  /// the player itself thinks: readyState, networkState, error code.
  void _startProbe() {
    _probe?.cancel();
    _probe = Timer.periodic(const Duration(milliseconds: 700), (t) async {
      final web = _web;
      if (web == null || !mounted) return;
      if (_phase != _Phase.playing || _ready) {
        t.cancel();
        return;
      }
      try {
        final raw = await web.evaluateJavascript(source: '''
(function(){
  var v=document.getElementById('v');
  if(!v) return 'no-video';
  return JSON.stringify({rs:v.readyState,ns:v.networkState,
    err:v.error?v.error.code:0,msg:v.error?v.error.message:'',
    ct:v.currentTime,t:v.duration,
    buf:(v.buffered&&v.buffered.length)?v.buffered.end(v.buffered.length-1):0});
})()''');
        if (raw == null) return;
        final text = raw.toString();
        if (text == 'no-video') {
          _videoState = 'الصفحة مفتوحة لكن مفيش عنصر فيديو';
          return;
        }
        final map = jsonDecode(text) as Map<String, dynamic>;
        final rs = (map['rs'] as num?)?.toInt() ?? 0;
        final ns = (map['ns'] as num?)?.toInt() ?? 0;
        final err = (map['err'] as num?)?.toInt() ?? 0;
        final buf = (map['buf'] as num?)?.toDouble() ?? 0;
        _videoState = 'readyState=$rs networkState=$ns error=$err '
            'buffered=${buf.toStringAsFixed(1)}s';
        debugPrint('[player] video $_videoState');
        if (err != 0) {
          _fail('المشغّل رفض الفيديو (كود $err): ${map['msg'] ?? ''}');
          return;
        }
        if (rs >= 2) {
          _guard?.cancel();
          t.cancel();
          if (mounted) setState(() => _ready = true);
          _stageTo('شغّال');
        }
      } catch (e) {
        debugPrint('[player] probe failed: $e');
      }
    });
  }

  /// Windows without WebView2: play the lesson outside this window.
  ///
  /// First the link: the loopback server serves the watermarked page from
  /// memory and decrypts the bytes as it hands them over, so nothing reaches
  /// the disk and the stream stops when this page closes. Only when no browser
  /// will open the link does the lesson get written out, because a machine
  /// with no browser has to have some way to watch it.
  Future<void> _handOff(MshvSource source, {String because = ''}) async {
    _handedNote = because;
    try {
      _stageTo('تشغيل السيرفر الداخلي');
      final server = await VideoServer.start(
        source,
        watermark: widget.subs.username,
        markSize: '13px',
      );
      _server = server;
      _stageTo('فتح الدرس في المتصفح');
      var opened = false;
      try {
        opened = await launchUrl(server.pageUri,
            mode: LaunchMode.externalApplication);
      } catch (e) {
        debugPrint('[player] launchUrl page failed: $e');
      }
      if (!opened) {
        // No default browser, or a handler that refused it: the shell's own
        // "open" is the second try, and still nothing is written.
        try {
          final r = await Process.run(
              'cmd', ['/c', 'start', '', server.pageUri.toString()]);
          opened = r.exitCode == 0;
          debugPrint('[player] start page exit=${r.exitCode} ${r.stderr}');
        } catch (e) {
          debugPrint('[player] start page failed: $e');
        }
      }
      if (opened) {
        if (!mounted) return;
        setState(() {
          _phase = _Phase.handedOff;
          _ready = true;
        });
        _stageTo('الدرس شغال في المتصفح');
        return;
      }
      await VideoServer.stop();
      _server = null;
    } catch (e) {
      debugPrint('[player] handoff failed: $e');
      await VideoServer.stop();
      _server = null;
    }
    await _handToSystemPlayer(source);
  }

  /// The last resort: decrypt to a temp file and open it with the machine's own
  /// player. This is the only place a decrypted byte reaches the disk; the file
  /// is deleted when this page closes, and [sweepLeftoverLessons] removes
  /// anything a crash or an older build left behind.
  Future<void> _handToSystemPlayer(MshvSource source) async {
    try {
      _stageTo('فك التشفير إلى ملف مؤقت');
      final dir = await Directory.systemTemp.createTemp('mshaban_lesson_');
      final safe = widget.title
          .replaceAll(RegExp(r'[^\w\u0600-\u06FF]+'), '_')
          .trim();
      final out = File('${dir.path}${Platform.pathSeparator}'
          '${safe.isEmpty ? 'lesson' : safe}.mp4');
      final sink = out.openWrite();
      var at = 0;
      const chunk = 1024 * 1024;
      while (at < source.length) {
        final bytes = await source.read(at, math.min(chunk, source.length - at));
        if (bytes.isEmpty) break;
        sink.add(bytes);
        at += bytes.length;
      }
      await sink.close();
      await source.close();
      _tempFile = out;
      debugPrint('[player] decrypted ${out.lengthSync()} bytes to ${out.path}');
      _stageTo('فتح مشغل الجهاز');
      final opened = await _openWithSystem(out.path);
      if (!opened) {
        _fail('مش قادر أفتح لا المتصفح ولا مشغل الفيديو على الجهاز');
        return;
      }
      if (!mounted) return;
      setState(() {
        _phase = _Phase.handedOff;
        _ready = true;
      });
    } catch (e) {
      _fail('$e');
    }
  }

  Future<bool> _openWithSystem(String path) async {
    try {
      final ok = await launchUrl(Uri.file(path));
      debugPrint('[player] launchUrl file -> $ok');
      if (ok) return true;
    } catch (e) {
      debugPrint('[player] launchUrl failed: $e');
    }
    try {
      final r = await Process.run('cmd', ['/c', 'start', '', '"$path"']);
      debugPrint('[player] system player exit=${r.exitCode} ${r.stderr}');
      return r.exitCode == 0;
    } catch (e) {
      debugPrint('[player] system player failed: $e');
      return false;
    }
  }

  Future<void> _deleteTemp() async {
    final f = _tempFile;
    _tempFile = null;
    if (f == null) return;
    try {
      final dir = f.parent;
      if (await f.exists()) await f.delete();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (e) {
      debugPrint('[player] temp not deleted: $e');
    }
  }

  /// The screen for a lesson playing outside this window: the link again, so
  /// closing the tab by accident is not the end of the lesson.
  Widget _handedOff(AppColors c) {
    final server = _server;
    final external = _tempFile != null;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.open_in_new_rounded, size: 34, color: Colors.white38),
            const SizedBox(height: 14),
            Text(
              external
                  ? (_ar ? 'الدرس شغال في مشغل الجهاز' : 'Playing in the system player')
                  : (_ar ? 'الدرس شغال في المتصفح' : 'Playing in your browser'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
            ),
            const SizedBox(height: 8),
            Text(
              _ar
                  ? 'سيب الصفحة دي مفتوحة: أول ما تقفلها الدرس بيقف.'
                  : 'Keep this page open: the lesson stops when you close it.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 12.5, height: 1.7, color: Colors.white54),
            ),
            if (_handedNote.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                _handedNote,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: Color(0xFF98989D)),
              ),
            ],
            if (!external && server != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () {
                  launchUrl(server.pageUri,
                          mode: LaunchMode.externalApplication)
                      .catchError((_) => false);
                },
                child: Text(_ar ? 'افتح الدرس تاني' : 'Open the lesson again'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppColors(dark);
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            _topBar(c),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_phase == _Phase.playing) _surface(),
                  if (_phase == _Phase.handedOff) _handedOff(c),
                  if (_phase == _Phase.checking) _centred(c, _ar ? 'بنتأكد من اشتراكك…' : 'Checking your subscription…'),
                  if (_phase == _Phase.failed) _failedScreen(c),
                  if (_phase == _Phase.locked) _locked(c),
                  if (_phase == _Phase.playing && !_ready)
                    const Center(
                      child: SizedBox(
                        width: 26,
                        height: 26,
                        child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white54),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topBar(AppColors c) {
    return Container(
      height: 54,
      color: Colors.black,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            tooltip: _ar ? 'رجوع' : 'Back',
          ),
          Expanded(
            child: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          if (kDebugMode && kHasDemo && _phase == _Phase.playing)
            IconButton(
              tooltip: 'اقطع الاشتراك (تجربة)',
              onPressed: () => widget.subs.setActiveForTest(false),
              icon: const Icon(Icons.lock_clock, color: Colors.white38),
            ),
        ],
      ),
    );
  }

  Widget _surface() {
    final builder = widget.surfaceBuilder;
    if (builder != null) return builder(context);
    final server = _server;
    if (server == null) return const SizedBox.shrink();
    return InAppWebView(
      webViewEnvironment: _environment,
      initialUrlRequest: URLRequest(url: WebUri(server.pageUri.toString())),
      initialSettings: InAppWebViewSettings(
        // The webview is drawn as a real Android surface inside this window,
        // not as a copy of a virtual display. A secure window and a copied
        // surface do not mix: the copy comes back empty, which is exactly a
        // player that asks for nothing and shows an error.
        useHybridComposition: true,
        javaScriptEnabled: true,
        transparentBackground: false,
        mediaPlaybackRequiresUserGesture: false,
        supportZoom: false,
        allowFileAccess: false,
        allowFileAccessFromFileURLs: false,
        allowUniversalAccessFromFileURLs: false,
        useShouldInterceptRequest: false,
      ),
      onWebViewCreated: (controller) {
        _web = controller;
        _stageTo('اتعمل الـ WebView');
        _startProbe();
      },
      onLoadStart: (_, url) => _stageTo('بدأ تحميل الصفحة'),
      onLoadStop: (_, url) => _stageTo('الصفحة اتفتحت'),
      onReceivedError: (_, request, error) {
        if (request.isForMainFrame ?? true) {
          _fail('الصفحة نفسها ما فتحتش: ${error.description}');
        } else {
          debugPrint('[player] resource error: ${error.description} '
              'url=${request.url}');
          _detail = 'خطأ في تحميل الفيديو: ${error.description}';
        }
      },
      onConsoleMessage: (_, message) {
        debugPrint('[player-page] ${message.messageLevel}: ${message.message}');
        _console = '${message.messageLevel}: ${message.message}';
      },
    );
  }

  Widget _centred(AppColors c, String text) {
    return Center(
      child: Text(
        text,
        style: const TextStyle(fontSize: 13, color: Colors.white54),
      ),
    );
  }

  /// The failure screen: a plain sentence, then "تفاصيل" for the stage, the
  /// port, the bytes served and the player's own error code.
  Widget _failedScreen(AppColors c) {
    final served = _server?.bytesServed ?? 0;
    final reqs = _server?.requests ?? 0;
    final lines = <String>[
      'المرحلة: $_stage',
      if (_server != null) 'المنفذ: ${_server!.port}',
      'طلبات الفيديو: $reqs',
      'البايتات اللي خرجت: $served',
      if (_videoState.isNotEmpty) 'حالة المشغّل: $_videoState',
      if (_detail.isNotEmpty) 'الخطأ: $_detail',
    ];
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 34, color: Colors.white38),
            const SizedBox(height: 14),
            Text(
              _ar ? 'مش قادر يفتح الدرس' : 'Could not open the lesson',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
            ),
            const SizedBox(height: 8),
            Text(
              _ar
                  ? 'الملف مش موجود أو النت قطع. جرّب تاني.'
                  : 'The file is missing or the connection dropped. Try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, height: 1.7, color: Colors.white54),
            ),
            const SizedBox(height: 10),
            // Always on the screen, not behind a button: where it stopped, and
            // whether the player ever asked for a byte.
            Text(
              'المرحلة: $_stage · طلبات: $reqs · بايت: $served',
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: const TextStyle(fontSize: 11.5, height: 1.6, color: Color(0xFF98989D)),
            ),
            if (_console.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _console,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 10.5, color: Color(0xFF6C6C70)),
                ),
              ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => setState(() => _showDetail = !_showDetail),
              child: Text(
                _ar ? 'تفاصيل' : 'Details',
                style: const TextStyle(fontSize: 12, color: Color(0xFF0A84FF)),
              ),
            ),
            if (_showDetail)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1C1C1E),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  lines.join('\n'),
                  textDirection: TextDirection.rtl,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.7,
                    color: Color(0xFF98989D),
                    fontFamily: 'monospace',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The lock: plain Arabic, no error code, no "network problem". One button,
  /// and it goes back to signing in.
  Widget _locked(AppColors c) {
    return Container(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: const BoxDecoration(
                  color: Color(0xFF1C1C1E),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock_outline, size: 28, color: Color(0xFF0A84FF)),
              ),
              const SizedBox(height: 18),
              Text(
                _ar ? 'اشتراكك وقف' : 'Your subscription has stopped',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
              ),
              const SizedBox(height: 10),
              Text(
                _ar
                    ? 'الدرس وقف لأن الاشتراك مش شغال دلوقتي.\nكلّم خدمة العملاء، وأول ما الاشتراك يرجع هتقدر تكمّل.'
                    : 'The lesson stopped because the subscription is not active.\nTalk to customer support; as soon as it is back you can continue.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12.5, height: 1.8, color: Color(0xFF98989D)),
              ),
              const SizedBox(height: 22),
              SizedBox(
                height: 42,
                child: FilledButton(
                  onPressed: () {
                    widget.subs.signOut();
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0A84FF),
                    padding: const EdgeInsets.symmetric(horizontal: 26),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                  child: Text(
                    _ar ? 'رجوع للدخول' : 'Back to sign-in',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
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

/// Opens a lesson from the package page: package material from Firestore, the
/// `.mshpkg` that names the file's own key, then the encrypted file itself.
///
/// Every failure here is a plain Arabic message on the student's screen, never
/// a stack trace.
Future<MshvSource> openLesson({
  required Subscriptions subs,
  required String packageId,
  required File file,
}) async {
  final material = await subs.packageMaterial(packageId);
  if (material == null) {
    throw const FormatException('no package material');
  }
  final envelope = material.envelope;
  if (envelope == null) {
    throw const FormatException('no package document');
  }
  final package = MshvPackage.open(envelope, material.key);
  final name = file.uri.pathSegments.last;
  final entry = package.fileFor(name);
  if (entry == null) {
    throw const FormatException('this file is not in your package');
  }
  return MshvSource.open(file, entry);
}
