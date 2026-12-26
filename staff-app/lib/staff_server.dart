import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

/// Serves the bundled staff page over a loopback HTTP server.
///
/// On Android the page gets a real https origin by answering its requests
/// inside the webview (`useShouldInterceptRequest`). That path is not the one
/// the student app uses on Windows - there it runs a server on the loopback
/// (lib/tool_server.dart there) - so the Windows build of this app does the
/// same: the page is served from `http://127.0.0.1:<port>/index.html`.
///
/// The port is fixed on purpose. The page keeps the staff member signed in in
/// localStorage, and localStorage belongs to an origin, port included: a
/// different port is a different origin, and he would sign in again on every
/// launch. The random port is only the fallback when the fixed one is taken.
class StaffServer {
  static HttpServer? _server;
  static int _port = 0;
  static Future<void>? _starting;

  static const int preferredPort = 47822;

  static bool get ready => _port != 0;

  static Uri get startUri => Uri.parse('http://127.0.0.1:$_port/index.html');

  /// Starts the server once and waits for it.
  static Future<void> ensure() {
    if (ready) return Future<void>.value();
    return _starting ??= _start();
  }

  /// Why the last start failed, when it did: the page cannot be served
  /// without this, so the reason has to reach the screen.
  static String lastError = '';

  static Future<void> _start() async {
    HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, preferredPort);
    } catch (e) {
      lastError = 'port $preferredPort: $e';
      try {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        lastError = 'port $preferredPort was taken ($e); serving on a random port instead';
      } catch (e2) {
        lastError = 'no port could be opened: $e / $e2';
        _starting = null;
        return;
      }
    }
    _server = server;
    _port = server.port;
    server.listen(_handle);
  }

  /// Asks the server for the page before the webview does, so a failure is a
  /// sentence with a reason instead of a spinner that never ends. The student
  /// app does exactly this for its tools on Windows.
  static Future<String?> selfTest() async {
    if (!ready) return lastError.isEmpty ? 'the server did not start' : lastError;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final request = await client.getUrl(startUri);
      final response = await request.close();
      if (response.statusCode != 200) {
        final body = await response.transform(utf8.decoder).join();
        return 'HTTP ${response.statusCode}${body.trim().isEmpty ? '' : ' — ${body.trim()}'}';
      }
      await response.drain<void>();
      return null;
    } catch (e) {
      return '$e';
    } finally {
      client.close(force: true);
    }
  }

  static void _stop() {
    try {
      _server?.close(force: true);
    } catch (_) {}
    _server = null;
    _port = 0;
    _starting = null;
  }

  /// The staff page is one self-contained file; anything else the page asks
  /// for is a 404 it already knows how to survive.
  static Future<void> _handle(HttpRequest request) async {
    try {
      var path = request.uri.path;
      if (path.isEmpty || path == '/') path = '/index.html';
      final data = await rootBundle.load('assets/staff$path');
      request.response.headers.contentType = _typeOf(path);
      request.response.headers.set('Cache-Control', 'no-store');
      request.response.add(data.buffer.asUint8List());
    } catch (_) {
      request.response.statusCode = HttpStatus.notFound;
    }
    try {
      await request.response.close();
    } catch (_) {}
  }

  static ContentType _typeOf(String path) {
    final p = path.toLowerCase();
    if (p.endsWith('.html')) return ContentType.html;
    if (p.endsWith('.js')) return ContentType('application', 'javascript', charset: 'utf-8');
    if (p.endsWith('.css')) return ContentType('text', 'css', charset: 'utf-8');
    if (p.endsWith('.png')) return ContentType('image', 'png');
    if (p.endsWith('.jpg') || p.endsWith('.jpeg')) return ContentType('image', 'jpeg');
    if (p.endsWith('.svg')) return ContentType('image', 'svg+xml');
    if (p.endsWith('.woff2')) return ContentType('font', 'woff2');
    return ContentType.binary;
  }

  /// Called when the app closes: a port left open would keep the next launch
  /// on a random one, and with it a new origin.
  static void shutdown() => _stop();
}
