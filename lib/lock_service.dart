import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Where the lock settings live. Passcode material only ever goes to secure
/// storage (Android Keystore); [MemoryLockStore] exists for tests.
abstract class LockStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureLockStore implements LockStore {
  const SecureLockStore();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class MemoryLockStore implements LockStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// Fingerprint / face prompt.
abstract class Biometrics {
  Future<bool> isAvailable();
  Future<bool> authenticate(String reason);
}

class LocalAuthBiometrics implements Biometrics {
  LocalAuthBiometrics([LocalAuthentication? auth])
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> isAvailable() async {
    try {
      if (!await _auth.isDeviceSupported()) return false;
      if (!await _auth.canCheckBiometrics) return false;
      final enrolled = await _auth.getAvailableBiometrics();
      return enrolled.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}

/// Fake used by tests.
class FakeBiometrics implements Biometrics {
  FakeBiometrics({this.available = true, this.result = true});

  bool available;
  bool result;
  int prompts = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return result;
  }
}

/// App lock: on/off, the backup passcode, and the biometric prompt.
class LockService extends ChangeNotifier {
  LockService({Biometrics? biometrics, LockStore? store})
      : _biometrics = biometrics ?? LocalAuthBiometrics(),
        _store = store ?? const SecureLockStore();

  static const String _kEnabled = 'lock_enabled';
  static const String _kSalt = 'lock_salt';
  static const String _kHash = 'lock_hash';

  final Biometrics _biometrics;
  final LockStore _store;

  bool enabled = false;
  bool biometricsAvailable = false;

  String? _salt;
  String? _hash;

  bool get hasPasscode => _hash != null && _salt != null;

  Future<void> init() async {
    try {
      enabled = (await _store.read(_kEnabled)) == '1';
      _salt = await _store.read(_kSalt);
      _hash = await _store.read(_kHash);
    } catch (_) {
      enabled = false;
    }
    // Outside a guard this was the one call that could stop the whole start:
    // Windows Hello failing, or a phone with no reader, threw, the rest of
    // init() never ran, and the app waited on the opening forever. No
    // biometrics simply means the passcode.
    try {
      biometricsAvailable =
          await _biometrics.isAvailable().timeout(const Duration(seconds: 1));
    } catch (_) {
      biometricsAvailable = false;
    }
    notifyListeners();
  }

  /// Stores a salted hash of [passcode]; the passcode itself is never kept.
  Future<void> setPasscode(String passcode) async {
    final salt = base64Url.encode(
      List<int>.generate(16, (_) => Random.secure().nextInt(256)),
    );
    final hash = _digest(salt, passcode);
    _salt = salt;
    _hash = hash;
    await _store.write(_kSalt, salt);
    await _store.write(_kHash, hash);
    notifyListeners();
  }

  Future<bool> verifyPasscode(String passcode) async {
    if (_salt == null || _hash == null) return false;
    return _digest(_salt!, passcode) == _hash;
  }

  Future<void> enable() async {
    enabled = true;
    await _store.write(_kEnabled, '1');
    notifyListeners();
  }

  Future<void> disable() async {
    enabled = false;
    await _store.write(_kEnabled, '0');
    notifyListeners();
  }

  /// Returns true when the fingerprint prompt succeeded.
  Future<bool> tryBiometric(String reason) async {
    if (!biometricsAvailable) return false;
    return _biometrics.authenticate(reason);
  }

  String _digest(String salt, String passcode) =>
      sha256.convert(utf8.encode('$salt:$passcode')).toString();
}
