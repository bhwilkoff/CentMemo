// One switch, every promise (Decision 066): the server's SHARE_FINANCEKIT, the
// iPhone's ConnectorPolicy.sharesWallet, and every page that tells people
// whether Claude sees Apple Wallet data must agree. Turning sharing on is one
// commit that flips both switches and rewrites these promises together.
// Run: node --test tests/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');

export function serverShares(src) {
  const m = src.match(/const SHARE_FINANCEKIT = (true|false);/);
  if (!m) throw new Error('SHARE_FINANCEKIT not found');
  return m[1] === 'true';
}
export function appShares(src) {
  const m = src.match(/static let sharesWallet = (true|false)/);
  if (!m) throw new Error('sharesWallet not found');
  return m[1] === 'true';
}
// Every page that says whether Claude sees Apple Wallet: the words that say never, and the
// words that say only by the person's own choice (Decision 077).
const NEVER = /never (shared with Claude|sees|see|reads|includes?)[^.]{0,30}Apple Wallet|Apple Wallet[^.]{0,40}never shared with Claude/;
export const PAGES = [
  ['connect/index.html', /from Apple Wallet only if you turn that on/],
  ['support/index.html', /Apple Wallet purchases only if you turn that on/],
  ['docs/store/REVIEW-NOTES.md', /separate switch, off by default/],
  ['docs/store/LISTING.md', /Apple Wallet purchases only if you turn that on/],
  ['docs/store/DIRECTORY.md', /Apple Wallet purchases only if you turn that on/],
  ['privacy/index.html', /only if you turn that on, which is a separate choice/],
  ['oauth/consent/index.html', /from Apple Wallet only if you turn that on/],
  ['press/index.html', /Apple Wallet purchases only if you turn that on/],
  ['js/app.js', /from Apple Wallet only if you turn that on/],
  ['apple/Core/Finance/ConnectorPolicy.swift', /only if you turn that on under Connect Claude/],
];
const flat = (s) => s.replace(/\s+/g, ' ');
export function contradictions(shares, files) {
  return PAGES.filter(([p, choice]) => shares ? NEVER.test(flat(files[p]).replace(/It never sees purchases from Apple Wallet\."/, '')) || !choice.test(flat(files[p])) : choice.test(flat(files[p]))).map(([p]) => p);
}

const files = Object.fromEntries(PAGES.map(([p]) => [p, read(p)]));
const server = serverShares(read('supabase/functions/mcp/index.ts'));
const app = appShares(read('apple/Core/Finance/ConnectorPolicy.swift'));

test('the server and the iPhone agree on sharing Wallet data', () => {
  assert.equal(app, server);
});

test('every page tells the truth about the switch', () => {
  assert.deepEqual(contradictions(server, files), []);
});

test('negative control: a page that still says "never", or one left behind when sharing ends, is caught', () => {
  const stale = { ...files, 'support/index.html': files['support/index.html'] + ' Claude never sees Apple Wallet purchases.' };
  assert.deepEqual(contradictions(true, stale), ['support/index.html']);
  assert.deepEqual(contradictions(false, files), PAGES.map(([p]) => p));
});

test('the choice is worded the same in the app and on the web', () => {
  const js = read('js/api.js').match(/const WALLET_CHOICE = '([^\n]*)';/)[1].replace(/\\u2019/g, '\u2019');
  const swift = files['apple/Core/Finance/ConnectorPolicy.swift'].match(/static let walletChoice = "([^\n]*)"/)[1];
  assert.equal(js, swift);
});

test('nothing claims permission Apple has not given', () => {
  for (const p of ['docs/store/REVIEW-NOTES.md', 'privacy/index.html', 'connect/index.html', 'docs/store/LISTING.md']) assert.doesNotMatch(files[p], /written permission|Apple (has )?(approved|permitted)/i, p);
});
