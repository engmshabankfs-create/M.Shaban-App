import 'package:flutter/foundation.dart';

/// Keeps the app's theme and the theme inside a tool page moving together.
///
/// The app writes the user's theme to [appDark]; every open tool page follows
/// it. When the user flips the tool's own light/dark button, the page reports
/// back through [toolDark] and the app switches to match, so the app's own
/// header never stays light above a dark tool.
final ValueNotifier<bool> appDark = ValueNotifier<bool>(false);

/// The last theme a tool page reported, or null before the first report.
final ValueNotifier<bool?> toolDark = ValueNotifier<bool?>(null);
