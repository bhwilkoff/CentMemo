// Golden tests for js/money/money.js. Run: node --test tests/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
const M = createRequire(import.meta.url)('../js/money/money.js');
const fixture = readFileSync(new URL('./fixtures/applecard-sample.csv', import.meta.url), 'utf8');

test('toMinor parses money without floats', () => {
  assert.equal(M.toMinor('64.37'), 6437);
  assert.equal(M.toMinor('1,082.00'), 108200);
  assert.equal(M.toMinor('-500.00'), -50000);
  assert.equal(M.toMinor('0.07'), 7);
  assert.equal(M.toMinor('7'), 700);
  assert.equal(M.toMinor('0.1'), 10);
  assert.throws(() => M.toMinor('1.234'));
  assert.throws(() => M.toMinor('abc'));
});

test('formatMinor', () => {
  assert.equal(M.formatMinor(-108200, 'USD'), '-$1,082.00');
  assert.equal(M.formatMinor(7, 'USD'), '$0.07');
});

test('Apple Card export: signs, dates, status, golden totals', async () => {
  const rows = await M.parseAppleCardCsv(fixture);
  assert.equal(rows.length, 7);
  assert.deepEqual(rows.map(r => r.amount_minor), [-6437, -6437, -108200, 50000, -999, -4158, -7]);
  assert.equal(rows.reduce((a, r) => a + r.amount_minor, 0), -76238);
  assert.equal(rows[0].txn_date, '2026-11-18');
  assert.equal(rows[0].posted_date, '2026-11-19');
  assert.equal(rows[4].status, 'pending');
  assert.equal(rows[4].posted_date, null);
  assert.equal(rows[0].merchant, 'Blue Pan Pizza');
});

test('source_id is stable and separates identical same-day rows', async () => {
  const a = await M.parseAppleCardCsv(fixture);
  const b = await M.parseAppleCardCsv(fixture);
  assert.deepEqual(a.map(r => r.source_id), b.map(r => r.source_id));
  assert.equal(new Set(a.map(r => r.source_id)).size, 7);
  assert.match(a[0].source_id, /:0$/);
  assert.match(a[1].source_id, /:1$/);
  assert.equal(a[0].source_id.split(':')[1], a[1].source_id.split(':')[1]);
});

test('refuses a file that is not an Apple Card export', async () => {
  await assert.rejects(M.parseAppleCardCsv('Date,Amount\n1/1/2026,5'), /not an Apple Card export/);
});

test('store names: cleaned, initials, hue match the golden (D8; Swift reads the same file)', () => {
  const golden = JSON.parse(readFileSync(new URL('./fixtures/merchant-names.json', import.meta.url), 'utf8'));
  assert.ok(golden.length >= 12);
  for (const g of golden) {
    const name = M.cleanMerchant(g.raw);
    assert.equal(name, g.name, g.raw);
    assert.equal(M.merchantInitials(name), g.initials, g.raw);
    assert.equal(M.merchantHue(name, 6), g.hue, g.raw);
    assert.equal(M.settingPattern(name), g.pattern, g.raw);
    // The pattern must find the raw descriptor it came from (PostgREST ilike, * = any).
    const rx = new RegExp('^' + g.pattern.split('*').map((w) => w.replace(/[.+?^${}()|[\]\\]/g, '\\$&')).join('.*') + '$', 'is');
    assert.ok(rx.test(g.raw), g.pattern + ' finds ' + g.raw);
  }
  assert.equal(M.settingPattern('&&'), '', 'no words, no pattern');
});

const fx = (f) => readFileSync(new URL('./fixtures/' + f, import.meta.url), 'utf8');
test('detectExport names each source by its header, and refuses others', () => {
  assert.equal(M.detectExport(fixture), 'applecard');
  assert.equal(M.detectExport(fx('venmo-sample.csv')), 'venmo');
  assert.equal(M.detectExport(fx('paypal-sample.csv')), 'paypal');
  assert.equal(M.detectExport(fx('cashapp-sample.csv')), 'cashapp');
  assert.equal(M.detectExport('Name,Amount\nCoffee,3.00\n'), null);
});
test('Venmo: skips title, balance, and disclaimer rows; keeps notes; signs money out', () => {
  const r = M.parseVenmoCsv(fx('venmo-sample.csv'));
  assert.deepEqual(r.map((x) => [x.source_id, x.txn_date, x.amount_minor, x.merchant, x.description]), [
    ['venmo:3912345678901234567', '2026-11-03', -1850, 'Alex Rivera', 'Pizza night 🍕, my half'],
    ['venmo:3912345678901234568', '2026-11-05', 4000, 'Jordan Lee', 'Concert tickets'],
    ['venmo:3912345678901234569', '2026-11-09', -102150, '', ''],
  ]);
});
test('PayPal: maps by header, drops Memo (hold) rows, keeps the note', () => {
  const r = M.parsePayPalCsv(fx('paypal-sample.csv'));
  assert.deepEqual(r.map((x) => [x.source_id, x.txn_date, x.amount_minor, x.merchant, x.description]), [
    ['paypal:8AB12345CD678901E', '2026-11-02', -2399, 'Riverside Bookshop', 'Used poetry book'],
    ['paypal:9XY12345CD678901F', '2026-11-02', 2399, '', ''],
    ['paypal:1ZZ12345CD678901G', '2026-11-04', -125000, 'Sam Okafor', 'November rent, thank you!'],
  ]);
});
test('Cash App: drops FAILED; a card purchase has the store as merchant and no note', () => {
  const r = M.parseCashAppCsv(fx('cashapp-sample.csv'));
  assert.deepEqual(r.map((x) => [x.source_id, x.amount_minor, x.merchant, x.description]), [
    ['cashapp:rmgsrz', -290, 'MTA*NYCT PAYGO', ''],
    ['cashapp:7jdb8q', -1500, 'Dana Park', 'Lunch with Dana'],
    ['cashapp:4pp9tt', 100000, 'Mom', 'Birthday gift 🎂'],
  ]);
});
test('looseMinor reads every sign style the three apps use', () => {
  for (const [t, v] of [['- $65.00', -6500], ['+ $10.00', 1000], ['-$2.90', -290], ['($2.90)', -290], ['$1', 100], ['-6.99', -699], ['"1,234.50"'.replace(/"/g, ''), 123450]]) assert.equal(M.looseMinor(t), v, t);
});

test('a month by category adds up to its spending (shared with Swift)', () => {
  const f = JSON.parse(readFileSync(new URL('./fixtures/category-spending.json', import.meta.url), 'utf8'));
  assert.deepEqual(M.byCategory(f.rows).map((p) => [p.category, p.spent]), f.parts);
});

// MEASURES (function): a person's theme bar adds up to the month's Spent, what has no theme included
// IF RED (1): fix byTheme (and Swift's ThemeStrip) before merging
// SEEN RED: js/money/money.js: `parts.concat({ theme: '', spent: rest, currency })` -> `parts`
test('the theme bar is the whole month (shared with Swift)', () => {
  const f = JSON.parse(readFileSync(new URL('./fixtures/theme-strip.json', import.meta.url), 'utf8'));
  const rows = f.rows.map((r) => ({ ...r, skipped_at: r.skipped ? 'x' : null }));
  const parts = M.byTheme(rows, (r) => r.themes);
  assert.deepEqual(parts.map((p) => [p.theme, p.spent]), f.parts);
  assert.equal(parts.reduce((a, p) => a + p.spent, 0), f.spent);
});

// MEASURES (function): a trip's euros are not added to dollars in By category or the theme bar
// IF RED (1): fix byCategory or byTheme (and Swift's CategorySpending, ThemeStrip) before merging
// SEEN RED: js/money/money.js: `key = currency + category` -> `key = category`
test('categories and themes keep each currency apart', () => {
  const t = (amount_minor, currency, theme) => ({ amount_minor, currency, category: 'Restaurants', status: 'booked', themes: [theme] });
  const rows = [t(-1000, 'USD', 'Great meals'), t(-500, 'USD', 'Great meals'), t(-9000, 'EUR', 'Great meals')];
  assert.deepEqual(M.byCategory(rows).map((p) => [p.category, p.spent, p.currency]), [['Restaurants', 9000, 'EUR'], ['Restaurants', 1500, 'USD']]);
  assert.deepEqual(M.byTheme(rows, (r) => r.themes), [{ theme: 'Great meals', spent: 1500, currency: 'USD' }]);
});

// MEASURES (function): a 100 euro purchase is not told to them as 100 dollars
// IF RED (1): fix byCurrency before merging
// SEEN RED: js/money/money.js: `sums.set(t.currency || 'USD', (sums.get(t.currency || 'USD')` -> `sums.set('USD', (sums.get('USD')`
test('two currencies are never added together', () => {
  const rows = [{ currency: 'USD', amount_minor: -100 }, { currency: 'EUR', amount_minor: -10000 }, { currency: 'USD', amount_minor: -50 }];
  assert.deepEqual(M.byCurrency(rows), [{ currency: 'EUR', minor: -10000 }, { currency: 'USD', minor: -150 }]);
});

// MEASURES (function): a person sees a purchase's tile marked as the wrong kind, or a kind made up from the store's name.
// IF RED (2): fix the category words in categoryFamily, on both platforms.
// SEEN RED: js/money/money.js: `travel: ['gas', 'transportation',` -> `travel: ['transportation',`
test('a category is one of six kinds, by its own words only', () => {
  for (const c of JSON.parse(readFileSync(new URL('./fixtures/category-family.json', import.meta.url)))) {
    assert.equal(M.categoryFamily(c.category), c.family, JSON.stringify(c.category));
  }
});
