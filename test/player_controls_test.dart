// The player's controls live in the page the loopback server serves. These
// checks keep them there: the browser's own video menu is what carried
// Download and Picture in picture, and it only exists while the element has
// the native controls.
//
// Rewritten against the page as it is today: speed runs from 1x to 3x, the
// seek bar feeds the element's own currentTime, and nothing in the page offers
// the file itself.
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/mshv.dart';

void main() {
  final page = VideoServer.pageHtml;

  test('the video element carries no native controls', () {
    // No `controls` attribute: without it the browser draws no menu at all, so
    // there is no Download and no Picture in picture to hide.
    expect(page, isNot(contains('<video id="v" controls')));
    expect(page, contains('<video id="v" playsinline'));
    expect(page, isNot(contains('controlslist')));
  });

  test('speed is on the surface, from 1x to 3x', () {
    for (final rate in <String>['1', '1.25', '1.5', '2', '2.25', '2.5', '3']) {
      expect(page, contains('data-rate="$rate"'), reason: '$rate is offered');
    }
    expect(page, isNot(contains('data-rate="0.5"')));
    expect(page, contains('v.playbackRate = r'));
  });

  test('the ten second jumps and the seek bar are there', () {
    expect(page, contains('jump(-10)'));
    expect(page, contains('jump(10)'));
    expect(page, contains('id="seek"'));
    // A seek is the element's own currentTime, which the server answers with a
    // range read: nothing is re-decrypted from the start.
    expect(page, contains('v.currentTime = Math.max(0, t)'));
    expect(page, contains('seek.value = Math.round(c / d * 1000)'));
  });

  test('nothing in the page offers the video as a file', () {
    expect(page.toLowerCase(), isNot(contains('download')));
    expect(page.toLowerCase(), isNot(contains('pictureinpicture')));
  });
}
