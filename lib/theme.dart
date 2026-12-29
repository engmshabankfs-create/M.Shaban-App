import 'package:flutter/material.dart';

/// Palette taken from his site's own CSS (root index.html :root block),
/// plus the navy gradient used by the app header.
const Color kNavy = Color(0xFF0B2D5B);
const Color kNavy2 = Color(0xFF1B5AA6);
const Color kBlue = Color(0xFF007AFF);

/// The accent his tools use in dark mode (--blue in their dark CSS).
const Color kBlueDark = Color(0xFF0A84FF);
const Color kPage = Color(0xFFF2F2F7);
const Color kText = Color(0xFF1C1C1E);
const Color kSecondary = Color(0xFF8A8A8E);
const Color kSeparator = Color(0xFFE5E5EA);
const Color kAmber = Color(0xFFFF9F0A);
const Color kGreen = Color(0xFF34C759);
const Color kRed = Color(0xFFFF3B30);

const LinearGradient kHeaderGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF0A2A57), Color(0xFF14498A), Color(0xFF1B6FC4)],
  stops: [0.0, 0.55, 1.0],
);

class AppColors {
  final bool dark;
  const AppColors(this.dark);

  // Dark values are his tools' own dark CSS variables, so the app and the
  // pages it opens look like one product: --bg #000, --card #1c1c1e,
  // --text #f2f2f7, --secondary #98989d, --separator #38383a, --blue #0a84ff.
  Color get page => dark ? const Color(0xFF000000) : kPage;
  Color get card => dark ? const Color(0xFF1C1C1E) : Colors.white;
  Color get text => dark ? const Color(0xFFF2F2F7) : kText;
  Color get secondary => dark ? const Color(0xFF98989D) : kSecondary;
  Color get separator => dark ? const Color(0xFF38383A) : kSeparator;
  Color get accent => dark ? kBlueDark : kBlue;
}

// The app's typeface, set in one place: the pubspec's fonts entry carries the
// file, this line names it. Reverting for a Play Store build means swapping
// this one name back to a freely licensed family and changing that entry.
ThemeData buildTheme(bool dark, {String family = 'SFArabic'}) {
  final c = AppColors(dark);
  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    fontFamily: family,
    scaffoldBackgroundColor: c.page,
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.accent,
      brightness: dark ? Brightness.dark : Brightness.light,
    ).copyWith(
      primary: c.accent,
      secondary: c.accent,
      surface: c.card,
      onSurface: c.text,
    ),
    dividerColor: c.separator,
    textTheme: Typography.material2021().black.apply(
          fontFamily: family,
          bodyColor: c.text,
          displayColor: c.text,
        ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.page,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      foregroundColor: c.text,
    ),
  );
}

/// The way back on a page's own bar.
///
/// A plain arrow in the page's text colour, on the end the language reads
/// towards - far left in Arabic, far right in English - which is the end the
/// tool bar puts it on too. The icon is Material's own back arrow, so it is
/// mirrored with the text direction and points the way back reads in each
/// language. It pops the page it sits on.
class PageBack extends StatelessWidget {
  const PageBack({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: () => Navigator.of(context).maybePop(),
      icon: Icon(Icons.arrow_back_rounded, size: 22, color: color),
    );
  }
}
