import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'demo_lesson.dart';
import 'mshv.dart';
import 'player.dart';

import 'auth_service.dart' show kFirebaseKey;
import 'strings.dart';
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
const String _kRefreshUrl = 'https://securetoken.googleapis.com/v1/token';
const String _kDocs =
    'https://firestore.googleapis.com/v1/projects/mshaban-app/databases/(default)/documents';

const String _kTokenKey = 'ms_sub_refresh';
const String _kNameKey = 'ms_sub_username';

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

  Subscriber copyWith({String? idToken, String? name, bool? active, String? until}) {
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

class Subscriptions extends ChangeNotifier {
  Subscriptions({FlutterSecureStorage? store})
      : _store = store ?? const FlutterSecureStorage();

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
    me = subscriber;
    courses = list;
    packages = packageList;
    coursesLoaded = true;
    notifyListeners();
  }

  final FlutterSecureStorage _store;

  Subscriber? me;
  List<Package> packages = const <Package>[];
  List<Course> courses = const <Course>[];
  bool coursesLoaded = false;
  String? coursesErrorAr;
  String? coursesErrorEn;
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
      final refresh = await _store.read(key: _kTokenKey);
      if (refresh == null || refresh.isEmpty) return;
      final token = await _refreshToken(refresh);
      final email = await _store.read(key: _kNameKey);
      if (token == null || email == null) return;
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
      _fail('اكتب اسم المستخدم والباسورد', 'Enter the username and the password');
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
      await _store.write(key: _kTokenKey, value: refresh);
      await _store.write(key: _kNameKey, value: email);
      return await _load(token, email, refresh);
    } on SubError catch (e) {
      _fail(e.ar, e.en);
      return false;
    } catch (_) {
      _fail('مش قادر أوصل للسيرفر، جرّب تاني', 'Could not reach the server, try again');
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
    try {
      await _store.delete(key: _kTokenKey);
      await _store.delete(key: _kNameKey);
    } catch (_) {}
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
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> _load(String idToken, String email, String? refresh) async {
    final username = email.split('@').first;
    final doc = await _get('$_kDocs/subscriptions/$email', idToken);
    final active = _boolField(doc, 'active');
    final name = _stringField(doc, 'name');
    final until = _stringField(doc, 'until');
    final open = _listField(doc, 'packages');
    me = Subscriber(
      username: username,
      email: email,
      name: name.isEmpty ? username : name,
      active: active,
      until: until.isEmpty ? null : until,
      idToken: idToken,
      packages: open,
    );
    if (!active) {
      errorAr = 'الحساب ده مش مشترك، كلّم المهندس محمد';
      errorEn = 'This account is not an active subscription';
      courses = const <Course>[];
      coursesLoaded = true;
    } else {
      errorAr = null;
      errorEn = null;
      await _loadCourses(idToken);
    }
    notifyListeners();
    return active;
  }

  /// Reads /courses. A subscriber sees every course document, sorted by the
  /// order field when he set one and by title otherwise.
  Future<void> _loadCourses(String idToken) async {
    coursesErrorAr = null;
    coursesErrorEn = null;
    try {
      final body = await _get('$_kDocs/courses', idToken);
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
          ));
        }
      }
      list.sort((a, b) {
        if (a.order != b.order) return a.order.compareTo(b.order);
        return a.title.compareTo(b.title);
      });
      courses = list;

      final pkgs = <Package>[];
      final pbody = await _get('$_kDocs/packages', idToken);
      final pdocs = pbody?['documents'];
      if (pdocs is List) {
        for (final doc in pdocs) {
          if (doc is! Map) continue;
          final map = doc.cast<String, dynamic>();
          pkgs.add(Package(
            id: (map['name'] as String? ?? '').split('/').last,
            title: _stringField(map, 'title'),
            description: _stringField(map, 'description'),
            cover: _stringField(map, 'cover'),
            order: _intField(map, 'order'),
          ));
        }
      }
      pkgs.sort((a, b) {
        if (a.order != b.order) return a.order.compareTo(b.order);
        return a.title.compareTo(b.title);
      });
      packages = pkgs;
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

  /// Whether the account is live right now. The player and the section both
  /// read this; the watcher below is what keeps it current.
  bool get active => me?.active ?? false;

  Timer? _watch;

  /// Test only. Never set in the app.
  bool assumeOnlineForTest = false;

  /// Keeps the subscription document under watch while the app is open, so a
  /// revoked account closes in seconds instead of at the next sign-in.
  ///
  /// A document read every five seconds is the honest version of "live": it is
  /// one small read, it survives sleep and network changes without a socket to
  /// rebuild, and the worst case is five seconds of stale access, not an open
  /// connection that quietly died hours ago.
  void startWatch() {
    if (_watch != null) return;
    _watch = Timer.periodic(const Duration(seconds: 5), (_) async {
      if (me == null) return;
      try {
        await refresh();
      } catch (_) {}
    });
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
      errorAr = 'الحساب ده مش مشترك، كلّم المهندس محمد';
      errorEn = 'This account is not an active subscription';
    }
    notifyListeners();
  }

  /// What a package needs to be opened: its 32-byte key and its `.mshpkg`
  /// envelope. Read once after sign-in and held in RAM only.
  ///
  /// Firestore rules decide who gets it: a student reads only the packages his
  /// subscription covers. Nothing here is cached, written, or derived from the
  /// password.
  Future<PackageMaterial> packageMaterial(String packageId) async {
    final current = me;
    if (current == null || !current.active) {
      throw const PackageForbidden(
        'الحساب ده مش مشترك، كلّم المهندس محمد',
        'This account is not an active subscription',
      );
    }
    final (status, doc) = await _getWithStatus(
      '$_kDocs/packageKeys/$packageId',
      current.idToken,
    );
    // The rules are the gate: a refusal is a revoked subscription, not an
    // error the student should try to fix by checking the connection.
    if (status == 403 || status == 404 || doc == null) {
      throw const PackageForbidden(
        'الاشتراك مش مغطّي الباكدج ده',
        'Your subscription does not cover this package',
      );
    }
    if (status != 200) {
      throw const SubError('مش قادر أتحقق من الباكدج', 'Could not check the package');
    }
    final raw = _stringField(doc, 'key').replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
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
    return PackageMaterial(packageId: packageId, key: key, envelope: envelope);
  }

  /// The package keys inside full.mshpkg, when the full document is the one
  /// that carries them.
  Future<Map<String, Uint8List>?> _fullKeys() async {
    final current = me;
    if (current == null || !current.active) return null;
    try {
      final (status, doc) = await _getWithStatus('$_kDocs/packageKeys/full', current.idToken);
      if (status != 200 || doc == null) return null;
      final pkg = _stringField(doc, 'pkg');
      if (pkg.isEmpty) return null;
      final envelope = jsonDecode(pkg) as Map<String, dynamic>;
      final raw = _stringField(doc, 'key').replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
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

  /// The packages this account may see. "full" opens every package, which is
  /// the full-package subscription; otherwise only the ids he listed.
  List<Package> get myPackages {
    final open = me?.packages ?? const <String>[];
    if (open.contains('full')) return packages;
    return packages.where((p) => open.contains(p.id)).toList();
  }

  /// The courses inside one package.
  List<Course> coursesOf(String packageId) {
    final open = me?.packages ?? const <String>[];
    if (!open.contains('full') && !open.contains(packageId)) return const <Course>[];
    return courses.where((c) => c.package == packageId).toList();
  }

  /// Reloads the courses by hand, for the retry button.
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

  Future<Map<String, dynamic>> _post(String url, Map<String, dynamic> body) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.postUrl(Uri.parse(url));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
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
  Future<(int, Map<String, dynamic>?)> _getWithStatus(String url, String idToken) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse('$url?key=$kFirebaseKey'));
      request.headers.set('Authorization', 'Bearer $idToken');
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      final doc = text.isEmpty ? null : (jsonDecode(text) as Map).cast<String, dynamic>();
      return (response.statusCode, doc);
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>?> _get(String url, String idToken) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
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
        throw const SubError('مش قادر أقرا بيانات الاشتراك', 'Could not read the subscription');
      }
      return text.isEmpty ? null : (jsonDecode(text) as Map).cast<String, dynamic>();
    } finally {
      client.close(force: true);
    }
  }

  Future<(String, String?)?> _refreshToken(String refresh) async {
    try {
      final body = await _post('$_kRefreshUrl?key=$kFirebaseKey', {
        'grant_type': 'refresh_token',
        'refresh_token': refresh,
      });
      final token = body['id_token'] as String?;
      final next = body['refresh_token'] as String?;
      if (token == null) return null;
      if (next != null && next.isNotEmpty) {
        await _store.write(key: _kTokenKey, value: next);
      }
      return (token, next);
    } catch (_) {
      return null;
    }
  }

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
      return const SubError('اسم المستخدم أو الباسورد غلط', 'Wrong username or password');
    }
    if (code.contains('USER_DISABLED')) {
      return const SubError('الحساب ده موقوف', 'This account is disabled');
    }
    if (code.contains('TOO_MANY_ATTEMPTS')) {
      return const SubError('محاولات كتير، استنى شوية وجرّب', 'Too many attempts, wait a moment');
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

/// The band a package shows when it has no cover picture yet: the app's navy,
/// with a package mark on it. No words, because the name sits right below.
class _PackageBand extends StatelessWidget {
  const _PackageBand();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 84,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF0B3A66), Color(0xFF07203A)],
        ),
      ),
      alignment: Alignment.center,
      child: const Icon(Icons.inventory_2_outlined, size: 30, color: Colors.white70),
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
        title: Text(
          title.isEmpty ? (ar ? 'باكدج' : 'Package') : title,
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c.text),
        ),
        iconTheme: IconThemeData(color: c.text),
      ),
      body: SafeArea(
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
                  style: TextStyle(fontSize: 12.5, height: 1.6, color: c.secondary),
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
            aspectRatio: 16 / 9,
            child: course.cover.isEmpty
                ? _fallback()
                : (course.cover.startsWith('assets/')
                    ? Image.asset(course.cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _fallback())
                    : Image.network(course.cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _fallback())),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.title.isEmpty ? (ar ? 'كورس بدون اسم' : 'Untitled course') : course.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c.text),
                ),
                if (course.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    course.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, height: 1.55, color: c.secondary),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      ar ? '${course.lessons} درس' : '${course.lessons} lessons',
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
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text(
                          ar ? 'شغّل' : 'Play',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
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
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerPage(
          subs: subs,
          title: course.title,
          ar: ar,
          open: () => openLesson(
            subs: subs,
            packageId: packageId,
            file: File(path),
          ),
        ),
      ),
    );
  }

  Widget _fallback() {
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
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
      ),
    );
  }
}

/// The section itself: sign in, then the subscriber's courses.
class SubscriptionsPage extends StatefulWidget {
  const SubscriptionsPage({super.key, this.ar = true, this.subscriptions});

  final bool ar;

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

  bool get ar => widget.ar;

  @override
  void initState() {
    super.initState();
    _subs.addListener(_changed);
    _subs.restore();
  }

  @override
  void dispose() {
    _subs.removeListener(_changed);
    _subs.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    await _subs.signIn(_user.text, _pass.text);
    if (!mounted) return;
    if (_subs.me?.active == true) _pass.clear();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppColors(dark);
    final s = S(ar);
    return Scaffold(
      backgroundColor: c.page,
      appBar: AppBar(
        backgroundColor: c.page,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          ar ? 'الاشتراكات' : 'Subscriptions',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c.text),
        ),
        iconTheme: IconThemeData(color: c.text),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
            child: ConstrainedBox(
              // Narrow enough to stay a comfortable column on a phone, wide
              // enough that a desktop window shows two courses side by side.
              constraints: const BoxConstraints(maxWidth: 700),
              child: _subs.checking
                  ? _checking(c)
                  : (_subs.me == null ? _signIn(c, s) : _inside(c, s)),
            ),
          ),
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
        color: c.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.separator),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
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
            child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
          ),
          const SizedBox(height: 14),
          Text(
            ar ? 'بنتأكد من حسابك…' : 'Checking your account…',
            style: TextStyle(fontSize: 12.5, color: c.secondary),
          ),
        ],
      ),
    );
  }

  Widget _signIn(AppColors c, S s) {
    final busy = _subs.busy;
    return _card(c, [
      Icon(Icons.play_circle_outline_rounded, size: 40, color: c.accent),
      const SizedBox(height: 10),
      Text(
        ar ? 'دخول الاشتراكات' : 'Subscriptions sign-in',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text),
      ),
      const SizedBox(height: 6),
      Text(
        ar
            ? 'اكتب اسم المستخدم والباسورد اللي المهندس محمد بعتهملك.'
            : 'Enter the username and password Mohamed sent you.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12.5, height: 1.6, color: c.secondary),
      ),
      const SizedBox(height: 18),
      TextField(
        controller: _user,
        enabled: !busy,
        textInputAction: TextInputAction.next,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: ar ? 'اسم المستخدم' : 'Username',
          prefixIcon: const Icon(Icons.person_outline_rounded, size: 20),
          filled: true,
          fillColor: c.page,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
        ),
        onSubmitted: (_) => _submit(),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _pass,
        enabled: !busy,
        obscureText: _obscure,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: ar ? 'الباسورد' : 'Password',
          prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
          suffixIcon: IconButton(
            icon: Icon(
              _obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded,
              size: 20,
            ),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
          filled: true,
          fillColor: c.page,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
        ),
        onSubmitted: (_) => _submit(),
      ),
      if (_subs.errorAr != null) ...[
        const SizedBox(height: 12),
        Text(
          (ar ? _subs.errorAr : _subs.errorEn) ?? '',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12.5, color: Color(0xFFFF3B30), height: 1.5),
        ),
      ],
      const SizedBox(height: 18),
      SizedBox(
        height: 46,
        child: FilledButton(
          onPressed: busy ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: c.accent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
          ),
          child: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(
                  ar ? 'دخول' : 'Sign in',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
        ),
      ),
    ]);
  }

  Widget _inside(AppColors c, S s) {
    final me = _subs.me!;
    if (!me.active) {
      return _card(c, [
        Icon(Icons.lock_outline_rounded, size: 40, color: c.secondary),
        const SizedBox(height: 10),
        Text(
          ar ? 'الحساب ده مش مشترك' : 'This account has no active subscription',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c.text),
        ),
        const SizedBox(height: 6),
        Text(
          ar
              ? 'كلّم المهندس محمد لو الاشتراك المفروض شغال.'
              : 'Contact Mohamed if the subscription should be active.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, height: 1.6, color: c.secondary),
        ),
        const SizedBox(height: 18),
        OutlinedButton(
          onPressed: () => _subs.signOut(),
          child: Text(ar ? 'خروج' : 'Sign out'),
        ),
      ]);
    }
    // The subscriber's own view uses the wider page, so a desktop window can
    // show two courses side by side.
    return _cardBody(c, [
      Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: c.page,
            child: Icon(Icons.person_rounded, size: 20, color: c.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  me.name,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c.text),
                ),
                const SizedBox(height: 2),
                Text(
                  me.until == null
                      ? (ar ? 'اشتراك شغال' : 'Subscription active')
                      : (ar ? 'شغال لحد ${me.until}' : 'Active until ${me.until}'),
                  style: TextStyle(fontSize: 11.5, color: c.secondary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: ar ? 'خروج' : 'Sign out',
            icon: Icon(Icons.logout_rounded, size: 19, color: c.secondary),
            onPressed: () => _subs.signOut(),
          ),
        ],
      ),
      const SizedBox(height: 18),
      ..._courses(c),
    ]);
  }

  /// The course list, its empty state, and its failure state. One of the three
  /// is always drawn: never a spinner that could sit there for ever.
  List<Widget> _courses(AppColors c) {
    if (!_subs.coursesLoaded) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
            ),
          ),
        ),
      ];
    }
    if (_subs.coursesErrorAr != null) {
      return [
        Text(
          (ar ? _subs.coursesErrorAr : _subs.coursesErrorEn) ?? '',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, height: 1.6, color: c.secondary),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _subs.busy ? null : () => _subs.reloadCourses(),
          child: Text(ar ? 'جرّب تاني' : 'Try again'),
        ),
      ];
    }
    final open = _subs.myPackages;
    if (open.isEmpty) {
      return [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 22),
          decoration: BoxDecoration(
            color: c.page,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Text(
                ar ? 'باكدجاتك هتظهر هنا' : 'Your packages will appear here',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: c.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                ar
                    ? 'أول ما يتفتح لك باكدج هتلاقيه في المكان ده، وجواه كورساته.'
                    : 'As soon as a package is opened for you it shows up here, with its courses inside.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.6, color: c.secondary),
              ),
            ],
          ),
        ),
      ];
    }
    return [
      LayoutBuilder(
        builder: (context, box) {
          // One column on a phone, two on a desktop window.
          if (box.maxWidth < 620) {
            return Column(
              children: [
                for (final pkg in open)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _packageCard(c, pkg),
                  ),
              ],
            );
          }
          final width = (box.maxWidth - 14) / 2;
          return Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              for (final pkg in open)
                SizedBox(width: width, child: _packageCard(c, pkg)),
            ],
          );
        },
      ),
    ];
  }

  /// A package card: the picture, the name, what is inside it, and a button
  /// that opens the package's own page.
  Widget _packageCard(AppColors c, Package pkg) {
    final lessons = _subs.coursesOf(pkg.id);
    final total = lessons.fold<int>(0, (sum, course) => sum + course.lessons);
    return Container(
      decoration: BoxDecoration(
        // Light theme: a grey card inside the white panel. Dark theme: the
        // same tone as the panel, held apart by its border, so it does not
        // read as a black hole.
        color: c.dark ? c.card : c.page,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.separator),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pkg.cover.isEmpty)
            const _PackageBand()
          else
            AspectRatio(
              aspectRatio: 16 / 9,
              child: pkg.cover.startsWith('assets/')
                  ? Image.asset(pkg.cover,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const _PackageBand())
                  : Image.network(pkg.cover,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const _PackageBand()),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pkg.title.isEmpty ? (ar ? 'باكدج بدون اسم' : 'Untitled package') : pkg.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c.text),
                ),
                if (pkg.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    pkg.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, height: 1.55, color: c.secondary),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      lessons.isEmpty
                          ? (ar ? 'الكورسات جاية قريب' : 'Courses coming soon')
                          : (ar
                              ? '${lessons.length} كورس · $total درس'
                              : '${lessons.length} courses · $total lessons'),
                      style: TextStyle(fontSize: 11, color: c.secondary),
                    ),
                    const Spacer(),
                    SizedBox(
                      height: 34,
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => PackagePage(
                              ar: ar,
                              packageId: pkg.id,
                              title: pkg.title,
                              courses: lessons,
                              subs: _subs,
                            ),
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: c.accent,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(
                          ar ? 'افتح' : 'Open',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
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

}
