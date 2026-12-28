import 'dart:convert';

/// The walkthrough videos are not shipped inside the app. Each tool's own video
/// button plays the file from his site, streamed (the webview asks for byte
/// ranges as it plays); with no connection a plain message says so.
///
/// To add a tool's video: upload it to the tool's folder on the site and add
/// its line here.
const String kToolVideoBase =
    'https://engmshabankfs-create.github.io/M.Shaban/calculators';

const Map<String, String> kToolVideos = {
  'esp-pwa': '$kToolVideoBase/esp-pwa/walkthrough.mp4',
  'sprinkler': '$kToolVideoBase/sprinkler/usage-guide.mp4',
  'hap-loads': '$kToolVideoBase/hap-loads/usage-guide.mp4',
  'cooling-loads': '$kToolVideoBase/cooling-loads/usage-guide.mp4',
};

/// The script for one tool's page, or null when that tool has no video.
String? toolVideoJs(String toolId) {
  final url = kToolVideos[toolId];
  if (url == null) return null;
  // The cooling page has a button but no player of its own yet, so the app
  // answers that button itself.
  final ownButton = toolId == 'cooling-loads' ? '#videoBtn' : '';
  return '($_js)(${jsonEncode(url)}, ${jsonEncode(ownButton)});';
}

const String _js = r'''
function (URL_, OWN) {
  if (window.__msVideo) return;
  window.__msVideo = true;
  var FILE = /(walkthrough|usage-guide)\.mp4($|\?|#)/;

  function ar() {
    var h = document.documentElement;
    return (h.getAttribute('lang') || '').toLowerCase().indexOf('ar') === 0 ||
        h.getAttribute('dir') === 'rtl';
  }
  var TEXT = {
    offline: ['الفيديو محتاج اتصال بالإنترنت.', 'اتأكد من النت وجرّب تاني.',
      'The video needs an internet connection.', 'Check your connection and try again.'],
    missing: ['فيديو الشرح لسه مش متاح.', 'هيتضاف قريب.',
      'The walkthrough video is not available yet.', 'It will be added soon.'],
    failed: ['الفيديو ما اشتغلش.', 'جرّب تاني بعد شوية.',
      'The video did not play.', 'Try again in a moment.'],
    retry: ['جرّب تاني', 'Try again']
  };

  // A player the page builds still names the file beside the page; that file
  // is not in the app, so it is pointed at the site.
  function point(v) {
    var src = v.getAttribute('src');
    if (!src || src === URL_ || !FILE.test(src)) return;
    clear(v);
    v.setAttribute('src', URL_);
    if (navigator.onLine === false) show(v, 'offline');
  }

  function clear(v) {
    if (v.__msBox) {
      v.__msBox.remove();
      v.__msBox = null;
      v.style.display = '';
    }
  }

  function show(v, kind) {
    clear(v);
    var a = ar(), t = TEXT[kind];
    var box = document.createElement('div');
    box.className = 'ms-video-msg';
    box.setAttribute('role', 'alert');
    box.setAttribute('dir', a ? 'rtl' : 'ltr');
    box.style.cssText = 'box-sizing:border-box;width:100%;min-height:180px;' +
        'display:flex;flex-direction:column;align-items:center;' +
        'justify-content:center;gap:8px;padding:18px;border-radius:12px;' +
        'background:#1c1c1e;color:#fff;text-align:center;' +
        'font:600 14px/1.6 system-ui,"Segoe UI",Tahoma,sans-serif';
    var one = document.createElement('div');
    one.textContent = t[a ? 0 : 2];
    var two = document.createElement('div');
    two.textContent = t[a ? 1 : 3];
    two.style.cssText = 'font-weight:400;font-size:12.5px;opacity:.75';
    var again = document.createElement('button');
    again.type = 'button';
    again.textContent = TEXT.retry[a ? 0 : 1];
    again.style.cssText = 'margin-top:6px;border:0;border-radius:999px;' +
        'padding:8px 18px;background:#0a84ff;color:#fff;' +
        'font:700 13px system-ui,"Segoe UI",Tahoma,sans-serif;cursor:pointer';
    again.addEventListener('click', function (e) {
      e.stopPropagation();
      clear(v);
      v.load();
      var p = v.play();
      if (p && p.catch) p.catch(function () {});
    });
    box.appendChild(one);
    box.appendChild(two);
    box.appendChild(again);
    v.parentNode.insertBefore(box, v);
    v.style.display = 'none';
    v.__msBox = box;
  }

  // Why it failed: no connection, or the file is not on the site.
  function failed(v) {
    if (navigator.onLine === false) return show(v, 'offline');
    fetch(URL_, {method: 'HEAD', cache: 'no-store'}).then(function (r) {
      if (v.getAttribute('src') !== URL_) return;
      show(v, r.status === 404 ? 'missing' : 'failed');
    }, function () {
      if (v.getAttribute('src') !== URL_) return;
      show(v, 'offline');
    });
  }

  function isOurs(v) {
    return v && v.tagName === 'VIDEO' && v.getAttribute('src') === URL_;
  }
  // Heard on the way down and stopped there: a page with its own "coming
  // soon" text for a failed video would otherwise print it over the real reason.
  document.addEventListener('error', function (e) {
    if (!isOurs(e.target)) return;
    e.stopPropagation();
    failed(e.target);
  }, true);
  // The connection dropping half way: the player just waits. Give it a few
  // seconds, then ask the site; only a request that cannot leave the phone
  // puts the message up.
  document.addEventListener('waiting', function (e) {
    var v = e.target;
    if (!isOurs(v) || v.__msWait) return;
    v.__msWait = setTimeout(function () {
      v.__msWait = null;
      if (!isOurs(v) || v.__msBox || v.readyState >= 3) return;
      fetch(URL_, {method: 'HEAD', cache: 'no-store'}).then(function () {},
          function () {
            if (!isOurs(v) || v.readyState >= 3) return;
            v.pause();
            show(v, 'offline');
          });
    }, 4000);
  }, true);

  function sweep() {
    var list = document.getElementsByTagName('video');
    for (var i = 0; i < list.length; i++) point(list[i]);
  }
  // The document itself: at document start there may be no <html> element yet.
  new MutationObserver(sweep).observe(document,
      {subtree: true, childList: true, attributes: true, attributeFilter: ['src']});

  if (!OWN) return;
  var back = null, vid = null;
  function close() {
    if (!back) return;
    try {
      vid.pause();
      vid.removeAttribute('src');
      vid.load();
    } catch (e) {}
    back.remove();
    back = vid = null;
  }
  function open() {
    if (back) return;
    var a = ar();
    back = document.createElement('div');
    back.id = 'ms-video-back';
    back.style.cssText = 'position:fixed;top:0;left:0;right:0;bottom:0;z-index:2147483200;' +
        'background:rgba(0,0,0,.6);display:flex;align-items:center;' +
        'justify-content:center;padding:14px';
    var card = document.createElement('div');
    card.setAttribute('role', 'dialog');
    card.style.cssText = 'box-sizing:border-box;width:100%;max-width:720px;' +
        'background:#1c1c1e;color:#fff;border-radius:16px;padding:12px';
    var head = document.createElement('div');
    head.setAttribute('dir', a ? 'rtl' : 'ltr');
    head.style.cssText = 'display:flex;justify-content:space-between;' +
        'align-items:center;margin-bottom:10px;' +
        'font:700 15px system-ui,"Segoe UI",Tahoma,sans-serif';
    var title = document.createElement('span');
    title.textContent = a ? 'شرح الاستخدام' : 'How to use';
    var x = document.createElement('button');
    x.type = 'button';
    x.id = 'ms-video-close';
    x.setAttribute('aria-label', a ? 'إغلاق' : 'Close');
    x.textContent = '✕';
    x.style.cssText = 'border:0;border-radius:999px;width:32px;height:32px;' +
        'background:rgba(255,255,255,.14);color:#fff;cursor:pointer';
    x.addEventListener('click', close);
    head.appendChild(title);
    head.appendChild(x);
    vid = document.createElement('video');
    vid.controls = true;
    vid.setAttribute('playsinline', '');
    vid.preload = 'metadata';
    vid.style.cssText = 'display:block;width:100%;max-height:70vh;' +
        'border-radius:12px;background:#000';
    card.appendChild(head);
    card.appendChild(vid);
    back.appendChild(card);
    back.addEventListener('click', function (e) {
      if (e.target === back) close();
    });
    document.body.appendChild(back);
    vid.setAttribute('src', URL_);
    if (navigator.onLine === false) return show(vid, 'offline');
    var p = vid.play();
    if (p && p.catch) p.catch(function () {});
  }
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape') close();
  });
  // On window and in the capture phase, so the page's own "coming soon" sheet
  // never opens underneath.
  window.addEventListener('click', function (e) {
    if (!e.target || !e.target.closest || !e.target.closest(OWN)) return;
    e.preventDefault();
    e.stopImmediatePropagation();
    open();
  }, true);
}
''';
