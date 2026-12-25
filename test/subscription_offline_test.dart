import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/sub_session.dart';
import 'package:m_shaban_app/subscriptions.dart';

/// The subscription section and the lesson player work with no connection for
/// four days after a check that succeeded, and say so plainly. These tests are
/// the experiment behind that: a local Firestore, a local token endpoint, and
/// the app's own secure storage replaced by an in-memory one.
///
///   flutter test test/subscription_offline_test.dart

HttpServer? _server;
final Map<String, String> _box = <String, String>{};

const String _email = 'student@mshaban.test';
const String _device = 'dev-0000000000000001';
const String _keyHex =
    'abababababababababababababababababababababababababababababababab';

/// What the local Firestore answers this time: a good read, a rules refusal,
/// or nothing at all (the server is closed).
enum Mode { ok, refusePackage, down }

Mode _mode = Mode.ok;

/// Whether the token endpoint accepts the stored session.
bool _tokenOk = false;

Map<String, dynamic> _str(String v) => <String, dynamic>{'stringValue': v};
Map<String, dynamic> _bool(bool v) => <String, dynamic>{'booleanValue': v};
Map<String, dynamic> _num(int v) => <String, dynamic>{'integerValue': '$v'};
Map<String, dynamic> _arr(List<String> v) => <String, dynamic>{
      'arrayValue': <String, dynamic>{
        'values': <Map<String, dynamic>>[for (final s in v) _str(s)],
      },
    };
Map<String, dynamic> _doc(Map<String, dynamic> fields) =>
    <String, dynamic>{'fields': fields};

Map<String, dynamic> _subscriptionDoc() => _doc(<String, dynamic>{
      'active': _bool(true),
      'name': _str('محمد'),
      'until': _str('2099-12-31'),
      'packages': _arr(<String>['plumbing']),
      'maxDevices': _num(2),
      'devices': _arr(<String>[_device]),
    });

Map<String, dynamic> _listDoc(String collection, List<Map<String, dynamic>> docs) =>
    <String, dynamic>{
      'documents': <Map<String, dynamic>>[
        for (final d in docs)
          <String, dynamic>{
            'name': 'projects/mshaban-app/databases/(default)/documents/'
                '$collection/${d['id']}',
            'fields': d['fields'],
          },
      ],
    };

Future<HttpServer> _startServer() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    final path = request.uri.path;
    if (_mode == Mode.down) {
      // A connection that is there but answers nothing useful is not what this
      // test is about: it is closed outright below.
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
      return;
    }
    if (path == '/token') {
      if (_tokenOk) {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(<String, String>{
          'id_token': 'fresh-token',
          'refresh_token': 'fresh-refresh',
        }));
      } else {
        request.response.statusCode = HttpStatus.badRequest;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(<String, dynamic>{
          'error': <String, String>{'message': 'INVALID_REFRESH_TOKEN'},
        }));
      }
      await request.response.close();
      return;
    }
    request.response.headers.contentType = ContentType.json;
    if (path == '/docs/subscriptions/$_email') {
      request.response.write(jsonEncode(_subscriptionDoc()));
    } else if (path == '/docs/courses') {
      request.response.write(jsonEncode(_listDoc('courses', <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'c1',
          'fields': <String, dynamic>{
            'title': _str('السباكة'),
            'description': _str('كورس'),
            'lessons': _num(3),
            'order': _num(1),
            'package': _str('plumbing'),
          },
        },
      ])));
    } else if (path == '/docs/packages') {
      request.response.write(jsonEncode(_listDoc('packages', <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'plumbing',
          'fields': <String, dynamic>{
            'title': _str('سباكة'),
            'description': _str('باكدج'),
            'order': _num(1),
          },
        },
      ])));
    } else if (path == '/docs/packageKeys/plumbing') {
      if (_mode == Mode.refusePackage) {
        request.response.statusCode = HttpStatus.forbidden;
        request.response.write(jsonEncode(<String, dynamic>{
          'error': <String, String>{'status': 'PERMISSION_DENIED'},
        }));
      } else {
        request.response.write(jsonEncode(_doc(<String, dynamic>{
          'key': _str(_keyHex),
        })));
      }
    } else {
      request.response.write('{}');
    }
    await request.response.close();
  });
  return server;
}

void main() {
  setUpAll(() {
    // This flow is real network code against a local server.
    HttpOverrides.global = null;
    FlutterSecureStoragePlatform.instance =
        TestFlutterSecureStoragePlatform(_box);
  });

  setUp(() async {
    _mode = Mode.ok;
    _tokenOk = false;
    _box.clear();
    _box[kDeviceKey] = _device;
    _box[kSubTokenKey] = 'stored-refresh';
    _box[kSubNameKey] = _email;
    subscriptionClock = DateTime.now;
    await _server?.close(force: true);
    _server = await _startServer();
    firestoreDocsBase = 'http://127.0.0.1:${_server!.port}/docs';
    secureTokenBase = 'http://127.0.0.1:${_server!.port}/token';
  });

  tearDownAll(() async {
    await _server?.close(force: true);
  });

  /// One check that succeeds, and one package key read: what the device has
  /// after the app has been online once.
  Future<Subscriptions> checkedOnce() async {
    final subs = Subscriptions();
    expect(await subs.loadForTest('token', _email), isTrue);
    final material = await subs.packageMaterial('plumbing');
    expect(material.key.length, 32);
    return subs;
  }

  test('a good check stores the state, the courses and the package key', () async {
    final subs = await checkedOnce();
    expect(subs.me?.active, isTrue);
    expect(subs.courses.length, 1);
    expect(subs.packages.length, 1);
    expect(subs.fromCache, isFalse);
    expect(_box[kSubStateKey], isNotNull);
    expect(_box[kPkgCacheKey], isNotNull);
    final state = jsonDecode(_box[kSubStateKey]!) as Map;
    expect(state['active'], isTrue);
    expect(state['until'], '2099-12-31');
  });

  test('with no connection inside the grace the stored key opens the package',
      () async {
    final subs = await checkedOnce();
    await _server!.close(force: true);
    subscriptionClock = () => DateTime.now().add(const Duration(days: 1));
    final material = await subs.packageMaterial('plumbing');
    expect(material.key.length, 32);
    expect(material.key.first, 0xab);
  });

  test('past four days with no connection the video asks for the net', () async {
    final subs = await checkedOnce();
    await _server!.close(force: true);
    subscriptionClock = () => DateTime.now().add(const Duration(days: 5));
    await expectLater(
      subs.packageMaterial('plumbing'),
      throwsA(isA<SubError>().having(
          (e) => e.ar, 'ar', 'محتاج نت للتأكيد، وصّل النت وجرّب تاني')),
    );
  });

  test('a rules refusal is a lock, even with a stored key', () async {
    final subs = await checkedOnce();
    _mode = Mode.refusePackage;
    await expectLater(
      subs.packageMaterial('plumbing'),
      throwsA(isA<PackageForbidden>()),
    );
  });

  test('a cold start with no connection opens on the stored state', () async {
    await checkedOnce();
    await _server!.close(force: true);
    subscriptionClock = () => DateTime.now().add(const Duration(days: 2));
    final fresh = Subscriptions();
    await fresh.restore();
    expect(fresh.me, isNotNull);
    expect(fresh.me!.active, isTrue);
    expect(fresh.courses.length, 1);
    expect(fresh.packages.length, 1);
    // Nothing on the screen says so: it opens like any other start.
    expect(fresh.fromCache, isTrue);
    expect(fresh.sessionExpired, isFalse);
  });

  test('an ended session is its own state, not a missing connection', () async {
    await checkedOnce();
    // The token endpoint answers and refuses: the session itself is over.
    _tokenOk = false;
    final fresh = Subscriptions();
    await fresh.restore();
    expect(fresh.sessionExpired, isTrue);
    expect(fresh.me, isNull);
    expect(fresh.fromCache, isFalse);
    expect(fresh.errorAr, 'انتهت صلاحية الجلسة، سجّل الدخول تاني');
  });

  test('a session the endpoint renews is a live one', () async {
    await checkedOnce();
    _tokenOk = true;
    final fresh = Subscriptions();
    await fresh.restore();
    expect(fresh.sessionExpired, isFalse);
    expect(fresh.fromCache, isFalse);
    expect(fresh.me?.active, isTrue);
  });
}
