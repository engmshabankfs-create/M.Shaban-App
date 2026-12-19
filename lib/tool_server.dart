import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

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

  static bool get ready => _port != 0;

  /// Starts the server once and waits for it.
  static Future<void> ensure() {
    if (ready) return Future<void>.value();
    return _starting ??= _start();
  }

  /// A fixed port keeps the tools on one origin, so their saved settings
  /// survive a restart. A random port is the fallback when it is taken.
  static const int preferredPort = 47821;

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
    try {
      final data = await rootBundle.load('assets/tools/$toolId/$rest');
      final bytes =
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      request.response.headers.contentType = _typeFor(rest);
      request.response.headers.set('Cache-Control', 'no-store');
      request.response.add(bytes);
    } catch (_) {
      request.response.statusCode = HttpStatus.notFound;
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
