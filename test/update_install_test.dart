// The in-app update hands the APK to the phone's own installer through
// open_filex: the plugin stages its own copy and opens the system installer on
// a content:// URI of it, with the APK type. That is the route that brings the
// install screen up on his phone. The app's own ACTION_VIEW intent, which
// replaced it on 2026-12-26, did not - 1.3.36 puts the route back.
//
// A test on a desktop host cannot reach the plugin's Android branch, so what is
// pinned here is the call itself and the absence of the intent channel.
//
//   flutter test test/update_install_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the update opens the phone installer, not the app\'s own intent', () {
    final src = File('lib/update_check.dart').readAsStringSync();
    expect(src.contains('OpenFilex.open('), isTrue,
        reason: 'the APK must be handed to open_filex');
    expect(src.contains("'application/vnd.android.package-archive'"), isTrue,
        reason: 'the installer must be opened with the APK type');
    expect(src.contains("invokeMethod<bool>('installApk'"), isFalse,
        reason: 'the hand-rolled intent channel is not the way in');
    expect(src.contains("call.method == \"installApk\""), isFalse,
        reason: 'no install request is sent to MainActivity');
  });
}
