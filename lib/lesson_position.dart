import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_scope.dart';

/// The name a lesson's place is kept under: the course it belongs to and the
/// file itself. The same file picked again is the same lesson, wherever on the
/// disk it sits. The title is not used, because a course can carry more than
/// one lesson, and the course's id is what the card counts against.
String lessonKeyFor(String packageId, String path) {
  final cut = path.replaceAll('\\', '/').split('/');
  final name = cut.isEmpty ? path : cut.last;
  return '$packageId|$name';
}

/// Where each lesson stopped, kept on the machine so opening the same lesson
/// again carries on from that second instead of starting over.
///
/// One record per lesson, keyed by the lesson's own name (package, course and
/// file). Nothing is stored about the student and nothing leaves the device:
/// it is the same kind of note as the language choice, not progress reported
/// to anyone.
class LessonPosition {
  const LessonPosition._();

  static const String _posPrefix = 'ms_lesson_pos_';
  static const String _donePrefix = 'ms_lesson_done_';
  /// The device-level name this list had before it was kept per account.
  static const String _watchedBase = 'ms_lesson_watched';
  /// Set once, when the device-level progress has been handed to the account
  /// that was signed in at that moment.
  static const String _adopted = 'ms_lesson_progress_scoped';

  /// Under this many seconds nothing is worth remembering. Opening a lesson by
  /// mistake and leaving it does not move the place he actually stopped at.
  static const int minResume = 5;

  /// Within this many seconds of the end the lesson counts as finished. A last
  /// few seconds are credits and the closing frame, and coming back to them
  /// would mean the lesson never starts again.
  static const int endSlack = 3;

  /// Progress is the student's, not the device's: it is kept under the account
  /// that watched it, so a new account opens with nothing watched and signing
  /// back in brings that account's own progress with it.
  static String get _watchedKey => AccountScope.scoped(_watchedBase);

  /// The lessons that have been watched, kept in memory as well so a card can
  /// ask without waiting on the disk.
  static Set<String>? _watchedCache;

  /// Whose list [_watchedCache] is, so signing out and in as somebody else does
  /// not keep showing the first one's progress.
  static String? _watchedFor;

  static String _posKey(String lesson) => AccountScope.scoped('$_posPrefix$lesson');

  static String _doneKey(String lesson) => AccountScope.scoped('$_donePrefix$lesson');

  /// The second the lesson should open on. Zero means the beginning: either it
  /// was never opened, or it was watched to the end and a new watch starts
  /// fresh.
  static Future<int> resumeFor(String lesson) async {
    // Storage that will not answer is not a reason to refuse the lesson: the
    // player starts from the top, which is what a first watch does anyway.
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_doneKey(lesson)) ?? false) return 0;
      final seconds = prefs.getInt(_posKey(lesson)) ?? 0;
      return seconds >= minResume ? seconds : 0;
    } catch (_) {
      return 0;
    }
  }

  /// Remembers where the lesson is now. Called from the page while it plays, so
  /// a lesson left open, closed, or cut off by the battery is all the same.
  static Future<void> save({
    required String lesson,
    required double seconds,
    required double duration,
  }) async {
    final SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      return;
    }
    // Nine tenths of the lesson is watched, for the card's progress bar. The
    // rule lives here, in one place, so the bar and the resume agree.
    if (duration > 0 && seconds >= duration * 0.9) {
      await markWatched(lesson);
    }
    // A lesson watched to its end starts from the top next time.
    if (duration > 0 && duration - seconds <= endSlack) {
      await prefs.setBool(_doneKey(lesson), true);
      await prefs.remove(_posKey(lesson));
      return;
    }
    if (!seconds.isFinite || seconds < minResume) return;
    await prefs.setInt(_posKey(lesson), seconds.floor());
    // Watching it again after finishing takes the finished mark off, so the
    // next opening resumes where this watch stopped.
    if (prefs.getBool(_doneKey(lesson)) ?? false) {
      await prefs.remove(_doneKey(lesson));
    }
  }

  /// Reads the watched list once, at the start of the shelf. A disk that will
  /// not answer leaves it empty: a card then shows no progress, which is what
  /// a fresh install shows anyway.
  static Future<void> loadWatched() async {
    final ns = AccountScope.namespace;
    if (_watchedCache != null && _watchedFor == ns) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await _adoptDeviceProgress(prefs);
      _watchedCache = (prefs.getStringList(_watchedKey) ?? const <String>[])
          .toSet();
    } catch (_) {
      _watchedCache = <String>{};
    }
    _watchedFor = ns;
  }

  /// Hands progress written before this build to the account signed in right
  /// now, once. A second account on the same phone never inherits it, which is
  /// the whole point of keeping it per account.
  static Future<void> _adoptDeviceProgress(SharedPreferences prefs) async {
    if (prefs.getBool(_adopted) == true) return;
    final legacy = prefs.getStringList(_watchedBase);
    if (legacy != null && legacy.isNotEmpty) {
      await prefs.setStringList(_watchedKey, legacy);
      for (final lesson in legacy) {
        final pos = prefs.getInt('$_posPrefix$lesson');
        if (pos != null) await prefs.setInt(_posKey(lesson), pos);
        final done = prefs.getBool('$_donePrefix$lesson');
        if (done != null) await prefs.setBool(_doneKey(lesson), done);
      }
      for (final k in prefs.getKeys().toList()) {
        if (k.contains('@')) continue;
        if (k == _watchedBase ||
            k.startsWith(_posPrefix) ||
            k.startsWith(_donePrefix)) {
          await prefs.remove(k);
        }
      }
    }
    await prefs.setBool(_adopted, true);
  }

  /// Test only: forgets the in-memory list and reads it from the disk again,
  /// the way a restart does. Returns how many lessons are on it.
  @visibleForTesting
  static Future<int> reloadForTest() async {
    _watchedCache = null;
    _watchedFor = null;
    await loadWatched();
    return _watchedCache?.length ?? 0;
  }

  /// How many lessons of this course have been watched. Zero until the list
  /// has been read, and zero for a course nobody has finished a lesson of.
  static int watchedCount(String courseId) {
    final cache = _watchedCache;
    if (cache == null || courseId.isEmpty) return 0;
    final prefix = '$courseId|';
    var n = 0;
    for (final key in cache) {
      if (key.startsWith(prefix)) n++;
    }
    return n;
  }

  /// Marks a lesson watched. The rule, and the only one: a lesson counts when
  /// the player reaches nine tenths of its length, or its end. Anything less
  /// is a lesson he is still in the middle of.
  static Future<void> markWatched(String lesson) async {
    if (lesson.isEmpty) return;
    // Read what is already there first: marking one lesson must not write a
    // list that forgets the others.
    if (_watchedCache == null) await loadWatched();
    final cache = _watchedCache ?? <String>{};
    if (cache.contains(lesson)) {
      _watchedCache = cache;
      return;
    }
    cache.add(lesson);
    _watchedCache = cache;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_watchedKey, cache.toList()..sort());
    } catch (_) {}
  }

  /// Forgets one lesson: what a deleted course leaves behind.
  static Future<void> clear(String lesson) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_posKey(lesson));
      await prefs.remove(_doneKey(lesson));
    } catch (_) {}
  }
}
