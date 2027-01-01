/**
 * CentMemo web app. Vanilla JS (Decision 001), one IIFE.
 * Views are <section> elements; the hash is the route:
 *   #/unexamined  #/ledger/2026-11  #/t/<id>  #/setting/<name>  #/story/<month|value:id>
 *   #/import  #/settings
 * All network calls go through API (js/api.js). DOM text is set with
 * textContent; nothing from the database is ever parsed as HTML.
 */
(function () {
  'use strict';

  const $ = (id) => document.getElementById(id);
  const M = window.CentMoney;

  function h(tag, attrs, ...kids) {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(attrs || {})) {
      if (v == null || v === false) continue;
      if (k === 'class') el.className = v;
      else if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
      else el.setAttribute(k, v === true ? '' : v);
    }
    for (const kid of kids.flat()) if (kid != null && kid !== false) el.append(kid.nodeType ? kid : String(kid));
    return el;
  }
  // Like replaceChildren, but with h()'s rules: lists are spread, and null or false
  // is nothing. replaceChildren itself prints "null" and turns a list into text.
  function fill(el, ...kids) {
    el.replaceChildren(...kids.flat().filter((k) => k != null && k !== false && k !== ''));
  }
  // W4: a memo shown whole, its styles drawn; CentMemoText escapes every character typed.
  function memoBlock(md) {
    const el = h('div', { class: 'story-text memo-text' });
    el.innerHTML = CentMemoText.html(md);
    return el;
  }
  // DESIGN W: two columns when there is room, one after the other when there is not.
  // `side` stands left unless the page says otherwise (the purchase desk's is right).
  function split(side, main) {
    return h('div', { class: 'split' }, h('div', { class: 'split-side' }, side), h('div', { class: 'split-main' }, main));
  }
  // Settings: each heading and what follows it, side by side when there is room.
  function sections(kids) {
    const out = [];
    for (const k of kids.filter((x) => x != null && x !== '')) {
      if (k.tagName === 'H2') out.push(h('section', { class: 'set' }, k, h('div', { class: 'set-body' })));
      else out[out.length - 1].lastChild.append(k);
    }
    return out;
  }
  function icon(name) {
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.setAttribute('aria-hidden', 'true');
    const use = document.createElementNS('http://www.w3.org/2000/svg', 'use');
    use.setAttribute('href', '#i-' + name);
    svg.append(use);
    return svg;
  }
  const money = (minor, cur) => M.formatMinor(minor, cur || 'USD');
  // D8: Apple Card's category words for every event (plain_category, in the database).
  const catOf = (t) => t.plain_category || t.category || '';
  // A row's date: the year only when it isn't this one (DESIGN W2).
  function rowDate(iso) {
    const full = niceDate(iso);
    return iso && iso.slice(0, 4) === String(new Date().getUTCFullYear()) ? full.replace(/, \d{4}$/, '') : full;
  }
  function niceDate(iso) {
    const [y, m, d] = iso.split('-').map(Number);
    return new Date(Date.UTC(y, m - 1, d)).toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric', timeZone: 'UTC' });
  }
  function monthName(ym) {
    const [y, m] = ym.split('-').map(Number);
    return new Date(Date.UTC(y, m - 1, 1)).toLocaleDateString('en-US', { month: 'long', year: 'numeric', timeZone: 'UTC' });
  }
  function stepMonth(ym, n) {
    const [y, m] = ym.split('-').map(Number);
    const d = new Date(Date.UTC(y, m - 1 + n, 1));
    return d.toISOString().slice(0, 7);
  }
  // The person's own month, not UTC's: a December 31 evening in Denver is still December.
  const thisMonth = () => { const d = new Date(); return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0'); };
  // D8: a Setting's key is its cleaned name; the person's rename, when there is one, is what shows.
  let NAMES = {};
  const placeKey = (t) => CentMoney.cleanMerchant(t.merchant || t.description) || 'Unknown';
  const merchantOf = (t) => NAMES[placeKey(t)] || placeKey(t);
  // D8: the store tile, the same initials as the iPhone; the mark and its symbol say what
  // kind of purchase it was (Decision 080).
  function tile(t, big) {
    const name = merchantOf(t);
    const kind = CentMoney.categoryFamily(catOf(t));
    return h('span', { class: 'tile' + (big ? ' tile-big' : ''), 'aria-hidden': 'true', style: '--tile-hue: var(' + (kind ? '--color-category-' + kind : '--color-text-muted') + ')' },
      CentMoney.merchantInitials(name), kind ? icon('kind-' + kind) : null);
  }

  /* ---- Four states (universal-feature-states) ---- */
  // A refresh behind a drawn page keeps what is there.
  let quiet = false;
  function loading(body) { if (!quiet) fill(body, h('p', { class: 'state state-loading', role: 'status' }, 'Loading…')); }
  function empty(body, text, action) { fill(body, h('div', { class: 'state state-empty' }, h('p', {}, text), action || null)); }
  const unreachable = (err) => !navigator.onLine ? 'You\'re offline.'
    : /Failed to fetch|NetworkError|Load failed/i.test((err && err.message) || '') ? 'CentMemo couldn\'t reach its server.' : null;
  function failed(body, err, retry) {
    fill(body, h('div', { class: 'banner banner-error', role: 'alert' },
      h('span', {}, unreachable(err) || (err && err.message) || 'Something went wrong.'),
      retry ? h('button', { class: 'btn btn-small', onclick: retry }, 'Try again') : null));
  }
  // DESIGN E8: a problem on the memo page stays in sight, pinned above the tabs.
  function memoProblem(text) {
    const bar = $('memo-banner');
    fill(bar, text ? [icon('alert'), h('span', {}, text),
      h('button', { type: 'button', class: 'icon-btn', 'aria-label': 'Dismiss', onclick: () => memoProblem('') }, icon('close'))] : null);
    bar.hidden = !text;
  }
  // DESIGN Q: what can't be undone is asked in a native dialog, in the iPhone's words.
  function ask({ title, message, keep, act, run }) {
    const no = h('button', { type: 'button', class: 'btn', autofocus: true, 'data-keep': '' }, keep);
    const yes = h('button', { type: 'button', class: 'btn btn-danger', 'data-act': '' }, act);
    const box = h('dialog', { class: 'ask', 'aria-labelledby': 'ask-title', 'aria-describedby': 'ask-text' },
      h('h2', { id: 'ask-title', class: 'section-heading' }, title), h('p', { id: 'ask-text' }, message),
      h('div', { class: 'actions' }, no, yes));
    no.addEventListener('click', () => box.close());
    // A press beside the buttons leaves the focus where it was.
    box.addEventListener('mousedown', (e) => { if (!e.target.closest('button')) e.preventDefault(); });
    // The second click of a double-click on the button that asked never answers.
    yes.addEventListener('click', (e) => { if (e.detail > 1) return; box.close(); run(); });
    box.addEventListener('close', () => box.remove());
    document.body.append(box);
    box.showModal();
  }
  // Whether this browser lets CentMemo keep an unsent memo.
  function canKeep() {
    try { localStorage.setItem('cm_can_keep', '1'); localStorage.removeItem('cm_can_keep'); return true; } catch (_) { return false; }
  }
  function updateOnline() {
    $('offline-banner').textContent = canKeep() ? 'You\'re offline. Memos you write are kept in this browser and sent when you\'re back.'
      : 'You\'re offline. Memos can\'t be kept in this browser.';
    $('offline-banner').hidden = navigator.onLine;
  }
  window.addEventListener('online', updateOnline);
  window.addEventListener('offline', updateOnline);

  /* ---- Navigation ---- */
  const TABS = [
    { id: 'unexamined', label: 'Unexamined', icon: 'inbox', href: '#/unexamined' },
    { id: 'ledger', label: 'Narrative', icon: 'list', href: '#/ledger' },
    { id: 'story', label: 'Story', icon: 'book', href: '#/story' },
    { id: 'import', label: 'Import', icon: 'import', href: '#/import' },
    { id: 'settings', label: 'Settings', icon: 'gear', href: '#/settings' },
  ];
  function buildTabs() {
    document.querySelectorAll('.tabs').forEach((nav) => {
      fill(nav, ...TABS.map((t) => h('a', { class: 'tab', href: t.href, 'data-tab': t.id }, icon(t.icon), h('span', {}, t.label))));
    });
  }
  function showView(id, tab) {
    document.querySelectorAll('.view').forEach((v) => { v.hidden = v.id !== 'view-' + id; });
    document.querySelectorAll('.tab').forEach((a) => {
      if (a.dataset.tab === tab) a.setAttribute('aria-current', 'page'); else a.removeAttribute('aria-current');
    });
    return $('view-' + id).querySelector('[data-body]');
  }

  let lastList = '#/unexamined';
  let depth = 0;
  let visit = 0;
  const VIEWS = { ledger: 'ledger', story: 'story', import: 'import', settings: 'settings' };
  const shown = (el) => el.getClientRects().length > 0;
  const listRows = (view) => [...view.querySelectorAll('a.row, a.trow')].filter(shown);

  // The draft is already kept in this browser, so the next page draws at once and the
  // send goes on behind it. `from` is true when the address changed (a link, or Back).
  async function route(from) {
    const held = history.state;
    if (held && held.depth) depth = held.depth;
    else history.replaceState({ depth: ++depth }, '');
    // Only a page come back to has somewhere to return to.
    const back = from === true && held && held.depth ? held : null;
    const parts = (location.hash.replace(/^#\/?/, '') || 'unexamined').split('/');
    const [name, arg] = parts;
    const view = name === 't' && arg ? 'txn' : name === 'setting' && arg ? 'setting' : VIEWS[name] || 'unexamined';
    const mine = ++visit;
    const leaving = leaveMemo ? leaveMemo() : null;
    leaveMemo = null;
    resend = null;
    memoProblem('');
    // A question asked on the page being left is not answered on the next one.
    document.querySelectorAll('dialog.ask').forEach((d) => d.close());
    const body = showView(view, view === 'txn' || view === 'setting' ? null : view);
    $('main-content').scrollTop = 0;
    // Import clears now, not after the waits below, which would wipe a file already chosen.
    if (view === 'import') importView(); else loading(body);
    const sending = flush(leaving);
    const draw = () => {
      if (view === 'ledger') { lastList = location.hash; return ledgerView(arg); }
      if (view === 'txn') return txnView(arg);
      if (view === 'setting') return settingView(decodeURIComponent(arg));
      if (view === 'story') { lastList = location.hash; return storyView(arg ? decodeURIComponent(arg) : null); }
      if (view === 'import') return null;
      if (view === 'settings') return settingsView();
      lastList = '#/unexamined';
      return unexaminedView();
    };
    try {
      try { NAMES = await API.settingNames(); } catch (_) { NAMES = {}; }
      try { THEME_COLORS = CentThemes.assignColors(await API.values()); } catch (_) { THEME_COLORS = {}; }
      if (mine !== visit) return;
      await draw();
      if (mine !== visit) return;
      arrive(view, arg, back);
      // What was just sent shows in the lists.
      if (await sending && mine === visit && ['unexamined', 'ledger', 'story'].includes(view)) {
        const focused = $('view-' + view).contains(document.activeElement) && document.activeElement.getAttribute('href');
        quiet = true;
        const again = draw();
        quiet = false;
        await again;
        if (focused && mine === visit) listRows($('view-' + view)).find((a) => a.getAttribute('href') === focused)?.focus({ preventScroll: true });
      }
    } catch (err) {
      console.error(err);
    }
  }
  // Each page names itself and takes the keyboard, so a screen reader hears the change.
  // A page come back to keeps the person's place instead. No store's name in a title:
  // titles stay in a shared browser's history.
  function arrive(view, arg, back) {
    const el = $('view-' + view);
    const month = (ym) => (/^\d{4}-\d{2}$/.test(ym || '') ? ', ' + monthName(ym) : '');
    document.title = ({ unexamined: 'Unexamined', ledger: 'Narrative' + month(el.dataset.month), txn: 'Memo', setting: 'Setting',
      story: 'Story' + (arg === 'all' ? ', Every memo' : month(el.dataset.month)), import: 'Import', settings: 'Settings' })[view] + ' | CentMemo';
    if (back && back.top != null) {
      $('main-content').scrollTop = back.top;
      const rows = listRows(el);
      // A row that now has its memo is gone from Unexamined; the next one stands in its place.
      const row = back.row && (rows.find((a) => a.getAttribute('href') === back.row) || rows[Math.min(back.index, rows.length - 1)]);
      if (row) return row.focus({ preventScroll: true });
    }
    if (el.contains(document.activeElement)) return;
    const heading = el.querySelector('h1');
    if (heading) heading.tabIndex = -1;
    (heading || $('main-content')).focus({ preventScroll: true });
  }
  // Kept before a link in the page is followed, for Back.
  $('main-content').addEventListener('click', (e) => {
    const link = e.target.closest('a[href^="#/"]');
    if (!link) return;
    const rows = listRows(link.closest('.view'));
    history.replaceState({ ...history.state, top: $('main-content').scrollTop,
      row: rows.includes(link) ? link.getAttribute('href') : null, index: rows.indexOf(link) }, '');
  }, true);
  // The router reads any # as a page, so the skip link moves focus itself.
  document.querySelector('.skip-link').addEventListener('click', (e) => { e.preventDefault(); $('main-content').focus(); });

  /* ---- Rows ---- */
  function txnRow(t) {
    return h('a', { class: 'row', href: '#/t/' + t.id },
      tile(t),
      h('span', { class: 'row-main' },
        h('span', { class: 'row-title' }, merchantOf(t)),
        h('span', { class: 'row-sub' }, [rowDate(t.txn_date), catOf(t), t.status === 'pending' ? 'Pending' : null].filter(Boolean).join(' · '))),
      h('span', { class: 'row-amount' + (t.amount_minor > 0 ? ' is-credit' : '') }, money(t.amount_minor, t.currency)));
  }

  /* ---- Unexamined (home) ---- */
  // The words for each rule; human-written, Ben approves them (as SuggestionWords).
  // The question fits the purchase's moment first (Ben, 2026-11-23: State Farm
  // Insurance asked "What was the day about?"), then the rule's own question.
  const REASONS = { first_visit: 'Your first visit', biggest_month: 'A big one still waiting', busy_day: 'A busy day', year_ago: 'A year ago you wrote' };
  const PROMPTS = { first_visit: 'What brought you here?', biggest_month: 'What was it for?', busy_day: 'What was the day about?' };
  const MOMENTS = { meal: 'What was the occasion?', groceries: 'What were you making?', trip: 'Where were you headed?',
    ride: 'Where were you going?', fuel: 'Where was the drive taking you?', car: 'What did the car need?', outing: 'What did you see?',
    find: 'What did you find?', care: 'Who was it for?', gift: 'Who was it for?', giving: 'What moved you to give?', shop: 'What did you bring home?' };
  const promptFor = (s) => MOMENTS[s.moment] || PROMPTS[s.kind] || null;
  // One invitation at a time (as the iPhone's SuggestionCard): the question leads
  // over a pencil line, the place is the small print, and it ends on the act.
  function suggestionCard(s, t) {
    const prompt = s.memo_body ? null : promptFor(s);
    return h('a', { class: 'suggestion', href: '#/t/' + t.id, 'data-kind': s.kind },
      h('span', { class: 'suggestion-reason' }, REASONS[s.kind] || ''),
      s.memo_body ? h('span', { class: 'suggestion-quote' }, '\u201C' + CentMemoText.plain(s.memo_body) + '\u201D')
        : prompt ? h('span', { class: 'suggestion-prompt' }, prompt) : null,
      h('span', { class: 'suggestion-place' }, tile(t), h('span', { class: 'caption' }, merchantOf(t) + ' · ' + rowDate(t.txn_date)),
        h('span', { class: 'caption suggestion-amount' }, money(t.amount_minor, t.currency))),
      h('span', { class: 'suggestion-act' }, s.memo_body ? 'Read it again' : 'Write a memo'));
  }
  async function suggestionCards(rows, asked) {
    const out = [];
    for (const s of (await asked).slice(0, 3)) {
      const t = rows.find((r) => r.id === s.transaction_id) || await API.transaction(s.transaction_id).catch(() => null);
      if (t) out.push(suggestionCard(s, t));
    }
    if (out.length < 2) return out;
    let shown = 0;
    // In the card's corner (Ben, 2026-11-23): a sibling laid over the card, since a
    // button inside the card's link would open the event.
    const box = h('div', { class: 'suggestions has-another' }, out[0]);
    // The icon alone (Ben, 2026-11-23), named for screen readers.
    const another = h('button', { class: 'suggestion-another', type: 'button', 'data-another': '', 'aria-label': 'Another suggestion', title: 'Another suggestion' });
    another.innerHTML = '<svg viewBox="0 0 24 24" width="22" height="22" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 12a8 8 0 1 1-2.34-5.66"/><path d="M20 4v4h-4"/></svg>';
    another.addEventListener('click', () => { shown = (shown + 1) % out.length; fill(box, out[shown], another); });
    box.append(another);
    return [box];
  }

  /* ---- D14: starter themes (Ben's approved list), in Settings only (Ben, 2026-11-24) ---- */
  function starterRows(held, onAdd) {
    const have = new Set(held.map((v) => v.name.trim().toLowerCase()));
    return CentThemes.STARTERS.filter((t) => !have.has(t.name.toLowerCase())).map((t) => {
      // The color it would take if added now, by the same rule.
      const color = CentThemes.nextColor(held, t.name);
      const add = h('button', { type: 'button', class: 'btn btn-small' }, 'Add');
      add.addEventListener('click', () => onAdd(t, add));
      return h('li', { class: 'row row-static starter', 'data-starter': t.name },
        h('i', { class: 'theme-mark', style: 'background: var(--color-theme-' + color + ')' }),
        h('span', { class: 'starter-text' }, h('strong', {}, t.name), h('span', { class: 'caption' }, t.meaning)), add);
    });
  }
  async function unexaminedView() {
    const body = showView('unexamined', 'unexamined');
    const heading = $('h-unexamined');
    heading.textContent = 'Unexamined';
    loading(body);
    try {
      // Asked for together: neither waits for the other.
      const asked = API.suggestions().catch(() => []);
      const { rows, count } = await API.unexamined();
      if (!rows.length) {
        const any = await API.transactionCount();
        return any
          ? empty(body, 'Nothing is waiting for a memo.')
          : empty(body, 'Nothing in your Narrative yet.', h('a', { class: 'btn btn-primary', href: '#/import' }, 'Import a CSV'));
      }
      // D7: one invitation at a time, "Another" for the next of up to three; no
      // count of what is left (as the iPhone's SuggestionCard).
      const picks = await suggestionCards(rows, asked).catch(() => []);
      const invite = picks.length === 1 ? h('div', { class: 'suggestions' }, picks) : picks.length ? picks[0] : null;
      const list = [h('div', { class: 'list' }, rows.map((t) => txnRow(t))),
        count > rows.length ? h('p', { class: 'caption' }, 'Showing the newest ' + rows.length + '.') : null];
      fill(body, invite ? split([invite], list) : list);
    } catch (err) { failed(body, err, unexaminedView); }
  }

  // Cash back and interest into Apple Cash or Savings: details, hidden from the
  // Narrative by default (Ben, 2026-11-22), as LedgerEntry.isQuietDetail on the iPhone.
  const isQuietDetail = (t) => t.txn_type === 'deposit' || t.txn_type === 'interest';
  function quietToggle(list) {
    if (!list.length) return '';
    const box = h('details', { class: 'skipped quiet-details' }, h('summary', {}, list.length + ' deposits and interest hidden · Show'),
      h('div', { class: 'thread' }, list.map(threadRow)));
    return box;
  }

  // D9: show only some kinds of events; the same rule as the iPhone's NarrativeFilter.
  const filter = { show: 'all', theme: '', details: false, category: '' };
  const memoOf = (t) => t.memos && (Array.isArray(t.memos) ? t.memos[0] : t.memos);
  const themesOf = (t) => ((memoOf(t) || {}).memo_values || []).map((v) => v.life_values && v.life_values.name).filter(Boolean);
  function narrativeFilter(rows) {
    return rows.filter((t) => {
      if (t.skipped_at) return false;
      if (filter.category) {
        if (!CentMoney.isSpending(t) || CentMoney.categoryName(t) !== filter.category) return false;
      } else if (!filter.details && isQuietDetail(t)) return false;
      const written = !!(memoOf(t) && memoOf(t).body);
      if (filter.show === 'written' && !written) return false;
      if (filter.show === 'unwritten' && written) return false;
      return !filter.theme || themesOf(t).includes(filter.theme);
    });
  }
  // D11: the month by theme (as the iPhone's ThemeStrip / MonthStrip): money spent
  // under each written memo's first theme; a legend names every part.
  // D14: each theme's own color, by the shared rule (js/money/themes.js).
  let THEME_COLORS = {};
  const themeKey = (name) => {
    const k = String(name || '').trim().toLowerCase();
    return THEME_COLORS[k] || (CentThemes.STARTERS.find((s) => s.name.toLowerCase() === k) || {}).color
      || CentThemes.PALETTE[CentMoney.merchantHue(k, CentThemes.PALETTE.length)];
  };
  const themeHue = (name) => 'var(--color-theme-' + themeKey(name) + ')';
  // DESIGN C3.2: where a theme is only named, a dash of its color and the name, every theme.
  const themeNames = (names) => names.map((n) => h('span', { class: 'theme-name', style: '--hue: ' + themeHue(n) }, n));
  function monthStrip(rows) {
    const parts = CentMoney.byTheme(rows, themesOf);
    if (!parts.length) return '';
    const total = parts.reduce((a, p) => a + p.spent, 0);
    const hue = (p) => p.theme ? themeHue(p.theme) : 'var(--color-border)';
    return h('div', { class: 'month-strip' },
      h('div', { class: 'strip-bar', 'aria-hidden': 'true' },
        parts.map((p) => h('span', { style: 'flex: ' + (p.spent / total) + '; background: ' + hue(p) }))),
      h('ul', { class: 'strip-legend' }, parts.map((p) =>
        h('li', {}, h('i', { style: 'background: ' + hue(p) }), p.theme || 'No theme yet', ' ', h('span', { class: 'caption' }, money(p.spent, p.currency))))));
  }

  // DESIGN K1: the month by category beside the month before; a press shows those purchases.
  function categoryBox(ym, rows, draw) {
    const now = CentMoney.byCategory(rows);
    if (!now.length) return null;
    const last = stepMonth(ym, -1), lastName = monthName(last).split(' ')[0];
    const list = h('ul', { class: 'list categories' });
    let then = null;
    const totals = (parts) => CentMoney.byCurrency(parts.map((p) => ({ currency: p.currency, amount_minor: p.spent })));
    const row = (name, spent, before, category, currency) => h('li', {}, h('button', { type: 'button', class: 'category-row', 'data-category': category, 'aria-pressed': String(filter.category === category),
      onclick: () => { filter.category = category; draw(); } }, h('span', {}, name),
      h('span', { class: 'category-money' }, h('strong', {}, money(spent, currency)), before == null ? null : h('span', { class: 'caption' }, money(before, currency) + ' in ' + lastName))));
    const fillList = () => fill(list, ...totals(now).map((t) => row('All spending', t.minor, then && (totals(then).find((b) => b.currency === t.currency) || { minor: 0 }).minor, '', t.currency)),
      ...now.map((p) => row(p.category, p.spent, then && (then.find((b) => b.category === p.category && b.currency === p.currency) || { spent: 0 }).spent, p.category, p.currency)));
    fillList();
    const box = h('details', { class: 'by-category' }, h('summary', {}, 'By category'), list);
    box.addEventListener('toggle', async () => {
      if (!box.open) { if (filter.category) { filter.category = ''; draw(); } return; }
      if (then) return;
      try { then = CentMoney.byCategory(await API.month(last)); fillList(); } catch (_) { /* this month still shows */ }
    });
    return box;
  }

  function narrativeFilters(rows) {
    const thread = h('div', { class: 'thread' });
    // One place marks the chosen category, however the filter changed.
    const markCategory = () => document.querySelectorAll('#view-ledger .category-row').forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.category === filter.category)));
    const draw = () => {
      markCategory();
      const shown = narrativeFilter(rows);
      const narrowed = filter.theme || filter.show !== 'all' || filter.category;
      fill(thread, shown.length || !narrowed ? shown.map(threadRow) : h('div', { class: 'state state-empty' },
        h('p', {}, 'Nothing matches this filter.'),
        h('button', { type: 'button', class: 'btn btn-small', onclick: () => {
          filter.show = 'all'; filter.theme = ''; filter.category = ''; show.value = 'all'; theme.value = ''; draw();
        } }, 'Show all')));
    };
    const show = h('select', { id: 'filter-show', 'aria-label': 'Show' },
      ['all', 'written', 'unwritten'].map((v) => h('option', { value: v, selected: filter.show === v }, v[0].toUpperCase() + v.slice(1))));
    // A theme still chosen stays listed, so the menu never reads "Every theme" while it filters.
    const names = [...new Set(rows.flatMap(themesOf).concat(filter.theme || []))].sort();
    const theme = h('select', { id: 'filter-theme', 'aria-label': 'Theme' },
      h('option', { value: '' }, 'Every theme'), names.map((n) => h('option', { value: n, selected: filter.theme === n }, n)));
    const quiet = rows.filter((t) => !t.skipped_at && isQuietDetail(t)).length;
    const details = h('input', { type: 'checkbox', id: 'filter-details', checked: filter.details });
    show.addEventListener('change', () => { filter.show = show.value; draw(); });
    theme.addEventListener('change', () => { filter.theme = theme.value; draw(); });
    details.addEventListener('change', () => { filter.details = details.checked; draw(); });
    draw();
    return { thread, draw, controls:
      h('div', { class: 'filters', role: 'group', 'aria-label': 'Filter the Narrative' }, show, names.length ? theme : null,
        quiet ? h('label', { class: 'filter-check' }, details, ' ' + quiet + ' deposits and interest') : null) };
  }

  /* ---- The Narrative as a thread (D10), as on the iPhone's ThreadRow ---- */
  // On a Setting's own page (place: false) the rows leave out the place.
  function threadRow(t, opts) {
    const place = !(opts && opts.place === false);
    const memo = t.memos && (Array.isArray(t.memos) ? t.memos[0] : t.memos);
    const meta = rowDate(t.txn_date) + (place ? ' · ' + merchantOf(t) : '');
    if (!memo || !memo.body) {
      return h('a', { class: 'trow is-waiting', href: '#/t/' + t.id },
        h('span', { class: 'trow-mark', 'aria-hidden': 'true' }),
        h('span', { class: 'trow-meta' }, meta),
        h('span', { class: 'row-amount' + (t.amount_minor > 0 ? ' is-credit' : CentMoney.isSpending(t) ? ' is-unexamined' : '') }, money(t.amount_minor, t.currency)));
    }
    const theme = ((memo.memo_values || [])[0] || {}).life_values;
    const hue = theme ? themeHue(theme.name) : 'var(--color-primary)';
    return h('a', { class: 'trow is-written', href: '#/t/' + t.id, style: '--mark: ' + hue },
      h('span', { class: 'trow-mark', 'aria-hidden': 'true' }),
      h('span', { class: 'trow-body' },
        h('span', { class: 'trow-memo' }, CentMemoText.plain(memo.body)),
        h('span', { class: 'trow-meta' }, place ? tile(t) : null, meta, ...themeNames(themesOf(t)))));
  }

  /* ---- Ledger ---- */
  async function ledgerView(ym) {
    const body = showView('ledger', 'ledger');
    if (!ym || !/^\d{4}-\d{2}$/.test(ym)) {
      ym = (await API.latestMonth().catch(() => null)) || thisMonth();
      history.replaceState(history.state, '', '#/ledger/' + ym);
    }
    $('h-ledger').textContent = monthName(ym);
    $('view-ledger').dataset.month = ym;
    filter.category = '';
    loading(body);
    try {
      const [rows, first, latest] = await Promise.all([API.month(ym), API.firstMonth().catch(() => null), API.latestMonth().catch(() => undefined)]);
      // The arrows stop at the first month with purchases, and at this month or the latest one.
      const low = first || thisMonth(), high = latest && latest > thisMonth() ? latest : thisMonth();
      const step = (n) => document.querySelector('[data-month-step="' + n + '"]');
      step(-1).disabled = ym <= low;
      step(1).disabled = ym >= high;
      if (!rows.length) return empty(body, 'Nothing recorded in ' + monthName(ym) + '.',
        latest && latest !== ym ? h('a', { class: 'btn', href: '#/ledger/' + latest }, 'Go to ' + monthName(latest))
          : latest === null ? h('a', { class: 'btn btn-primary', href: '#/import' }, 'Import a CSV') : null);
      const live = rows.filter((t) => t.status !== 'rejected');
      const sum = (keep) => CentMoney.byCurrency(live.filter(keep)).map((c) => money(Math.abs(c.minor), c.currency));
      const spent = sum((t) => t.amount_minor < 0), received = sum((t) => t.amount_minor > 0);
      const amounts = (list) => h('dd', {}, list.length ? list.map((x) => h('span', { class: 'total' }, x)) : money(0));
      const written = rows.filter((t) => t.memos && (Array.isArray(t.memos) ? t.memos.length : t.memos)).length;
      // What Unexamined counts: a payment, a refund, or a skipped row never asks for a memo.
      const waiting = rows.filter((t) => !(t.memos && (Array.isArray(t.memos) ? t.memos.length : t.memos)) && t.amount_minor < 0 && t.status !== 'rejected' && !t.skipped_at).length;
      const story = narrativeFilters(rows);
      fill(body, split([
        h('dl', { class: 'totals' },
          h('div', {}, h('dt', {}, 'Spent'), amounts(spent)),
          h('div', {}, h('dt', {}, 'Paid or credited'), amounts(received)),
          h('div', {}, h('dt', {}, 'Memos'), h('dd', {}, written + ' of ' + (written + waiting)))),
        monthStrip(rows),
        categoryBox(ym, rows, story.draw),
        story.controls], [
        story.thread,
        rows.some((t) => t.skipped_at)
          ? h('details', { class: 'skipped' }, h('summary', {}, rows.filter((t) => t.skipped_at).length + ' skipped'),
              h('div', { class: 'list' }, rows.filter((t) => t.skipped_at).map((t) => txnRow(t))))
          : null]));
    } catch (err) { failed(body, err, () => ledgerView(ym)); }
  }
  document.querySelectorAll('[data-month-step]').forEach((b) => b.addEventListener('click', () => {
    const ym = $('view-ledger').dataset.month || thisMonth();
    location.hash = '#/ledger/' + stepMonth(ym, Number(b.dataset.monthStep));
  }));

  /* ---- W3 (Decision 069): a memo saves itself. What the person wrote is kept in this
     browser until the server has it, so a closed tab or a lost connection loses nothing. */
  // Reading localStorage throws where the browser blocks storage; the app still opens there.
  const outbox = CentOutbox.create((() => { try { return window.localStorage; } catch (_) { return null; } })());
  let leaveMemo = null;
  const whoAmI = async () => { const s = await API.session(); return s && s.user ? s.user.id : null; };
  // Writes on their way, by purchase, so no memo is ever being written twice at once.
  const inFlight = new Map();
  function track(id, write) {
    inFlight.set(id, write);
    const done = () => { if (inFlight.get(id) === write) inFlight.delete(id); };
    write.then(done, done);
    return write;
  }
  // Resolves to how many landed. One run at a time.
  let unsentRun = null;
  function sendUnsent(skip) {
    if (!unsentRun) {
      unsentRun = (async () => {
        let landed = 0;
        const who = await whoAmI();
        if (who) await outbox.sendAll(who, (id, d) => track(id, API.saveMemo(id, d.body, d.ids)).then(() => { landed++; }),
          (id) => id === skip || inFlight.has(id));
        return landed;
      })();
      const done = () => { unsentRun = null; };
      unsentRun.then(done, done);
    }
    return unsentRun;
  }
  // Behind a new page: the memo just left, then anything older. One that just failed
  // is not tried again straight away.
  async function flush(leaving) {
    try {
      const sent = leaving ? await leaving.done : false;
      return (await sendUnsent(leaving && !sent ? leaving.id : null)) + (sent ? 1 : 0);
    } catch (_) { return 0; }
  }
  // The open memo page's own send, for when the connection comes back.
  let resend = null;
  window.addEventListener('online', () => { if (resend) resend(); sendUnsent().catch(() => {}); });

  /* ---- One transaction: the memo is written here ---- */
  async function txnView(id) {
    const body = showView('txn', null);
    loading(body);
    try {
      // A write of this memo still on its way is read after it lands.
      await inFlight.get(id)?.catch(() => {});
      const [t, vals, who] = await Promise.all([API.transaction(id), API.values(), whoAmI()]);
      if (!t) return empty(body, 'This event isn\'t in your CentMemo.');
      const memo = t.memos && (Array.isArray(t.memos) ? t.memos[0] : t.memos);
      const chosen = new Set(memo ? (memo.memo_values || []).map((v) => v.value_id) : []);
      const area = h('textarea', { id: 'memo-body', class: 'field-input memo-input', rows: '6', maxlength: '10000' });
      const kept = outbox.read(who, id);
      area.value = kept ? kept.body : memo ? memo.body : '';
      if (kept) { chosen.clear(); kept.ids.forEach((v) => chosen.add(v)); }
      area.placeholder = 'What do you want to remember?';
      // W4: the format bar writes the memo's Markdown marks around the selection, or at the
      // start of each chosen line (Decision 069). Never underline: it is the share's mark.
      const wrap = (mark) => {
        const a = area.selectionStart, b = area.selectionEnd, v = area.value, sel = v.slice(a, b);
        if (sel.startsWith(mark) && sel.endsWith(mark) && sel.length >= mark.length * 2) {
          area.setRangeText(sel.slice(mark.length, sel.length - mark.length), a, b, 'select');
        } else if (v.slice(a - mark.length, a) === mark && v.slice(b, b + mark.length) === mark) {
          area.setRangeText(sel, a - mark.length, b + mark.length, 'select');
        } else {
          const lead = sel.match(/^\s*/)[0], trail = sel.match(/\s*$/)[0], core = sel.trim();
          area.setRangeText(lead + mark + core + mark + trail, a, b, 'select');
          if (!core) area.setSelectionRange(a + lead.length + mark.length, a + lead.length + mark.length);
        }
        area.focus(); area.dispatchEvent(new Event('input'));
      };
      const lineMark = (prefix) => {
        const v = area.value, a = v.lastIndexOf('\n', area.selectionStart - 1) + 1;
        let b = v.indexOf('\n', Math.max(area.selectionEnd, a)); if (b < 0) b = v.length;
        const lines = v.slice(a, b).split('\n').map((l) => l.replace(/^(## |# |- |\* |> )/, (m) => (m === prefix ? '\u0000' + m : m)));
        const all = lines.every((l) => l.startsWith('\u0000'));
        const next = lines.map((l) => {
          const bare = l.replace(/^\u0000?(## |# |- |\* |> )?/, '');
          return all ? bare : prefix + bare;
        }).join('\n');
        area.setRangeText(next, a, b, 'end');
        area.focus(); area.dispatchEvent(new Event('input'));
      };
      const fmt = (label, glyph, act, cls) => h('button', { type: 'button', class: 'fmt ' + (cls || ''), 'aria-label': label, title: label, onclick: act }, glyph);
      const formatBar = h('div', { class: 'format-bar', role: 'toolbar', 'aria-label': 'Format', 'aria-controls': 'memo-body' },
        fmt('Bold (Ctrl or \u2318 B)', 'B', () => wrap('**'), 'fmt-b'),
        fmt('Italic (Ctrl or \u2318 I)', 'I', () => wrap('*'), 'fmt-i'),
        fmt('Strikethrough', 'S', () => wrap('~~'), 'fmt-s'),
        fmt('Heading', 'H', () => lineMark('# ')),
        fmt('List', '\u2022', () => lineMark('- ')),
        fmt('Quote', '\u201C', () => lineMark('> ')));
      area.addEventListener('keydown', (e) => {
        if (!(e.metaKey || e.ctrlKey) || e.altKey) return;
        if (e.key === 'b') { e.preventDefault(); wrap('**'); }
        else if (e.key === 'i') { e.preventDefault(); wrap('*'); }
        else if (e.key === 'u') e.preventDefault();
      });
      // E1: only a failure speaks, under the memo.
      const status = h('p', { class: 'unsent', role: 'status' });

      // Skip (Decision 065): the web's version of the iPhone's swipe.
      const skipBtn = h('button', { type: 'button', class: 'btn btn-quiet', 'data-skip': '' }, t.skipped_at ? 'Bring back' : 'Skip');
      skipBtn.addEventListener('click', async () => {
        const skip = !t.skipped_at;
        skipBtn.disabled = true;
        memoProblem('');
        try {
          await API.setSkipped(t.id, skip);
          t.skipped_at = skip ? new Date().toISOString() : null;
          skipBtn.textContent = skip ? 'Bring back' : 'Skip';
        } catch (err) { memoProblem((skip ? 'CentMemo couldn\u2019t skip that. ' : 'CentMemo couldn\u2019t bring that back. ') + (unreachable(err) || 'Try again.')); }
        skipBtn.disabled = false;
      });
      const chips = h('div', { class: 'chips', role: 'group', 'aria-label': 'Themes' });
      function drawChips(list) {
        fill(chips, ...list.map((v) => {
          // W2: each theme in its own color, as a mark (DESIGN C3.2).
          const b = h('button', { type: 'button', class: 'chip', style: '--hue: ' + themeHue(v.name), 'aria-pressed': chosen.has(v.id) ? 'true' : 'false' }, v.name);
          b.addEventListener('click', () => {
            if (chosen.has(v.id)) chosen.delete(v.id); else chosen.add(v.id);
            b.setAttribute('aria-pressed', chosen.has(v.id) ? 'true' : 'false');
            soon();
          });
          return b;
        }));
      }
      drawChips(vals);
      // W1: no themes yet, so the starters are offered on the memo; a tap adds one
      // and gives it to this memo.
      const starters = h('div', { class: 'starter-offer' });
      const drawStarters = () => {
        if (vals.length) return fill(starters);
        fill(starters, h('p', { class: 'caption' }, 'Start with one of these, or name your own.'),
          h('div', { class: 'chips' }, CentThemes.STARTERS.map((st) => {
            const b = h('button', { type: 'button', class: 'chip chip-starter', style: '--hue: var(--color-theme-' + st.color + ')', 'aria-label': 'Add ' + st.name }, '+ ' + st.name);
            b.addEventListener('click', async () => {
              b.disabled = true;
              try {
                const v = await API.addValue(st.name);
                vals.push(v);
                THEME_COLORS = CentThemes.assignColors(await API.values());
                chosen.add(v.id); drawChips(vals); drawStarters(); soon();
              } catch (err) { b.disabled = false; memoProblem(themeRefused(err)); }
            });
            return b;
          })));
      };
      drawStarters();
      const newValue = h('input', { type: 'text', class: 'field-input field-inline', maxlength: '60', 'aria-label': 'New theme', placeholder: 'Add a theme' });
      const addBtn = h('button', { type: 'submit', class: 'btn btn-small', disabled: true }, 'Add');
      const addForm = h('form', { class: 'inline-form' }, newValue, addBtn);
      let adding = false;
      const ready = () => { addBtn.disabled = adding || !newValue.value.trim(); addBtn.textContent = adding ? 'Adding\u2026' : 'Add'; };
      newValue.addEventListener('input', ready);
      addForm.addEventListener('submit', async (e) => {
        e.preventDefault();
        const name = newValue.value.trim();
        if (!name || adding) return;
        adding = true; ready(); memoProblem('');
        try {
          const v = await API.addValue(name);
          vals.push(v); vals.sort((a, b) => a.name.localeCompare(b.name));
          THEME_COLORS = CentThemes.assignColors(await API.values());
          chosen.add(v.id); newValue.value = ''; drawChips(vals); drawStarters(); soon();
        } catch (err) { memoProblem(themeRefused(err)); }
        adding = false; ready();
      });

      // No Save button: a pause in the writing sends it; leaving the page or the tab sends
      // it at once. An empty memo is removed only on leaving, so clearing the words to
      // start again never drops the themes on the way. Only a failure speaks.
      const first = { body: memo ? memo.body.trim() : '', ids: [...(memo ? (memo.memo_values || []).map((v) => v.value_id) : [])].sort() };
      const now = () => ({ body: area.value, ids: [...chosen].sort() });
      const same = (a, b) => a.body.trim() === b.body.trim() && a.ids.join() === b.ids.join();
      const server = CentOutbox.onServer(first, same);
      let timer = null;
      async function send(leaving) {
        clearTimeout(timer);
        const d = now();
        if (server.has(d)) return outbox.forget(who, id);
        if (!leaving && !d.body.trim()) return;
        outbox.keep(who, id, d);
        try {
          await track(id, server.put(d, () => API.saveMemo(t.id, d.body, d.ids)));
          outbox.sent(who, id, d);
          fill(status);
          if (leaving) return true;
          // Share and Make a link read the saved memo, not the one this page opened with.
          const fresh = await API.transaction(t.id).catch(() => null);
          if (fresh) drawShare(fresh);
          return true;
        } catch (_) { fill(status, icon('cloud-off'), h('span', {}, canKeep() ? 'Not sent yet. It\'s kept in this browser.' : 'Not sent yet.')); }
        return false;
      }
      function soon() {
        clearTimeout(timer);
        // Taken back to what the server has: the abandoned draft must not be sent later.
        if (server.has(now())) outbox.forget(who, id);
        else outbox.keep(who, id, now());
        timer = setTimeout(() => send(false), 1200);
      }
      area.addEventListener('input', soon);
      const hidden = () => { if (document.visibilityState === 'hidden') send(true); };
      document.addEventListener('visibilitychange', hidden);
      // send() keeps the draft before it first waits, so leaving never loses it.
      leaveMemo = () => { document.removeEventListener('visibilitychange', hidden); return { id, done: send(true) }; };
      resend = () => send(false);
      if (kept) soon();

      const share = h('div', {});
      const drawShare = (row) => {
        const m = row.memos && (Array.isArray(row.memos) ? row.memos[0] : row.memos);
        if (!m || !m.body) return fill(share);
        const first = (m.memo_values || [])[0];
        fill(share, oneShare('Share this memo', sharePanel(row, m), linkPanel('memo', [row], first && first.life_values ? { name: first.life_values.name, id: first.value_id || first.life_values.id } : null)));
      };
      drawShare(t);

      // D6 (Decision 065): the Setting and the memo lead; the money and the
      // bank's facts are a footnote, as on the iPhone.
      const head = h('div', { class: 'txn-head' },
          tile(t, true),
          h('div', { class: 'txn-title' },
            h('h1', { id: 'h-txn', class: 'view-heading' }, merchantOf(t)),
            h('p', { class: 'caption' }, niceDate(t.txn_date) + ' · ',
              h('a', { href: '#/setting/' + encodeURIComponent(placeKey(t)), 'data-setting': '' }, 'Every visit')),
            placeLine(await API.settingPlaces().then((p) => p[placeKey(t)]).catch(() => null))));
      const parts = memoParts(t);
      // W3: the memo is the page; what belongs to it stands beside it when there is room.
      fill(body, h('div', { class: 'split split-desk' }, h('div', { class: 'split-main' }, [
        head,
        h('label', { class: 'field-label', for: 'memo-body' }, 'Memo'),
        formatBar,
        area,
        status,
        inkList(t.attachments) || '',
        parts.photos]), h('div', { class: 'split-side' }, [
        h('p', { class: 'field-label' }, 'Themes'),
        chips,
        starters,
        addForm,
        h('div', { class: 'actions' }, skipBtn),
        parts.files,
        h('details', { class: 'txn-details' },
          h('summary', {},
            h('span', { class: 'txn-amount' + (t.amount_minor > 0 ? ' is-credit' : '') }, money(t.amount_minor, t.currency)),
            ' ', h('span', { class: 'caption' }, [t.accounts && t.accounts.display_name, catOf(t)].filter(Boolean).join(' · '))),
          h('dl', { class: 'facts' },
            fact('Date', niceDate(t.txn_date)),
            t.posted_date && t.posted_date !== t.txn_date ? fact('Posted', niceDate(t.posted_date)) : null,
            catOf(t) ? fact('Category', catOf(t)) : null,
            t.txn_type ? fact('Type', t.txn_type) : null,
            t.status !== 'booked' ? fact('Status', t.status) : null,
            t.accounts ? fact('Account', t.accounts.display_name) : null,
            t.description && t.description !== t.merchant ? fact('Statement', t.description) : null))])),
        share);
    } catch (err) { failed(body, err, () => txnView(id)); }
  }
  const themeRefused = (err) => (err && err.code === '23505') || /duplicate|unique/i.test((err && err.message) || '') ? 'You already have that theme.'
    : unreachable(err) || 'CentMemo couldn\u2019t add that theme. Try again.';
  // D8: a Setting's page, every visit there as a thread (as the iPhone's SettingView).
  async function settingView(name) {
    const body = showView('setting', null);
    loading(body);
    try {
      const rows = (await API.atSetting(name)).filter((t) => !t.skipped_at);
      if (!rows.length) return empty(body, 'Nothing at ' + name + ' in your CentMemo.');
      const written = rows.filter((t) => { const m = t.memos && (Array.isArray(t.memos) ? t.memos[0] : t.memos); return m && m.body; }).length;
      const first = rows[rows.length - 1].txn_date;
      const shown = NAMES[name] || name;
      const heading = h('h1', { id: 'h-setting', class: 'view-heading' }, shown);
      // D8 renames: the person's name for this place; cleared, the bank's name returns.
      const rename = h('button', { class: 'btn btn-small', type: 'button', 'data-rename': '' }, 'Rename');
      rename.addEventListener('click', () => {
        const input = h('input', { type: 'text', value: shown, maxlength: '80', 'aria-label': 'Name for ' + name, 'data-rename-input': '' });
        const form = h('form', { class: 'rename-form' }, input, h('button', { class: 'btn btn-small', type: 'submit' }, 'Save'));
        form.addEventListener('submit', async (e) => {
          e.preventDefault();
          try { await API.renameSetting(name, input.value); NAMES = await API.settingNames(); settingView(name); } catch (err) { failed(body, err, () => settingView(name)); }
        });
        heading.replaceWith(form); rename.remove(); input.focus(); input.select();
      });
      fill(body, split([h('div', { class: 'txn-head' }, tile(rows[0], true),
          h('div', { class: 'txn-title' },
            heading,
            h('p', { class: 'caption', 'data-setting-summary': '' },
              [rows.length === 1 ? '1 visit' : rows.length + ' visits', rows.length > 1 ? 'since ' + niceDate(first) : null,
                written ? (written === 1 ? '1 memo' : written + ' memos') : null].filter(Boolean).join(' · ')),
            shown !== name ? h('p', { class: 'caption' }, 'On the statement: ' + name) : null,
            placeLine(await API.settingPlaces().then((p) => p[name]).catch(() => null)),
            rename))],
        [h('div', { class: 'thread' }, rows.map((t) => threadRow(t, { place: false })))]));
    } catch (err) { failed(body, err, () => settingView(name)); }
  }
  // D15: a confirmed place, as words and a link that opens Apple Maps there.
  function placeLine(p) {
    if (!p) return null;
    const href = 'https://maps.apple.com/?ll=' + p.lat.toFixed(6) + ',' + p.lon.toFixed(6) + '&q=' + encodeURIComponent(p.name);
    return h('p', { class: 'place-line', 'data-place': '' },
      h('a', { href, target: '_blank', rel: 'noopener' }, p.name), p.address ? h('span', { class: 'caption' }, ' · ' + p.address) : null);
  }
  // N4 (DESIGN S): the person designs their share. The card is drawn from the memo,
  // the Setting, the date and the themes; it is never given an amount.
  const SHARE_NAMES = { page: 'Page', setting: 'Setting', theme: 'Theme', words: 'Words', paper: 'Paper', night: 'Night', themeColor: 'Theme color', square: 'Square', tall: 'Tall', wide: 'Wide', cover: 'Cover', pages: 'Pages', lines: 'Lines', underline: 'Underline', double: 'Two lines', circle: 'Circle', highlight: 'Highlight' };
  const THEME_HEX = { clay: ['#A33E25', '#FCA48D'], persimmon: ['#964D09', '#FEA668'], ochre: ['#815C0A', '#E9B452'], olive: ['#686800', '#C3C55A'], moss: ['#2F751D', '#90D281'], sage: ['#1B735B', '#54D8B1'], teal: ['#157171', '#2AD7D7'], sky: ['#006D91', '#60CCFC'], slate: ['#2F60B2', '#98BFFE'], iris: ['#6451AC', '#BCB3FA'], plum: ['#8A428E', '#E8A0EC'], rose: ['#9D3A67', '#FF99C2'], stone: ['#6F6964', '#B3ACA6'] };
  const themeOf = (n) => { const [color, dark] = THEME_HEX[themeKey(n)] || THEME_HEX.stone; return { name: n, color, dark }; };
  // The pieces both studios share: a choice, a switch, the words, and sending.
  function sharePick(c, prefix, legend, key, values, draw) {
    return h('fieldset', { class: 'share-set' }, h('legend', {}, legend),
      h('div', { class: 'share-opts' }, values.map((v) => {
        const box = h('input', { type: 'radio', name: prefix + key, id: prefix + key + '-' + v, checked: c[key] === v });
        box.addEventListener('change', () => { c[key] = v; draw(); });
        return h('label', {}, box, key === 'paper' && v === 'theme' ? SHARE_NAMES.themeColor : SHARE_NAMES[v]);
      })));
  }
  function shareShow(c, prefix, key, label, draw) {
    const box = h('input', { type: 'checkbox', id: prefix + key, checked: c[key] });
    box.addEventListener('change', () => { c[key] = box.checked; draw(); });
    return h('label', {}, box, label);
  }
  // The words that matter are the person's choice: first word, then last.
  function shareWords(text, get, set, draw) {
    const box = h('div', { class: 'share-words' });
    function paint(focus) {
      fill(box, CentShare.wordsOf(text).flatMap((w, i) => {
        const m = get(), on = m && i >= Math.min(...m) && i <= Math.max(...m);
        const b = h('button', { type: 'button', 'aria-pressed': on ? 'true' : 'false' }, w);
        b.addEventListener('click', () => { const n = get(); set(!n || n[0] !== n[1] ? [i, i] : [n[0], i]); paint(i); draw(); });
        return [b, document.createTextNode(' ')];
      }));
      if (focus != null) box.querySelectorAll('button')[focus].focus();
    }
    const clear = h('button', { type: 'button', class: 'btn btn-small btn-quiet' }, 'No mark');
    clear.addEventListener('click', () => { set(null); paint(); draw(); });
    paint();
    return [box, clear];
  }
  function shareSend(card, status) {
    const send = h('button', { type: 'button', class: 'btn btn-primary' }, 'Share');
    send.addEventListener('click', async () => {
      const blob = await new Promise((r) => card.toBlob(r, 'image/png'));
      const file = new File([blob], 'centmemo.png', { type: 'image/png' });
      try {
        if (navigator.canShare && navigator.canShare({ files: [file] })) { await navigator.share({ files: [file] }); status.textContent = ''; }
        else {
          const a = h('a', { href: URL.createObjectURL(blob), download: 'centmemo.png' }); a.click();
          setTimeout(() => URL.revokeObjectURL(a.href), 1000); status.textContent = 'Saved to your downloads.';
        }
      } catch (_) { /* the person closed the share sheet */ }
    });
    return send;
  }
  const shareFonts = () => (document.fonts ? Promise.all([document.fonts.load('400 40px Newsreader'), document.fonts.load('600 40px Newsreader')]) : Promise.resolve()).catch(() => {});
  // W6 (Decision 069): one Share. Inside it, a picture you send (nothing kept online) or a
  // page at centmemo.com you can turn off. The two studios stay whole beneath one switch.
  function oneShare(title, picture, page) {
    if (!page) return picture;
    const pick = (v, label) => h('label', { class: 'kind' }, h('input', { type: 'radio', name: 'share-kind-' + title, value: v, checked: v === 'picture' }), label);
    const fact = h('p', { class: 'caption share-fact' });
    const kinds = h('div', { class: 'share-kinds', role: 'radiogroup', 'aria-label': 'Share as' }, pick('picture', 'Picture'), pick('link', 'Link'));
    const outer = h('details', { class: 'one-share' }, h('summary', {}, title), kinds, fact, picture, page);
    const show = () => {
      const link = kinds.querySelector('input:checked').value === 'link';
      picture.hidden = link; page.hidden = !link;
      if (outer.open) { picture.open = !link; page.open = link; }
      fact.textContent = link ? 'A page at centmemo.com. You can turn it off.' : 'A picture you send. Nothing is kept online.';
    };
    kinds.addEventListener('change', show);
    outer.addEventListener('toggle', show);
    show();
    return outer;
  }

  function sharePanel(t, memo) {
    const names = (memo.memo_values || []).map((v) => v.life_values && v.life_values.name).filter(Boolean);
    const data = { memo: CentMemoText.plain(memo.body), setting: merchantOf(t), initials: CentMoney.merchantInitials(merchantOf(t)), date: niceDate(t.txn_date),
      themes: names.map(themeOf) };
    const c = { look: 'page', shape: 'square', paper: 'paper', showSetting: true, showDate: true, showThemes: true, pencil: 'underline', mark: null };
    const card = h('canvas', { class: 'share-canvas', role: 'img' }), status = h('span', { class: 'caption', role: 'status' });
    const draw = () => { CentShare.draw(card, data, c); card.setAttribute('aria-label', SHARE_NAMES[c.look] + ' card: ' + data.memo); pencil.hidden = c.look === 'words'; };
    const pick = (legend, key, values) => sharePick(c, 'share-', legend, key, values, draw), show = (key, label) => shareShow(c, 'share-', key, label, draw);
    const pencil = pick('Pencil', 'pencil', CentShare.PENCILS);
    shareFonts().then(draw);
    return h('details', { class: 'share-panel' }, h('summary', {}, 'Share this memo'),
      h('div', { class: 'share-studio' }, h('div', { class: 'share-stage' }, card),
        h('div', { class: 'share-choices' },
          h('fieldset', { class: 'share-set' }, h('legend', {}, 'Mark the words that matter'), shareWords(data.memo, () => c.mark, (m) => { c.mark = m; }, draw)),
          pencil, pick('Look', 'look', CentShare.LOOKS), pick('Color', 'paper', ['theme', 'paper', 'night'].filter((p) => p !== 'theme' || data.themes.length)), pick('Shape', 'shape', Object.keys(CentShare.SHAPES)),
          h('fieldset', { class: 'share-set' }, h('legend', {}, 'Show'), h('div', { class: 'share-opts' }, show('showSetting', 'Where'), show('showDate', 'When'), data.themes.length ? show('showThemes', 'Themes') : null)),
          h('div', { class: 'actions' }, shareSend(card, status), status))));
  }
  // N4 (DESIGN S6): a whole theme. Any memo can be left out; Lines is made of the
  // words the person underlines in each. Never an amount.
  function shareThemePanel(themeName, rows) {
    const memoOf = (t) => (Array.isArray(t.memos) ? t.memos[0] : t.memos) || {};
    const all = rows.map((t) => ({ memo: CentMemoText.plain(memoOf(t).body), setting: merchantOf(t), day: t.txn_date, date: niceDate(t.txn_date), mark: null, on: true }));
    const c = { look: 'cover', shape: 'square', paper: 'paper', showSetting: true, showDate: true, pencil: 'underline' };
    const card = h('canvas', { class: 'share-canvas', role: 'img' }), status = h('span', { class: 'caption', role: 'status' });
    const draw = () => {
      const memos = all.filter((m) => m.on), days = memos.map((m) => m.day).sort();
      const span = !days.length ? '' : days[0] === days[days.length - 1] ? niceDate(days[0]) : niceDate(days[0]) + ' to ' + niceDate(days[days.length - 1]);
      CentShare.drawTheme(card, { theme: themeOf(themeName), span, memos }, c);
      card.setAttribute('aria-label', themeName + ': ' + memos.map((m) => m.memo).join(' '));
      pencil.hidden = c.look !== 'pages';
    };
    const pick = (legend, key, values) => sharePick(c, 'share-theme-', legend, key, values, draw), show = (key, label) => shareShow(c, 'share-theme-', key, label, draw);
    const pencil = pick('Pencil', 'pencil', CentShare.PENCILS);
    const picks = all.map((m, i) => {
      const box = h('input', { type: 'checkbox', id: 'share-theme-' + i, checked: true });
      const words = h('div', { class: 'share-memo-words' }, shareWords(m.memo, () => m.mark, (v) => { m.mark = v; }, draw));
      box.addEventListener('change', () => { m.on = box.checked; words.hidden = !m.on; draw(); });
      return h('div', { class: 'share-memo' }, h('label', { class: 'filter-check' }, box, ' ' + m.setting + ', ' + m.date), words);
    });
    shareFonts().then(draw);
    return h('details', { class: 'share-panel', 'data-share-theme': '' }, h('summary', {}, 'Share this theme'),
      h('div', { class: 'share-studio' }, h('div', { class: 'share-stage' }, card),
        h('div', { class: 'share-choices' },
          pick('Look', 'look', CentShare.THEME_LOOKS), pencil, pick('Color', 'paper', ['theme', 'paper', 'night']), pick('Shape', 'shape', Object.keys(CentShare.SHAPES)),
          h('fieldset', { class: 'share-set' }, h('legend', {}, 'Show'), h('div', { class: 'share-opts' }, show('showSetting', 'Where'), show('showDate', 'When'))),
          h('fieldset', { class: 'share-set' }, h('legend', {}, 'Mark the words that matter'), picks),
          h('div', { class: 'actions' }, shareSend(card, status), status))));
  }
  /* ---- Make a link (DESIGN S7): every choice is the writer's, beside the reader's page ---- */
  function linkPanel(kind, rows, theme) {
    const memoOf = (t) => (Array.isArray(t.memos) ? t.memos[0] : t.memos) || {};
    const all = rows.slice(0, 100).map((t) => ({ txn: t.id, memo: CentMemoText.plain(memoOf(t).body), shown: merchantOf(t), shownWhen: niceDate(t.txn_date), place: '', when: '', mark: null, on: true, wallet: true }));
    const d = { paper: 'bold', pencil: 'underline', lead: 'memory', place: true, when: true, theme: true, cover: true, lines: true, mems: true };
    const page = h('div', { class: 'sp' }), status = h('p', { class: 'caption', role: 'status' }), made = h('div', { class: 'link-made' });
    const say = { from: '' };
    const on = () => all.filter((m) => m.on);
    function draw() {
      go.disabled = false;
      const items = on().map((m) => ({ memo: m.memo, place: d.place && m.place.trim() || null, when: d.when && m.when.trim() || null, mark: m.mark && [Math.min(...m.mark), Math.max(...m.mark)] }));
      CentStory.render(page, { kind, theme: theme && (kind === 'theme' || d.theme) ? { name: theme.name } : null, from: say.from.trim() || null, items, design: { ...d, color: theme ? themeKey(theme.name) : 'clay' } });
    }
    const pick = (legend, key, values) => h('fieldset', { class: 'share-set' }, h('legend', {}, legend), h('div', { class: 'share-opts' }, values.map(([v, label]) => {
      const box = h('input', { type: 'radio', name: 'link-' + key, id: 'link-' + key + '-' + v, checked: d[key] === v });
      box.addEventListener('change', () => { d[key] = v; draw(); });
      return h('label', {}, box, label);
    })));
    const check = (key, label) => { const box = h('input', { type: 'checkbox', id: 'link-' + key, checked: d[key] }); box.addEventListener('change', () => { d[key] = box.checked; draw(); }); return h('label', {}, box, label); };
    const field = (id, label, value, set, hint, max) => { const i = h('input', { type: 'text', id, class: 'field-input', value, maxlength: max, placeholder: hint, autocomplete: 'off' }); i.addEventListener('input', () => { set(i.value); draw(); }); return h('div', { class: 'link-field' }, h('label', { class: 'field-label', for: id }, label), i); };
    const choices = h('div', { class: 'share-choices' });
    function build() {
      const anyWallet = all.some((m) => m.wallet);
      fill(choices,
        h('fieldset', { class: 'share-set' }, h('legend', {}, 'Mark the words that matter'), all.map((m, i) => {
          const body = h('div', {}, shareWords(m.memo, () => m.mark, (v) => { m.mark = v; }, draw),
            field('link-place-' + i, 'Where', m.place, (v) => { m.place = v; }, 'The place, in your words', 80),
            field('link-when-' + i, 'When', m.when, (v) => { m.when = v; }, 'A date, a season, or nothing', 60));
          if (kind === 'memo') return body;
          const box = h('input', { type: 'checkbox', id: 'link-on-' + i, checked: true });
          box.addEventListener('change', () => { m.on = box.checked; body.hidden = !m.on; draw(); });
          return h('div', { class: 'share-memo' }, h('label', { class: 'filter-check' }, box, ' ' + m.shown + ', ' + m.shownWhen), body);
        })),
        anyWallet ? h('p', { class: 'caption' }, 'For Apple Card purchases, Where and When start empty. Apple’s rules don’t let CentMemo publish the store or the date, so you write them.') : null,
        pick('Pencil', 'pencil', [['underline', 'Underline'], ['double', 'Two lines'], ['circle', 'Circle'], ['highlight', 'Highlight']]),
        pick('Color', 'paper', [['bold', theme ? 'Theme color' : 'Bold'], ['paper', 'Paper'], ['night', 'Night']]),
        kind === 'memo' ? pick('What leads', 'lead', [['memory', 'The memory'], ['setting', 'The place']].concat(theme ? [['theme', 'The theme']] : []))
          : h('fieldset', { class: 'share-set' }, h('legend', {}, 'Parts of the page'), h('div', { class: 'share-opts' }, check('cover', 'Cover'), check('lines', 'Lines'), check('mems', 'Each memory'))),
        h('fieldset', { class: 'share-set' }, h('legend', {}, 'Show'), h('div', { class: 'share-opts' }, check('place', 'Where'), check('when', 'When'), kind === 'memo' && theme ? check('theme', 'Theme') : null)),
        field('link-from', 'Shared by', say.from, (v) => { say.from = v; }, 'Your name, or nothing', 60),
        h('p', { class: 'caption' }, 'Anyone with the link can read this page. It isn’t listed anywhere, and you can turn it off in Settings.'),
        h('div', { class: 'actions' }, go), status, made);
    }
    const go = h('button', { type: 'button', class: 'btn btn-primary' }, 'Make the link');
    go.addEventListener('click', async () => {
      const items = on();
      if (!items.length) { status.textContent = 'Choose at least one memo.'; return; }
      if (kind === 'theme' && !d.cover && !d.lines && !d.mems) { status.textContent = 'Choose at least one part of the page.'; return; }
      go.disabled = true; status.textContent = 'Making the link…';
      try {
        const code = await API.makeShare(kind, items.map((m) => ({ txn: m.txn, place: m.place, when: m.when, mark: m.mark })), { ...d, color: theme ? themeKey(theme.name) : 'clay' }, theme && theme.id, say.from);
        const url = location.origin + '/s/#' + code, copy = h('button', { type: 'button', class: 'btn btn-small' }, 'Copy');
        copy.addEventListener('click', async () => { try { await navigator.clipboard.writeText(url); copy.textContent = 'Copied'; } catch (_) { copy.textContent = 'Select and copy'; } });
        status.textContent = 'Your link is ready.';
        fill(made, h('div', { class: 'inline-form' }, h('a', { class: 'link-url', href: url, target: '_blank', rel: 'noopener' }, url), copy));
      } catch (err) { status.textContent = err.message; go.disabled = false; }
    });
    const panel = h('details', { class: 'share-panel link-panel' }, h('summary', {}, kind === 'theme' ? 'Make a link to this theme' : 'Make a link to this memo'),
      h('div', { class: 'share-studio' }, h('div', { class: 'link-stage' }, page), choices));
    let opened = false;
    panel.addEventListener('toggle', async () => {
      if (!panel.open || opened) return;
      opened = true; build(); draw();
      try {
        // Only what is not Apple's to publish may be filled in for the writer.
        const wallet = await API.walletIds(all.map((m) => m.txn));
        for (const m of all) { m.wallet = wallet.has(m.txn); if (!m.wallet) { m.place = m.shown; m.when = m.shownWhen; } }
        build(); draw();
      } catch (_) { /* they stay empty, the safe way round */ }
    });
    return panel;
  }
  function fact(k, v) { return h('div', {}, h('dt', {}, k), h('dd', {}, v)); }
  // Back walks the app's own history (a Setting opened from an event returns to
  // it); a page reached directly goes to the last list instead.
  document.querySelectorAll('[data-back]').forEach((b) => b.addEventListener('click', () => {
    if ((history.state && history.state.depth) > 1) history.back(); else location.hash = lastList;
  }));

  // Item 10: photos and files, kept privately; added here or in the apps. Each section
  // redraws by itself, so adding to a memo never disturbs the words being written.
  function memoParts(t) {
    const list = [...(t.attachments || [])];
    const photos = h('div', { 'data-photos-part': '' }), files = h('div', { 'data-files-part': '' });
    function adder(label, kind, accept, redraw) {
      const input = h('input', { type: 'file', accept, multiple: true, hidden: true, 'data-add': kind });
      const button = h('button', { type: 'button', class: 'btn btn-small' }, label);
      button.addEventListener('click', () => input.click());
      input.addEventListener('change', async () => {
        const chosen = [...input.files];
        input.value = '';
        if (!chosen.length) return;
        button.disabled = true; button.textContent = 'Adding…';
        memoProblem('');
        let failed = '';
        for (const file of chosen) {
          try {
            const ready = await CentAttach.prepare(file, kind).catch((e) => { failed = e.message; return null; });
            if (ready) list.push(await API.addAttachment(t.id, ready));
          } catch (_) { failed = 'CentMemo couldn’t keep that. Try again.'; }
        }
        redraw(failed);
      });
      return h('div', { class: 'actions' }, button, input);
    }
    function remover(a, what, redraw) {
      const b = h('button', { type: 'button', class: 'btn btn-small btn-quiet', 'data-remove': a.id }, 'Remove');
      b.addEventListener('click', async () => {
        if (!window.confirm('Remove this ' + what + ' from the memo?')) return;
        b.disabled = true;
        try { await API.removeAttachment(a); list.splice(list.indexOf(a), 1); redraw(''); }
        catch (_) { b.disabled = false; memoProblem('CentMemo couldn’t remove that. Try again.'); }
      });
      return b;
    }
    function drawPhotos(message) {
      if (message) memoProblem(message);
      fill(photos, photosNote(list, (a) => remover(a, 'photo', drawPhotos)),
        adder('Add a photo', 'photo', CentAttach.PHOTO_ACCEPT, drawPhotos));
    }
    function drawFiles(message) {
      if (message) memoProblem(message);
      fill(files, filesList(list, (a) => remover(a, 'file', drawFiles)),
        adder('Add a file', 'file', CentAttach.FILE_ACCEPT, drawFiles));
    }
    drawPhotos(''); drawFiles('');
    return { photos, files };
  }
  // Each file opens through a link that lasts an hour.
  function filesList(list, remove) {
    const files = list.filter((a) => a.kind === 'file' && a.storage_path);
    if (!files.length) return '';
    const rows = files.map((a) => {
      const name = h('span', { 'data-file': a.storage_path }, a.caption || 'File');
      return { name, li: h('li', {}, name, remove(a)) };
    });
    API.copyUrls(files.map((a) => a.storage_path)).then((urls) => {
      rows.forEach(({ name }) => {
        const url = urls[name.dataset.file];
        if (url) fill(name, h('a', { href: url, target: '_blank', rel: 'noopener' }, name.textContent));
      });
    }).catch(() => {});
    return h('div', {}, h('p', { class: 'field-label' }, 'Files'), h('ul', { class: 'files-list', 'data-files': '' }, rows.map((r) => r.li)));
  }
  // W5: drawings made with Apple Pencil (or a finger) on the iPhone and iPad, shown as kept.
  function inkList(list) {
    const inks = (list || []).filter((a) => a.kind === 'ink' && a.storage_path);
    if (!inks.length) return null;
    const box = h('div', { class: 'ink-list', 'data-ink': '' });
    API.copyUrls(inks.map((a) => a.storage_path)).then((urls) => fill(box, ...inks.filter((a) => urls[a.storage_path])
      .map((a) => h('img', { class: 'ink-picture', src: urls[a.storage_path], alt: 'A drawing in this memo', loading: 'lazy' })))).catch(() => {});
    return h('div', {}, h('p', { class: 'field-label' }, 'Drawing'), box);
  }
  // W8 (Decision 069): photos stand in the memo, each in the person's style (Plate,
  // Mounted, Strip) with their words under it. Copies kept in CentMemo show here; the
  // rest live on the iPhone.
  function photosNote(list, remove) {
    const photos = list.filter((a) => a.kind === 'photo');
    if (!photos.length) return '';
    const kept = photos.filter((a) => a.storage_path);
    const onPhone = photos.length - kept.length;
    const box = h('div', { class: 'memo-photos', 'data-photo-copies': '' });
    const draw = (urls) => {
      const groups = [];
      for (const a of kept) {
        const last = groups[groups.length - 1];
        if ((a.style || 'plate') === 'strip' && last && last.length < 4 && (last[0].style || 'plate') === 'strip') last.push(a); else groups.push([a]);
      }
      fill(box, groups.map((g) => {
        const style = g[0].style || 'plate';
        const fig = h('figure', { class: 'memo-photo memo-photo-' + style },
          h('div', { class: 'memo-photo-pics' }, g.map((a) => h('img', { src: urls[a.storage_path], alt: a.caption || 'A photo in this memo', loading: 'lazy' }))),
          g.find((a) => a.caption) ? h('figcaption', {}, g.find((a) => a.caption).caption) : null);
        const tools = h('div', { class: 'memo-photo-tools' }, g.map((a) => {
          const pick = h('select', { 'aria-label': 'Style of this photo' }, ['plate', 'mounted', 'strip'].map((v) => h('option', { value: v, selected: (a.style || 'plate') === v }, v[0].toUpperCase() + v.slice(1))));
          pick.addEventListener('change', async () => { try { await API.setPhoto(a.id, { style: pick.value }); a.style = pick.value; draw(urls); } catch (_) { pick.value = a.style || 'plate'; memoProblem('CentMemo couldn’t change that photo. Try again.'); } });
          const words = h('input', { type: 'text', class: 'field-input', maxlength: '500', placeholder: 'Words under it', value: a.caption || '', 'aria-label': 'Words under this photo' });
          words.addEventListener('change', async () => { try { await API.setPhoto(a.id, { caption: words.value.trim() }); a.caption = words.value.trim(); draw(urls); } catch (_) { words.value = a.caption || ''; memoProblem('CentMemo couldn’t keep those words. Try again.'); } });
          return h('div', { class: 'memo-photo-tool' }, pick, remove(a), words);
        }));
        return h('div', {}, fig, tools);
      }));
    };
    if (kept.length) API.copyUrls(kept.map((a) => a.storage_path)).then(draw).catch(() => {});
    return h('div', {}, h('p', { class: 'field-label' }, 'Photos'), kept.length ? box : null,
      onPhone ? h('p', { class: 'caption photos-note' }, onPhone === 1 ? '1 photo attached in the CentMemo iPhone app.' : onPhone + ' photos attached in the CentMemo iPhone app.') : null);
  }



  /* ---- Story: the memos, read in order ---- */
  // Kept by reference: it is drawn inside the Story's shelf each time.
  const STORY_CONTROLS = document.querySelector('.story-controls');
  // As the iPhone: a redraw keeps as many pages of Every memo as were opened, so
  // Back returns to a memo past the first page.
  let everyShown = 0;
  async function storyView(scope) {
    const body = showView('story', 'story');
    const controls = STORY_CONTROLS, select = controls.querySelector('select');
    // Nothing to choose from until the months are known.
    if (!select.options.length) controls.remove();
    loading(body);
    try {
      const vals = await API.values();
      const counts = await API.themeCounts().catch(() => ({}));
      const latest = (await API.latestMonth()) || thisMonth();
      const span = await API.memoMonths().catch(() => null);
      if (!scope) scope = latest;
      // Every month from the first memo to the latest one, so none is out of reach.
      const months = [];
      if (span) for (let ym = span.last; ym >= span.first; ym = stepMonth(ym, -1)) months.push(ym);
      if (/^\d{4}-\d{2}$/.test(scope) && !months.includes(scope)) {
        months.push(scope);
        months.sort().reverse();
      }
      const every = scope === 'all';
      $('view-story').dataset.month = every || scope.startsWith('value:') ? '' : scope;
      fill(select, h('option', { value: 'all', selected: every }, 'Every memo'),
        months.map((ym) => h('option', { value: ym, selected: scope === ym }, monthName(ym))));
      select.onchange = () => { location.hash = '#/story/' + encodeURIComponent(select.value); };

      const valueId = scope.startsWith('value:') ? scope.slice(6) : null;
      // Themes have their own shelf below; the picker is for months (as on the iPhone).
      controls.hidden = !!valueId;
      const page = every ? await API.everyStory(0, Math.max(50, everyShown)) : null;
      const rows = every ? page.rows : await API.stories(valueId ? { valueId } : { ym: scope });
      const total = every ? page.count : rows.length;
      const title = valueId ? (vals.find((v) => v.id === valueId) || {}).name || 'Theme' : every ? 'Every memo' : monthName(scope);
      $('h-story').textContent = 'Story';
      // D12 (Decision 065): Themes are the Story's collections, as on the iPhone.
      const shelfVals = vals.filter((v) => counts[v.id]);
      const shelf = shelfVals.length ? h('nav', { class: 'theme-shelf', 'aria-label': 'Themes' },
        h('p', { class: 'field-label' }, 'Themes'),
        shelfVals.map((v) => h('a', { class: 'theme-row', href: valueId === v.id ? '#/story/all' : '#/story/value:' + v.id,
          'aria-current': valueId === v.id ? 'true' : null, 'data-theme': v.name },
          h('i', { style: 'background: ' + themeHue(v.name) }), h('span', {}, v.name), h('span', { class: 'caption' }, String(counts[v.id])))),
        valueId ? h('a', { class: 'theme-row every', href: '#/story/all' }, 'Every memo') : null)
        // W1: no themes yet, so the starters are offered here, each in its color.
        : vals.length ? '' : h('nav', { class: 'theme-shelf starter-shelf', 'aria-label': 'Starter themes' },
          h('p', { class: 'caption' }, 'Themes gather your memos into stories. Start with one.'),
          h('ul', { class: 'list starters' }, starterRows(vals, async (t, btn) => {
            btn.disabled = true;
            try { await API.addValue(t.name); route(); } catch (err) { btn.disabled = false; failed(body, err, route); }
          })));
      const none = rows.length ? null : h('div', { class: 'state state-empty' },
        h('p', {}, valueId ? 'No memos carry this theme yet.' : every ? 'No memos written yet.' : 'No memos written for ' + title + '.'),
        h('a', { class: 'btn', href: '#/unexamined' }, 'Write a memo'));
      const entry = (t) => {
        const memo = Array.isArray(t.memos) ? t.memos[0] : t.memos;
        const names = (memo.memo_values || []).map((mv) => mv.life_values && mv.life_values.name).filter(Boolean);
        // D6: the memo is the headline; when and where are its footnote. No amount in a Story.
        return h('li', { class: 'story-entry' },
          memoBlock(memo.body),
          names.length ? h('p', { class: 'theme-names' }, themeNames(names)) : null,
          h('a', { class: 'story-meta', href: '#/t/' + t.id },
            h('span', {}, niceDate(t.txn_date) + ' \u00B7 ' + merchantOf(t))));
      };
      const list = h('ol', { class: 'story' }, rows.map(entry));
      // Every memo comes a page at a time.
      let seen = rows.length;
      const more = every && seen < total ? h('button', { type: 'button', class: 'btn', 'data-more': '' }, 'Show more') : null;
      const moreNote = h('p', { class: 'caption', role: 'alert' });
      if (more) more.addEventListener('click', async () => {
        more.disabled = true; moreNote.textContent = '';
        try {
          const next = await API.everyStory(seen);
          list.append(...next.rows.map(entry));
          seen += next.rows.length;
          everyShown = seen;
          if (!next.rows.length || seen >= next.count) more.remove();
        } catch (err) { moreNote.textContent = unreachable(err) || 'CentMemo couldn\u2019t load more. Try again.'; }
        more.disabled = false;
      });
      // W4: the shelf on the left, the memos as one column to read.
      fill(body, split([controls, shelf], none || [
        h('header', { class: 'story-head' },
          h('h2', { class: 'section-heading' }, title),
          h('p', { class: 'caption' }, total + (total === 1 ? ' memo' : ' memos'))),
        valueId ? oneShare('Share this theme', shareThemePanel(title, rows), linkPanel('theme', rows, { name: title, id: valueId })) : '',
        list, more, more ? moreNote : null]));
    } catch (err) { failed(body, err, () => storyView(scope)); }
  }

  /* ---- Import ---- */
  function importView() {
    // An earlier result or preview is not this visit's.
    fill(showView('import', 'import'));
    paths(true);
  }
  // How to get a file matters until there is one.
  function paths(shown) { document.querySelector('[data-export-paths]').hidden = !shown; }
  $('import-file').addEventListener('change', async (e) => {
    const file = e.target.files && e.target.files[0];
    const body = $('view-import').querySelector('[data-body]');
    if (!file) return;
    loading(body); paths(false);
    let opened;
    try {
      const text = M.fileText(await file.arrayBuffer());
      // Cleared once read, so choosing the same file again is a new choice.
      e.target.value = '';
      opened = await M.openFile(text);
      if (opened.kind === 'bank' && !opened.first) { paths(true); return empty(body, 'That file has no purchases in it.'); }
      if (Object.keys(opened.ask).length) return checkFile(body, opened, file.name);
      await previewImport(body, opened.kind, await opened.rows({}), file.name);
    } catch (err) { e.target.value = ''; paths(true); return failed(body, err); }
  });

  // Decision 078: what a bank's file leaves open is asked beside its own purchases, before
  // anything is kept.
  function checkFile(body, opened, filename) {
    const ask = opened.ask, answers = {}, first = opened.first, fields = [];
    const field = (id, label, input) => fields.push(h('div', {}, h('label', { class: 'field-label', for: id }, label), input));
    const select = (id, options, chosen, set) => {
      const el = h('select', { id, class: 'field-input' }, options.map(([v, t]) => h('option', { value: v, selected: v === chosen }, t)));
      el.addEventListener('change', () => { set(el.value); show(); });
      return el;
    };
    const preview = h('div', { 'data-preview': '' });
    if (ask.account) {
      const name = h('input', { id: 'bank-account', class: 'field-input', type: 'text', maxlength: '120', autocomplete: 'off', placeholder: 'Name of the account' });
      name.addEventListener('input', () => { answers.account = name.value; show(); });
      field('bank-account', 'Account', name);
    }
    if (ask.order) {
      const days = ['dmy', 'mdy'].map((o) => { try { return [o, niceDate(M.bankDate(ask.order, o))]; } catch (_) { return null; } }).filter(Boolean);
      field('bank-order', ask.order + ' is', select('bank-order', [['', 'Choose'], ...days], '', (v) => { answers.order = v; }));
    }
    if (ask.currency) {
      const names = typeof Intl.DisplayNames === 'function' ? new Intl.DisplayNames(['en'], { type: 'currency' }) : null;
      const codes = Intl.supportedValuesOf ? Intl.supportedValuesOf('currency') : ['AUD', 'BRL', 'CAD', 'CHF', 'CNY', 'DKK', 'EUR', 'GBP', 'HKD', 'INR', 'JPY', 'KRW', 'MXN', 'NOK', 'NZD', 'PLN', 'SEK', 'SGD', 'USD', 'ZAR'];
      field('bank-currency', 'Currency', select('bank-currency', [['', 'Choose'], ...codes.map((c) => [c, names ? c + ', ' + names.of(c) : c])], '', (v) => { answers.currency = v; }));
    }
    if (ask.spending != null) {
      // "Minus means spent" is the bank's question; a person knows whether they bought the first thing.
      const up = first.amount > 0;
      answers.spending = ask.spending;
      field('bank-spending', (first.name || 'The first amount') + ' is', select('bank-spending', [['spent', 'Money I spent'], ['got', 'Money I got']], (ask.spending === 1) === up ? 'spent' : 'got',
        (v) => { answers.spending = (v === 'spent') === up ? 1 : -1; }));
    }
    // DESIGN S6: how many the file holds, its first five, and how many more.
    const listed = (count, items) => [h('h3', { class: 'field-label' }, count + (count === 1 ? ' purchase' : ' purchases') + ' in this file'),
      h('ul', { class: 'list' }, items), count > 5 ? h('p', { class: 'caption' }, 'and ' + (count - 5) + ' more') : null];
    // The file's own first lines, as it writes them, until the answers say how to read them.
    const waiting = () => h('div', {}, listed((opened.records || []).length, (opened.records || []).slice(0, 5).map((r) => h('li', { class: 'row row-static' },
      h('span', { class: 'row-main' }, h('span', { class: 'row-title' }, r.name || 'No name'), h('span', { class: 'row-sub' }, r.date)),
      r.amount == null ? null : h('span', { class: 'row-amount' }, money(r.amount, r.currency || answers.currency || 'USD'))))),
    h('div', { class: 'actions' }, h('button', { class: 'btn btn-primary', disabled: true }, 'Import ' + opened.records.length + (opened.records.length === 1 ? ' purchase' : ' purchases'))));
    let turn = 0;
    async function show() {
      const mine = ++turn;
      if ((ask.account && !(answers.account || '').trim()) || (ask.order && !answers.order) || (ask.currency && !answers.currency)) return fill(preview, waiting());
      try {
        const rows = await opened.rows({ ...answers });
        if (mine !== turn) return;
        const bank = ask.account ? { name: answers.account, card: answers.spending === 1 } : null;
        await previewImport(preview, opened.kind, rows, filename, bank, h('div', {}, listed(rows.length, rows.slice(0, 5).map((r) => h('li', { class: 'row row-static' },
          h('span', { class: 'row-main' }, h('span', { class: 'row-title' }, r.merchant || 'No name'), h('span', { class: 'row-sub' }, niceDate(r.txn_date))),
          h('span', { class: 'row-amount' }, money(r.amount_minor, r.currency)))))), body);
      } catch (err) { if (mine === turn) fill(preview, h('p', { class: 'row-error', role: 'alert' }, err.message)); }
    }
    fill(body, h('h2', { class: 'section-heading' }, 'Check this file'), h('div', {}, fields), preview);
    show();
  }

  async function previewImport(body, kind, rows, filename, bank, sample, whole) {
    if (!rows.length) return empty(body, 'That export has no purchases in it.');
    const dates = rows.map((r) => r.txn_date).sort();
    const spent = M.byCurrency(rows.filter((r) => r.amount_minor < 0)).map((c) => money(-c.minor, c.currency)).join(', ') || money(0, rows[0].currency);
    // The same line the apps show: nothing yet matches an export's purchases to Wallet's.
    const twice = kind === 'applecard' && (await API.walletAccounts().catch(() => [])).length > 0;
    const go = h('button', { class: 'btn btn-primary' }, 'Import ' + rows.length + (rows.length === 1 ? ' purchase' : ' purchases'));
    const status = h('p', { class: 'caption', role: 'status' }), problem = h('div', { class: 'banner banner-error', role: 'alert', hidden: true });
    go.addEventListener('click', async () => {
      go.disabled = true; problem.hidden = true; status.textContent = 'Importing…';
      try {
        const r = await API.importExport(kind, rows, filename, bank);
        fill(whole || body, h('div', { class: 'state' },
          h('p', {}, r.inserted + ' new' + (r.skipped ? ', ' + r.skipped + ' already in CentMemo.' : '.')),
          h('a', { class: 'btn btn-primary', href: '#/unexamined' }, 'Start writing')));
      } catch (err) { go.disabled = false; go.textContent = 'Try again'; status.textContent = ''; problem.textContent = unreachable(err) || 'CentMemo couldn\u2019t import that. Try again.'; problem.hidden = false; }
    });
    fill(body, sample || null,
      h('dl', { class: 'totals' },
        h('div', {}, h('dt', {}, 'Purchases'), h('dd', {}, String(rows.length))),
        h('div', {}, h('dt', {}, 'From'), h('dd', {}, niceDate(dates[0]))),
        h('div', {}, h('dt', {}, 'To'), h('dd', {}, niceDate(dates[dates.length - 1]))),
        h('div', {}, h('dt', {}, 'Spent'), h('dd', {}, spent))),
      twice ? h('p', { class: 'caption' }, 'Use Apple Wallet or an Apple Card export, not both. A purchase in both shows twice.') : null,
      problem, h('div', { class: 'actions' }, go, status));
  }

  /* ---- Ground ---- */
  function applyGround(id) {
    if (id && id !== 'aqua') document.documentElement.setAttribute('data-ground', id);
    else document.documentElement.removeAttribute('data-ground');
    try { localStorage.setItem('cm_ground', id || 'aqua'); } catch (_) {}
  }

  /* ---- Settings ---- */
  async function settingsView() {
    const body = showView('settings', 'settings');
    loading(body);
    try {
      const [vals, session, current] = await Promise.all([API.values(), API.session(), API.ground()]);
      // A change that is refused says so beside itself; Settings stays where it is.
      const line = () => h('p', { class: 'caption row-error', role: 'alert' });
      const colorNote = line(), starterNote = line();
      let chosen = current;
      const picker = h('div', { class: 'grounds', role: 'group', 'aria-label': 'Color' }, API.GROUNDS.map((g) => {
        const b = h('button', { type: 'button', class: 'ground-swatch', 'data-ground-id': g.id, 'aria-pressed': g.id === current ? 'true' : 'false' },
          h('i', { style: 'background:' + g.hex }), h('span', {}, g.name));
        const show = (id) => {
          picker.querySelectorAll('.ground-swatch').forEach((x) => x.setAttribute('aria-pressed', String(x.dataset.groundId === id)));
          applyGround(id);
        };
        b.addEventListener('click', async () => {
          colorNote.textContent = '';
          show(g.id);
          try { await API.setGround(g.id); chosen = g.id; }
          catch (err) { show(chosen); colorNote.textContent = unreachable(err) || 'CentMemo couldn\u2019t keep that color. Try again.'; }
        });
        return b;
      }));
      const valueList = h('ul', { class: 'list' }, vals.map((v) => {
        const input = h('input', { type: 'text', class: 'field-input field-inline', value: v.name, maxlength: '60', 'aria-label': 'Theme name' });
        const del = h('button', { type: 'button', class: 'btn btn-small btn-quiet' }, 'Remove');
        const note = line();
        let saved = v.name;
        // As the iPhone: kept on Return and on leaving the field; blank or refused goes back.
        input.addEventListener('change', async () => {
          const name = input.value.trim(), old = saved;
          note.textContent = '';
          if (!name || name === old) { input.value = old; return; }
          saved = name; input.value = name;
          try { await API.renameValue(v.id, name); }
          catch (err) {
            saved = old; input.value = old;
            note.textContent = err.code === '23505' ? 'You already have that theme.' : unreachable(err) || 'CentMemo couldn\u2019t rename that. Try again.';
          }
        });
        del.addEventListener('click', () => ask({ title: 'Remove \u201C' + saved + '\u201D?', message: 'It comes off every memo that has it. Your memos stay.',
          keep: 'Keep it', act: 'Remove from all memos', run: async () => {
            note.textContent = '';
            try { await API.deleteValue(v.id); settingsView(); }
            catch (err) { note.textContent = unreachable(err) || 'CentMemo couldn\u2019t remove that. Try again.'; }
          } }));
        return h('li', { class: 'row row-static theme-item' }, h('i', { class: 'theme-mark', style: 'background: ' + themeHue(v.name) }), input, del, note);
      }));

      const copy = h('button', { class: 'btn btn-small' }, 'Copy');
      copy.addEventListener('click', async () => { try { await navigator.clipboard.writeText(API.MCP_URL); copy.textContent = 'Copied'; } catch (_) { copy.textContent = 'Select and copy'; } });

      // Unsent memos are sent first; any that can't be are discarded only when the person says so.
      const signOutBtn = h('button', { type: 'button', class: 'btn' }, 'Sign out');
      signOutBtn.addEventListener('click', async () => {
        signOutBtn.disabled = true;
        const who = await whoAmI();
        await sendUnsent().catch(() => {});
        await Promise.allSettled([...inFlight.values()]);
        const out = async () => { outbox.clear(who); await API.signOut(); showAuth(); };
        const left = outbox.count(who);
        if (!left) return out();
        signOutBtn.disabled = false;
        const them = left === 1 ? 'it' : 'them';
        ask({ title: left === 1 ? '1 memo isn\u2019t sent yet' : left + ' memos aren\u2019t sent yet',
          message: 'Connect to the internet to send ' + them + ', or sign out and lose ' + them + '.',
          keep: 'Stay signed in', act: 'Sign out and discard', run: out });
      });
      const del = h('button', { type: 'button', class: 'btn btn-danger' }, 'Delete account');
      const delNote = h('p', { class: 'caption', role: 'status' });
      const remove = async () => {
        // Apple's popup opens inside the dialog button's own click, before any wait, or Safari blocks it.
        const asked = API.appleCodeForDeletion();
        del.disabled = true; delNote.textContent = 'Deleting\u2026';
        try {
          const code = await asked, who = await whoAmI();
          const done = await API.deleteAccount(code);
          outbox.clear(who);
          location.hash = '';
          showAuth(done && done.revoked === false && done.reason !== 'not_apple'
            ? 'Your account and everything in it is deleted. Apple still lists CentMemo under Sign in with Apple in your Apple Account settings; you can remove it there.'
            : 'Your account and everything in it is deleted.');
        }
        catch (err) { del.disabled = false; delNote.textContent = err.message; }
      };
      del.addEventListener('click', () => ask({ title: 'Delete your account?', message: 'This removes every event, memo, and theme, and can\u2019t be undone.',
        keep: 'Keep my account', act: 'Delete everything, permanently', run: remove }));

      fill(body, sections([
        h('h2', { class: 'section-heading' }, 'Color'),
        picker,
        colorNote,
        h('h2', { class: 'section-heading' }, 'Themes'),
        vals.length ? valueList : h('p', { class: 'caption' }, 'Add a starter theme below, or name one on any memo.'),
        (() => {
          const rows = starterRows(vals, async (t, btn) => {
            btn.disabled = true; starterNote.textContent = '';
            try { await API.addValue(t.name); settingsView(); } catch (err) { btn.disabled = false; starterNote.textContent = themeRefused(err); }
          });
          if (!rows.length) return '';
          const list = h('ul', { class: 'list starters' }, rows);
          // With no theme yet they are the way in; after that they fold away (C3.3).
          return vals.length ? h('details', { class: 'starter-more' }, h('summary', {}, 'Starter themes'), list, starterNote)
            : h('div', {}, h('p', { class: 'field-label' }, 'Starter themes'), list, starterNote);
        })(),
        h('h2', { class: 'section-heading' }, 'Your links'),
        linksBox(),
        walletBox(),
        h('h2', { class: 'section-heading' }, 'Connect Claude'),
        h('p', {}, 'Once you connect it, Claude can read the purchases you imported and your memos on them, but can never change them. It reads purchases from Apple Wallet only if you turn that on, here, once you have connected Wallet on your iPhone. In Claude, open Settings, then Connectors, then Add custom connector, and paste:'),
        h('div', { class: 'inline-form' }, h('code', { class: 'code-line' }, API.MCP_URL), copy),
        claudeWalletBox(),
        h('h2', { class: 'section-heading' }, 'Account'),
        h('p', {}, session && session.user ? session.user.email : ''),
        h('div', { class: 'actions' }, signOutBtn, del),
        delNote,
        h('p', { class: 'caption legal' }, h('a', { href: 'privacy/' }, 'Privacy'), ' · ', h('a', { href: 'terms/' }, 'Terms'), ' · ', h('a', { href: 'support/' }, 'Support'))]));
    } catch (err) { failed(body, err, settingsView); }
  }

  // Decision 077: Claude reads what came from Apple Wallet only while this is on. Nothing
  // from Wallet, or the choice withdrawn for everyone, nothing shown.
  function claudeWalletBox() {
    const box = h('div', { id: 'claude-wallet', class: 'choice' });
    (async () => {
      const [choice, held] = await Promise.all([API.claudeWallet(), API.walletAccounts()]);
      if (!choice.offered || !held.length) return;
      const input = h('input', { type: 'checkbox', id: 'claude-wallet-on', checked: choice.allowed });
      const note = h('p', { class: 'caption row-error', role: 'alert' });
      input.addEventListener('change', async () => {
        const on = input.checked;
        input.disabled = true; note.textContent = '';
        try { await API.setClaudeWallet(on); }
        catch (err) { input.checked = !on; note.textContent = unreachable(err) || 'CentMemo couldn\u2019t change that. Try again.'; }
        input.disabled = false;
      });
      fill(box, h('div', { class: 'share-opts' }, h('label', {}, input, 'Let Claude read Apple Wallet purchases')),
        h('p', { class: 'caption' }, API.WALLET_CHOICE), note);
    })().catch(() => {});
    return box;
  }

  // What CentMemo holds from Apple Wallet, deleted without the iPhone or the account
  // (FinanceKit Addendum 3.5, 3.6). Nothing from Wallet, nothing shown.
  function walletBox() {
    const box = h('div', { id: 'wallet-box' });
    const load = async () => {
      const held = await API.walletAccounts();
      if (!held.length) return fill(box);
      const del = h('button', { type: 'button', class: 'btn btn-danger' }, 'Delete Apple Wallet purchases');
      const note = h('p', { class: 'caption', role: 'status' });
      del.addEventListener('click', () => ask({ title: 'Delete Apple Wallet purchases?',
        message: 'This also deletes the memos you wrote on them, and can\u2019t be undone. Purchases you imported stay.',
        keep: 'Keep them', act: 'Delete purchases and memos', run: async () => {
          del.disabled = true; note.textContent = 'Deleting\u2026';
          try { await API.deleteWallet(); fill(box, h('h2', { class: 'section-heading' }, 'Apple Wallet'), h('p', { class: 'caption', role: 'status' }, 'Deleted.')); }
          catch (err) { del.disabled = false; note.textContent = unreachable(err) || 'CentMemo couldn\u2019t delete those. Try again.'; }
        } }));
      fill(box, h('h2', { class: 'section-heading' }, 'Apple Wallet'), h('p', {}, held.map((a) => a.display_name).join(', ')), h('div', { class: 'actions' }, del), note);
    };
    load().catch(() => fill(box, h('h2', { class: 'section-heading' }, 'Apple Wallet'),
      h('p', { class: 'caption', role: 'alert' }, navigator.onLine ? 'CentMemo couldn’t check for Apple Wallet purchases.' : 'You’re offline.')));
    return box;
  }

  // Loads by itself, so a slow answer never holds up the rest of Settings.
  function linksBox() {
    const box = h('div', { id: 'your-links' });
    const load = async () => {
      fill(box, h('p', { class: 'caption', role: 'status' }, 'Loading…'));
      try { fill(box, linksList(await API.shares())); }
      catch (_) {
        const again = h('button', { type: 'button', class: 'btn btn-small' }, 'Try again');
        again.addEventListener('click', load);
        fill(box, h('p', { class: 'caption', role: 'alert' }, navigator.onLine ? 'CentMemo couldn’t load your links.' : 'You’re offline.'), again);
      }
    };
    load();
    return box;
  }
  // Every link the person made, each turned off at once.
  function linksList(list) {
    if (!list.length) return h('p', { class: 'caption' }, 'None. Make one from a memo or a theme.');
    return h('ul', { class: 'list' }, list.map((l) => {
      const off = h('button', { type: 'button', class: 'btn btn-small' }, 'Turn off');
      const li = h('li', { class: 'row row-static link-row' }, h('span', { class: 'row-main' }, h('a', { class: 'row-title', href: '/s/#' + l.code, target: '_blank', rel: 'noopener' }, l.title),
        h('span', { class: 'row-sub' }, 'Made ' + niceDate(l.created_at.slice(0, 10)))), off);
      off.addEventListener('click', async () => { off.disabled = true; try { await API.turnOffShare(l.code); li.querySelector('.row-sub').textContent = 'Off'; off.remove(); } catch (err) { off.disabled = false; off.textContent = 'Try again'; } });
      return li;
    }));
  }

  /* ---- Auth ---- */
  function showAuth(message) {
    $('app-screen').hidden = true;
    $('auth-screen').hidden = false;
    document.title = 'CentMemo';
    memoProblem('');
    everyShown = 0;
    const sent = $('auth-sent');
    sent.hidden = !message; sent.textContent = message || '';
    // Signed out: nothing the person saw stays drawn behind this screen.
    document.querySelectorAll('.view [data-body]').forEach((b) => b.replaceChildren());
  }
  function showApp() {
    API.ground().then(applyGround).catch(() => {});
    $('auth-screen').hidden = true;
    $('app-screen').hidden = false;
    updateOnline();
    route();
  }
  $('auth-apple').addEventListener('click', async () => {
    const err = $('auth-error'), btn = $('auth-apple');
    err.hidden = true; $('auth-sent').hidden = true;
    btn.disabled = true;
    try { await API.signInWithApple('https://centmemo.com/'); }
    catch (ex) { err.textContent = ex.message; err.hidden = false; }
    btn.disabled = false;
  });

  window.addEventListener('hashchange', () => { if (!$('app-screen').hidden) route(true); });

  async function start() {
    buildTabs();
    try {
      // A return from Apple's same-window sign-in carries a token in the hash,
      // which the router would read as a route: finish it first.
      await API.finishAppleRedirect();
    } catch (err) {
      const e = $('auth-error'); e.textContent = err.message; e.hidden = false;
    }
    try {
      const s = await API.session();
      if (s) showApp(); else showAuth();
      API.onAuthChange((session, startOver) => {
        // Signed out in another tab, or someone else signed in: nothing of the earlier person
        // stays, and the address goes too, because it can name a place (#/setting/...).
        if (startOver) { history.replaceState(null, '', location.pathname); return location.reload(); }
        if (session && $('app-screen').hidden) showApp();
        if (!session && !$('app-screen').hidden) showAuth();
      });
    } catch (err) {
      showAuth();
      const e = $('auth-error'); e.textContent = err.message; e.hidden = false;
    }
  }
  start();
})();
