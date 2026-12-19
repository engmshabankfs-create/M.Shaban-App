import 'dart:io';

import 'package:flutter/services.dart' show AssetManifest, rootBundle;

/// Serves the bundled tool pages over a loopback HTTP server.
///
/// Android gets a real https origin from the webview's own request
/// interceptor, but the Windows webview does not intercept: the page was asked
/// of the internet and never arrived, which is the spinner that never stopped.
/// A small local server gives WebView2 an origin it can really load. 127.0.0.1
/// counts as a secure context, so the tools keep their localStorage and his
/// saved settings exactly as they do on the phone.
class ToolServer {
  static HttpServer? _server;
  static int _port = 0;
  static Future<void>? _starting;
  static List<String>? _keys;

  static bool get ready => _port != 0;

  /// Starts the server once and waits for it.
  static Future<void> ensure() {
    if (ready) return Future<void>.value();
    return _starting ??= _start();
  }

  /// A fixed port keeps the tools on one origin, so their saved settings
  /// survive a restart. A random port is the fallback when it is taken.
  static const int preferredPort = 47821;

  /// Every folder the build is expected to carry, so the index above can say
  /// which ones are really there.
  static const List<String> _knownToolIds = [
    'esp-pwa',
    'hap-loads',
    'cooling-loads',
    'sprinkler',
    'ai',
  ];

  static Future<void> _start() async {
    HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, preferredPort);
    } catch (_) {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    }
    _server = server;
    _port = server.port;
    server.listen(_handle);
  }

  /// Every asset key the build actually carries. Matching a request against
  /// this instead of trusting the path is what turns a 404 into a served page
  /// when the two differ in case or in a suffix.
  static Future<List<String>> _assetKeys() async {
    final cached = _keys;
    if (cached != null) return cached;
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final keys = manifest.listAssets();
      _keys = keys;
      return keys;
    } catch (_) {
      _keys = const [];
      return _keys!;
    }
  }

  /// Where a tool's page is loaded from.
  static Uri startUri(String toolId) =>
      Uri.parse('http://127.0.0.1:$_port/$toolId/index.html');

  static Future<void> _handle(HttpRequest request) async {
    final segments = request.uri.pathSegments;
    if (segments.isEmpty) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    final toolId = segments.first;
    final rest =
        segments.length > 1 ? segments.sublist(1).join('/') : 'index.html';
    // A tiny index of what this server can actually serve, so a 404 is
    // never a mystery: it lists the tools and says why a file failed.
    if (toolId == '__tools') {
      final lines = <String>[];
      final keys = await _assetKeys();
      lines.add('asset keys: ${keys.length}');
      for (final k in keys) {
        if (k.startsWith('assets/tools/')) lines.add('  $k');
      }
      for (final id in _knownToolIds) {
        var state = 'missing';
        try {
          await rootBundle.load('assets/tools/$id/index.html');
          state = 'ok';
        } catch (e) {
          state = 'error: $e';
        }
        lines.add('$id -> $state');
      }
      request.response.headers.contentType = ContentType.text;
      request.response.write(lines.join('\n'));
      await request.response.close();
      return;
    }
    try {
      var key = 'assets/tools/$toolId/$rest';
      final keys = await _assetKeys();
      if (!keys.contains(key)) {
        final wanted = key.toLowerCase();
        for (final k in keys) {
          if (k.toLowerCase() == wanted) {
            key = k;
            break;
          }
        }
      }
      final data = await rootBundle.load(key);
      final bytes =
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      request.response.headers.contentType = _typeFor(rest);
      request.response.headers.set('Cache-Control', 'no-store');
      request.response.add(bytes);
    } catch (e) {
      // The reason travels with the 404 so the screen can show it.
      request.response.statusCode = HttpStatus.notFound;
      request.response.headers.contentType = ContentType.text;
      request.response.write('assets/tools/$toolId/$rest\n$e');
    }
    await request.response.close();
  }

  static ContentType _typeFor(String path) {
    final p = path.toLowerCase();
    if (p.endsWith('.html')) return ContentType.html;
    if (p.endsWith('.js')) {
      return ContentType('application', 'javascript', charset: 'utf-8');
    }
    if (p.endsWith('.css')) {
      return ContentType('text', 'css', charset: 'utf-8');
    }
    if (p.endsWith('.json')) return ContentType.json;
    if (p.endsWith('.png')) return ContentType('image', 'png');
    if (p.endsWith('.jpg') || p.endsWith('.jpeg')) {
      return ContentType('image', 'jpeg');
    }
    if (p.endsWith('.svg')) return ContentType('image', 'svg+xml');
    if (p.endsWith('.woff2')) return ContentType('font', 'woff2');
    if (p.endsWith('.woff')) return ContentType('font', 'woff');
    if (p.endsWith('.ttf')) return ContentType('font', 'ttf');
    if (p.endsWith('.ico')) return ContentType('image', 'x-icon');
    return ContentType.binary;
  }
}
