import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import 'capture_guard.dart';
import 'demo_lesson.dart';
import 'lesson_position.dart';
import 'lesson_sweep.dart';
import 'mshv.dart';
import 'subscriptions.dart';
import 'theme.dart';
import 'window_fullscreen.dart';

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
/// Whether the lesson may keep playing right now: the account is on and its
/// term has not run out.
///
/// Read from the state the app already holds, so a term that ends in the middle
/// of a lesson is noticed on the spot, without waiting for a network read. A
/// check that fails because the connection dropped changes nothing here: the
/// stored state stands, and a subscriber in good standing is never interrupted
/// by bad signal.
bool lessonMayPlay(Subscriptions subs) => subs.me?.open ?? false;

class PlayerPage extends StatefulWidget {
  const PlayerPage({
    super.key,
    required this.subs,
    required this.title,
    required this.open,
    this.ar = true,
    this.lessonKey,
    this.resumeAt = 0,
    this.surfaceBuilder,
  });

  final Subscriptions subs;
  final String title;

  /// Opens the encrypted file for this lesson. Called only after the check.
  final Future<MshvSource> Function() open;

  final bool ar;

  /// Which lesson this is, for the place it was left at. It names the file, not
  /// the student: the same lesson opened again is the same lesson. Without it
  /// the title stands in, so a caller that has not been updated still resumes
  /// within the course it belongs to.
  final String? lessonKey;

  /// The second this lesson opens on, read by whoever opens the player. It is
  /// handed in rather than read here, so the player itself never waits on the
  /// disk before it shows a frame.
  final int resumeAt;

  /// Test only: the harness has no webview, so it draws the video surface
  /// itself. In the app this is null and the webview is used.
  final WidgetBuilder? surfaceBuilder;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

enum _Phase { checking, playing, locked, failed }

class _PlayerPageState extends State<PlayerPage> with WidgetsBindingObserver {
  _Phase _phase = _Phase.checking;
  VideoServer? _server;

  /// Watches the term while the lesson plays. The subscription document is
  /// re-read on its own five-minute beat (Subscriptions.startWatch); this is
  /// the free half: the date the app already holds, read every half minute, so
  /// a term that ends at 21:00 stops a lesson at 21:00 rather than whenever
  /// the next read lands.
  Timer? _expiry;
  WebViewEnvironment? _environment;
  InAppWebViewController? _web;

  /// The speed he last picked, kept for the whole run of the app: the page is
  /// built again for every lesson, and a student who watches at 2x wants the
  /// next lesson at 2x too. It is not written to disk - it is a thing he is
  /// doing now, not a setting he made.
  static double _rate = 1;

  /// True while the lesson fills the screen: the app's own bar goes, and the
  /// window (Windows) or the system bars (a phone) follow.
  bool _fullscreen = false;

  /// Windows only: WebView2 is missing or unusable, so the lesson cannot play
  /// here at all. The screen says so, and offers the download only when the
  /// runtime is really absent - a folder it cannot write to is not a download.
  bool _needsWebView2 = false;
  bool _webView2Missing = false;

  /// True once the video element has data: the spinner is only dismissed then,
  /// never just because a webview object exists.
  bool _ready = false;

  /// Where the opening got to, in plain words. Shown on the failure screen
  /// behind "تفاصيل" so a stuck lesson is never a silent spinner again.
  String _stage = 'بدء';
  String _detail = '';

  /// What the failure screen says above the details: the check's own sentence
  /// when there is one, the plain one otherwise.
  String _headline = '';
  bool _showDetail = false;
  Timer? _guard;
  Timer? _probe;
  String _videoState = '';

  /// The last line the player page logged, kept so a script error shows on the
  /// failure screen instead of only in a debug console nobody is watching.
  String _console = '';

  bool get _ar => widget.ar;

  /// A URL with the lesson's token taken out. The token is what opens the
  /// video; a log line is not a place to leave it.
  String _noToken(Object? url) {
    final text = '$url';
    final token = _server?.token ?? '';
    return token.isEmpty ? text : text.replaceAll(token, '***');
  }

  /// The name this lesson's place is kept under.
  String get _lesson => widget.lessonKey ?? widget.title;


  /// How long the page gets to put a frame of video on screen before the
  /// player gives up and says so.
  static const Duration _loadLimit = Duration(seconds: 20);

  void _stageTo(String s) {
    _stage = s;
    // The platform console gets every stage, on every platform. Neither the
    // token nor the port goes in the log: the token is the only thing that
    // opens the lesson, and a log is a file that gets shared.
    debugPrint('[player] stage="$s" '
        'requests=${_server?.requests} bytes=${_server?.bytesServed}');
    if (mounted) setState(() {});
  }

  void _fail(String why, {String? headline}) {
    _guard?.cancel();
    _probe?.cancel();
    _detail = why;
    _headline =
        headline ?? (_ar ? 'مش قادر يفتح الدرس' : 'Could not open the lesson');
    debugPrint('[player] FAILED at "$_stage": $why '
        '(requests=${_server?.requests} '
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
    _expiry?.cancel();
    _expiry = null;
    widget.subs.stopWatch();
    widget.subs.removeListener(_onSubs);
    _guard?.cancel();
    _probe?.cancel();
    VideoServer.stop();
    // Whatever way he leaves the player, the screen and the window go back to
    // how they were: a lesson that ends in a borderless window is a bug.
    if (Platform.isAndroid) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    WindowFullscreen.restore();
    unawaited(_wipeWebView());
    unawaited(releaseCaptureAfterPlayer());
    super.dispose();
  }

  void _onSubs() {
    if (!mounted) return;
    // The term counts as much as the flag: an account whose last day has passed
    // is closed, whatever `active` still says.
    if (!lessonMayPlay(widget.subs) && _phase != _Phase.locked) {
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

  /// Nothing of the lesson stays behind: the page's cache is cleared, and the
  /// WebView2 folders - where Chromium writes the media it plays - are
  /// deleted. A folder a live process still holds is left to the sweep at the
  /// next start.
  Future<void> _wipeWebView() async {
    final web = _web;
    _web = null;
    try {
      await web?.clearCache();
    } catch (e) {
      debugPrint('[player] cache not cleared: $e');
    }
    if (!Platform.isWindows) return;
    for (final path in webView2Folders()) {
      try {
        final dir = Directory(path);
        if (await dir.exists()) await dir.delete(recursive: true);
        debugPrint('[player] wiped $path');
      } catch (e) {
        debugPrint('[player] webview folder not wiped: $path ($e)');
      }
    }
  }

  Future<void> _begin() async {
    // A retry starts clean: the missing-component note belongs to one attempt.
    _needsWebView2 = false;
    _webView2Missing = false;
    // The lesson is the one thing in this app that may not be captured, so the
    // lock goes on here - before the server starts and before a byte of video
    // exists - and comes off in dispose, after the screen behind has painted.
    await lockCaptureForPlayer();
    _expiry ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (_phase == _Phase.playing && !lessonMayPlay(widget.subs)) _lock();
    });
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
          // WebView2 cannot run here. There is no second road: the lesson plays
          // in this window or it does not play, because a copy outside it is a
          // lesson that can be taken. The screen says what to install.
          await source.close();
          // Only a missing runtime gets the download: a folder it cannot
          // write to is a permissions problem, and its own line says so.
          _needsWebView2 = _webView2Missing;
          _fail(_detail);
          return;
        }
        _environment = env;
      }
      _stageTo('تشغيل السيرفر الداخلي');
      final server = await VideoServer.start(
        source,
        // Where he stopped last time, handed in by the screen that opened this
        // lesson. The page seeks there on its metadata event, before the first
        // frame is shown, so there is no jump to see.
        resumeAt: widget.resumeAt,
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
    } on SubError catch (e) {
      // The reason the check gave, in his own words: no connection for four
      // days is a sentence about the connection, not a broken player.
      _fail(e.ar, headline: e.ar);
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
      _webView2Missing = true;
      _detail = 'مشغّل الويب WebView2 مش متاح على الجهاز — نزّله مرة واحدة من '
          'go.microsoft.com/fwlink/p/?LinkId=2124703 وبعدها الدرس يفتح جوه التطبيق';
      debugPrint('[player] $_detail');
      return null;
    }
    debugPrint('[player] WebView2 runtime $version');
    final folders = webView2Folders();
    Object? last;
    for (final folder in folders) {
      try {
        _stageTo('تجهيز WebView2');
        final dir = Directory(folder);
        if (!await dir.exists()) await dir.create(recursive: true);
        final env = await WebViewEnvironment.create(
          settings: WebViewEnvironmentSettings(
            userDataFolder: folder,
            // Chromium's own switches, since WebView2 ignores the settings
            // above: a one-byte disk cache and a one-byte media cache mean the
            // lesson is never held on the disk in the first place.
            // The third switch is why the lesson starts by itself: WebView2
            // refuses to play a video with sound until something in the page
            // is clicked, and the click that opened the lesson happened in the
            // file dialog, outside the page. The app is playing the file the
            // student just chose, so the policy is off for this window only.
            additionalBrowserArguments:
                '--disk-cache-size=1 --media-cache-size=1 '
                '--autoplay-policy=no-user-gesture-required',
          ),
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
        _fail(
            'المشغّل طلب الفيديو ولا مرة — الصفحة نفسها ما وصلتش (WebView2 أو المنفذ)');
      } else if (served == 0) {
        _fail('المشغّل طلب الفيديو لكن ولا بايت خرج من السيرفر');
      } else {
        _fail(
            'الفيديو اتحمّل $served بايت لكن المشغّل ما شغّلهوش: $_videoState');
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

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppColors(dark);
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            if (!_fullscreen) _topBar(c),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_phase == _Phase.playing) _surface(),
                  if (_phase == _Phase.checking)
                    _centred(
                        c,
                        _ar
                            ? 'بنتأكد من اشتراكك…'
                            : 'Checking your subscription…'),
                  if (_phase == _Phase.failed) _failedScreen(c),
                  if (_phase == _Phase.locked) _locked(c),
                  if (_phase == _Phase.playing && !_ready)
                    const Center(
                      child: SizedBox(
                        width: 26,
                        height: 26,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.4, color: Colors.white54),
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

  /// Puts the lesson on the whole screen, or takes it back.
  void _setFullscreen(bool on) {
    if (!mounted || on == _fullscreen) return;
    setState(() => _fullscreen = on);
    // A phone: the status and navigation bars go, and the lesson keeps the
    // screen to itself until the same button is pressed again.
    if (Platform.isAndroid) {
      SystemChrome.setEnabledSystemUIMode(
        on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    }
    // Windows: the window itself loses its frame and covers the screen.
    WindowFullscreen.set(on);
    // The page holds the same state, so it has to hear when the app is the one
    // that changed it - otherwise its next press asks for the state it is
    // already in and nothing happens.
    _web?.evaluateJavascript(source: 'window.__msFullscreen = $on;');
  }

  Widget _topBar(AppColors c) {
    return Container(
      height: 54,
      color: Colors.black,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      // Back at the far left in Arabic, the far right in English.
      child: Row(
        textDirection: _ar ? TextDirection.ltr : TextDirection.rtl,
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(
              _ar ? Icons.arrow_back : Icons.arrow_forward,
              color: Colors.white,
            ),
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
        // Nothing of the lesson may outlive the window: no disk cache, and a
        // private session on the platforms that honour it. Windows ignores
        // these three and is handled by the cache wipe and the folder sweep.
        incognito: true,
        cacheEnabled: false,
        cacheMode: CacheMode.LOAD_NO_CACHE,
      ),
      initialUserScripts: UnmodifiableListView<UserScript>([
        // Before the player's own script, so its first paint shows the right
        // speed instead of lighting 1x and then jumping.
        UserScript(
          source: 'window.__msRate = $_rate;',
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
      ]),
      onWebViewCreated: (controller) {
        _web = controller;
        // The page's fullscreen button asks the app, on both platforms: the
        // window on Windows, the system bars on a phone. The webview's own
        // requestFullscreen() is kept on the page only as the fallback for a
        // host that answers nothing.
        // The page tells the app which speed it is playing at, so the next
        // lesson opens on the same one.
        controller.addJavaScriptHandler(
          handlerName: 'msRate',
          callback: (args) {
            final r = args.isNotEmpty ? double.tryParse('${args.first}') : null;
            if (r != null && r >= 0.5 && r <= 3) _rate = r;
            return true;
          },
        );
        // The page says where the lesson has got to: every five seconds while
        // it plays, and at once on a pause or at the end. Kept here, on this
        // machine, so the next opening of the same lesson carries on.
        controller.addJavaScriptHandler(
          handlerName: 'msPos',
          callback: (args) {
            final at = args.isNotEmpty ? double.tryParse('${args.first}') : null;
            final total = args.length > 1 ? double.tryParse('${args[1]}') : null;
            if (at != null) {
              unawaited(LessonPosition.save(
                  lesson: _lesson, seconds: at, duration: total ?? 0));
            }
            return true;
          },
        );
        controller.addJavaScriptHandler(
          handlerName: 'msFullscreen',
          callback: (args) {
            final on =
                args.isNotEmpty && (args.first == true || args.first == 'true');
            _setFullscreen(on);
            return true;
          },
        );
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
              'url=${_noToken(request.url)}');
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
              _headline.isEmpty
                  ? (_ar ? 'مش قادر يفتح الدرس' : 'Could not open the lesson')
                  : _headline,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Colors.white),
            ),
            const SizedBox(height: 8),
            Text(
              _needsWebView2
                  ? (_ar
                      ? 'الدرس بيشتغل جوه التطبيق بمكوّن من مايكروسوفت اسمه '
                          'WebView2، ومش موجود على الجهاز ده. نزّله مرة واحدة '
                          'وحجمه صغير، وبعدها الدرس يفتح عادي.'
                      : 'Lessons play inside the app with a Microsoft component '
                          'called WebView2, and it is not on this machine. '
                          'Install it once and the lesson opens.')
                  : (_ar
                      ? 'الملف مش موجود أو النت قطع. جرّب تاني.'
                      : 'The file is missing or the connection dropped. Try again.'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 12.5, height: 1.7, color: Colors.white54),
            ),
            if (_needsWebView2) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => launchUrl(
                  Uri.parse(
                      'https://go.microsoft.com/fwlink/p/?LinkId=2124703'),
                  mode: LaunchMode.externalApplication,
                ).catchError((_) => false),
                child: Text(
                  _ar
                      ? 'نزّل WebView2 من مايكروسوفت'
                      : 'Download WebView2 from Microsoft',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ],
            const SizedBox(height: 10),
            // Always on the screen, not behind a button: where it stopped, and
            // whether the player ever asked for a byte.
            Text(
              'المرحلة: $_stage · طلبات: $reqs · بايت: $served',
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: const TextStyle(
                  fontSize: 11.5, height: 1.6, color: Color(0xFF98989D)),
            ),
            if (_console.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _console,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  style:
                      const TextStyle(fontSize: 10.5, color: Color(0xFF6C6C70)),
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
                child: const Icon(Icons.lock_outline,
                    size: 28, color: Color(0xFF0A84FF)),
              ),
              const SizedBox(height: 18),
              Text(
                _ar ? 'اشتراكك وقف' : 'Your subscription has stopped',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Colors.white),
              ),
              const SizedBox(height: 10),
              Text(
                _ar
                    ? 'الدرس وقف لأن الاشتراك مش شغال دلوقتي.\nكلّم خدمة العملاء، وأول ما الاشتراك يرجع هتقدر تكمّل.'
                    : 'The lesson stopped because the subscription is not active.\nTalk to customer support; as soon as it is back you can continue.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 12.5, height: 1.8, color: Color(0xFF98989D)),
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
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11)),
                  ),
                  child: Text(
                    _ar ? 'رجوع للدخول' : 'Back to sign-in',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800),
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
