// The player page's two promises: a lesson wears his mark before its first
// frame, and the fullscreen button asks the app rather than a browser that
// cannot answer on Windows.
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/mshv.dart';

void main() {
  test('the player page wears the poster', () {
    final page = VideoServer.pageHtml;
    expect(page, contains('poster="__POSTER__"'),
        reason: 'the video element carries the app poster');
    expect(page, contains('<video id="v"'));
  });

  test('the fullscreen button asks the app first', () {
    final page = VideoServer.pageHtml;
    expect(page, contains("callHandler('msFullscreen'"),
        reason: 'the app is the one that can go fullscreen on Windows');
    // The browser call is only the fallback, and it comes after the app.
    final app = page.indexOf("callHandler('msFullscreen'");
    final browser = page.indexOf('el.requestFullscreen');
    expect(app, greaterThan(0));
    expect(browser, greaterThan(app),
        reason: 'requestFullscreen is the fallback, never the first move');
  });
}

// (a build with the gates shut, so nothing publishes)
