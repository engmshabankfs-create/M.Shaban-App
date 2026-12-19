import 'package:flutter/material.dart';

/// The opening, taken frame by frame from the intro he made for the videos.
///
/// 0.0s  the MS mark alone, centred, fading in and growing from 85%.
/// 0.6s  his photo fades in inside the same circle, growing from 45%, and the
///       mark fades out at the same time.
/// 1.35s the name arrives from the circle's right, revealed left to right, and
///       the whole group re-centres as it grows, so the circle slides left.
/// 2.1s  the small MS badge settles on the circle's lower right.
/// 3.0s  it holds, and the app is already loaded behind it.
///
/// The circle is the only thing that moves. Everything uses easeInOut, and the
/// name is not on screen at all in the first second.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _total = Duration(milliseconds: 3000);

  late final AnimationController _c =
      AnimationController(vsync: this, duration: _total);

  // The approved timings, three seconds in all: 0.6s mark, 1.35s photo,
  // 2.1s name, 2.45s badge, then it holds.
  late final Animation<double> _markIn =
      CurvedAnimation(parent: _c, curve: const Interval(0.0, 0.20, curve: Curves.easeInOut));
  late final Animation<double> _markOut =
      CurvedAnimation(parent: _c, curve: const Interval(0.20, 0.45, curve: Curves.easeInOut));
  late final Animation<double> _photoIn =
      CurvedAnimation(parent: _c, curve: const Interval(0.20, 0.30, curve: Curves.easeInOut));
  late final Animation<double> _grow =
      CurvedAnimation(parent: _c, curve: const Interval(0.20, 0.45, curve: Curves.easeInOut));
  late final Animation<double> _name =
      CurvedAnimation(parent: _c, curve: const Interval(0.45, 0.70, curve: Curves.easeInOut));
  late final Animation<double> _badge =
      CurvedAnimation(parent: _c, curve: const Interval(0.70, 0.82, curve: Curves.easeInOut));

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = dark ? const Color(0xFF000000) : const Color(0xFFFAFAFB);
    final nameAsset =
        dark ? 'assets/intro_name_dark.png' : 'assets/intro_name.png';
    final ring = dark ? const Color(0xFF3A3A3C) : const Color(0xFF0B2D5B);

    // Proportions measured from the lockup itself.
    const nameHeight = 84.0;
    const circle = nameHeight * 1.078;
    const gap = nameHeight * 0.11;
    const badge = circle * 0.22;

    // Left to right in both languages: the circle is on the left and the name
    // on the right exactly as in the lockup and in the video, even when the app
    // is running in Arabic.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Scaffold(
        backgroundColor: background,
        body: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final reveal = _name.value;
            return Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: circle,
                  height: circle,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      // The mark, alone in the middle at first.
                      Opacity(
                        opacity: (_markIn.value * (1 - _markOut.value))
                            .clamp(0.0, 1.0),
                        child: Transform.scale(
                          scale: 0.85 + 0.15 * _markIn.value,
                          child: ClipOval(
                            child: Image.asset(
                              'assets/logo.png',
                              width: circle,
                              height: circle,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                      // His photo, growing inside the same circle.
                      Opacity(
                        opacity: _photoIn.value,
                        child: Transform.scale(
                          scale: 0.45 + 0.55 * _grow.value,
                          child: ClipOval(
                            child: Image.asset(
                              'assets/portrait.jpg',
                              width: circle,
                              height: circle,
                              fit: BoxFit.cover,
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
                        right: -badge * 0.22,
                        bottom: -badge * 0.22,
                        child: Opacity(
                          opacity: _badge.value,
                          child: Transform.scale(
                            scale: 0.6 + 0.4 * _badge.value,
                            child: Container(
                              width: badge,
                              height: badge,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.16),
                                    blurRadius: 6,
                                    offset: const Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child:
                                    Image.asset('assets/logo.png', fit: BoxFit.cover),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // The name slides out of the circle's edge: the box grows from
                // nothing to the full name, so the circle slides left with it.
                ClipRect(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: reveal,
                    child: Padding(
                      padding: const EdgeInsets.only(left: gap),
                      child: Image.asset(
                        nameAsset,
                        height: nameHeight,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ],
            );
            },
          ),
        ),
      ),
    );
  }
}
