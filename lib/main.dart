import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'converter_page.dart';
import 'home_page.dart';
import 'lock_screen.dart';
import 'lock_service.dart';
import 'notifications_page.dart';
import 'settings_page.dart';
import 'strings.dart';
import 'theme.dart';
import 'tool_actions.dart';
import 'tool_webview.dart';
import 'tools_data.dart';
import 'tools_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MSApp());
}

/// App-wide settings: language, theme, app lock, recently used tools.
class AppState extends ChangeNotifier {
  AppState({LockService? lock}) : lock = lock ?? LockService();

  final LockService lock;

  bool ar = true;
  bool dark = false;
  bool locked = false;
  bool ready = false;

  /// The bell carries a dot until the notifications screen is opened.
  bool unread = true;
  final List<String> recent = [];

  Future<void> init() async {
    await lock.init();
    lock.addListener(notifyListeners);
    locked = lock.enabled;
    ready = true;
    notifyListeners();
  }

  void lockNow() {
    if (!lock.enabled) return;
    locked = true;
    notifyListeners();
  }

  void unlock() {
    locked = false;
    notifyListeners();
  }

  void toggleLang() {
    ar = !ar;
    notifyListeners();
  }

  void toggleTheme() {
    dark = !dark;
    notifyListeners();
  }

  void markUsed(String toolId) {
    recent.remove(toolId);
    recent.insert(0, toolId);
    if (recent.length > 4) recent.removeLast();
    notifyListeners();
  }

  void clearUnread() {
    if (!unread) return;
    unread = false;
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
  const MSApp({super.key, this.state});

  final AppState? state;

  @override
  State<MSApp> createState() => _MSAppState();
}

class _MSAppState extends State<MSApp> {
  late final AppState _state = widget.state ?? AppState();

  @override
  void initState() {
    super.initState();
    _state.init();
  }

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
            home: const AppGate(),
          );
        },
      ),
    );
  }
}

/// Splash, then the lock (if it is on) or the app shell. Re-locks whenever the
/// app goes to the background.
class AppGate extends StatefulWidget {
  const AppGate({super.key});

  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> with WidgetsBindingObserver {
  bool _splash = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() => _splash = false);
      _promptBiometric();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final app = AppScope.of(context);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      app.lockNow();
    } else if (state == AppLifecycleState.resumed && app.locked) {
      _promptBiometric();
    }
  }

  Future<void> _promptBiometric() async {
    final app = AppScope.of(context);
    if (!app.locked || !app.lock.biometricsAvailable) return;
    final s = S(app.ar);
    final ok = await app.lock.tryBiometric(s.unlockFingerprint);
    if (ok && mounted) {
      setState(app.unlock);
    }
  }

  Future<void> _passcode() async {
    final app = AppScope.of(context);
    final s = S(app.ar);
    final code = await askPasscode(context, s, title: s.enterPasscodeTitle);
    if (code == null || !mounted) return;
    if (await app.lock.verifyPasscode(code)) {
      if (mounted) setState(app.unlock);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.wrongPasscode),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = S(app.ar);
    if (_splash) return const SplashScreen();
    if (app.locked) {
      return LockScreen(
        s: s,
        biometricsAvailable: app.lock.biometricsAvailable,
        onBiometric: _promptBiometric,
        onPasscode: _passcode,
      );
    }
    return const RootShell();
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

  void _openNotifications(BuildContext context) {
    AppScope.of(context).clearUnread();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const NotificationsPage()),
    );
  }

  void _openQuick(BuildContext context, QuickTool q) {
    AppScope.of(context).markUsed(q.id);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ToolWebViewPage(title: q.label, toolId: q.id),
      ),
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
        onOpenNotifications: () => _openNotifications(context),
        onOpenQuick: (q) => _openQuick(context, q),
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

/// The bar he approved: five slots, flat white with a hairline on top, and the
/// converter on the centre button.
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
    final bottom = MediaQuery.of(context).padding.bottom;
    return SizedBox(
      height: 66 + bottom,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              height: 66 + bottom,
              decoration: BoxDecoration(
                color: colors.card,
                border: Border(
                  top: BorderSide(color: colors.separator, width: 1),
                ),
              ),
              child: Padding(
                padding: EdgeInsets.only(bottom: bottom),
                child: Row(
                  children: [
                    _item(0, Icons.home_rounded, s.navHome),
                    _item(1, Icons.grid_view_rounded, s.navTools),
                    const SizedBox(width: 56),
                    _item(2, Icons.star_rounded, s.navFavorites),
                    _item(3, Icons.settings_rounded, s.navSettings),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 27 + bottom,
            child: Center(
              child: GestureDetector(
                onTap: onCentre,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: kBlue,
                    boxShadow: [
                      BoxShadow(
                        color: kBlue.withValues(alpha: 0.38),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.swap_horiz_rounded,
                      color: Colors.white, size: 24),
                ),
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
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 22,
              color: selected ? kBlue : colors.secondary,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: selected ? kBlue : colors.secondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
