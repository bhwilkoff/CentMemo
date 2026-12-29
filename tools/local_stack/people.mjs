// The stand-in's three synthetic people, with the names the policies know (Decision 073)
// and passwords made here, for this computer only. The owner gets the demo ledger, with
// the two purchases the UI tests open at the ids they expect (apple/UITests Fixture).
import { spawnSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
const [statusFile, usersFile] = process.argv.slice(2);
const env = Object.fromEntries(readFileSync(statusFile, 'utf8').split('\n').filter((l) => l.includes('=')).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1).replace(/^"|"$/g, '')]));
const users = {};
for (const [who, email] of [['owner', 'test-owner@centmemo.com'], ['stranger', 'test-stranger@centmemo.com'], ['reviewer', 'review@centmemo.com']]) {
  users[who] = { email, password: randomBytes(18).toString('base64url') };
  const r = await fetch(env.API_URL + '/auth/v1/admin/users', { method: 'POST',
    headers: { apikey: env.SECRET_KEY, authorization: 'Bearer ' + env.SERVICE_ROLE_KEY, 'content-type': 'application/json' },
    body: JSON.stringify({ ...users[who], email_confirm: true }) });
  if (!r.ok) throw new Error(`${who}: ${r.status} ${await r.text()}`);
}
writeFileSync(usersFile, JSON.stringify(users), { mode: 0o600 });
for (const who of ['owner', 'reviewer']) {
  const s = spawnSync('node', ['tools/seed_demo.mjs', who], { stdio: 'inherit',
    env: { ...process.env, CENTMEMO_SERVER: env.API_URL, CENTMEMO_KEY: env.PUBLISHABLE_KEY, CENTMEMO_USERS: usersFile, ...(who === 'owner' ? { CENTMEMO_FIXED_IDS: '1' } : {}) } });
  if (s.status) process.exit(s.status);
}
