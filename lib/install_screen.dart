import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'window_fullscreen.dart';

/// The Windows install screen he chose (design 6): the whole screen is the
/// app's navy, one arc turns around the app's own mark, and there is nothing
/// to press and nothing to read but one sentence.
///
/// There is no percentage anywhere, on purpose. The download could be counted,
/// but Windows' own installer reports no progress at all, so a number here
/// would be invented for the half of the job that cannot be measured. A turn
/// that never stops says "working" without ever lying about how far along it
/// is.
class InstallScreen extends StatefulWidget {
  const InstallScreen({
    super.key,
    required this.ar,
    required this.from,
    required this.to,
  });

  /// The language the app is in. The screen follows it, never both at once.
  final bool ar;
  final String from;
  final String to;

  @override
  State<InstallScreen> createState() => _InstallScreenState();
}

class _InstallScreenState extends State<InstallScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  )..repeat();

  @override
  void initState() {
    super.initState();
    // The whole screen is the message, so the window gives up its frame for as
    // long as this is up. Whoever closes this screen puts it back.
    WindowFullscreen.set(true);
  }

  @override
  void dispose() {
    _turn.dispose();
    WindowFullscreen.set(false);
    super.dispose();
  }

  String get _title => widget.ar ? 'بيتثبّت دلوقتي' : 'Installing now';
  String get _lead => widget.ar
      ? 'التحميل خلص، وبيتم تثبيت النسخة الجديدة على الجهاز.'
      : 'The download is done. The new version is being installed on this PC.';
  String get _foot => widget.ar
      ? 'البرنامج هيقفل لوحده ويفتح على النسخة الجديدة.'
      : 'The app closes by itself and opens on the new version.';

  @override
  Widget build(BuildContext context) {
    // The window is full screen on his PC, but the same screen has to survive a
    // smaller one without overflowing, so every size follows the height.
    final height = MediaQuery.sizeOf(context).height;
    final s = (height / 900).clamp(0.66, 1.2);

    return Scaffold(
      backgroundColor: const Color(0xFF050B14),
      body: PopScope(
        canPop: false,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF050B14), Color(0xFF0B2240), Color(0xFF123C6E)],
              stops: [0.0, 0.55, 1.0],
            ),
          ),
          child: SizedBox.expand(
            child: Stack(
              children: [
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _Spinner(turn: _turn, size: 280 * s),
                      SizedBox(height: 40 * s),
                      Text(
                        _title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'SFArabic',
                          fontSize: 40 * s,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.25,
                        ),
                      ),
                      SizedBox(height: 14 * s),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: 560 * s),
                        child: Text(
                          _lead,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'SFArabic',
                            fontSize: 16 * s,
                            height: 1.75,
                            color: Colors.white.withValues(alpha: 0.65),
                          ),
                        ),
                      ),
                      SizedBox(height: 22 * s),
                      // Both versions read left to right whatever the app's
                      // language is: they are numbers, not words.
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          '${widget.from}   →   ${widget.to}',
                          style: TextStyle(
                            fontFamily: 'SFArabic',
                            fontSize: 13 * s,
                            letterSpacing: 0.8,
                            color: Colors.white.withValues(alpha: 0.42),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 46 * s,
                  child: Text(
                    _foot,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'SFArabic',
                      fontSize: 13.5 * s,
                      color: Colors.white.withValues(alpha: 0.36),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The turning arc: a hairline track, one bright arc over it, and a soft glow
/// under the arc so it reads as motion and not as a ring that is standing
/// still.
class _Spinner extends StatelessWidget {
  const _Spinner({required this.turn, required this.size});

  final Animation<double> turn;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: turn,
            builder: (context, child) => Transform.rotate(
              angle: turn.value * 2 * math.pi,
              child: child,
            ),
            child: CustomPaint(
              size: Size(size, size),
              painter: _ArcPainter(),
            ),
          ),
          Container(
            width: size * 0.386,
            height: size * 0.386,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(size * 0.114),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000D1F),
                  blurRadius: 44,
                  offset: Offset(0, 18),
                ),
              ],
            ),
            padding: EdgeInsets.all(size * 0.078),
            child: Image.asset('assets/logo.png'),
          ),
        ],
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  static const Color _arc = Color(0xFF7FC0FF);

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - size.width * 0.014;
    final rect = Rect.fromCircle(center: centre, radius: radius);

    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.0054
        ..color = Colors.white.withValues(alpha: 0.12),
    );

    // One arc of about 110 degrees, with a wider blurred copy behind it.
    const start = -math.pi / 2;
    const sweep = 1.92;
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.026
        ..strokeCap = StrokeCap.round
        ..color = _arc.withValues(alpha: 0.20)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.036),
    );
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.0107
        ..strokeCap = StrokeCap.round
        ..color = _arc,
    );
  }

  @override
  bool shouldRepaint(covariant _ArcPainter oldDelegate) => false;
}

/// Puts the screen up and hands back the one thing that can close it. The
/// screen has no buttons: the update itself is what ends it.
class InstallScreenHandle {
  InstallScreenHandle(this._navigator);

  final NavigatorState _navigator;
  bool _closed = false;

  void close() {
    if (_closed) return;
    _closed = true;
    if (_navigator.mounted) _navigator.pop();
  }
}

Future<InstallScreenHandle> showInstallScreen(
  BuildContext context, {
  required bool ar,
  required String from,
  required String to,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(navigator.push(PageRouteBuilder<void>(
    opaque: true,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, __, ___) => InstallScreen(ar: ar, from: from, to: to),
  )));
  return InstallScreenHandle(navigator);
}

/// Inno cannot overwrite a file the app is still running, so it renames those
/// files to "*.tmp" and schedules them for deletion at the next restart. This
/// removes them the first time the new build opens, so the folder does not
/// collect them for anyone who never restarts.
Future<void> cleanInstallLeftovers() async {
  if (!Platform.isWindows) return;
  try {
    final dir = File(Platform.resolvedExecutable).parent;
    for (final entry in dir.listSync()) {
      if (entry is File && entry.path.toLowerCase().endsWith('.tmp')) {
        try {
          entry.deleteSync();
        } catch (_) {}
      }
    }
  } catch (_) {}
}
