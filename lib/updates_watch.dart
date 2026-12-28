import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'notify.dart';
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

/// The day the update was last announced. A version is announced once, and a
/// day at most: two notifications ten minutes apart - one from here, one from
/// the push the release sends - read as the app nagging him.
const String _lastNewsDay = 'ms_news_day';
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

/// Whether a check should raise the update notice. Only a version that is
/// genuinely newer than the one installed, and not the one already announced,
/// counts - an older or unreadable number never does.
bool shouldAnnounce({
  required String latest,
  required String? seen,
  required String installed,
}) {
  if (seen == null) return false;
  if (latest == seen) return false;
  return _isNewer(latest, installed);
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
  // Windows posts the same toast through the same plugin; there is no
  // WorkManager there, so the check runs when the app opens.
  if (!notificationsSupported) return;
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

  // The notification speaks the language the app is in. Read from the same
  // preference the app writes when he picks one; a phone that never picked is
  // Arabic, which is what the app itself shows it.
  final ar = prefs.getBool('ms_lang_ar') ?? true;
  final today = DateTime.now().toIso8601String().substring(0, 10);
  final announcedToday = prefs.getString(_lastNewsDay) == today;
  if (!announcedToday &&
      shouldAnnounce(
          latest: latest, seen: seenVersion, installed: kAppVersion)) {
    // The moment there is real news is the moment to ask, if the phone has
    // never allowed notifications. Asked once per version, and only from the
    // open app - Android ignores the prompt from a background task.
    // Notifications are always on in the app; the only gate is Android's own
    // permission. When there is real news and the phone has never allowed it,
    // ask the OS right then - the OS itself decides how many times it shows.
    if (foreground && !await notificationsAllowed()) {
      await askNotifications();
    }
    // No threat in the words: the app works on the build it is on. «لازم
    // يتثبّت عشان يشتغل» belongs to the window that cannot be closed, not to a
    // notification on a lock screen.
    final upd = updateNewsText(ar: ar, version: latest);
    await showNews(
      id: 1001,
      title: upd.title,
      body: upd.body,
      payload: 'update',
    );
    await prefs.setString(_lastNewsDay, today);
    await prefs.setString(_seenVersion, latest);
  }

  final known = (seenTools ?? const <String>[]).toSet();
  final added = tools.where((t) => !known.contains(t)).toList();
  if (known.isNotEmpty && added.isNotEmpty) {
    final names = added.map((t) => _toolNames[t] ?? t).join('، ');
    final tool = toolNewsText(ar: ar, names: names, count: added.length);
    await showNews(
      id: 1002,
      title: tool.title,
      body: tool.body,
      payload: 'tools',
    );
  }
  if (added.isNotEmpty) {
    await prefs.setStringList(_seenTools, {...known, ...tools}.toList());
  }
}

/// The words of the update notification, in the language the app is in.
///
/// Pure and visible to the test: the sentences a student reads on a lock
/// screen are worth holding to both languages without a phone in the loop.
@visibleForTesting
({String title, String body}) updateNewsText(
    {required bool ar, required String version}) {
  return ar
      ? (
          title: 'تحديث متاح من M.Shaban',
          body: 'الإصدار $version جاهز. دوس عشان تحدّث التطبيق.'
        )
      : (
          title: 'An update is available from M.Shaban',
          body: 'Version $version is ready. Tap to update the app.'
        );
}

/// The words of the new-tool notification. Arabic has a dual and a plural, so
/// the count decides the verb; English only changes the noun.
@visibleForTesting
({String title, String body}) toolNewsText(
    {required bool ar, required String names, required int count}) {
  return ar
      ? (
          title: 'أداة جديدة في M.Shaban',
          body: count == 1 ? '$names اتضافت.' : '$names اتضافوا.'
        )
      : (
          title: 'A new tool in M.Shaban',
          body: count == 1 ? '$names was added.' : '$names were added.'
        );
}

/// The background side: WorkManager asks Android to run [newsCallbackDispatcher]
/// about every six hours, network permitting, whether or not the app is open.
@pragma('vm:entry-point')
void newsCallbackDispatcher() {
  // The background isolate is a second Dart engine: without this line its
  // method channels have no plugin behind them, so the notification call
  // throws and nothing ever appears on the phone.
  DartPluginRegistrant.ensureInitialized();
  Workmanager().executeTask((task, inputData) async {
    await initNotifications();
    await checkForNews();
    return true;
  });
}

/// The one periodic job the app registers: what it is called, how often it
/// runs and that it survives the app being opened again.
///
/// Six hours is deliberate. A version ships a few times a week, so six hours is
/// already far more often than the news changes, and a longer interval is more
/// likely to be allowed to run on a phone that manages background work
/// aggressively than a short one would be. [ExistingPeriodicWorkPolicy.keep]
/// means opening the app never resets the schedule, which would otherwise push
/// the next run further away every time he used it.
class NewsTask {
  const NewsTask();

  String get uniqueName => _uniqueName;
  String get taskName => _taskName;
  Duration get frequency => const Duration(hours: 6);
  ExistingPeriodicWorkPolicy get policy => ExistingPeriodicWorkPolicy.keep;
  Constraints get constraints =>
      Constraints(networkType: NetworkType.connected);
}

const NewsTask newsTask = NewsTask();

/// Schedules the periodic check. Called once at startup; registering the same
/// unique name again keeps the existing schedule instead of stacking another.
Future<void> startNewsWatch() async {
  if (!Platform.isAndroid) return;
  try {
    await Workmanager().initialize(newsCallbackDispatcher);
    await Workmanager().registerPeriodicTask(
      newsTask.uniqueName,
      newsTask.taskName,
      frequency: newsTask.frequency,
      existingWorkPolicy: newsTask.policy,
      constraints: newsTask.constraints,
    );
  } catch (_) {
    // Without a schedule the app still checks every time it opens.
  }
}

/// Asks the phone for the notification permission, once.
///
/// There is no in-app question and no in-app switch any more: notifications are
/// always on, and if he wants quiet he mutes the app from the phone's own
/// settings, which is where Android already lets him. The app only ever asks the
/// system, once, and never shows a state of its own about it.
Future<void> maybeAskForNotifications(BuildContext context) async {
  if (!Platform.isAndroid) return;
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(_asked) ?? false) return;
  await prefs.setBool(_asked, true);
  if (await notificationsAllowed()) return;
  await askNotifications();
}
