// The web's unsent memos (js/outbox.js). Run: node --test tests/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
const O = createRequire(import.meta.url)('../js/outbox.js');

function store() {
  const m = new Map();
  return { getItem: (k) => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)), removeItem: (k) => m.delete(k),
    key: (i) => [...m.keys()][i] ?? null, get length() { return m.size; } };
}
const draft = (body) => ({ body, ids: [] });
const refusal = () => Object.assign(new Error('violates foreign key'), { code: '23503' });

// MEASURES (function): a memo cleared and then restored is not deleted from their Narrative later
// IF RED (1): fix forget() before merging
// SEEN RED: js/outbox.js: `forget(who, id) { remove(name(who, id));` -> `forget(who, id) {`
test('an edit taken back is never sent', async () => {
  const box = O.create(store()), sent = [];
  box.keep('ann', 't1', draft(''));
  box.forget('ann', 't1');
  await box.sendAll('ann', async (id) => sent.push(id));
  assert.deepEqual(sent, []);
});

// MEASURES (function): one memo that can never save does not leave every later memo unsent
// IF RED (1): fix sendAll() before merging
// SEEN RED: js/outbox.js: `if (refused(err)) continue; return;` -> `return;`
test('a memo the server refuses does not hold back the next one', async () => {
  const box = O.create(store()), sent = [];
  box.keep('ann', 'gone', draft('a'));
  box.keep('ann', 't2', draft('b'));
  await box.sendAll('ann', async (id) => { if (id === 'gone') throw refusal(); sent.push(id); });
  assert.deepEqual(sent, ['t2']);
  assert.equal(box.read('ann', 'gone').body, 'a', 'the refused words stay');
});

// MEASURES (function): writing offline keeps every memo and does not hammer the server
// IF RED (2): fix refused() before merging
// SEEN RED: js/outbox.js: `if (refused(err)) continue; return;` -> `continue;`
test('no signal stops the pass and keeps everything', async () => {
  const box = O.create(store());
  let tries = 0;
  box.keep('ann', 't1', draft('a'));
  box.keep('ann', 't2', draft('b'));
  await box.sendAll('ann', async () => { tries += 1; throw new Error('TypeError: Failed to fetch'); });
  assert.equal(tries, 1);
  assert.equal(box.count('ann'), 2);
});

// MEASURES (function): a shared browser never shows or sends the last person's private words
// IF RED (1): do not ship the web app
// SEEN RED: js/outbox.js: `clear(who) { mine(who).forEach(remove); },` -> `clear(who) {},`
test("another person's words are neither sent nor read, and sign-out removes your own", async () => {
  const s = store(), box = O.create(s), sent = [];
  box.keep('ann', 't1', draft('private'));
  assert.equal(box.read('bo', 't1'), null);
  await box.sendAll('bo', async (id) => sent.push(id));
  assert.deepEqual(sent, []);
  box.clear('ann');
  assert.equal(s.length, 0);
});

// MEASURES (function): a memo written before the update is still saved, not lost
// IF RED (2): fix legacy() before merging
// SEEN RED: js/outbox.js: `keys().filter((k) => legacy(k) || k.startsWith` -> `keys().filter((k) => k.startsWith`
test('a memo kept by an earlier build is still sent', async () => {
  const s = store(), box = O.create(s), sent = [];
  s.setItem('centmemo-unsent-t9', JSON.stringify(draft('old')));
  await box.sendAll('ann', async (id, d) => sent.push([id, d.body]));
  assert.deepEqual(sent, [['t9', 'old']]);
  assert.equal(s.length, 0);
});

// MEASURES (function): words written after the update are not replaced by an older draft of the same memo
// IF RED (1): fix keep() before merging
// SEEN RED: js/outbox.js: `JSON.stringify(d)); remove(PREFIX + id); }` -> `JSON.stringify(d)); }`
test('a newer draft replaces the one an earlier build kept', async () => {
  const s = store(), box = O.create(s), sent = [];
  s.setItem('centmemo-unsent-t1', JSON.stringify(draft('old')));
  box.keep('ann', 't1', draft('new'));
  await box.sendAll('ann', async (id, d) => sent.push(d.body));
  assert.deepEqual(sent, ['new']);
});

// MEASURES (function): with storage blocked by the browser, the app opens and a memo still saves
// IF RED (1): do not ship the web app
// SEEN RED: js/outbox.js: `const raw = (k) => { try { return store.getItem(k); } catch (_) { return null; } };` -> `const raw = (k) => store.getItem(k);`
test('blocked storage never throws', () => {
  const box = O.create(null);
  box.keep('ann', 't1', draft('a'));
  assert.equal(box.read('ann', 't1'), null);
  box.sent('ann', 't1', draft('a'));
  assert.equal(box.count('ann'), 0);
});

const same = (a, b) => a.body === b.body;

// MEASURES (function): a memo they cleared while it was being saved does not stay in their Narrative
// IF RED (1): fix onServer() before merging
// SEEN RED: js/outbox.js: `        held = null;` -> ``
test('what they went back to is sent when an edit is already on its way', async () => {
  const server = O.onServer(draft(''), same);
  let land;
  const going = server.put(draft('hello'), () => new Promise((r) => { land = r; }));
  await Promise.resolve();
  assert.equal(server.has(draft('')), false);
  land(); await going;
  assert.equal(server.has(draft('')), false);
  assert.equal(server.has(draft('hello')), true);
});

// MEASURES (function): the last words they wrote are the ones kept, not whichever save arrived last
// IF RED (1): fix onServer() before merging
// SEEN RED: js/outbox.js: `const turn = line.then(save);` -> `const turn = Promise.resolve().then(save);`
test('saves of one memo go in the order they were written', async () => {
  const server = O.onServer(draft(''), same), landed = [];
  const slow = server.put(draft('a'), async () => { await new Promise((r) => setTimeout(r, 10)); landed.push('a'); });
  const quick = server.put(draft('b'), async () => { landed.push('b'); });
  await Promise.all([slow, quick]);
  assert.deepEqual(landed, ['a', 'b']);
});
