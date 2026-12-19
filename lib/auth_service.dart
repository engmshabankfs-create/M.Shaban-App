import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';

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
const String _kRefresh = 'https://securetoken.googleapis.com/v1/token';
const String _kOob = 'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode';
const String _kIdp =
    'https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp';

/// The project's web client ID. A Google ID token is issued for this client,
/// which is what Firebase checks when it accepts the token. Public by design:
/// it ships inside the app, like the API key above.
const String kGoogleServerClientId =
    '324900274889-i41g5r7s4qr2foqkt974gqul4umuce12.apps.googleusercontent.com';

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

/// A sign-in failure with a message already fit to show.
class AuthError implements Exception {
  const AuthError(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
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

  bool ready = false;
  AuthUser? user;
  String? _idToken;

  bool get signedIn => user != null;

  /// Reads the stored account. Never throws: a storage failure means signed
  /// out, not a broken app.
  Future<void> init() async {
    try {
      final email = await _store.read(key: _kEmail);
      final refresh = await _store.read(key: _kRefresh);
      if (email != null && refresh != null && email.isNotEmpty) {
        user = AuthUser(
          id: await _store.read(key: _kUid) ?? '',
          email: email,
          name: await _store.read(key: _kName) ?? '',
          phone: await _store.read(key: _kPhone) ?? '',
          photo: await _store.read(key: _kPhoto),
        );
        // Best effort: offline keeps him in, online gets a fresh token.
        refreshToken(refresh).catchError((_) {});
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
    final account = AuthUser(
      id: (data['localId'] as String?) ?? '',
      email: (data['email'] as String?) ?? email.trim(),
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
    await _save(account, data['refreshToken'] as String?);
    return account;
  }

  /// Signs in with the Google account on the phone.
  ///
  /// Google hands back an ID token for this project's web client; Firebase
  /// trades it for the same session the email sign-in gets, so everything
  /// after this point (stored account, refresh token, offline start) is the
  /// same code.
  Future<AuthUser> signInWithGoogle() async {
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
        throw const AuthError(
            'GOOGLE_FAILED', 'جوجل مش قادر يسجّل الدخول — اتأكد إن التطبيق متثبّت من نفس البيلد');
      }
      throw const AuthError('GOOGLE_FAILED', 'حصلت مشكلة مع جوجل، جرّب تاني');
    }
    if (account == null) {
      throw const AuthError('CANCELLED', '');
    }
    final idToken = (await account.authentication).idToken;
    if (idToken == null || idToken.isEmpty) {
      throw const AuthError('GOOGLE_FAILED', 'جوجل مبعتش بيانات الدخول، جرّب تاني');
    }
    final data = await _post('$_kIdp?key=$kFirebaseKey', {
      'postBody': 'id_token=$idToken&providerId=google.com',
      'requestUri': 'http://localhost',
      'returnSecureToken': true,
    });
    _idToken = data['idToken'] as String?;
    final next = AuthUser(
      id: (data['localId'] as String?) ?? '',
      email: (data['email'] as String?) ?? account.email,
      name: (data['displayName'] as String?)?.isNotEmpty == true
          ? data['displayName'] as String
          : account.displayName ?? '',
      phone: await _store.read(key: _kPhone) ?? '',
      photo: (data['photoUrl'] as String?)?.isNotEmpty == true
          ? data['photoUrl'] as String
          : account.photoUrl,
    );
    await _save(next, data['refreshToken'] as String?);
    return next;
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
      throw const AuthError('NOT_SIGNED_IN', 'مفيش حساب مسجّل');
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
    for (final k in [_kEmail, _kName, _kPhone, _kUid, _kRefresh, _kPhoto]) {
      try {
        await _store.delete(key: k);
      } catch (_) {}
    }
  }

  /// Swaps the stored refresh token for a fresh one. Silent by design.
  Future<void> refreshToken(String refresh) async {
    final data = await _post('$_kRefresh?key=$kFirebaseKey', {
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
    user = account;
    notifyListeners();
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
  }

  Future<Map<String, dynamic>> _post(
      String url, Map<String, dynamic> body) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.postUrl(Uri.parse(url));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      Map<String, dynamic> data;
      try {
        data = (jsonDecode(text) as Map).cast<String, dynamic>();
      } on FormatException {
        throw const AuthError('NETWORK', 'تعذّر الوصول للسيرفر');
      }
      if (response.statusCode >= 400) {
        final error = (data['error'] as Map?)?.cast<String, dynamic>();
        final code = (error?['message'] as String?) ?? 'ERROR';
        throw AuthError(code, authMessageFor(code));
      }
      return data;
    } on SocketException {
      throw const AuthError('NETWORK', 'مفيش نت — جرّب تاني لما النت يرجع');
    } finally {
      client.close(force: true);
    }
  }
}

/// Firebase's error codes turned into something he can read.
String authMessageFor(String code) {
  switch (code.split(' : ').first) {
    case 'EMAIL_EXISTS':
      return 'الإيميل ده متسجّل قبل كده — سجّل دخول بدل ما تعمل حساب جديد';
    case 'EMAIL_NOT_FOUND':
      return 'مفيش حساب بالإيميل ده';
    case 'INVALID_PASSWORD':
    case 'INVALID_LOGIN_CREDENTIALS':
      return 'الباسورد غلط';
    case 'INVALID_EMAIL':
      return 'الإيميل مش مظبوط';
    case 'WEAK_PASSWORD':
      return 'الباسورد لازم ٦ حروف على الأقل';
    case 'MISSING_PASSWORD':
      return 'اكتب الباسورد';
    case 'TOO_MANY_ATTEMPTS_TRY_LATER':
      return 'محاولات كتير — استنى شوية وجرّب تاني';
    case 'USER_DISABLED':
      return 'الحساب ده متوقف';
    case 'NETWORK':
      return 'مفيش نت — جرّب تاني لما النت يرجع';
    default:
      return 'حصلت مشكلة، جرّب تاني';
  }
}
