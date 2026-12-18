# M.Shaban App

Native Android app that puts Mohamed Shaban's engineering tools in one place.
Built with Flutter, no web views, works fully offline.

Brand: navy `#0E3A54`, white, amber `#FFB84D`, font Cairo.

## What is in phase 1

- Splash screen with the M.Shaban logo and a small spinner (~1.5 s).
- Home screen with the six tools as cards, Arabic/English and light/dark toggles.
- **Giant Unit Converter** implemented natively: 50 categories, 576 units,
  including the temperature, API-gravity, fuel-economy and number-system
  conversions. Everything runs from the bundled `assets/units.json`.
- The other five tools show a "قريباً" (soon) sheet.
- A GitHub Actions workflow that builds a release APK on every push and
  publishes it as a release asset.

## Getting the APK

Stable download link (always the newest build):

```
https://github.com/engmshabankfs-create/M.Shaban-App/releases/latest/download/M.Shaban.apk
```

Open it on the phone and allow "install unknown apps" when Android asks.

## How a new tool is added later

1. Add a `ToolInfo` entry to `kTools` in `lib/main.dart` (name in both
   languages, subtitle, icon in `assets/`, colour, and `ready: true` when the
   tool screen exists).
2. Build the tool screen as its own file under `lib/`, for example
   `lib/esp_page.dart`, and open it from the card in `_ToolCard`.
3. Keep the tool fully offline: any data it needs goes in `assets/` and is
   declared under `flutter.assets` in `pubspec.yaml`.
4. Push to `main`. The workflow builds the APK and replaces the release asset,
   so the same download link always gives the newest build.

## Local build (optional, not needed for normal work)

```
flutter pub get
flutter create --platforms=android --org com.mshaban --project-name m_shaban_app .
flutter build apk --release
```

## Layout

```
lib/main.dart           app, theme, splash, home screen, tool list
lib/converter_page.dart unit converter screen
lib/units.dart          unit model, conversion maths, formatting
lib/strings.dart        Arabic / English strings
assets/units.json       50 categories / 576 units
assets/logo.png         M.Shaban logo (splash + launcher icon)
assets/icon_*.png       per-tool icons from the website
test/golden_test.dart   renders the splash, home and converter screens to screenshots/
test/conversions_test.dart  checks 1300+ conversions against the web tool
```
