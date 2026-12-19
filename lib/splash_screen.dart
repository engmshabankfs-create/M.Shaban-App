import 'package:flutter/material.dart';

/// The opening he asked for: it replays the intro from his videos.
///
/// The MS mark sits alone in a circle, then his photo appears inside that same
/// circle and grows to fill it, then the full lockup with his name comes up and
/// holds. No words, no spinner. The app loads behind it, so nothing is actually
/// waited on: the whole thing runs in 2.2 seconds.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  // 1. the mark on its own
  late final Animation<double> _mark = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.00, 0.18, curve: Curves.easeOutCubic),
  );

  // 2. the photo, inside the same circle
  late final Animation<double> _photo = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.20, 0.50, curve: Curves.easeOutCubic),
  );

  // 3. the name, last, and it stays
  late final Animation<double> _name = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.54, 0.86, curve: Curves.easeOutCubic),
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

    // A soft grey in light mode, never flat white; true black in dark, like the
    // tools' own dark pages.
    final background = dark ? const Color(0xFF000000) : const Color(0xFFF1F2F4);
    final lockup = dark
        ? 'assets/header_lockup_dark.png'
        : 'assets/header_lockup.png';

    const circle = 150.0;

    return Scaffold(
      backgroundColor: background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: circle,
              height: circle,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // The mark, clipped to its own circle so no square edge
                  // shows against the background.
                  FadeTransition(
                    opacity: _mark,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.88, end: 1.0).animate(_mark),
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
                  // His photo, growing inside that same circle.
                  ClipOval(
                    child: ScaleTransition(
                      scale:
                          Tween<double>(begin: 0.55, end: 1.0).animate(_photo),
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
                ],
              ),
            ),
            const SizedBox(height: 28),
            FadeTransition(
              opacity: _name,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.22),
                  end: Offset.zero,
                ).animate(_name),
                child: Image.asset(lockup, height: 78, fit: BoxFit.contain),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
