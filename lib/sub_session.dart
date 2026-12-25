import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Everything the subscriptions section keeps between launches, in one place.
///
/// The course session is a Firebase session of its own: a subscriber signs in
/// with the username and password he was given, which is not the app account.
/// Two separate accounts on purpose, but the session must not outlive the app
/// account it was opened under. These keys are the whole of it: nothing about
/// a subscription is written to shared preferences, a file, or anywhere else.
const String kSubTokenKey = 'ms_sub_refresh';
const String kSubNameKey = 'ms_sub_username';

/// Which app account opened the session. A session found under a different
/// app account is not shown: it is dropped before anything is read with it.
const String kSubAccountKey = 'ms_sub_account';

/// The last state the server gave: whether the account was open, the date it
/// runs to, the packages it covers, and when that answer was read. It is what
/// lets the app open with no connection at all, inside the grace.
const String kSubStateKey = 'ms_sub_state';

/// The package keys and envelopes this account was already allowed to open.
/// Secure storage, not shared preferences: a key in a readable file is a key
/// anyone can copy, and these are the keys that make a lesson playable.
const String kPkgCacheKey = 'ms_pkg_keys';

/// This installation, as one identifier that never changes: the device limit
/// counts devices by it. It survives a sign-out on purpose, because it names
/// the machine, not the session.
const String kDeviceKey = 'ms_device_id';

/// Bumped whenever the stored session is dropped, so a section or a player
/// that is already open lets go of it at once instead of at the next read.
final ValueNotifier<int> subscriptionSessionEpoch = ValueNotifier<int>(0);

/// Drops the course session completely: the refresh token, the username, and
/// the app account it belonged to.
///
/// Called by the app's own sign-out, by the section's sign-out, and whenever a
/// session turns up under a different app account.
Future<void> clearSubscriptionSession({FlutterSecureStorage? store}) async {
  final s = store ?? const FlutterSecureStorage();
  for (final key in <String>[
    kSubTokenKey,
    kSubNameKey,
    kSubAccountKey,
    kSubStateKey,
    kPkgCacheKey,
  ]) {
    try {
      await s.delete(key: key);
    } catch (_) {
      // A key that is not there, or storage that refuses: nothing to keep.
    }
  }
  subscriptionSessionEpoch.value++;
}
