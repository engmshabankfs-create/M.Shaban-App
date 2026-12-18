import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'converter_page.dart';
import 'strings.dart';

const Color kNavy = Color(0xFF0E3A54);
const Color kAmber = Color(0xFFFFB84D);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MSApp());
}

/// App-wide settings: language and theme.
class AppState extends ChangeNotifier {
  bool ar = true;
  bool dark = false;

  void toggleLang() {
    ar = !ar;
    notifyListeners();
  }

  void toggleTheme() {
    dark = !dark;
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required Widget child})
      : super(notifier: state, child: child);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

ThemeData buildTheme(bool dark) {
  final surface = dark ? const Color(0xFF10334A) : Colors.white;
  final bg = dark ? const Color(0xFF071A26) : const Color(0xFFF2F5F8);
  final onSurface = dark ? const Color(0xFFEAF2F7) : kNavy;
  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    fontFamily: 'Cairo',
    scaffoldBackgroundColor: bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: kNavy,
      brightness: dark ? Brightness.dark : Brightness.light,
    ).copyWith(
      primary: kNavy,
      secondary: kAmber,
      surface: surface,
      onSurface: onSurface,
    ),
    dividerColor: onSurface.withValues(alpha: 0.14),
    textTheme: Typography.material2021().black.apply(
          fontFamily: 'Cairo',
          bodyColor: onSurface,
          displayColor: onSurface,
        ),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      foregroundColor: onSurface,
    ),
  );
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

/// Shows the splash for ~1.5 s, then the home screen.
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
      child: _ready ? const HomeScreen() : const SplashScreen(),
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
                valueColor: AlwaysStoppedAnimation<Color>(kNavy),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ToolInfo {
  final String id;
  final String en;
  final String ar;
  final String subEn;
  final String subAr;
  final String asset;
  final Color color;
  final bool ready;

  const ToolInfo({
    required this.id,
    required this.en,
    required this.ar,
    required this.subEn,
    required this.subAr,
    required this.asset,
    required this.color,
    this.ready = false,
  });

  String name(bool ar) => ar ? this.ar : en;
  String sub(bool ar) => ar ? subAr : subEn;
}

const List<ToolInfo> kTools = [
  ToolInfo(
    id: 'esp',
    en: 'ESP Calculator',
    ar: 'حاسبة الضغط الإستاتيكي',
    subEn: 'Duct external static pressure',
    subAr: 'الضغط الإستاتيكي للداكت',
    asset: 'assets/icon_esp.png',
    color: Color(0xFFFF9F0A),
  ),
  ToolInfo(
    id: 'sprinkler',
    en: 'Sprinkler Pipe Size',
    ar: 'أقطار مواسير الرشاشات',
    subEn: 'NFPA 13 pipe sizing',
    subAr: 'تحديد أقطار المواسير NFPA 13',
    asset: 'assets/icon_sprinkler.png',
    color: Color(0xFF0A84FF),
  ),
  ToolInfo(
    id: 'unit',
    en: 'Giant Unit Converter',
    ar: 'محوّل الوحدات العملاق',
    subEn: '50 categories · 576 units',
    subAr: '50 فئة · 576 وحدة',
    asset: 'assets/icon_unit.png',
    color: Color(0xFF34C759),
    ready: true,
  ),
  ToolInfo(
    id: 'ai',
    en: 'Free AI Websites',
    ar: 'مواقع الذكاء الاصطناعي المجانية',
    subEn: 'Free AI tools catalogue',
    subAr: 'كتالوج مواقع الذكاء الاصطناعي',
    asset: 'assets/icon_ai.png',
    color: Color(0xFFAF52DE),
  ),
  ToolInfo(
    id: 'hap',
    en: 'HAP Loads Data Entry',
    ar: 'إدخال بيانات أحمال HAP',
    subEn: 'Loads data entry sheet',
    subAr: 'شيت إدخال بيانات الأحمال',
    asset: 'assets/icon_hap.png',
    color: Color(0xFF30B0C7),
  ),
  ToolInfo(
    id: 'cooling',
    en: 'R. of Thumb',
    ar: 'أحمال التبريد الاسترشادية',
    subEn: 'Cooling loads rules of thumb',
    subAr: 'قواعد استرشادية لأحمال التبريد',
    asset: 'assets/icon_cooling.png',
    color: Color(0xFF5AC8FA),
  ),
];

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.appTitle,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.tagline,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _LangButton(s: s, onTap: state.toggleLang),
                  const SizedBox(width: 6),
                  _RoundButton(
                    icon: state.dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                    tooltip: state.dark ? s.themeLight : s.themeDark,
                    onTap: state.toggleTheme,
                  ),
                ],
              ),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.88,
                ),
                itemCount: kTools.length,
                itemBuilder: (context, i) =>
                    _ToolCard(tool: kTools[i], s: s, index: i),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10, top: 2),
              child: Text(
                s.designedBy,
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool, required this.s, required this.index});

  final ToolInfo tool;
  final S s;
  final int index;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          if (tool.ready) {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ConverterPage()),
            );
          } else {
            _showSoon(context);
          }
        },
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: theme.dividerColor),
          ),
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: Image.asset(
                      tool.asset,
                      width: 46,
                      height: 46,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const Spacer(),
                  if (!tool.ready)
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: tool.color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        s.soon,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: theme.brightness == Brightness.dark
                              ? Colors.white
                              : kNavy,
                        ),
                      ),
                    )
                  else
                    Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? Icons.arrow_back_ios_new_rounded
                          : Icons.arrow_forward_ios_rounded,
                      size: 14,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
                    ),
                ],
              ),
              const Spacer(),
              Text(
                tool.name(s.ar),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                tool.sub(s.ar),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.25,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSoon(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset(tool.asset, width: 62, height: 62),
            ),
            const SizedBox(height: 12),
            Text(
              tool.name(s.ar),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              s.soonBody,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: Theme.of(ctx)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.65),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LangButton extends StatelessWidget {
  const _LangButton({required this.s, required this.onTap});

  final S s;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Container(
          height: 38,
          width: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Text(
            s.langButton,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Container(
          height: 38,
          width: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Icon(icon, size: 18),
        ),
      ),
    );
  }
}
