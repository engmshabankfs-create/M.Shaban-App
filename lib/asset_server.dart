import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

/// Serves a folder of bundled assets over 127.0.0.1 so the web tool runs on a
/// real origin: its localStorage (saved settings) then works and survives
/// between visits, which it would not do from a file:// page.
class AssetServer {
  HttpServer? _server;
  String? _base;
  final String assetDir;

  AssetServer(this.assetDir);

  String get baseUrl => _base ?? '';

  Future<String> start() async {
    if (_server != null) return baseUrl;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    _base = 'http://127.0.0.1:${server.port}';
    server.listen(_handle);
    return _base!;
  }

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path == '/' ? '/index.html' : request.uri.path;
    try {
      final data = await rootBundle.load('$assetDir$path');
      request.response.headers.contentType = _type(path);
      request.response.add(data.buffer.asUint8List());
    } catch (_) {
      request.response.statusCode = HttpStatus.notFound;
    }
    await request.response.close();
  }

  ContentType _type(String path) {
    if (path.endsWith('.html')) return ContentType.html;
    if (path.endsWith('.js')) return ContentType('application', 'javascript');
    if (path.endsWith('.css')) return ContentType('text', 'css');
    if (path.endsWith('.png')) return ContentType('image', 'png');
    if (path.endsWith('.webmanifest')) {
      return ContentType('application', 'manifest+json');
    }
    return ContentType.binary;
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
