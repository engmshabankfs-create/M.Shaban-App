import 'mshv.dart';

/// A release build carries no sample lesson and no test key. This file exists so
/// the demo can never be compiled into one: `demo_lesson.dart` picks it in
/// product builds, and this is the only version that ships.
const bool kHasDemo = false;

Future<MshvSource> openDemoLesson() async {
  throw StateError('no sample lesson in a release build');
}
