import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'installer_window.dart';
import 'launch.dart';

/// The installer's entry point.
///
/// One window, 900 x 560, no frame of its own: the design draws the frame, the
/// title bar and the three window buttons, so the window the app hands over to
/// looks like the app and not like a setup wizard.
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final options = LaunchOptions.parse(args);
  final ar = await resolveLanguage(override: options.lang);
  if (Platform.isWindows) await _openWindow();
  runApp(InstallerApp(ar: ar, options: options));
}

Future<void> _openWindow() async {
  try {
    await windowManager.ensureInitialized();
    const options = WindowOptions(
      size: Size(windowWidth, windowHeight),
      minimumSize: Size(windowWidth, windowHeight),
      maximumSize: Size(windowWidth, windowHeight),
      center: true,
      backgroundColor: Color(0xFF0A2547),
      title: 'M.Shaban',
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      // Frameless, one size, and no resize grip: the design is 900 x 560 and
      // nothing in it reflows, so there is nothing for a resize to reveal.
      await windowManager.setAsFrameless();
      await windowManager.setResizable(false);
      await windowManager.setHasShadow(true);
      await windowManager.show();
      await windowManager.focus();
    });
  } catch (_) {
    // A machine where the window plugin cannot answer still gets the window;
    // it arrives with whatever frame the platform gives it.
  }
}

/// The installer as the app shows it.
class InstallerApp extends StatelessWidget {
  const InstallerApp({super.key, required this.ar, required this.options});

  final bool ar;
  final LaunchOptions options;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'M.Shaban',
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'SFArabic',
        scaffoldBackgroundColor: const Color(0xFFDDE3EA),
      ),
      home: Scaffold(
        backgroundColor: const Color(0xFFDDE3EA),
        body: Center(
          child: InstallerWindow(
            ar: ar,
            phase: options.phase,
            progress: options.progress,
            onClose: _close,
            onMinimize: _minimize,
            onDrag: _drag,
          ),
        ),
      ),
    );
  }

  void _close() {
    if (Platform.isWindows) unawaited(windowManager.close());
  }

  void _minimize() {
    if (Platform.isWindows) unawaited(windowManager.minimize());
  }

  void _drag() {
    if (Platform.isWindows) unawaited(windowManager.startDragging());
  }
}
