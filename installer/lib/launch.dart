import 'dart:convert';
import 'dart:io';

import 'installer_window.dart';

/// What the command line can say to the window.
///
/// The window is driven by whoever started it: the app hands the installer its
/// work, and a person looking at the window - or a test - can put it in any of
/// its three states without an install running. Nothing here changes what an
/// install does; it only says what to draw.
class LaunchOptions {
  const LaunchOptions({
    required this.phase,
    required this.progress,
    this.lang,
  });

  final InstallPhase phase;

  /// 0-1, for the installing state.
  final double progress;

  /// True for Arabic, false for English, null to ask the app.
  final bool? lang;

  static LaunchOptions parse(List<String> args) {
    var phase = InstallPhase.installing;
    var progress = 0.62;
    bool? lang;
    for (final arg in args) {
      final value = arg.startsWith('--') ? arg.substring(2) : arg;
      final at = value.indexOf('=');
      final key = at == -1 ? value : value.substring(0, at);
      final raw = at == -1 ? '' : value.substring(at + 1);
      switch (key) {
        case 'state':
          phase = switch (raw.toLowerCase()) {
            'completed' || 'done' => InstallPhase.completed,
            'failed' || 'error' => InstallPhase.failed,
            _ => InstallPhase.installing,
          };
        case 'percent':
          final n = double.tryParse(raw);
          if (n != null) progress = (n / 100).clamp(0.0, 1.0).toDouble();
        case 'lang':
          final l = raw.toLowerCase();
          if (l == 'ar' || l == 'arabic') lang = true;
          if (l == 'en' || l == 'english') lang = false;
      }
    }
    return LaunchOptions(phase: phase, progress: progress, lang: lang);
  }
}

/// The installer opens in the language the app itself is set to.
///
/// Three answers, in this order: what the command line says, what the app last
/// saved, and what Windows itself is set to. The app's answer is the one that
/// matters: someone who set the app to Arabic should not meet an English
/// installer on the way to the update.
Future<bool> resolveLanguage({
  bool? override,
  Map<String, String>? environment,
}) async {
  if (override != null) return override;
  final saved = await _fromAppSettings(environment);
  if (saved != null) return saved;
  return Platform.localeName.toLowerCase().startsWith('ar');
}

/// The key the app keeps its language under, one per account.
const String _languageKey = 'ms_lang_ar';

Future<bool?> _fromAppSettings(Map<String, String>? environment) async {
  final env = environment ?? Platform.environment;
  final appData = env['APPDATA'];
  if (appData == null || appData.isEmpty) return null;
  for (final file in _candidateFiles(appData)) {
    final value = await _readLanguage(file);
    if (value != null) return value;
  }
  return null;
}

/// Where the app's own settings can be on Windows.
///
/// shared_preferences writes one JSON file in the app's support folder, named
/// after the company and product the build was stamped with. The first two
/// paths are that folder; the sweep after them is there because a rename of
/// the build would move it, and reading the wrong folder is the difference
/// between an Arabic installer and an English one.
Iterable<File> _candidateFiles(String appData) sync* {
  yield File('$appData\\com.mshaban\\m_shaban_app\\shared_preferences.json');
  yield File('$appData\\M.Shaban\\m_shaban_app\\shared_preferences.json');
  yield File('$appData\\m_shaban_app\\shared_preferences.json');
  try {
    for (final company in Directory(appData).listSync(followLinks: false)) {
      if (company is! Directory) continue;
      for (final product in company.listSync(followLinks: false)) {
        if (product is! Directory) continue;
        final file = File('${product.path}\\shared_preferences.json');
        if (file.existsSync()) yield file;
      }
    }
  } catch (_) {
    // An unreadable profile folder is not a reason to fail: the system
    // language is the next answer.
  }
}

Future<bool?> _readLanguage(File file) async {
  try {
    if (!file.existsSync()) return null;
    final json = jsonDecode(await file.readAsString());
    if (json is! Map) return null;
    bool? seenFalse;
    for (final entry in json.entries) {
      if (!entry.key.toString().startsWith('$_languageKey@')) continue;
      final value = entry.value;
      if (value is! bool) continue;
      // Any account set to Arabic is enough: the person reading the installer
      // is one of them.
      if (value) return true;
      seenFalse ??= false;
    }
    return seenFalse;
  } catch (_) {
    return null;
  }
}
