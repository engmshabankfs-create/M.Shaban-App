# M.Shaban App

Native Android app that puts Mohamed Shaban's engineering tools in one place.
Built with Flutter, no web views, works fully offline.

Colours come from his own site CSS: page `#F2F2F7`, cards white, blue `#007AFF`,
text `#1C1C1E`, secondary `#8A8A8E`, separators `#E5E5EA`; header uses a navy to
blue gradient. Font: Cairo.

## What is in phase 1

- Splash screen with the M.Shaban logo and a small spinner (~1.5 s).
- Home screen built to his reference design: dark blue gradient header, hero
  banner with a photo, white cards with real photos and coloured icon badges,
  a "recently used" strip and a bottom bar (Home, Tools, Favorites, Settings)
  with the converter on the centre button.
- Settings screen: fingerprint lock (switch, shape only for now), backup
  passcode, language, dark mode, about with the version.
- **Giant Unit Converter** implemented natively: 50 categories, 576 units,
  including the temperature, API-gravity, fuel-economy and number-system
  conversions. Everything runs from the bundled `assets/units.json`.
- Cards whose tools are not built yet open a "قريباً" sheet; Plumbing, Fire
  Pump and Duct Size are placeholders for later.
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
lib/main.dart           app shell, splash, bottom bar, state
lib/theme.dart          palette taken from the website CSS
lib/home_page.dart      gradient header, hero, tool grid, recently used
lib/tools_page.dart     all tools list + favourites
lib/settings_page.dart  settings (lock, passcode, language, dark mode, about)
lib/tool_actions.dart   what each card opens (tool, list or coming soon)
lib/tools_data.dart     the cards and their photos/icons
lib/converter_page.dart unit converter screen
lib/units.dart          unit model, conversion maths, formatting
lib/strings.dart        Arabic / English strings
assets/units.json       50 categories / 576 units
assets/logo.png         M.Shaban logo (splash + launcher icon)
assets/icon_*.png       per-tool icons from the website
assets/photos/*.jpg     card and hero photos (Unsplash licence)
test/golden_test.dart   renders splash, home, converter and settings to screenshots/
test/conversions_test.dart  checks 1300+ conversions against the web tool
```

## Photos

The card and hero photos are from Unsplash and used under the Unsplash License
(free to use, no attribution required). They are bundled in `assets/photos/`
so the app works with no connection.
