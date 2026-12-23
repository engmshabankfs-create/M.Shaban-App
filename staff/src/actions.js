// State, loading and every action a staff member is allowed to take.

const state = {
  prefs: { lang: 'ar', theme: 'light', testMode: false },
  session: null,
  staff: null,
  subs: [],
  pkgs: [],
  log: [],
  view: 'subs',
  q: '',
  busy: false,
  err: '',
  errs: {},
  dry: [],
  modal: null,
  update: null,
  updateSeen: false,
  updBusy: false,
  updErr: '',
};

function savePrefs() {
  localStorage.setItem('msstaff.prefs', JSON.stringify(state.prefs));
}
function applyTheme() {
  document.documentElement.setAttribute('data-theme', state.prefs.theme === 'dark' ? 'dark' : 'light');
  document.documentElement.setAttribute('lang', state.prefs.lang);
  document.documentElement.setAttribute('dir', state.prefs.lang === 'ar' ? 'rtl' : 'ltr');
}

/* ---------- what this staff member may touch ---------- */
function mayPackage(id) {
  if (!state.staff) return false;
  if (state.staff.allPackages) return true;
  return (state.staff.packages || []).indexOf(id) >= 0;
}
function myPackages() {
  return state.pkgs.filter((p) => mayPackage(p._id));
}
function myPackageIds() {
  return myPackages().map((p) => p._id);
}

/* ---------- boot ---------- */
async function boot() {
  const p = localStorage.getItem('msstaff.prefs');
  if (p) { try { state.prefs = Object.assign(state.prefs, JSON.parse(p)); } catch (e) { } }
  applyTheme();
  const s = localStorage.getItem('msstaff.session');
  if (s) {
    try { state.session = JSON.parse(s); } catch (e) { state.session = null; }
  }
  if (state.session) {
    const ok = await loadStaff();
    if (ok && await ensureDevice()) await loadAll();
  }
  render();
  // the check runs on its own: a couple of seconds after the window is up, then every half hour
  setTimeout(() => { checkUpdate(false); }, 2200);
  setInterval(() => { checkUpdate(false); }, UPDATE.everyMs);
}

/* ---------- updates ---------- */
function verParts(v) {
  return String(v || '').replace(/^v/i, '').split('.').map((x) => parseInt(x, 10) || 0);
}
function verCmp(a, b) {
  const x = verParts(a), y = verParts(b);
  for (let i = 0; i < Math.max(x.length, y.length); i++) {
    const d = (x[i] || 0) - (y[i] || 0);
    if (d) return d > 0 ? 1 : -1;
  }
  return 0;
}

async function checkUpdate(manual) {
  if (state.updBusy) return;
  state.updBusy = true;
  if (manual) state.updErr = '';
  render();
  try {
    const r = await fetch(UPDATE.api + '?t=' + Date.now(), { cache: 'no-store', headers: { Accept: 'application/vnd.github+json' } });
    if (!r.ok) throw new AppError('upd_http', 'HTTP ' + r.status, r.status);
    const j = await r.json();
    const body = String((j && j.body) || '');
    const m = body.match(/version:\s*v?([0-9][0-9.]*)/i);
    const v = m ? m[1] : String((j && j.tag_name) || '').replace(/^v/i, '');
    if (!v) throw new AppError('upd_bad', 'the release has no version line', 0);
    const assets = (j && j.assets) || [];
    const exe = assets.filter((a) => /\.exe$/i.test(String(a.name || '')))[0] || assets[0] || null;
    const url = exe ? String(exe.browser_download_url || '') : '';
    if (verCmp(v, CFG.version) > 0) {
      state.update = { version: v, url, notes: String(j.name || '') };
      state.updateSeen = false;
      if (manual) toast(t('upd.found', { v }));
    } else {
      state.update = null;
      state.updErr = '';
      if (manual) toast(t('upd.none'));
    }
  } catch (e) {
    // a background check never puts an error on the settings screen: only a manual one does
    state.updErr = manual ? (friendly(e) || String(e)) : '';
    if (manual) toast(t('upd.err'), 'err');
  } finally {
    state.updBusy = false;
    render();
  }
}

function startUpdate() {
  const u = state.update;
  if (!u || !u.url) return;
  state.updateSeen = true;
  try { window.open(u.url, '_blank', 'noopener'); } catch (e) { }
  render();
}

async function loadStaff() {
  try {
    const doc = await fsGetDoc('staff', state.session.uid);
    if (!doc || doc.role !== 'staff' || doc.active !== true) {
      state.err = t('login.nostaff');
      state.session = null;
      localStorage.removeItem('msstaff.session');
      return false;
    }
    state.staff = doc;
    return true;
  } catch (e) {
    state.err = friendly(e);
    return false;
  }
}

// The device is identified by the machine itself, not by a number we invented:
// the same computer keeps the same id through a new folder, a new profile or a
// cleared browser, and a different computer gets a different one.
function fingerprint() {
  try {
    const nav = navigator || {};
    const ua = String(nav.userAgent || '').replace(/[0-9.]+/g, '');
    const parts = [
      ua,
      String(nav.platform || ''),
      String((screen && screen.width) || 0) + 'x' + String((screen && screen.height) || 0) + 'x' + String((screen && screen.colorDepth) || 0),
      String(window.devicePixelRatio || 1),
      String((Intl && Intl.DateTimeFormat && Intl.DateTimeFormat().resolvedOptions().timeZone) || ''),
      String(nav.hardwareConcurrency || 0),
      String(nav.deviceMemory || 0),
      (nav.languages && nav.languages.length ? Array.prototype.join.call(nav.languages, ',') : String(nav.language || '')),
    ];
    const raw = parts.join('|');
    if (!raw.replace(/[|0x]/g, '')) return null;
    return fnv1a(raw) + fnv1a(raw + '#b') + fnv1a(raw + '#c') + fnv1a(raw + '#d');
  } catch (e) {
    return null;
  }
}

function deviceId() {
  const fp = fingerprint();
  if (fp && /^[0-9a-f]{32}$/.test(fp)) return fp;
  // the fingerprint was not available: fall back to a number kept on this profile
  let id = localStorage.getItem('msstaff.device');
  if (!id || !/^[0-9a-f]{32}$/.test(id)) {
    const b = new Uint8Array(16);
    crypto.getRandomValues(b);
    id = Array.from(b).map((x) => x.toString(16).padStart(2, '0')).join('');
    localStorage.setItem('msstaff.device', id);
  }
  return id;
}

// the admin gives every staff account a number of devices; this one registers
// itself the first time, and a further device is refused once the list is full.
async function ensureDevice() {
  const id = deviceId();
  const list = Array.isArray(state.staff.devices) ? state.staff.devices.slice() : [];
  if (list.indexOf(id) >= 0) { state.deviceBlocked = false; return true; }
  const max = Number(state.staff.maxDevices || 1);
  if (list.length >= max) { state.deviceBlocked = true; return false; }
  const next = list.concat([id]);
  await fsPatch('staff', state.session.uid, { devices: arrV(next) }, ['devices']);
  state.staff.devices = next;
  state.deviceBlocked = false;
  return true;
}

async function loadAll() {
  state.busy = true;
  state.errs = {};
  render();
  // each list stands on its own: a refused log or a refused package list must
  // never take the subscriber list down with it.
  const [pkgs, log] = await Promise.allSettled([
    fsList('packages'),
    fsQuery('adminLog', 'by', byLine(), 200),
  ]);
  if (pkgs.status === 'fulfilled') {
    state.pkgs = pkgs.value.sort((a, b) => (a.order || 0) - (b.order || 0));
  } else {
    state.errs.pkgs = rawErr(pkgs.reason);
  }
  // the list comes from the per-package mirror, so the server only ever hands over
  // the packages this staff member is allowed to see
  const mine = myPackages().map((p) => p._id);
  const pages = await Promise.allSettled(mine.map((p) => fsListPath('/packages/' + encodeURIComponent(p) + '/members')));
  const byEmail = {};
  let firstErr = null;
  pages.forEach((r) => {
    if (r.status !== 'fulfilled') { if (!firstErr) firstErr = r.reason; return; }
    r.value.forEach((m) => { byEmail[m.email || m._id] = Object.assign({ _id: m.email || m._id }, m); });
  });
  if (firstErr && !Object.keys(byEmail).length) state.errs.subs = rawErr(firstErr);
  state.subs = Object.keys(byEmail).map((k) => byEmail[k])
    .sort((a, b) => String(a.name || '').localeCompare(String(b.name || ''), 'ar'));
  if (log.status === 'fulfilled') {
    state.log = log.value
      .filter((l) => l.by === byLine())
      .sort((a, b) => String(b.ts || '').localeCompare(String(a.ts || '')))
      .slice(0, 200);
  } else {
    state.errs.log = rawErr(log.reason);
  }
  state.busy = false;
  render();
}

/* ---------- login / logout ---------- */
async function doLogin(username, password) {
  state.err = '';
  state.busy = true;
  render();
  try {
    await signIn(username, password);
    const ok = await loadStaff();
    if (!ok) { state.busy = false; render(); return; }
    if (!await ensureDevice()) { state.busy = false; render(); return; }
    state.view = 'subs';
    await loadAll();
  } catch (e) {
    state.err = friendly(e);
    state.session = null;
    localStorage.removeItem('msstaff.session');
  } finally {
    state.busy = false;
    render();
  }
}

function doLogout() {
  state.deviceBlocked = false;
  state.session = null;
  state.staff = null;
  state.subs = [];
  state.log = [];
  state.modal = null;
  localStorage.removeItem('msstaff.session');
  render();
}

/* ---------- subscriber helpers ---------- */
function subState(s) {
  if (s.active !== true) return 'off';
  const d = daysLeft(s.until);
  if (d != null && d < 0) return 'expired';
  return 'active';
}
function subById(id) {
  return state.subs.find((s) => s._id === id) || null;
}

/* ---------- actions ---------- */
async function actSuspend(id) {
  const s = subById(id);
  if (!s) return;
  state.busy = true;
  try {
    if (!state.prefs.testMode) {
      await fsPatch('subscriptions', id, { active: boolV(false) }, ['active']);
      s.active = false;
      await syncMember(s._id, s);
    }
    await logAction('susp', s._id, s.name || '', 'ok');
    toast(t('ok.done'));
  } catch (e) { toast(friendly(e), 'err'); }
  finally { state.busy = false; state.modal = null; render(); }
}

async function actReactivate(id) {
  const s = subById(id);
  if (!s) return;
  state.busy = true;
  try {
    if (!state.prefs.testMode) {
      await fsPatch('subscriptions', id, { active: boolV(true) }, ['active']);
      s.active = true;
      await syncMember(s._id, s);
    }
    await logAction('react', s._id, s.name || '', 'ok');
    toast(t('ok.done'));
  } catch (e) { toast(friendly(e), 'err'); }
  finally { state.busy = false; state.modal = null; render(); }
}

async function actUntil(id, next) {
  const s = subById(id);
  if (!s) return;
  state.busy = true;
  try {
    if (!state.prefs.testMode) {
      await fsPatch('subscriptions', id, { until: strV(next) }, ['until']);
      s.until = next;
      await syncMember(s._id, s);
    }
    await logAction('until', s._id, (s.name || '') + ' · ' + next, 'ok');
    toast(t('act.until.done', { d: fmtDayNice(next) }));
  } catch (e) { toast(friendly(e), 'err'); }
  finally { state.busy = false; state.modal = null; render(); }
}

async function actPackages(id, pkgs) {
  const s = subById(id);
  if (!s) return;
  const bad = pkgs.filter((p) => !mayPackage(p));
  if (bad.length) { toast(t('refused.pkg'), 'err'); return; }
  state.busy = true;
  try {
    if (!state.prefs.testMode) {
      await fsPatch('subscriptions', id, { packages: arrV(pkgs) }, ['packages']);
      s.packages = pkgs.slice();
      await syncMember(s._id, s);
    }
    await logAction('pkgs', s._id, (s.name || '') + ' · ' + (pkgs.join(', ') || '—'), 'ok');
    toast(t('ok.done'));
  } catch (e) { toast(friendly(e), 'err'); }
  finally { state.busy = false; state.modal = null; render(); }
}

async function actSubDevices(id, n) {
  const s = subById(id);
  if (!s) return;
  const max = Math.max(1, Math.min(5, Math.floor(Number(n) || 1)));
  state.busy = true;
  try {
    if (!state.prefs.testMode) {
      await fsPatch('subscriptions', id, { maxDevices: intV(max) }, ['maxDevices']);
      s.maxDevices = max;
      await syncMember(s._id, s);
    }
    await logAction('dev', s._id, (s.name || '') + ' · ' + String(max), 'ok');
    toast(t('ok.done'));
  } catch (e) { toast(friendly(e), 'err'); }
  finally { state.busy = false; state.modal = null; render(); }
}

async function actRename(id, value) {
  const s = subById(id);
  if (!s) return;
  const name = String(value || '').trim().replace(/\s+/g, ' ');
  if (!name) { toast(t('name.empty'), 'err'); return; }
  if (name.length > 60) { toast(t('name.long'), 'err'); return; }
  if (name === String(s.name || '')) { state.modal = null; render(); return; }
  state.busy = true;
  try {
    if (!state.prefs.testMode) {
      await fsPatch('subscriptions', id, { name: strV(name) }, ['name']);
    }
    s.name = name;
    await syncMember(s._id, s);
    await logAction('name', s._id, (s.name || '') + ' · ' + name, 'ok');
    toast(t('ok.done'));
  } catch (e) { toast(friendly(e), 'err'); }
  finally { state.busy = false; state.modal = null; render(); }
}

async function actSubDelDevice(id, devId) {
  const s = subById(id);
  if (!s) return;
  const cur = Array.isArray(s.devices) ? s.devices : [];
  const next = cur.filter((d) => String(d) !== String(devId));
  if (next.length === cur.length) return;
  if (!confirm(t('act.dev.delQ'))) return;
  state.busy = true;
  try {
    if (!state.prefs.testMode) {
      await fsPatch('subscriptions', id, { devices: arrV(next) }, ['devices']);
    }
    s.devices = next;
    await syncMember(s._id, s);
    await logAction('devdel', s._id, (s.name || '') + ' · ' + String(devId).slice(0, 8), 'ok');
    toast(t('act.dev.delDone'));
  } catch (e) { toast(friendly(e), 'err'); }
  finally { state.busy = false; render(); }
}

async function actDeleteSub(id) {
  const s = subById(id);
  if (!s) return;
  if (!confirm(t('del.q', { name: s.name || s._id }))) return;
  state.busy = true;
  try {
    if (!state.prefs.testMode) {
      await fsFetch('/subscriptions/' + encodeURIComponent(id), { method: 'DELETE' });
      await syncMember(id, { packages: [] });
    }
    state.subs = state.subs.filter((x) => x._id !== id);
    await logAction('del', id, (s.name || ''), 'ok');
    toast(t('del.done'));
  } catch (e) { toast(friendly(e), 'err'); }
  finally { state.busy = false; state.modal = null; render(); }
}

async function actAdd(form) {
  const name = String(form.name || '').trim();
  const user = String(form.user || '').trim().toLowerCase();
  const pass = String(form.pass || '');
  const pkgs = form.packages || [];
  const until = form.until;
  if (!name) { toast(t('add.badname'), 'err'); return; }
  if (!/^[a-z0-9._-]{3,}$/.test(user)) { toast(t('add.baduser'), 'err'); return; }
  if (pass.length < 6) { toast(t('add.badpass'), 'err'); return; }
  if (!pkgs.length) { toast(t('add.nopkg'), 'err'); return; }
  if (pkgs.some((p) => !mayPackage(p))) { toast(t('refused.pkg'), 'err'); return; }
  const email = subEmail(user);
  state.busy = true;
  render();
  try {
    // 1) the sign-in account, through the public sign-up endpoint
    const acc = await httpJson(CFG.authBase + ':signUp?key=' + CFG.apiKey, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password: pass, returnSecureToken: true }),
    });
    // 2) the subscription document, written as the staff member (the rules check it)
    const fields = {
      name: strV(name),
      active: boolV(true),
      until: strV(until),
      packages: arrV(pkgs),
      maxDevices: intV(form.maxDevices || 1),
    };
    try {
      if (!state.prefs.testMode) await fsCreate('subscriptions', email, fields);
    } catch (e) {
      // the document failed: take the login back out is not possible from here,
      // so say so plainly and keep the row visible as a login without a document.
      throw e;
    }
    await syncMember(email, { name: name, active: true, until: until, packages: pkgs, maxDevices: form.maxDevices || 1 });
    await logAction('add', email, name + ' · ' + (pkgs.join(', ') || '—'), 'ok');
    toast(t('add.done', { u: user }));
    state.modal = { kind: 'creds', user, pass };
    if (!state.prefs.testMode) await loadAll();
  } catch (e) {
    toast(friendly(e), 'err');
  } finally {
    state.busy = false;
    render();
  }
}

/* ---------- small helpers ---------- */
// the real message from Firebase, kept next to a plain-language line
function rawErr(e) {
  const msg = (e && (e.apiMessage || e.message)) || String(e);
  const code = (e && e.status) || '';
  return { plain: friendly(e), raw: (code ? '[' + code + '] ' : '') + msg };
}

let toastTimer = null;
function toast(msg, kind) {
  state.toast = { msg, kind: kind || 'ok' };
  render();
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { state.toast = null; render(); }, 3200);
}

function copyText(txt) {
  try {
    navigator.clipboard.writeText(txt);
    toast(t('ok.copied'));
  } catch (e) { toast(txt); }
}

function randomPass() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
  let out = '';
  const buf = new Uint32Array(10);
  crypto.getRandomValues(buf);
  for (let i = 0; i < 10; i++) out += chars[buf[i] % chars.length];
  return out;
}
