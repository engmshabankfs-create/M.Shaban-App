/// The sample lesson, present in debug builds only.
///
/// `dart.vm.product` is true for release builds, so the debug file — the sample
/// loader and its test key — is not compiled into a release at all. That makes
/// "no demo in the artifact" a property of the build, not something to
/// remember.
export 'demo_lesson_debug.dart' if (dart.vm.product) 'demo_lesson_release.dart';
