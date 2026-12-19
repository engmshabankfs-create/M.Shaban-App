import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'converter_page.dart';
import 'home_page.dart';
import 'settings_page.dart';
import 'strings.dart';
import 'theme.dart';
import 'tool_actions.dart';
import 'tools_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MSApp());
}

/// App-wide settings: language, theme, app lock, recently used tools.
class AppState extends ChangeNotifier {
  bool ar = true;
  bool dark = false;
  bool fingerprintLock = false;
  final List<String> recent = [];

  void toggleLang() {
    ar = !ar;
    notifyListeners();
  }

  void toggleTheme() {
    dark = !dark;
    notifyListeners();
  }

  void toggleFingerprint(bool value) {
    fingerprintLock = value;
    notifyListeners();
  }

  void markUsed(String toolId) {
    recent.remove(toolId);
    recent.insert(0, toolId);
    if (recent.length > 4) recent.removeLast();
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required Widget child})
      : super(notifier: state, child: child);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

class MSApp extends StatefulWidget {
  const MSApp({super.key});

  @override
  State<MSApp> createState() => _MSAppState();
}

class _MSAppState extends State<MSApp> {
  final AppState _state = AppState();

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: _state,
      child: AnimatedBuilder(
        animation: _state,
        builder: (context, _) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'M.Shaban',
            locale: Locale(_state.ar ? 'ar' : 'en'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: buildTheme(false),
            darkTheme: buildTheme(true),
            themeMode: _state.dark ? ThemeMode.dark : ThemeMode.light,
            home: const SplashGate(),
          );
        },
      ),
    );
  }
}

/// Shows the splash for ~1.5 s, then the app shell.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _ready = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: _ready ? const RootShell() : const SplashScreen(),
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/logo.png',
              width: 190,
              height: 190,
              fit: BoxFit.contain,
            ),
            const SizedBox(height: 30),
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                valueColor: AlwaysStoppedAnimation<Color>(kBlue),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Home / Tools / Favorites / Settings behind the bottom bar.
class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  void _openConverter(BuildContext context) {
    final state = AppScope.of(context);
    state.markUsed('units');
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ConverterPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
    final c = AppColors(state.dark);

    final pages = <Widget>[
      HomePage(
        onOpenTool: (tool) => openTool(context, tool),
        onOpenSettings: () => _go(3),
        onSeeAll: () => _go(1),
        onOpenConverter: () => _openConverter(context),
      ),
      ToolsPage(onOpenTool: (tool) => openTool(context, tool)),
      const FavoritesPage(),
      const SettingsPage(),
    ];

    return Scaffold(
      backgroundColor: c.page,
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: _BottomBar(
        index: _index,
        s: s,
        colors: c,
        onSelect: _go,
        onCentre: () => _openConverter(context),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.index,
    required this.s,
    required this.colors,
    required this.onSelect,
    required this.onCentre,
  });

  final int index;
  final S s;
  final AppColors colors;
  final void Function(int) onSelect;
  final VoidCallback onCentre;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 86,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Container(
            height: 68,
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.07),
                  blurRadius: 18,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  _item(0, Icons.home_rounded, s.navHome),
                  _item(1, Icons.grid_view_rounded, s.navTools),
                  const Spacer(),
                  _item(2, Icons.star_rounded, s.navFavorites),
                  _item(3, Icons.settings_rounded, s.navSettings),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 34,
            child: GestureDetector(
              onTap: onCentre,
              child: Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1B6FC4), kBlue],
                  ),
                  border: Border.all(color: colors.card, width: 4),
                  boxShadow: [
                    BoxShadow(
                      color: kBlue.withValues(alpha: 0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(Icons.calculate_rounded,
                    color: Colors.white, size: 26),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _item(int i, IconData icon, String label) {
    final selected = index == i;
    return Expanded(
      child: InkWell(
        onTap: () => onSelect(i),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6, top: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 22,
                color: selected ? kBlue : colors.secondary,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? kBlue : colors.secondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
