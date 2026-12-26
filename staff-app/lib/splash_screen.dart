import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

/// The opening screen: the mark, then his photo inside the same circle, then
/// the name wiping in, then the small badge. The staff app's copy of the
/// student app's opening (lib/splash_screen.dart there): the same images, the
/// same 3 seconds, the same phases - it sits over the page while it loads.
///
/// Everything is decoded once into `ui.Image` objects before the first frame,
/// and the whole opening is painted by one painter that repaints with the
/// animation itself. No widget is rebuilt per frame, no picture is decoded
/// while the animation runs, and the circular masks are baked into the images
/// once instead of being clipped again on every frame. That is what the
/// stutter on a modest GPU came from.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.onDone});

  final VoidCallback? onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _total = Duration(milliseconds: 3000);

  // Proportions measured from the lockup itself, so the opening is the lockup
  // growing rather than a different drawing of it.
  static const double _nameHeight = 84;
  static const double _circle = _nameHeight * 1.078;
  static const double _gap = _nameHeight * 0.11;
  static const double _badge = _circle * 0.22;

  late final AnimationController _c =
      AnimationController(vsync: this, duration: _total);

  bool _ready = false;
  bool _dark = false;
  bool _started = false;

  ui.Image? _mark;
  ui.Image? _photo;
  ui.Image? _badgeArt;
  ui.Image? _name;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onDone?.call();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _dark = Theme.of(context).brightness == Brightness.dark;
    if (_started) return;
    _started = true;
    _prepare();
  }

  /// Decodes everything the opening draws, once, at the size the phone draws
  /// it. A fixed 256 was a guess: on a 3x phone the circle is 272 device
  /// pixels, so the mark and the photo were both resampled up on every frame,
  /// which is a blur and a cost at once.
  Future<void> _prepare() async {
    try {
      final logoPath = _dark ? 'assets/intro/logo_dark.png' : 'assets/intro/logo.png';
      final namePath =
          _dark ? 'assets/intro/intro_name_dark.png' : 'assets/intro/intro_name.png';
      final dpr = MediaQuery.of(context).devicePixelRatio;
      // The circle is drawn at its largest just after the mark fades out, so
      // that is the size the picture has to have.
      final side = (_circle * dpr).ceil().clamp(96, 1024).toInt();
      final badgeSide = (_badge * dpr).ceil().clamp(48, 512).toInt();
      final logoRaw = await _decode(logoPath, side);
      final photoRaw = await _decode('assets/intro/portrait.jpg', side);
      final badgeRaw = await _decode(logoPath, badgeSide);
      final nameRaw = await _decode(namePath, (_nameWidth * dpr).ceil().clamp(200, 2048).toInt());
      _mark = await _round(logoRaw, side);
      _photo = await _round(photoRaw, side);
      _badgeArt = await _round(badgeRaw, badgeSide);
      _name = nameRaw;
      logoRaw.dispose();
      photoRaw.dispose();
      badgeRaw.dispose();
    } catch (_) {
      // A picture that will not decode must not hold the app shut.
    }
    if (!mounted) return;
    setState(() => _ready = true);
    // The controller used to start in the same breath as the setState, so the
    // first painted frame was already a frame or two into the opening: the
    // mark appeared mid-fade and the first move was a jump. It starts after
    // the frame that first draws it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _c.forward();
    });
  }

  static Future<ui.Image> _decode(String asset, int target) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: target,
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  /// The image, cropped to a circle, once. Drawing a ClipOval every frame is
  /// a layer per frame; this is a layer per opening.
  static Future<ui.Image> _round(ui.Image src, int size) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final dst = Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble());
    canvas.clipPath(Path()..addOval(dst));
    final srcRect = _coverRect(src, size.toDouble(), size.toDouble());
    canvas.drawImageRect(
      src,
      srcRect,
      dst,
      Paint()..filterQuality = FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    final out = await picture.toImage(size, size);
    picture.dispose();
    return out;
  }

  /// The source rectangle that fills a square of [w]x[h] without distortion.
  static Rect _coverRect(ui.Image image, double w, double h) {
    final iw = image.width.toDouble();
    final ih = image.height.toDouble();
    final scale = (w / iw) > (h / ih) ? (w / iw) : (h / ih);
    final sw = w / scale;
    final sh = h / scale;
    return Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh);
  }

  @override
  void dispose() {
    _c.dispose();
    _mark?.dispose();
    _photo?.dispose();
    _badgeArt?.dispose();
    _name?.dispose();
    super.dispose();
  }

  double get _nameWidth => _nameHeight * (_dark ? 2.599 : 2.645);

  @override
  Widget build(BuildContext context) {
    final background =
        _dark ? const Color(0xFF000000) : const Color(0xFFFAFAFB);
    final ring = _dark ? const Color(0xFF3A3A3C) : const Color(0xFF0B2D5B);
    return Scaffold(
      backgroundColor: background,
      body: !_ready
          ? const SizedBox.expand()
          : RepaintBoundary(
              child: CustomPaint(
                // The picture changes on every frame, so the raster cache
                // would spend the opening rebuilding a layer it can never
                // reuse.
                willChange: true,
                painter: _IntroPainter(
                  controller: _c,
                  mark: _mark,
                  photo: _photo,
                  badge: _badgeArt,
                  name: _name,
                  dark: _dark,
                  ring: ring,
                  nameWidth: _nameWidth,
                ),
                child: const SizedBox.expand(),
              ),
            ),
    );
  }
}

/// Draws the whole opening from the pre-decoded images, repainting off the
/// controller itself.
class _IntroPainter extends CustomPainter {
  _IntroPainter({
    required this.controller,
    required this.mark,
    required this.photo,
    required this.badge,
    required this.name,
    required this.dark,
    required this.ring,
    required this.nameWidth,
  }) : super(repaint: controller);

  final AnimationController controller;
  final ui.Image? mark;
  final ui.Image? photo;
  final ui.Image? badge;
  final ui.Image? name;
  final bool dark;
  final Color ring;
  final double nameWidth;

  static double _span(double t, double a, double b) {
    if (t <= a) return 0;
    if (t >= b) return 1;
    final x = (t - a) / (b - a);
    // easeInOut, the curve the intervals used
    return x < 0.5 ? 2 * x * x : 1 - ((-2 * x + 2) * (-2 * x + 2)) / 2;
  }

  // One paint for every image in the opening. It was made per draw, five times
  // a frame, with a medium filter: the images are decoded at the size they are
  // drawn now, so bilinear is the same picture at a fraction of the cost.
  final Paint _ink = Paint()..filterQuality = FilterQuality.low;

  Paint _image(double opacity) => _ink
    ..color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final t = controller.value;
    final markIn = _span(t, 0.0, 0.20);
    final markOut = _span(t, 0.20, 0.45);
    final photoIn = _span(t, 0.20, 0.30);
    final grow = _span(t, 0.20, 0.45);
    final reveal = _span(t, 0.45, 0.70);
    final badgeIn = _span(t, 0.70, 0.82);

    const circle = _SplashScreenState._circle;
    const gap = _SplashScreenState._gap;
    const badgeSize = _SplashScreenState._badge;
    const nameHeight = _SplashScreenState._nameHeight;

    final total = circle + gap + nameWidth;
    final left = (size.width - total) / 2 + (nameWidth + gap) * (1 - reveal) / 2;
    final top = (size.height - circle) / 2;
    final center = Offset(left + circle / 2, top + circle / 2);

    // The mark, alone in the middle at first.
    final markOpacity = (markIn * (1 - markOut)).clamp(0.0, 1.0);
    final img = mark;
    if (img != null && markOpacity > 0.002) {
      final side = circle * (0.85 + 0.15 * markIn);
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(center: center, width: side, height: side),
        _image(markOpacity),
      );
    }

    // His photo, growing inside the same circle.
    final ph = photo;
    if (ph != null && photoIn > 0.002) {
      final side = circle * (0.45 + 0.55 * grow);
      canvas.drawImageRect(
        ph,
        Rect.fromLTWH(0, 0, ph.width.toDouble(), ph.height.toDouble()),
        Rect.fromCenter(center: center, width: side, height: side),
        _image(photoIn),
      );
    }

    // The ring is there the whole time.
    canvas.drawCircle(
      center,
      circle / 2 - 0.65,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = ring,
    );

    // The small mark on the lower right, over the photo.
    final bd = badge;
    if (bd != null && badgeIn > 0.002) {
      final badgeCenter = Offset(
        left + circle - badgeSize / 2 + badgeSize * 0.22,
        top + circle - badgeSize / 2 + badgeSize * 0.22,
      );
      final side = badgeSize * (0.6 + 0.4 * badgeIn);
      final fill = dark ? const Color(0xFF1C1C1E) : Colors.white;
      final edge = dark
          ? Colors.white.withValues(alpha: 0.16)
          : Colors.black.withValues(alpha: 0.08);
      canvas.drawCircle(
        badgeCenter,
        side / 2,
        Paint()..color = fill.withValues(alpha: badgeIn),
      );
      canvas.drawImageRect(
        bd,
        Rect.fromLTWH(0, 0, bd.width.toDouble(), bd.height.toDouble()),
        Rect.fromCenter(center: badgeCenter, width: side, height: side),
        _image(badgeIn),
      );
      canvas.drawCircle(
        badgeCenter,
        side / 2 - 0.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = edge.withValues(alpha: badgeIn),
      );
    }

    // The name, wiped in from its left edge: the source rectangle grows, the
    // picture does not move and no clip is created.
    final nm = name;
    if (nm != null && reveal > 0.002) {
      final box = Rect.fromLTWH(
        left + circle + gap,
        top + (circle - nameHeight) / 2,
        nameWidth,
        nameHeight,
      );
      // BoxFit.contain inside the box, the same as the picture widget did.
      final iw = nm.width.toDouble();
      final ih = nm.height.toDouble();
      final scale = (box.width / iw) < (box.height / ih)
          ? box.width / iw
          : box.height / ih;
      final dw = iw * scale;
      final dh = ih * scale;
      final dst = Rect.fromLTWH(
        box.left + (box.width - dw) / 2,
        box.top + (box.height - dh) / 2,
        dw,
        dh,
      );
      final src = Rect.fromLTWH(0, 0, iw * reveal, ih);
      final shown = Rect.fromLTWH(dst.left, dst.top, dw * reveal, dh);
      canvas.drawImageRect(nm, src, shown, _image(1));
    }
  }

  @override
  bool shouldRepaint(_IntroPainter old) =>
      old.mark != mark ||
      old.photo != photo ||
      old.badge != badge ||
      old.name != name ||
      old.dark != dark ||
      old.nameWidth != nameWidth ||
      old.ring != ring;
}
