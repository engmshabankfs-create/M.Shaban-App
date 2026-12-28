// The app hands tool pages over with `viewport-fit=cover` removed.
//
// The webview sits inside a SafeArea, so the status bar is already excluded
// once; with cover, `env(safe-area-inset-top)` reports it a second time and
// every tool that pads its bar by it draws a white band at the top.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/tool_webview.dart';

void main() {
  test('the cover flag comes out of the viewport meta', () {
    const meta =
        '<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">';
    final out = stripViewportCover(meta);
    expect(out, isNot(contains('viewport-fit')));
    expect(out, contains('width=device-width'));
    expect(out, contains('initial-scale=1'));
  });

  test('a meta without the flag is left alone', () {
    const meta = '<meta name="viewport" content="width=device-width">';
    expect(stripViewportCover(meta), meta);
  });

  test('every bundled tool page loses it, and keeps its rest', () {
    final dirs = Directory('assets/tools').listSync().whereType<Directory>();
    var checked = 0;
    for (final dir in dirs) {
      for (final name in ['index.html', 'esp.html', 'esp-mobile.html']) {
        final file = File('${dir.path}/$name');
        if (!file.existsSync()) continue;
        final html = file.readAsStringSync();
        final out = stripViewportCover(html);
        expect(out, isNot(contains('viewport-fit')),
            reason: '${file.path} still carries the cover flag');
        expect(out.length, lessThanOrEqualTo(html.length));
        checked++;
      }
    }
    expect(checked, greaterThan(0), reason: 'no tool pages were checked');
  });
}
