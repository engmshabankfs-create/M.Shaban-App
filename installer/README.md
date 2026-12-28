# The installer window

The window the Windows update shows: the approved blueprint design, in the
three states it has, in Arabic (right to left) and English (left to right).

It is a Flutter app of its own, in `installer/`, so that the release build in
the root of this repo is not touched by a change to the installer's look. It
draws; it does not install yet - see "What is not here" below.

## What it draws

- The window is exactly 900 x 560, frameless, one size, centred, with its own
  title bar: the M.Shaban mark at the inline start (left in English, right in
  Arabic, 52 px, 14 px in from the edge), the name and the line under it, and
  the three window buttons at the other end.
- The three states: installing (the gear turns, a percentage, a ruler-ticked
  bar and the step line), completed (the tick and the one button), failed (the
  alert, a way to close, and a way to try again).
- Every edge is a logical one, so the whole window mirrors by itself when the
  language is Arabic: the title bar, the buttons, the footer, the rings.

## How it is run

    m_shaban_installer.exe [--state=installing|completed|failed] [--percent=62] [--lang=ar|en]

- `--state` and `--percent` put the window in a state without an install
  running: that is how a person looks at the window, and how the screenshot
  test paints it.
- `--lang` is for a test. Without it the window asks the app's own setting
  (`ms_lang_ar` in its `shared_preferences.json`), and falls back to the
  Windows display language.

## The screenshots

    flutter test test/installer_shots_test.dart

paints the six windows (three states, two languages) at 900 x 560 into
`test/shots/`, from this same widget - not from a drawing.

## What is not here

Running the install. The window is the UI; handing it the real installer and
shipping it as the release asset are a separate step, because that changes what
`M.Shaban-Setup.exe` is and how the update is delivered. Until that step is
taken, nothing in the release pipeline reads this folder.
