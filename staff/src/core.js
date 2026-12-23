// M.Shaban — config, dates, Firebase Auth and Firestore over REST.
// No key on this computer: every call goes out as the signed-in staff member.

const CFG = {
  project: 'mshaban-app',
  apiKey: 'AIzaSyDoVIrhlZRJx9zZau6E-w2q4tt9Q538f1A',
  staffDomain: 'staff.mshaban.app',
  subDomain: 'subscribers.mshaban.app',
  fsBase: 'https://firestore.googleapis.com/v1/projects/mshaban-app/databases/(default)/documents',
  authBase: 'https://identitytoolkit.googleapis.com/v1/accounts',
  tokenUrl: 'https://securetoken.googleapis.com/v1/token',
  version: '1.1.2',
};

// where a new build is announced: one fixed file, read by every copy on every computer
const UPDATE = {
  // the same release API the student app uses, on the staff tag only
  api: 'https://api.github.com/repos/engmshabankfs-create/M.Shaban-App/releases/tags/staff-latest',
  everyMs: 30 * 60 * 1000,
};

// where the support button points
const SUPPORT = {
  whatsapp: 'https://wa.me/201094517814',
  telegram: 'https://t.me/ENG_M_Shaban',
  email: 'mailto:eng.m.shaban.kfs@gmail.com',

};

class AppError extends Error {
  constructor(code, message, status) {
    super(message || code);
    this.code = code;
    this.status = status || 0;
  }
}

/* ---------- i18n ---------- */
function t(key, vars) {
  const lang = (state.prefs && state.prefs.lang) || 'ar';
  const table = I18N[lang] || I18N.ar;
  let s = table[key];
  if (s == null) s = (I18N.ar[key] != null ? I18N.ar[key] : key);
  if (vars) Object.keys(vars).forEach((k) => { s = s.replace(new RegExp('\\{' + k + '\\}', 'g'), vars[k]); });
  return s;
}
function esc(s) {
  return String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

/* ---------- dates ---------- */
function todayStr() {
  const d = new Date();
  const p = (n) => String(n).padStart(2, '0');
  return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate());
}
function parseDay(s) {
  if (!s) return null;
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(s));
  if (!m) return null;
  return new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]), 12, 0, 0);
}
function fmtDay(dt) {
  const p = (n) => String(n).padStart(2, '0');
  return dt.getFullYear() + '-' + p(dt.getMonth() + 1) + '-' + p(dt.getDate());
}
function daysLeft(until) {
  const d = parseDay(until);
  if (!d) return null;
  const now = parseDay(todayStr());
  return Math.round((d - now) / 86400000);
}
function addMonths(dayStr, n) {
  const base = parseDay(dayStr) || parseDay(todayStr());
  const day = base.getDate();
  const d = new Date(base.getTime());
  d.setDate(1);
  d.setMonth(d.getMonth() + n);
  const last = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
  d.setDate(Math.min(day, last));
  return fmtDay(d);
}
function fmtDayNice(s) {
  const d = parseDay(s);
  if (!d) return s || '—';
  const lang = (state.prefs && state.prefs.lang) || 'ar';
  try {
    return d.toLocaleDateString(lang === 'ar' ? 'ar-EG-u-nu-latn' : 'en-GB', { day: 'numeric', month: 'short', year: 'numeric' });
  } catch (e) { return s; }
}
function fmtTime(iso) {
  if (!iso) return '—';
  const d = new Date(iso);
  if (isNaN(d)) return '—';
  const lang = (state.prefs && state.prefs.lang) || 'ar';
  try {
    return d.toLocaleString(lang === 'ar' ? 'ar-EG-u-nu-latn' : 'en-GB', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' });
  } catch (e) { return iso; }
}

/* ---------- the username → email rule (must match the admin app) ---------- */
function fnv1a(str) {
  let h = 0x811c9dc5;
  for (let i = 0; i < str.length; i++) { h ^= str.charCodeAt(i); h = (h * 0x01000193) >>> 0; }
  return h.toString(16).padStart(8, '0');
}
function staffEmail(username) {
  const u = String(username || '').trim().toLowerCase();
  const slug = u.replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 16) || 'staff';
  return slug + '.' + fnv1a(u) + '@' + CFG.staffDomain;
}
function subEmail(username) {
  return String(username || '').trim().toLowerCase() + '@' + CFG.subDomain;
}

/* ---------- http ---------- */
async function httpJson(url, opts) {
  let res;
  try {
    res = await fetch(url, opts);
  } catch (e) {
    throw new AppError('net', 'Failed to fetch');
  }
  const txt = await res.text();
  let body = null;
  if (txt) { try { body = JSON.parse(txt); } catch (e) { body = { raw: txt }; } }
  if (!res.ok) {
    const apiMsg = (body && body.error && (body.error.message || body.error.status)) || res.status + '';
    const err = new AppError(String(res.status), apiMsg, res.status);
    err.apiMessage = apiMsg;
    err.body = (txt || '').slice(0, 500);
    throw err;
  }
  return body || {};
}

/* ---------- auth ---------- */
async function signIn(username, password) {
  const email = staffEmail(username);
  const b = await httpJson(CFG.authBase + ':signInWithPassword?key=' + CFG.apiKey, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  state.session = { email: b.email || email, uid: b.localId, idToken: b.idToken, refreshToken: b.refreshToken, exp: Date.now() + (Number(b.expiresIn || 3600) - 60) * 1000 };
  localStorage.setItem('msstaff.session', JSON.stringify(state.session));
  return state.session;
}

async function refreshSession() {
  const s = state.session;
  if (!s || !s.refreshToken) throw new AppError('auth', 'no session');
  const b = await httpJson(CFG.tokenUrl + '?key=' + CFG.apiKey, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: 'grant_type=refresh_token&refresh_token=' + encodeURIComponent(s.refreshToken),
  });
  state.session = { email: s.email, uid: b.user_id || s.uid, idToken: b.id_token, refreshToken: b.refresh_token || s.refreshToken, exp: Date.now() + (Number(b.expires_in || 3600) - 60) * 1000 };
  localStorage.setItem('msstaff.session', JSON.stringify(state.session));
  return state.session;
}

async function withToken(fn) {
  if (!state.session) throw new AppError('auth', 'no session');
  if (Date.now() > state.session.exp) await refreshSession();
  try {
    return await fn(state.session.idToken);
  } catch (e) {
    if (String(e.status) === '401') {
      await refreshSession();
      return await fn(state.session.idToken);
    }
    throw e;
  }
}

/* ---------- firestore (as the signed-in staff member) ---------- */
function fsVal(v) {
  if (!v || typeof v !== 'object') return null;
  if ('stringValue' in v) return v.stringValue;
  if ('booleanValue' in v) return v.booleanValue;
  if ('integerValue' in v) return Number(v.integerValue);
  if ('doubleValue' in v) return v.doubleValue;
  if ('nullValue' in v) return null;
  if ('timestampValue' in v) return v.timestampValue;
  if ('arrayValue' in v) return (v.arrayValue.values || []).map(fsVal);
  if ('mapValue' in v) {
    const o = {};
    const f = v.mapValue.fields || {};
    Object.keys(f).forEach((k) => { o[k] = fsVal(f[k]); });
    return o;
  }
  return null;
}
function fsDoc(doc) {
  if (!doc) return null;
  const o = { _path: doc.name || '', _id: (doc.name || '').split('/').pop() };
  const f = doc.fields || {};
  Object.keys(f).forEach((k) => { o[k] = fsVal(f[k]); });
  return o;
}
const strV = (s) => ({ stringValue: String(s) });
const boolV = (b) => ({ booleanValue: !!b });
const arrV = (a) => ({ arrayValue: { values: (a || []).map((x) => strV(x)) } });
const intV = (n) => ({ integerValue: String(Math.floor(Number(n) || 0)) });

function fsFetch(path, opts) {
  return withToken((tok) => {
    const o = Object.assign({}, opts || {});
    o.headers = Object.assign({ 'Content-Type': 'application/json' }, o.headers || {}, { Authorization: 'Bearer ' + tok });
    return httpJson(CFG.fsBase + path, o);
  });
}

async function fsList(collection) {
  const out = [];
  let token = '';
  for (let i = 0; i < 10; i++) {
    const q = '?pageSize=300' + (token ? '&pageToken=' + encodeURIComponent(token) : '');
    const b = await fsFetch('/' + encodeURIComponent(collection) + q);
    (b.documents || []).forEach((d) => out.push(fsDoc(d)));
    token = b.nextPageToken || '';
    if (!token) break;
  }
  return out;
}
async function fsGetDoc(collection, id) {
  try {
    return fsDoc(await fsFetch('/' + encodeURIComponent(collection) + '/' + encodeURIComponent(id)));
  } catch (e) {
    if (String(e.status) === '404') return null;
    throw e;
  }
}
// a filtered query: the rules for adminLog compare resource.data.by, so an
// unfiltered list of that collection is refused. This asks for one value of by.
// one collection by full path, e.g. /packages/hvac/members
async function fsListPath(path) {
  const out = [];
  let token = '';
  for (let i = 0; i < 10; i++) {
    const q = '?pageSize=300' + (token ? '&pageToken=' + encodeURIComponent(token) : '');
    const b = await fsFetch(path + q);
    (b.documents || []).forEach((d) => out.push(fsDoc(d)));
    token = b.nextPageToken || '';
    if (!token) break;
  }
  return out;
}

// the per-package mirror: /packages/{pkg}/members/{email}
function memberPath(pkg, email) {
  return '/packages/' + encodeURIComponent(pkg) + '/members/' + encodeURIComponent(email);
}
async function memberSet(pkg, email, fields) {
  return fsFetch(memberPath(pkg, email), { method: 'PATCH', body: JSON.stringify({ fields }) });
}
async function memberDel(pkg, email) {
  return fsFetch(memberPath(pkg, email), { method: 'DELETE' });
}
// keep the mirror in step with one subscriber, for every package the app knows
async function syncMember(email, sub) {
  const have = (sub && sub.packages) || [];
  const all = (state.pkgs || []).map((p) => p._id);
  const fields = {
    email: strV(email),
    name: strV((sub && sub.name) || ''),
    active: { booleanValue: sub && sub.active === true },
    until: strV((sub && sub.until) || ''),
    packages: arrV(have),
    devices: arrV((sub && sub.devices) || []),
    maxDevices: intV((sub && sub.maxDevices) || 1),
    updatedAt: strV(new Date().toISOString()),
  };
  const jobs = have.map((p) => memberSet(p, email, fields).catch(() => null));
  all.filter((p) => have.indexOf(p) < 0).forEach((p) => jobs.push(memberDel(p, email).catch(() => null)));
  await Promise.all(jobs);
}

async function fsQuery(collection, field, value, limit) {
  return withToken(async (tok) => {
    const body = {
      structuredQuery: {
        from: [{ collectionId: collection }],
        where: { fieldFilter: { field: { fieldPath: field }, op: 'EQUAL', value: { stringValue: String(value) } } },
        limit: limit || 200,
      },
    };
    // runQuery lives on the documents resource: /v1/.../documents:runQuery
    const b = await httpJson(CFG.fsBase + ':runQuery', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + tok },
      body: JSON.stringify(body),
    });
    const rows = Array.isArray(b) ? b : (b && b.results) || [];
    return rows.filter((r) => r && r.document).map((r) => fsDoc(r.document));
  });
}

async function fsCreate(collection, id, fields) {
  return fsFetch('/' + encodeURIComponent(collection) + '?documentId=' + encodeURIComponent(id), {
    method: 'POST',
    body: JSON.stringify({ fields }),
  });
}
async function fsPatch(collection, id, fields, mask) {
  const paths = (mask || Object.keys(fields)).map((k) => 'updateMask.fieldPaths=' + encodeURIComponent(k)).join('&');
  return fsFetch('/' + encodeURIComponent(collection) + '/' + encodeURIComponent(id) + '?' + paths, {
    method: 'PATCH',
    body: JSON.stringify({ fields }),
  });
}

/* ---------- the activity log ---------- */
function byLine() {
  const s = state.staff || {};
  return String(s.name || '') + ' (' + String(s.username || '') + ')';
}
async function logAction(action, target, detail, result) {
  const fields = {
    ts: strV(new Date().toISOString()),
    action: strV(action),
    target: strV(target || ''),
    detail: strV(detail || ''),
    result: strV(result || 'ok'),
    by: strV(byLine()),
  };
  if (state.prefs.testMode) { state.dry.push({ action, target, detail }); return { dry: true }; }
  const b = await fsFetch('/adminLog', { method: 'POST', body: JSON.stringify({ fields }) });
  return fsDoc(b);
}

/* ---------- messages ---------- */
function friendly(err) {
  const msg = (err && err.message) || String(err);
  const st = String((err && err.status) || '');
  if (/PERMISSION_DENIED|403|insufficient/i.test(msg + st)) return t('e.perm');
  if (/INVALID_LOGIN_CREDENTIALS|INVALID_PASSWORD|EMAIL_NOT_FOUND|400/i.test(msg) && /INVALID|PASSWORD|EMAIL/.test(msg)) return t('e.authfail');
  if (/EMAIL_EXISTS/.test(msg)) return t('e.inUse');
  if (/WEAK_PASSWORD|at least 6/i.test(msg)) return t('e.weak');
  if (/Failed to fetch|net/i.test(msg)) return t('e.net');
  if (/401|TOKEN_EXPIRED|INVALID_ID_TOKEN/i.test(msg)) return t('e.expired');
  return t('e.generic', { msg: msg });
}
