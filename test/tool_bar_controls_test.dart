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

  // Items 5, 6, 7, 9 and 10 of the batch: one bar in every tool. The order,
  // the back arrow, the language mark and the tile are all set from here so
  // the five tools stop drawing five different bars.
  test('the bar is ordered back, undo, redo, print | guide, refresh, language',
      () {
    final js = toolThemeScript;
    for (final sel in const [
      '#appbar .ab-start > #backBtn',
      '#appbar .ab-start > .hist-undo',
      '#appbar .ab-start > .hist-redo',
      '#appbar .ab-start > #btnPrintBar',
      '#appbar .ab-end > #guideBtn',
      '#appbar .ab-end > #refreshBtn',
      '#appbar .ab-end > #langBtn',
    ]) {
      expect(js, contains(sel), reason: '$sel keeps its place');
    }
    expect(js, contains('order:1'));
    expect(js, contains('order:4'));
  });

  test('the back button always carries the word Back', () {
    final js = toolThemeScript;
    // The word is written on the control itself, in Arabic and in English,
    // and a page that wrote its own word has it replaced rather than kept.
    expect(js, contains('ms-back-word'));
    expect(js, contains("span.textContent = 'Back'"));
    expect(js, isNot(contains("'رجوع'")));
    expect(js, isNot(contains('#backLabel{display:none')));
    expect(js, contains('#backLabel{display:inline!important}'));
  });

  test('the bar runs on one timer', () {
    final js = toolThemeScript;
    expect(js, contains('msEvery('));
    expect(js, isNot(contains('setInterval(chrome, 800)')));
    expect(js, isNot(contains('setInterval(install, 900)')));
    expect(js, isNot(contains('setInterval(backWord, 1200)')));
    expect(js, contains('}, 900);'));
  });

  test('the language control carries the translate mark and a full name', () {
    final js = toolThemeScript;
    expect(js, contains('data-ms-lang'));
    expect(js, contains("'EN': 'English'"));
    expect(js, contains("'عربي': 'العربية'"));
  });

  test('every bar control gets the same box', () {
    final js = toolThemeScript;
    expect(js, contains('html body #appbar .lang-btn'));
    expect(js, contains('border-radius:10px!important'));
    expect(js, contains('width:34px!important'));
  });

  test('the home button is switched off on the element, not only by selector',
      () {
    // A tool's own !important rule beat the injected stylesheet once already.
    expect(toolThemeScript,
        contains("setProperty('display', 'none', 'important')"));
  });
}
