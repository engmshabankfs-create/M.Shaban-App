# M.Shaban Staff — the staff build, as an Android app

The staff app for Windows (`staff/`) is a page in a browser window. This folder
puts the same page in an Android app, with nothing left out: the same login, the
same subscribers screen with its package filter, adding a subscriber, the
devices with the full id and copy and delete, the log, my settings, the support
screen, dark mode and the language switch.

There is one staff page. `staff/build.py` builds it, and this app carries that
build — it does not keep a copy of the page or a second version of it.

## What is here

| Path | What it is |
| --- | --- |
| `lib/main.dart` | The app: a shell around the page, no second header, no drawer. |
| `lib/staff_web.dart` | The page in a WebView, served from `assets/staff/` under an https asset origin, plus the script the app adds to the page. |
| `lib/installer.dart` | The update: download the APK with a progress card, then hand it to Android's installer. |
| `lib/shell_words.dart` | The app's own words, in the page's language. |
| `lib/version.dart` | The version this build was made from, and the release it reads. |
| `assets/shim.js` | What the app changes in the page, and why (see below). |
| `platform/MainActivity.kt` | The two answers a page cannot give: may this app install packages, and where is the switch. |
| `ci_signing.sh` | Applied to the Android project `flutter create` generates on every build. |

`assets/staff/` and `assets/icon.png` are **not** in the repo: the workflow
builds them from `staff/` and copies them in, so the app always carries the
current page and his staff icon.

## The version

One number, in one place: `CFG.version` in `staff/src/core.js`. The workflow
reads it, writes it into `pubspec.yaml` and passes it as `APP_VERSION`, so the
number in "إعداداتي", the APK's own version name and the number in the release
notes are the same one. The version code is `major*10000 + minor*100 + patch`
(1.1.2 → 10102), which only ever goes up.

## Updating

The page's own settings screen carries "تحقق من وجود تحديث", and the page checks
by itself a couple of seconds after it opens and every half hour. On a phone
that button has to do something different from the Windows one, and
`assets/shim.js` is the whole of the difference:

* it reads the release at `staff-apk-latest` instead of `staff-latest`, so a
  phone is never offered a `.exe`;
* the tap on "تحديث" downloads `M.Shaban-Staff.apk` and opens Android's
  installer instead of opening a download link.

Everything else is the page's own code: the comparison, the "there is a new
version" card, its Arabic and English words, the failed-check line. The APK is
signed with the same release key the student app uses, which is what lets a new
build install over the old one.

## Building

The workflow is `.github/workflows/staff-apk.yml`, and it is separate from the
student app's `build-apk.yml` in every way: its own trigger, its own tag
(`staff-apk-latest`), its own job. It watches `staff-app/**` and the staff page
(`staff/src/**`, `staff/fonts/**`, `staff/build.py`, the staff icon), because a
change to the page is a change to this app. The student app's pipeline watches
`lib/`, `assets/`, `test/` and its pubspec, so it never starts from a staff
commit.

A version that is already published is still built, but not published: the app
only offers an update when the release names a higher version, so publishing the
same one again would reach nobody. Bump `CFG.version` in `staff/src/core.js` to
ship.
