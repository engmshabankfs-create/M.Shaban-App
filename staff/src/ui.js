// Every screen: sign-in, the subscriber list, add, the activity log, my settings.

function render() {
  applyTheme();
  const app = document.getElementById('app');
  app.innerHTML = state.session && state.staff ? (state.deviceBlocked ? deviceView() : shell()) : loginView();
  // the update notice shows on the sign-in screen too: nobody should miss it
  if (!(state.session && state.staff) && state.update && !state.updateSeen) app.innerHTML += updateModal();
  wire();
}

/* ---------- sign-in ---------- */
function loginView() {
  return `
  <div class="authwrap">
    <div class="authcard">
      <div class="brand"><div class="mark">MS</div><div><h1>${esc(t('app.name'))}</h1></div></div>
      <h1>${esc(t('login.title'))}</h1>
      <p class="hint">${esc(t('login.intro'))}</p>
      <form id="loginform" autocomplete="off">
        <label class="field"><span>${esc(t('login.user'))}</span><input id="lg-user" type="text" dir="ltr" spellcheck="false" autocomplete="username"></label>
        <label class="field"><span>${esc(t('login.pass'))}</span><input id="lg-pass" type="password" dir="ltr" autocomplete="current-password"></label>
        <button class="btn primary wide" type="submit" ${state.busy ? 'disabled' : ''}>${esc(state.busy ? t('login.busy') : t('login.go'))}</button>
      </form>
      ${state.err ? `<div class="msg err" style="margin-top:12px">${esc(state.err)}</div>` : ''}
    </div>
  </div>`;
}

/* ---------- this device is not allowed ---------- */
function deviceView() {
  const max = Number((state.staff && state.staff.maxDevices) || 1);
  const used = ((state.staff && state.staff.devices) || []).length;
  return `
  <div class="authwrap"><div class="authcard">
    <div class="brand"><div class="mark">MS</div><div><h1>${esc(t('app.name'))}</h1></div></div>
    <h1>${esc(t('dev.blocked.title'))}</h1>
    <p class="hint">${esc(t('dev.blocked.body', { n: used, max }))}</p>
    <button class="btn primary wide" data-act="logout">${esc(t('me.logout'))}</button>
  </div></div>`;
}

/* ---------- one failed list, said out loud ---------- */
function errBox(e, label) {
  if (!e) return '';
  return `<div class="msg err" style="margin-bottom:12px">
    <b>${esc(label)}</b> — ${esc(e.plain)}
    <div class="mono" dir="ltr" style="font-size:11.5px;opacity:.8;margin-top:4px">${esc(e.raw)}</div>
  </div>`;
}

/* ---------- shell ---------- */
function shell() {
  const nav = [
    ['subs', t('nav.subs'), state.subs.length],
    ['add', t('nav.add'), null],
    ['log', t('nav.log'), null],
    ['me', t('nav.me'), null],
    ['support', t('nav.support'), null],
  ];
  const titles = { subs: t('nav.subs'), add: t('add.title'), log: t('log.title'), me: t('nav.me'), support: t('nav.support') };
  return `
  <div class="shell">
    <aside class="side">
      <div class="brand"><div class="mark">${esc(initials(state.staff.name))}</div><div><h1>${esc(state.staff.name || t('app.name'))}</h1></div></div>
      <nav class="nav">
        ${nav.map(([k, label, n]) => `<button class="${state.view === k ? 'on' : ''}" data-act="tab" data-tab="${k}">${esc(label)}${n ? `<span class="count">${n}</span>` : ''}</button>`).join('')}
      </nav>
    </aside>
    <main class="main">
      <div class="top">
        <h2>${esc(titles[state.view] || '')}</h2>
        ${state.view === 'subs' ? `<span class="countchip"><b>${esc(String(state.subs.length))}</b> ${esc(t('subs.unit'))}</span>` : ''}
      </div>
      <div class="content">
        ${state.view === 'subs' ? subsView() : state.view === 'add' ? addView() : state.view === 'log' ? logView() : state.view === 'support' ? supportView() : meView()}
      </div>
    </main>
  </div>
  ${modalView()}
  ${state.toast ? `<div class="toast ${state.toast.kind === 'err' ? 'err' : 'ok'}">${esc(state.toast.msg)}</div>` : ''}`;
}

function initials(name) {
  const parts = String(name || '').trim().split(/\s+/).filter(Boolean);
  if (!parts.length) return 'MS';
  return (parts[0][0] + (parts[1] ? parts[1][0] : '')).toUpperCase();
}

/* ---------- subscribers ---------- */
function subsView() {
  const rows = filteredSubs();
  return `
  <div class="toolbar">
    <input id="q" type="search" placeholder="${esc(t('subs.search'))}" value="${esc(state.q)}">
    ${state.busy ? '<span class="hint">…</span>' : ''}
  </div>
  ${errBox(state.errs && state.errs.subs, t('nav.subs'))}
  <div class="panel tablewrap">
    <table>
      <thead><tr>
        <th>${esc(t('th.name'))}</th><th>${esc(t('th.user'))}</th><th>${esc(t('th.pkgs'))}</th>
        <th>${esc(t('th.state'))}</th><th>${esc(t('th.until'))}</th><th>${esc(t('th.left'))}</th><th>${esc(t('th.dev'))}</th><th>${esc(t('th.act'))}</th>
      </tr></thead>
      <tbody>
        ${rows.length ? rows.map(rowView).join('') : `<tr><td colspan="8" class="empty">${esc(t('empty.subs'))}</td></tr>`}
      </tbody>
    </table>
  </div>`;
}

function filteredSubs() {
  const q = state.q.trim().toLowerCase();
  return state.subs.filter((s) => !q || String(s.name || '').toLowerCase().indexOf(q) >= 0 || String(s._id || '').toLowerCase().indexOf(q) >= 0);
}

function rowView(s) {
  const st = subState(s);
  const d = daysLeft(s.until);
  const badge = st === 'active' ? `<span class="badge ok">${esc(t('st.active'))}</span>`
    : st === 'off' ? `<span class="badge mute">${esc(t('st.off'))}</span>`
      : `<span class="badge bad">${esc(t('st.expired'))}</span>`;
  const left = d == null ? '—' : (d < 0 ? `<span class="badge bad">${esc(String(-d))} ${esc(t('days'))}</span>` : `${d} ${esc(t('days'))}`);
  const pkgs = (s.packages || []).join(', ') || '—';
  const dev = Number(s.maxDevices || 1);
  return `<tr data-id="${esc(s._id)}">
    <td class="strong"><button class="namebtn" data-act="name" data-id="${esc(s._id)}" title="${esc(t('name.edit'))}">${esc(s.name || '—')}</button></td>
    <td class="mono small" dir="ltr">${esc(String(s._id || '').split('@')[0])}</td>
    <td class="small">${esc(pkgs)}</td>
    <td>${badge}</td>
    <td class="small">${esc(fmtDayNice(s.until))}</td>
    <td class="small">${left}</td>
    <td class="c small"><span class="mono">${dev}</span></td>
    <td class="acts">
      <button class="btn sm ghost" data-act="until" data-id="${esc(s._id)}">${esc(t('act.until'))}</button>
      <button class="btn sm ghost" data-act="pkgs" data-id="${esc(s._id)}">${esc(t('act.pkgs'))}</button>
      <button class="btn sm ghost" data-act="subdev" data-id="${esc(s._id)}">${esc(t('act.dev'))}</button>
      ${s.active === true
        ? `<button class="btn sm danger" data-act="susp" data-id="${esc(s._id)}">${esc(t('act.suspend'))}</button>`
        : `<button class="btn sm primary" data-act="react" data-id="${esc(s._id)}">${esc(t('act.reactivate'))}</button>`}
      <button class="btn sm ghost danger-text" data-act="del" data-id="${esc(s._id)}">${esc(t('act.del'))}</button>
    </td>
  </tr>`;
}

/* ---------- add ---------- */
function addView() {
  const mine = myPackages();
  if (!state.passDraft) state.passDraft = randomPass();
  const pass = state.passDraft;
  return `
  <div class="panel formcard">
    ${errBox(state.errs && state.errs.pkgs, t('add.pkgs'))}
    <form id="addform" autocomplete="off">
      <div class="grid2">
        <label class="field"><span>${esc(t('add.name'))}</span><input id="ad-name" type="text" autocomplete="off"></label>
        <label class="field"><span>${esc(t('add.user'))}</span><input id="ad-user" type="text" dir="ltr" spellcheck="false" autocomplete="off"></label>
      </div>
      <div class="grid2">
        <label class="field"><span>${esc(t('add.pass'))}</span>
          <span class="row tight"><input id="ad-pass" type="text" dir="ltr" value="${esc(pass)}"><button class="btn sm ghost" type="button" data-act="gen">${esc(t('add.gen'))}</button></span>
        </label>
        <label class="field"><span>${esc(t('add.devices'))}</span><input id="ad-dev" type="number" min="1" max="5" value="1"></label>
      </div>
      <div class="grid2">
        <label class="field"><span>${esc(t('add.until'))}</span><input id="ad-until" type="date" value="${esc(addMonths(todayStr(), 1))}"></label>
        <div class="field"><span>${esc(t('add.pkgs'))}</span>
          <div class="chips">
            ${mine.length ? mine.map((p) => `<label class="chipcheck"><input type="checkbox" data-pkg="${esc(p._id)}" value="${esc(p._id)}"><span>${esc(p.title || p._id)}</span></label>`).join('') : `<span class="hint">${esc(t('me.pkgs'))}: —</span>`}
          </div>
        </div>
      </div>
      <div class="formfoot">
        <button class="btn primary" type="submit" ${state.busy ? 'disabled' : ''}>${esc(t('add.go'))}</button>
      </div>
    </form>
  </div>`;
}

/* ---------- activity ---------- */
function logView() {
  const rows = state.log;
  return `
  ${errBox(state.errs && state.errs.log, t('log.title'))}
  <div class="panel tablewrap">
    <table>
      <thead><tr><th>${esc(t('log.when'))}</th><th>${esc(t('log.what'))}</th><th>${esc(t('log.detail'))}</th></tr></thead>
      <tbody>
        ${rows.length ? rows.map((l) => `<tr>
          <td class="small">${esc(fmtTime(l.ts))}</td>
          <td class="small">${esc(l.action || '')} · ${esc(l.target || '')}</td>
          <td class="small">${esc(l.detail || '')}</td>
        </tr>`).join('') : `<tr><td colspan="3" class="empty">${esc(t('log.empty'))}</td></tr>`}
      </tbody>
    </table>
  </div>`;
}

/* ---------- support ---------- */
function supportView() {
  return `
  <div class="settings">
    <section class="card">
      <div class="cardhead">${esc(t('support.title'))}</div>
      <p class="hint" style="margin:0 0 12px">${esc(t('support.note'))}</p>
      <div class="support">
        <a class="btn ghost" href="${esc(SUPPORT.whatsapp)}" target="_blank" rel="noopener">${esc(t('support.wa'))}</a>
        <a class="btn ghost" href="${esc(SUPPORT.telegram)}" target="_blank" rel="noopener">${esc(t('support.tg'))}</a>
        <a class="btn ghost" href="${esc(SUPPORT.email)}" target="_blank" rel="noopener">${esc(t('support.mail'))}</a>
      </div>
    </section>
  </div>`;
}

/* ---------- my settings ---------- */
function meView() {
  const mine = myPackages();
  const used = (state.staff.devices || []).length;
  const max = Number(state.staff.maxDevices || 1);
  return `
  <div class="settings">
    <section class="card">
      <div class="cardhead">${esc(t('me.account'))}</div>
      <div class="kv">
        <div class="k">${esc(t('me.name'))}</div><div class="v">${esc(state.staff.name || '')}</div>
        <div class="k">${esc(t('me.user'))}</div>
        <div class="v"><span class="mono">${esc(state.staff.username || '')}</span></div>
        <div class="k">${esc(t('me.pkgs'))}</div><div class="v">${state.staff.allPackages ? esc(t('me.all')) : esc(mine.map((p) => p.title || p._id).join(', ') || '—')}</div>
        <div class="k">${esc(t('me.devices'))}</div><div class="v">${esc(t('me.devices.used', { n: used, max: max }))}</div>
      </div>
    </section>

    <section class="card">
      <div class="cardhead">${esc(t('me.prefs'))}</div>
      <div class="rowlist">
        <div class="rowitem"><span>${esc(t('me.theme'))} <em class="swlab">${state.prefs.theme === 'dark' ? esc(t('me.dark')) : esc(t('me.light'))}</em></span>
          <label class="switch"><input type="checkbox" data-pref="theme" ${state.prefs.theme === 'dark' ? 'checked' : ''}><span></span></label></div>
        <div class="rowitem"><span>${esc(t('me.lang'))} <em class="swlab">${state.prefs.lang === 'ar' ? 'العربية' : 'English'}</em></span>
          <label class="switch"><input type="checkbox" data-pref="lang" ${state.prefs.lang === 'en' ? 'checked' : ''}><span></span></label></div>
        <div class="rowitem"><span>${esc(t('upd.check'))} <em class="swlab">${esc(CFG.version)}</em></span>
          <button class="btn sm ghost" data-act="updcheck" ${state.updBusy ? 'disabled' : ''}>${esc(state.updBusy ? t('upd.checking') : t('upd.checkBtn'))}</button></div>
        ${state.updErr ? `<div class="rowitem"><span class="upderr">${esc(t('upd.err'))} <em class="swlab">${esc(state.updErr)}</em></span>
          <button class="btn sm ghost" data-act="updcheck">${esc(t('upd.retry'))}</button></div>` : ''}
      </div>
    </section>

    <section class="card">
      <button class="btn danger wide" data-act="logout">${esc(t('me.logout'))}</button>
    </section>
  </div>`;
}

/* ---------- the update notice ---------- */
function updateModal() {
  const u = state.update || {};
  return `<div class="modal"><div class="sheet" style="max-width:440px">
    <h2>${esc(t('upd.title'))}</h2>
    <p class="hint">${esc(t('upd.body', { v: u.version || '', cur: CFG.version }))}</p>
    ${u.notes ? `<p class="hint" style="margin-top:6px">${esc(u.notes)}</p>` : ''}
    ${state.updErr ? `<div class="msg err" style="margin-top:10px">${esc(state.updErr)}</div>
      <div class="row end"><button class="btn primary" data-act="updgo">${esc(t('upd.retry'))}</button></div>`
    : `<div class="row end"><button class="btn primary" data-act="updgo">${esc(t('upd.go'))}</button></div>`}
  </div></div>`;
}

/* ---------- modals ---------- */
function modalView() {
  if (state.update && !state.updateSeen && !state.modal) return updateModal();
  const m = state.modal;
  if (!m) return '';
  if (m.kind === 'susp') {
    return `<div class="modal"><div class="sheet">
      <h2>${esc(t('act.suspend'))}</h2>
      <p>${esc(t('act.susp.q', { name: m.name }))}</p>
      <div class="row end"><button class="btn ghost" data-m="no">${esc(t('c.cancel'))}</button>
      <button class="btn danger" data-m="yes">${esc(t('act.suspend'))}</button></div>
    </div></div>`;
  }
  if (m.kind === 'react') {
    return `<div class="modal"><div class="sheet">
      <h2>${esc(t('act.reactivate'))}</h2>
      <p>${esc(t('act.react.q', { name: m.name }))}</p>
      <div class="row end"><button class="btn ghost" data-m="no">${esc(t('c.cancel'))}</button>
      <button class="btn primary" data-m="yes">${esc(t('act.reactivate'))}</button></div>
    </div></div>`;
  }
  if (m.kind === 'until') {
    return `<div class="modal"><div class="sheet">
      <h2>${esc(t('act.until.title', { name: m.name }))}</h2>
      <p class="hint">${esc(t('act.until.now', { d: fmtDayNice(m.until) }))}</p>
      <div class="row wrap" style="gap:8px">
        <button class="btn sm ghost" data-m="add1">${esc(t('act.until.add'))}</button>
        <button class="btn sm ghost" data-m="add3">${esc(t('act.until.add3'))}</button>
        <button class="btn sm ghost" data-m="add6">${esc(t('act.until.add6'))}</button>
        <button class="btn sm ghost" data-m="add12">${esc(t('act.until.add12'))}</button>
        <button class="btn sm ghost" data-m="sub1">${esc(t('act.until.sub'))}</button>
      </div>
      <label class="field" style="margin-top:12px"><span>${esc(t('act.until.set'))}</span><input type="date" id="un-date" value="${esc(m.until || todayStr())}"></label>
      <div class="row end"><button class="btn ghost" data-m="no">${esc(t('c.cancel'))}</button>
      <button class="btn primary" data-m="set">${esc(t('c.save'))}</button></div>
    </div></div>`;
  }
  if (m.kind === 'pkgs') {
    const mine = myPackages();
    return `<div class="modal"><div class="sheet">
      <h2>${esc(t('act.pkgs.title', { name: m.name }))}</h2>
      <p class="hint">${esc(t('act.pkgs.note'))}</p>
      <div class="checklist">
        ${mine.map((p) => `<label class="checkline"><input type="checkbox" data-mpkg="${esc(p._id)}" ${(m.pkgs || []).indexOf(p._id) >= 0 ? 'checked' : ''}><span class="t">${esc(p.title || p._id)} <span class="mono small">${esc(p._id)}</span></span></label>`).join('')}
      </div>
      <div class="row end"><button class="btn ghost" data-m="no">${esc(t('c.cancel'))}</button>
      <button class="btn primary" data-m="savepkgs">${esc(t('c.save'))}</button></div>
    </div></div>`;
  }
  if (m.kind === 'name') {
    const s = subById(m.id) || {};
    return `<div class="modal"><div class="sheet">
      <h2>${esc(t('name.title'))}</h2>
      <p class="hint">${esc(t('name.hint'))}</p>
      <label class="field"><span>${esc(t('th.name'))}</span><input id="rn-name" type="text" maxlength="60" value="${esc(s.name || '')}" autocomplete="off"></label>
      <div class="row end"><button class="btn ghost" data-m="no">${esc(t('c.cancel'))}</button>
      <button class="btn primary" data-m="savename">${esc(t('c.save'))}</button></div>
    </div></div>`;
  }
  if (m.kind === 'subdev') {
    const s = subById(m.id) || {};
    const devs = Array.isArray(s.devices) ? s.devices : [];
    const max = Math.max(1, Math.min(5, Math.floor(Number(s.maxDevices) || 1)));
    const rows = devs.length
      ? `<div class="devlist">${devs.map((d) => `<div class="devrow">
           <span class="mono" dir="ltr">${esc(String(d))}</span>
           <span class="spacer"></span>
           <button class="btn sm ghost" data-m="copydev" data-dev="${esc(String(d))}">${esc(t('act.dev.copyid'))}</button>
           <button class="btn sm danger" data-m="deldev" data-dev="${esc(String(d))}">${esc(t('act.dev.remove'))}</button>
         </div>`).join('')}</div>`
      : `<p class="hint">${esc(t('act.dev.none'))}</p>`;
    return `<div class="modal"><div class="sheet">
      <h2>${esc(t('act.dev.title', { name: m.name }))}</h2>
      <p class="hint">${esc(t('act.dev.used', { n: devs.length, max }))}</p>
      ${rows}
      <label class="field" style="margin-top:14px"><span>${esc(t('add.devices'))}</span><input type="number" id="sd-n" min="1" max="5" step="1" value="${max}"></label>
      <p class="hint">${esc(t('act.dev.hint'))}</p>
      <div class="row end"><button class="btn ghost" data-m="no">${esc(t('c.cancel'))}</button>
      <button class="btn primary" data-m="savedev">${esc(t('c.save'))}</button></div>
    </div></div>`;
  }
  if (m.kind === 'creds') {
    return `<div class="modal"><div class="sheet">
      <h2>${esc(t('add.done', { u: m.user }))}</h2>
      <div class="copybox mono" dir="ltr">${esc(m.user)}<br>${esc(m.pass)}</div>
      <div class="row end"><button class="btn primary" data-m="copycreds">${esc(t('add.copy'))}</button>
      <button class="btn ghost" data-m="no">${esc(t('c.close'))}</button></div>
    </div></div>`;
  }
  return '';
}

/* ---------- events ---------- */
function wire() {
  const app = document.getElementById('app');

  const lf = document.getElementById('loginform');
  if (lf) {
    lf.addEventListener('submit', (e) => {
      e.preventDefault();
      doLogin(document.getElementById('lg-user').value, document.getElementById('lg-pass').value);
    });
  }

  const af = document.getElementById('addform');
  if (af) {
    af.addEventListener('submit', (e) => {
      e.preventDefault();
      const packages = Array.from(document.querySelectorAll('[data-pkg]')).filter((c) => c.checked).map((c) => c.value);
      actAdd({
        name: document.getElementById('ad-name').value,
        user: document.getElementById('ad-user').value,
        pass: document.getElementById('ad-pass').value,
        until: document.getElementById('ad-until').value,
        maxDevices: Number(document.getElementById('ad-dev').value || 1),
        packages,
      });
    });
  }

  const q = document.getElementById('q');
  if (q) {
    q.addEventListener('input', () => {
      state.q = q.value;
      const tbody = document.querySelector('tbody');
      if (tbody) {
        const rows = filteredSubs();
        tbody.innerHTML = rows.length ? rows.map(rowView).join('') : `<tr><td colspan="8" class="empty">${esc(t('empty.subs'))}</td></tr>`;
      }
    });
  }

  document.querySelectorAll('[data-pref]').forEach((el) => {
    el.addEventListener('change', () => {
      const k = el.dataset.pref;
      if (k === 'theme') state.prefs.theme = el.checked ? 'dark' : 'light';
      if (k === 'lang') state.prefs.lang = el.checked ? 'en' : 'ar';
      savePrefs(); render();
    });
  });

  app.onclick = (e) => {
    const b = e.target.closest('[data-act],[data-m]');
    if (!b) return;
    const act = b.dataset.act;
    const m = b.dataset.m;
    const id = b.dataset.id;

    if (m) {
      const modal = state.modal || {};
      if (m === 'no') { state.modal = null; render(); return; }
      if (m === 'yes') { modal.kind === 'susp' ? actSuspend(modal.id) : actReactivate(modal.id); return; }
      if (m === 'add1' || m === 'add3' || m === 'add6' || m === 'add12') {
        const n = { add1: 1, add3: 3, add6: 6, add12: 12 }[m];
        actUntil(modal.id, addMonths(modal.until || todayStr(), n));
        return;
      }
      if (m === 'sub1') { actUntil(modal.id, addMonths(modal.until || todayStr(), -1)); return; }
      if (m === 'set') { actUntil(modal.id, document.getElementById('un-date').value); return; }
      if (m === 'savepkgs') {
        const picked = Array.from(document.querySelectorAll('[data-mpkg]')).filter((c) => c.checked).map((c) => c.value);
        if (!picked.length) { toast(t('act.pkgs.empty'), 'err'); return; }
        actPackages(modal.id, picked);
        return;
      }
      if (m === 'savename') { actRename(modal.id, document.getElementById('rn-name').value); return; }
      if (m === 'copydev') { copyText(b.dataset.dev || ''); return; }
      if (m === 'deldev') { actSubDelDevice(modal.id, b.dataset.dev || ''); return; }
      if (m === 'savedev') {
        const n = Math.floor(Number(document.getElementById('sd-n').value));
        if (!(n >= 1 && n <= 5)) { toast(t('act.dev.bad'), 'err'); return; }
        actSubDevices(modal.id, n);
        return;
      }
      if (m === 'copycreds') { copyText(modal.user + ' / ' + modal.pass); return; }
      return;
    }

    if (act === 'tab') { state.view = b.dataset.tab; state.modal = null; state.updErr = ''; render(); return; }
    if (act === 'logout') { doLogout(); return; }
    if (act === 'lang') { state.prefs.lang = state.prefs.lang === 'ar' ? 'en' : 'ar'; savePrefs(); render(); return; }
    if (act === 'theme') { state.prefs.theme = state.prefs.theme === 'dark' ? 'light' : 'dark'; savePrefs(); render(); return; }
    if (act === 'gen') { state.passDraft = randomPass(); const el = document.getElementById('ad-pass'); if (el) el.value = state.passDraft; return; }
    if (act === 'updcheck') { checkUpdate(true); return; }
    if (act === 'updgo') { startUpdate(); return; }
    if (act === 'name') { state.modal = { kind: 'name', id }; render(); return; }
    if (act === 'del') { actDeleteSub(id); return; }
    if (act === 'susp') { const s = subById(id); state.modal = { kind: 'susp', id, name: s ? (s.name || s._id) : id }; render(); return; }
    if (act === 'react') { const s = subById(id); state.modal = { kind: 'react', id, name: s ? (s.name || s._id) : id }; render(); return; }
    if (act === 'until') { const s = subById(id); state.modal = { kind: 'until', id, name: s ? (s.name || s._id) : id, until: (s && s.until) || todayStr() }; render(); return; }
    if (act === 'pkgs') { const s = subById(id); state.modal = { kind: 'pkgs', id, name: s ? (s.name || s._id) : id, pkgs: (s && s.packages) || [] }; render(); return; }
    if (act === 'subdev') { const s = subById(id); state.modal = { kind: 'subdev', id, name: s ? (s.name || s._id) : id, maxDevices: (s && s.maxDevices) || 1 }; render(); return; }
  };
}

boot();
