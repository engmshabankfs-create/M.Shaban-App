import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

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

enum _Phase { checking, playing, locked, failed }

class _PlayerPageState extends State<PlayerPage> {
  _Phase _phase = _Phase.checking;
  VideoServer? _server;
  WebViewEnvironment? _environment;
  bool _ready = false;

  bool get _ar => widget.ar;

  @override
  void initState() {
    super.initState();
    widget.subs.addListener(_onSubs);
    _begin();
  }

  @override
  void dispose() {
    widget.subs.removeListener(_onSubs);
    VideoServer.stop();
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
    await VideoServer.stop();
    _server = null;
    if (!mounted) return;
    setState(() {
      _phase = _Phase.locked;
      _ready = false;
    });
  }

  Future<void> _begin() async {
    // The check before the first byte. A stale session that lost its
    // subscription never reaches the key, let alone the video.
    final live = await widget.subs.refresh();
    if (!mounted) return;
    if (!live) {
      await _lock();
      return;
    }
    try {
      final source = await widget.open();
      final server = await VideoServer.start(source);
      if (!mounted) {
        await VideoServer.stop();
        return;
      }
      _server = server;
      setState(() {
        _phase = _Phase.playing;
        // The harness draws the surface itself, so there is no webview to wait
        // for; in the app the spinner stays until it is created.
        _ready = widget.surfaceBuilder != null;
      });
    } on PackageForbidden {
      // The rules said no: that is a revoked subscription, and it looks
      // exactly like one.
      await _lock();
    } catch (_) {
      if (!mounted) return;
      setState(() => _phase = _Phase.failed);
    }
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
                  if (_phase == _Phase.checking) _centred(c, _ar ? 'بنتأكد من اشتراكك…' : 'Checking your subscription…'),
                  if (_phase == _Phase.failed)
                    _message(
                      c,
                      icon: Icons.error_outline,
                      title: _ar ? 'مش قادر يفتح الدرس' : 'Could not open the lesson',
                      body: _ar
                          ? 'الملف مش موجود أو النت قطع. جرّب تاني.'
                          : 'The file is missing or the connection dropped. Try again.',
                    ),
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
        javaScriptEnabled: true,
        transparentBackground: false,
        mediaPlaybackRequiresUserGesture: false,
        supportZoom: false,
        allowFileAccess: false,
        allowFileAccessFromFileURLs: false,
        allowUniversalAccessFromFileURLs: false,
        useShouldInterceptRequest: false,
      ),
      onWebViewCreated: (_) async {
        if (defaultTargetPlatform == TargetPlatform.windows) {
          try {
            _environment = await WebViewEnvironment.create();
          } catch (_) {}
        }
        if (mounted) setState(() => _ready = true);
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

  Widget _message(
    AppColors c, {
    required IconData icon,
    required String title,
    required String body,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 34, color: Colors.white38),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, height: 1.7, color: Colors.white54),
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
                    ? 'الدرس وقف لأن الاشتراك مش شغال دلوقتي.\nكلّم المهندس محمد، وأول ما الاشتراك يرجع هتقدر تكمّل.'
                    : 'The lesson stopped because the subscription is not active.\nTalk to Eng. Mohamed; as soon as it is back you can continue.',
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
