import 'package:flutter/material.dart';

/// The opening, taken frame by frame from the intro he made for the videos.
///
/// 0.0s  the MS mark alone, centred, fading in and growing from 85%.
/// 0.6s  his photo fades in inside the same circle, growing from 45%, and the
///       mark fades out at the same time.
/// 1.35s the name is wiped in from the circle's right, and the whole group
///       re-centres as it grows, so the circle slides left.
/// 2.1s  the small MS badge settles on the circle's lower right.
/// 3.0s  it holds, and the app is already loaded behind it.
///
/// Everything that moves is a transform, an opacity or a clip on a layer that
/// is already painted: the layout never changes during the animation, nothing
/// is read back from it, and the pictures are decoded before the first frame is
/// shown, so the opening runs at the display's own rate instead of dropping
/// frames. Nothing is painted at all until those pictures are ready, which is
/// what keeps a half-drawn opening from appearing.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.onDone});

  /// Called when the opening has played to its end, so the screen behind it is
  /// shown at the right moment instead of on a fixed timer.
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

  // The approved timings, three seconds in all: 0.6s mark, 1.35s photo,
  // 2.1s name, 2.45s badge, then it holds.
  late final Animation<double> _markIn = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.0, 0.20, curve: Curves.easeInOut));
  late final Animation<double> _markOut = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.20, 0.45, curve: Curves.easeInOut));
  late final Animation<double> _photoIn = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.20, 0.30, curve: Curves.easeInOut));
  late final Animation<double> _grow = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.20, 0.45, curve: Curves.easeInOut));
  late final Animation<double> _name = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.45, 0.70, curve: Curves.easeInOut));
  late final Animation<double> _badgeIn = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.70, 0.82, curve: Curves.easeInOut));

  bool _prepared = false;
  bool _ready = false;
  bool _dark = false;
  ImageProvider _logo = const AssetImage('assets/logo.png');

  /// The badge follows the page it sits on: the light mark on a light page,
  /// the light-on-dark mark he already has for dark pages.
  ImageProvider _badgeArt = const AssetImage('assets/logo.png');
  ImageProvider _portrait = const AssetImage('assets/portrait.jpg');
  ImageProvider _nameAsset = const AssetImage('assets/intro_name.png');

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
    _nameAsset = AssetImage(
      _dark ? 'assets/intro_name_dark.png' : 'assets/intro_name.png',
    );
    // The mark that appears first, alone in the middle, is the same artwork as
    // the badge and follows the theme the same way. It did not: it was always
    // the light logo, so a dark phone and a dark window opened on a light mark
    // on a black background.
    _logo = AssetImage(
      _dark ? 'assets/logo_dark.png' : 'assets/logo.png',
    );
    _badgeArt = AssetImage(
      _dark ? 'assets/logo_dark.png' : 'assets/logo.png',
    );
    if (_prepared) return;
    _prepared = true;
    _prepare();
  }

  /// The pictures are decoded before anything is drawn, so the opening never
  /// paints a hole where a photo is about to arrive.
  Future<void> _prepare() async {
    try {
      await Future.wait<void>([
        precacheImage(_logo, context),
        precacheImage(_badgeArt, context),
        precacheImage(_portrait, context),
        precacheImage(_nameAsset, context),
      ]).timeout(const Duration(seconds: 2));
    } catch (_) {
      // A picture that will not decode must not hold the app shut.
    }
    if (!mounted) return;
    setState(() => _ready = true);
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double get _nameWidth => _nameHeight * (_dark ? 2.599 : 2.645);

  @override
  Widget build(BuildContext context) {
    final background =
        _dark ? const Color(0xFF000000) : const Color(0xFFFAFAFB);
    final ring = _dark ? const Color(0xFF3A3A3C) : const Color(0xFF0B2D5B);
    final nameWidth = _nameWidth;

    // Left to right in both languages: the circle is on the left and the name
    // on the right exactly as in the lockup and in the video, even when the app
    // is running in Arabic.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Scaffold(
        backgroundColor: background,
        body: !_ready
            ? const SizedBox.expand()
            : Center(
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (context, _) {
                    final reveal = _name.value;
                    // The group slides left as the name appears, so the circle
                    // ends where the lockup has it. A translation, not a new
                    // layout.
                    // The group is laid out centred as a whole. While the
                    // name is still hidden the circle sits where the lockup
                    // puts it, so the slide closes that gap as the name
                    // arrives - and at the end the whole lockup is centred,
                    // which is what keeps the picture on screen on a narrow
                    // phone.
                    return Transform.translate(
                      offset: Offset((nameWidth + _gap) * (1 - reveal) / 2, 0),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _circleStack(ring),
                          const SizedBox(width: _gap),
                          ClipRect(
                            clipper: _WipeClipper(reveal),
                            child: SizedBox(
                              width: nameWidth,
                              height: _nameHeight,
                              child: _namePicture(),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }

  Widget _circleStack(Color ring) {
    return SizedBox(
      width: _circle,
      height: _circle,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // The mark, alone in the middle at first.
          Opacity(
            opacity: (_markIn.value * (1 - _markOut.value)).clamp(0.0, 1.0),
            child: Transform.scale(
              scale: 0.85 + 0.15 * _markIn.value,
              child: RepaintBoundary(
                child: ClipOval(
                  child: Image(
                    image: _logo,
                    width: _circle,
                    height: _circle,
                    fit: BoxFit.cover,
                    // Downscaled from 640px to about ninety: mipmaps keep it
                    // clean, a bilinear sample is what made it look pixelated.
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              ),
            ),
          ),
          // His photo, growing inside the same circle.
          Opacity(
            opacity: _photoIn.value,
            child: Transform.scale(
              scale: 0.45 + 0.55 * _grow.value,
              child: RepaintBoundary(
                child: ClipOval(
                  child: Image(
                    image: _portrait,
                    width: _circle,
                    height: _circle,
                    fit: BoxFit.cover,
                    // Downscaled from 640px to about ninety: mipmaps keep it
                    // clean, a bilinear sample is what made it look pixelated.
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              ),
            ),
          ),
          // The ring is there the whole time.
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: ring, width: 1.3),
            ),
          ),
          // The small mark on the lower right, over the photo.
          Positioned(
            right: -_badge * 0.22,
            bottom: -_badge * 0.22,
            child: Opacity(
              opacity: _badgeIn.value,
              child: Transform.scale(
                scale: 0.6 + 0.4 * _badgeIn.value,
                child: Container(
                  width: _badge,
                  height: _badge,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _dark ? const Color(0xFF1C1C1E) : Colors.white,
                    border: Border.all(
                      color: _dark
                          ? Colors.white.withValues(alpha: 0.16)
                          : Colors.black.withValues(alpha: 0.08),
                    ),
                  ),
                  child: ClipOval(
                    child: Image(
                      image: _badgeArt,
                      fit: BoxFit.cover,
                      // A 512px mark drawn at twenty-odd pixels: mipmaps,
                      // not a plain bilinear sample, or it crawls.
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _namePicture() {
    return RepaintBoundary(
      child: Image(
        image: _nameAsset,
        height: _nameHeight,
        width: _nameWidth,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

/// The name is wiped in from its right edge: the clip grows, the picture does
/// not move and no layout is asked for.
class _WipeClipper extends CustomClipper<Rect> {
  const _WipeClipper(this.reveal);

  final double reveal;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * reveal.clamp(0.0, 1.0), size.height);

  @override
  bool shouldReclip(_WipeClipper oldClipper) => oldClipper.reveal != reveal;
}
