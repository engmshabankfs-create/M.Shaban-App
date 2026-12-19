import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'asset_server.dart';
import 'strings.dart';
import 'theme.dart';

/// Shows one of his web tools inside the app, offline, with the app's own back
/// arrow and without the tool's install / force-refresh buttons.
class ToolWebViewPage extends StatefulWidget {
  const ToolWebViewPage({
    super.key,
    required this.title,
    required this.assetDir,
  });

  final String title;
  final String assetDir;

  @override
  State<ToolWebViewPage> createState() => _ToolWebViewPageState();
}

class _ToolWebViewPageState extends State<ToolWebViewPage> {
  late final AssetServer _server = AssetServer(widget.assetDir);
  WebViewController? _controller;
  bool _loading = true;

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

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final base = await _server.start();
    late final WebViewController controller;
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFF2F2F7))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            controller.runJavaScript(_hideChrome);
            if (mounted) setState(() => _loading = false);
          },
          onNavigationRequest: (request) {
            // Keep the tool inside its own folder; the app owns the way back.
            if (request.url.startsWith(base)) return NavigationDecision.navigate;
            return NavigationDecision.prevent;
          },
        ),
      );
    await controller.loadRequest(Uri.parse('$base/index.html'));
    if (!mounted) return;
    setState(() => _controller = controller);
  }

  @override
  void dispose() {
    _server.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S(true);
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
          if (_controller != null)
            WebViewWidget(controller: _controller!),
          if (_loading)
            const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }
}
