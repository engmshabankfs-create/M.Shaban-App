import 'package:flutter/material.dart';

/// The opening, rebuilt from the intro at the top of his videos.
///
/// The lockup is there from the first frame and never moves: the name is the
/// still part. Inside its circle the MS mark fades out while his photo fades
/// in and grows from about a third of the circle to fill it, the circle keeps
/// its thin ring throughout, and at the end a small MS badge appears on the
/// circle's lower right, over the photo. No words, no spinner.
///
/// The whole thing runs in about three and a half seconds, and the app loads
/// behind it, so the wait is real only on a cold start.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );

  // 1.6s: the mark starts to go and the photo starts to come, in the same spot.
  late final Animation<double> _mark = Tween<double>(begin: 1, end: 0).animate(
    CurvedAnimation(parent: _c, curve: const Interval(0.44, 0.60)),
  );

  late final Animation<double> _photo = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.44, 0.60),
  );

  // The photo grows to fill the circle by 2.6s.
  late final Animation<double> _grow = Tween<double>(begin: 0.35, end: 1).animate(
    CurvedAnimation(
      parent: _c,
      curve: const Interval(0.44, 0.72, curve: Curves.easeOutCubic),
    ),
  );

  // 3.1s: the small mark badge settles on the circle's lower right.
  late final Animation<double> _badge = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.86, 0.95, curve: Curves.easeOutCubic),
  );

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

    // Nearly white in light, true black in dark, like the tools' own pages.
    final background = dark ? const Color(0xFF000000) : const Color(0xFFF8F9FB);
    final nameAsset =
        dark ? 'assets/intro_name_dark.png' : 'assets/intro_name.png';
    final ring = dark ? const Color(0xFF3A3A3C) : const Color(0xFF0B2D5B);

    // Proportions taken from the lockup itself: the circle is 1.078 of the
    // name's height, and the gap between them is 0.11 of it.
    const nameHeight = 84.0;
    const circle = nameHeight * 1.078;
    const gap = nameHeight * 0.11;
    const badge = circle * 0.22;

    return Scaffold(
      backgroundColor: background,
      body: Center(
        child: Row(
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
                  // The mark, in the circle, exactly where the lockup has it.
                  FadeTransition(
                    opacity: _mark,
                    child: ClipOval(
                      child: Image.asset(
                        'assets/logo.png',
                        width: circle,
                        height: circle,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  // His photo, growing inside the same circle.
                  ClipOval(
                    child: ScaleTransition(
                      scale: _grow,
                      child: FadeTransition(
                        opacity: _photo,
                        child: Image.asset(
                          'assets/portrait.jpg',
                          width: circle,
                          height: circle,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  // The ring stays put the whole time.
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
                    child: FadeTransition(
                      opacity: _badge,
                      child: ScaleTransition(
                        scale: Tween<double>(begin: 0.6, end: 1).animate(_badge),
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
                            child: Image.asset(
                              'assets/logo.png',
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: gap),
            Image.asset(nameAsset, height: nameHeight, fit: BoxFit.contain),
          ],
        ),
      ),
    );
  }
}
