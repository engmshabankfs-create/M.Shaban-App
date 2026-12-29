import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:url_launcher/url_launcher.dart';

import 'lesson_position.dart';
import 'mshv.dart';
import 'player.dart';

import 'auth_service.dart' show kFirebaseKey;
import 'sub_session.dart';
import 'strings.dart';
import 'support.dart';
import 'hover.dart';
import 'theme.dart';

/// The Subscriptions section: a subscriber signs in with the username and
/// password he made for them, and the app asks Firebase whether that account
/// is an active subscriber before it shows anything.
///
/// Firebase Authentication and Firestore are used over their REST APIs, the
/// same way the app's own account screen does it, so the section behaves
/// identically on Android and on Windows with no plugin and no
/// google-services.json.
///
/// The subscriber accounts live in the app's existing Firebase project. A
/// subscriber's email is "<username>@subscribers.mshaban.app"; the student only
/// ever types the part before the @, so nobody has to know the domain.

const String kSubscriberDomain = 'subscribers.mshaban.app';

const String _kSignInUrl =
    'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword';
const String _kRefreshUrlDefault =
    'https://securetoken.googleapis.com/v1/token';

/// Where a stored session is exchanged for a fresh token. Only a test ever
/// changes it.
@visibleForTesting
String secureTokenBase = _kRefreshUrlDefault;

String get _kRefreshUrl => secureTokenBase;
const String _kDocsDefault =
    'https://firestore.googleapis.com/v1/projects/mshaban-app/databases/(default)/documents';

/// Where the documents are read from. Only a test ever changes it; the app
/// always asks the real project.
@visibleForTesting
String firestoreDocsBase = _kDocsDefault;

String get _kDocs => firestoreDocsBase;

/// How long a check that succeeded keeps the app working with no connection.
///
/// Four days, his number: long enough for a trip or a week of bad signal, short
/// enough that a cancelled account stops working in days instead of never. The
/// first successful check after it renews it and starts the count again.
const Duration kOfflineGrace = Duration(days: 4);

/// The clock the grace is measured on. Only a test ever changes it.
@visibleForTesting
DateTime Function() subscriptionClock = DateTime.now;

/// What a student reads when the grace has run out and the video needs a check.
const SubError kNeedsConnection = SubError(
  'محتاج نت للتأكيد، وصّل النت وجرّب تاني',
  'Needs a connection to confirm; connect and try again',
);

/// What the app knows about the signed-in subscriber.
class Subscriber {
  const Subscriber({
    required this.username,
    required this.email,
    required this.name,
    required this.active,
    required this.until,
    required this.idToken,
    this.packages = const <String>[],
  });

  final String username;
  final String email;
  final String name;
  final bool active;

  /// Last day the subscription is valid, when he set one.
  final String? until;
  final String idToken;

  /// The package ids this account is open on: plumbing, hvac, fire, full.
  final List<String> packages;

  Subscriber copyWith(
      {String? idToken, String? name, bool? active, String? until}) {
    return Subscriber(
      username: username,
      email: email,
      name: name ?? this.name,
      active: active ?? this.active,
      until: until ?? this.until,
      idToken: idToken ?? this.idToken,
      packages: packages,
    );
  }

  /// The moment the term runs out, or null when there is nothing to compare:
  /// no date at all, or one this app cannot read.
  ///
  /// A plain date ("2026-12-31") is the last day he has, so the term runs out
  /// when the next day starts - not at midnight of the date he was given. A
  /// value that carries a time is the exact moment it runs out.
  DateTime? get expiry {
    final raw = until?.trim();
    if (raw == null || raw.isEmpty) return null;
    final m = _isoDate.firstMatch(raw);
    // Anything that is not an ISO date or date-time is not a date this app can
    // read. A term is never ended by a value it could not understand.
    if (m == null) return null;
    final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
    // Dart's own parser rolls impossible parts over - the 13th month becomes
    // January of the next year, the 45th day the middle of the next month -
    // so a typo could quietly close an account. The date has to come back the
    // way it went in.
    final probe = DateTime.utc(y, mo, d);
    if (probe.year != y || probe.month != mo || probe.day != d) return null;
    final at = DateTime.tryParse(raw);
    if (at == null) return null;
    if (m[4] != null) return at;
    return DateTime(at.year, at.month, at.day).add(const Duration(days: 1));
  }

  static final RegExp _isoDate = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})'
    r'(?:[T ](\d{2}):\d{2}(?::\d{2})?(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?)?$',
  );

  /// Whether the term has run out at [now].
  bool expiredAt(DateTime now) {
    final e = expiry;
    return e != null && !now.isBefore(e);
  }

  /// Whether a course may open at [now]: the account is on, and the term has
  /// not run out. The date is read on every check, so the block does not wait
  /// for anybody to remember to flip `active`.
  bool openAt(DateTime now) => active && !expiredAt(now);

  /// The same answer, for the clock on this device.
  bool get open => openAt(DateTime.now());
}

/// A package: what a student actually subscribes to. Plumbing, fire, HVAC,
/// or the full package. /packages/{id}
class Package {
  const Package({
    required this.id,
    required this.title,
    required this.description,
    required this.cover,
    required this.order,
  });

  final String id;
  final String title;
  final String description;
  final String cover;
  final int order;
}

/// One package as the app needs it: the key and, when Firestore carries it,
/// the sealed `.mshpkg` envelope.
class PackageMaterial {
  const PackageMaterial({
    required this.packageId,
    required this.key,
    this.envelope,
  });

  final String packageId;
  final Uint8List key;
  final Map<String, dynamic>? envelope;
}

/// One course as Firestore holds it: /courses/{id}.
class Course {
  const Course({
    required this.id,
    required this.title,
    required this.description,
    required this.cover,
    required this.lessons,
    required this.order,
    this.package = '',
    this.presenter = '',
  });

  final String id;
  final String title;
  final String description;

  /// A picture URL. Empty when he has not put one on the document yet, and
  /// the card then draws its own navy block instead of a broken image.
  final String cover;
  final int lessons;
  final int order;

  /// Which package this course belongs to, matching the id in /packages.
  final String package;

  /// Who teaches it, as the admin types it in the document. Empty means the
  /// card shows no line at all - never a made-up name.
  final String presenter;
}

/// A failure with something to show the student.
class SubError implements Exception {
  const SubError(this.ar, this.en);
  final String ar;
  final String en;
}

/// The rules refused a package document: the subscription is not active or does
/// not cover this package. To the student this is a revoked subscription, never
/// a network problem.
class PackageForbidden implements Exception {
  const PackageForbidden(this.ar, this.en);
  final String ar;
  final String en;
}

/// How long a reply may take before the app stops waiting and says so. The
/// socket timeout only covers the connect; this is the answer itself.
const Duration _kReplyTimeout = Duration(seconds: 20);

/// The exact request the device list is written with.
///
/// The rules allow an update only when the body carries `devices` and the diff
/// touches nothing else, so both halves of this are load-bearing: the update
/// mask names one field, and the body carries that one field and nothing more.
@visibleForTesting
String devicesPatchUrl(String email) => '$_kDocs/subscriptions/$email'
    '?updateMask.fieldPaths=devices&key=$kFirebaseKey';

@visibleForTesting
Map<String, dynamic> devicesPatchBody(List<String> devices) =>
    <String, dynamic>{
      'fields': <String, dynamic>{
        'devices': <String, dynamic>{
          'arrayValue': <String, dynamic>{
            'values': <Map<String, dynamic>>[
              for (final d in devices) <String, dynamic>{'stringValue': d},
            ],
          },
        },
      },
    };

/// The exact request the backup passcode is written with.
///
/// Not on the subscriber's document: the staff build reads those, and the
/// passcode is for the admin build alone. A document of its own under applock/
/// is the only thing Firestore can keep from one reader and show to another.
/// The update mask names both fields, so a write here can touch nothing else.
@visibleForTesting
String backupCodePatchUrl(String email) => '$_kDocs/applock/$email'
    '?updateMask.fieldPaths=code&updateMask.fieldPaths=updatedAt'
    '&key=$kFirebaseKey';

@visibleForTesting
Map<String, dynamic> backupCodePatchBody(String code, {DateTime? at}) =>
    <String, dynamic>{
      'fields': <String, dynamic>{
        'code': <String, dynamic>{'stringValue': code},
        'updatedAt': <String, dynamic>{
          'timestampValue': (at ?? DateTime.now()).toUtc().toIso8601String(),
        },
      },
    };

/// Writes the backup passcode to applock/{email}, the one place the admin build
/// reads and the staff build does not.
///
/// The passcode itself never leaves the device otherwise (only a salted hash is
/// kept, in secure storage), so this is the one place the plain code is sent.
/// It uses the session already on the device: the stored refresh token is
/// exchanged for a fresh idToken, which is why it works from Settings with the
/// subscriptions screen closed. False when nobody is signed in or the write was
/// refused - the lock keeps working either way.
Future<bool> saveBackupCode(String code) async {
  final value = code.trim();
  if (value.isEmpty) return false;
  const store = FlutterSecureStorage();
  String? refresh;
  String? email;
  try {
    refresh = await store.read(key: kSubTokenKey);
    email = await store.read(key: kSubNameKey);
  } catch (_) {
    return false;
  }
  if (refresh == null || refresh.isEmpty || email == null || email.isEmpty) {
    return false;
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final refreshRequest =
        await client.postUrl(Uri.parse('$_kRefreshUrl?key=$kFirebaseKey'));
    refreshRequest.headers.contentType = ContentType.json;
    refreshRequest.write(jsonEncode(<String, String>{
      'grant_type': 'refresh_token',
      'refresh_token': refresh,
    }));
    final refreshResponse = await refreshRequest.close();
    final refreshText = await refreshResponse.transform(utf8.decoder).join();
    if (refreshResponse.statusCode != 200) return false;
    final refreshJson =
        (jsonDecode(refreshText) as Map).cast<String, dynamic>();
    final token = refreshJson['id_token'] as String?;
    if (token == null || token.isEmpty) return false;

    final request = await client.patchUrl(Uri.parse(backupCodePatchUrl(email)));
    request.headers.contentType = ContentType.json;
    request.headers.set('Authorization', 'Bearer $token');
    request.write(jsonEncode(backupCodePatchBody(value)));
    final response = await request.close();
    await response.transform(utf8.decoder).join();
    return response.statusCode == 200;
  } catch (_) {
    return false;
  } finally {
    client.close(force: true);
  }
}

class Subscriptions extends ChangeNotifier {
  Subscriptions({FlutterSecureStorage? store})
      : _store = store ?? const FlutterSecureStorage() {
    subscriptionSessionEpoch.addListener(_onSessionDropped);
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    subscriptionSessionEpoch.removeListener(_onSessionDropped);
    super.dispose();
  }

  /// A read that lands after the screen closed is not an error: it is a screen
  /// that is no longer there to draw it.
  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  /// Fills the state directly, so the screens can be rendered and looked at
  /// without a network or an account. Only the screenshot harness uses it.
  @visibleForTesting
  void seedForTest(
    Subscriber subscriber,
    List<Course> list, {
    List<Package> packageList = const <Package>[],
  }) {
    restored = true;
    checking = false;
    _boundFor = accountId;
    me = subscriber;
    courses = list;
    packages = packageList;
    coursesLoaded = true;
    notifyListeners();
  }

  final FlutterSecureStorage _store;

  /// The app account that is signed in right now, as the section was opened.
  /// A course session stored under a different one is not shown and not used.
  String accountId = '';

  /// The app account the stored session was already checked against, so a
  /// screen that keeps reading does not go back to storage every time.
  String? _boundFor;

  /// A session that belongs to another app account is dropped here, before it
  /// is read, before it is refreshed, and before any document is fetched with
  /// it. Signing out of the app clears it too (see [clearSubscriptionSession]).
  Future<bool> _boundToAccount() async {
    if (_boundFor == accountId) return true;
    String stored = '';
    try {
      stored = (await _store.read(key: kSubAccountKey)) ?? '';
    } catch (_) {}
    if (stored == accountId) {
      _boundFor = accountId;
      return true;
    }
    _boundFor = null;
    await clearSubscriptionSession(store: _store);
    me = null;
    courses = const <Course>[];
    packages = const <Package>[];
    coursesLoaded = false;
    notifyListeners();
    return false;
  }

  /// The app account signed out or changed: whatever this instance was holding
  /// is let go of at once, so no screen keeps showing someone else's courses.
  void _onSessionDropped() {
    if (me == null && courses.isEmpty) return;
    me = null;
    courses = const <Course>[];
    packages = const <Package>[];
    coursesLoaded = false;
    errorAr = null;
    errorEn = null;
    notifyListeners();
  }

  Subscriber? me;
  List<Package> packages = const <Package>[];
  List<Course> courses = const <Course>[];
  bool coursesLoaded = false;
  String? coursesErrorAr;
  String? coursesErrorEn;

  // ------------------------------------------------------------- the catalog
  //
  // What the section shows before anyone signs in: the packages and the
  // courses inside them, read without a token. Nothing here is a course file,
  // a key, or anything about a student: it is the same display metadata the
  // signed-in screens draw, and the rules are what decide whether the read is
  // allowed at all.
  List<Package> catalogPackages = const <Package>[];
  List<Course> catalogCourses = const <Course>[];
  bool catalogLoaded = false;
  bool catalogBusy = false;
  String? catalogErrorAr;
  String? catalogErrorEn;

  /// The rules refused the anonymous read. Not an error the visitor can fix,
  /// so the catalog says so plainly and offers the sign-in screen instead.
  bool catalogClosed = false;

  /// The account is on as many devices as it is allowed, or this device could
  /// not be registered. Either way the section stays closed.
  bool deviceBlocked = false;
  String deviceBlockedAr = '';
  String deviceBlockedEn = '';
  bool busy = false;
  String? errorAr;
  String? errorEn;
  bool restored = false;

  /// True while a stored session is being checked. The section shows the
  /// branded loading screen for exactly this long: until it is known whether
  /// there is a session, so the sign-in form is never drawn and then pulled
  /// away from someone who is already signed in.
  bool checking = false;

  String get username => me?.username ?? '';

  /// The email Firebase knows this student by.
  static String emailFor(String username) {
    final clean = username.trim().toLowerCase().replaceAll(' ', '');
    return clean.isEmpty ? '' : '$clean@$kSubscriberDomain';
  }

  Future<void> restore() async {
    if (restored) return;
    restored = true;
    checking = true;
    notifyListeners();
    try {
      // Before the stored token is even read: a session that belongs to another
      // app account is dropped, not restored.
      if (!await _boundToAccount()) return;
      final refresh = await _store.read(key: kSubTokenKey);
      if (refresh == null || refresh.isEmpty) return;
      final email = await _store.read(key: kSubNameKey);
      (String, String?)? token;
      try {
        token = await _refreshToken(refresh);
      } catch (_) {
        token = null;
      }
      // No connection to mint a token is not "signed out": the last state the
      // server gave is what the app runs on, inside the grace.
      if (token == null || email == null) {
        if (_refreshRejected) {
          // The session itself is over. The stored state is not used, and the
          // section says which of the two it is.
          sessionExpired = true;
          me = null;
          courses = const <Course>[];
          packages = const <Package>[];
          coursesLoaded = true;
          errorAr = 'انتهت صلاحية الجلسة، سجّل الدخول تاني';
          errorEn = 'The session has expired, sign in again';
          notifyListeners();
          return;
        }
        await _restoreFromCache();
        return;
      }
      sessionExpired = false;
      await _load(token.$1, email, token.$2);
    } catch (_) {
      // A stored session that cannot be restored is simply not signed in.
    } finally {
      checking = false;
      notifyListeners();
    }
  }

  Future<bool> signIn(String username, String password) async {
    final email = emailFor(username);
    if (email.isEmpty || password.isEmpty) {
      _fail(
          'اكتب اسم المستخدم والباسورد', 'Enter the username and the password');
      return false;
    }
    _start();
    try {
      final body = await _post('$_kSignInUrl?key=$kFirebaseKey', {
        'email': email,
        'password': password,
        'returnSecureToken': true,
      });
      final token = body['idToken'] as String?;
      final refresh = body['refreshToken'] as String?;
      if (token == null || refresh == null) {
        throw const SubError('الدخول فشل', 'Sign-in failed');
      }
      await _store.write(key: kSubTokenKey, value: refresh);
      await _store.write(key: kSubNameKey, value: email);
      await _store.write(key: kSubAccountKey, value: accountId);
      _boundFor = accountId;
      return await _load(token, email, refresh);
    } on SubError catch (e) {
      _fail(e.ar, e.en);
      return false;
    } catch (_) {
      _fail('مش قادر أوصل للسيرفر، جرّب تاني',
          'Could not reach the server, try again');
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    me = null;
    errorAr = null;
    errorEn = null;
    await clearSubscriptionSession(store: _store);
    notifyListeners();
  }

  /// Re-reads the subscription document. Used after a course action and by the
  /// retry button, so a revoked subscription closes the section on the spot.
  Future<bool> refresh() async {
    final current = me;
    if (current == null) return false;
    // Test only: the harness has no Firebase, so the check passes here rather
    // than turning every screenshot into the locked screen.
    if (assumeOnlineForTest) return active;
    _start();
    try {
      return await _load(current.idToken, current.email, null);
    } on SubError {
      // The server did not answer. A dropped connection is not a suspended
      // account: the last good state stands, and a student mid-lesson keeps
      // the lesson.
      return active;
    } catch (_) {
      return active;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> _load(String idToken, String email, String? refresh) async {
    // A session restored with no connection has no token to read with: nothing
    // here can be verified, and nothing may be written as if it had been.
    if (idToken.isEmpty) return me?.open ?? false;
    if (!await _boundToAccount()) return false;
    final username = email.split('@').first;
    final doc = await _get('$_kDocs/subscriptions/$email', idToken);
    final active = _boolField(doc, 'active');
    final name = _stringField(doc, 'name');
    final until = _stringField(doc, 'until');
    final open = _listField(doc, 'packages');
    final maxDevices = _intField(doc, 'maxDevices');
    final devices = _listField(doc, 'devices');
    deviceBlocked = false;
    deviceBlockedAr = '';
    deviceBlockedEn = '';
    me = Subscriber(
      username: username,
      email: email,
      name: name.isEmpty ? username : name,
      active: active,
      until: until.isEmpty ? null : until,
      idToken: idToken,
      packages: open,
    );
    // A date the app cannot read is not a reason to close an account: it is a
    // reason to say so in the log, and to let the flag decide as before.
    if (until.isNotEmpty && me?.expiry == null) {
      debugPrint('[subscriptions] until="$until" is not a date this app can '
          'read; the account stays open on its flag');
    }
    // The date counts as much as the flag: an account whose last day has
    // passed is closed even while `active` still says true.
    if (!(me?.open ?? false)) {
      errorAr = 'الحساب ده مش مشترك، كلّم خدمة العملاء';
      errorEn = 'This account is not an active subscription';
      // The shelf is not the subscription. A term that has run out still sees
      // every course, and opens none of them: `canOpen` is the gate, not the
      // read. Emptying the list here is what made the section say the server
      // had no courses at all.
      await _loadCourses(idToken);
      // The account's own token may be refused once the term is over. What a
      // visitor can read without a token is the same shelf.
      if (courses.isEmpty) await loadCatalog();
      coursesLoaded = true;
    } else {
      errorAr = null;
      errorEn = null;
      // The device gate: this installation counts as one device, and the
      // account opens on as many as maxDevices says (one when he never set it).
      final id = await deviceId();
      if (!devices.contains(id)) {
        final limit = maxDevices <= 0 ? 1 : maxDevices;
        if (devices.length < limit) {
          if (!await _writeDevices(idToken, email, <String>[...devices, id])) {
            deviceBlocked = true;
            deviceBlockedAr =
                'مش قادر أسجل الجهاز ده على حسابك. كلّم خدمة العملاء.';
            deviceBlockedEn =
                'This device could not be registered. Contact customer support.';
          }
        } else {
          deviceBlocked = true;
          deviceBlockedAr = 'حسابك شغال على $limit جهاز، ومش ممكن تسجل جهاز '
              'تاني. كلّم خدمة العملاء لو محتاج تنقله لجهاز جديد.';
          deviceBlockedEn = 'Your account is open on $limit devices. '
              'Contact customer support to move it to a new one.';
        }
      }
      // A blocked device opens nothing either, and the shelf is still the
      // shelf: the header above it says why nothing opens, and every card
      // stays shut.
      await _loadCourses(idToken);
      if (deviceBlocked && courses.isEmpty) await loadCatalog();
    }
    // The answer that just came back is the one the days with no connection
    // run on, and its time is what the grace is counted from.
    fromCache = false;
    sessionExpired = false;
    await _remember();
    notifyListeners();
    return me?.open ?? false;
  }

  /// Reads /courses. A subscriber sees every course document, sorted by the
  /// order field when he set one and by title otherwise.
  Future<void> _loadCourses(String idToken) async {
    coursesErrorAr = null;
    coursesErrorEn = null;
    try {
      courses = _coursesFrom(await _get('$_kDocs/courses', idToken));
      packages = _packagesFrom(await _get('$_kDocs/packages', idToken));
    } on SubError {
      courses = const <Course>[];
      coursesErrorAr = 'مش قادر أجيب الكورسات دلوقتي';
      coursesErrorEn = 'Could not load the courses right now';
    } catch (_) {
      courses = const <Course>[];
      coursesErrorAr = 'مش قادر أجلب الكورسات، اتأكد من النت';
      coursesErrorEn = 'Could not load the courses, check the connection';
    }
    coursesLoaded = true;
  }

  /// Turns a /courses response into courses, ordered by the order field when
  /// he set one and by title otherwise.
  static List<Course> _coursesFrom(Map<String, dynamic>? body) {
    final list = <Course>[];
    final docs = body?['documents'];
    if (docs is List) {
      for (final doc in docs) {
        if (doc is! Map) continue;
        final map = doc.cast<String, dynamic>();
        list.add(Course(
          id: (map['name'] as String? ?? '').split('/').last,
          title: _stringField(map, 'title'),
          description: _stringField(map, 'description'),
          cover: _stringField(map, 'cover'),
          lessons: _intField(map, 'lessons'),
          order: _intField(map, 'order'),
          package: _stringField(map, 'package'),
          presenter: _stringField(map, 'presenter'),
        ));
      }
    }
    list.sort((a, b) {
      if (a.order != b.order) return a.order.compareTo(b.order);
      return a.title.compareTo(b.title);
    });
    return list;
  }

  /// Turns a /packages response into packages, same ordering rule.
  static List<Package> _packagesFrom(Map<String, dynamic>? body) {
    final list = <Package>[];
    final docs = body?['documents'];
    if (docs is List) {
      for (final doc in docs) {
        if (doc is! Map) continue;
        final map = doc.cast<String, dynamic>();
        list.add(Package(
          id: (map['name'] as String? ?? '').split('/').last,
          title: _stringField(map, 'title'),
          description: _stringField(map, 'description'),
          cover: _stringField(map, 'cover'),
          order: _intField(map, 'order'),
        ));
      }
    }
    list.sort((a, b) {
      if (a.order != b.order) return a.order.compareTo(b.order);
      return a.title.compareTo(b.title);
    });
    return list;
  }

  /// «تحديث» on the section: the subscription and the shelf are read again
  /// with a fresh token, without signing out.
  ///
  /// The token is the part that matters. `refresh()` re-reads with the token it
  /// already has, which is exactly the one that has expired by the time he has
  /// been sitting on the page; here a new one is minted from the stored refresh
  /// token first, so a course added in the admin shows up on the tap. True when
  /// the server answered.
  Future<bool> reloadNow() async {
    _start();
    var ok = true;
    try {
      final email = await _store.read(key: kSubNameKey);
      final refreshToken = await _store.read(key: kSubTokenKey);
      if (email != null && refreshToken != null) {
        (String, String?)? token;
        try {
          token = await _refreshToken(refreshToken);
        } catch (_) {
          token = null;
        }
        if (token == null) {
          ok = false;
        } else {
          _boundFor = accountId;
          // Throws when the server refuses: a refused read is not a state the
          // page may keep pretending is current.
          await _load(token.$1, email, token.$2);
        }
      }
      await loadCatalog();
      if (catalogErrorAr != null) ok = false;
    } catch (_) {
      ok = false;
    } finally {
      busy = false;
      notifyListeners();
    }
    return ok;
  }

  /// Reads /packages and /courses with no token at all, for the catalog the
  /// section shows before sign-in.
  ///
  /// It is the same two documents the signed-in screens read, so whatever the
  /// rules expose to a visitor is exactly what appears here. When the rules
  /// still require a subscriber, the read comes back 403 and the catalog says
  /// so instead of pretending the shelf is empty.
  Future<void> loadCatalog() async {
    if (catalogBusy) return;
    catalogBusy = true;
    catalogErrorAr = null;
    catalogErrorEn = null;
    catalogClosed = false;
    notifyListeners();
    try {
      final (cs, cbody) = await _getPublic('$_kDocs/courses');
      if (cs == 401 || cs == 403) {
        _catalogRefused();
        return;
      }
      if (cs != 200) {
        throw const SubError(
            'مش قادر أجيب الكتالوج', 'Could not load the catalog');
      }
      final (ps, pbody) = await _getPublic('$_kDocs/packages');
      if (ps == 401 || ps == 403) {
        _catalogRefused();
        return;
      }
      if (ps != 200) {
        throw const SubError(
            'مش قادر أجيب الكتالوج', 'Could not load the catalog');
      }
      catalogCourses = _coursesFrom(cbody);
      catalogPackages = _packagesFrom(pbody);
      catalogLoaded = true;
    } on SubError catch (e) {
      catalogErrorAr = e.ar;
      catalogErrorEn = e.en;
    } catch (_) {
      catalogErrorAr = 'مش قادر أجيب الكتالوج، اتأكد من النت';
      catalogErrorEn = 'Could not load the catalog, check the connection';
    } finally {
      catalogBusy = false;
      notifyListeners();
    }
  }

  void _catalogRefused() {
    catalogLoaded = false;
    catalogClosed = true;
    catalogErrorAr = 'الكتالوج مش متاح للعرض دلوقتي';
    catalogErrorEn = 'The catalog is not open for browsing right now';
  }

  /// The courses inside one package, in the catalog's own copy.
  List<Course> catalogCoursesOf(String packageId) =>
      catalogCourses.where((c) => c.package == packageId).toList();

  /// Courses whose package field matches no package document. They are still
  /// his courses, so the catalog shows them at the end rather than dropping
  /// them off the shelf without a word.
  List<Course> get catalogLooseCourses {
    final ids = catalogPackages.map((p) => p.id).toSet();
    return catalogCourses.where((c) => !ids.contains(c.package)).toList();
  }

  /// Test only: the catalog without a network, for the screenshots.
  @visibleForTesting
  void seedCatalogForTest(List<Package> packageList, List<Course> list) {
    catalogPackages = packageList;
    catalogCourses = list;
    catalogLoaded = true;
    catalogBusy = false;
    catalogClosed = false;
    notifyListeners();
  }

  /// Whether the account is live right now: the flag is on and the term has
  /// not run out. The player and the section both read this; the watcher below
  /// is what keeps it current, and the date is re-read on every call.
  bool get active => me?.open ?? false;

  Timer? _watch;

  /// Test only. Never set in the app.
  bool assumeOnlineForTest = false;

  /// True when what the section is showing came from the last good check on
  /// this device rather than from the server just now. One quiet line on the
  /// card says so; nothing is hidden or locked because of it.
  bool fromCache = false;

  /// True when the session itself is over: the token endpoint answered and
  /// refused. That is not a missing connection, and it must not read like one.
  bool sessionExpired = false;

  /// Keeps the subscription document under watch while the app is open, so a
  /// revoked account closes in seconds instead of at the next sign-in.
  ///
  /// A document read every five seconds is the honest version of "live": it is
  /// one small read, it survives sleep and network changes without a socket to
  /// rebuild, and the worst case is five seconds of stale access, not an open
  /// connection that quietly died hours ago.
  /// How often the subscription is re-read while the app is in front of him.
  ///
  /// One document read, every five minutes, only while the app is on screen:
  /// a suspended account stops working in minutes instead of the next time
  /// something happens to ask. A failed check changes nothing - only a
  /// positive answer from the server closes an account.
  static const Duration watchInterval = Duration(minutes: 5);

  DateTime? _lastCheck;

  /// The check itself, at most once per [watchInterval], and never while the
  /// app is in the background: a phone in a pocket does not need to read
  /// Firestore every five minutes, and the answer would be stale anyway.
  Future<void> checkIfDue({bool force = false}) async {
    if (me == null) return;
    final life = WidgetsBinding.instance.lifecycleState;
    if (!force && life != null && life != AppLifecycleState.resumed) return;
    final now = DateTime.now();
    if (!force &&
        _lastCheck != null &&
        now.difference(_lastCheck!) < watchInterval) {
      return;
    }
    _lastCheck = now;
    await refresh();
  }

  void startWatch() {
    if (_watch != null) return;
    _watch = Timer.periodic(watchInterval, (_) => checkIfDue());
  }

  void stopWatch() {
    _watch?.cancel();
    _watch = null;
  }

  /// For the demo: flip the flag without a server, so the lock can be seen.
  void setActiveForTest(bool value) {
    final current = me;
    if (current == null) return;
    me = Subscriber(
      username: current.username,
      email: current.email,
      name: current.name,
      active: value,
      until: current.until,
      idToken: current.idToken,
      packages: current.packages,
    );
    if (!value) {
      errorAr = 'الحساب ده مش مشترك، كلّم خدمة العملاء';
      errorEn = 'This account is not an active subscription';
    }
    notifyListeners();
  }

  /// This installation's identifier: made once, kept in the secure storage,
  /// and the same for every launch until the app is uninstalled.
  Future<String> deviceId() async {
    final cached = _deviceCache;
    if (cached != null) return cached;
    String? stored;
    try {
      stored = await _store.read(key: kDeviceKey);
    } catch (_) {}
    if (stored != null && stored.length >= 16) {
      _deviceCache = stored;
      return stored;
    }
    final rnd = math.Random.secure();
    final bytes = Uint8List(16);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = rnd.nextInt(256);
    }
    final id = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    try {
      await _store.write(key: kDeviceKey, value: id);
    } catch (_) {}
    _deviceCache = id;
    return id;
  }

  String? _deviceCache;

  /// Adds this device to the account's list. One field, nothing else: the
  /// document's other values are not sent back, so nothing else can be
  /// overwritten by this write.
  Future<bool> _writeDevices(
      String idToken, String email, List<String> devices) async {
    final url = devicesPatchUrl(email);
    final body = jsonEncode(devicesPatchBody(devices));
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.patchUrl(Uri.parse(url));
      request.headers.contentType = ContentType.json;
      request.headers.set('Authorization', 'Bearer $idToken');
      request.write(body);
      final response = await request.close();
      await response.transform(utf8.decoder).join();
      return response.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  /// What a package needs to be opened: its 32-byte key and its `.mshpkg`
  /// envelope. Read once after sign-in and held in RAM only.
  ///
  /// Firestore rules decide who gets it: a student reads only the packages his
  /// subscription covers. Nothing here is cached, written, or derived from the
  /// password.
  Future<PackageMaterial> packageMaterial(String packageId) async {
    final current = me;
    if (current == null || !current.open) {
      throw const PackageForbidden(
        'الحساب ده مش مشترك، كلّم خدمة العملاء',
        'This account is not an active subscription',
      );
    }
    // A session restored with no connection has no token to ask with, and an
    // empty one would only earn a 403 the rules never gave.
    if (current.idToken.isEmpty) return _rememberedMaterial(packageId);
    (int, Map<String, dynamic>?)? read;
    try {
      read = await _getWithStatus(
        '$_kDocs/packageKeys/$packageId',
        current.idToken,
      );
    } catch (_) {
      // No connection: the key this account was already given stands, for as
      // long as the last good check is inside the grace.
      return _rememberedMaterial(packageId);
    }
    final status = read.$1;
    final doc = read.$2;
    // The rules are the gate: a refusal is a revoked subscription, not an
    // error the student should try to fix by checking the connection.
    if (status == 403 || status == 404 || doc == null) {
      throw const PackageForbidden(
        'الاشتراك مش مغطّي الباكدج ده',
        'Your subscription does not cover this package',
      );
    }
    if (status != 200) {
      // Not a refusal, so not a revoked subscription either: a server that
      // cannot answer leaves the remembered key in place.
      return _rememberedMaterial(packageId);
    }
    final raw =
        _stringField(doc, 'key').replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    Uint8List? key;
    if (raw.length == 64) {
      key = Uint8List(32);
      for (var i = 0; i < 32; i++) {
        key[i] = int.parse(raw.substring(i * 2, i * 2 + 2), radix: 16);
      }
    } else {
      final b64 = _stringField(doc, 'key_base64');
      if (b64.isNotEmpty) {
        try {
          key = Uint8List.fromList(base64Decode(b64));
        } catch (_) {}
      }
    }
    Map<String, dynamic>? envelope;
    final pkg = _stringField(doc, 'pkg');
    if (pkg.isNotEmpty) {
      try {
        envelope = jsonDecode(pkg) as Map<String, dynamic>;
      } catch (_) {}
    }
    // A document that carries the sealed package but no key: unwrap it from
    // full.mshpkg instead. Not the normal flow; it is the fallback.
    if (key == null && envelope != null) {
      final full = await _fullKeys();
      final inner = full?[packageId];
      if (inner != null) key = inner;
    }
    if (key == null || key.length != 32) {
      throw const PackageForbidden(
        'الباكدج مش مفتوح على حسابك',
        'This package is not open on your account',
      );
    }
    // Kept for the days with no connection: the key and the sealed envelope,
    // in secure storage, written only after the rules allowed this account to
    // have them.
    await _rememberMaterial(packageId, key, envelope);
    return PackageMaterial(packageId: packageId, key: key, envelope: envelope);
  }

  /// The state the server last gave, as one string in secure storage.
  Future<Map<String, dynamic>?> _rememberedState() async {
    try {
      final raw = await _store.read(key: kSubStateKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map ? decoded.cast<String, dynamic>() : null;
    } catch (_) {
      return null;
    }
  }

  /// Writes what the server just said, so a start with no connection has
  /// something true to stand on. Never throws: storage that refuses is not a
  /// reason to break a screen that already has its answer.
  Future<void> _remember() async {
    final current = me;
    if (current == null) return;
    final state = <String, dynamic>{
      'at': subscriptionClock().toUtc().toIso8601String(),
      'username': current.username,
      'email': current.email,
      'name': current.name,
      // A device the server refused is not an open account, whatever the flag
      // says: what is stored is what the app may open on.
      'active': current.active && !deviceBlocked,
      'until': current.until,
      'packages': current.packages,
      'courses': <Map<String, dynamic>>[
        for (final c in courses)
          <String, dynamic>{
            'id': c.id,
            'title': c.title,
            'description': c.description,
            'cover': c.cover,
            'lessons': c.lessons,
            'order': c.order,
            'package': c.package,
            'presenter': c.presenter,
          },
      ],
      'allPackages': <Map<String, dynamic>>[
        for (final p in packages)
          <String, dynamic>{
            'id': p.id,
            'title': p.title,
            'description': p.description,
            'cover': p.cover,
            'order': p.order,
          },
      ],
    };
    try {
      await _store.write(key: kSubStateKey, value: jsonEncode(state));
    } catch (_) {}
  }

  /// Puts back the last state the server gave, for a start with no connection.
  /// Only inside the grace, and only for an account that was open when it was
  /// written: a closed or expired account never comes back this way.
  Future<bool> _restoreFromCache() async {
    final state = await _rememberedState();
    if (state == null) return false;
    final at = DateTime.tryParse(_flat(state, 'at'));
    if (at == null) return false;
    if (subscriptionClock().toUtc().difference(at) >= kOfflineGrace)
      return false;
    if (state['active'] != true) return false;
    final until = _flat(state, 'until');
    final restored = Subscriber(
      username: _flat(state, 'username'),
      email: _flat(state, 'email'),
      name: _flat(state, 'name'),
      active: true,
      until: until.isEmpty ? null : until,
      idToken: '',
      packages: _flatList(state, 'packages'),
    );
    if (restored.expiredAt(subscriptionClock())) return false;
    me = restored;
    courses = _coursesFromCache(state['courses']);
    packages = _packagesFromCache(state['allPackages']);
    coursesLoaded = true;
    errorAr = null;
    errorEn = null;
    fromCache = true;
    notifyListeners();
    return true;
  }

  /// The key and envelope this account was already allowed to have, when the
  /// rules cannot be asked. Every refusal here is a sentence on the screen:
  /// a closed account, an ended term, a grace that ran out, or a package this
  /// device never opened.
  Future<PackageMaterial> _rememberedMaterial(String packageId) async {
    final state = await _rememberedState();
    if (state == null) throw kNeedsConnection;
    final at = DateTime.tryParse(_flat(state, 'at'));
    if (at == null) throw kNeedsConnection;
    if (state['active'] != true) {
      throw const PackageForbidden(
        'الحساب ده مش مشترك، كلّم خدمة العملاء',
        'This account is not an active subscription',
      );
    }
    final until = _flat(state, 'until');
    if (until.isNotEmpty) {
      final known = Subscriber(
        username: '',
        email: '',
        name: '',
        active: true,
        until: until,
        idToken: '',
      );
      if (known.expiredAt(subscriptionClock())) {
        throw const PackageForbidden(
          'الاشتراك انتهى، كلّم خدمة العملاء',
          'The subscription has ended',
        );
      }
    }
    if (subscriptionClock().toUtc().difference(at) >= kOfflineGrace) {
      throw kNeedsConnection;
    }
    Map<String, dynamic>? entry;
    try {
      final raw = await _store.read(key: kPkgCacheKey);
      if (raw != null && raw.isNotEmpty) {
        final all = jsonDecode(raw);
        if (all is Map && all[packageId] is Map) {
          entry = (all[packageId] as Map).cast<String, dynamic>();
        }
      }
    } catch (_) {}
    if (entry == null) throw kNeedsConnection;
    Uint8List? key;
    try {
      final decoded = base64Decode(_flat(entry, 'key'));
      if (decoded.length == 32) key = Uint8List.fromList(decoded);
    } catch (_) {}
    if (key == null) throw kNeedsConnection;
    Map<String, dynamic>? envelope;
    final pkg = entry['pkg'];
    if (pkg is Map) envelope = pkg.cast<String, dynamic>();
    return PackageMaterial(packageId: packageId, key: key, envelope: envelope);
  }

  /// Keeps one package key and its sealed envelope, next to the ones already
  /// there. Secure storage: the key is the lesson.
  Future<void> _rememberMaterial(
    String packageId,
    Uint8List key,
    Map<String, dynamic>? envelope,
  ) async {
    try {
      final raw = await _store.read(key: kPkgCacheKey);
      final all = <String, dynamic>{};
      if (raw != null && raw.isNotEmpty) {
        final old = jsonDecode(raw);
        if (old is Map) all.addAll(old.cast<String, dynamic>());
      }
      all[packageId] = <String, dynamic>{
        'key': base64Encode(key),
        'pkg': envelope,
        'at': subscriptionClock().toUtc().toIso8601String(),
      };
      await _store.write(key: kPkgCacheKey, value: jsonEncode(all));
    } catch (_) {}
  }

  /// One value out of a stored map: these are the app's own flat maps, not a
  /// Firestore document, so the typed readers above do not apply.
  static String _flat(Map<String, dynamic>? map, String key) {
    final value = map == null ? null : map[key];
    return value is String ? value : '';
  }

  static List<String> _flatList(Map<String, dynamic>? map, String key) {
    final value = map == null ? null : map[key];
    if (value is! List) return const <String>[];
    return [
      for (final e in value)
        if (e is String) e
    ];
  }

  static List<Course> _coursesFromCache(Object? raw) {
    final list = <Course>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        final map = item.cast<String, dynamic>();
        list.add(Course(
          id: _flat(map, 'id'),
          title: _flat(map, 'title'),
          description: _flat(map, 'description'),
          cover: _flat(map, 'cover'),
          lessons: map['lessons'] is num ? (map['lessons'] as num).toInt() : 0,
          order: map['order'] is num ? (map['order'] as num).toInt() : 0,
          package: _flat(map, 'package'),
          presenter: _flat(map, 'presenter'),
        ));
      }
    }
    list.sort((a, b) {
      if (a.order != b.order) return a.order.compareTo(b.order);
      return a.title.compareTo(b.title);
    });
    return list;
  }

  static List<Package> _packagesFromCache(Object? raw) {
    final list = <Package>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        final map = item.cast<String, dynamic>();
        list.add(Package(
          id: _flat(map, 'id'),
          title: _flat(map, 'title'),
          description: _flat(map, 'description'),
          cover: _flat(map, 'cover'),
          order: map['order'] is num ? (map['order'] as num).toInt() : 0,
        ));
      }
    }
    list.sort((a, b) {
      if (a.order != b.order) return a.order.compareTo(b.order);
      return a.title.compareTo(b.title);
    });
    return list;
  }

  /// Reads the subscription, the courses and the packages with a token the
  /// test already has. Test only: the app signs in.
  @visibleForTesting
  Future<bool> loadForTest(String idToken, String email) =>
      _load(idToken, email, null);

  /// The package keys inside full.mshpkg, when the full document is the one
  /// that carries them.
  Future<Map<String, Uint8List>?> _fullKeys() async {
    final current = me;
    if (current == null || !current.open) return null;
    try {
      final (status, doc) =
          await _getWithStatus('$_kDocs/packageKeys/full', current.idToken);
      if (status != 200 || doc == null) return null;
      final pkg = _stringField(doc, 'pkg');
      if (pkg.isEmpty) return null;
      final envelope = jsonDecode(pkg) as Map<String, dynamic>;
      final raw =
          _stringField(doc, 'key').replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
      if (raw.length != 64) return null;
      final key = Uint8List(32);
      for (var i = 0; i < 32; i++) {
        key[i] = int.parse(raw.substring(i * 2, i * 2 + 2), radix: 16);
      }
      return MshvFull.open(envelope, key).keys;
    } catch (_) {
      return null;
    }
  }

  /// The packages this account may see: exactly the ids written in its
  /// `packages`, and nothing more. There is no package that opens the rest.
  List<Package> get myPackages {
    final open = me?.packages ?? const <String>[];
    return packages.where((p) => open.contains(p.id)).toList();
  }

  /// The courses inside one package.
  List<Course> coursesOf(String packageId) {
    final open = me?.packages ?? const <String>[];
    if (!open.contains(packageId)) return const <Course>[];
    return courses.where((c) => c.package == packageId).toList();
  }

  /// Reloads the courses by hand.
  Future<void> reloadCourses() async {
    final current = me;
    if (current == null) return;
    busy = true;
    notifyListeners();
    try {
      await _loadCourses(current.idToken);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Re-reads everything that decides what the student sees, right now.
  ///
  /// The retry button used to re-read the course lists alone, so a change to
  /// the account itself, such as a package opened for him, a renewal, or a
  /// subscription that was stopped, never appeared until he signed out and
  /// back in: the empty screen he was looking at is decided by the
  /// subscription document, and nothing was re-reading it.
  ///
  /// It now mints a fresh id token from the stored refresh token first, so a
  /// session that has been open for an hour is not answered with an expired
  /// token, and then reads the subscription, the courses and the packages in
  /// one pass.
  Future<void> reloadAll() async {
    final current = me;
    if (current == null) return;
    if (assumeOnlineForTest) return;
    _start();
    try {
      var token = current.idToken;
      try {
        final refresh = await _store.read(key: kSubTokenKey);
        if (refresh != null && refresh.isNotEmpty) {
          final next = await _refreshToken(refresh);
          if (next != null) token = next.$1;
        }
      } catch (_) {
        // No stored refresh token: the current one is the best we have.
      }
      await _load(token, current.email, null);
    } on SubError catch (e) {
      errorAr = e.ar;
      errorEn = e.en;
    } catch (_) {
      errorAr = 'مش قادر أقرا بيانات الاشتراك';
      errorEn = 'Could not read the subscription';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void _start() {
    busy = true;
    errorAr = null;
    errorEn = null;
    notifyListeners();
  }

  void _fail(String ar, String en) {
    errorAr = ar;
    errorEn = en;
  }

  Future<Map<String, dynamic>> _post(
      String url, Map<String, dynamic> body) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.postUrl(Uri.parse(url));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
      // connectionTimeout only covers the connect. A server that accepts the
      // socket and then never answers left the sign-in screen on its spinner
      // for ever, so the answer itself has a deadline too.
      final response = await request.close().timeout(_kReplyTimeout);
      final text =
          await response.transform(utf8.decoder).join().timeout(_kReplyTimeout);
      final json = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
      if (response.statusCode != 200) {
        throw _errorFor(json);
      }
      return (json as Map).cast<String, dynamic>();
    } finally {
      client.close(force: true);
    }
  }

  /// The document and the status that came with it, for the calls that must
  /// tell a refusal apart from a network failure.
  Future<(int, Map<String, dynamic>?)> _getWithStatus(
      String url, String idToken) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse('$url?key=$kFirebaseKey'));
      request.headers.set('Authorization', 'Bearer $idToken');
      final response = await request.close().timeout(_kReplyTimeout);
      final text =
          await response.transform(utf8.decoder).join().timeout(_kReplyTimeout);
      final doc = text.isEmpty
          ? null
          : (jsonDecode(text) as Map).cast<String, dynamic>();
      return (response.statusCode, doc);
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>?> _get(String url, String idToken) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse('$url?key=$kFirebaseKey'));
      request.headers.set('Authorization', 'Bearer $idToken');
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      // 404 is a document that is not there; 403 is the rule refusing the
      // read because the subscription is missing or not active. Both mean the
      // same thing to the student: no active subscription, not a broken app.
      if (response.statusCode == 404 || response.statusCode == 403) return null;
      if (response.statusCode != 200) {
        throw const SubError(
            'مش قادر أقرا بيانات الاشتراك', 'Could not read the subscription');
      }
      return text.isEmpty
          ? null
          : (jsonDecode(text) as Map).cast<String, dynamic>();
    } finally {
      client.close(force: true);
    }
  }

  /// A document read with no Authorization header at all: what a visitor who
  /// has not signed in can see. The status comes back with it, because a
  /// refusal here is a rules decision, not a broken connection.
  Future<(int, Map<String, dynamic>?)> _getPublic(String url) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse('$url?key=$kFirebaseKey'));
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      final doc = text.isEmpty
          ? null
          : (jsonDecode(text) as Map).cast<String, dynamic>();
      return (response.statusCode, doc);
    } finally {
      client.close(force: true);
    }
  }

  Future<(String, String?)?> _refreshToken(String refresh) async {
    _refreshRejected = false;
    try {
      final body = await _post('$_kRefreshUrl?key=$kFirebaseKey', {
        'grant_type': 'refresh_token',
        'refresh_token': refresh,
      });
      final token = body['id_token'] as String?;
      final next = body['refresh_token'] as String?;
      if (token == null) return null;
      if (next != null && next.isNotEmpty) {
        await _store.write(key: kSubTokenKey, value: next);
      }
      return (token, next);
    } on SubError {
      // The token endpoint answered and refused: the session itself is over,
      // which is a different thing from a phone with no signal.
      _refreshRejected = true;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Set by the token exchange when the endpoint refused the stored token.
  bool _refreshRejected = false;

  SubError _errorFor(Object? json) {
    var code = '';
    if (json is Map) {
      final error = json['error'];
      if (error is Map) {
        code = (error['message'] as String? ?? '').toUpperCase();
      }
    }
    if (code.contains('INVALID_LOGIN_CREDENTIALS') ||
        code.contains('INVALID_PASSWORD') ||
        code.contains('EMAIL_NOT_FOUND')) {
      return const SubError(
          'اسم المستخدم أو الباسورد غلط', 'Wrong username or password');
    }
    if (code.contains('USER_DISABLED')) {
      return const SubError('الحساب ده موقوف', 'This account is disabled');
    }
    if (code.contains('TOO_MANY_ATTEMPTS')) {
      return const SubError(
          'محاولات كتير، استنى شوية وجرّب', 'Too many attempts, wait a moment');
    }
    return const SubError('الدخول فشل، جرّب تاني', 'Sign-in failed, try again');
  }

  static bool _boolField(Map<String, dynamic>? doc, String field) {
    final value = _field(doc, field);
    return value != null && value['booleanValue'] == true;
  }

  static String _stringField(Map<String, dynamic>? doc, String field) {
    final value = _field(doc, field);
    return (value?['stringValue'] as String?) ?? '';
  }

  static int _intField(Map<String, dynamic>? doc, String field) {
    final value = _field(doc, field);
    if (value == null) return 0;
    final raw = value['integerValue'] ?? value['doubleValue'];
    if (raw is String) return int.tryParse(raw) ?? 0;
    if (raw is num) return raw.toInt();
    return 0;
  }

  static List<String> _listField(Map<String, dynamic>? doc, String field) {
    final value = _field(doc, field);
    if (value == null) return const <String>[];
    final raw = value['arrayValue'];
    if (raw is! Map) return const <String>[];
    final values = raw['values'];
    if (values is! List) return const <String>[];
    return [
      for (final v in values)
        if (v is Map && v['stringValue'] is String) v['stringValue'] as String,
    ];
  }

  static Map<String, dynamic>? _field(Map<String, dynamic>? doc, String field) {
    if (doc == null) return null;
    final fields = doc['fields'];
    if (fields is! Map) return null;
    final value = fields[field];
    return value is Map ? value.cast<String, dynamic>() : null;
  }
}

/// The picture a card wears while its own cover is empty.
///
/// Every course and every package in the project has an empty `cover` field
/// right now (checked against Firestore: nine documents, nine empty strings),
/// so every card fell back to a bare navy band. The app already carries a photo
/// for each package he sells, so a card shows the right one instead of nothing.
/// His own cover - the «رابط الغلاف» in the admin page - takes over the moment
/// it is filled in.
/// The band a card shows when a course has no picture at all: the app's own
/// navy and its own mark. Nothing of the package's, and no invented photo -
/// a course with no cover is the default, not a guess at what it looks like.
/// The line between a ticket card's picture and its facts: a dotted line with
/// a semicircular bite out of the card at each end.
class _TicketPerforation extends CustomPainter {
  const _TicketPerforation({
    required this.line,
    required this.bite,
    required this.dot,
  });

  final Color line;
  final Color bite;
  final Color dot;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    const notch = 7.0;
    // The two bites: circles centred on the card's own top and bottom edges,
    // filled with the page behind it.
    final cut = Paint()..color = bite;
    canvas.drawCircle(Offset(x, 0), notch, cut);
    canvas.drawCircle(Offset(x, size.height), notch, cut);
    // The dotted line between them.
    final stroke = Paint()
      ..color = dot
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (var y = notch + 5; y < size.height - notch - 5; y += 7) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 3.5), stroke);
    }
  }

  @override
  bool shouldRepaint(_TicketPerforation old) =>
      old.line != line || old.bite != bite || old.dot != dot;
}

class _NoCover extends StatelessWidget {
  const _NoCover();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF0B3A66), Color(0xFF07203A)],
        ),
      ),
      alignment: Alignment.center,
      child: Opacity(
        opacity: 0.55,
        child: Image.asset(
          'assets/logo_dark.png',
          width: 34,
          height: 34,
          // The test bundle has no pictures; the band is still the band.
          errorBuilder: (_, __, ___) => const Icon(
            Icons.inventory_2_outlined,
            size: 28,
            color: Colors.white70,
          ),
        ),
      ),
    );
  }
}

/// One package opened: the courses inside it.
class PackagePage extends StatelessWidget {
  const PackagePage({
    super.key,
    required this.ar,
    required this.packageId,
    required this.title,
    required this.courses,
    required this.subs,
  });

  final bool ar;
  final String packageId;
  final String title;
  final List<Course> courses;
  final Subscriptions subs;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppColors(dark);
    return Scaffold(
      backgroundColor: c.page,
      appBar: AppBar(
        backgroundColor: c.page,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        // The way back sits on the end the language reads towards - far left
        // in Arabic, far right in English - not left to the bar's automatic
        // leading, which follows the text direction and put it on the right
        // in Arabic. The empty leading keeps the title where it was.
        leading: const SizedBox.shrink(),
        actions: [PageBack(color: c.text)],
        title: Text(
          title.isEmpty ? (ar ? 'باكدج' : 'Package') : title,
          style: TextStyle(
              fontSize: 17, fontWeight: FontWeight.w800, color: c.text),
        ),
        iconTheme: IconThemeData(color: c.text),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            // A package page in a wide window stays a column, the same way the
            // section does: a full-width card on a 1280 window is a cover
            // picture the height of the screen.
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                if (courses.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Text(
                      ar
                          ? 'الكورسات جوه الباكدج ده هتظهر هنا.'
                          : 'The courses inside this package will appear here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 12.5, height: 1.6, color: c.secondary),
                    ),
                  )
                else
                  for (final course in courses)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _CourseTile(
                        ar: ar,
                        course: course,
                        subs: subs,
                        packageId: packageId,
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A course row inside a package.
class _CourseTile extends StatelessWidget {
  const _CourseTile({
    required this.ar,
    required this.course,
    required this.subs,
    required this.packageId,
  });

  final bool ar;
  final Course course;
  final Subscriptions subs;
  final String packageId;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppColors(dark);
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.separator),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            // 16:9 of a full-width card is taller than a phone screen and
            // swallows a desktop window whole; the column above keeps it a
            // picture band instead.
            aspectRatio: 16 / 9,
            child: course.cover.isEmpty
                ? _fallback()
                : (course.cover.startsWith('assets/')
                    ? Image.asset(course.cover,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _fallback())
                    : Image.network(course.cover,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _fallback())),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.title.isEmpty
                      ? (ar ? 'كورس بدون اسم' : 'Untitled course')
                      : course.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w800, color: c.text),
                ),
                if (course.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    course.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11.5, height: 1.55, color: c.secondary),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      ar
                          ? '${course.lessons} درس'
                          : '${course.lessons} lessons',
                      style: TextStyle(fontSize: 11, color: c.secondary),
                    ),
                    const Spacer(),
                    SizedBox(
                      height: 34,
                      child: FilledButton(
                        onPressed: () => _pick(context),
                        style: FilledButton.styleFrom(
                          backgroundColor: c.accent,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text(
                          ar ? 'شغّل' : 'Play',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The lesson file lives wherever the student put it (his Downloads, a USB
  /// stick, Drive's folder). One picker, then the player opens exactly that
  /// file: nothing is copied and nothing is decrypted to disk.
  Future<void> _pick(BuildContext context) async {
    List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles(
        dialogTitle: ar ? 'اختار ملف الدرس' : 'Choose the lesson file',
        // Only the type this screen can open: a dialog that lists every file
        // on the machine is a dialog that invites the wrong one.
        type: FileType.custom,
        allowedExtensions: const ['mshv'],
      );
    } catch (_) {
      picked = const <PlatformFile>[];
    }
    final path = picked.isEmpty ? null : picked.first.path;
    if (path == null || !context.mounted) return;
    if (!path.toLowerCase().endsWith('.mshv')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ar
              ? 'الملف ده مش فيديو كورس (.mshv)'
              : 'That is not a course video (.mshv)'),
        ),
      );
      return;
    }
    if (!context.mounted) return;
    // Where this lesson stopped last time, read before the player opens: the
    // player itself never waits on the disk to show a frame.
    final resume = await _resumeFor(course.id.isEmpty ? packageId : course.id, path);
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerPage(
          subs: subs,
          title: course.title,
          ar: ar,
          // The lesson is the package and the file he picked: opening that
          // same file again carries on from where he stopped.
          lessonKey: lessonKeyFor(course.id.isEmpty ? packageId : course.id, path),
          resumeAt: resume,
          open: () => openLesson(
            subs: subs,
            packageId: packageId,
            file: File(path),
          ),
        ),
      ),
    );
  }

  /// No cover: the app's own navy with the course's name on it. The
  /// package's photo is the package's, never every course inside it.
  Widget _fallback() => _bandFallback();

  Widget _bandFallback() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF0B3A66), Color(0xFF07203A)],
        ),
      ),
      padding: const EdgeInsets.all(16),
      alignment: AlignmentDirectional.bottomStart,
      child: Text(
        course.title.isEmpty ? (ar ? 'كورس' : 'Course') : course.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
            fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
      ),
    );
  }
}

/// The catalog: the packages and the courses inside them, shown to someone
/// who has not signed in yet.
///
/// It reads the same two documents the signed-in screens read, with no token,
/// and it shows nothing a visitor could open: no lesson files, no keys, no
/// student data. A course row is a picture, a name, a description and a
/// lesson count. The one button is the way to the sign-in screen.
/// The section itself: sign in, then the subscriber's courses.
/// The palette his design file carries, used as it stands: the page it draws
/// is light, so these are the page's own colours rather than the app theme's.
/// The page's colours, taken from the app's own tokens (AppColors) in both
/// themes: his light design keeps its layout, but every surface, word, border
/// and accent is the app's own - so the page, the dialog and the rest of the
/// app are one palette in light and one in dark. Nothing is moved, resized or
/// reordered.
class _P {
  const _P({
    required this.bg,
    required this.band,
    required this.card,
    required this.text,
    required this.muted,
    required this.soft,
    required this.blue,
    required this.deep,
    required this.hero,
    required this.open,
    required this.openText,
    required this.field,
  });

  final Color bg;
  final Color band;
  final Color card;
  final Color text;
  final Color muted;
  final Color soft;
  final Color blue;
  final Color deep;

  /// The hero's three hard-banded blues, brightest first.
  final List<Color> hero;

  /// An open course's chip, and the words on it.
  final Color open;
  final Color openText;

  /// The grey plate inside the login card's fields.
  final Color field;

  // Light: AppColors(false) - page #F2F2F7, card #FFFFFF, text #1C1C1E,
  // secondary #8A8A8E, separator #E5E5EA, blue #007AFF.
  static const light = _P(
    bg: Color(0xFFF2F2F7),
    band: Color(0xFFF2F2F7),
    card: Color(0xFFFFFFFF),
    text: Color(0xFF1C1C1E),
    muted: Color(0xFF8A8A8E),
    soft: Color(0xFFE5E5EA),
    blue: Color(0xFF007AFF),
    deep: Color(0xFF0B2D5B),
    hero: [Color(0xFF0A2A57), Color(0xFF14498A), Color(0xFF1B6FC4)],
    open: Color(0xFFE3F7E8),
    openText: Color(0xFF12823A),
    field: Color(0xFFF2F2F7),
  );

  // Dark: AppColors(true) - page #000000, card #1C1C1E, text #F2F2F7,
  // secondary #98989D, separator #38383A, blue #0A84FF.
  static const dark = _P(
    bg: Color(0xFF000000),
    band: Color(0xFF000000),
    card: Color(0xFF1C1C1E),
    text: Color(0xFFF2F2F7),
    muted: Color(0xFF98989D),
    soft: Color(0xFF38383A),
    blue: Color(0xFF0A84FF),
    deep: Color(0xFF0B2D5B),
    hero: [Color(0xFF0A2A57), Color(0xFF14498A), Color(0xFF1B6FC4)],
    open: Color(0xFF123A24),
    openText: Color(0xFF6EE7A0),
    field: Color(0xFF000000),
  );

  static _P of(bool dark) => dark ? _P.dark : _P.light;
}

class SubscriptionsPage extends StatefulWidget {
  const SubscriptionsPage({
    super.key,
    this.ar = true,
    this.subscriptions,
    this.accountId = '',
  });

  final bool ar;

  /// The app account that is signed in, so a course session opened under a
  /// different one is never shown. Empty when nobody is signed in.
  final String accountId;

  /// Supplied by the screenshot harness; the app leaves it null.
  final Subscriptions? subscriptions;

  @override
  State<SubscriptionsPage> createState() => _SubscriptionsPageState();
}

class _SubscriptionsPageState extends State<SubscriptionsPage> {
  late final Subscriptions _subs = widget.subscriptions ?? Subscriptions();

  final TextEditingController _user = TextEditingController();
  final TextEditingController _pass = TextEditingController();
  bool _obscure = true;

  /// The filter row: what he typed, and which package chip is on.
  final TextEditingController _search = TextEditingController();
  String _q = '';
  String _pkg = '';

  /// Only the courses this account may open. Nothing to filter when nobody is
  /// signed in, so the chip is not drawn at all.
  bool _mine = false;

  bool get ar => widget.ar;

  /// The page's colours for the theme the app is in: his light design, or its
  /// dark counterpart.
  _P get pal => _P.of(Theme.of(context).brightness == Brightness.dark);

  @override
  void initState() {
    super.initState();
    // Which app account this section belongs to, before anything is read: a
    // course session opened under another account is dropped, not restored.
    _subs.accountId = widget.accountId;
    _subs.addListener(_changed);
    _subs.restore();
    // The catalog is read straight away, before anyone signs in: a visitor
    // must see the packages and the courses, not an empty shelf.
    unawaited(_subs.loadCatalog());
    // Which lessons have been watched, so a card can draw its progress on the
    // first frame instead of filling in later.
    unawaited(LessonPosition.loadWatched().then((_) {
      if (mounted) setState(() {});
    }));
  }

  @override
  void dispose() {
    _subs.removeListener(_changed);
    _subs.dispose();
    _user.dispose();
    _pass.dispose();
    _search.dispose();
    super.dispose();
  }

  /// True while «تحديث» is working, so the bar shows the wait where the button
  /// was instead of going quiet for a second and a half.
  bool _refreshing = false;

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    var ok = false;
    try {
      ok = await _subs.reloadNow();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
    if (!mounted || ok) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ar
          ? 'مش قادر أجيب آخر حاجة، اتأكد من النت وجرّب تاني'
          : 'Could not get the latest, check the connection and try again'),
    ));
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    await _subs.signIn(_user.text, _pass.text);
    if (!mounted) return;
    if (_subs.me?.open == true) _pass.clear();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppColors(dark);
    final s = S(ar);
    return Scaffold(
      backgroundColor: pal.bg,
      appBar: AppBar(
        backgroundColor: pal.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        // His header is 34px tall inside an 11px page margin; 45 here puts
        // the bar's chips at the same height and the hero 10px under them.
        toolbarHeight: 45,
        titleSpacing: 16,
        title: LayoutBuilder(builder: (context, bar) {
          // The design is a wide page; a phone is not. The words give way
          // before the bar does.
          final tight = bar.maxWidth < 470;
          final tiny = bar.maxWidth < 360;
          return Row(
            children: [
              _barChip(
                onTap: () => Navigator.of(context).maybePop(),
                child: Icon(Icons.arrow_forward_rounded,
                    size: 18,
                    color: pal.text,
                    // Right, in RTL: the way back, and a directional icon would
                    // be mirrored to point the other way.
                    textDirection: TextDirection.ltr),
              ),
              const SizedBox(width: 10),
              // The title takes what is left, so the chips stay at the far end
              // however narrow the window gets.
              Expanded(
                child: Text(
                  ar ? 'الاشتراكات' : 'Subscriptions',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: pal.text),
                ),
              ),
              // «تحديث»: the page read again in place. He was signing out and
              // back in to see a course that had just been added to his
              // account, which is not a thing a page should ask of him.
              _barChip(
                onTap: _refreshing ? null : _refresh,
                child: _refreshing
                    ? SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.2, color: pal.blue),
                      )
                    : Icon(Icons.refresh_rounded, size: 19, color: pal.text),
              ),
              // His order in the bar, read from the far end: the profile, then
              // the state, then the way out on its own at the very end.
              _barChip(
                onTap: () {
                  try {
                    Navigator.of(context).maybePop();
                  } catch (_) {}
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.person_outline_rounded,
                        size: 18, color: pal.text),
                    if (!tight) ...[
                      const SizedBox(width: 6),
                      Text(ar ? 'ملف' : 'Profile',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: pal.text)),
                    ],
                  ],
                ),
              ),
              _statusPill(compact: tiny),
              if (_subs.me != null)
                _barChip(
                  onTap: () {
                    _subs.signOut();
                    // Back to the catalog: the visitor's view is the read with
                    // no token, and it is made again on the way out.
                    unawaited(_subs.loadCatalog());
                  },
                  child: Icon(Icons.logout_rounded, size: 18, color: pal.text),
                ),
            ],
          );
        }),
      ),
      body: Stack(
        children: [
          // The page runs on a light diagonal, the way his file paints it.
          Positioned.fill(
            child: CustomPaint(
              painter: _CssGradient(135, [
                pal.bg,
                pal.bg,
                pal.band,
                pal.band,
                pal.bg,
                pal.bg,
              ], [
                0,
                0.62,
                0.62,
                0.70,
                0.70,
                1,
              ]),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 30),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1182),
                  // _inside answers for every state, signed out included: the
                  // catalog is on the page whatever the account is.
                  child: _subs.checking ? _checking(c) : _inside(c, s),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// One of the bar's chips: the pale plate the design puts every bar action
  /// on, so the row reads as one thing.
  Widget _barChip({required Widget child, VoidCallback? onTap}) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 8),
      child: Material(
        color: pal.soft,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            height: 33,
            constraints: const BoxConstraints(minWidth: 38),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            child: child,
          ),
        ),
      ),
    );
  }

  /// The account's state, the way the design shows it: a dot and the state, on
  /// the same pale plate as the rest of the bar.
  Widget _statusPill({bool compact = false}) {
    final open = _subs.me?.open == true;
    // His chip: a dot and a word, green on green once the account is active.
    final label =
        open ? (ar ? 'نشط' : 'Active') : (ar ? 'مش مشترك' : 'No subscription');
    final fg = open ? pal.openText : pal.text;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 8),
      child: Container(
        height: 33,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: open ? pal.open : pal.soft,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            if (!compact) ...[
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _card(AppColors c, List<Widget> children) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: _cardBody(c, children),
    );
  }

  Widget _cardBody(AppColors c, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: pal.soft),
      ),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }

  /// While the stored session is being checked: the mark, a quiet spinner and
  /// one line. Nothing that looks like a form, so there is nothing to flash.
  Widget _checking(AppColors c) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 64),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            dark ? 'assets/logo_dark.png' : 'assets/logo.png',
            width: 74,
            height: 74,
            filterQuality: FilterQuality.medium,
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: pal.blue),
          ),
          const SizedBox(height: 14),
          Text(
            ar ? 'بنتأكد من حسابك…' : 'Checking your account…',
            style: TextStyle(fontSize: 12.5, color: pal.muted),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- signed out
  //
  // The sign-in screen as he chose it: the mark, the name of the section, one
  // line about what it holds, then the dark card with the two fields. No blue
  // panel behind it.

  Widget _field(
    AppColors c, {
    required TextEditingController controller,
    required bool enabled,
    required String label,
    required IconData icon,
    bool next = false,
    bool obscure = false,
    VoidCallback? onToggle,
  }) {
    return TextField(
      controller: controller,
      enabled: enabled,
      obscureText: obscure,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: next ? TextInputAction.next : TextInputAction.done,
      style: TextStyle(fontSize: 13.5, color: pal.text),
      decoration: InputDecoration(
        hintText: label,
        hintStyle: TextStyle(fontSize: 13, color: pal.muted),
        prefixIcon: Icon(icon, size: 18, color: pal.muted),
        suffixIcon: onToggle == null
            ? null
            : IconButton(
                icon: Icon(
                  obscure
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                  size: 19,
                  color: pal.muted,
                ),
                onPressed: onToggle,
              ),
        filled: true,
        fillColor: pal.field,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: pal.soft),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: pal.soft),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: pal.blue),
        ),
      ),
      onSubmitted: (_) => next ? null : _submit(),
    );
  }

  // ---------------------------------------------------------------- signed in

  /// The catalog, always. Signing in, being subscribed, or neither changes the
  /// header and whether the cards open - never whether the shelf is there.
  Widget _inside(AppColors c, S s) {
    final me = _subs.me;
    final subscribed = me != null && me.open;
    // A device the subscription does not recognise opens nothing: that card
    // used to be its own screen, and it still is, above the same catalog.
    final blocked = me != null && _subs.deviceBlocked;
    // A term that has run out opens nothing: the header says the subscription
    // is over, the bar counts nothing, and the cards said «مفتوح» beside both.
    final openIds = <String>{
      if (me != null && !blocked && me.open) ...me.packages
    };
    bool canOpen(Course course) => openIds.contains(course.package);

    // Signed out, the page shows the catalog it read with no token: the same
    // two documents, the same order, the same cards. That is what the page
    // promises a visitor - "look through the catalog before you subscribe" -
    // and what it showed was nothing at all, because the read was never made.
    // The same copy stands in when a signed-in account's own read came back
    // empty: the shelf he sees does not depend on his subscription.
    final catalog = me == null;
    final shelf = catalog || _subs.courses.isEmpty;
    final packages = shelf ? _subs.catalogPackages : _subs.packages;
    final allCourses = shelf ? _subs.catalogCourses : _subs.courses;
    String packageTitle(String id) {
      for (final p in packages) {
        if (p.id == id) return p.title;
      }
      return id;
    }

    final q = _q.trim().toLowerCase();
    final shown = allCourses.where((course) {
      if (_mine && (_subs.me?.open ?? false) && !canOpen(course)) return false;
      if (_pkg.isNotEmpty && course.package != _pkg) return false;
      if (q.isEmpty) return true;
      return course.title.toLowerCase().contains(q) ||
          packageTitle(course.package).toLowerCase().contains(q);
    }).toList();

    final mine = allCourses.where(canOpen).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (blocked)
          _blockedHeader(c)
        else ...[
          // His page opens on the form when nobody is signed in, and the hero
          // underneath it carries the one action that fixes that.
          if (me == null) ...[
            _signInCard(c, s),
            const SizedBox(height: 12),
          ],
          // The bar counts his own shelf. Signed out it counts the catalog,
          // because there is nothing of his to count; an account whose term
          // has run out counts nothing - the header beside it already says the
          // subscription is over, and three packages under that sentence was
          // the page arguing with itself.
          _accountCard(
            c,
            me,
            me == null
                ? packages.length
                : (subscribed ? _subs.myPackages.length : 0),
            me == null ? allCourses.length : (subscribed ? mine.length : 0),
            me == null
                ? allCourses.fold<int>(0, (sum, x) => sum + x.lessons)
                : (subscribed
                    ? mine.fold<int>(0, (sum, x) => sum + x.lessons)
                    : 0),
            onSubscribe: subscribed ? null : () => _subscribeSheet(),
          ),
        ],
        // Nothing open on this account: say which of the two it is, over the
        // shelf that is still there, with the one way to fix it.
        if (me != null && !subscribed && !blocked) ...[
          const SizedBox(height: 10),
          _closedNotice(c, ended: me.expiry != null),
        ],
        const SizedBox(height: 13),
        _catalogHeading(c, packages, allCourses),
        const SizedBox(height: 10),
        _filterRow(c, s, packages, allCourses, mine.length),
        const SizedBox(height: 17),
        if (allCourses.isEmpty && shelf && _subs.catalogBusy)
          _card(c, [
            SizedBox(
              width: 26,
              height: 26,
              child:
                  CircularProgressIndicator(strokeWidth: 2.4, color: pal.blue),
            ),
            const SizedBox(height: 10),
            Text(
              ar ? 'بنجيب الكتالوج…' : 'Loading the catalog…',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w700, color: pal.text),
            ),
          ])
        else if (allCourses.isEmpty && shelf && _subs.catalogClosed)
          _card(c, [
            Icon(Icons.lock_outline_rounded, size: 34, color: pal.muted),
            const SizedBox(height: 10),
            Text(
              (ar ? _subs.catalogErrorAr : _subs.catalogErrorEn) ??
                  (ar
                      ? 'الكتالوج مش متاح للعرض دلوقتي'
                      : 'The catalog is not open'),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w700, color: pal.text),
            ),
          ])
        else if (allCourses.isEmpty && shelf && _subs.catalogErrorAr != null)
          _card(c, [
            Icon(Icons.wifi_off_rounded, size: 34, color: pal.muted),
            const SizedBox(height: 10),
            Text(
              (ar ? _subs.catalogErrorAr : _subs.catalogErrorEn) ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w700, color: pal.text),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => _subs.loadCatalog(),
              child: Text(ar ? 'جرّب تاني' : 'Try again'),
            ),
          ])
        else if (allCourses.isEmpty)
          _card(c, [
            Icon(Icons.inventory_2_outlined, size: 36, color: pal.muted),
            const SizedBox(height: 10),
            Text(
              ar
                  ? 'مفيش كورسات على السيرفر لسه'
                  : 'No courses on the server yet',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w700, color: pal.text),
            ),
          ])
        else if (shown.isEmpty)
          _card(c, [
            Icon(Icons.search_off_rounded, size: 34, color: pal.muted),
            const SizedBox(height: 10),
            Text(
              ar ? 'مفيش حاجة بالاسم ده' : 'Nothing matches that',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w700, color: pal.text),
            ),
          ])
        else
          _catalogGrid(c, shown, canOpen),
        const SizedBox(height: 8),
      ],
    );
  }

  /// The sign-in plate the way his file draws it: one white card across the
  /// page - the mark and the name at the reading end, the two fields in the
  /// middle under one line of help, and the one blue button at the far end.
  Widget _signInCard(AppColors c, S s) {
    final busy = _subs.busy;
    // The app carries the mark twice: logo.png is the dark artwork on its own
    // white page, logo_dark.png the light artwork on nothing. Each one goes on
    // the plate it was drawn for, and the plate follows the app's theme.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final mark = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: dark ? pal.bg : pal.card,
            borderRadius: BorderRadius.circular(11),
            border: dark ? null : Border.all(color: pal.soft),
          ),
          alignment: Alignment.center,
          child: Image.asset(
            dark ? 'assets/logo_dark.png' : 'assets/logo.png',
            width: 34,
            height: 34,
            filterQuality: FilterQuality.medium,
            // The app always has the picture; the test bundle does not, and a
            // plate of nothing is not what the screen looks like.
            errorBuilder: (_, __, ___) => const Text(
              'MS',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  color: Colors.white),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(ar ? 'الاشتراكات' : 'Subscriptions',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: pal.text)),
              const SizedBox(height: 4),
              Text(
                ar
                    ? 'كورسات وفيديوهاتك في مكان واحد'
                    : 'Your courses and videos in one place',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: pal.muted),
              ),
              const SizedBox(height: 3),
              Text('M . S H A B A N',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 9,
                      letterSpacing: 2,
                      fontWeight: FontWeight.w600,
                      color: pal.muted)),
            ],
          ),
        ),
      ],
    );
    final user = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field(
          c,
          controller: _user,
          enabled: !busy,
          label: ar ? 'اسم المستخدم' : 'Username',
          icon: Icons.person_outline_rounded,
          next: true,
        ),
        const SizedBox(height: 6),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            ar
                ? 'الحساب والكلمة بيجوا من خدمة العملاء.'
                : 'The account and password come from customer support.',
            style: TextStyle(fontSize: 12, color: pal.muted),
          ),
        ),
        if (_subs.errorAr != null) ...[
          const SizedBox(height: 6),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              (ar ? _subs.errorAr : _subs.errorEn) ?? '',
              style: const TextStyle(fontSize: 11.5, color: kRed),
            ),
          ),
        ],
      ],
    );
    final pass = _field(
      c,
      controller: _pass,
      enabled: !busy,
      label: ar ? 'الباسورد' : 'Password',
      icon: Icons.lock_outline_rounded,
      obscure: _obscure,
      onToggle: () => setState(() => _obscure = !_obscure),
    );
    final button = Container(
      width: 85,
      height: 44,
      decoration: BoxDecoration(
        color: pal.blue,
        borderRadius: BorderRadius.circular(12),
        // His ring: the button sits in a soft blue halo, not a shadow.
        boxShadow: [
          BoxShadow(
              color: pal.blue.withValues(alpha: 0.4),
              blurRadius: 0,
              spreadRadius: 5),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: busy ? null : _submit,
          child: Center(
            child: busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : Text(ar ? 'دخول' : 'Sign in',
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: pal.soft),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth < 760) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                mark,
                const SizedBox(height: 14),
                user,
                const SizedBox(height: 8),
                pass,
                const SizedBox(height: 14),
                Align(
                    alignment: AlignmentDirectional.centerStart, child: button),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              mark,
              const SizedBox(width: 18),
              Expanded(child: user),
              const SizedBox(width: 8),
              Expanded(child: pass),
              const SizedBox(width: 8),
              Padding(padding: const EdgeInsets.only(top: 2), child: button),
            ],
          );
        },
      ),
    );
  }

  Widget _catalogHeading(
      AppColors c, List<Package> packageList, List<Course> courseList) {
    final packages = packageList.length;
    final courses = courseList.length;
    final blue = pal.blue;
    final label = ar
        ? '$courses كورسات في $packages باقات'
        : '$courses courses in $packages packages';
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ar ? 'الكتالوج' : 'Catalog',
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w800, color: pal.text),
              ),
              const SizedBox(height: 2),
              Text(
                _subs.me == null
                    ? (ar
                        ? 'اتفرج على الكتالوج وشوف الكورسات قبل ما تشترك.'
                        : 'Look through the catalog before you subscribe.')
                    : (ar
                        ? 'اختار كورس من اللي تحت وابدأ المشاهدة.'
                        : 'Pick a course below and start watching.'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: pal.muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(
              fontSize: 11.5, fontWeight: FontWeight.w700, color: blue),
        ),
      ],
    );
  }

  /// The device is not one the subscription knows: say so, and offer the one
  /// way to fix it, without hiding the shelf.
  Widget _blockedHeader(AppColors c) {
    return _cardBody(c, [
      Icon(Icons.devices_other_rounded, size: 36, color: pal.muted),
      const SizedBox(height: 10),
      Text(
        ar ? 'الجهاز ده مش مسجّل' : 'This device is not registered',
        textAlign: TextAlign.center,
        style: TextStyle(
            fontSize: 15, fontWeight: FontWeight.w800, color: pal.text),
      ),
      const SizedBox(height: 6),
      Text(
        ar ? _subs.deviceBlockedAr : _subs.deviceBlockedEn,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12.5, height: 1.7, color: pal.muted),
      ),
      const SizedBox(height: 14),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 10,
        children: [
          FilledButton.icon(
            onPressed: () => Support.open(context, ar: ar),
            icon: const Icon(Icons.support_agent_rounded, size: 16),
            label: Text(ar ? 'كلّم خدمة العملاء' : 'Talk to customer support',
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
          OutlinedButton(
            onPressed: () => _subs.signOut(),
            child: Text(ar ? 'خروج' : 'Sign out'),
          ),
        ],
      ),
    ]);
  }

  /// The line over the shelf for an account with nothing open: the term ran
  /// out, or it never started. It is what stands where the empty page was - the
  /// catalog is below it, whole and shut, and the way to open it is the same
  /// phone number the sheet carries.
  Widget _closedNotice(AppColors c, {required bool ended}) {
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.separator),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_outline_rounded, size: 18, color: c.secondary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              ended
                  ? (ar
                      ? 'اشتراكك خلص، فالكورسات كلها مقفولة. الكتالوج تحت كامل، جدد وافتح اللي انت عايزه.'
                      : 'Your subscription has ended, so every course is shut. The catalog below is complete: renew and open what you need.')
                  : (ar
                      ? 'لسه ما اشتركتش، فالكورسات كلها مقفولة. الكتالوج تحت كامل، اشترك وافتح اللي انت عايزه.'
                      : 'You are not subscribed yet, so every course is shut. The catalog below is complete: subscribe and open what you need.'),
              style: TextStyle(fontSize: 12.5, height: 1.5, color: c.secondary),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: _subscribeSheet,
            child: Text(ar ? 'اشترك' : 'Subscribe'),
          ),
        ],
      ),
    );
  }

  /// The chips and the search field.
  ///
  /// On a wide page the field sits at the end of the row and never moves. On a
  /// phone there is no room for both on one line: the field was a fixed 365 and
  /// the row came out 17 pixels wider than the screen, which is the sideways
  /// scroll he hit. There the field takes its own line above the chips.
  Widget _filterRow(AppColors c, S s, List<Package> packages,
      List<Course> courses, int mineCount) {
    // Newest first: the admin gives a new package max(order) + 1 by default, so
    // the highest order is the one added last. (That number is an editable
    // field, so a hand-set order wins over recency - there is no createdAt.)
    final ordered = [...packages]..sort((a, b) => b.order.compareTo(a.order));
    final tabs = <Widget>[
      _chip(
        ar ? 'الكل' : 'All',
        _pkg.isEmpty && !_mine,
        () => setState(() {
          _pkg = '';
          _mine = false;
        }),
        count: courses.length,
        icon: Icons.grid_view_rounded,
      ),
      // Beside «الكل», the courses he is subscribed to. It narrows the same
      // shelf, so it stacks with a package and with the search field. Nothing
      // of his is open without a session or once the term has run out, so the
      // chip is not drawn then - a count there would argue with the bar above.
      if (_subs.me?.open == true)
        _chip(
          ar ? 'كورساتي' : 'My courses',
          _mine,
          () => setState(() => _mine = !_mine),
          count: mineCount,
          icon: Icons.check_circle_rounded,
        ),
      for (final p in ordered)
        _chip(
          p.title.isEmpty ? p.id : p.title,
          _pkg == p.id,
          () => setState(() => _pkg = _pkg == p.id ? '' : p.id),
          count: courses.where((x) => x.package == p.id).length,
        ),
    ];
    final strip = SizedBox(
      height: 39,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        shrinkWrap: true,
        itemCount: tabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) => Center(child: tabs[i]),
      ),
    );
    final field = SizedBox(
      height: 39,
      child: TextField(
        controller: _search,
        onChanged: (v) => setState(() => _q = v),
        textInputAction: TextInputAction.search,
        style: TextStyle(fontSize: 13.5, color: pal.text),
        decoration: InputDecoration(
          isDense: true,
          hintText: ar
              ? 'ابحث عن باقة أو كورس...'
              : 'Search a package or a course...',
          hintStyle: TextStyle(fontSize: 13.5, color: pal.muted),
          prefixIcon: Icon(Icons.search_rounded, size: 18, color: pal.muted),
          suffixIcon: _q.isEmpty
              ? null
              : GestureDetector(
                  onTap: () {
                    _search.clear();
                    setState(() => _q = '');
                  },
                  child: Icon(Icons.close_rounded, size: 16, color: pal.muted),
                ),
          filled: true,
          fillColor: pal.card,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < 560) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            field,
            const SizedBox(height: 8),
            strip,
          ],
        );
      }
      return Row(
        children: [
          Flexible(child: strip),
          const SizedBox(width: 10),
          SizedBox(width: 365, child: field),
        ],
      );
    });
  }

  Widget _chip(String label, bool on, VoidCallback tap,
      {int? count, IconData? icon}) {
    return Material(
      color: on ? pal.blue : pal.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: tap,
        child: Container(
          height: 39,
          padding: const EdgeInsets.symmetric(horizontal: 17),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: on
                ? null
                : const [
                    BoxShadow(
                        color: Color(0x140A3A8A),
                        blurRadius: 8,
                        offset: Offset(0, 2)),
                  ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: on ? Colors.white : pal.text),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: on ? Colors.white : pal.text),
              ),
              if (count != null) ...[
                const SizedBox(width: 6),
                Text(
                  '$count',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: on ? Colors.white : pal.muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The shelf itself: the same cards whatever state the account is in; the
  /// lock is what changes.
  Widget _catalogGrid(
      AppColors c, List<Course> courses, bool Function(Course) canOpen) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        // The design lays them three across; a narrower window takes two, a
        // phone one.
        final columns = w >= 1000 ? 3 : (w >= 560 ? 2 : 1);
        const gap = 17.0;
        final cardW = (w - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final course in courses)
              SizedBox(
                width: cardW,
                child: HoverLift(
                  onTap: () => canOpen(course)
                      ? _startCourse(course)
                      : _subscribeSheet(),
                  builder: (hovered) => _catalogCard(c, course, canOpen(course),
                      hovered: hovered),
                ),
              ),
          ],
        );
      },
    );
  }

  /// One course card, the ticket he picked (design 10): the picture down one
  /// side, a perforation with a notch at each end, and the course's own facts
  /// on the other side. The colours are the app's, not the mock's.
  Widget _catalogCard(AppColors c, Course course, bool open,
      {bool hovered = false}) {
    final lessons = course.lessons;
    final pkg = course.package.isEmpty ? '' : _packageName(course.package);
    final title = course.title.isEmpty
        ? (ar ? 'كورس بدون اسم' : 'Untitled course')
        : course.title;
    // What he has actually finished, out of what the course holds.
    final watched = LessonPosition.watchedCount(course.id).clamp(0, lessons);

    Widget picture({required BoxFit fit}) {
      if (course.cover.isEmpty) return const _NoCover();
      Widget fallback(BuildContext _, Object __, StackTrace? ___) =>
          const _NoCover();
      return course.cover.startsWith('assets/')
          ? Image.asset(course.cover, fit: fit, errorBuilder: fallback)
          : Image.network(course.cover, fit: fit, errorBuilder: fallback);
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      height: 144,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: pal.soft),
        boxShadow: [
          BoxShadow(
            color: (Theme.of(context).brightness == Brightness.dark
                    ? Colors.black
                    : const Color(0xFF0A3A8A))
                .withValues(alpha: hovered ? 0.16 : 0.08),
            blurRadius: hovered ? 22 : 12,
            offset: Offset(0, hovered ? 8 : 3),
          ),
        ],
      ),
      // Stretch: without it the picture side takes its own height from the
      // picture's shape and leaves white above and below it inside the block.
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The facts. In an Arabic page this column sits on the right and the
          // picture on the left, the way his mock draws it.
          Expanded(
            flex: 60,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          // Two lines, like the tool cards: a course name that
                          // does not fit is read in full instead of being cut
                          // after one line on a phone.
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: pal.text),
                        ),
                      ),
                      const SizedBox(width: 6),
                      // A lock either way, on a clean pill: pale fill, a
                      // hairline of the same colour, and the word at full
                      // weight so it reads at a glance on the card.
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: open ? pal.open : pal.soft,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: open
                                ? pal.openText.withValues(alpha: 0.28)
                                : pal.muted.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                                open
                                    ? Icons.lock_open_rounded
                                    : Icons.lock_rounded,
                                size: 13,
                                color: open
                                    ? pal.openText
                                    : pal.muted.withValues(alpha: 0.95)),
                            const SizedBox(width: 5),
                            Text(
                              open
                                  ? (ar ? 'مفتوح' : 'Open')
                                  : (ar ? 'مقفول' : 'Locked'),
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.1,
                                  color: open
                                      ? pal.openText
                                      : pal.muted.withValues(alpha: 0.95)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (pkg.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: pal.blue,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            pkg,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                TextStyle(fontSize: 11.5, color: pal.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                  // The teacher's name, once the admin has typed one. With
                  // nothing in the document the line is not there at all.
                  if (course.presenter.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.person_outline_rounded,
                            size: 12, color: pal.muted),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            course.presenter,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11.5, color: pal.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const Spacer(),
                  // The lessons, the way the mock shows them: one small plate
                  // with the count, then the progress under it.
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: pal.soft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.format_list_bulleted_rounded,
                                size: 12, color: pal.muted),
                            const SizedBox(width: 4),
                            Text(
                              lessons == 0
                                  ? (ar ? 'لا توجد دروس' : 'No lessons')
                                  : '$lessons ${ar ? 'دروس' : 'lessons'}',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: pal.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            height: 5,
                            color: pal.soft,
                            alignment: AlignmentDirectional.centerStart,
                            child: FractionallySizedBox(
                              widthFactor:
                                  lessons == 0 ? 0 : watched / lessons,
                              child: Container(color: pal.blue),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$watched / $lessons',
                        textDirection: TextDirection.ltr,
                        style: TextStyle(fontSize: 10.5, color: pal.muted),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          // The perforation: a dotted line with a bite out of the card at each
          // end, so the two halves read as one ticket.
          SizedBox(
            width: 16,
            height: double.infinity,
            child: CustomPaint(
              painter: _TicketPerforation(
                line: pal.soft,
                bite: pal.bg,
                dot: pal.muted.withValues(alpha: 0.55),
              ),
            ),
          ),
          // The picture fills its half of the ticket, as he asked: a link in
          // the document takes the whole space, with no blurred strip beside
          // it. A course with no link keeps the logo band.
          Expanded(
            flex: 34,
            child: course.cover.isEmpty
                ? const _NoCover()
                : ClipRect(child: picture(fit: BoxFit.cover)),
          ),
        ],
      ),
    );
  }

  /// The name of a package, for the chip a course card wears.
  String _packageName(String id) {
    for (final p in _subs.packages) {
      if (p.id == id) return p.title.isEmpty ? id : p.title;
    }
    return id;
  }

  /// The hero, the way his file draws it: the greeting at the reading end, the
  /// three numbers on glass, and the one action at the far end.
  Widget _accountCard(
      AppColors c, Subscriber? me, int packages, int courses, int lessons,
      {VoidCallback? onSubscribe}) {
    final days = _daysLeft(me);
    final greet = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: const BoxDecoration(
              color: Color(0xFF1670F0), shape: BoxShape.circle),
          child:
              const Icon(Icons.person_rounded, size: 28, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                me == null
                    ? (ar ? 'أهلاً بيك' : 'Welcome')
                    : (ar ? 'أهلاً يا ${me.name}' : 'Welcome, ${me.name}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.white),
              ),
              const SizedBox(height: 2),
              Text(
                (me == null || !me.open)
                    ? (me != null && me.expiry != null
                        ? (ar ? 'اشتراكك خلص' : 'Your subscription has ended')
                        : (ar
                            ? 'مش مشترك في أي باقة'
                            : 'Not subscribed to any package'))
                    : _untilText(me),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: Colors.white),
              ),
            ],
          ),
        ),
      ],
    );
    final action = onSubscribe == null
        ? null
        : Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onSubscribe,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 14, color: pal.deep),
                    const SizedBox(width: 6),
                    Text(
                      ar ? 'اشترك دلوقتي' : 'Subscribe now',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: pal.deep),
                    ),
                  ],
                ),
              ),
            ),
          );
    return LayoutBuilder(
      builder: (context, box) {
        final tight = box.maxWidth < 820;
        // The number is the tile's value, so the word under it has to agree
        // with it: «أيام متبقية ١» is not Arabic.
        final stats = <Widget>[
          _tile(
              Icons.layers_rounded,
              _count(packages,
                  arOne: 'باقة',
                  arTwo: 'باقتين',
                  arFew: 'باقات',
                  arMany: 'باقة',
                  enOne: 'Package',
                  enMany: 'Packages'),
              '$packages',
              compact: tight),
          _tile(
              Icons.menu_book_rounded,
              _count(courses,
                  arOne: 'كورس',
                  arTwo: 'كورسين',
                  arFew: 'كورسات',
                  arMany: 'كورس',
                  enOne: 'Course',
                  enMany: 'Courses'),
              '$courses',
              compact: tight),
          _tile(
              Icons.play_arrow_rounded,
              _count(lessons,
                  arOne: 'درس',
                  arTwo: 'درسين',
                  arFew: 'دروس',
                  arMany: 'درس',
                  enOne: 'Lesson',
                  enMany: 'Lessons'),
              '$lessons',
              compact: tight),
          // A subscription has days left; a device without one has none. No
          // readable date is not "0 days" - it is a dash, because 0 reads as
          // "it ends today".
          if (me?.open == true)
            _tile(
                Icons.event_available_rounded,
                days == null
                    ? (ar ? 'أيام متبقية' : 'Days left')
                    : _count(days,
                        arOne: 'يوم متبقي',
                        arTwo: 'يومين متبقيين',
                        arFew: 'أيام متبقية',
                        arMany: 'يوم متبقي',
                        enOne: 'Day left',
                        enMany: 'Days left'),
                days == null ? '—' : '$days',
                compact: tight),
        ];
        final glass = <Widget>[
          for (final t in stats) ...[t, const SizedBox(width: 10)],
          if (action != null) action,
        ];
        return Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: pal.hero[2],
            borderRadius: BorderRadius.circular(16),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                // His 130deg: bright, a hard step to the middle blue at 30%,
                // a hard step to the deep one at 52%, then a smooth run out.
                child: CustomPaint(
                  painter: _CssGradient(130, [
                    pal.hero[0],
                    pal.hero[0],
                    pal.hero[1],
                    pal.hero[1],
                    pal.hero[2],
                  ], [
                    0,
                    0.30,
                    0.30,
                    0.52,
                    1,
                  ]),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
                child: tight
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          greet,
                          const SizedBox(height: 12),
                          // Every number on the phone at once: the tiles share
                          // the width instead of running past it, which is what
                          // made the last one need a sideways scroll.
                          Row(
                            children: [
                              for (var i = 0; i < stats.length; i++) ...[
                                if (i > 0) const SizedBox(width: 6),
                                Expanded(child: stats[i]),
                              ],
                            ],
                          ),
                          if (action != null) ...[
                            const SizedBox(height: 10),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: action,
                            ),
                          ],
                        ],
                      )
                    : Row(
                        children: [
                          greet,
                          const Spacer(),
                          ...glass,
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// One number on glass: the icon at the reading end, the number over its
  /// name at the other.
  Widget _tile(IconData icon, String label, String value,
      {bool compact = false}) {
    return Container(
      width: compact ? null : 112,
      height: compact ? 56 : 63,
      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 14),
      decoration: BoxDecoration(
        color: const Color(0x1CFFFFFF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x2EFFFFFF)),
      ),
      child: Row(
        children: [
          Icon(icon, size: compact ? 15 : 22, color: Colors.white),
          if (compact) const SizedBox(width: 4),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: compact ? 15 : 19,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                      color: Colors.white),
                ),
                Text(
                  label,
                  // On a phone the four tiles share the width, so the words
                  // get two lines rather than an ellipsis: «أيام متبقية» is
                  // one phrase and reads wrong cut in half.
                  maxLines: compact ? 2 : 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: compact ? 9 : 12,
                      height: 1.15,
                      color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Days left, counted from the same place the account itself is counted:
  /// [Subscriber.expiry], which already treats a plain date as its last day.
  /// Counting from the raw string was a second reader with its own rules, and
  /// it said «0» on the last day the account was still open.
  ///
  /// Null when there is no date this app can read: the tile shows a dash
  /// rather than 0, because 0 means "it ends today".
  int? _daysLeft(Subscriber? me) {
    final e = me?.expiry;
    if (e == null) return null;
    final now = DateTime.now();
    // Whole days on the calendar, not 24-hour stretches: a subscription that
    // runs to tomorrow is one day left all evening, not zero.
    final days = DateTime(e.year, e.month, e.day)
        .difference(DateTime(now.year, now.month, now.day))
        .inDays;
    return days < 0 ? 0 : days;
  }

  /// The last day of the term, as he typed it - and nothing at all when the
  /// app cannot read it. «حسابك شغال لحد not-a-date» is worse than saying the
  /// subscription is on: a broken field is his to fix in the admin, not a word
  /// the page repeats to the student.
  String _untilText(Subscriber me) {
    final raw = me.until?.trim() ?? '';
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
    if (m == null || me.expiry == null) {
      return ar ? 'اشتراك شغال' : 'Subscription active';
    }
    // The date is wrapped in an isolate (LRI…PDI) so an Arabic line does not
    // reverse it: in an RTL paragraph "2026-12-26" came out as "26-12-2026",
    // which reads as the wrong day. The isolate keeps the number left to
    // right and the sentence right to left, and the line stays one line.
    final date = '\u2066${m.group(0)}\u2069';
    return ar ? 'حسابك شغال لحد $date' : 'Active until $date';
  }

  /// The word that goes with a count: one, two, a few, many.
  String _count(int n,
      {required String arOne,
      required String arTwo,
      required String arFew,
      required String arMany,
      required String enOne,
      required String enMany}) {
    if (!ar) return n == 1 ? enOne : enMany;
    if (n == 1) return arOne;
    if (n == 2) return arTwo;
    if (n >= 3 && n <= 10) return arFew;
    return arMany;
  }

  /// One sheet, WhatsApp first, and nothing else: no form, no payment, no
  /// email, no Telegram - his words on 26 Dec.
  void _subscribeSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final c = AppColors(Theme.of(context).brightness == Brightness.dark);
        return SafeArea(
          child: Container(
            margin: const EdgeInsets.all(10),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: c.separator),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The bubble the mock draws above the card: why the sheet is
                // here at all.
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF101828),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      // Signed in with nothing open, the sheet is not an
                      // invitation to sign up: his term is over and the fix
                      // is the same phone number.
                      _subs.me != null
                          ? (ar
                              ? 'اشتراكك وقف، جدد من خدمة العملاء'
                              : 'Your subscription is closed - renew with customer service')
                          : (ar
                              ? 'ليوصل كورس وهو مش مسجل'
                              : 'To open a course without signing up'),
                      style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white),
                    ),
                  ),
                ),
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: c.separator,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  ar ? 'تواصل مع خدمة العملاء' : 'Talk to customer service',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800, color: c.text),
                ),
                const SizedBox(height: 4),
                Text(
                  ar
                      ? 'ابعتلنا واتساب أو كلمنا وبنعملك حسابك'
                      : 'Message us on WhatsApp or call, and we make your account',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: c.secondary),
                ),
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: c.page,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.separator),
                  ),
                  child: Text(
                    '01094517814',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: c.text),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => launchUrl(
                            Uri.parse('https://wa.me/201094517814'),
                            mode: LaunchMode.externalApplication),
                        icon: const Icon(Icons.chat_bubble_rounded, size: 17),
                        label: Text(ar ? 'واتساب' : 'WhatsApp'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF25D366),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => launchUrl(
                            Uri.parse('tel:+201094517814'),
                            mode: LaunchMode.externalApplication),
                        icon: const Icon(Icons.call_rounded, size: 17),
                        label: Text(ar ? 'اتصل' : 'Call'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// «ابدأ»: the lesson file picker, for this course's package, straight away.
  ///
  /// There is no per-course lesson list to show - Firestore holds a lesson
  /// count on the course and the sealed materials at package level - so this
  /// is the flow he described: tap, the machine's file dialog opens, he picks
  /// the video, and it plays.
  Future<void> _startCourse(Course course) async {
    List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles(
        dialogTitle: ar ? 'اختار ملف الدرس' : 'Choose the lesson file',
        type: FileType.custom,
        allowedExtensions: const ['mshv'],
      );
    } catch (_) {
      picked = const <PlatformFile>[];
    }
    final path = picked.isEmpty ? null : picked.first.path;
    if (path == null || !mounted) return;
    if (!path.toLowerCase().endsWith('.mshv')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ar
              ? 'الملف ده مش فيديو كورس (.mshv)'
              : 'That is not a course video (.mshv)'),
        ),
      );
      return;
    }
    final packageId = course.package.isEmpty ? '' : course.package;
    final resume = await _resumeFor(course.id.isEmpty ? packageId : course.id, path);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerPage(
          subs: _subs,
          title: course.title,
          ar: ar,
          lessonKey: lessonKeyFor(course.id.isEmpty ? packageId : course.id, path),
          resumeAt: resume,
          open: () => openLesson(
            subs: _subs,
            packageId: packageId,
            file: File(path),
          ),
        ),
      ),
    );
  }
}

/// The picture's inner edge runs on a slant, the way the design draws it.

/// A card that lifts a little under the mouse and settles back when it leaves.
/// Paints a CSS `linear-gradient(<deg>, …)` the way a browser does: the line
/// runs through the middle of the box, long enough for its ends to clear the
/// corners, so the same degrees and stops come out the same.
class _CssGradient extends CustomPainter {
  const _CssGradient(this.deg, this.colors, this.stops);

  final double deg;
  final List<Color> colors;
  final List<double> stops;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = deg * math.pi / 180;
    // CSS measures from "up" and turns clockwise; the canvas' y runs down.
    final dir = Offset(math.sin(t), -math.cos(t));
    final len = (size.width * dir.dx).abs() + (size.height * dir.dy).abs();
    final mid = Offset(size.width / 2, size.height / 2);
    final from = mid - dir * (len / 2);
    final to = mid + dir * (len / 2);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = ui.Gradient.linear(from, to, colors, stops),
    );
  }

  @override
  bool shouldRepaint(_CssGradient old) =>
      old.deg != deg ||
      !listEquals(old.colors, colors) ||
      !listEquals(old.stops, stops);
}

/// The second a lesson should open on: where it was left last time, or zero
/// when it was never opened or was watched to the end. A disk that will not
/// answer is not a reason to refuse the lesson.
Future<int> _resumeFor(String courseOrPackage, String path) async {
  try {
    return await LessonPosition.resumeFor(lessonKeyFor(courseOrPackage, path));
  } catch (_) {
    return 0;
  }
}
