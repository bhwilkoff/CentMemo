// What one person kept in the page is never shown to the next, and a link is off only
// once its pictures are gone. Runs js/api.js against a stand-in for the sign-in library.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const at = (p) => new URL('../' + p, import.meta.url);
const THEMES = { A: [{ id: 'a1', name: 'Time with my kids' }], B: [{ id: 'b1', name: 'Great meals' }] };
const NAMES = { A: [{ setting: 'Joes Coffee', name: 'Where Dad and I meet' }], B: [] };

/** js/api.js with a library that answers as whoever `lib.who` is, and counts what it is asked. */
function page() {
  const lib = { who: null, asked: [], listeners: [], files: {}, listError: null, removed: [], deletedLinks: 0 };
  const query = (table) => {
    const q = { op: 'select' };
    for (const m of ['select', 'order', 'eq', 'limit', 'contains', 'in', 'not']) q[m] = () => q;
    q.delete = () => { q.op = 'delete'; return q; };
    q.then = (done, fail) => {
      lib.asked.push(q.op + ' ' + table);
      if (table === 'shares' && q.op === 'delete') lib.deletedLinks++;
      const data = q.op === 'delete' ? [] : table === 'life_values' ? THEMES[lib.who] || [] : table === 'setting_names' ? NAMES[lib.who] || [] : [];
      return Promise.resolve({ data, error: null }).then(done, fail);
    };
    return q;
  };
  const emit = async (event, who) => { lib.who = who; for (const f of lib.listeners) await f(event, who ? { user: { id: who } } : null); };
  const client = {
    from: query,
    auth: {
      onAuthStateChange: (f) => { lib.listeners.push(f); },
      // As supabase-js does: the listeners hear of it before signOut resolves.
      signOut: async () => { await emit('SIGNED_OUT', null); return { error: null }; },
    },
    storage: { from: () => ({
      list: async (code) => (lib.listError ? { data: null, error: { message: lib.listError } } : { data: (lib.files[code] || []).map((name) => ({ name })), error: null }),
      remove: async (paths) => { lib.removed.push(...paths); return { data: [], error: null }; },
    }) },
  };
  const window = { supabase: { createClient: () => client } };
  window.top = window.self = window;
  const API = new Function('window', 'location', 'sessionStorage', readFileSync(at('js/api.js'), 'utf8') + '\nreturn API;')(window, { origin: 'https://centmemo.com', pathname: '/', search: '', hash: '' }, {});
  const heard = [];
  API.onAuthChange((session, startOver) => heard.push([session ? session.user.id : null, !!startOver]));
  return { API, lib, emit, heard };
}

// MEASURES (function): after a sign-out in another tab, the next person to sign in sees their own themes and place names, never the first person's
// IF RED (3): stop the release; one person's words would show to another
// SEEN RED: js/api.js: `if (id !== seen) forget();` -> `void seen;`
test('signed out in another tab: the page is told to start over, and the next person reads their own themes and place names', async () => {
  const { API, lib, emit, heard } = page();
  await emit('INITIAL_SESSION', 'A');
  assert.equal((await API.values())[0].name, 'Time with my kids');
  assert.equal((await API.settingNames())['Joes Coffee'], 'Where Dad and I meet');
  await emit('SIGNED_OUT', null);              // not this page's own sign-out
  await emit('SIGNED_IN', 'B');
  assert.deepEqual(heard, [['A', false], [null, true], ['B', true]]);
  assert.deepEqual((await API.values()).map((v) => v.name), ['Great meals'], 'the themes are the second person\'s');
  assert.deepEqual(await API.settingNames(), {}, 'and so are the place names');
});

// MEASURES (function): when a different person signs in on a page that showed someone else, the page starts over
// IF RED (3): stop the release; the first person's screens and choices could stay under the second
// SEEN RED: js/api.js: `(!!id && !!shown && id !== shown)` -> `false`
test('signed out here, then someone else signs in: the page is told to start over', async () => {
  const { API, emit, heard } = page();
  await emit('INITIAL_SESSION', 'A');
  await API.values();
  await API.signOut();
  await emit('SIGNED_IN', 'B');
  assert.deepEqual(heard, [['A', false], [null, false], ['B', true]]);
  assert.deepEqual((await API.values()).map((v) => v.name), ['Great meals']);
});

// MEASURES (function): a renewed session never reloads the page under the person or reads their themes again
// IF RED (2): hold the merge; a memo being written would be interrupted about once an hour
// SEEN RED: js/api.js: `if (id !== seen) forget();` -> `forget();`
test('the same person again, or a renewed session, starts nothing over and asks nothing twice', async () => {
  const { API, lib, emit, heard } = page();
  await emit('INITIAL_SESSION', 'A');
  await API.values();
  await emit('TOKEN_REFRESHED', 'A');
  await API.values();
  assert.equal(lib.asked.filter((a) => a === 'select life_values').length, 1, 'the themes were read once');
  await API.signOut();
  await emit('SIGNED_IN', 'A');
  assert.deepEqual(heard.map((h) => h[1]), [false, false, false, false]);
});

// MEASURES (feature): turning a link off fails out loud when its pictures can't be removed, and the link stays listed to try again
// IF RED (3): stop the release; a link would read as off while its pictures were still public
// SEEN RED: js/api.js: `const files = must(await client().storage.from('shared').list(code, { limit: 100 }));` -> `const files = (await client().storage.from('shared').list(code, { limit: 100 })).data || [];`
test('a link whose pictures can\'t be removed stays on, and says so', async () => {
  const { API, lib, emit } = page();
  await emit('INITIAL_SESSION', 'A');
  lib.listError = 'The server answered 503.';
  await assert.rejects(API.turnOffShare('c'.repeat(22)), /503/);
  assert.equal(lib.deletedLinks, 0, 'the link was not turned off over pictures that are still public');
});

// MEASURES (feature): turning a link off removes each of its pictures, then the link
// IF RED (3): stop the release; pictures would stay public after their link was off
// SEEN RED: js/api.js: `files.map((f) => code + '/' + f.name)` -> `[]`
test('control: a link is turned off after its pictures are removed', async () => {
  const { API, lib, emit } = page();
  await emit('INITIAL_SESSION', 'A');
  const code = 'c'.repeat(22);
  lib.files[code] = ['0.jpg', '1.jpg'];
  await API.turnOffShare(code);
  assert.deepEqual(lib.removed, [code + '/0.jpg', code + '/1.jpg']);
  assert.equal(lib.deletedLinks, 1);
});

// MEASURES (function): told to start over, the page reloads at its first screen, not at a place the earlier person opened; signed out, nothing the person saw stays drawn
// IF RED (2): hold the merge; the earlier person's screens would stay in the page behind the sign-in screen
// SEEN RED: js/app.js: `history.replaceState(null, '', location.pathname); return` -> `return`
// SOURCE RULE: the reload and the cleared screens happen only in a browser; this holds the two lines that do them until tools/test_web_states.mjs sees them
test('the page does what it is told: it reloads to start over, and the sign-in screen keeps nothing drawn', () => {
  const app = readFileSync(at('js/app.js'), 'utf8');
  assert.match(app, /API\.onAuthChange\(\(session, startOver\) => \{\s*(\/\/[^\n]*\n\s*)*if \(startOver\) \{ history\.replaceState\(null, '', location\.pathname\); return location\.reload\(\); \}/);
  const showAuth = app.slice(app.indexOf('function showAuth('), app.indexOf('function showApp('));
  assert.match(showAuth, /\[data-body\]'\)\.forEach\(\(b\) => b\.replaceChildren\(\)\)/);
});
