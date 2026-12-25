import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Everything the app remembers, remembered per account.
///
/// His settings used to sit on the device, so a second account opened onto the
/// first one's favourites and look. Every stored value is now written under the
/// id of the account that set it: a fresh account starts from the defaults, and
/// signing back in brings that account's own data with it.
///
/// Two things stay on the device on purpose, because they are facts about the
/// device and not about the account: the welcome screen having been answered,
/// and the app lock (a PIN belongs to the machine in his hand).
/// The small part of secure storage this file needs, so a test can stand in
/// for it without the platform channel.
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class SecureSecretStore implements SecretStore {
  const SecureSecretStore();

  static const FlutterSecureStorage _secure = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _secure.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _secure.write(key: key, value: value);
}

/// In memory, for tests only.
class MemorySecretStore implements SecretStore {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

class AccountScope {
  AccountScope._();

  /// Swapped for an in-memory one in tests.
  static SecretStore secrets = const SecureSecretStore();

  /// The device-level flag that says the old keys have already been handed to
  /// an account, so they are never handed to a second one.
  static const String _migrated = 'ms_scope_migrated';

  static String _uid = '';

  static String get uid => _uid;

  /// Signed out, everything lives under one local namespace, so the app still
  /// remembers him between launches without pretending he is somebody.
  static String get namespace => _uid.isEmpty ? 'local' : 'u.$_uid';

  static String scoped(String base) => '$base@$namespace';

  /// Points the app at an account. Empty means signed out.
  static Future<void> use(String? uid) async {
    _uid = (uid ?? '').trim();
  }

  static Future<SharedPreferences> get _prefs =>
      SharedPreferences.getInstance();

  static Future<bool?> getBool(String base) async =>
      (await _prefs).getBool(scoped(base));

  static Future<void> setBool(String base, bool value) async =>
      (await _prefs).setBool(scoped(base), value);

  static Future<String?> getString(String base) async =>
      (await _prefs).getString(scoped(base));

  static Future<void> setString(String base, String value) async =>
      (await _prefs).setString(scoped(base), value);

  static Future<List<String>?> getStringList(String base) async =>
      (await _prefs).getStringList(scoped(base));

  static Future<void> setStringList(String base, List<String> value) async =>
      (await _prefs).setStringList(scoped(base), value);

  /// A value about the device itself, not about an account. It survives
  /// sign-out, which is what a push token has to do: the marker that says this
  /// phone still holds a token of its own must outlive the session it belonged
  /// to, or the retry has nothing to read.
  static Future<String?> getDeviceString(String key) async =>
      (await _prefs).getString(key);

  static Future<void> setDeviceString(String key, String value) async =>
      (await _prefs).setString(key, value);

  static Future<void> removeDevice(String key) async =>
      (await _prefs).remove(key);

  static Future<String?> readSecret(String base) async {
    try {
      return await secrets.read(scoped(base));
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeSecret(String base, String value) async {
    try {
      await secrets.write(scoped(base), value);
    } catch (_) {}
  }

  /// The keys the device-level builds wrote, and the only ones worth moving.
  static const List<String> _legacyPrefs = [
    'ms_lang_ar',
    'ms_theme',
    'ms_dark',
    'ms_iq_favs',
  ];
  static const List<String> _legacySecrets = ['ms_favorites', 'ms_known_tools'];

  /// Hands the device-level data of older builds to the account that is signed
  /// in at the moment of the upgrade, once. A second account never inherits it,
  /// and an install that was already migrated does nothing here.
  static Future<void> migrateLegacyOnce() async {
    // Storage that is not there yet must never keep the app from starting.
    try {
      await _migrate();
    } catch (_) {}
  }

  static Future<void> _migrate() async {
    final prefs = await _prefs;
    if (prefs.getBool(_migrated) == true) return;
    for (final base in _legacyPrefs) {
      if (!prefs.containsKey(base)) continue;
      if (prefs.containsKey(scoped(base))) continue;
      if (base == 'ms_iq_favs') {
        final list = prefs.getStringList(base);
        if (list != null) await prefs.setStringList(scoped(base), list);
      } else {
        final value = prefs.get(base);
        if (value is bool) {
          await prefs.setBool(scoped(base), value);
        } else if (value is String) {
          await prefs.setString(scoped(base), value);
        }
      }
    }
    for (final base in _legacySecrets) {
      try {
        final value = await secrets.read(base);
        if (value == null || value.isEmpty) continue;
        final already = await secrets.read(scoped(base));
        if (already == null || already.isEmpty) {
          await secrets.write(scoped(base), value);
        }
      } catch (_) {}
    }
    await prefs.setBool(_migrated, true);
  }
}
