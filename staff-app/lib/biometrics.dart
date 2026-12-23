import 'package:local_auth/local_auth.dart';

/// The phone's own fingerprint / face prompt.
///
/// The page cannot ask for it: an Android WebView has no WebAuthn platform
/// authenticator, so `isUserVerifyingPlatformAuthenticatorAvailable()` answers
/// false there even on a phone with a fingerprint enrolled, and the page's own
/// check then says "no fingerprint on this device". The student app asks the
/// system directly; this is the same question, through the same plugin.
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
