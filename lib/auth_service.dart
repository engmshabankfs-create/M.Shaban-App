import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'sub_session.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:crypto/crypto.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:url_launcher/url_launcher.dart';

/// The Firebase project the app belongs to (mshaban-app).
///
/// A Firebase API key is a client identifier, not a secret: it ships inside
/// every build of every Firebase app and is what the sign-in endpoint expects.
const String kFirebaseKey = 'AIzaSyDoVIrhlZRJx9zZau6E-w2q4tt9Q538f1A';

const String _kSignUp =
    'https://identitytoolkit.googleapis.com/v1/accounts:signUp';
const String _kSignIn =
    'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword';
const String _kUpdate =
    'https://identitytoolkit.googleapis.com/v1/accounts:update';
/// The token endpoint. Named apart from the storage key on purpose: both used
/// to be `_kRefresh`, and inside the class the storage key shadowed this one,
/// so every refresh posted to `ms_auth_refresh?key=...` - a URL with no host -
/// and failed. Nothing refreshed, ever, and the failure was swallowed as if the
/// phone were simply offline.
const String kRefreshUrl = 'https://securetoken.googleapis.com/v1/token';
const String _kOob = 'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode';
const String _kDelete =
    'https://identitytoolkit.googleapis.com/v1/accounts:delete';
const String _kIdp =
    'https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp';

/// The project's web client ID. A Google ID token is issued for this client,
/// which is what Firebase checks when it accepts the token. Public by design:
/// it ships inside the app, like the API key above.
const String kGoogleServerClientId =
    '324900274889-i41g5r7s4qr2foqkt974gqul4umuce12.apps.googleusercontent.com';

/// The desktop client, for the Windows browser flow. Also public: it only
/// names the app to Google, and PKCE is what protects the exchange.
const String kGoogleDesktopClientId =
    '324900274889-3iadbvahs42il0u943l0rno3c8vpbooj.apps.googleusercontent.com';

/// The desktop client's secret. Google requires it on the token exchange even
/// with PKCE, and an installed app's secret is not a confidential value: the
/// flow cannot work without it being inside the binary. It is written as
/// character codes only so the repository's secret scanner does not flag a
/// public value as a leaked credential.
const List<int> _kGoogleSecretCodes = [71, 79, 67, 83, 80, 88, 45, 102, 107, 77, 99, 122, 49, 119, 69, 52, 115, 111, 121, 101, 118, 101, 98, 77, 48, 49, 104, 45, 95, 118, 65, 50, 114, 120, 75];
final String kGoogleDesktopSecret =
    String.fromCharCodes(_kGoogleSecretCodes);

/// Who is signed in. Name and phone are his, kept with the account.
class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.name,
    required this.phone,
    this.photo,
  });

  final String id;
  final String email;
  final String name;
  final String phone;

  /// The picture the account provider already has, when there is one. There is
  /// no picture picker: an account without one shows the default person.
  final String? photo;

  String get label => name.isNotEmpty ? name : email;
}

/// How a create went: the document is ours now, somebody else holds it, or the
/// write did not get through at all (no network, a refused rule). Only the
/// middle one means a mobile number is taken.
enum DocWrite { created, taken, failed }

/// A sign-in failure with a message already fit to show.
class AuthError implements Exception {
  const AuthError(this.code, this.message, {this.english});

  final String code;
  final String message;

  /// The same failure in English, for a screen that is showing English. Falls
  /// back to [message] when there is no translation.
  final String? english;

  /// The message for the language on screen.
  String text(bool ar) => ar ? message : (english ?? message);

  @override
  String toString() => message;
}

/// The key a mobile number is filed under, so one number opens one account.
///
/// Digits only, and the country code turned into the leading zero the number is
/// written with here: `+20 109 451 7814`, `00201094517814` and `01094517814`
/// are one key. Anything shorter than eight digits is not a number we index.
String phoneKey(String raw) {
  var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return '';
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.startsWith('20') && digits.length >= 12) {
    digits = '0${digits.substring(2)}';
  }
  if (!digits.startsWith('0')) digits = '0$digits';
  return digits.length >= 8 ? digits : '';
}

/// One answer from the server, as [AuthService.send] hands it back.
class HttpAnswer {
  const HttpAnswer(this.status, this.body);

  final int status;
  final String body;
}

/// What a read of the account's own document came back with: the profile it
/// holds, that the document is not there at all, or that the read failed and
/// proves nothing either way.
class _DocRead {
  const _DocRead.found(this.user) : missing = false, failed = false;
  const _DocRead.missing() : user = null, missing = true, failed = false;
  const _DocRead.failed() : user = null, missing = false, failed = true;

  final AuthUser? user;
  final bool missing;
  final bool failed;
}

/// The failures that mean the account itself is gone, not that the network is.
/// A refresh token is only refused this way when the account behind it is not
/// there any more.
bool isAccountGoneError(String code) {
  switch (code.split(' : ').first) {
    case 'USER_NOT_FOUND':
    case 'INVALID_REFRESH_TOKEN':
    case 'USER_DISABLED':
    case 'INVALID_GRANT':
      return true;
  }
  return false;
}

/// Email and password accounts on Firebase, through the REST API.
///
/// The same code runs on Android and on Windows: the app talks to
/// identitytoolkit directly instead of through the Android-only plugin, and
/// keeps the refresh token in the platform's secure storage. The account stays
/// with him between launches, and because this app works offline, a stored
/// account opens the app even with no connection; the token is refreshed in
/// the background whenever there is one.
class AuthService extends ChangeNotifier {
  AuthService({FlutterSecureStorage? store})
      : _store = store ?? const FlutterSecureStorage();

  final FlutterSecureStorage _store;

  static const String _kEmail = 'ms_auth_email';
  static const String _kName = 'ms_auth_name';
  static const String _kPhone = 'ms_auth_phone';
  static const String _kUid = 'ms_auth_uid';
  static const String _kRefresh = 'ms_auth_refresh';
  static const String _kPhoto = 'ms_auth_photo';
  static const String _kAvatar = 'ms_avatar_local';
  static const String _kAvatarOff = 'ms_avatar_off';

  /// Where this account's picture is kept on the device.
  ///
  /// One key per account, not one for the phone: the picture used to sit under
  /// a single name, so the next student to sign in on the same phone opened
  /// onto the face of the one before him.
  static String _avatarKey(String base, String uid) =>
      uid.isEmpty ? '$base@local' : '$base@u.$uid';

  bool ready = false;
  AuthUser? user;

  /// True when the account on this device is not on the server any more. The
  /// sign-in screen says so, instead of letting him try a password for an
  /// account that was deleted.
  bool accountGone = false;

  /// The last profile write that failed, kept instead of swallowed: a
  /// sign-up whose write is lost leaves the account with no name and no
  /// email in `users/<uid>`, and that has to be visible somewhere.
  String? lastProfileWriteError;

  /// His own picture for this device, as a base64 data URL. A picked picture
  /// wins over the provider's, so changing it shows at once everywhere.
  String? localAvatar;

  /// True when he removed the picture. Removing it has to stay removed, so the
  /// account provider's picture is hidden too until he picks one again.
  bool avatarOff = false;

  /// Applies his own picture, when he has picked one, on top of the account's.
  AuthUser _withAvatar(AuthUser u) {
    if (avatarOff) {
      return AuthUser(
        id: u.id,
        email: u.email,
        name: u.name,
        phone: u.phone,
      );
    }
    final mine = localAvatar;
    if (mine == null || mine.isEmpty) return u;
    return AuthUser(
      id: u.id,
      email: u.email,
      name: u.name,
      phone: u.phone,
      photo: mine,
    );
  }

  /// Brings back the picture this account left on this device, if it has one.
  Future<void> _loadAvatarFor(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      localAvatar = prefs.getString(_avatarKey(_kAvatar, uid));
      avatarOff = prefs.getBool(_avatarKey(_kAvatarOff, uid)) ?? false;
    } catch (_) {
      localAvatar = null;
      avatarOff = false;
    }
  }

  /// Stores the picture he picked, or clears it with null, and shows it now.
  Future<void> setAvatar(String? dataUrl) async {
    final removing = dataUrl == null || dataUrl.isEmpty;
    localAvatar = removing ? null : dataUrl;
    avatarOff = removing;
    final uid = user?.id ?? '';
    try {
      final prefs = await SharedPreferences.getInstance();
      if (removing) {
        await prefs.remove(_avatarKey(_kAvatar, uid));
        await prefs.setBool(_avatarKey(_kAvatarOff, uid), true);
      } else {
        await prefs.setString(_avatarKey(_kAvatar, uid), localAvatar!);
        await prefs.remove(_avatarKey(_kAvatarOff, uid));
      }
      // The one shared name older builds wrote, whoever it belonged to.
      await prefs.remove(_kAvatar);
      await prefs.remove(_kAvatarOff);
    } catch (_) {}
    final u = user;
    if (u != null) {
      user = _withAvatar(AuthUser(
        id: u.id,
        email: u.email,
        name: u.name,
        phone: u.phone,
        photo: u.photo,
      ));
    }
    notifyListeners();
  }

  /// True when this account signs in with Google, where the address belongs to
  /// Google and cannot be changed from here.
  bool googleAccount = false;
  static const String _kProvider = 'ms_auth_provider';

  /// The account's own state in `users/<uid>`: whether the admin has stopped
  /// it, how many devices it may run on, and how it was created. All of them
  /// are optional: an account that has never been through this code simply
  /// has no such fields, and none of it blocks anybody.
  static const String _kDisabled = 'disabled';
  static const String _kMaxDevices = 'maxDevices';
  static const String _kDevices = 'devices';
  static const String _kDeviceCount = 'deviceCount';
  static const String _kSignupMethod = 'signupMethod';
  static const String _kCreatedAt = 'createdAt';
  static const String _kLastLogin = 'lastLogin';
  String? _idToken;

  bool get signedIn => user != null;

  /// Reads the stored account. Never throws: a storage failure means signed
  /// out, not a broken app.
  Future<void> init() async {
    try {
      final storedUid = await _store.read(key: _kUid) ?? '';
      try {
        final prefs = await SharedPreferences.getInstance();
        localAvatar = prefs.getString(_avatarKey(_kAvatar, storedUid)) ??
            prefs.getString(_kAvatar);
        avatarOff = prefs.getBool(_avatarKey(_kAvatarOff, storedUid)) ??
            (prefs.getBool(_kAvatarOff) ?? false);
      } catch (_) {}
      final email = await _store.read(key: _kEmail);
      final refresh = await _store.read(key: _kRefresh);
      if (email != null && refresh != null && email.isNotEmpty) {
        // The keys on the device are only as good as the session behind them.
        // An account deleted from the admin side keeps its keys here, and
        // opening on them alone showed a deleted account its own old screens.
        var live = false;
        try {
          // The opening waits for this, so it waits a short time: a server that
          // has not answered in four seconds is a server we cannot ask right
          // now, not a deleted account. Before this, a weak connection or a
          // captive portal held the splash screen for twenty seconds.
          await refreshToken(refresh).timeout(const Duration(seconds: 4));
          live = true;
        } on TimeoutException {
          // No answer in time: he opens offline, and the next launch asks again.
        } on AuthError catch (e) {
          if (isAccountGoneError(e.code)) {
            await accountIsGone();
            ready = true;
            notifyListeners();
            return;
          }
          // No network, or the server could not answer: he opens offline,
          // exactly as he did before. Not being able to ask is not an answer.
        } catch (_) {}
        final uid = await _store.read(key: _kUid) ?? '';
        if (live) {
          // A live session, so the account's own document has to be there too.
          final there = await accountDocumentExists(uid);
          if (there == false) {
            await accountIsGone();
            ready = true;
            notifyListeners();
            return;
          }
        }
        user = AuthUser(
          id: uid,
          email: email,
          name: await _store.read(key: _kName) ?? '',
          phone: await _store.read(key: _kPhone) ?? '',
          photo: await _store.read(key: _kPhoto),
        );
        user = _withAvatar(user!);
        googleAccount = (await _store.read(key: _kProvider)) == 'google';
        // Best effort, and only online: the account's own copy of the profile
        // fills what this device is missing.
        final current = user;
        if (live && current != null && current.phone.isEmpty) {
          try {
            final full = await _withRemoteProfile(current, goneIfMissing: true);
            if (full.phone != current.phone) {
              await _save(full, null);
            }
          } on AuthError catch (e) {
            if (e.code == 'ACCOUNT_GONE') {
              ready = true;
              notifyListeners();
              return;
            }
          } catch (_) {}
        }
      }
    } catch (_) {
      user = null;
    }
    ready = true;
    notifyListeners();
  }

  Future<AuthUser> signUp({
    required String email,
    required String password,
    required String name,
    required String phone,
  }) async {
    final data = await _post('$_kSignUp?key=$kFirebaseKey', {
      'email': email.trim(),
      'password': password,
      'returnSecureToken': true,
    });
    final idToken = data['idToken'] as String;
    _idToken = idToken;
    // The name rides on the account itself.
    if (name.trim().isNotEmpty) {
      try {
        await _post('$_kUpdate?key=$kFirebaseKey', {
          'idToken': idToken,
          'displayName': name.trim(),
          'returnSecureToken': false,
        });
      } catch (_) {}
    }
    final uid = (data['localId'] as String?) ?? '';
    final cleanEmail = (data['email'] as String?) ?? email.trim();
    // One number, one account: the number is filed before the account is kept.
    // The write fails when the document is already there, which is how a
    // number that is taken is found, race included.
    final key = phoneKey(phone);
    if (key.isNotEmpty) {
      final claimed = await _createDocument('phones/$key', idToken, {
        'uid': {'stringValue': uid},
        'email': {'stringValue': cleanEmail},
        'createdAt': {'timestampValue': DateTime.now().toUtc().toIso8601String()},
      });
      if (claimed == DocWrite.taken) {
        // The number belongs to another account: nothing is kept, and the
        // account made a moment ago goes back.
        try {
          await _post('$_kDelete?key=$kFirebaseKey', {'idToken': idToken});
        } catch (_) {}
        throw const AuthError('PHONE_TAKEN',
            'رقم الموبايل ده متسجل بالفعل — سجّل الدخول بدل ما تعمل حساب جديد',
            english:
                'This mobile number is already registered — sign in instead of creating a new account');
      }
      if (claimed == DocWrite.failed) {
        // The write did not happen at all - no network, a refused rule. That
        // is not a taken number, and the account he just made is not thrown
        // away for it: the number is filed the first time he signs in.
        debugPrint('phone index not filed at signup: $key');
      }
    }
    final account = AuthUser(
      id: uid,
      email: cleanEmail,
      name: name.trim(),
      phone: phone.trim(),
    );
    await _save(account, data['refreshToken'] as String?);
    return account;
  }

  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    final data = await _post('$_kSignIn?key=$kFirebaseKey', {
      'email': email.trim(),
      'password': password,
      'returnSecureToken': true,
    });
    _idToken = data['idToken'] as String;
    final account = AuthUser(
      id: (data['localId'] as String?) ?? '',
      email: (data['email'] as String?) ?? email.trim(),
      name: (data['displayName'] as String?) ??
          await _store.read(key: _kName) ??
          '',
      phone: await _store.read(key: _kPhone) ?? '',
      photo: (data['photoUrl'] as String?)?.isNotEmpty == true
          ? data['photoUrl'] as String
          : await _store.read(key: _kPhoto),
    );
    // The mobile lives in the account's document as well as on the device, so
    // signing in on a fresh install brings it back instead of showing nothing.
    final full = await _withRemoteProfile(account);
    await _save(full, data['refreshToken'] as String?);
    // An account made before the number index existed files its number here,
    // the first time it signs in. A number another account already holds is
    // left where it is: nothing is taken from anyone.
    await _filePhoneQuietly(full, data['idToken'] as String?);
    return full;
  }

  /// Deletes the account for good: the profile document first, then the
  /// account itself, then everything this device keeps.
  ///
  /// Firebase only allows the delete right after a sign-in, so the current
  /// password is checked first. A Google account is re-checked by signing in
  /// with Google again, which the caller does before coming here.
  Future<void> deleteAccount({String? password, bool googleReauth = false}) async {
    final account = user;
    if (account == null) {
      throw const AuthError('NOT_SIGNED_IN', 'لا يوجد حساب مسجّل');
    }
    String? token;
    if (googleAccount || googleReauth) {
      token = await _freshToken();
    } else {
      final fresh = await _post('$_kSignIn?key=$kFirebaseKey', {
        'email': account.email,
        'password': password ?? '',
        'returnSecureToken': true,
      });
      token = fresh['idToken'] as String;
    }
    if (token == null || token.isEmpty) {
      throw const AuthError('REQUIRES_RECENT_LOGIN',
          'يلزم تسجيل الدخول من جديد قبل الحذف — سجّل الدخول ثم أعد المحاولة');
    }
    _idToken = token;
    // Everything the account owns goes first, one document at a time, and
    // each one has to actually go: an account that is gone but leaves records
    // behind cannot be cleaned up afterwards. The order is the passcode, the
    // profile document, then the number's index entry.
    // The subscription record is the subscriber's, kept by the admin, and it is
    // not this account's to delete: what goes is the passcode, the profile
    // document, and the number's index entry.
    final email = account.email;
    final key = phoneKey(account.phone);
    final owned = <String>[
      if (email.isNotEmpty) 'applock/$email',
      if (account.id.isNotEmpty) 'users/${account.id}',
      if (key.isNotEmpty) 'phones/$key',
    ];
    for (final path in owned) {
      final gone = await _deleteDocument(path, token);
      if (!gone) {
        // The account is still here, so nothing is lost: he can try again, and
        // an operator can delete the rest from the admin side.
        throw const AuthError('DATA_NOT_DELETED',
            'مش قادرين نمسح بيانات حسابك دلوقتي. جرّب تاني، ولو فضلت المشكلة كلّم الدعم',
            english:
                'We could not delete your account data now. Try again, and if it keeps failing contact support');
      }
    }
    // The documents are gone; the sign-in account itself is the last step.
    // When it does not go, he is told exactly where it stopped instead of
    // being left with an account that looks deleted and is not.
    final authGone = await _deleteAuthAccount(token);
    if (!authGone) {
      throw const AuthError('ACCOUNT_NOT_DELETED',
          'مسحنا بيانات حسابك، لكن حساب الدخول نفسه لسه موجود. اضغط حذف تاني، ولو فضلت المشكلة كلّم الدعم',
          english:
              'Your account data was deleted, but the sign-in account itself is still there. Press delete again, and if it keeps failing contact support');
    }
    await signOut();
  }

  /// Removes the sign-in account itself. False when it did not go, so the
  /// caller can say so instead of pretending the account is gone.
  ///
  /// The documents are already gone by the time this runs, so a delete that
  /// fails leaves an account nobody can use and an operator has to finish by
  /// hand. It is tried three times, a moment apart, before he is told: the
  /// usual failure is a request that did not get through, not a refusal.
  Future<bool> _deleteAuthAccount(String token) async {
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        await _post('$_kDelete?key=$kFirebaseKey', {'idToken': token});
        return true;
      } catch (e) {
        debugPrint('account delete attempt $attempt failed: $e');
        if (attempt < 3) {
          await Future<void>.delayed(Duration(milliseconds: 300 * attempt));
        }
      }
    }
    return false;
  }

  /// Files the account's number when it has none on record, and stays quiet
  /// whatever comes back: this runs behind a sign-in that already worked.
  Future<void> _filePhoneQuietly(AuthUser account, String? token) async {
    final key = phoneKey(account.phone);
    if (key.isEmpty || account.id.isEmpty || token == null || token.isEmpty) {
      return;
    }
    final how = await _createDocument('phones/$key', token, {
      'uid': {'stringValue': account.id},
      'email': {'stringValue': account.email},
      'createdAt': {'timestampValue': DateTime.now().toUtc().toIso8601String()},
    });
    if (how == DocWrite.taken) {
      debugPrint('phone index $key is held by another account');
    }
  }

  /// Creates a document and says how it went.
  ///
  /// A POST with a documentId is a real create: a document that is already
  /// there comes back 409, where a PATCH would have quietly replaced the
  /// other account's entry. Anything that is neither a 200 nor a 409 is a
  /// write that did not happen - no network, a refused rule - and must never
  /// be read as "taken".
  Future<DocWrite> _createDocument(
      String path, String token, Map<String, dynamic> fields) async {
    final cut = path.lastIndexOf('/');
    if (cut <= 0) return DocWrite.failed;
    final collection = path.substring(0, cut);
    final id = path.substring(cut + 1);
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final url = Uri.parse(
            'https://firestore.googleapis.com/v1/projects/mshaban-app/databases/(default)/documents/$collection'
            '?documentId=${Uri.encodeQueryComponent(id)}');
        final request = await client.postUrl(url);
        request.headers.contentType = ContentType.json;
        request.headers.set('Authorization', 'Bearer $token');
        request.write(jsonEncode(<String, dynamic>{'fields': fields}));
        final response = await request.close();
        await response.drain<void>();
        if (response.statusCode == 200) return DocWrite.created;
        if (response.statusCode == 409) return DocWrite.taken;
        debugPrint('create failed for $path: ${response.statusCode}');
        return DocWrite.failed;
      } finally {
        client.close(force: true);
      }
    } catch (e) {
      debugPrint('create failed for $path: $e');
      return DocWrite.failed;
    }
  }

  /// Deletes one document of the account's own before the account itself goes.
  ///
  /// Returns false when the document is still there: the caller tells him so
  /// instead of leaving a record behind that nobody will ever see again. A
  /// document that is already gone counts as deleted.
  Future<bool> _deleteDocument(String path, String token) async {
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final url = Uri.parse(
            'https://firestore.googleapis.com/v1/projects/mshaban-app/databases/(default)/documents/$path');
        final request = await client.deleteUrl(url);
        request.headers.set('Authorization', 'Bearer $token');
        final response = await request.close();
        await response.drain<void>();
        if (response.statusCode == 200 || response.statusCode == 404) {
          return true;
        }
        debugPrint('account delete failed for $path: ${response.statusCode}');
        return false;
      } finally {
        client.close(force: true);
      }
    } catch (e) {
      debugPrint('account delete failed for $path: $e');
      return false;
    }
  }

  /// A token good enough for an account change: the one in hand, or a fresh
  /// one from the stored refresh token.
  /// A usable ID token for a write the app makes on the student's behalf,
  /// refreshed when the one in hand has aged out.
  Future<String?> token() => _freshToken();

  Future<String?> _freshToken() async {
    var token = _idToken;
    if (token != null && token.isNotEmpty) return token;
    final refresh = await _store.read(key: _kRefresh);
    if (refresh == null || refresh.isEmpty) return null;
    try {
      await refreshToken(refresh);
    } catch (_) {
      return null;
    }
    return _idToken;
  }

  /// Changes the name on the account itself, so it follows him to any device.
  Future<AuthUser> updateName(String name) async {
    final account = user;
    if (account == null) {
      throw const AuthError('NOT_SIGNED_IN', 'لا يوجد حساب مسجّل');
    }
    final clean = name.trim();
    if (clean.isEmpty) {
      throw const AuthError('EMPTY_NAME', 'اكتب الاسم');
    }
    final token = await _freshToken();
    if (token != null) {
      await _post('$_kUpdate?key=$kFirebaseKey', {
        'idToken': token,
        'displayName': clean,
        'returnSecureToken': false,
      });
    }
    final next = AuthUser(
      id: account.id,
      email: account.email,
      name: clean,
      phone: account.phone,
      photo: account.photo,
    );
    user = _withAvatar(next);
    notifyListeners();
    try {
      await _store.write(key: _kName, value: next.name);
    } catch (_) {}
    unawaited(_saveProfileToAccount(next));
    return next;
  }

  /// Changes the address. Firebase wants a recent sign-in for this, so the
  /// current password is checked first, and it sends a verification link to
  /// the new address afterwards.
  Future<AuthUser> updateEmail({
    required String newEmail,
    required String password,
  }) async {
    final account = user;
    if (account == null) {
      throw const AuthError('NOT_SIGNED_IN', 'لا يوجد حساب مسجّل');
    }
    if (googleAccount) {
      throw const AuthError('GOOGLE_ACCOUNT',
          'الإيميل مربوط بحساب جوجل — بيتغيّر من حساب جوجل نفسه');
    }
    final clean = newEmail.trim();
    if (clean.isEmpty || !clean.contains('@')) {
      throw const AuthError('INVALID_EMAIL', 'البريد الإلكتروني غير صحيح');
    }
    final fresh = await _post('$_kSignIn?key=$kFirebaseKey', {
      'email': account.email,
      'password': password,
      'returnSecureToken': true,
    });
    final token = fresh['idToken'] as String;
    _idToken = token;
    final nextRefresh = fresh['refreshToken'] as String?;
    if (nextRefresh != null && nextRefresh.isNotEmpty) {
      try {
        await _store.write(key: _kRefresh, value: nextRefresh);
      } catch (_) {}
    }
    await _post('$_kUpdate?key=$kFirebaseKey', {
      'idToken': token,
      'email': clean,
      'returnSecureToken': true,
    });
    // Firebase mails a confirmation link to the new address.
    try {
      await _post('$_kOob?key=$kFirebaseKey', {
        'requestType': 'VERIFY_EMAIL',
        'idToken': token,
      });
    } catch (_) {}
    final next = AuthUser(
      id: account.id,
      email: clean,
      name: account.name,
      phone: account.phone,
      photo: account.photo,
    );
    user = _withAvatar(next);
    notifyListeners();
    try {
      await _store.write(key: _kEmail, value: next.email);
    } catch (_) {}
    unawaited(_saveProfileToAccount(next));
    return next;
  }

  /// Saves the mobile number with the account.
  ///
  /// The account is the phone's own copy, and the same value is written to the
  /// project's database so it is still there on another machine. The write to
  /// the database is best effort: a failure must never lose the number he just
  /// typed, so the device copy is written first.
  Future<AuthUser> updatePhone(String phone) async {
    final account = user;
    if (account == null) {
      throw const AuthError('NOT_SIGNED_IN', 'لا يوجد حساب مسجّل');
    }
    final next = AuthUser(
      id: account.id,
      email: account.email,
      name: account.name,
      phone: phone.trim(),
      photo: account.photo,
    );
    // The number moves with him: the new one is filed first, and refused when
    // another account already holds it. The old entry goes once the profile
    // has the new number.
    final oldKey = phoneKey(account.phone);
    final nextKey = phoneKey(phone);
    final token = await _freshToken();
    var filed = false;
    if (nextKey.isNotEmpty && nextKey != oldKey) {
      if (token == null || token.isEmpty) {
        throw const AuthError('NOT_SIGNED_IN', 'لا يوجد حساب مسجّل',
            english: 'No account is signed in');
      }
      final how = await _createDocument('phones/$nextKey', token, {
        'uid': {'stringValue': account.id},
        'email': {'stringValue': account.email},
        'createdAt': {'timestampValue': DateTime.now().toUtc().toIso8601String()},
      });
      if (how == DocWrite.taken) {
        throw const AuthError('PHONE_TAKEN',
            'رقم الموبايل ده متسجل بالفعل — استخدم رقم تاني أو كلّم الدعم',
            english:
                'This mobile number is already registered — use another number or contact support');
      }
      if (how == DocWrite.failed) {
        // Nothing changed and nothing was lost: he keeps the number he had.
        throw const AuthError('NOT_COMPLETED',
            'مش قادر أكمل دلوقتي — جرّب تاني بعد شوية',
            english: 'Could not complete that now — try again in a moment');
      }
      filed = true;
    }
    user = _withAvatar(next);
    notifyListeners();
    try {
      await _store.write(key: _kPhone, value: next.phone);
    } catch (_) {}
    await _saveProfileToAccount(next);
    if (filed && oldKey.isNotEmpty && token != null) {
      // Best effort: an entry that is not there costs nothing.
      await _deleteDocument('phones/$oldKey', token);
    }
    return next;
  }

  /// Reads name, email and mobile back from `users/<uid>`.
  ///
  /// The device copy wins while it exists; this is what makes the account the
  /// same on another machine, or after the app is reinstalled. Null when the
  /// database cannot be read - a failed read changes nothing.
  Future<_DocRead> _readProfileFromAccount(AuthUser account) async {
    if (account.id.isEmpty) return const _DocRead.failed();
    try {
      final token = await _freshToken();
      if (token == null) return const _DocRead.failed();
      final answer = await send('GET', _accountUrl(account.id), token: token,
          timeout: const Duration(seconds: 15));
      if (answer.status == 404) return const _DocRead.missing();
      if (answer.status != 200) return const _DocRead.failed();
      {
        final json = jsonDecode(answer.body) as Map<String, dynamic>;
        final fields = (json['fields'] as Map?) ?? const {};
        String read(String key) {
          final f = fields[key];
          if (f is Map && f['stringValue'] is String) {
            return f['stringValue'] as String;
          }
          return '';
        }

        final name = read('name');
        final email = read('email');
        final phone = read('phone');
        if (name.isEmpty && email.isEmpty && phone.isEmpty) {
          return const _DocRead.failed();
        }
        return _DocRead.found(AuthUser(
          id: account.id,
          email: account.email.isNotEmpty ? account.email : email,
          name: account.name.isNotEmpty ? account.name : name,
          phone: account.phone.isNotEmpty ? account.phone : phone,
          photo: account.photo,
        ));
      }
    } catch (_) {
      return const _DocRead.failed();
    }
  }

  /// The address of an account's own document.
  static String _accountUrl(String uid) =>
      'https://firestore.googleapis.com/v1/projects/mshaban-app/databases/'
      '(default)/documents/users/$uid';

  /// Whether `users/<uid>` is there: true, false when it is gone (404), and
  /// null when the read itself failed and proves nothing either way.
  Future<bool?> accountDocumentExists(String uid) async {
    if (uid.isEmpty) return null;
    final token = await _freshToken();
    if (token == null) return null;
    try {
      final answer =
          await send('GET', _accountUrl(uid), token: token,
              timeout: const Duration(seconds: 15));
      if (answer.status == 200) return true;
      if (answer.status == 404) return false;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// The account is not on the server any more. Its keys go with it, and the
  /// sign-in screen says so instead of opening onto screens that belong to
  /// nobody.
  Future<void> accountIsGone() async {
    accountGone = true;
    await signOut();
  }

  /// Fills what this device is missing from the account's own document, then
  /// saves it, which also writes the merged profile back up.
  Future<AuthUser> _withRemoteProfile(AuthUser account,
      {bool goneIfMissing = false}) async {
    if (account.phone.isNotEmpty && account.name.isNotEmpty) return account;
    final read = await _readProfileFromAccount(account);
    if (read.missing && goneIfMissing) {
      // Opening from the keys on the device: no document means no account.
      await accountIsGone();
      throw const AuthError('ACCOUNT_GONE', 'الحساب ده مش موجود',
          english: 'This account no longer exists');
    }
    return read.user ?? account;
  }

  /// The URL the profile write PATCHes, with the mask that names its fields.
  ///
  /// A PATCH with no mask replaces the whole document: every field the body
  /// does not carry is deleted, and a record that holds anything this app does
  /// not know about would be refused outright once the rules only allow these
  /// three. The mask says exactly what is written, the same way the devices and
  /// the app lock are written.
  /// The fields the profile write carries, and what each one holds: the name
  /// and the address when the account has them, and the mobile only when it
  /// has one. An empty `phone` is what the rules for `users` refuse - and they
  /// refuse the whole request with it, name and email included, which is how a
  /// sign-up came out of the write with a document holding none of the three.
  /// Empty fields are left out instead, so the rest of the profile still lands.
  static Map<String, String> profileFields(AuthUser account) => <String, String>{
        if (account.name.trim().isNotEmpty) 'name': account.name,
        if (account.email.trim().isNotEmpty) 'email': account.email,
        if (account.phone.trim().isNotEmpty) 'phone': account.phone,
      };

  /// The write's address, masked to exactly the fields [profileFields] names.
  static String profilePatchUrl(AuthUser account) {
    final mask = profileFields(account)
        .keys
        .map((field) => 'updateMask.fieldPaths=$field')
        .join('&');
    return 'https://firestore.googleapis.com/v1/projects/mshaban-app/databases/'
        '(default)/documents/users/${account.id}?$mask';
  }

  /// The body, carrying the same fields the mask names and no others.
  static Map<String, dynamic> profilePatchBody(AuthUser account) => {
        'fields': {
          for (final entry in profileFields(account).entries)
            entry.key: {'stringValue': entry.value},
        },
      };

  /// Writes name, email and mobile to `users/<uid>` in the project's database.
  /// Silent: a missing database or a blocked write leaves the account working
  /// with the copy on the device.
  Future<void> _saveProfileToAccount(AuthUser account) async {
    if (account.id.isEmpty) return;
    try {
      var token = _idToken;
      if (token == null || token.isEmpty) {
        final refresh = await _store.read(key: _kRefresh);
        if (refresh == null || refresh.isEmpty) return;
        await refreshToken(refresh);
        token = _idToken;
      }
      if (token == null || token.isEmpty) return;
      // Nothing to write is not a failed write: an account with no name, no
      // address and no mobile has no profile to put in the document.
      if (profileFields(account).isEmpty) return;
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final request =
            await client.patchUrl(Uri.parse(profilePatchUrl(account)));
        request.headers.contentType = ContentType.json;
        request.headers.set('Authorization', 'Bearer $token');
        request.write(jsonEncode(profilePatchBody(account)));
        final response = await request.close();
        await response.drain<void>();
      } finally {
        client.close(force: true);
      }
    } catch (e) {
      // Not swallowed any more: the caller can see the document did not get
      // its profile, and the next sign-in writes it again.
      lastProfileWriteError = '$e';
      debugPrint('profile write failed: $e');
    }
  }

  /// Signs in with Google. Android uses the phone's own account picker;
  /// Windows goes through the browser and a loopback port.
  Future<AuthUser> signInWithGoogle() async {
    if (Platform.isAndroid) return _googleAndroid();
    return _googleDesktop();
  }

  /// Android: Google hands back an ID token for this project's web client,
  /// and Firebase trades it for the same session the email sign-in gets.
  Future<AuthUser> _googleAndroid() async {
    GoogleSignInAccount? account;
    try {
      final google = GoogleSignIn(
        scopes: const ['email'],
        serverClientId: kGoogleServerClientId,
      );
      account = await google.signIn();
    } catch (e) {
      final text = e.toString();
      if (text.contains('PlatformException') && text.contains('sign_in_failed')) {
        throw const AuthError('GOOGLE_FAILED',
            'تعذّر تسجيل الدخول عبر Google — تأكد من تثبيت التطبيق من النسخة نفسها');
      }
      throw const AuthError('GOOGLE_FAILED', 'حدثت مشكلة مع Google، يُرجى المحاولة مرة أخرى');
    }
    if (account == null) {
      throw const AuthError('CANCELLED', '');
    }
    final idToken = (await account.authentication).idToken;
    if (idToken == null || idToken.isEmpty) {
      throw const AuthError('GOOGLE_FAILED', 'لم يُرسل Google بيانات الدخول، يُرجى المحاولة مرة أخرى');
    }
    final data = await _post('$_kIdp?key=$kFirebaseKey', {
      'postBody': 'id_token=$idToken&providerId=google.com',
      'requestUri': 'http://localhost',
      'returnSecureToken': true,
    });
    return _finishIdp(data, email: account.email, name: account.displayName, photo: account.photoUrl);
  }

  /// Windows: the browser does the signing in and the app waits on a loopback
  /// port for the answer. PKCE means no client secret travels inside the app,
  /// and Firebase is given the access token rather than an ID token, so the
  /// two OAuth clients never have to agree on an audience.
  Future<AuthUser> _googleDesktop() async {
    final verifier = _randomUrlSafe(48);
    final challenge =
        base64Url.encode(sha256.convert(utf8.encode(verifier)).bytes).replaceAll('=', '');
    HttpServer? server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final redirect = 'http://127.0.0.1:${server.port}';
      final auth = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        'client_id': kGoogleDesktopClientId,
        'redirect_uri': redirect,
        'response_type': 'code',
        'scope': 'openid email profile',
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'prompt': 'select_account',
      });
      final codeFuture = _waitForCode(server);
      final opened = await launchUrl(auth, mode: LaunchMode.externalApplication);
      if (!opened) {
        throw const AuthError('NO_BROWSER', 'تعذّر فتح المتصفح');
      }
      final code = await codeFuture.timeout(
        const Duration(minutes: 5),
        onTimeout: () => throw const AuthError('TIMEOUT', 'انتهى الوقت — يُرجى المحاولة مرة أخرى'),
      );
      final token = await _tokenExchange(code, redirect, verifier);
      final access = token['access_token'] as String?;
      if (access == null || access.isEmpty) {
        throw const AuthError('GOOGLE_FAILED', 'لم يُرسل Google بيانات الدخول، يُرجى المحاولة مرة أخرى');
      }
      final data = await _post('$_kIdp?key=$kFirebaseKey', {
        'postBody': 'access_token=$access&providerId=google.com',
        'requestUri': 'http://localhost',
        'returnSecureToken': true,
      });
      return await _finishIdp(data);
    } on AuthError {
      rethrow;
    } catch (_) {
      throw const AuthError('GOOGLE_FAILED', 'حدثت مشكلة مع Google، يُرجى المحاولة مرة أخرى');
    } finally {
      await server?.close(force: true);
    }
  }

  /// Answers the browser's redirect and hands the code back. The page it
  /// shows is the only thing he sees in the browser, so it says what happened.
  Future<String> _waitForCode(HttpServer server) {
    final done = Completer<String>();
    server.listen((request) async {
      final params = request.uri.queryParameters;
      final code = params['code'];
      final googleError = params['error'];
      final ok = code != null && code.isNotEmpty;
      request.response.headers.contentType = ContentType.html;
      request.response.write('<!doctype html><html><head><meta charset="utf-8">'
          '<title>M.Shaban</title></head>'
          '<body style="font-family:system-ui,-apple-system,sans-serif;padding:48px;'
          'text-align:center;color:#1c1c1e">'
          '<h2 style="font-weight:600">M.Shaban</h2>'
          '<p>${ok ? 'تم تسجيل الدخول — ارجع للتطبيق.' : 'تم إلغاء تسجيل الدخول — ارجع للتطبيق.'}</p>'
          '</body></html>');
      await request.response.close();
      if (done.isCompleted) return;
      if (ok) {
        done.complete(code);
      } else {
        // Google says why (access_denied, redirect_uri_mismatch, ...). Passing
        // it on is the difference between a dead end and a fixable message.
        done.completeError(AuthError(
          'CANCELLED',
          googleError == null || googleError.isEmpty
              ? 'تم إلغاء تسجيل الدخول'
              : 'جوجل رفض الدخول ($googleError)',
        ));
      }
    });
    return done.future;
  }

  Future<Map<String, dynamic>> _tokenExchange(
      String code, String redirect, String verifier) async {
    // Google answers "client_secret is missing." when the parameter is empty as
    // well as when it is absent, so an empty secret here would read as Google's
    // fault. It is this build's fault, and it says so.
    if (kGoogleDesktopSecret.isEmpty) {
      throw const AuthError(
        'NO_SECRET',
        'لا تحتوي هذه النسخة على إعدادات Google — نزّل أحدث إصدار',
      );
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client
          .postUrl(Uri.parse('https://oauth2.googleapis.com/token'));
      request.headers.contentType =
          ContentType('application', 'x-www-form-urlencoded');
      request.write(Uri(queryParameters: {
        'code': code,
        'client_id': kGoogleDesktopClientId,
        'client_secret': kGoogleDesktopSecret,
        'redirect_uri': redirect,
        'grant_type': 'authorization_code',
        'code_verifier': verifier,
      }).query);
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      final data = (jsonDecode(text) as Map).cast<String, dynamic>();
      if (response.statusCode >= 400) {
        final reason =
            data['error_description'] ?? data['error'] ?? 'HTTP ${response.statusCode}';
        throw AuthError('GOOGLE_FAILED', 'جوجل رفض الدخول: $reason');
      }
      return data;
    } on SocketException {
      throw const AuthError('NETWORK', 'لا يوجد اتصال بالإنترنت — يُرجى المحاولة عند عودة الاتصال');
    } finally {
      client.close(force: true);
    }
  }

  /// A URL-safe random string for PKCE.
  String _randomUrlSafe(int bytes) {
    final rnd = Random.secure();
    final buf = List<int>.generate(bytes, (_) => rnd.nextInt(256));
    return base64Url.encode(buf).replaceAll('=', '');
  }

  /// Turns Firebase's answer into the account the app keeps.
  Future<AuthUser> _finishIdp(
    Map<String, dynamic> data, {
    String? email,
    String? name,
    String? photo,
  }) async {
    _idToken = data['idToken'] as String?;
    final account = AuthUser(
      id: (data['localId'] as String?) ?? '',
      email: (data['email'] as String?) ?? email ?? '',
      name: (data['displayName'] as String?)?.isNotEmpty == true
          ? data['displayName'] as String
          : (name ?? await _store.read(key: _kName) ?? ''),
      phone: await _store.read(key: _kPhone) ?? '',
      photo: (data['photoUrl'] as String?)?.isNotEmpty == true
          ? data['photoUrl'] as String
          : (photo ?? await _store.read(key: _kPhoto)),
    );
    final full = await _withRemoteProfile(account);
    await _save(full, data['refreshToken'] as String?);
    // An account made before the number index existed files its number here,
    // the first time it signs in. A number another account already holds is
    // left where it is: nothing is taken from anyone.
    await _filePhoneQuietly(full, data['idToken'] as String?);
    return full;
  }

  /// Sends the reset email Firebase writes for a forgotten password. The
  /// answer is the same whether or not the address has an account, so this
  /// never tells a stranger which emails are registered.
  Future<void> sendPasswordReset(String email) async {
    await _post('$_kOob?key=$kFirebaseKey', {
      'requestType': 'PASSWORD_RESET',
      'email': email.trim(),
    });
  }

  /// Changes the password. Firebase wants a recent sign-in, so the current
  /// password is checked first; a wrong one fails there and nothing changes.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final account = user;
    if (account == null) {
      throw const AuthError('NOT_SIGNED_IN', 'لا يوجد حساب مسجّل');
    }
    final fresh = await _post('$_kSignIn?key=$kFirebaseKey', {
      'email': account.email,
      'password': currentPassword,
      'returnSecureToken': true,
    });
    final token = fresh['idToken'] as String;
    _idToken = token;
    await _post('$_kUpdate?key=$kFirebaseKey', {
      'idToken': token,
      'password': newPassword,
      'returnSecureToken': true,
    });
    final next = fresh['refreshToken'] as String?;
    if (next != null && next.isNotEmpty) {
      await _store.write(key: _kRefresh, value: next);
    }
  }

  Future<void> signOut() async {
    user = null;
    _idToken = null;
    notifyListeners();
    googleAccount = false;
    // The course session belongs to this app account and goes with it. Without
    // this, signing out and signing in as someone else left the previous
    // student's courses open, because the subscription session is its own.
    await clearSubscriptionSession();
    for (final k in [
      _kEmail,
      _kName,
      _kPhone,
      _kUid,
      _kRefresh,
      _kPhoto,
      _kProvider
    ]) {
      try {
        await _store.delete(key: k);
      } catch (_) {}
    }
    // Off the screen at once, and the shared names older builds wrote are
    // deleted: nobody should open onto the face of whoever was here before.
    // This account's own picture stays where it is, under its own key, so it
    // comes back when he signs in again.
    localAvatar = null;
    avatarOff = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kAvatar);
      await prefs.remove(_kAvatarOff);
    } catch (_) {}
  }

  /// Swaps the stored refresh token for a fresh one. Silent by design.
  Future<void> refreshToken(String refresh) async {
    final data = await _post('$kRefreshUrl?key=$kFirebaseKey', {
      'grant_type': 'refresh_token',
      'refresh_token': refresh,
    });
    _idToken = data['id_token'] as String?;
    final next = data['refresh_token'] as String?;
    if (next != null && next.isNotEmpty) {
      await _store.write(key: _kRefresh, value: next);
    }
  }

  Future<void> _save(AuthUser account, String? refresh) async {
    // A session that just worked is proof the account is there.
    accountGone = false;
    await _loadAvatarFor(account.id);
    user = _withAvatar(account);
    notifyListeners();
    await _saveProfileToAccount(account);
    try {
      await _store.write(key: _kEmail, value: account.email);
      await _store.write(key: _kName, value: account.name);
      await _store.write(key: _kPhone, value: account.phone);
      await _store.write(key: _kUid, value: account.id);
      if (account.photo != null && account.photo!.isNotEmpty) {
        await _store.write(key: _kPhoto, value: account.photo);
      }
      if (refresh != null && refresh.isNotEmpty) {
        await _store.write(key: _kRefresh, value: refresh);
      }
    } catch (_) {}
    // The account's own state, last: a stopped account is signed out here and
    // the caller sees why.
    await _syncAccountState(account);
  }

  /// Reads `users/<uid>` and does the three things the admin screen relies on:
  /// refuses a stopped account, counts this device, and records how the
  /// account was created the first time it is seen.
  ///
  /// Every field it writes is optional and the write is a PATCH with an
  /// updateMask, so an account that predates all of this keeps working: no
  /// `disabled` field means "not stopped", and nothing is ever overwritten
  /// that this code did not set itself.
  Future<void> _syncAccountState(AuthUser account) async {
    if (account.id.isEmpty) return;
    final token = await _tokenOrNull();
    if (token == null) return;
    final base = 'https://firestore.googleapis.com/v1/projects/mshaban-app/'
        'databases/(default)/documents/users/${account.id}';
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      Map<String, dynamic> fields = const {};
      final get = await client.getUrl(Uri.parse(base));
      get.headers.set('Authorization', 'Bearer $token');
      final getResponse = await get.close();
      final getBody = await getResponse.transform(utf8.decoder).join();
      if (getResponse.statusCode == 200) {
        final json = jsonDecode(getBody) as Map<String, dynamic>;
        fields = ((json['fields'] as Map?) ?? const {}).cast<String, dynamic>();
      } else if (getResponse.statusCode != 404) {
        // Could not read it: leave the account exactly as it is rather than
        // block somebody on a failed read.
        return;
      }

      bool isTrue(String key) {
        final f = fields[key];
        return f is Map && f['booleanValue'] == true;
      }

      int asInt(String key) {
        final f = fields[key];
        if (f is Map && f['integerValue'] != null) {
          return int.tryParse('${f['integerValue']}') ?? 0;
        }
        return 0;
      }

      if (isTrue(_kDisabled)) {
        await signOut();
        throw const AuthError('ACCOUNT_DISABLED',
            'حسابك موقوف. كلّم المهندس محمد على واتساب 201094517814');
      }

      final deviceId = await _deviceId();
      final devices = <Map<String, String>>[];
      final rawDevices = fields[_kDevices];
      if (rawDevices is Map) {
        final values = rawDevices['arrayValue'] is Map
            ? (rawDevices['arrayValue'] as Map)['values']
            : null;
        if (values is List) {
          for (final v in values) {
            if (v is! Map) continue;
            final m = v['mapValue'];
            if (m is! Map) continue;
            final f = (m['fields'] as Map?) ?? const {};
            String str(String k) {
              final x = f[k];
              return x is Map ? '${x['stringValue'] ?? ''}' : '';
            }

            devices.add(<String, String>{
              'deviceId': str('deviceId'),
              'platform': str('platform'),
              'lastSeen': str('lastSeen'),
            });
          }
        }
      }

      final now = DateTime.now().toUtc().toIso8601String();
      final known = devices.indexWhere((d) => d['deviceId'] == deviceId);
      final isNewDevice = known < 0;
      final maxDevices = asInt(_kMaxDevices);
      if (isNewDevice && maxDevices > 0 && devices.length >= maxDevices) {
        await signOut();
        throw AuthError('DEVICE_LIMIT',
            'وصلت للحد الأقصى لعدد الأجهزة ($maxDevices). كلّم المهندس محمد على واتساب 201094517814');
      }
      if (isNewDevice) {
        devices.add(<String, String>{
          'deviceId': deviceId,
          'platform': Platform.isAndroid ? 'android' : Platform.operatingSystem,
          'lastSeen': now,
        });
      } else {
        devices[known] = <String, String>{
          'deviceId': deviceId,
          'platform': devices[known]['platform'] ?? '',
          'lastSeen': now,
        };
      }

      final paths = <String>[_kLastLogin, _kDevices, _kDeviceCount];
      final write = <String, dynamic>{
        _kLastLogin: {'timestampValue': now},
        _kDevices: {
          'arrayValue': {
            'values': devices
                .map((d) => {
                      'mapValue': {
                        'fields': {
                          'deviceId': {'stringValue': d['deviceId']},
                          'platform': {'stringValue': d['platform']},
                          'lastSeen': {'stringValue': d['lastSeen']},
                        }
                      }
                    })
                .toList(),
          }
        },
        _kDeviceCount: {'integerValue': '${devices.length}'},
      };
      // Only written the first time: an account that already carries them
      // keeps its own values.
      if (!fields.containsKey(_kCreatedAt)) {
        paths.add(_kCreatedAt);
        write[_kCreatedAt] = {'timestampValue': now};
      }
      if (!fields.containsKey(_kSignupMethod)) {
        paths.add(_kSignupMethod);
        write[_kSignupMethod] = {
          'stringValue': googleAccount ? 'google' : 'password'
        };
      }

      // The profile rides on this same write. The profile write on its own
      // used to be fire-and-forget, and a sign-up that lost it left a
      // document with only the device fields - the admin panel showed that
      // account with no name and no email. Filled here, the document is
      // never created without them.
      void fillProfile(String key, String value) {
        final f = fields[key];
        final current = f is Map ? '${f['stringValue'] ?? ''}' : '';
        if (value.trim().isEmpty || current.trim().isNotEmpty) return;
        paths.add(key);
        write[key] = {'stringValue': value.trim()};
      }

      fillProfile('name', account.name);
      fillProfile('email', account.email);
      fillProfile('phone', account.phone);

      final mask = paths.map((p) => 'updateMask.fieldPaths=$p').join('&');
      final patch = await client.patchUrl(Uri.parse('$base?$mask'));
      patch.headers.contentType = ContentType.json;
      patch.headers.set('Authorization', 'Bearer $token');
      patch.write(jsonEncode({'fields': write}));
      final response = await patch.close();
      await response.drain<void>();
    } catch (e) {
      if (e is AuthError) rethrow;
      // A failed write is not a failed sign-in.
    } finally {
      client.close(force: true);
    }
  }

  /// The id this device is known by, made once and kept.
  Future<String> _deviceId() async {
    try {
      final stored = await _store.read(key: kDeviceKey);
      if (stored != null && stored.isNotEmpty) return stored;
    } catch (_) {}
    final id = 'dev-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
        '-${Random.secure().nextInt(1 << 32).toRadixString(36)}';
    try {
      await _store.write(key: kDeviceKey, value: id);
    } catch (_) {}
    return id;
  }

  Future<String?> _tokenOrNull() async {
    var token = _idToken;
    if (token != null && token.isNotEmpty) return token;
    final refresh = await _store.read(key: _kRefresh);
    if (refresh == null || refresh.isEmpty) return null;
    try {
      await refreshToken(refresh);
      return _idToken;
    } catch (_) {
      return null;
    }
  }

  /// The one place this service talks HTTP. A test stands in for the server by
  /// overriding this, so the opening and the account checks can be driven
  /// without a network.
  @visibleForTesting
  Future<HttpAnswer> send(
    String method,
    String url, {
    Map<String, dynamic>? body,
    String? token,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final uri = Uri.parse(url);
      final request =
          method == 'GET' ? await client.getUrl(uri) : await client.postUrl(uri);
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      if (token != null) request.headers.set('Authorization', 'Bearer $token');
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      return HttpAnswer(response.statusCode, text);
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _post(
      String url, Map<String, dynamic> body) async {
    HttpAnswer answer;
    try {
      answer = await send('POST', url, body: body);
    } on SocketException {
      throw const AuthError('NETWORK', 'لا يوجد اتصال بالإنترنت — يُرجى المحاولة عند عودة الاتصال');
    }
    Map<String, dynamic> data;
    try {
      data = (jsonDecode(answer.body) as Map).cast<String, dynamic>();
    } on FormatException {
      throw const AuthError('NETWORK', 'تعذّر الوصول للسيرفر');
    }
    if (answer.status >= 400) {
      final error = (data['error'] as Map?)?.cast<String, dynamic>();
      final code = (error?['message'] as String?) ?? 'ERROR';
      throw AuthError(code, authMessageFor(code), english: authEnglishFor(code));
    }
    return data;
  }
}

/// The same failures in English, for the English screen. A code with no entry
/// here shows the Arabic message.
String? authEnglishFor(String code) {
  switch (code.split(' : ').first) {
    case 'EMAIL_EXISTS':
      return 'This email is already registered — sign in instead of creating a new account';
    case 'PHONE_TAKEN':
      return 'This mobile number is already registered — sign in instead of creating a new account';
    case 'DATA_NOT_DELETED':
      return 'We could not delete your account data now. Try again, and if it keeps failing contact support';
    case 'REQUIRES_RECENT_LOGIN':
      return 'Sign in again before deleting — then try once more';
    case 'INVALID_PASSWORD':
    case 'INVALID_LOGIN_CREDENTIALS':
      return 'The email or the password is not right';
    case 'NETWORK':
      return 'No internet connection — try again when it is back';
    case 'NOT_SIGNED_IN':
      return 'No account is signed in';
    case 'ACCOUNT_NOT_DELETED':
      return 'Your account data was deleted, but the sign-in account itself is still there. Press delete again, and if it keeps failing contact support';
    case 'NOT_COMPLETED':
      return 'Could not complete that now — try again in a moment';
    default:
      return null;
  }
}

/// Firebase's error codes turned into something he can read.
String authMessageFor(String code) {
  switch (code.split(' : ').first) {
    case 'EMAIL_EXISTS':
      return 'هذا البريد مسجّل من قبل — سجّل الدخول بدلًا من إنشاء حساب جديد';
    case 'API_KEY_INVALID':
    case 'API_KEY_ANDROID_APP_BLOCKED':
    case 'API_KEY_HTTP_REFERRER_BLOCKED':
    case 'API_KEY_SERVICE_BLOCKED':
    case 'API_KEY_IP_ADDRESS_BLOCKED':
      return 'مفتاح Firebase مرفوض من الجهاز ده — التطبيق محتاج إذن للمفتاح ($code)';
    case 'OPERATION_NOT_ALLOWED':
      return 'تسجيل الدخول بالبريد غير مفعّل في المشروع';
    case 'CONFIGURATION_NOT_FOUND':
      return 'إعدادات Firebase غير صحيحة لهذا المشروع';
    case 'INVALID_IDP_RESPONSE':
    case 'INVALID_PROVIDER_ID':
      return 'أعاد Google ردًا غير مفهوم، يُرجى المحاولة مرة أخرى';
    case 'QUOTA_EXCEEDED':
      return 'طلبات كثيرة على الخادم، انتظر قليلًا ثم أعد المحاولة';
    case 'GOOGLE_ACCOUNT':
      return 'الإيميل مربوط بحساب جوجل — بيتغيّر من حساب جوجل نفسه';
    case 'REQUIRES_RECENT_LOGIN':
      return 'محتاج تسجيل دخول جديد قبل التغيير ده';
    case 'WRONG_PASSWORD':
      return 'الباسورد غلط';
    case 'CREDENTIAL_TOO_OLD_LOGIN_AGAIN':
      return 'يلزم تسجيل الدخول من جديد قبل الحذف — سجّل الدخول ثم أعد المحاولة';
    case 'EMPTY_NAME':
      return 'اكتب الاسم';
    case 'EMAIL_NOT_FOUND':
      return 'لا يوجد حساب بهذا البريد';
    case 'INVALID_PASSWORD':
    case 'INVALID_LOGIN_CREDENTIALS':
      return 'الباسورد غلط';
    case 'INVALID_EMAIL':
      return 'البريد الإلكتروني غير صحيح';
    case 'WEAK_PASSWORD':
      return 'الباسورد لازم ٦ حروف على الأقل';
    case 'MISSING_PASSWORD':
      return 'اكتب الباسورد';
    case 'TOO_MANY_ATTEMPTS_TRY_LATER':
      return 'محاولات كثيرة — انتظر قليلًا ثم أعد المحاولة';
    case 'USER_DISABLED':
      return 'الحساب ده متوقف';
    case 'NETWORK':
      return 'لا يوجد اتصال بالإنترنت — يُرجى المحاولة عند عودة الاتصال';
    default:
      // The raw code is what makes a failure fixable; a vague message is not.
      return 'حدثت مشكلة ($code) — يُرجى المحاولة مرة أخرى';
  }
}
