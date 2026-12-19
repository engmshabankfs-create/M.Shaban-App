import 'package:flutter/material.dart';

/// The app's own icon, from the family he approved.
///
/// Light Glass is the light theme's icon and Polished Metal the dark one's.
/// Everything the app paints itself - the opening, the sign-in page, the lock
/// screen, the About sheet and the window icon - takes the one that matches
/// the theme it is drawn in, so it changes the moment the theme changes.
/// Windows' own icon (desktop, Start, taskbar, installer) stays Polished
/// Metal, because Explorer draws that one from the exe and cannot follow a
/// theme inside a running app.
class BrandIcon {
  const BrandIcon._();

  static const String light = 'assets/icon_light.png';
  static const String dark = 'assets/icon_dark.png';
  static const String lightIco = 'assets/icon_light.ico';
  static const String darkIco = 'assets/icon_dark.ico';

  static String pngOf(bool isDark) => isDark ? dark : light;

  static String icoOf(bool isDark) => isDark ? darkIco : lightIco;

  static String pngFor(BuildContext context) =>
      pngOf(Theme.of(context).brightness == Brightness.dark);
}
