import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'main.dart' show AppScope;
import 'strings.dart';
import 'theme.dart';
import 'theme_bridge.dart';
import 'tool_server.dart';
import 'tools_data.dart';
import 'tool_transfer.dart';
import 'tool_video.dart';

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

  /// On desktop the page is served from a loopback port, which has to be up
  /// before the webview asks for it.
  bool _serverReady = false;
  Timer? _stuck;

  /// WebView2 keeps its data in a folder. Left to itself it picks one beside
  /// the exe, and an installed app can live somewhere it cannot write (the old
  /// Program Files install did): the environment then never finishes, no
  /// controller is ever created, and the page sits there until the
  /// twenty-second timeout. This folder is his own, under LOCALAPPDATA, so the
  /// same install works wherever it is.
  WebViewEnvironment? _environment;
  String _dataFolder = '';

  static bool get _onWindows => Platform.isWindows;

  /// The words in the language the app is running in. Read where it is used,
  /// not at construction: the language can change while this screen is open.
  S get _s => S(AppScope.of(context).ar);

  @override
  void initState() {
    super.initState();
    if (_onWindows) {
      ToolServer.ensure().then((_) async {
        // Ask the server for the page before the webview does, so a failure
        // says what actually went wrong instead of a spinner.
        String? problem;
        try {
          final client = HttpClient()
            ..connectionTimeout = const Duration(seconds: 5);
          final request =
              await client.getUrl(ToolServer.startUri(widget.toolId));
          final response = await request.close();
          if (response.statusCode != 200) {
            final detail = await response.transform(utf8.decoder).join();
            problem = 'HTTP ${response.statusCode}'
                '${detail.trim().isEmpty ? '' : ' — ${detail.trim()} '}';
          } else {
            await response.drain<void>();
          }
          client.close(force: true);
        } catch (e) {
          problem = '$e';
        }
        if (_onWindows && problem == null) {
          try {
            final base = Platform.environment['LOCALAPPDATA'] ??
                Directory.systemTemp.path;
            final dir = Directory('$base\\M.Shaban\\webview');
            if (!await dir.exists()) await dir.create(recursive: true);
            _dataFolder = dir.path;
            _environment = await WebViewEnvironment.create(
              settings: WebViewEnvironmentSettings(userDataFolder: _dataFolder),
            );
          } catch (e) {
            problem = 'WebView2: $e';
          }
        }
        if (!mounted) return;
        setState(() {
          _serverReady = true;
          if (problem != null) {
            _loading = false;
            _error = 'الصفحة لا تأتي من الخادم المحلي ($problem)\n'
                '${ToolServer.startUri(widget.toolId)}';
          }
        });
      }).catchError((e) {
        if (mounted) {
          setState(() {
            _serverReady = true;
            _loading = false;
            _error = 'تعذّر تشغيل الخادم المحلي: $e';
          });
        }
      });
    } else {
      _serverReady = true;
    }
    // A page that never reports back must not leave him with a spinner for
    // ever: after this it says what happened and offers another try.
    _stuck = Timer(const Duration(seconds: 20), () {
      if (!mounted || !_loading) return;
      // A webview that exists is showing something: drop the spinner rather
      // than covering a page that is actually there.
      if (_controller != null) {
        setState(() => _loading = false);
        return;
      }
      setState(() {
        _loading = false;
        _error = _onWindows
            ? '${_s.pageNotOpeningAfter('20')}\n'
                '${ToolServer.startUri(widget.toolId)}\n'
                '${_s.webviewMissing}'
            : _s.pageNotOpening;
      });
    });
  }

  /// Tells the page whether this tool is starred, so the star it carries is
  /// filled or hollow.
  Future<void> _pushFav() async {
    final app = AppScope.of(context);
    final on = app.isFavorite(widget.toolId);
    final isCard = kCards.any((c) => c.id == widget.toolId);
    await _controller?.evaluateJavascript(
      source: 'window.__msSetFav && window.__msSetFav($on, $isCard)',
    );
  }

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

  /// What the app hides inside every tool page, and why:
  ///  - every install and update prompt: the app installs and updates itself;
  ///  - the brand block and the page's own heading: the logo and the site's
  ///    heading belong to the site, and the app's header already names the tool
  ///    that is open.
  ///
  /// The tool's own top bar is deliberately NOT touched. That bar is the one he
  /// asked for - the site's own bar, with every control the site gives it, in
  /// the site's order and the site's look - and the app neither hides it, draws
  /// over it, nor changes the spacing the page reserves for it. That spacing is
  /// the page's own, so the bar sits exactly where it sits on the site.
  static const String _hideCss =
      '#btnInstall,#install-icon,#instWrap,#instTip,#installBtn,'
      '#msUpd,#msupd-js,#swi,#swi-js,.esp-mobfull,'
      // Every install prompt a tool can raise: the cooling tool's welcome sheet
      // and its weekly reminder (#instW), the strip that carries the install
      // button (#swb, #swi), the site's own install notice (#ms-install-note)
      // and the version label that goes with them (#swv).
      '#instW,#instNote,#swb,#swu,#swv,#ms-install-note,'
      // The home control is the website's, not the app's: inside a tool the
      // way back to the hub is the app's own back, so the bar keeps the rest
      // and loses that one slot with no gap left behind. ESP has no home
      // control of its own. The doubled id is deliberate: the pages style
      // their own home button with a longer selector, and only a heavier one
      // wins without touching their rules.
      'html body #homeBtn#homeBtn,html body #btnHome#btnHome'
      '{display:none !important;}'
      // Screen only. The site prints its own heading - the AI page's title is
      // on the reference print - so the app must print it too; hiding it on
      // paper made the app's print differ from the site's.
      '@media screen{'
      '.esp-logo,.brand,.profile-pic,'
      'header.page-head,#pageTitle,#title,h1[data-i18n="title"]'
      '{display:none !important;}'
      '}'
      // Paper is narrower than the tool's board on purpose: the board is built
      // to scroll on screen, so it declares min-width: max-content and runs off
      // an A4 portrait page, which is what printed as overlapping columns. In
      // print it is allowed to shrink, with fixed columns and smaller type, so
      // every section and every column lands inside the page.
      '@media print{'
      // No paper size and no margin from the app: the page owns its own @page
      // rules, and the print dialog owns the rest. Adding one here made the
      // app's paper differ from the site's.
      // Shrink to the paper, do not force a layout: the tool's own columns
      // keep their proportions, they just fit whatever width the page is.
      '.esp-board,.esp-table{min-width:0 !important;width:100% !important;}'
      '.esp-board th,.esp-board td,.esp-table th,.esp-table td'
      '{padding:3px 2px !important;}'
      '.esp-board-wrap,.esp-scroll{max-height:none !important;'
      'overflow:visible !important;}'
      'table{max-width:100% !important;}'
      'body{overflow:visible !important;}'
      '}'
      // The install banner reserves its own height through --swh and the
      // swb-on class on <html>, so it is zeroed: no banner and no gap where
      // it used to be.
      'html{--swh:0px !important;}'
      'html.swb-on body{padding-bottom:0 !important;}';

  /// The same rules as a JavaScript string, for the script below.
  static String get _cssJs =>
      _hideCss.replaceAll(r'\\', r'\\\\').replaceAll("'", r"\'");

  static final String _hideChrome = '''
    (function () {
      // The rules above, put into the page before it paints, and put back if the
      // page rebuilds its head.
      var CSS = '${_cssJs}';
      function style() {
        var st = document.getElementById('ms-css');
        if (!st) {
          st = document.createElement('style');
          st.id = 'ms-css';
          st.textContent = CSS;
        }
        var h = document.head || document.documentElement;
        if (st.parentNode !== h) h.appendChild(st);
      }
      style();
      document.addEventListener('DOMContentLoaded', style);
      window.addEventListener('load', style);
      // The page's own back control leaves the tool: the site's bar keeps its
      // back button, and inside the app that button goes back to the hub.
      if (!window.__msBackWired) {
        window.__msBackWired = true;
        document.addEventListener('click', function (e) {
          var t = e.target && e.target.closest
            ? e.target.closest('.ios-back,#backBtn,#btnBack,a.back-btn')
            : null;
          if (!t) return;
          e.preventDefault();
          e.stopPropagation();
          try { window.flutter_inappwebview.callHandler('msBack'); } catch (err) {}
        }, true);
      }
    })();
  ''';

  /// Runs at document start, so a tool never flashes its banner or logo.
  static final UserScript hideChromeScript = UserScript(
    source: _hideChrome,
    injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
    forMainFrameOnly: true,
  );

  /// Ties the page's own light/dark switch to the app's theme, both ways.
  ///
  /// Every tool marks its theme on <html data-theme="dark"> (some also on
  /// <body>), so one observer covers them all: when the page changes it, the
  /// page tells Flutter; when Flutter changes it, __msApplyTheme presses the
  /// tool's own toggle button, so the page keeps its own state and its saved
  /// choice.
  static const String _themeJs = '''
    (function () {
      if (window.__msTheme) return;
      window.__msTheme = true;
      // One beat for the whole bar. Every marker below joins this list instead
      // of opening a timer of its own, so the page runs one interval and the
      // markers cannot drift apart or pile up on each other.
      var MS_TICKS = [];
      function msEvery(fn) { MS_TICKS.push(fn); }
      var BTN = '#themeBtn,#btnTheme,#themeToggle,.esp-themebtn';
      // The tools carry no light/dark button any more: the app owns the theme
      // and every tool follows it. The control is hidden, not deleted - the
      // page's own script still switches through it, which is what keeps each
      // tool's colours its own instead of a coat painted over them.
      try {
        var hide = document.createElement('style');
        hide.id = 'ms-no-theme-btn';
        // The home button goes too: it only navigates to the site's index,
        // which inside the app means the website opening in a tool window.
        // Every tool draws its own, so it is hidden here once instead of in
        // five files.
        hide.textContent = '#themeBtn,#btnTheme,#themeToggle,.theme-btn,' +
          '.theme-toggle,.esp-themebtn,#homeBtn,#btnHome,#appbar #btnHome,' +
          '.home-btn{display:none!important}' +
          // One bar, one set of controls: back, print, the guide and the
          // language all get the same box, the same icon size and the same
          // weight, so five tools stop looking like five products. The guide's
          // icon cannot escape its button any more either: the button keeps
          // its own overflow and the icon refuses to shrink.
          '#backBtn,#btnBack,.ios-back,.ab-back,' +
          '#printBtn,#btnPrint,' +
          '#guideBtn,#btnGuide,#videoBtn,#btnVideo,.vid-pill,' +
          '#langBtn,#btnLang,#langToggle,.lang-btn,.lang-toggle,.lg-pill{' +
          'display:inline-flex!important;align-items:center!important;' +
          'justify-content:center!important;gap:6px!important;' +
          'height:34px!important;min-height:34px!important;' +
          'padding:0 10px!important;border-radius:10px!important;' +
          'box-sizing:border-box!important;overflow:hidden!important;' +
          'white-space:nowrap!important;line-height:1!important;' +
          'font-size:12.5px!important;font-weight:700!important}' +
          // The way back carries its word, as the tools' own screens do:
          // a tile wide enough for the arrow and the label.
          '#backBtn,#btnBack,.back-btn,.ios-back,.ab-back{' +
          'padding:0 10px!important;width:auto!important;' +
          'min-width:34px!important}' +
          '#backBtn svg,#btnBack svg,.ios-back svg,.ab-back svg,' +
          '#printBtn svg,#btnPrint svg,' +
          '#guideBtn svg,#btnGuide svg,#videoBtn svg,#btnVideo svg,' +
          '#langBtn svg,#btnLang svg,#langToggle svg{' +
          'width:17px!important;height:17px!important;' +
          'flex:0 0 auto!important;display:block!important}' +
          // The back button is the arrow, nothing else: a word beside it is
          // what made the five bars read differently.
          '#backLabel{display:inline!important}' +
          // No refresh control in any bar: the tool reloads itself when it has
          // to, and the button only ever invited a half-typed form to be lost.
          // Written with two ids because the pages style their own controls
          // with an id and a class, which a bare id does not outrank.
          'html body #appbar #refreshBtn,html body #appbar #btnRefresh,' +
          'html body #appbar .refresh-btn,' +
          'html body #appbar #themeBtn,html body #appbar #btnTheme,' +
          'html body #appbar #themeToggle,html body #appbar .theme-btn,' +
          'html body #appbar .theme-toggle,html body #appbar .esp-themebtn,' +
          'html body #appbar #homeBtn#homeBtn,html body #appbar #btnHome#btnHome' +
          '{display:none!important}' +
          // ESP's reset is the only one drawn with its word beside the icon:
          // the rest of the bars show a tile, so the word goes and the icon
          // stays.
          'html body #appbar .ab-reset > span,' +
          'html body #appbar #abReset > span{display:none!important}' +
          '#abReset{padding:0!important;width:34px!important;' +
          'min-width:34px!important}' +
          // HAP's bar is a row of round tiles and its guide was the only pill
          // in it, with the video icon sitting inside the pill instead of in
          // the tile. Make it a tile like the rest.
          '#btnGuide,#lblGuide{box-shadow:none!important}' +
          '#btnGuide{width:33px!important;min-width:33px!important;' +
          'height:33px!important;min-height:33px!important;' +
          'padding:0!important;border-radius:17px!important}' +
          '#lblGuide{display:none!important}' +
          // ESP's legend: the two swatches are drawn side by side on the
          // phone, and the row is given the bar's height above it, so the
          // sky swatch of the computed cell is no longer under the bar.
          '.esp-toolbar{display:flex!important;flex-wrap:wrap!important;' +
          'align-items:center!important;gap:10px 16px!important;' +
          'overflow:visible!important;' +
          'margin:calc(var(--ab-h,42px) + 6px) 0 12px!important}' +
          '.esp-legend{display:flex!important;flex-direction:row!important;' +
          'flex-wrap:wrap!important;align-items:center!important;' +
          'gap:6px 18px!important;width:auto!important;padding:0!important;' +
          'overflow:visible!important;max-height:none!important}' +
          '.esp-legend > span{display:inline-flex!important;' +
          'align-items:center!important;gap:6px!important;' +
          'min-height:0!important;padding:0!important;border:0!important;' +
          'white-space:nowrap!important}' +
          '.esp-legend .esp-swatch{display:inline-block!important;' +
          'flex:0 0 16px!important;width:16px!important;height:16px!important;' +
          'border-radius:4px!important;visibility:visible!important}' +
          // The print tile in HAP's bar was the only one drawn with a ring.
          '#btnPrintBar{border:0!important;outline:0!important;' +
          'background:var(--fill)!important;box-shadow:none!important}' +
          // Same order in every bar: back, undo, redo, print on the left;
          // guide, refresh, language on the right. The tool that ordered them
          // differently was the only one that read differently.
          // Left to right inside the start group, whatever the page's own
          // direction is: in an Arabic page a right-to-left row put the back
          // arrow on the right, with the arrows the app adds sitting before
          // it. Read one way, from the left: back, undo, redo, print.
          // His rule for the way back, tied to the page's own direction: the
          // far left in an Arabic bar, the far right in an English one. The
          // bar itself mirrors with it, so the other controls keep their
          // places on the opposite side.
          'html[dir="rtl"] #appbar .ab-start{direction:ltr!important}' +
          'html:not([dir="rtl"]) #appbar .ab-start{direction:rtl!important}' +
          'html:not([dir="rtl"]) #appbar{flex-direction:row-reverse!important}' +
          '#appbar .ab-start > *{order:9}' +
          '#appbar .ab-start > #backBtn,#appbar .ab-start > #btnBack,' +
          '#appbar .ab-start > .back-btn,#appbar .ab-start > .ios-back{order:1}' +
          '#appbar .ab-start > .hist-undo,#appbar .ab-start > #undoBtn,' +
          '#appbar .ab-start > #btnUndo,#appbar .ab-start > #msUndo{order:2}' +
          '#appbar .ab-start > #printBtn,#appbar .ab-start > #btnPrint,' +
          '#appbar .ab-start > #btnPrintBar,#appbar .ab-start > #ms-print-button,' +
          '#appbar .ab-end > #printBtn,#appbar .ab-end > #btnPrint,' +
          '#appbar .ab-end > #btnPrintBar{order:4}' +
          '#appbar .ab-start > .hist-redo,#appbar .ab-start > #redoBtn,' +
          '#appbar .ab-start > #btnRedo,#appbar .ab-start > #msRedo{order:3}' +
          '#appbar .ab-start > #printBtn,#appbar .ab-start > #btnPrint,' +
          '#appbar .ab-start > #btnPrintBar{order:4}' +
          '#appbar .ab-end > *{order:9}' +
          '#appbar .ab-end > #guideBtn,#appbar .ab-end > #btnGuide,' +
          '#appbar .ab-end > #videoBtn,#appbar .ab-end > .guide-btn,' +
          '#appbar .ab-end > .vid-pill{order:5}' +
          '#appbar .ab-end > #langBtn,#appbar .ab-end > #btnLang,' +
          '#appbar .ab-end > #langToggle,#appbar .ab-end > .lang-btn,' +
          '#appbar .ab-end > .lg-pill{order:6}' +
          // The bar sits as wide as its buttons: the two groups next to each
          // other instead of pinned to the far corners with a gap between.
          '#appbar{justify-content:center!important;gap:10px!important}' +
          // HAP's own tile rule is important and sits later in the page, so
          // this style block is moved to the end of the body to win.
          'html body #appbar .bar-tile,html body #appbar .hist-btn,' +
          'html body #appbar .back-btn,html body #appbar .lang-btn,' +
          'html body #appbar .guide-btn,html body #appbar .refresh-btn,' +
          'html body #appbar .cbtn,html body #appbar .ab-item,' +
          'html body #appbar #msUndo,html body #appbar #msRedo,' +
          'html body #appbar #btnRefresh,html body #appbar .refresh-btn,' +
          'html body #appbar .ab-round{' +
          'width:34px!important;min-width:34px!important;' +
          'height:34px!important;min-height:34px!important;' +
          'border-radius:10px!important;padding:0!important;' +
          'display:inline-flex!important;align-items:center!important;' +
          'justify-content:center!important;flex:none!important;' +
          'box-shadow:none!important;' +
          // One tile for every control, so the bar reads as one row of the
          // same thing instead of two tinted buttons among five bare icons.
          'background:var(--fill,rgba(120,120,128,.12))!important;' +
          'border:0!important;color:inherit!important}' +
          'html body #appbar .bar-tile svg,html body #appbar .hist-btn svg,' +
          'html body #appbar .back-btn svg,html body #appbar .lang-btn svg,' +
          'html body #appbar .guide-btn svg,html body #appbar .refresh-btn svg,' +
          'html body #appbar .ms-ur svg,' +
          'html body #appbar .cbtn svg,html body #appbar .ab-item svg{' +
          'width:17px!important;height:17px!important}' +
          'html body #appbar .bar-tile > span,' +
          'html body #appbar .guide-btn > span,' +
          'html body #appbar .lang-btn > span{display:none!important}';
        (document.head || document.documentElement).appendChild(hide);
      } catch (e) {}
      // Hiding by selector alone loses to a tool's own !important rule, so
      // the theme and home buttons are also switched off on the element
      // itself: an inline important beats any stylesheet.
      try {
        var GONE = '#themeBtn,#btnTheme,#themeToggle,.theme-btn,.theme-toggle,' +
          '.esp-themebtn,#homeBtn,#btnHome,.home-btn';
        function gone() {
          var list = document.querySelectorAll(GONE);
          for (var i = 0; i < list.length; i++) {
            list[i].style.setProperty('display', 'none', 'important');
            list[i].setAttribute('aria-hidden', 'true');
          }
        }
        // Same box for every bar control in every tool. HAP draws its bar as
        // round tiles and the rest as rounded squares; the page's own rules
        // are important, so the box is set on the element itself.
        var TILES = '#appbar .bar-tile,#appbar .cbtn,#appbar .ab-round,' +
          '#appbar .ab-pill,#appbar .hist-btn,#appbar .back-btn,' +
          '#appbar .lang-btn,#appbar .guide-btn,#appbar .refresh-btn,' +
          '#appbar .ab-item,#appbar #ms-print-button,#appbar .lg-pill,' +
          '#appbar .vid-pill,#appbar .ab-reset';
        function tiles() {
          var list = document.querySelectorAll(TILES);
          for (var i = 0; i < list.length; i++) {
            var el = list[i];
            var hasText = (el.textContent || '').trim().length > 0 &&
              !el.querySelector('span:empty');
            el.style.setProperty('width', hasText ? 'auto' : '34px', 'important');
            el.style.setProperty('min-width', hasText ? '0' : '34px', 'important');
            el.style.setProperty('height', '34px', 'important');
            el.style.setProperty('min-height', '34px', 'important');
            el.style.setProperty('border-radius', '10px', 'important');
            el.style.setProperty('padding', hasText ? '0 10px' : '0', 'important');
            var svg = el.querySelector('svg');
            if (svg) {
              svg.style.setProperty('width', '17px', 'important');
              svg.style.setProperty('height', '17px', 'important');
            }
          }
        }
        function chrome() {
          gone();
          tiles();
          try {
            if (hide.parentNode !== document.body && document.body) {
              document.body.appendChild(hide);
            }
          } catch (e) {}
        }
        document.addEventListener('DOMContentLoaded', chrome);
        window.addEventListener('load', chrome);
        msEvery(chrome);
      } catch (e) {}
      // The two arrows: a tool that draws its own undo/redo keeps it, and a
      // tool without one gets the same pair here, disabled until something
      // is actually changed. Every value a tool holds is typed into a field,
      // so the history is field by field: what it was, what it became.
      try {
        var NATIVE = '.hist-undo,#undoBtn,#btnUndo';
        var U = [], R = [], busy = false;
        function btn(id, label, d) {
          var b = document.createElement('button');
          b.type = 'button';
          b.id = id;
          b.className = 'bar-tile ms-ur';
          b.setAttribute('aria-label', label);
          b.title = label;
          b.innerHTML = '<svg viewBox="0 0 24 24" fill="none" ' +
            'stroke="currentColor" stroke-width="2" stroke-linecap="round" ' +
            'stroke-linejoin="round"><path d="' + d + '"/></svg>';
          return b;
        }
        function sync() {
          var u = document.getElementById('msUndo');
          var r = document.getElementById('msRedo');
          if (u) {
            u.disabled = !U.length;
            u.style.setProperty('opacity', U.length ? '1' : '.45', 'important');
          }
          if (r) {
            r.disabled = !R.length;
            r.style.setProperty('opacity', R.length ? '1' : '.45', 'important');
          }
        }
        function fire(el) {
          busy = true;
          try {
            el.dispatchEvent(new Event('input', {bubbles: true}));
            el.dispatchEvent(new Event('change', {bubbles: true}));
          } catch (e) {}
          busy = false;
        }
        function record(e) {
          var el = e.target;
          if (busy || !el || !('value' in el)) return;
          var from = el.__msFrom === undefined ? el.defaultValue : el.__msFrom;
          if (from === el.value) return;
          U.push({el: el, from: from, to: el.value});
          if (U.length > 120) U.shift();
          R.length = 0;
          el.__msFrom = el.value;
          sync();
        }
        function undo() {
          var step = U.pop();
          if (!step) return;
          R.push(step);
          busy = true;
          step.el.value = step.from;
          step.el.__msFrom = step.from;
          busy = false;
          fire(step.el);
          sync();
        }
        function redo() {
          var step = R.pop();
          if (!step) return;
          U.push(step);
          busy = true;
          step.el.value = step.to;
          step.el.__msFrom = step.to;
          busy = false;
          fire(step.el);
          sync();
        }
        // The pair the page draws itself, however it names it: HAP builds
        // its own two after the page loads, so a bar that already had the
        // app's pair ended up with both, side by side.
        function nativePair() {
          return document.querySelector(
            '.hist-undo,.hist-redo,#undoBtn,#btnUndo,#redoBtn,#btnRedo');
        }
        function dropOurs() {
          var u = document.getElementById('msUndo');
          var r = document.getElementById('msRedo');
          if (u && u.parentNode) u.parentNode.removeChild(u);
          if (r && r.parentNode) r.parentNode.removeChild(r);
        }
        function install() {
          if (nativePair()) {
            dropOurs();
            return;
          }
          if (document.getElementById('msUndo')) return;
          var host = document.querySelector('#appbar .ab-start') ||
            document.querySelector('#appbar') || document.querySelector('header');
          if (!host) return;
          var u = btn('msUndo', 'تراجع',
            'M9.5 14.5L4 9l5.5-5.5M4 9h10.2a5.8 5.8 0 0 1 0 11.6H9.4');
          var r = btn('msRedo', 'إعادة',
            'M14.5 14.5L20 9l-5.5-5.5M20 9H9.8a5.8 5.8 0 0 0 0 11.6h4.8');
          u.addEventListener('click', undo);
          r.addEventListener('click', redo);
          var anchor = host.querySelector('#backBtn,#btnBack,.back-btn');
          if (anchor && anchor.parentNode === host) {
            host.insertBefore(u, anchor.nextSibling);
            host.insertBefore(r, u.nextSibling);
          } else {
            host.appendChild(u);
            host.appendChild(r);
          }
          sync();
        }
        // The keyboard, in every tool: Ctrl+Z back, Ctrl+Y forward, and
        // Ctrl+Shift+Z forward as well. A tool that already handles the key
        // itself calls preventDefault, and then nothing happens here - so
        // the shortcut never runs twice.
        document.addEventListener('keydown', function (e) {
          var k = (e.key || '').toLowerCase();
          if (!(e.ctrlKey || e.metaKey) || e.altKey) return;
          var isUndo = k === 'z' && !e.shiftKey;
          var isRedo = k === 'y' || (k === 'z' && e.shiftKey);
          if (!isUndo && !isRedo) return;
          // Bubble phase, not capture: a tool that handles the key itself
          // has already called preventDefault by now, and this stays out of
          // its way. Otherwise the browser's own character-by-character
          // undo is stopped before it runs, so the shortcut does one thing
          // only - the same thing the arrow does.
          if (e.defaultPrevented) return;
          var sel = isUndo
            ? '#msUndo,#btnUndo,#undoBtn,.hist-undo'
            : '#msRedo,#btnRedo,#redoBtn,.hist-redo';
          var b = document.querySelector(sel);
          if (!b || b.disabled) return;
          try { e.preventDefault(); } catch (err) {}
          b.click();
        }, false);
        document.addEventListener('input', record, true);
        document.addEventListener('change', record, true);
        document.addEventListener('DOMContentLoaded', install);
        window.addEventListener('load', install);
        msEvery(install);
      } catch (e) {}
      // The language control is the same control in every tool now: the
      // translate mark and the other language's name, like the converter
      // page. Tools draw it as a globe with a bare "EN".
      try {
        var LANG = '#langBtn,#btnLang,#langToggle,.lang-btn,.lang-toggle,' +
          '.lg-pill';
        var MARK = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
          'stroke-width="2" stroke-linecap="round" stroke-linejoin="round" ' +
          'aria-hidden="true"><path d="M4 5h9M8.5 5V3M11 5c0 4.2-2.9 7.7-7 9"/>' +
          '<path d="M6.5 8.5c1 2.6 3.1 4.6 5.7 5.5"/>' +
          '<path d="M13.5 21l4-10 4 10M15 17.6h5"/></svg>';
        var NAMES = {'EN': 'English', 'en': 'English', 'AR': 'العربية',
          'ar': 'العربية', 'ع': 'العربية', 'عربي': 'العربية'};
        function langMark() {
          // HAP keeps two copies of the button and moves one into the bar, so
          // every match is marked, not only the first.
          var list = document.querySelectorAll(LANG);
          for (var k = 0; k < list.length; k++) {
            var b = list[k];
            var svg = b.querySelector('svg');
            if (svg && !svg.getAttribute('data-ms-lang')) {
              var box = document.createElement('span');
              box.innerHTML = MARK;
              var fresh = box.firstChild;
              fresh.setAttribute('data-ms-lang', '1');
              svg.parentNode.replaceChild(fresh, svg);
            }
            var span = b.querySelector('#langLabel,.lang-label,#langLbl,span');
            if (!span) continue;
            var t = (span.textContent || '').trim();
            if (NAMES[t] && NAMES[t] !== t) span.textContent = NAMES[t];
          }
        }
        // The guide control is one icon in every tool. ESP draws its own
        // video mark, so it is swapped for the camera the rest use, once.
        var GUIDE = '#btnGuide,#guideBtn,#btnVideo,#videoBtn,.vid-pill';
        var CAM = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
          'stroke-width="2" stroke-linecap="round" stroke-linejoin="round" ' +
          'aria-hidden="true"><rect x="2.5" y="6" width="13" height="12" ' +
          'rx="2.5"/><path d="M15.5 10.2l6-3.2v10l-6-3.2"/></svg>';
        // The print control is one icon in every tool: ESP's bar script draws
        // its own, and the rest draw a printer already.
        var PRINT = '#printBtn,#btnPrint,#btnPrintBar,#ms-print-button';
        var PRN = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
          'stroke-width="2" stroke-linecap="round" stroke-linejoin="round" ' +
          'aria-hidden="true"><path d="M7 8.2V3.5h10v4.7"/>' +
          '<path d="M7 18H5a2 2 0 0 1-2-2v-4.7a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2' +
          'V16a2 2 0 0 1-2 2h-2"/><rect x="7" y="14.2" width="10" height="6.3" ' +
          'rx="1.2"/></svg>';
        function printMark() {
          var list = document.querySelectorAll(PRINT);
          for (var k = 0; k < list.length; k++) {
            var b = list[k];
            var svg = b.querySelector('svg');
            if (!svg || svg.getAttribute('data-ms-print')) continue;
            var box = document.createElement('span');
            box.innerHTML = PRN;
            var fresh = box.firstChild;
            fresh.setAttribute('data-ms-print', '1');
            svg.parentNode.replaceChild(fresh, svg);
          }
        }
        function guideMark() {
          var list = document.querySelectorAll(GUIDE);
          for (var k = 0; k < list.length; k++) {
            var b = list[k];
            var svg = b.querySelector('svg');
            if (!svg || svg.getAttribute('data-ms-guide')) continue;
            var box = document.createElement('span');
            box.innerHTML = CAM;
            var fresh = box.firstChild;
            fresh.setAttribute('data-ms-guide', '1');
            svg.parentNode.replaceChild(fresh, svg);
          }
        }
        document.addEventListener('DOMContentLoaded', langMark);
        window.addEventListener('load', langMark);
        document.addEventListener('DOMContentLoaded', guideMark);
        window.addEventListener('load', guideMark);
        msEvery(guideMark);
        // The two history arrows and the back chevron are drawn by the page in
        // some tools and by the app in others; they are the same drawing
        // everywhere now, so a bar reads as one bar whichever tool is open.
        var ARROWS = [
          ['#undoBtn,#btnUndo,.hist-undo,#msUndo',
            'M9.5 14.5L4 9l5.5-5.5M4 9h10.2a5.8 5.8 0 0 1 0 11.6H9.4'],
          ['#redoBtn,#btnRedo,.hist-redo,#msRedo',
            'M14.5 14.5L20 9l-5.5-5.5M20 9H9.8a5.8 5.8 0 0 0 0 11.6h4.8']
        ];
        var CHEV = 'M15 18l-6-6 6-6';
        function svgFor(d) {
          return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
            'stroke-width="2" stroke-linecap="round" stroke-linejoin="round" ' +
            'aria-hidden="true"><path d="' + d + '"/></svg>';
        }
        // Every back control in every tool carries the same word: «Back».
        // A page that writes its own word - the AI tool says «رجوع» - has it
        // replaced, and a page that draws the arrow alone gets it added, so
        // the bar reads the same in Arabic and in English.
        function backWord() {
          var list = document.querySelectorAll(
            '#backBtn,#btnBack,.back-btn,.ios-back,.ab-back');
          for (var k = 0; k < list.length; k++) {
            var b = list[k];
            var span = b.querySelector('.ms-back-word');
            if (!span) {
              span = document.createElement('span');
              span.className = 'ms-back-word';
              b.appendChild(span);
            }
            if (span.textContent !== 'Back') span.textContent = 'Back';
            // The page's own word is taken out of the way, not skipped: the
            // arrow and «Back» are the whole control.
            var kids = b.childNodes;
            for (var j = 0; j < kids.length; j++) {
              var node = kids[j];
              if (node === span) continue;
              if (node.nodeType === 3) {
                if ((node.textContent || '').trim().length > 0) {
                  node.textContent = '';
                }
                continue;
              }
              if (node.nodeType !== 1) continue;
              if (node.querySelector && node.querySelector('svg')) continue;
              if (node.classList && node.classList.contains('ab-chev')) continue;
              if ((node.textContent || '').trim().length === 0) continue;
              node.style.setProperty('display', 'none', 'important');
            }
          }
        }
        document.addEventListener('DOMContentLoaded', backWord);
        window.addEventListener('load', backWord);
        msEvery(backWord);
        function markIcons() {
          for (var a = 0; a < ARROWS.length; a++) {
            var list = document.querySelectorAll(ARROWS[a][0]);
            for (var k = 0; k < list.length; k++) {
              var b = list[k];
              if (b.getAttribute('data-ms-arrow')) continue;
              var svg = b.querySelector('svg');
              if (!svg) continue;
              var box = document.createElement('span');
              box.innerHTML = svgFor(ARROWS[a][1]);
              var fresh = box.firstChild;
              fresh.setAttribute('data-ms-arrow', '1');
              svg.parentNode.replaceChild(fresh, svg);
              b.setAttribute('data-ms-arrow', '1');
            }
          }
          var backs = document.querySelectorAll(
            '#backBtn,#btnBack,.back-btn,.ios-back,.ab-back');
          for (var j = 0; j < backs.length; j++) {
            var back = backs[j];
            if (back.getAttribute('data-ms-chev')) continue;
            var c = back.querySelector('.ab-chev');
            if (!c) continue;
            var b2 = document.createElement('span');
            b2.innerHTML = svgFor(CHEV);
            var f2 = b2.firstChild;
            f2.setAttribute('class', 'ab-chev');
            f2.setAttribute('data-ms-chev', '1');
            c.parentNode.replaceChild(f2, c);
            back.setAttribute('data-ms-chev', '1');
          }
        }
        document.addEventListener('DOMContentLoaded', markIcons);
        window.addEventListener('load', markIcons);
        msEvery(markIcons);
        document.addEventListener('DOMContentLoaded', printMark);
        window.addEventListener('load', printMark);
        msEvery(printMark);
        document.addEventListener('click', function (e) {
          if (e.target && e.target.closest && e.target.closest(LANG)) {
            setTimeout(langMark, 30);
            setTimeout(langMark, 250);
          }
        }, true);
        msEvery(langMark);
      } catch (e) {}
      // Where a tool writes its theme, in the order tools actually do it: the
      // page element first, then the wrapper the ESP page themes itself
      // (.esp-root[data-theme]), then a class, and only as a last resort the
      // background colour. Reading the wrong element is what makes a working
      // button look dead: the app would see "no change" and flip it again.
      function attrDark(el) {
        if (!el || !el.getAttribute) return null;
        var v = (el.getAttribute('data-theme') || '').toLowerCase();
        if (v === 'dark') return true;
        if (v === 'light') return false;
        return null;
      }
      function isDark() {
        var d = document.documentElement;
        var b = document.body;
        var v = attrDark(d);
        if (v !== null) return v;
        v = attrDark(b);
        if (v !== null) return v;
        var roots = document.querySelectorAll('[data-theme]');
        for (var i = 0; i < roots.length; i++) {
          v = attrDark(roots[i]);
          if (v !== null) return v;
        }
var cls = ((d.className || '') + ' ' + ((b && b.className) || '')).toLowerCase();
        if (/dark/.test(cls)) return true;
        if (/light/.test(cls)) return false;
        var bg = getComputedStyle(b || d).backgroundColor || '';
        var m = bg.match(/rgba?\\((\\d+),\\s*(\\d+),\\s*(\\d+)(?:,\\s*([\\d.]+))?/);
        if (m && (m.length < 5 || m[4] === undefined || +m[4] > 0.2)) {
          return (0.299 * +m[1] + 0.587 * +m[2] + 0.114 * +m[3]) < 128;
        }
        return !!(window.matchMedia && matchMedia('(prefers-color-scheme: dark)').matches);
      }
      function report() {
        var br = window.flutter_inappwebview;
        if (br && br.callHandler) {
          try { br.callHandler('msTheme', isDark()); } catch (e) {}
        }
      }
      // The ESP page's own light/dark button changes nothing when it is
      // tapped - in a plain browser as well as inside the app - so the app
      // finishes the job for it: if the page has not changed a moment after
      // the tap, the theme is flipped here instead. The check comes first, so
      // a page that does work is never toggled twice.
      function paint(dark) {
        var v = dark ? 'dark' : 'light';
        document.documentElement.setAttribute('data-theme', v);
        var roots = document.querySelectorAll('.esp-root');
        for (var i = 0; i < roots.length; i++) roots[i].setAttribute('data-theme', v);
        // The page's own choice is written too, so its next visit starts in
        // the theme that was last on screen, not the one it had before.
        try { localStorage.setItem('esp-theme', v); } catch (e) {}
        report();
      }
      document.addEventListener('click', function (e) {
        var btn = e.target && e.target.closest ? e.target.closest('.esp-themebtn') : null;
        if (!btn) return;
        var before = isDark();
        setTimeout(function () {
          // The page had its turn. If the screen did not follow the finger -
          // the page's own script did not run, or it wrote its theme where
          // nothing reads it - the app sets it here, so the button is never
          // dead. Whichever way it went, the app remembers it as the choice,
          // so a later load event cannot undo the tap.
          if (isDark() === before) paint(!before);
          DESIRED = isDark();
          report();
        }, 90);
      }, true);

      // The theme the app wants. A tool page that restores its own saved
      // theme after the app has spoken (the ESP page does it on pageshow) is
      // put back to the app's theme when it says it is ready, not on a timer.
      var DESIRED = null;
      function apply(dark) {
        if (isDark() === !!dark) return;
        var btn = document.querySelector(BTN);
        if (btn) {
          btn.click();
          // Same rule as the tap: if the page's own control does nothing,
          // the app sets the theme itself.
          setTimeout(function () {
            if (isDark() !== !!dark) paint(!!dark);
          }, 80);
        } else {
          paint(!!dark);
        }
      }
      window.__msApplyTheme = function (dark) {
        DESIRED = !!dark;
        apply(dark);
      };
      function settle() {
        if (DESIRED === null) return;
        apply(DESIRED);
      }
      var mo = new MutationObserver(report);
      mo.observe(document.documentElement, {attributes: true, attributeFilter: ['data-theme', 'class']});
      document.addEventListener('DOMContentLoaded', function () {
        if (document.body) {
          mo.observe(document.body, {attributes: true, attributeFilter: ['data-theme', 'class']});
        }
        report();
        settle();
      });
      window.addEventListener('load', function () { report(); settle(); });
      window.addEventListener('pageshow', settle);
      // Tools flip their theme in more than one way, so the app is told on a
      // short beat as well as on every mutation.
      msEvery(report);
      // The single timer that runs all of them. 900ms is quick enough that a
      // bar built after the page settles is marked at once, and slow enough
      // that a tool sitting still costs nothing.
      setInterval(function () {
        for (var i = 0; i < MS_TICKS.length; i++) {
          try { MS_TICKS[i](); } catch (e) {}
        }
      }, 900);
    })();
  ''';

  static final UserScript themeScript = UserScript(
    source: _themeJs,
    injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
    forMainFrameOnly: true,
  );

  /// Sends the app's theme down to the page.
  void _pushTheme() {
    final controller = _controller;
    if (controller == null) return;
    controller.evaluateJavascript(
      source:
          'window.__msApplyTheme && window.__msApplyTheme(${appDark.value})',
    );
  }

  @override
  void dispose() {
    _stuck?.cancel();
    appDark.removeListener(_pushTheme);
    super.dispose();
  }

  Future<WebResourceResponse?> _serve(WebResourceRequest request) async {
    final assetPath = ToolWebViewPage.assetPathFor(widget.toolId, request.url);
    if (assetPath == null) return null;
    try {
      final data = await rootBundle.load(assetPath);
      final bytes = data.buffer.asUint8List();
      return WebResourceResponse(
        contentType: _contentType(assetPath),
        // A tool page inside the app is already below the status bar (the
        // webview sits in a SafeArea), so `viewport-fit=cover` makes the page
        // add that height a second time: a band of empty white above its bar.
        // The page keeps the meta for the browser, and the app takes the cover
        // out as it hands the file over.
        data: assetPath.endsWith('.html')
            ? Uint8List.fromList(
                utf8.encode(stripViewportCover(utf8.decode(bytes))))
            : bytes,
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
    final s = S(AppScope.of(context).ar);
    final dark = Theme.of(context).brightness == Brightness.dark;
    // No app bar: the tool page carries its own header, and two headers
    // stacked on top of each other was the thing he asked to stop. The strip
    // behind the status bar takes the header's own colour so the two read as
    // one surface.
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF1C1C1E) : Colors.white,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            if (_serverReady)
              InAppWebView(
                webViewEnvironment: _environment,
                initialUrlRequest: URLRequest(
                  url: WebUri(_onWindows
                      ? ToolServer.startUri(widget.toolId).toString()
                      : ToolWebViewPage.startUri(widget.toolId).toString()),
                ),
                initialSettings: InAppWebViewSettings(
                  javaScriptEnabled: true,
                  domStorageEnabled: true,
                  databaseEnabled: true,
                  useShouldInterceptRequest: !_onWindows,
                  transparentBackground: false,
                  supportZoom: false,
                  useWideViewPort: false,
                  loadWithOverviewMode: false,
                  allowFileAccess: false,
                  allowFileAccessFromFileURLs: false,
                  allowUniversalAccessFromFileURLs: false,
                  mediaPlaybackRequiresUserGesture: true,
                  useOnDownloadStart: true,
                ),
                initialUserScripts: UnmodifiableListView<UserScript>(
                  [
                    // Windows prints through WebView2 itself; Android needs the
                    // app's print service, so there the page's print is taken.
                    ToolTransfer.userScript(interceptPrint: !_onWindows),
                    hideChromeScript,
                    themeScript,
                    if (toolVideoJs(widget.toolId) case final String js)
                      UserScript(
                        source: js,
                        injectionTime:
                            UserScriptInjectionTime.AT_DOCUMENT_START,
                        forMainFrameOnly: true,
                      ),
                  ],
                ),
                // Windows is served by ToolServer instead; the plugin there does
                // not intercept, which is why the tools never opened.
                shouldInterceptRequest: _onWindows
                    ? null
                    : (controller, request) async => _serve(request),
                onWebViewCreated: (controller) {
                  _controller = controller;
                  ToolTransfer.attach(
                    controller,
                    s: s,
                    onMessage: _say,
                  );
                  controller.addJavaScriptHandler(
                    handlerName: 'msFav',
                    callback: (args) async {
                      if (!mounted) return null;
                      await AppScope.of(context).toggleFavorite(widget.toolId);
                      await _pushFav();
                      return null;
                    },
                  );
                  controller.addJavaScriptHandler(
                    handlerName: 'msBack',
                    callback: (args) async {
                      // The tool's back control used to close the whole tool
                      // even when it had moved to a page inside itself. It now
                      // steps back one page there, and only the first page of
                      // the tool leaves it.
                      try {
                        if (await controller.canGoBack()) {
                          await controller.goBack();
                          return null;
                        }
                      } catch (_) {}
                      if (mounted) Navigator.of(context).maybePop();
                      return null;
                    },
                  );
                  // Home leaves the tool entirely and goes back to the hub, which
                  // is the app's own home; there is no site home inside the app.
                  controller.addJavaScriptHandler(
                    handlerName: 'msHome',
                    callback: (args) {
                      if (!mounted) return null;
                      Navigator.of(context).popUntil((route) => route.isFirst);
                      return null;
                    },
                  );
                  controller.addJavaScriptHandler(
                    handlerName: 'msTheme',
                    callback: (args) {
                      final dark = args.isNotEmpty && args.first == true;
                      toolDark.value = dark;
                      return null;
                    },
                  );
                  appDark.addListener(_pushTheme);
                  _pushTheme();
                },
                onDownloadStartRequest: (controller, request) async {
                  final url = request.url.toString();
                  // A file the page built itself is handed over by the script.
                  if (url.startsWith('blob:') || url.startsWith('data:'))
                    return;
                  await ToolTransfer.downloadUrl(
                    url,
                    suggested: request.suggestedFilename,
                    mime: request.mimeType,
                    s: s,
                    onMessage: _say,
                  );
                },
                onLoadStop: (controller, url) async {
                  _stuck?.cancel();
                  // The page is in; anything that fails while decorating it must
                  // not keep the app on the loading card over a page that did
                  // load (this is what hid every tool on Windows).
                  try {
                    await controller.evaluateJavascript(source: _hideChrome);
                  } catch (_) {}
                  try {
                    _pushTheme();
                  } catch (_) {}
                  try {
                    await _pushFav();
                  } catch (_) {}
                  if (mounted) setState(() => _loading = false);
                },
                onProgressChanged: (controller, progress) {
                  // A second way out of the spinner, for a webview whose load-stop
                  // callback never arrives.
                  if (progress >= 100 && mounted && _loading) {
                    _stuck?.cancel();
                    setState(() => _loading = false);
                  }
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
              _LoadingCard(title: widget.title, toolId: widget.toolId)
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
                          final controller = _controller;
                          setState(() {
                            _error = null;
                            _loading = true;
                          });
                          // The same deadline as the first load. The retry used
                          // to set the spinner and ask the webview to reload, and
                          // a reload that reported nothing left it spinning for
                          // ever; now it ends in this card again.
                          _stuck?.cancel();
                          _stuck = Timer(const Duration(seconds: 20), () {
                            if (!mounted || !_loading) return;
                            setState(() {
                              _loading = false;
                              _error = _onWindows
                                  ? '${s.pageNotOpeningAfter('20')}\n'
                                      '${ToolServer.startUri(widget.toolId)}'
                                  : s.pageNotOpening;
                            });
                          });
                          if (controller == null) {
                            // Nothing to reload: say so instead of waiting.
                            _stuck?.cancel();
                            setState(() {
                              _loading = false;
                              _error = s.pageNotOpening;
                            });
                            return;
                          }
                          controller.reload();
                        },
                        child: Text(s.confirm),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shown while a tool page is coming up: the tool's own name and icon,
/// never a bare spinner on a black screen.
class _LoadingCard extends StatelessWidget {
  const _LoadingCard({required this.title, required this.toolId});

  final String title;
  final String toolId;

  String get _icon {
    switch (toolId) {
      case 'esp-pwa':
        return 'assets/icon_esp.png';
      case 'hap-loads':
        return 'assets/icon_hap.png';
      case 'cooling-loads':
        return 'assets/icon_cooling.png';
      case 'sprinkler':
        return 'assets/icon_sprinkler.png';
      case 'ai':
        return 'assets/icon_ai.png';
      case 'unit-converter':
        return 'assets/icon_unit.png';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors(Theme.of(context).brightness == Brightness.dark);
    final icon = _icon;
    return Container(
      color: c.page,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child:
                  Image.asset(icon, width: 56, height: 56, fit: BoxFit.cover),
            )
          else
            Icon(Icons.handyman_rounded, size: 40, color: c.secondary),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: c.text,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
          ),
        ],
      ),
    );
  }
}

/// A page's HTML with `viewport-fit=cover` taken out of its viewport meta.
///
/// The app puts the webview inside a SafeArea, so the status bar is already
/// excluded once. With cover, `env(safe-area-inset-top)` reports that height
/// again and every tool that pads its bar by it draws a band of empty white at
/// the top of the screen.
String stripViewportCover(String html) => html
    .replaceAll(', viewport-fit=cover', '')
    .replaceAll(',viewport-fit=cover', '')
    .replaceAll(' viewport-fit=cover', '');

/// The script the app injects into every tool page, as text, so a test can
/// read the rules it applies without a webview.
@visibleForTesting
String get toolThemeScript => _ToolWebViewPageState._themeJs;
