import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_scope.dart';
import 'app_version_report.dart';
import 'auth_page.dart';
import 'account_page.dart';
import 'auth_service.dart';
import 'brand_icon.dart';
import 'dart_log.dart';
import 'converter_page.dart';
import 'home_page.dart';
import 'hover.dart';
import 'lock_screen.dart';
import 'lesson_sweep.dart';
import 'lock_service.dart';
import 'notices.dart';
import 'notify.dart';
import 'push.dart';
import 'notifications_page.dart';
import 'settings_page.dart';
import 'subscriptions.dart';
import 'splash_screen.dart';
import 'strings.dart';
import 'support.dart';
import 'theme.dart';
import 'theme_bridge.dart';
import 'tool_actions.dart';
import 'tool_webview.dart';
import 'first_run_permissions.dart';
import 'forced_update.dart';
import 'welcome_page.dart';
import 'tools_data.dart';
import 'tools_page.dart';
import 'tool_transfer.dart';
import 'install_screen.dart';
import 'update_check.dart';
import 'updates_watch.dart';
import 'window_icon.dart';

Future<void> main() async {
  runZonedGuarded(() async {
    await _start();
  }, (error, stack) {
    DartLog.line('dart: UNCAUGHT $error');
    DartLog.line('dart: stack $stack');
  });
}

/// The whole startup, one logged step at a time.
Future<void> _start() async {
  DartLog.line('dart: main entered');
  FlutterError.onError = (details) {
    DartLog.line('dart: FRAMEWORK ERROR ${details.exceptionAsString()}');
    FlutterError.presentError(details);
  };
  WidgetsFlutterBinding.ensureInitialized();
  DartLog.line('dart: binding initialised');
  // A lesson that an older build decrypted into %TEMP% is a lesson on a disk.
  // Every start sweeps those folders, whatever left them there.
  unawaited(sweepLeftoverLessons());
  // And an update download left behind by an install that finished: the
  // installer keeps its own copy, so nothing in that folder is needed twice.
  unawaited(sweepOldUpdates());
  // Files a tool handed to the share sheet a while ago: nothing is using them
  // any more, and they must not pile up in the temporary folder.
  unawaited(ToolTransfer.sweepToolTemp());
  final state = AppState();
  DartLog.line('dart: app state created');
  // The first frame does not wait for storage. It used to: the account, the
  // lock, the favourites and the notifications were all read before runApp,
  // so the window sat empty - up to four seconds on his PC - and the opening
  // played afterwards. Now the opening is the first thing painted and it
  // covers that load. Until the reads land the app follows the system's own
  // light/dark setting, which is the colour the launch window was already
  // painted in.
  // The opening paints the logo and the name in the theme, so the theme has to
  // be known before its first frame - otherwise a dark-mode phone opens on the
  // light logo. This is one preferences read of one bool the app already keeps
  // for exactly this: the resolved theme, written on every change, outside any
  // account so it is readable before the account is. Everything heavier still
  // waits for the opening to have its frames.
  bool? remembered;
  try {
    final prefs = await SharedPreferences.getInstance()
        .timeout(const Duration(milliseconds: 800));
    remembered = prefs.getBool('ms_dark_global');
  } catch (_) {}
  state.dark = remembered ??
      (WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark);
  DartLog.line('dart: opening theme ${state.dark ? 'dark' : 'light'}'
      '${remembered == null ? ' (from the system)' : ' (remembered)'}');
  appDark.value = state.dark;
  DartLog.line('dart: calling runApp');
  runApp(MSApp(state: state));
  DartLog.line('dart: runApp returned');
  // Read in the background, in the order the app needs it - but not while the
  // opening is painting. The reads run on the same isolate as the animation,
  // and on a modest GPU that is exactly what made the logo and the name
  // stutter. The first frames of the opening get the isolate to themselves,
  // then the reads start; a failure marks the state usable rather than leaving
  // the app on the opening.
  // The reads are started by the opening, when it has finished playing - see
  // _introFinished in _MSAppState. Nothing here may run while it animates.
  // The background check for a new version or a new tool. Scheduled, not run:
  // it asks Android to wake the app about every six hours, network permitting.
  DartLog.line('dart: starting the news watch');
  unawaited(startNewsWatch());
}

/// App-wide settings: language, theme, app lock, recently used tools.
class AppState extends ChangeNotifier {
  AppState({LockService? lock, AuthService? authService})
      : lock = lock ?? LockService(),
        auth = authService ?? AuthService();

  final LockService lock;

  /// Email and password accounts on Firebase; the account stays with him.
  final AuthService auth;

  bool ar = true;
  bool dark = false;

  /// What he picked for the look: 'light', 'dark' or 'system'. Kept on the
  /// device, so the app opens the way he left it.
  String themeMode = 'system';

  /// False only on a fresh install: the welcome screen asks for the language
  /// and the look once, then never again.
  bool onboarded = false;

  /// The first-run permission step has been shown and answered, once per
  /// device. It never comes back on its own.
  bool permsAsked = false;

  /// True once the user picks a theme by hand, so the phone's own setting
  /// stops overriding that choice.
  bool themePinned = false;
  bool locked = false;
  bool ready = false;

  /// Marks the state usable after a storage read failed, so a broken read can
  /// never leave the app sitting on the opening.
  void markReady() {
    if (ready) return;
    ready = true;
    notifyListeners();
  }

  /// Tools he starred. Kept on the device so they survive a restart.
  final List<String> favorites = [];
  static const _favKey = 'ms_favorites';

  bool isFavorite(String id) => favorites.contains(id);

  Future<void> toggleFavorite(String id) async {
    if (favorites.contains(id)) {
      favorites.remove(id);
    } else {
      favorites.insert(0, id);
    }
    notifyListeners();
    try {
      await AccountScope.writeSecret(_favKey, jsonEncode(favorites));
    } catch (_) {}
  }

  /// A tool that was not in the app the last time he opened it becomes one
  /// unread notice, with its name, and tapping it opens the tool.
  Future<void> _checkNewTools() async {
    const key = 'ms_known_tools';
    try {
      final raw = await AccountScope.readSecret(key);
      final known = raw == null || raw.isEmpty
          ? <String>{}
          : (jsonDecode(raw) as List).map((e) => '$e').toSet();
      if (known.isNotEmpty) {
        for (final card in kCards) {
          // A section with its own line announces itself in _announceSections,
          // so it is not counted twice.
          if (card.noticeBody != null) continue;
          if (!known.contains(card.id)) {
            notices.add(
              AppNotice(
                id: 'tool-${card.id}',
                kind: NoticeKind.tool,
                title: ar ? card.ar : card.en,
                body: ar
                    ? 'أداة جديدة بقت جوه التطبيق — دوس تفتحها'
                    : 'A new tool is in the app — tap to open it',
                toolId: card.id,
              ),
            );
          }
        }
        notifyListeners();
      }
      await AccountScope.writeSecret(
        key,
        jsonEncode([for (final c in kCards) c.id]),
      );
    } catch (_) {}
  }

  /// A section that carries a notice line is announced once on the device:
  /// the first time it is there, the bell gets one unread entry that opens it.
  /// A brand-new install stays quiet (there is nothing new to compare to).
  static const _sectionsKey = 'ms_announced_sections';

  Future<void> _announceSections() async {
    try {
      final raw = await AccountScope.readSecret(_sectionsKey);
      final known = await AccountScope.readSecret('ms_known_tools');
      final firstRun = known == null || known.isEmpty;
      final seen = raw == null || raw.isEmpty
          ? <String>{}
          : (jsonDecode(raw) as List).map((e) => '$e').toSet();
      var added = false;
      for (final card in kCards) {
        final line = card.noticeBody;
        if (line == null || line.isEmpty) continue;
        if (seen.contains(card.id)) continue;
        seen.add(card.id);
        if (firstRun) continue;
        if (notices.any((n) => n.id == 'section-${card.id}')) continue;
        notices.insert(
          0,
          AppNotice(
            id: 'section-${card.id}',
            kind: NoticeKind.section,
            title: ar ? card.ar : card.en,
            body: line,
            toolId: card.id,
          ),
        );
        added = true;
      }
      if (added) notifyListeners();
      await AccountScope.writeSecret(_sectionsKey, jsonEncode(seen.toList()));
    } catch (_) {}
  }

  Future<void> _loadFavorites() async {
    try {
      final raw = await AccountScope.readSecret(_favKey);
      if (raw == null || raw.isEmpty) return;
      final list = (jsonDecode(raw) as List).map((e) => '$e').toList();
      favorites
        ..clear()
        ..addAll(list);
      notifyListeners();
    } catch (_) {}
  }

  /// Everything the bell counts. It shows a number, and nothing at all when
  /// this is empty: no dot, no zero.
  final List<AppNotice> notices = [];

  int get unreadCount => notices.where((n) => !n.read).length;
  final List<String> recent = [];

  /// Set the first time init() is called. main() starts it, and the app's own
  /// initState starts it again when it is not ready yet, so without this the
  /// whole startup - secure storage, local_auth, the account, the preferences -
  /// ran twice at once, two plugin calls racing each other on the same
  /// handlers. That is what the two interleaved runs in dart.log were.
  bool _initStarted = false;

  /// Gives the opening one frame between the startup steps.
  ///
  /// Each of those steps ends in a platform call, and a run of them back to
  /// back is what the opening stutters on: on Windows the mark and the name sat
  /// still for a third of a second at a time while the next read went out. One
  /// frame between steps costs a few milliseconds and lets the animation it is
  /// covering actually move.
  Future<void> _yieldToTheOpening() async {
    try {
      await SchedulerBinding.instance.endOfFrame;
    } catch (_) {}
  }

  Future<void> init() async {
    if (_initStarted) {
      DartLog.line('dart: init called again, ignored');
      return;
    }
    _initStarted = true;
    DartLog.line('dart: lock.init started');
    await lock.init();
    DartLog.line('dart: lock.init finished');
    lock.addListener(notifyListeners);
    await _yieldToTheOpening();
    DartLog.line('dart: auth.init started');
    await auth.init();
    DartLog.line('dart: auth.init finished');
    await _yieldToTheOpening();
    // Whose data this is decides where every setting is read from and written
    // to. The device-level data older builds left behind is handed to whoever
    // is signed in now, once.
    DartLog.line('dart: account scope started');
    try {
      await AccountScope.use(auth.user?.id);
      _scopeUid = AccountScope.uid;
      await AccountScope.migrateLegacyOnce();
      DartLog.line('dart: account scope ready');
    } catch (e) {
      DartLog.line('dart: account scope threw $e');
      // A storage that is not ready only costs the scoping, never the start.
    }
    await _yieldToTheOpening();
    await _loadNotices();
    await drainPushNotices();
    // A push that arrives while the app is open draws its toast in push.dart
    // and lands here for the bell.
    onPushNotice = (title, body, route, noticeId) {
      // Keyed by the message's own id when it has one: a retried send that
      // arrives twice still leaves one row in the bell.
      addNotice(AppNotice(
        id: (noticeId != null && noticeId.isNotEmpty)
            ? noticeId
            : 'push-${DateTime.now().millisecondsSinceEpoch}',
        kind: NoticeKind.general,
        title: title,
        body: body,
      ));
    };
    auth.addListener(_onAccountChanged);
    auth.addListener(notifyListeners);
    // The push registration belongs to every start, not only to a change of
    // account. A session that was restored is not a change: nothing notifies,
    // _onAccountChanged is never called, and a signed-in phone that simply
    // opens the app never asked for a token at all. The write is an upsert on
    // the token's own document, so running it once per start costs one PATCH
    // and cannot duplicate anything.
    if (AccountScope.uid.isNotEmpty) {
      unawaited(startPush(
        uid: auth.user?.id,
        email: auth.user?.email,
        idToken: auth.token,
      ));
      // The number the admin shows beside this account. Written on every
      // start, like the token: a phone that simply opens the app is exactly
      // the case where the admin needs to know which build it is on.
      unawaited(reportAppVersion(
        uid: auth.user?.id ?? '',
        idToken: auth.token,
      ));
    }
    DartLog.line('dart: favourites started');
    await _loadFavorites();
    await _yieldToTheOpening();
    DartLog.line('dart: sections started');
    await _announceSections();
    await _yieldToTheOpening();
    DartLog.line('dart: tool check started');
    await _checkNewTools();
    DartLog.line('dart: startup reads finished');
    locked = lock.enabled;
    // What he chose last time comes back before the first frame: language,
    // look, and whether the welcome screen has already been answered.
    DartLog.line('dart: settings read started');
    try {
      final prefs = await SharedPreferences.getInstance();
      ar = await AccountScope.getBool('ms_lang_ar') ?? true;
      themeMode = await AccountScope.getString('ms_theme') ?? 'system';
      themePinned = themeMode != 'system';
      // Once the screen has been answered the flag is on the device and it
      // never comes back by itself. This build is the first to ask, so an
      // install that has never seen it gets it once.
      onboarded = prefs.getBool('ms_onboarded') ?? false;
      permsAsked = prefs.getBool('ms_perms_asked') ?? false;
    } catch (_) {}
    ready = true;
    dark = themeMode == 'system'
        ? WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark
        : themeMode == 'dark';
    appDark.value = dark;
    DartLog.line('dart: settings read finished');
    await _rememberTheme();
    DartLog.line('dart: theme remembered');
    // The tools follow the app's theme, never the other way round: opening a
    // tool that happened to be dark used to flip the whole app to dark, and
    // leaving it left the app light while he had chosen dark.
    toolDark.addListener(_noteToolTheme);
    notifyListeners();
  }

  /// Android draws its own splash before Flutter exists, and it can only take
  /// the right colour if it knows which theme the app is in. The choice is
  /// written where the activity can read it at launch (MainActivity does).
  Future<void> _rememberTheme() async {
    try {
      await AccountScope.setBool('ms_dark', dark);
    } catch (_) {}
    // The same value outside any account, so the opening can read it before
    // the account is known and paint in the right theme from its first frame.
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('ms_dark_global', dark);
    } catch (_) {}
    // The Windows runner paints the window before Flutter exists, so it needs
    // the colour in a place it can read without the engine: a small file
    // beside the window state it keeps itself.
    if (!kIsWeb && Platform.isWindows) {
      try {
        final base = Platform.environment['LOCALAPPDATA'];
        if (base != null && base.isNotEmpty) {
          final dir = Directory('$base\\M.Shaban');
          if (!await dir.exists()) await dir.create(recursive: true);
          await File('${dir.path}\\theme.txt')
              .writeAsString(dark ? 'dark' : 'light');
        }
      } catch (_) {}
    }
    // The window's title icon is the app's one icon, the same in both themes.
    setWindowIcon(BrandIcon.ico);
  }

  /// The signed-in account changed, or he signed out. Everything the app
  /// remembers is reloaded from that account's own namespace, so nothing of
  /// one account is ever shown under another.
  String _scopeUid = '';

  Future<void> _onAccountChanged() async {
    final uid = auth.user?.id ?? '';
    if (uid == _scopeUid) return;
    _scopeUid = uid;
    // Push follows the account: the token is written against whoever is signed
    // in, and a signed-out phone stops receiving that account's messages.
    if (uid.isEmpty) {
      unawaited(stopPush(idToken: auth.token));
    } else {
      unawaited(startPush(
        uid: uid,
        email: auth.user?.email,
        idToken: auth.token,
      ));
      unawaited(reportAppVersion(uid: uid, idToken: auth.token));
    }
    await AccountScope.use(uid);
    favorites.clear();
    notices.clear();
    await _loadNotices();
    await drainPushNotices();
    await _loadFavorites();
    try {
      ar = await AccountScope.getBool('ms_lang_ar') ?? true;
      themeMode = await AccountScope.getString('ms_theme') ?? 'system';
      themePinned = themeMode != 'system';
      dark = themeMode == 'system'
          ? WidgetsBinding.instance.platformDispatcher.platformBrightness ==
              Brightness.dark
          : themeMode == 'dark';
      appDark.value = dark;
    } catch (_) {}
    await _rememberTheme();
    await _announceSections();
    await _checkNewTools();
    notifyListeners();
  }

  /// A tool page reported its own theme. Noted, and nothing else: the app's
  /// theme is his choice, and a tool never makes it for him.
  void _noteToolTheme() {}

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
    setLang(!ar);
  }

  /// The language, kept on the device so the next launch opens the same way.
  Future<void> setLang(bool value) async {
    ar = value;
    notifyListeners();
    try {
      await AccountScope.setBool('ms_lang_ar', ar);
    } catch (_) {}
  }

  /// 'light', 'dark' or 'system', kept on the device. 'system' hands the
  /// choice back to the phone and follows it live.
  Future<void> setThemeMode(String mode) async {
    themeMode = mode;
    themePinned = mode != 'system';
    dark = mode == 'system'
        ? WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark
        : mode == 'dark';
    appDark.value = dark;
    notifyListeners();
    await _rememberTheme();
    try {
      await AccountScope.setString('ms_theme', mode);
    } catch (_) {}
  }

  /// The bell survives a close: the list is written to the account's own
  /// store, so a notice is still there the next time he opens the app.
  static const String _noticesKey = 'ms_notices';

  Future<void> _loadNotices() async {
    try {
      final raw = await AccountScope.getStringList(_noticesKey);
      if (raw == null || raw.isEmpty) return;
      final loaded = <AppNotice>[];
      for (final line in raw) {
        final m = jsonDecode(line);
        if (m is Map<String, dynamic>) {
          final n = AppNotice.fromJson(m);
          if (n != null) loaded.add(n);
        }
      }
      notices
        ..clear()
        ..addAll(loaded);
      notifyListeners();
    } catch (_) {
      // A store that cannot be read leaves the bell empty, never broken.
    }
  }

  Future<void> _saveNotices() async {
    try {
      final lines =
          notices.take(50).map((n) => jsonEncode(n.toJson())).toList();
      await AccountScope.setStringList(_noticesKey, lines);
    } catch (_) {}
  }

  /// A push that arrived while the app was closed was left in a device-level
  /// queue by the background isolate, which has no account to file it under.
  /// The first start after it moves those lines into this account's bell.
  Future<void> drainPushNotices() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(kPushPendingKey);
      if (raw == null || raw.isEmpty) return;
      for (final line in raw) {
        final m = jsonDecode(line);
        if (m is! Map<String, dynamic>) continue;
        final title = (m['title'] as String?) ?? '';
        final body = (m['body'] as String?) ?? '';
        if (title.isEmpty && body.isEmpty) continue;
        addNotice(AppNotice(
          id: (m['id'] as String?) ?? 'push-${title.hashCode}-${body.hashCode}',
          kind: NoticeKind.general,
          title: title,
          body: body,
        ));
      }
      await prefs.remove(kPushPendingKey);
    } catch (_) {}
  }

  /// The first-run permission step has been answered, whether granted or not.
  Future<void> finishPermissions() async {
    permsAsked = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('ms_perms_asked', true);
    } catch (_) {}
  }

  /// The welcome screen has been answered: it never comes back on its own.
  Future<void> finishOnboarding() async {
    onboarded = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('ms_onboarded', true);
    } catch (_) {}
  }

  /// The phone switched between light and dark while the app is running.
  void followSystem(bool systemDark) {
    if (themeMode != 'system' || dark == systemDark) return;
    dark = systemDark;
    appDark.value = dark;
    notifyListeners();
  }

  void toggleTheme() {
    setThemeMode(dark ? 'light' : 'dark');
  }

  void markUsed(String toolId) {
    recent.remove(toolId);
    recent.insert(0, toolId);
    if (recent.length > 4) recent.removeLast();
    notifyListeners();
  }

  /// Adds a notice unless the same one is already waiting.
  void addNotice(AppNotice notice) {
    if (notices.any((n) => n.id == notice.id)) return;
    notices.insert(0, notice);
    unawaited(_saveNotices());
    notifyListeners();
  }

  void markNoticeRead(AppNotice notice) {
    if (notice.read) return;
    notice.read = true;
    unawaited(_saveNotices());
    notifyListeners();
  }

  /// Empties the bell: every message goes, not just the unread flag. The store
  /// is written empty rather than deleted, so the account cannot inherit an old
  /// list on the next launch, and the badge goes with the list because it counts
  /// what is unread in it.
  void clearNotices() {
    if (notices.isEmpty) return;
    notices.clear();
    unawaited(_saveNotices());
    notifyListeners();
  }

  void markNoticesRead() {
    if (notices.every((n) => n.read)) return;
    for (final n in notices) {
      n.read = true;
    }
    unawaited(_saveNotices());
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

/// The moment between the opening and the app: the reads are landing, and
/// there is nothing to animate. One colour and one small spinner, on purpose -
/// anything drawn here competes with the very work it is waiting for.
class _StartupLoading extends StatelessWidget {
  const _StartupLoading();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppColors(dark);
    return Scaffold(
      backgroundColor: c.page,
      body: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.2, color: c.accent),
        ),
      ),
    );
  }
}

class _MSAppState extends State<MSApp> with WidgetsBindingObserver {
  late final AppState _state = widget.state ?? AppState();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The reads do not start here any more. They start when the opening has
    // finished playing, so nothing the app reads can hold its frames still.
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }


  /// The phone's theme changed: the app follows it live, header included.
  @override
  void didChangePlatformBrightness() {
    _state.followSystem(
      WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark,
    );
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
            // The update prompt is opened from the root, not from whatever
            // page happens to be on screen: a page that goes away must never
            // be the reason he never hears about a new version.
            navigatorKey: kAppNavigatorKey,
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

/// The app's own navigator, reachable from outside any page.
final GlobalKey<NavigatorState> kAppNavigatorKey = GlobalKey<NavigatorState>();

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
    // A sign-out that could not kill the device's push token (no network, most
    // likely) is finished here: the token stays alive until it is, and a token
    // that is alive keeps receiving the account that left.
    unawaited(flushPushSignOut());
    // The opening ends when its own animation ends, not on a stopwatch: on a
    // cold start the pictures take a moment to decode, and a fixed cut landed
    // before the name and the badge had appeared, so the opening looked like
    // it was not there at all. This timer is only the safety cap.
    _timer = Timer(const Duration(seconds: 6), _introFinished);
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
      // Locked again: the next return may offer the fingerprint once more.
      _biometricOffered = false;
    } else if (state == AppLifecycleState.resumed) {
      unawaited(flushPushSignOut());
      if (app.locked) _promptBiometric();
    }
  }

  /// The opening has finished playing (or waited long enough): show the app.
  void _introFinished() {
    if (!mounted || !_splash) return;
    setState(() => _splash = false);
    // Now that the opening is over, everything it used to compete with starts:
    // secure storage, local auth, the account, the favourites, the sections.
    // The app shows a quiet loading screen until they land, which is the price
    // of an opening that never stutters.
    final app = AppScope.of(context);
    if (!app.ready) app.init();
    _promptBiometric();
  }

  /// True while a fingerprint sheet is on screen, and true once it has been
  /// offered for this lock.
  bool _biometricBusy = false;
  bool _biometricOffered = false;

  /// The fingerprint, once per lock, with the passcode as the way through.
  ///
  /// The sheet itself makes the app go inactive and then resume, so asking on
  /// every resume meant a cancelled fingerprint came straight back up - the
  /// student could never reach the passcode. Now a cancel, a refusal or a
  /// system lockout lands on the passcode screen instead, and the sheet only
  /// comes back when the app locks again or he asks for it.
  Future<void> _promptBiometric() async {
    final app = AppScope.of(context);
    if (!app.locked || !app.lock.biometricsAvailable) return;
    if (_biometricBusy || _biometricOffered) return;
    _biometricBusy = true;
    _biometricOffered = true;
    var ok = false;
    try {
      ok = await app.lock.tryBiometric(S(app.ar).unlockFingerprint);
    } catch (_) {
      ok = false;
    } finally {
      _biometricBusy = false;
    }
    if (!mounted) return;
    if (ok) {
      setState(app.unlock);
      return;
    }
    if (app.lock.hasPasscode) _passcode();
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
    if (_splash) return SplashScreen(onDone: _introFinished);
    // The reads land after the opening now, so the lock is only known here:
    // offer the fingerprint the first time the app is ready and locked.
    if (app.ready && app.locked && !_biometricOffered) {
      _biometricOffered = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _promptBiometric());
    }
    // The opening is over and the reads are still landing: a plain screen, no
    // animation, no pictures to decode, nothing that competes with them.
    if (!app.ready) return const _StartupLoading();
    // A fresh install answers two questions before it sees the app: the
    // language it speaks and the way it looks.
    if (!app.onboarded) return const WelcomePage();
    if (!app.permsAsked) return const FirstRunPermissionsPage();
    // The account comes first: no signed-in account, no app. A stored account
    // opens it even with no connection, since the tools work offline.
    if (!app.auth.ready) return SplashScreen(onDone: _introFinished);
    if (!app.auth.signedIn) return AuthPage(auth: app.auth);
    if (app.locked) {
      return LockScreen(
        s: s,
        biometricsAvailable: app.lock.biometricsAvailable,
        // A deliberate tap always gets another try, even after a cancel.
        onBiometric: () {
          _biometricOffered = false;
          _promptBiometric();
        },
        onPasscode: _passcode,
      );
    }
    return const RootShell();
  }
}

/// Home / Tools / Favorites / Settings behind the bottom bar.
class RootShell extends StatefulWidget {
  const RootShell({super.key, this.desktopOverride});

  /// Set by a render test that needs the phone layout on a desktop machine.
  /// The build never passes it, so the real window is never affected.
  final bool? desktopOverride;

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> with WidgetsBindingObserver {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A tap on a notification is routed here whether the app was open or was
    // started by the tap: one place decides what a payload points at.
    onNotificationTap = _onNotificationPayload;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // A push the app was started by. FCM answers this once, and the answer
      // can come before this screen exists - push.dart holds it for exactly
      // that case instead of dropping it.
      final tapped = takePushTapPayload();
      if (tapped != null) await _onNotificationPayload(tapped);
      if (!mounted) return;
      // A notification the app drew itself: that plugin keeps its payload.
      final launched = await takeLaunchPayload();
      if (!mounted) return;
      if (launched != null) await _onNotificationPayload(launched);
      // On the first launch after the welcome screen, one short line asks for
      // the notification permission. Nothing else is ever requested.
      await maybeAskForNotifications(context);
      if (!mounted) return;
      // Then the news check, which raises a notification only for something
      // that was not announced before.
      unawaited(checkForNews(foreground: true));
      if (!mounted) return;
      _startUpdateChecks();
      _startForcedUpdateChecks();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // A message that arrived while the app sat in the background was left in
    // the device queue by the background isolate, which has no account to file
    // it under. Coming back to the front is the moment to move it into the
    // bell - not only the next cold start, which may be days away.
    if (!mounted) return;
    AppScope.of(context).drainPushNotices();
    // And the update he was sent to the browser for is in front of him again
    // the moment he comes back: «تحميل خارجي» used to be a way to keep using
    // the old build until the next half-hour check.
    unawaited(maybeShowAppUpdate(context, ar: AppScope.of(context).ar));
    // The forced-update path has its own trigger: a different source and a
    // different screen, and it must not depend on the window above.
    _checkForcedUpdate();
  }

  Timer? _updateFirst;
  Timer? _updateEvery;
  Timer? _forcedFirst;
  Timer? _forcedEvery;

  /// The forced-update check runs on its own clock, apart from the update
  /// window's: eight seconds after the shell is up (not while the opening is
  /// still playing), then every half hour, and on every return to the front.
  /// What it looks for is one number, and nothing else.
  void _startForcedUpdateChecks() {
    _forcedFirst?.cancel();
    _forcedEvery?.cancel();
    _forcedFirst = Timer(const Duration(seconds: 8), _checkForcedUpdate);
    _forcedEvery = Timer.periodic(
        const Duration(minutes: 30), (_) => _checkForcedUpdate());
  }

  void _checkForcedUpdate() {
    if (!mounted) return;
    final root = kAppNavigatorKey.currentContext;
    if (root == null) return;
    final state = AppScope.of(root);
    // A locked phone is not the place for it, and a signed-out one has no token
    // to read the document with.
    if (state.locked || state.auth.user == null) return;
    unawaited(checkForcedUpdate(root, token: state.auth.token, ar: state.ar));
  }

  /// The update check runs by itself on both platforms: two seconds after the
  /// app is up (not while the opening is still playing), then every half hour
  /// for as long as it stays open. He never has to press anything - the one
  /// place he could press was Settings, and that is exactly how a published
  /// version went unnoticed.
  void _startUpdateChecks() {
    // The files the Windows installer renamed during the last update are
    // deleted the first time the new build opens, so the folder stays clean
    // for anyone who never restarts the machine.
    unawaited(cleanInstallLeftovers());
    _updateFirst?.cancel();
    _updateEvery?.cancel();
    final timers = startUpdateChecks(
      () => kAppNavigatorKey.currentContext,
      arOf: (root) => AppScope.of(root).ar,
      onFound: (update) {
        final root = kAppNavigatorKey.currentContext;
        if (root == null) return;
        final state = AppScope.of(root);
        state.addNotice(AppNotice(
          id: 'update-${update.version}',
          kind: NoticeKind.update,
          title: state.ar
              ? 'التطبيق اتحدّث'
              : 'The app has been updated',
          body: state.ar
              ? 'نزّل النسخة الجديدة عشان الأدوات الجديدة توصلك.'
              : 'Download the new version to get the new tools.',
          updateAvailable: true,
        ));
      },
    );
    _updateFirst = timers[0];
    _updateEvery = timers[1];
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _updateFirst?.cancel();
    _updateEvery?.cancel();
    _forcedFirst?.cancel();
    _forcedEvery?.cancel();
    super.dispose();
  }

  void _go(int i) {
    // Subscriptions is a page of its own, not a tab: it has its own back
    // arrow, and the sidebar highlight stays on whatever tab he was on.
    if (i == 4) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SubscriptionsPage(
            ar: AppScope.of(context).ar,
            accountId: AppScope.of(context).auth.user?.id ?? '',
          ),
        ),
      );
      return;
    }
    setState(() => _index = i);
  }

  void _openConverter(BuildContext context) {
    final state = AppScope.of(context);
    state.markUsed('units');
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ConverterPage()),
    );
  }

  /// What a tapped notification points at. `update` is the update card the
  /// bell already knows, `tools` is the tools tab, and anything else is a tool
  /// id written as `tool:<id>`.
  Future<void> _onNotificationPayload(String payload) async {
    if (!mounted) return;
    final route = routePayload(payload);
    switch (route.target) {
      case NotificationTarget.update:
        await maybeShowAppUpdate(context, ar: AppScope.of(context).ar);
      case NotificationTarget.tools:
        _go(1);
      case NotificationTarget.tool:
        for (final card in kCards) {
          if (card.id != route.toolId) continue;
          if (!mounted) return;
          await openTool(context, card);
          return;
        }
      case NotificationTarget.notices:
        await _openNotifications(context, noticeId: route.toolId);
      case NotificationTarget.unknown:
        // A payload this build does not know still lands somewhere useful:
        // the list, without marking anything read behind his back.
        await _openNotifications(context, markAll: false);
    }
  }

  /// Opens the bell. With a notice id it lands on that message: it is marked
  /// read, and the page scrolls to it. A tap can arrive before the message was
  /// moved out of the queue the background isolate left, so the queue is
  /// drained once here and looked at again; if it is still not there the list
  /// still opens, never a dead end.
  Future<void> _openNotifications(
    BuildContext context, {
    String? noticeId,
    bool markAll = true,
  }) async {
    final state = AppScope.of(context);
    if (noticeId == null) {
      if (markAll) state.markNoticesRead();
      if (!context.mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const NotificationsPage()),
      );
      return;
    }
    AppNotice? notice;
    for (final n in state.notices) {
      if (n.id == noticeId) {
        notice = n;
        break;
      }
    }
    if (notice == null) {
      await state.drainPushNotices();
      for (final n in state.notices) {
        if (n.id == noticeId) {
          notice = n;
          break;
        }
      }
    }
    if (notice != null) state.markNoticeRead(notice);
    if (!context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => NotificationsPage(focusId: noticeId)),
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

    // A desktop window has room for a real sidebar, which is the shape he
    // picked for the Windows build. The phone keeps its bottom bar.
    final desktop = widget.desktopOverride ??
        (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS));

    final pages = <Widget>[
      HomePage(
        onOpenTool: (tool) => openTool(context, tool),
        onOpenNotifications: () => _openNotifications(context),
        onOpenQuick: (q) => _openQuick(context, q),
        onAccount: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AccountPage()),
        ),
        // The sidebar already carries the account, so the top bar on a
        // desktop window is the bell and the lockup alone.
        showAccount: !desktop,
      ),
      ToolsPage(onOpenTool: (tool) => openTool(context, tool)),
      const FavoritesPage(),
      // The arrow in the settings header goes back to the home tab: settings
      // is a tab, not a pushed page, so a plain pop did nothing.
      SettingsPage(onBack: () => _go(0), showLockup: !desktop),
    ];

    if (desktop) {
      return Scaffold(
        backgroundColor: c.page,
        body: Row(
          children: [
            _SideBar(
              index: _index,
              s: s,
              colors: c,
              onSelect: _go,
              onCentre: () => _openConverter(context),
              accountName: state.auth.user == null
                  ? null
                  : (state.auth.user!.name.isNotEmpty
                      ? state.auth.user!.name
                      : state.auth.user!.email),
              accountEmail: state.auth.user?.email,
              accountPhoto: state.auth.user?.photo,
              onAccount: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AccountPage()),
              ),
            ),
            Expanded(
              child: IndexedStack(index: _index, children: pages),
            ),
          ],
        ),
      );
    }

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

/// The desktop sidebar: his lockup at the top, the same four destinations, and
/// the converter at the bottom. Light, like the mock he chose.
class _SideBar extends StatelessWidget {
  const _SideBar({
    required this.index,
    required this.s,
    required this.colors,
    required this.onSelect,
    required this.onCentre,
    required this.accountName,
    required this.accountEmail,
    required this.accountPhoto,
    required this.onAccount,
  });

  final int index;
  final String? accountName;
  final String? accountEmail;
  final String? accountPhoto;
  final VoidCallback onAccount;
  final S s;
  final AppColors colors;
  final void Function(int) onSelect;
  final VoidCallback onCentre;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 216,
      decoration: BoxDecoration(
        color: colors.card,
        border: BorderDirectional(
          end: BorderSide(color: colors.separator),
        ),
      ),
      child: SafeArea(
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Who is signed in, where the lockup used to be: the account, not
          // the logo, is what belongs at the top of his own sidebar.
          if (accountEmail != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 16, 10, 12),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onAccount,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: colors.page,
                          backgroundImage: accountPhoto != null &&
                                  accountPhoto!.isNotEmpty
                              ? NetworkImage(accountPhoto!)
                              : null,
                          child: accountPhoto != null && accountPhoto!.isNotEmpty
                              ? null
                              : Icon(Icons.person, size: 19, color: colors.secondary),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                accountName ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: colors.text,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                accountEmail!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: colors.secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (accountEmail == null)
            const SizedBox(height: 10),
          Divider(height: 1, color: colors.separator),
          // The four destinations scroll instead of pushing the bottom block
          // out of the window: a short window must never clip the button.
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  _sideItem(0, Icons.home_rounded, s.navHome),
                  _sideItem(1, Icons.grid_view_rounded, s.navTools),
                  _sideItem(2, Icons.star_rounded, s.navFavorites),
                  _sideItem(4, Icons.play_circle_outline_rounded, s.navSubscriptions),
                  _sideItem(3, Icons.settings_rounded, s.navSettings),
                  // Last two in the list, next to each other: Settings, then
                  // support. They are part of the list, not pinned to the
                  // bottom of the window, and everything under them is space.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 2, 8, 2),
                    child: Hover(
                      radius: 11,
                      shadow: false,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(11),
                        onTap: () => Support.open(context, ar: s.ar),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 11),
                          child: Row(
                            children: [
                              Icon(Icons.support_agent_rounded,
                                  size: 19, color: colors.secondary),
                              const SizedBox(width: 11),
                              // The Arabic line is longer than the English one
                              // and the rail is narrow: the words take what is
                              // left and shorten instead of running past the
                              // edge. English fits, so nothing moves there.
                              Expanded(
                                child: Text(
                                  s.ar ? 'تواصل مع الدعم' : 'Contact support',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: colors.text,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            child: SizedBox(
              height: 42,
              child: FilledButton.icon(
                onPressed: onCentre,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: Text(
                  'Converter',
                  style: const TextStyle(fontSize: 12.5),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: kBlue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Text(
              s.designedBy,
              style: TextStyle(fontSize: 9.5, color: colors.secondary),
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _sideItem(int i, IconData icon, String label) {
    final on = i == index;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Hover(
        radius: 11,
        shadow: false,
        child: Material(
        color: on ? kBlue.withValues(alpha: 0.12) : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () => onSelect(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
            child: Row(
              children: [
                Icon(icon, size: 19, color: on ? kBlue : colors.secondary),
                const SizedBox(width: 11),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    color: on ? kBlue : colors.text,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// The nav he approved: no bar at all. The four destinations sit as plain
/// icon + label straight on the page background, evenly spread, and the
/// converter keeps the centre slot as a free-standing circle, slightly larger
/// than the icons.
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
      height: 62 + bottom,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Row(
          children: [
            _item(0, Icons.home_outlined, s.navHome),
            _item(1, Icons.grid_view_rounded, s.navTools),
            Expanded(child: Center(child: _centre())),
            _item(2, Icons.star_border_rounded, s.navFavorites),
            _item(3, Icons.settings_outlined, s.navSettings),
          ],
        ),
      ),
    );
  }

  /// The converter, free-standing in the middle: no bar behind it, no ring.
  Widget _centre() {
    return GestureDetector(
      onTap: onCentre,
      child: Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: kBlue,
          boxShadow: [
            BoxShadow(
              color: kBlue.withValues(alpha: 0.30),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: const Icon(Icons.swap_horiz_rounded,
            color: Colors.white, size: 26),
      ),
    );
  }

  Widget _item(int i, IconData icon, String label) {
    final selected = index == i;
    final color = selected ? kBlue : colors.secondary;
    return Expanded(
      child: InkWell(
        onTap: () => onSelect(i),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 23, color: color),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

