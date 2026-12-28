import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/lesson_position.dart';
import 'package:m_shaban_app/mshv.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  const lesson = 'pkg-1|lesson-one.mshv';

  test('a lesson never opened starts at the top', () async {
    expect(await LessonPosition.resumeFor(lesson), 0);
  });

  test('a lesson left in the middle carries on from that second', () async {
    await LessonPosition.save(lesson: lesson, seconds: 412.7, duration: 1800);
    expect(await LessonPosition.resumeFor(lesson), 412);
  });

  test('a lesson watched to its end starts from the top again', () async {
    await LessonPosition.save(lesson: lesson, seconds: 1799.5, duration: 1800);
    expect(await LessonPosition.resumeFor(lesson), 0);
    // The stored second is gone too, not hidden behind the finished mark.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('ms_lesson_pos_$lesson'), isNull);
    expect(prefs.getBool('ms_lesson_done_$lesson'), isTrue);
  });

  test('the last three seconds count as the end', () async {
    await LessonPosition.save(lesson: lesson, seconds: 1797, duration: 1800);
    expect(await LessonPosition.resumeFor(lesson), 0);
  });

  test('four seconds before the end is still the middle', () async {
    await LessonPosition.save(lesson: lesson, seconds: 1796, duration: 1800);
    expect(await LessonPosition.resumeFor(lesson), 1796);
  });

  test('opening a lesson and leaving at once keeps the earlier place', () async {
    await LessonPosition.save(lesson: lesson, seconds: 900, duration: 1800);
    // Two seconds of a mistaken open: not a place worth remembering.
    await LessonPosition.save(lesson: lesson, seconds: 2, duration: 1800);
    expect(await LessonPosition.resumeFor(lesson), 900);
  });

  test('watching a finished lesson again resumes where that watch stopped',
      () async {
    await LessonPosition.save(lesson: lesson, seconds: 1800, duration: 1800);
    expect(await LessonPosition.resumeFor(lesson), 0);
    // He opens it again, which starts from the top, and stops at 6 minutes.
    await LessonPosition.save(lesson: lesson, seconds: 360, duration: 1800);
    expect(await LessonPosition.resumeFor(lesson), 360);
  });

  test('two lessons keep two places', () async {
    await LessonPosition.save(lesson: lesson, seconds: 100, duration: 900);
    await LessonPosition.save(
        lesson: 'pkg-1|lesson-two.mshv', seconds: 700, duration: 900);
    expect(await LessonPosition.resumeFor(lesson), 100);
    expect(await LessonPosition.resumeFor('pkg-1|lesson-two.mshv'), 700);
  });

  test('a lesson with no duration yet does not count as finished', () async {
    await LessonPosition.save(lesson: lesson, seconds: 30, duration: 0);
    expect(await LessonPosition.resumeFor(lesson), 30);
  });

  test('the page asks for the place before the first frame', () {
    final page = VideoServer.pageHtml;
    // The app fills this in with the second to open on.
    expect(page, contains('var resumeAt = __RESUME__;'));
    // The seek happens on the metadata event, not on a timer.
    expect(page, contains("v.addEventListener('loadedmetadata', function(){"));
    expect(page, contains('v.currentTime = resumeAt;'));
    // And the page reports the place back to the app.
    expect(page, contains("callHandler('msPos'"));
    expect(page, contains("v.addEventListener('ended', function(){ tellPos(true); })"));
  });
}
