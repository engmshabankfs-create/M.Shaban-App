// The "اسأل" sheet opens and closes at once.
//
// He said it opened slowly and stuttered, and asked for it to open the
// moment he taps and close the moment he closes. The panel slid in over
// 340ms and the scrim faded over 280ms, and the text box took focus only
// after the slide finished. The slide and the fade are gone, so the sheet is
// on screen on the next frame, and the box takes focus straight away.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final path in const [
    'assets/tools/cooling-loads/index.html',
    'assets/tools/ai/index.html',
  ]) {
    group(path, () {
      late String html;
      setUpAll(() => html = File(path).readAsStringSync());

      test('the sheet does not slide in', () {
        expect(html, isNot(contains('transition:transform .34s')));
        // The panel is still parked off screen when closed; it just gets
        // there without an animation.
        expect(html, contains('translate3d(var(--chat-shift),0,0)'));
      });

      test('the chat scrim does not fade', () {
        // The scrim's own rule, whether written on one line or five: it
        // follows the pointer-events line and carries no fade.
        expect(RegExp(r'pointer-events:none;\s*transition:none').hasMatch(html),
            isTrue,
            reason: 'the scrim still fades');
      });

      test('the text box takes focus without waiting for an animation', () {
        expect(html, contains('focus({preventScroll:true})'));
        expect(html, isNot(contains('},320);')));
        expect(html, isNot(contains('}, 280);')));
      });
    });
  }
}
