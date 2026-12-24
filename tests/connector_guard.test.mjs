// The Claude connector must never read FinanceKit rows until Apple permits
// it (FinanceKit APIs Addendum 3.2). Every data read in the MCP function
// must go through guarded()/txns(), and the switch must stay off.
// Run: node --test tests/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const src = readFileSync(new URL('../supabase/functions/mcp/index.ts', import.meta.url), 'utf8');

// Wallet tables are read only inside guarded(), and nothing else may be read at all: a new
// table, view, embed, or function has to be added here by a person who checked it.
const WALLET = ['transactions', 'accounts', 'balances'];
const PLAIN = ['memos', 'memo_values', 'life_values', 'setting_names'];
const FUNCTIONS = ['spending_summary'];

export function unguardedReads(code) {
  const bad = [];
  for (const m of code.matchAll(/\.\s*(from|rpc)\s*\(\s*(['"`])?([\w-]*)\2?/g)) {
    const [hit, kind, quote, name] = m;
    const before = code.slice(Math.max(0, m.index - 60), m.index);
    if (kind === 'from' && /\b(Array|Object|Uint8Array|Buffer)$/.test(before)) continue;
    const ok = !quote ? false
      : kind === 'rpc' ? FUNCTIONS.includes(name)
      : PLAIN.includes(name) || (WALLET.includes(name) && /guarded\(\s*supabase\s*$/.test(before));
    if (!ok) bad.push(hit.replace(/\s+/g, ''));
  }
  // An embed reads the other table through this one.
  for (const m of code.matchAll(/\.\s*select\s*\(\s*(['"`])((?:(?!\1)[\s\S])*)\1/g)) {
    const embeds = [...m[2].matchAll(/(\w+)(?:!\w+)?\s*\(/g)].map((e) => e[1]).filter((n) => !PLAIN.includes(n));
    const before = code.slice(Math.max(0, m.index - 80), m.index);
    if (embeds.length && !/guarded\(\s*supabase\s*\.\s*from\([^)]*\)\s*$/.test(before)) bad.push('embed ' + embeds.join());
  }
  return bad;
}

test('FinanceKit sharing switch is off', () => {
  assert.match(src, /const SHARE_FINANCEKIT = false;/);
});

test('every transactions/accounts/balances read is guarded', () => {
  assert.deepEqual(unguardedReads(src), []);
});

test('spending_summary asks the database to exclude FinanceKit', () => {
  assert.match(src, /exclude_financekit: !SHARE_FINANCEKIT/);
});

test('negative control: an unguarded read is caught', () => {
  for (const code of [
    "const r = await supabase.from('transactions').select('*');",
    'await supabase.from("transactions").select("*")',
    "await supabase\n  .from('balances')\n  .select('*')",
    "await supabase.from('memos').select('*, transactions(*)')",
    "await supabase.from('memos').select('*, import_batches(*)')",
    "await supabase.rpc('wallet_rows')",
    "await supabase.from(table).select('*')",
  ]) assert.notDeepEqual(unguardedReads(code), [], code);
});
