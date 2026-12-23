import 'package:flutter/material.dart';

import 'staff_web.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StaffApp());
}

/// The app is a shell: the staff page is the whole interface, exactly as it is
/// on a Windows machine, so there is no second header, no drawer and no
/// Flutter screen of its own.
class StaffApp extends StatelessWidget {
  const StaffApp({super.key});

  static const Color _seed = Color(0xFF0A84FF);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'M.Shaban Staff',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: _seed, useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: _seed,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      themeMode: ThemeMode.system,
      home: const StaffWebPage(),
    );
  }
}
