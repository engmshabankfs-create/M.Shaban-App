import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'strings.dart';
import 'theme.dart';
import 'tool_transfer.dart';

/// Shows one of his web tools inside the app, offline.
///
/// The files live in `assets/tools/<id>/` (downloaded from his site at build
/// time) and are served through a request interceptor under
/// `https://<id>.appassets.androidplatform.net/...` - the same idea as
/// Android's own WebViewAssetLoader. The page therefore gets a real https
/// origin: its localStorage keeps his saved settings between visits, no
/// cleartext exception is needed, and nothing ever leaves the phone.
///
/// Each tool gets its own sub-domain, so one tool's saved settings can never
/// overwrite another tool's.
class ToolWebViewPage extends StatefulWidget {
  const ToolWebViewPage({
    super.key,
    required this.title,
    required this.toolId,
  });

  final String title;

  /// Folder name under assets/tools/.
  final String toolId;

  /// Where the page is loaded from.
  static Uri startUri(String toolId) =>
      Uri.parse('https://$toolId.appassets.androidplatform.net/index.html');

  /// Maps a request to the bundled file that answers it, or null when the
  /// request is not for this tool's own origin (so it goes to the network as
  /// usual, e.g. a link he taps).
  static String? assetPathFor(String toolId, Uri uri) {
    final own = '$toolId.appassets.androidplatform.net';
    if (uri.host != own && uri.host != 'appassets.androidplatform.net') {
      return null;
    }
    var path = uri.path;
    if (path.isEmpty || path == '/') path = '/index.html';
    return 'assets/tools/$toolId$path';
  }

  @override
  State<ToolWebViewPage> createState() => _ToolWebViewPageState();
}

class _ToolWebViewPageState extends State<ToolWebViewPage> {
  InAppWebViewController? _controller;
  bool _loading = true;
  String? _error;

  /// Tells him what the app did with a file or a print job.
  void _say(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 13)),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Inside the app the install banner, the force-refresh button and the
  /// update notice mean nothing, so they are hidden. Nothing else is touched.
  static const String _hideChrome = '''
    (function () {
      var id = 'mshaban-app-hide';
      if (document.getElementById(id)) return;
      var style = document.createElement('style');
      style.id = id;
      style.textContent = '#btnInstall,#install-icon,#instWrap,#instTip,'
        + '#refreshBtn,#msUpd,#msupd-js{display:none !important;}';
      document.head.appendChild(style);
    })();
  ''';

  Future<WebResourceResponse?> _serve(WebResourceRequest request) async {
    final assetPath = ToolWebViewPage.assetPathFor(widget.toolId, request.url);
    if (assetPath == null) return null;
    try {
      final data = await rootBundle.load(assetPath);
      return WebResourceResponse(
        contentType: _contentType(assetPath),
        data: data.buffer.asUint8List(),
        headers: {'Access-Control-Allow-Origin': '*'},
      );
    } catch (_) {
      // A file that is not bundled: answer 404 instead of hitting the network.
      return WebResourceResponse(
        statusCode: 404,
        contentType: 'text/plain',
        data: Uint8List(0),
      );
    }
  }

  String _contentType(String path) {
    if (path.endsWith('.html')) return 'text/html';
    if (path.endsWith('.js')) return 'application/javascript';
    if (path.endsWith('.css')) return 'text/css';
    if (path.endsWith('.png')) return 'image/png';
    if (path.endsWith('.jpg') || path.endsWith('.jpeg')) return 'image/jpeg';
    if (path.endsWith('.svg')) return 'image/svg+xml';
    if (path.endsWith('.webmanifest')) return 'application/manifest+json';
    if (path.endsWith('.mp4')) return 'video/mp4';
    return 'application/octet-stream';
  }

  @override
  Widget build(BuildContext context) {
    final s = const S(true);
    return Scaffold(
      backgroundColor: kPage,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: kText),
          tooltip: s.back,
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          widget.title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: kText,
          ),
        ),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          InAppWebView(
            initialUrlRequest: URLRequest(
              url: WebUri(ToolWebViewPage.startUri(widget.toolId).toString()),
            ),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              domStorageEnabled: true,
              databaseEnabled: true,
              useShouldInterceptRequest: true,
              transparentBackground: false,
              supportZoom: false,
              allowFileAccess: false,
              allowFileAccessFromFileURLs: false,
              allowUniversalAccessFromFileURLs: false,
              mediaPlaybackRequiresUserGesture: true,
              useOnDownloadStart: true,
            ),
            initialUserScripts: UnmodifiableListView<UserScript>(
              [ToolTransfer.userScript],
            ),
            shouldInterceptRequest: (controller, request) async {
              return _serve(request);
            },
            onWebViewCreated: (controller) {
              _controller = controller;
              ToolTransfer.attach(
                controller,
                s: const S(true),
                onMessage: _say,
              );
            },
            onDownloadStartRequest: (controller, request) async {
              final url = request.url.toString();
              // A file the page built itself is handed over by the script.
              if (url.startsWith('blob:') || url.startsWith('data:')) return;
              await ToolTransfer.downloadUrl(
                url,
                suggested: request.suggestedFilename,
                mime: request.mimeType,
                s: const S(true),
                onMessage: _say,
              );
            },
            onLoadStop: (controller, url) async {
              await controller.evaluateJavascript(source: _hideChrome);
              if (mounted) setState(() => _loading = false);
            },
            onReceivedError: (controller, request, error) {
              if (request.isForMainFrame == true && mounted) {
                setState(() {
                  _loading = false;
                  _error = error.description;
                });
              }
            },
          ),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        size: 34, color: kSecondary),
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: kSecondary),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _error = null;
                          _loading = true;
                        });
                        _controller?.reload();
                      },
                      child: Text(s.confirm),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
