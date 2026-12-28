// What the app takes off a tool's bar before he ever sees it.
//
// The theme button (the app owns the theme) and the home button (it only
// opens the website inside the tool window) are hidden from one place, so a
// tool added later gets the same bar without its own edit.
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/tool_webview.dart';

void main() {
  test('the injected rule hides the theme controls and the home button', () {
    final js = toolThemeScript;
    for (final sel in const [
      '#themeBtn',
      '#btnTheme',
      '#themeToggle',
      '.theme-btn',
      '.theme-toggle',
      '.esp-themebtn',
      '#homeBtn',
    ]) {
      expect(js, contains(sel), reason: '$sel is hidden');
    }
    expect(js, contains('display:none!important'));
  });
}
