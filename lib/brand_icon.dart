import 'package:flutter/material.dart';

/// The app's icon, one art for everything.
///
/// He picked a single icon and that is the end of it: the same picture on
/// Windows and on Android, in the light theme and the dark one. The exe, the
/// installer, Start, the taskbar and the window's title icon take it from the
/// bundled .ico, and the About sheet draws the same art.
///
/// Nothing inside the app uses it: the opening, the sign-in page, the lock
/// screen and the header keep his approved lockup and his photo.
class BrandIcon {
  const BrandIcon._();

  /// The icon as a picture, for the About sheet.
  static const String png = 'assets/app_icon.png';

  /// The same icon as a Windows icon file, for the window's title bar.
  static const String ico = 'assets/app_icon.ico';
}
