/**
 * API: the one client every view goes through (AGENTS.md hard rule).
 * Wraps supabase-js for CentMemo. Row-level security does the scoping;
 * this file never filters by user_id for safety, only for clarity.
 * Money stays integer minor units end to end (Decision 057).
 */
const API = (() => {
  'use strict';

  const SUPABASE_URL = 'https://qucsmmazfalbyduxlavl.supabase.co';
  // Publishable key: safe in the browser; RLS is the guard.
  const SUPABASE_KEY = 'sb_publishable_XuubuEBTUKXkzttN2MUdzw_Aq7-q6YT';
  // The connector's public address (workers/mcp-proxy on Cloudflare); the old Supabase address still works.
  const MCP_URL = 'https://mcp.centmemo.com';

  // Another site could show CentMemo in a frame and trick a press (GitHub Pages can't send
  // the header that forbids it), so a framed page never opens the person's session.
  function framedByAnother() {
    if (window.top === window.self) return false;
    try { return window.top.location.origin !== location.origin; } catch (_) { return true; }
  }

  let db = null;
  function client() {
    if (!db) {
      if (framedByAnother()) throw new Error('Open CentMemo in its own window, at centmemo.com.');
      if (!window.supabase) throw new Error('The sign-in library did not load. Check your connection and reload.');
      db = window.supabase.createClient(SUPABASE_URL, SUPABASE_KEY);
    }
    return db;
  }
  function must(r) {
    // The code says whether the server refused this write or merely couldn't be reached.
    if (r.error) throw Object.assign(new Error(r.error.message), { code: r.error.code });
    return r.data;
  }

  /* ---- Auth ---- */
  async function session() { return (await client().auth.getSession()).data.session; }
  // Who this page last saw signed in (undefined before the first look), and the last
  // person it showed. `fn` hears startOver when the page may still hold someone else's
  // screens: the session ended anywhere but here (another tab, the server), or a
  // different person signed in. What was kept for the earlier person is never used again.
  let seen, shown = null, leaving = false;
  function onAuthChange(fn) {
    client().auth.onAuthStateChange((_e, s) => {
      const id = s && s.user ? s.user.id : null;
      const startOver = (!!seen && !id && !leaving) || (!!id && !!shown && id !== shown);
      if (id !== seen) forget();
      seen = id;
      if (id) shown = id;
      return fn(s, startOver);
    });
  }
  function forget() { names = null; vals = null; places = null; }
  /**
   * Sign in with Apple on the web (Decision 058, amended): Apple's own script
   * opens a popup and returns a signed identity token, which Supabase checks
   * against the web identifier. No client secret, so nothing expires.
   * redirectURI must match one registered on com.learningischange.centmemo.web.
   */
  const APPLE_WEB_CLIENT_ID = 'com.learningischange.centmemo.web';
  async function sha256Hex(text) {
    const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
    return Array.from(new Uint8Array(d)).map(b => b.toString(16).padStart(2, '0')).join('');
  }
  async function signInWithApple(redirectURI) {
    if (!window.AppleID) throw new Error('Apple\u2019s sign-in script did not load. Check your connection and reload.');
    const raw = Array.from(crypto.getRandomValues(new Uint8Array(24)), b => b.toString(16).padStart(2, '0')).join('');
    window.AppleID.auth.init({
      clientId: APPLE_WEB_CLIENT_ID, scope: 'email', redirectURI,
      usePopup: true, nonce: await sha256Hex(raw), state: raw.slice(0, 12),
    });
    let res;
    try { res = await window.AppleID.auth.signIn(); }
    catch (e) {
      const code = e && (e.error || e.message);
      // In-app browsers (Claude's connector sheet among them) block the popup.
      // Fall back to a same-window round trip to Apple; it never returns here.
      if (code === 'popup_blocked_by_browser') return signInWithAppleRedirect();
      throw new Error(code === 'popup_closed_by_user' || code === 'user_cancelled_authorize'
        ? 'Sign-in was canceled. Choose Sign in with Apple to try again.'
        : 'Apple couldn\u2019t sign you in (' + (code || 'unknown error') + ').');
    }
    const token = res && res.authorization && res.authorization.id_token;
    if (!token) throw new Error('Apple didn\u2019t return a sign-in token. Try again.');
    must(await client().auth.signInWithIdToken({ provider: 'apple', token, nonce: raw }));
  }
  /**
   * The same-window fallback: Apple's authorize page, asking for the email,
   * which Apple will only POST to a server; supabase/functions/apple-return
   * receives it and sends the browser back to the starting page (named by the
   * end of state, from a fixed list) with the identity token in the fragment.
   * The page's query (the consent request's authorization_id) and the nonce
   * wait in sessionStorage, checked by state.
   */
  const APPLE_RETURN_KEY = 'cm_apple_return';
  const APPLE_RETURN_URL = SUPABASE_URL + '/functions/v1/apple-return';
  const randomHex = (n) => Array.from(crypto.getRandomValues(new Uint8Array(n)), b => b.toString(16).padStart(2, '0')).join('');
  async function signInWithAppleRedirect() {
    const page = location.pathname.startsWith('/oauth/consent') ? 'c' : 'w';
    const raw = randomHex(24), state = randomHex(16) + '.' + page;
    sessionStorage.setItem(APPLE_RETURN_KEY, JSON.stringify({ raw, state, back: location.search }));
    const u = new URL('https://appleid.apple.com/auth/authorize');
    u.search = new URLSearchParams({ client_id: APPLE_WEB_CLIENT_ID, redirect_uri: APPLE_RETURN_URL,
      response_type: 'code id_token', response_mode: 'form_post', scope: 'email', state, nonce: await sha256Hex(raw) }).toString();
    location.assign(u.href);
    return new Promise(() => {});
  }
  /** Finishes a same-window Apple sign-in. Returns the page query to restore, or null when this load is not a return from Apple. */
  async function finishAppleRedirect() {
    const h = new URLSearchParams(location.hash.slice(1));
    if (!h.get('id_token') && !h.get('error')) return null;
    let saved = null;
    try { saved = JSON.parse(sessionStorage.getItem(APPLE_RETURN_KEY) || 'null'); sessionStorage.removeItem(APPLE_RETURN_KEY); } catch (_) {}
    history.replaceState(null, '', location.pathname + location.search);
    if (h.get('error')) {
      throw new Error(h.get('error') === 'user_cancelled_authorize'
        ? 'Sign-in was canceled. Choose Sign in with Apple to try again.'
        : 'Apple couldn\u2019t sign you in (' + h.get('error') + ').');
    }
    if (!saved || saved.state !== h.get('state')) throw new Error('That sign-in didn\u2019t start on this page. Choose Sign in with Apple again.');
    must(await client().auth.signInWithIdToken({ provider: 'apple', token: h.get('id_token'), nonce: saved.raw }));
    return saved.back || '';
  }
  // This browser only; the default ends every device's sign-in.
  async function signOut() {
    forget();
    leaving = true;
    try { await client().auth.signOut({ scope: 'local' }); } finally { leaving = false; }
  }
  // Item 10: photo copies the person chose to keep; links last an hour.
  async function copyUrls(paths) {
    if (!paths.length) return {};
    const { data, error } = await client().storage.from('attachments').createSignedUrls(paths, 3600);
    if (error) throw error;
    return Object.fromEntries((data || []).filter((d) => d.signedUrl).map((d) => [d.path, d.signedUrl]));
  }
  /**
   * Deleting asks Apple once more, in a popup, for a fresh authorization code;
   * supabase/functions/delete-account trades it for Apple's token and revokes
   * it (Decision 075). Call first in the click, before any await, or Safari
   * blocks the popup. Null when the popup can't open; throws when canceled.
   */
  async function appleCodeForDeletion() {
    if (!window.AppleID) return null;
    window.AppleID.auth.init({ clientId: APPLE_WEB_CLIENT_ID, scope: 'email', redirectURI: 'https://centmemo.com/', usePopup: true, state: randomHex(6) });
    try {
      const res = await window.AppleID.auth.signIn();
      return (res && res.authorization && res.authorization.code) || null;
    } catch (e) {
      const code = e && (e.error || e.message);
      if (code === 'popup_closed_by_user' || code === 'user_cancelled_authorize') throw new Error('Deleting was canceled. Your account is unchanged.');
      return null;
    }
  }
  /** Resolves to { deleted, revoked, reason }: revoked false means Apple still lists CentMemo. */
  async function deleteAccount(appleCode) {
    // The function removes the person's files too, after the account is gone: a refused
    // deletion must leave every photo and drawing where it was.
    await session();  // a fresh JWT before the Edge Function call
    const { data, error } = await client().functions.invoke('delete-account', { body: { code: appleCode || undefined, client: 'web' } });
    if (error) {
      let message = null;
      try { message = (await error.context.json()).message; } catch (_) {}
      throw new Error(message || 'CentMemo couldn\u2019t delete your account. Try again.');
    }
    await signOut();
    return data;
  }

  /* ---- Reading ---- */
  const TXN = 'id, account_id, txn_date, posted_date, amount_minor, currency, description, merchant, category, plain_category, txn_type, status, skipped_at';

  async function unexamined(limit = 200) {
    const r = await client().from('unexamined_transactions').select(TXN, { count: 'exact' })
      .order('txn_date', { ascending: false }).limit(limit);
    return { rows: must(r), count: r.count || 0 };
  }
  async function transactionCount() {
    const r = await client().from('transactions').select('id', { count: 'exact', head: true });
    must(r);
    return r.count || 0;
  }
  async function month(ym) {
    const [y, m] = ym.split('-').map(Number);
    const from = ym + '-01';
    const to = new Date(Date.UTC(y, m, 0)).toISOString().slice(0, 10);
    return must(await client().from('transactions').select(TXN + ', memos(body, memo_values(value_id, life_values(name)))')
      .gte('txn_date', from).lte('txn_date', to).order('txn_date', { ascending: false }).limit(2000));
  }
  // D7: what to write about (the database picks, by readable rules; memo_suggestions).
  async function suggestions() {
    const rows = must(await client().rpc('memo_suggestions'));
    const seen = new Set();
    return rows.filter((r) => !seen.has(r.transaction_id) && seen.add(r.transaction_id));
  }
  // D12: how many memos each theme collects.
  async function themeCounts() {
    const rows = must(await client().from('memo_values').select('value_id').limit(10000));
    return rows.reduce((m, r) => (m[r.value_id] = (m[r.value_id] || 0) + 1, m), {});
  }
  // D8: every event at one Setting. The pattern finds each raw descriptor the name
  // came from; only rows whose cleaned name is exactly the Setting are kept.
  async function atSetting(name) {
    const p = CentMoney.settingPattern(name);
    if (!p) return [];
    const rows = must(await client().from('transactions').select(TXN + ', memos(body, memo_values(value_id, life_values(name)))')
      .or('merchant.ilike.' + p + ',description.ilike.' + p).order('txn_date', { ascending: false }).limit(1000));
    return rows.filter((t) => CentMoney.cleanMerchant(t.merchant || t.description) === name);
  }
  async function latestMonth() {
    const rows = must(await client().from('transactions').select('txn_date').order('txn_date', { ascending: false }).limit(1));
    return rows.length ? rows[0].txn_date.slice(0, 7) : null;
  }
  async function firstMonth() {
    const rows = must(await client().from('transactions').select('txn_date').order('txn_date', { ascending: true }).limit(1));
    return rows.length ? rows[0].txn_date.slice(0, 7) : null;
  }
  // The first and latest months that hold a memo, or null when there is none.
  async function memoMonths() {
    const at = async (ascending) => must(await client().from('transactions').select('txn_date, memos!inner(transaction_id)').order('txn_date', { ascending }).limit(1))[0];
    const [first, last] = await Promise.all([at(true), at(false)]);
    return first && last ? { first: first.txn_date.slice(0, 7), last: last.txn_date.slice(0, 7) } : null;
  }
  // Every memo in date order, a page at a time.
  async function everyStory(from, size = 50) {
    const r = await client().from('transactions').select(TXN + ', memos!inner(body, memo_values(value_id, life_values(name)))', { count: 'exact' })
      .order('txn_date', { ascending: true }).order('id').range(from, from + size - 1);
    return { rows: must(r), count: r.count || 0 };
  }
  async function transaction(id) {
    const rows = must(await client().from('transactions')
      .select(TXN + ', accounts(display_name), memos(body, updated_at, memo_values(value_id, life_values(name))), attachments(id, kind, storage_path, caption, style)').eq('id', id).limit(1));
    return rows[0] || null;
  }
  async function stories({ ym, valueId }) {
    let q = client().from('transactions')
      .select(TXN + ', memos!inner(body, memo_values(value_id, life_values(name)))');
    if (ym) {
      const [y, m] = ym.split('-').map(Number);
      q = q.gte('txn_date', ym + '-01').lte('txn_date', new Date(Date.UTC(y, m, 0)).toISOString().slice(0, 10));
    }
    if (valueId) {
      const ids = must(await client().from('memo_values').select('transaction_id').eq('value_id', valueId)).map(x => x.transaction_id);
      if (!ids.length) return [];
      q = q.in('id', ids);
    }
    return must(await q.order('txn_date', { ascending: true }).limit(1000));
  }

  /* ---- The person's ground (Decision 059) ---- */
  const GROUNDS = [
    { id: 'aqua', name: 'Aqua', hex: '#2FD4EC' }, { id: 'sky', name: 'Sky', hex: '#9AC0F8' },
    { id: 'salmon', name: 'Salmon', hex: '#FDA19B' }, { id: 'apricot', name: 'Apricot', hex: '#FEA669' },
    { id: 'citron', name: 'Citron', hex: '#C7C43F' }, { id: 'pistachio', name: 'Pistachio', hex: '#B4C875' },
  ];
  async function ground() {
    const rows = must(await client().from('profiles').select('ground').limit(1));
    return rows.length ? rows[0].ground : 'aqua';
  }
  async function setGround(id) {
    must(await client().from('profiles').upsert({ ground: id }, { onConflict: 'user_id' }));
  }

  // Whether the person lets Claude read what came from Apple Wallet (Decision 077).
  const WALLET_CHOICE = 'Off until you turn it on. Claude, and any other assistant you connect, can then read your Apple Wallet accounts and purchases, and your memos and themes on them. It can never change them. What it reads is sent to the company that runs it. For Claude, that is Anthropic. When you turn this off, it can\u2019t read them again. What it already read stays in your conversations with it.';
  async function claudeWallet() { return must(await client().rpc('claude_wallet'))[0] || { offered: false, allowed: false }; }
  async function setClaudeWallet(on) { must(await client().rpc('set_claude_wallet', { p_on: on })); }

  /* ---- Values the person names ---- */
  // D14: cached with each theme's color (CentThemes.assignColors); any change clears it.
  let vals = null;
  async function values() {
    if (!vals) vals = must(await client().from('life_values').select('id, name, color, created_at').order('name'));
    return vals;
  }
  // D14: a new theme stores its color now (CentThemes.nextColor), so adding one
  // never shifts the colors of the themes the person already has.
  async function addValue(name) {
    const color = CentThemes.nextColor(await values(), name);
    vals = null;
    return must(await client().from('life_values').insert({ name: name.trim(), color }).select('id, name, color, created_at').single());
  }
  // Skip (Decision 065): a detail left out of the Story; false brings it back.
  async function setSkipped(id, skipped) {
    must(await client().from('transactions').update({ skipped_at: skipped ? new Date().toISOString() : null }).eq('id', id));
  }
  async function renameValue(id, name) {
    vals = null;
    must(await client().from('life_values').update({ name: name.trim() }).eq('id', id));
  }
  async function deleteValue(id) {
    vals = null;
    must(await client().from('life_values').delete().eq('id', id));
  }
  // D15: places the person confirmed on the iPhone (Apple Maps), keyed like names.
  let places = null;
  async function settingPlaces() {
    if (!places) {
      const rows = must(await client().from('setting_places').select('setting, name, address, lat, lon'));
      places = Object.fromEntries(rows.map((r) => [r.setting, r]));
    }
    return places;
  }
  // D8 renames: the person's name for a Setting, keyed by its cleaned name.
  let names = null;
  async function settingNames() {
    if (!names) {
      const rows = must(await client().from('setting_names').select('setting, name'));
      names = Object.fromEntries(rows.map((r) => [r.setting, r.name]));
    }
    return names;
  }
  async function renameSetting(setting, name) {
    const n = (name || '').trim();
    if (n && n !== setting) must(await client().from('setting_names').upsert({ setting, name: n, updated_at: new Date().toISOString() }));
    else must(await client().from('setting_names').delete().eq('setting', setting));
    if (names) { if (n && n !== setting) names[setting] = n; else delete names[setting]; }
  }

  /* ---- Writing the memo (only the person; agents are refused in SQL) ---- */
  async function saveMemo(transactionId, body, valueIds) {
    const text = body.trim();
    if (!text) {
      // Deleting the memo deletes its links (memos_take_their_links); their pictures first.
      const links = must(await client().from('shares').select('code').contains('memo_ids', [transactionId]));
      await dropSharedPictures(links.map((l) => l.code));
      must(await client().from('memos').delete().eq('transaction_id', transactionId));
      return;
    }
    must(await client().from('memos').upsert({ transaction_id: transactionId, body: text }, { onConflict: 'transaction_id' }));
    const have = must(await client().from('memo_values').select('value_id').eq('transaction_id', transactionId)).map(x => x.value_id);
    const drop = have.filter(v => !valueIds.includes(v));
    const add = valueIds.filter(v => !have.includes(v));
    if (drop.length) must(await client().from('memo_values').delete().eq('transaction_id', transactionId).in('value_id', drop));
    if (add.length) must(await client().from('memo_values').insert(add.map(value_id => ({ transaction_id: transactionId, value_id }))));
  }

  /* ---- Import (idempotent on source_id, Decision 057) ---- */
  // One account per exported source (S1/S2).
  const EXPORT_ACCOUNTS = {
    applecard: { source_id: 'applecard', kind: 'liability', display_name: 'Apple Card', institution: 'Apple' },
    venmo: { source_id: 'venmo', kind: 'asset', display_name: 'Venmo', institution: 'Venmo' },
    paypal: { source_id: 'paypal', kind: 'asset', display_name: 'PayPal', institution: 'PayPal' },
    cashapp: { source_id: 'cashapp', kind: 'asset', display_name: 'Cash App', institution: 'Block' },
  };
  // A bank's file goes into the account the person named (Decision 078).
  async function importExport(kind, rows, filename, bank) {
    const into = bank ? { source_id: await CentMoney.bankAccountId(bank.name), kind: bank.card ? 'liability' : 'asset', display_name: bank.name.trim().slice(0, 120), currency: rows[0].currency } : EXPORT_ACCOUNTS[kind];
    const account = must(await client().from('accounts').upsert(
      { source: 'csv', ...into },
      { onConflict: 'user_id,source,source_id' }).select('id').single());
    const batch = must(await client().from('import_batches').insert(
      { source: 'csv', filename: String(filename || '').slice(0, 255), row_count: rows.length }).select('id').single());
    let inserted = 0;
    for (let i = 0; i < rows.length; i += 500) {
      const chunk = rows.slice(i, i + 500).map(r => ({ ...r, account_id: account.id, import_batch_id: batch.id }));
      const got = must(await client().from('transactions')
        .upsert(chunk, { onConflict: 'user_id,source,source_id', ignoreDuplicates: true }).select('id'));
      inserted += got.length;
    }
    // A later export of a purchase that was pending carries its new state; the
    // insert above ignores rows already here.
    const cleared = new Map(rows.filter((r) => r.status === 'booked').map((r) => [r.source_id, r]));
    const pending = cleared.size ? must(await client().from('transactions').select('id, source_id')
      .eq('account_id', account.id).eq('status', 'pending').limit(1000)) : [];
    for (const p of pending) {
      const r = cleared.get(p.source_id);
      if (r) must(await client().from('transactions').update({ status: 'booked', posted_date: r.posted_date }).eq('id', p.id));
    }
    must(await client().from('import_batches').update({ inserted_count: inserted }).eq('id', batch.id));
    return { inserted, skipped: rows.length - inserted };
  }

  /* ---- Story links (N4, Decision 067) ---- */
  async function makeShare(kind, items, design, valueId, from) {
    return must(await client().rpc('make_share', { p_kind: kind, p_items: items, p_design: design, p_value: valueId || null, p_from: from || null }));
  }
  async function shares() { return must(await client().from('shares').select('code, kind, title, created_at').order('created_at', { ascending: false })); }
  // W7: a link's pictures live under its code; they go before the link does.
  const SHARED_PICTURES = SUPABASE_URL + '/storage/v1/object/public/shared/';
  // A picture that can't be removed keeps its link: off means the pictures are gone too.
  async function dropSharedPictures(codes) {
    for (const code of codes) {
      const files = must(await client().storage.from('shared').list(code, { limit: 100 }));
      if (files.length) must(await client().storage.from('shared').remove(files.map((f) => code + '/' + f.name)));
    }
  }
  // W8: how a photo stands in the memo, and the words under it.
  async function setPhoto(id, fields) { must(await client().from('attachments').update(fields).eq('id', id).select('id')); }
  // A photo or file added here: the copy goes to the person's own folder, then the row.
  // A row that can't be written takes its copy with it, so nothing is left unreachable.
  async function addAttachment(transactionId, { kind, blob, ext, type, caption }) {
    const s = await session();
    if (!s) throw new Error('Signed out.');
    const id = crypto.randomUUID(), path = s.user.id + '/' + id + '.' + ext;
    const store = client().storage.from('attachments');
    must(await store.upload(path, blob, { contentType: type }));
    try {
      return must(await client().from('attachments').insert({ id, transaction_id: transactionId, kind, storage_path: path, caption })
        .select('id, kind, storage_path, caption, style').single());
    } catch (e) {
      await store.remove([path]).catch(() => {});
      throw e;
    }
  }
  async function removeAttachment(a) {
    if (a.storage_path) must(await client().storage.from('attachments').remove([a.storage_path]));
    must(await client().from('attachments').delete().eq('id', a.id).select('id'));
  }
  async function turnOffShare(code) {
    await dropSharedPictures([code]);
    must(await client().from('shares').delete().eq('code', code).select('code'));
  }
  async function walletAccounts() {
    return must(await client().from('accounts').select('id, display_name').eq('source', 'financekit').order('display_name'));
  }
  // As the apps' deleteFinanceKitData: files don't cascade, so copies and links' pictures go first.
  async function deleteWallet() {
    for (const l of must(await client().from('shares').select('code, memo_ids'))) {
      if ((await walletIds(l.memo_ids)).size) await dropSharedPictures([l.code]);
    }
    const copies = must(await client().from('attachments').select('storage_path, transactions!inner(id)').not('storage_path', 'is', null).eq('transactions.source', 'financekit'));
    const files = copies.flatMap((c) => c.storage_path.endsWith('.png') ? [c.storage_path, c.storage_path.slice(0, -4) + '.drawing'] : [c.storage_path]);
    if (files.length) must(await client().storage.from('attachments').remove(files));
    must(await client().from('accounts').delete().eq('source', 'financekit').select('id'));
  }
  // Which of these came from Apple Wallet: their store and date are never prefilled.
  async function walletIds(ids) {
    return new Set(must(await client().from('transactions').select('id').eq('source', 'financekit').in('id', ids)).map((r) => r.id));
  }
  // The reader's one call, signed in or not, with no supabase-js on that page.
  async function getShare(code) {
    const r = await fetch(SUPABASE_URL + '/rest/v1/rpc/get_share', { method: 'POST', referrerPolicy: 'no-referrer', signal: AbortSignal.timeout(15000),
      headers: { apikey: SUPABASE_KEY, 'content-type': 'application/json' }, body: JSON.stringify({ p_code: code }) });
    if (!r.ok) throw new Error('The server answered ' + r.status + '.');
    return r.json();
  }

  return {
    walletAccounts, deleteWallet, makeShare, shares, turnOffShare, walletIds, getShare, SHARED_PICTURES, setPhoto, addAttachment, removeAttachment,
    MCP_URL, client, session, onAuthChange, signInWithApple, finishAppleRedirect, signOut, appleCodeForDeletion, deleteAccount,
    unexamined, suggestions, themeCounts, transactionCount, month, latestMonth, firstMonth, memoMonths, everyStory, atSetting, transaction, stories,
    values, addValue, settingPlaces, copyUrls, setSkipped, renameValue, deleteValue, settingNames, renameSetting, saveMemo, WALLET_CHOICE, claudeWallet, setClaudeWallet, importExport, GROUNDS, ground, setGround,
  };
})();
