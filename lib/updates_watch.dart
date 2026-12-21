import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'notify.dart';
import 'theme.dart';
import 'update_check.dart' show kAppVersion, latestReleaseVersion;

/// The small file the site carries: the newest published version and the ids
/// of the tools it ships. It is written by the same step that publishes a
/// release, so it cannot drift from what is actually there.
const String kNewsFeedUrl =
    'https://engmshabankfs-create.github.io/M.Shaban/app/version.json';

const String _taskName = 'msNewsCheck';
const String _uniqueName = 'ms-news-check';
const String _seenVersion = 'ms_news_version';
const String _seenTools = 'ms_news_tools';
const String _asked = 'ms_notify_asked';

/// What the site's version.json says.
class NewsFeed {
  const NewsFeed({required this.version, required this.tools});

  final String version;
  final List<String> tools;

  static NewsFeed? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final version = raw['version'];
    if (version is! String || version.trim().isEmpty) return null;
    final tools = <String>[];
    final list = raw['tools'];
    if (list is List) {
      for (final t in list) {
        if (t is String && t.trim().isNotEmpty) tools.add(t.trim());
      }
    }
    return NewsFeed(version: version.trim(), tools: tools);
  }
}

/// Reads the feed. Null on any problem at all: no network, no file, bad JSON.
/// The check never surfaces an error - a failed check is not news.
Future<NewsFeed?> _fetchFeed() async {
  HttpClient? client;
  try {
    client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    final request = await client.getUrl(Uri.parse(kNewsFeedUrl));
    request.headers.set('User-Agent', 'M.Shaban-App');
    final response = await request.close().timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) return null;
    final body = await response.transform(utf8.decoder).join();
    return NewsFeed.fromJson(jsonDecode(body));
  } catch (_) {
    return null;
  } finally {
    client?.close(force: true);
  }
}

List<int> _parts(String v) {
  final core = v.split('+').first.split('-').first.trim();
  final out = <int>[];
  for (final p in core.split('.')) {
    final n = int.tryParse(p.trim());
    if (n == null) return const [];
    out.add(n);
  }
  return out;
}

bool _isNewer(String candidate, String installed) {
  final a = _parts(candidate);
  final b = _parts(installed);
  if (a.isEmpty || b.isEmpty) return false;
  for (var i = 0; i < 3; i++) {
    final l = i < a.length ? a[i] : 0;
    final r = i < b.length ? b[i] : 0;
    if (l != r) return l > r;
  }
  return false;
}

/// The names shown in a notification when a tool appears. The keys are the
/// ids used in tools_data.dart; a tool added there with an id this map does
/// not know still gets its notification, it just shows the id itself.
const Map<String, String> _toolNames = {
  'esp-pwa': 'حاسبة الضغط الإستاتيكي',
  'hap-loads': 'إدخال بيانات أحمال HAP',
  'cooling-loads': 'أحمال التبريد الاسترشادية',
  'sprinkler': 'أقطار مواسير الرشاشات',
  'ai': 'مواقع الذكاء الاصطناعي المجانية',
  'units': 'تحويل الوحدات',
  'interview': 'أسئلة إنترفيو',
};

/// The version to announce: the newer of the site's feed and the release notes.
/// A blank or unreadable number never wins, so a stale or missing feed can
/// never silence a real release.
String newestVersion(String feedVersion, String? published) {
  if (published == null || published.trim().isEmpty) return feedVersion;
  if (feedVersion.trim().isEmpty) return published;
  return _isNewer(published, feedVersion) ? published : feedVersion;
}

/// One check: read the feed, and raise at most one notification for a newer
/// version and at most one for tools that were not there before. Everything
/// already announced is remembered, so the same news never repeats.
Future<void> checkForNews({bool foreground = false}) async {
  if (!Platform.isAndroid) return;
  final feed = await _fetchFeed();

  // The release notes on GitHub are the authority on what was published; the
  // site's version.json is only a convenience and can lag behind a release.
  // Whichever number is newer is the one announced, so the notification can
  // never be silenced by a file nobody edited - and a missing feed no longer
  // stops the check either.
  final published = await latestReleaseVersion();
  if (feed == null && published == null) return;
  final latest = newestVersion(feed?.version ?? '', published);
  final tools = feed?.tools ?? const <String>[];
  final prefs = await SharedPreferences.getInstance();

  final seenVersion = prefs.getString(_seenVersion);
  final seenTools = prefs.getStringList(_seenTools);

  // First run on this phone: remember what is already there, say nothing.
  if (seenVersion == null) {
    await prefs.setString(_seenVersion, latest);
    await prefs.setStringList(_seenTools, tools);
    return;
  }

  if (_isNewer(latest, kAppVersion) && latest != seenVersion) {
    // The moment there is real news is the moment to ask, if the phone has
    // never allowed notifications. Asked once per version, and only from the
    // open app - Android ignores the prompt from a background task.
    // Notifications are always on in the app; the only gate is Android's own
    // permission. When there is real news and the phone has never allowed it,
    // ask the OS right then - the OS itself decides how many times it shows.
    if (foreground && !await notificationsAllowed()) {
      await askNotifications();
    }
    await showNews(
      id: 1001,
      title: 'نسخة جديدة من M.Shaban',
      body: 'الإصدار $latest نزل. اضغط لتحديث التطبيق.',
      payload: 'update',
    );
    await prefs.setString(_seenVersion, latest);
  }

  final known = (seenTools ?? const <String>[]).toSet();
  final added = tools.where((t) => !known.contains(t)).toList();
  if (known.isNotEmpty && added.isNotEmpty) {
    final names = added.map((t) => _toolNames[t] ?? t).join('، ');
    await showNews(
      id: 1002,
      title: 'أداة جديدة في M.Shaban',
      body: added.length == 1 ? '$names اتضافت.' : '$names اتضافوا.',
      payload: 'tools',
    );
  }
  if (added.isNotEmpty) {
    await prefs.setStringList(_seenTools, {...known, ...tools}.toList());
  }
}

/// The background side: WorkManager asks Android to run [newsCallbackDispatcher]
/// about every six hours, network permitting, whether or not the app is open.
@pragma('vm:entry-point')
void newsCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    await initNotifications();
    await checkForNews();
    return true;
  });
}

/// Schedules the periodic check. Called once at startup; registering the same
/// unique name again keeps the existing schedule instead of stacking another.
Future<void> startNewsWatch() async {
  if (!Platform.isAndroid) return;
  try {
    await Workmanager().initialize(newsCallbackDispatcher);
    await Workmanager().registerPeriodicTask(
      _uniqueName,
      _taskName,
      frequency: const Duration(hours: 6),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      constraints: Constraints(networkType: NetworkType.connected),
    );
  } catch (_) {
    // Without a schedule the app still checks every time it opens.
  }
}

/// The one-time ask, in the app's own style, on the first launch after the
/// welcome screen. Only notifications: nothing else is requested.
Future<void> maybeAskForNotifications(BuildContext context) async {
  if (!Platform.isAndroid) return;
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(_asked) ?? false) return;
  if (await notificationsAllowed()) {
    await prefs.setBool(_asked, true);
    return;
  }
  if (!context.mounted) return;
  final dark = Theme.of(context).brightness == Brightness.dark;
  final c = AppColors(dark);
  final yes = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (context) => AlertDialog(
      backgroundColor: c.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Icon(Icons.notifications_active_rounded, color: c.accent, size: 30),
      content: Text(
        'نبلّغك على الموبايل لما تنزل نسخة جديدة أو تتضاف أداة؟',
        textAlign: TextAlign.center,
        style: TextStyle(color: c.text, height: 1.6),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('مش دلوقتي', style: TextStyle(color: c.secondary)),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(backgroundColor: c.accent),
          child: const Text('تمام'),
        ),
      ],
    ),
  );
  await prefs.setBool(_asked, true);
  if (yes == true) {
    await askNotifications();
  }
}
