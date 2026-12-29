// Any bank's CSV (Decision 078). The Swift reader answers to the same fixture
// (apple/Tests/BankFileTests.swift). Run: node --test tests/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import '../js/money/money.js';

const M = globalThis.CentMoney;
const F = JSON.parse(readFileSync(new URL('./fixtures/bank-files.json', import.meta.url), 'utf8'));

test('amounts as banks around the world write them', () => {
  for (const [text, minor] of F.amounts) assert.equal(M.bankAmount(text), minor, text);
  for (const text of F.notAmounts) assert.throws(() => M.bankAmount(text), undefined, text);
});
test('dates, and a day that does not exist is refused', () => {
  for (const [text, order, day] of F.dates) assert.equal(M.bankDate(text, order), day, text);
  for (const [text, order] of F.notDates) assert.throws(() => M.bankDate(text, order), undefined, text);
});
test('a file settles the order of its dates, or says it cannot', () => {
  assert.equal(M.dateOrder(['03/11/2026', '23/11/2026']), 'dmy');
  assert.equal(M.dateOrder(['03/11/2026', '11/23/2026']), 'mdy');
  assert.equal(M.dateOrder(['03/11/2026', '04/11/2026']), null);
});
for (const [i, f] of F.files.entries()) test(f.name, async () => {
  const file = await M.openFile(f.text);
  assert.deepEqual(Object.keys(file.ask).sort(), f.ask);
  const rows = await file.rows(f.answers);
  assert.deepEqual(rows.map((r) => [r.txn_date, r.amount_minor, r.currency, r.merchant]), f.rows);
  assert.equal(new Set(rows.map((r) => r.source_id)).size, rows.length, 'every row has its own id');
  assert.deepEqual((await file.rows(f.answers)).map((r) => r.source_id), rows.map((r) => r.source_id), 'and keeps it the next time');
  assert.equal(rows[0].source_id, F.firstSourceIDs[i]);
});
test('a file that is not a statement is refused in plain words', async () => {
  for (const t of F.refused) await assert.rejects(M.openFile(t), /couldn\u2019t find a date and an amount/);
});
test('older encodings keep their letters', () => {
  assert.equal(M.fileText(Uint8Array.from([0x42, 0xe4, 0x63]).buffer), 'B\u00e4c');
  assert.equal(M.fileText(Uint8Array.from([0xff, 0xfe, 0x42, 0x00]).buffer), 'B');
});
test('a currency without cents is shown without them, and one with thousandths is refused', async () => {
  assert.equal(M.formatMinor(-120000, 'JPY'), '-JPY 1,200');
  assert.equal(M.formatMinor(-120000, 'EUR'), '-EUR 1,200.00');
  const f = await M.openFile('Date,Description,Amount\n2026-11-03,Sample,-1.50\n');
  await assert.rejects(f.rows({ account: 'A', currency: 'KWD' }), /can\u2019t keep KWD/);
});
