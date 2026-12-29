// The stand-in server for a computer without Docker (GitHub's Macs), so the app's tap
// tests run in a simulator beside it. Postgres and PostgREST are the real programs, and
// every migration in the repository runs, so row-level security is the shipped one. Sign-in
// and file storage are small copies of Supabase's, checked by the same suites as the rest
// (tools/test_rls.mjs, test_shares.mjs, test_signout_scope.mjs). Synthetic people only.
//
// node tools/local_stack/native.mjs          runs until stopped; writes build/local-native/env
// Needs postgres and postgrest on PATH (brew install postgresql@17 postgrest), or
// PG_BIN=<folder> and POSTGREST=<command>.
import { spawn, spawnSync } from 'node:child_process';
import { createHmac, randomBytes, randomUUID, timingSafeEqual } from 'node:crypto';
import { mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { handleDelete } from '../../supabase/functions/delete-account/apple.js';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const WORK = path.join(ROOT, 'build/local-native');
const PORT = 54321, PG_PORT = 54329, REST_PORT = 54330;
const KEY = 'sb_publishable_local_stand_in', SECRET = randomBytes(32).toString('hex');
const BIN = process.env.PG_BIN ? process.env.PG_BIN + '/' : '';
rmSync(WORK, { recursive: true, force: true });
mkdirSync(path.join(WORK, 'files'), { recursive: true });

const run = (cmd, args, opts = {}) => {
  const r = spawnSync(cmd, args, { encoding: 'utf8', ...opts });
  if (r.status) throw new Error(`${cmd} ${args.join(' ')}\n${r.stdout}${r.stderr}${r.error || ''}`);
  return r.stdout;
};
const DATA = path.join(WORK, 'pg');
run(BIN + 'initdb', ['-D', DATA, '-U', 'postgres', '-A', 'trust', '-E', 'UTF8', '--locale=C']);
const kids = [];
const start = (name, cmd, args, env) => { const p = spawn(cmd, args, { stdio: ['ignore', 'inherit', 'inherit'], env: { ...process.env, ...env } }); p.on('exit', (c) => { if (!stopping) { console.error(`${name} stopped (${c})`); stop(1); } }); kids.push(p); };
let stopping = false;
function stop(code = 0) { stopping = true; kids.forEach((k) => k.kill('SIGINT')); setTimeout(() => process.exit(code), 500); }
process.on('SIGTERM', () => stop()); process.on('SIGINT', () => stop());
start('postgres', BIN + 'postgres', ['-D', DATA, '-p', PG_PORT, '-k', '/tmp', '-c', 'listen_addresses=127.0.0.1', '-c', 'log_min_messages=fatal']);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
for (let i = 0; ; i++) { if (!spawnSync(BIN + 'pg_isready', ['-h', '127.0.0.1', '-p', PG_PORT]).status) break; if (i > 100) throw new Error('postgres did not start'); await sleep(200); }
const psql = (args) => run(BIN + 'psql', ['-h', '127.0.0.1', '-p', PG_PORT, '-U', 'postgres', '-v', 'ON_ERROR_STOP=1', '-q', ...args]);
psql(['-f', path.join(ROOT, 'tools/local_stack/shim.sql')]);
for (const f of readdirSync(path.join(ROOT, 'supabase/migrations')).sort()) psql(['-1', '-f', path.join(ROOT, 'supabase/migrations', f)]);

// The leaver is for deleting: the database takes only people who came through Apple, so its sign-in says so.
const people = {};
for (const [who, email] of [['owner', 'test-owner@centmemo.com'], ['stranger', 'test-stranger@centmemo.com'], ['reviewer', 'review@centmemo.com'], ['leaver', 'test-leaver@centmemo.com']]) {
  people[who] = { email, password: randomBytes(18).toString('base64url'), id: randomUUID() };
  psql(['-c', `insert into auth.users (id, email) values ('${people[who].id}', '${email}')`]);
}
start('postgrest', ...(process.env.POSTGREST || 'postgrest').split(' ').reduce((a, w, i) => (i ? a[1].push(w) : a.push(w, []), a), []), {
  PGRST_DB_URI: `postgres://authenticator:local@127.0.0.1:${PG_PORT}/postgres`, PGRST_DB_SCHEMAS: 'public,storage', PGRST_DB_ANON_ROLE: 'anon',
  PGRST_DB_EXTRA_SEARCH_PATH: 'public,extensions', PGRST_JWT_SECRET: SECRET, PGRST_SERVER_PORT: String(REST_PORT), PGRST_SERVER_HOST: '127.0.0.1', PGRST_DB_MAX_ROWS: '1000', PGRST_LOG_LEVEL: 'crit' });

// Sign-in: the password grant, refresh with rotation, and sign-out of one session or all.
const b64 = (o) => Buffer.from(typeof o === 'string' ? o : JSON.stringify(o)).toString('base64url');
const seal = (claims) => { const head = b64({ alg: 'HS256', typ: 'JWT' }) + '.' + b64(claims); return head + '.' + createHmac('sha256', SECRET).update(head).digest('base64url'); };
const claimsOf = (req) => {
  const [h, p, s] = String(req.headers.authorization || '').replace(/^Bearer /, '').split('.');
  if (!s) return null;
  const want = createHmac('sha256', SECRET).update(h + '.' + p).digest(), got = Buffer.from(s, 'base64url');
  return want.length === got.length && timingSafeEqual(want, got) ? JSON.parse(Buffer.from(p, 'base64url')) : null;
};
const sessions = new Map();   // refresh token -> { who, session }
function open(who, session = randomUUID()) {
  const now = Math.floor(Date.now() / 1000), u = people[who], app_metadata = { provider: 'email', providers: ['email'] };
  const refresh_token = randomBytes(12).toString('base64url');
  sessions.set(refresh_token, { who, session });
  const user = { id: u.id, aud: 'authenticated', role: 'authenticated', email: u.email, app_metadata, user_metadata: {}, created_at: new Date(0).toISOString() };
  return { access_token: seal({ sub: u.id, aud: 'authenticated', role: 'authenticated', email: u.email, app_metadata, session_id: session, amr: [{ method: who === 'leaver' ? 'oauth' : 'password', timestamp: now }], iat: now, exp: now + 3600 }),
    token_type: 'bearer', expires_in: 3600, expires_at: now + 3600, refresh_token, user };
}

const rest = (req, p, init = {}) => fetch(`http://127.0.0.1:${REST_PORT}/${p}`, { ...init, headers: { authorization: req.headers.authorization, 'accept-profile': 'storage', 'content-profile': 'storage', 'content-type': 'application/json', prefer: 'return=representation', ...(init.headers || {}) } });
const row = (bucket, name) => `objects?bucket_id=eq.${encodeURIComponent(bucket)}&name=eq.${encodeURIComponent(name)}`;
const disk = (bucket, name) => path.join(WORK, 'files', Buffer.from(bucket + '/' + name).toString('hex'));
const read = (bucket, name) => { try { return readFileSync(disk(bucket, name)); } catch (_) { return null; } };
const signed = new Map();

const server = createServer(async (req, res) => {
  const chunks = []; for await (const c of req) chunks.push(c);
  const body = Buffer.concat(chunks), url = new URL(req.url, 'http://x'), p = decodeURIComponent(url.pathname);
  const cors = { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*, authorization, apikey, content-type, prefer, x-client-info, x-upsert, accept-profile, content-profile, cache-control, range', 'access-control-allow-methods': '*', 'access-control-expose-headers': 'content-range' };
  const send = (code, out, type = 'application/json') => { res.writeHead(code, { ...cors, 'content-type': type }); res.end(Buffer.isBuffer(out) ? out : JSON.stringify(out)); };
  const json = () => { try { return JSON.parse(body); } catch (_) { return {}; } };
  try {
    if (req.method === 'OPTIONS') return send(200, {});
    if (p === '/auth/v1/token') {
      const j = json();
      if (url.searchParams.get('grant_type') === 'password') {
        const who = Object.keys(people).find((k) => people[k].email === j.email && people[k].password === j.password);
        return who ? send(200, open(who)) : send(400, { error_code: 'invalid_credentials', msg: 'Invalid login credentials' });
      }
      const held = sessions.get(j.refresh_token);
      if (!held) return send(400, { error_code: 'refresh_token_not_found', msg: 'Invalid Refresh Token: Refresh Token Not Found' });
      sessions.delete(j.refresh_token);
      return send(200, open(held.who, held.session));
    }
    if (p === '/auth/v1/logout' || p === '/auth/v1/user') {
      const c = claimsOf(req);
      if (!c) return send(401, { msg: 'invalid JWT' });
      if (p.endsWith('user')) return send(200, { id: c.sub, email: c.email, aud: 'authenticated', role: 'authenticated', app_metadata: c.app_metadata, user_metadata: {} });
      const all = url.searchParams.get('scope') !== 'local';
      for (const [t, s] of sessions) if (all ? people[s.who].id === c.sub : s.session === c.session_id) sessions.delete(t);
      res.writeHead(204, cors); return res.end();
    }
    // The shipped function itself. A person whose row is gone can't sign in again.
    if (p === '/functions/v1/delete-account') {
      const r = await handleDelete(new Request('http://127.0.0.1:' + PORT + p, { method: req.method, headers: { authorization: req.headers.authorization || '' }, body }), {
        env: { SUPABASE_URL: 'http://127.0.0.1:' + PORT, SUPABASE_ANON_KEY: KEY, SUPABASE_SERVICE_ROLE_KEY: seal({ role: 'service_role', sub: randomUUID() }) } });
      const left = psql(['-At', '-c', 'select id from auth.users']).split('\n');
      for (const k of Object.keys(people)) if (!left.includes(people[k].id)) delete people[k];
      for (const [t, x] of sessions) if (!people[x.who]) sessions.delete(t);
      return send(r.status, await r.json());
    }
    if (p.startsWith('/rest/v1/')) {
      const h = Object.fromEntries(Object.entries(req.headers).filter(([k]) => !['host', 'connection', 'content-length', 'apikey', 'accept-encoding'].includes(k)));
      if (h.authorization === 'Bearer ' + KEY) delete h.authorization;
      const r = await fetch(`http://127.0.0.1:${REST_PORT}/${req.url.slice('/rest/v1/'.length)}`, { method: req.method, headers: h, body: ['GET', 'HEAD'].includes(req.method) ? undefined : body });
      const out = Buffer.from(await r.arrayBuffer()), keep = {};
      for (const k of ['content-type', 'content-range', 'location']) if (r.headers.get(k)) keep[k] = r.headers.get(k);
      res.writeHead(r.status, { ...cors, ...keep }); return res.end(out);
    }
    if (p.startsWith('/storage/v1/object')) {
      const parts = p.slice('/storage/v1/object'.length).split('/').filter(Boolean);
      const bad = () => send(400, { statusCode: '404', error: 'not_found', message: 'Object not found' });
      if (parts[0] === 'public') {
        const data = parts[1] === 'shared' && read(parts[1], parts.slice(2).join('/'));
        return data ? send(200, data, 'image/jpeg') : bad();
      }
      if (parts[0] === 'sign' && req.method === 'GET') {
        const name = signed.get(url.searchParams.get('token')), data = name && read(parts[1], name);
        return data ? send(200, data, 'application/octet-stream') : bad();
      }
      if (!claimsOf(req)) return send(400, { statusCode: '403', message: 'new row violates row-level security policy' });
      const mine = async (b, n) => { const r = await rest(req, row(b, n) + '&select=name'); return r.ok && (await r.json()).length === 1; };
      if (parts[0] === 'sign') {
        const name = parts.slice(2).join('/');
        if (!await mine(parts[1], name)) return bad();
        const token = randomBytes(12).toString('base64url'); signed.set(token, name);
        return send(200, { signedURL: `/object/sign/${parts[1]}/${name}?token=${token}` });
      }
      if (parts[0] === 'list') {
        const prefix = json().prefix || '', at = prefix ? prefix.replace(/\/?$/, '/') : '';
        const r = await rest(req, `objects?bucket_id=eq.${parts[1]}&name=like.${encodeURIComponent(at)}*&select=id,name`);
        const names = new Map(); for (const o of await r.json()) { const [first, ...more] = o.name.slice(at.length).split('/'); names.set(first, more.length ? null : o.id); }
        return send(200, [...names].map(([name, id]) => ({ name, id })));
      }
      const bucket = parts[0] === 'authenticated' ? parts[1] : parts[0], name = parts.slice(parts[0] === 'authenticated' ? 2 : 1).join('/');
      if (req.method === 'POST' || req.method === 'PUT') {
        const upsert = req.headers['x-upsert'] === 'true' || req.method === 'PUT';
        const kinds = { attachments: ['image/jpeg', 'application/pdf', 'image/png', 'application/octet-stream'], shared: ['image/jpeg'] }[bucket];
        const type = String(req.headers['content-type'] || '').split(';')[0];
        if (!kinds?.includes(type)) return send(400, { statusCode: '415', error: 'invalid_mime_type', message: `mime type ${type} is not supported` });
        const r = await rest(req, 'objects' + (upsert ? '?on_conflict=bucket_id,name' : ''), { method: 'POST', body: JSON.stringify({ bucket_id: bucket, name, owner_id: claimsOf(req).sub }), headers: upsert ? { prefer: 'return=representation,resolution=merge-duplicates' } : {} });
        if (!r.ok) return send(400, { statusCode: r.status === 409 ? '409' : '403', message: (await r.json()).message });
        writeFileSync(disk(bucket, name), body);
        return send(200, { Key: bucket + '/' + name });
      }
      if (req.method === 'DELETE') {
        const gone = [];
        for (const n of name ? [name] : json().prefixes || []) {
          const r = await rest(req, row(bucket, n), { method: 'DELETE' });
          if (r.ok && (await r.json()).length) { gone.push({ name: n }); rmSync(disk(bucket, n), { force: true }); }
        }
        return name && !gone.length ? bad() : send(200, name ? { message: 'Successfully deleted' } : gone);
      }
      const data = await mine(bucket, name) && read(bucket, name);
      return data ? send(200, data, 'application/octet-stream') : bad();
    }
    send(404, { message: 'no such path on the stand-in: ' + p });
  } catch (e) { console.error(req.method, p, e); send(500, { message: String(e.message || e) }); }
});
server.listen(PORT, '127.0.0.1');
const base = 'http://127.0.0.1:' + PORT, usersFile = path.join(WORK, 'test-users.json');
writeFileSync(usersFile, JSON.stringify(Object.fromEntries(Object.entries(people).map(([k, { email, password }]) => [k, { email, password }]))), { mode: 0o600 });
for (let i = 0; ; i++) { const r = await fetch(`http://127.0.0.1:${REST_PORT}/`).catch(() => null); if (r?.ok) break; if (i > 150) throw new Error('postgrest did not answer'); await sleep(200); }
const env = { CENTMEMO_SERVER: base, CENTMEMO_KEY: KEY, CENTMEMO_USERS: usersFile };
for (const who of ['owner', 'reviewer', 'leaver']) {
  await new Promise((done, fail) => spawn('node', [path.join(ROOT, 'tools/seed_demo.mjs'), who], { stdio: 'inherit', env: { ...process.env, ...env, ...(who === 'owner' ? { CENTMEMO_FIXED_IDS: '1' } : {}) } }).on('exit', (c) => c ? fail(new Error('seeding ' + who)) : done()));
}
// Last, so a waiting script knows the server is ready when this file exists.
writeFileSync(path.join(WORK, 'env'), Object.entries(env).map(([k, v]) => `export ${k}='${v}'\n`).join(''));
console.log('stand-in ready at ' + base);
