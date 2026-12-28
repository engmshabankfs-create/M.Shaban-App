import 'package:shared_preferences/shared_preferences.dart';

/// The name a lesson's place is kept under: the package it arrived in and the
/// file itself. The same file picked again is the same lesson, wherever on the
/// disk it sits. The title is not used, because a course can carry more than
/// one lesson.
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

  /// Under this many seconds nothing is worth remembering. Opening a lesson by
  /// mistake and leaving it does not move the place he actually stopped at.
  static const int minResume = 5;

  /// Within this many seconds of the end the lesson counts as finished. A last
  /// few seconds are credits and the closing frame, and coming back to them
  /// would mean the lesson never starts again.
  static const int endSlack = 3;

  static String _posKey(String lesson) => '$_posPrefix$lesson';

  static String _doneKey(String lesson) => '$_donePrefix$lesson';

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

  /// Forgets one lesson: what a deleted course leaves behind.
  static Future<void> clear(String lesson) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_posKey(lesson));
      await prefs.remove(_doneKey(lesson));
    } catch (_) {}
  }
}
