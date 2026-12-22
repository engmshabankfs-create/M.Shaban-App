// The player's controls live in the page the loopback server serves. These
// checks keep them there: the browser's own video menu is what carried
// Download and Picture in picture, and it only exists while the element has
// the native controls.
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

  test('speed is on the surface, up to 2x', () {
    for (final rate in <String>['0.5', '1', '1.5', '2']) {
      expect(page, contains('data-rate="$rate"'));
    }
    expect(page, contains('v.playbackRate = r'));
    expect(page, isNot(contains('data-rate="4"')));
  });

  test('the ten second jumps and the seek bar are there', () {
    expect(page, contains("jump(-10)"));
    expect(page, contains("jump(10)"));
    expect(page, contains('id="seek"'));
    // A seek is the element's own currentTime, which the server answers with a
    // range read: nothing is re-decrypted from the start.
    expect(page, contains('v.currentTime = seek.value / 1000 * d'));
  });

  test('nothing writes the video anywhere', () {
    expect(page, isNot(contains('download')));
    expect(page, isNot(contains('pictureinpicture')));
  });
}
