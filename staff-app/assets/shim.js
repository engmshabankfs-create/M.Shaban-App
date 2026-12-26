/*
 * What the Android app adds to the staff page.
 *
 * The page is the staff page itself - the same file the Windows build runs -
 * so it keeps its screens, its texts, its update button and its version check.
 * Only the two things that cannot work on a phone are replaced here:
 *
 *   - the release it reads is the staff APK's own tag (staff-apk-latest), not
 *     the Windows installer's (staff-latest), so a phone is never offered an
 *     .exe;
 *   - the tap on "تحديث" downloads the APK and hands it to Android's installer
 *     instead of opening a download link.
 *
 * The version comparison, the "there is a new version" card, its Arabic and
 * English words and the failed-check line all stay the page's own code: this
 * script calls the page's own verCmp, t(), toast(), render() and state.
 *
 * __RELEASE_API__ and __APP_VERSION__ are filled in by the app before the
 * script is injected (lib/staff_web.dart).
 */
(function () {
  // The opening has already run in Dart, over this page. The page carries its
  // own copy of the same opening for the Windows build, which has no app
  // around it; here it must not run, or the logo appears twice and the two
  // animations cut into each other. The page reads this flag at the end of its
  // body and drops its own opening. This script is injected at document start,
  // so the flag is set before that.
  window.__msAppIntro = 1;
  // The page's opening is the first thing in its body, so hiding it only when
  // the page's own script runs would let it paint for a frame on a slow phone.
  // This rule is in place before the body is parsed.
  try {
    var kill = document.createElement('style');
    kill.textContent = '#msIntro{display:none !important}';
    (document.head || document.documentElement).appendChild(kill);
  } catch (e) {}

  var API = '__RELEASE_API__';
  var APP = '__APP_VERSION__';

  function install(url, version, notes) {
    try {
      if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
        window.flutter_inappwebview.callHandler('msInstall', url, version, notes);
      }
    } catch (e) {}
  }

  function patch() {
    try {
      if (typeof UPDATE === 'object' && UPDATE) UPDATE.api = API;

      // The card the page shows is written for Windows ("download the
      // installer and run it"). On a phone the app does both.
      if (typeof I18N === 'object' && I18N) {
        if (I18N.ar) {
          I18N.ar['upd.body'] = 'النسخة {v} نزلت (اللي عندك {cur}). هنزّلها ويثبتها على طول.';
        }
        if (I18N.en) {
          I18N.en['upd.body'] = 'Version {v} is out (you are on {cur}). The app downloads it and installs it.';
        }
      }

      if (typeof checkUpdate !== 'function' || typeof state === 'undefined') return;

      // Says the page has this wiring already, so the app does not apply its
      // own copy of it after the page loads.
      window.__msStaffShim = 1;

      // Copying is the one page function a WebView cannot be trusted with:
      // navigator.clipboard is not always there, and the page says "copied"
      // whether it worked or not. The device id and the new password are
      // copied through Android itself here.
      if (typeof copyText === 'function') {
        var pageCopy = copyText;
        window.copyText = function (txt) {
          var s = String(txt == null ? '' : txt);
          if (!s) return;
          try {
            if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
              window.flutter_inappwebview.callHandler('msCopy', s);
              toast(t('ok.copied'));
              return;
            }
          } catch (e) {}
          pageCopy(s);
        };
      }

      // The page's own check, with two changes: the version it compares against
      // is this APK's own version, and the file it picks is the .apk.
      window.checkUpdate = async function (manual) {
        if (state.updBusy) return;
        state.updBusy = true;
        if (manual) state.updErr = '';
        render();
        try {
          var r = await fetch(API + '?t=' + Date.now(), {
            cache: 'no-store',
            headers: { Accept: 'application/vnd.github+json' }
          });
          if (!r.ok) throw new AppError('upd_http', 'HTTP ' + r.status, r.status);
          var j = await r.json();
          var body = String((j && j.body) || '');
          var m = body.match(/version:\s*v?([0-9][0-9.]*)/i);
          var v = m ? m[1] : String((j && j.tag_name) || '').replace(/^v/i, '');
          if (!v) throw new AppError('upd_bad', 'the release has no version line', 0);
          if (verCmp(v, APP) <= 0) {
            state.update = null;
            state.updErr = '';
            if (manual) toast(t('upd.none'));
            return;
          }
          var assets = (j && j.assets) || [];
          var apk = null;
          for (var i = 0; i < assets.length; i++) {
            if (/\.apk$/i.test(String(assets[i].name || ''))) { apk = assets[i]; break; }
          }
          var url = apk ? String(apk.browser_download_url || '') : '';
          if (!url) throw new AppError('upd_noapk', 'the release carries no apk', 0);
          state.update = { version: v, url: url, notes: String(j.name || '') };
          state.updateSeen = false;
          if (manual) toast(t('upd.found', { v: v }));
        } catch (e) {
          // A background check never puts an error on the settings screen.
          state.updErr = manual ? (friendly(e) || String(e)) : '';
          if (manual) toast(t('upd.err'), 'err');
        } finally {
          state.updBusy = false;
          render();
        }
      };

      // The phone's fingerprint belongs to the app, not to the page: an
      // Android WebView has no WebAuthn platform authenticator, so
      // isUserVerifyingPlatformAuthenticatorAvailable() answers false there
      // even on a phone with a fingerprint enrolled, and the page's own check
      // then says "no fingerprint on this device". Inside the app the four
      // functions go through local_auth instead (lib/biometrics.dart).
      var bioBridge = function () {
        return !!(window.flutter_inappwebview && window.flutter_inappwebview.callHandler);
      };
      var bioAsk = function (what, reason) {
        try {
          return window.flutter_inappwebview.callHandler('msBio', what, reason || '');
        } catch (e) { return Promise.resolve(false); }
      };
      var bioReason = function () {
        try {
          return (typeof state !== 'undefined' && state.prefs && state.prefs.lang === 'en')
            ? 'Unlock the staff app' : 'افتح قفل التطبيق';
        } catch (e) { return 'افتح قفل التطبيق'; }
      };
      var pageBioPossible = window.bioPossible;
      var pageBioReady = window.bioReady;
      var pageBioEnroll = window.bioEnroll;
      var pageBioVerify = window.bioVerify;

      window.bioPossible = function () {
        if (bioBridge()) return true;
        try { return pageBioPossible ? pageBioPossible() : false; } catch (e) { return false; }
      };
      window.bioReady = async function () {
        if (bioBridge()) {
          try { return !!(await bioAsk('available')); } catch (e) { return false; }
        }
        try { return pageBioReady ? await pageBioReady() : false; } catch (e) { return false; }
      };
      window.bioEnroll = async function () {
        if (bioBridge()) {
          try {
            if (!(await bioAsk('available'))) return false;
            localStorage.setItem('msstaff.bio', 'device');
            return true;
          } catch (e) { return false; }
        }
        try { return pageBioEnroll ? await pageBioEnroll() : false; } catch (e) { return false; }
      };
      window.bioVerify = async function () {
        if (bioBridge()) {
          try {
            if (!localStorage.getItem('msstaff.bio')) return false;
            return !!(await bioAsk('auth', bioReason()));
          } catch (e) { return false; }
        }
        try { return pageBioVerify ? await pageBioVerify() : false; } catch (e) { return false; }
      };

      window.startUpdate = function () {
        var u = state.update;
        if (!u || !u.url) return;
        state.updateSeen = true;
        install(String(u.url), String(u.version || ''), String(u.notes || ''));
        render();
      };
    } catch (e) {}
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', patch);
  } else {
    patch();
  }
})();
