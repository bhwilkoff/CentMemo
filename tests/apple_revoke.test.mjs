// Deleting an account ends the Sign in with Apple link (supabase/functions/delete-account).
// Apple and Supabase are stand-ins here; the key is made fresh for the run.
import test from 'node:test';
import assert from 'node:assert/strict';
import { handleDelete, clientSecret, jwtClaims, CLIENTS } from '../supabase/functions/delete-account/apple.js';

const keys = await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
const pkcs8 = Buffer.from(await crypto.subtle.exportKey('pkcs8', keys.privateKey)).toString('base64');
const pem = '-----BEGIN PRIVATE KEY-----\n' + pkcs8.match(/.{1,64}/g).join('\n') + '\n-----END PRIVATE KEY-----';
const b64u = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const fakeJwt = (claims) => b64u({ alg: 'none' }) + '.' + b64u(claims) + '.sig';
const SUB = '001234.abcd.0123';
const ENV = { SUPABASE_URL: 'https://db.test', SUPABASE_ANON_KEY: 'anon', SUPABASE_SERVICE_ROLE_KEY: 'service', APPLE_TEAM_ID: 'TEAM123456', APPLE_SIWA_KEY_ID: 'KEY1234567', APPLE_SIWA_PRIVATE_KEY: pem };

function world({ email = 'person@privaterelay.appleid.com', identities = [{ provider: 'apple', identity_data: { sub: SUB } }],
  token = { status: 200, body: { id_token: fakeJwt({ sub: SUB }), refresh_token: 'apple-refresh', access_token: 'apple-access' } },
  revoke = 200, rpc = 204, files = 0, storageErrors = 0 } = {}) {
  const calls = [];
  const held = Array.from({ length: files }, (_, i) => `user-1/f${i}.jpg`);
  const f = async (url, init = {}) => {
    calls.push({ url, init });
    if (url.endsWith('/auth/v1/user')) return Response.json({ id: 'user-1', email, identities });
    if (url.endsWith('/auth/token')) return Response.json(token.body, { status: token.status });
    if (url.endsWith('/auth/revoke')) return new Response('', { status: revoke });
    if (url.includes('/rest/v1/shares')) return Response.json([{ code: 'link1' }]);
    if (url.includes('/storage/') && storageErrors-- > 0) return new Response('', { status: 503 });
    if (url.endsWith('/object/list/attachments')) return Response.json(held.slice(0, 1000).map((p) => ({ name: p.split('/')[1] })));
    if (url.endsWith('/object/list/shared')) return Response.json([]);
    if (url.endsWith('/object/attachments')) { const gone = new Set(JSON.parse(init.body).prefixes); held.splice(0, held.length, ...held.filter((p) => !gone.has(p))); return Response.json([]); }
    if (url.endsWith('/rpc/delete_my_account')) return rpc === 204 ? new Response(null, { status: 204 }) : Response.json({ message: 'refused by the database' }, { status: rpc });
    throw new Error('unexpected ' + url);
  };
  return { f, calls, held, form: (path) => new URLSearchParams(calls.find((c) => c.url.endsWith(path)).init.body) };
}
const req = (body, jwt = fakeJwt({ sub: 'user-1' })) => new Request('https://fn.test/delete-account', {
  method: 'POST', headers: { authorization: 'Bearer ' + jwt, 'content-type': 'application/json' }, body: JSON.stringify(body),
});
const run = async (w, body, env = ENV, jwt) => { const r = await handleDelete(req(body, jwt), { env, fetch: w.f }); return { status: r.status, body: await r.json() }; };
const deleted = (w) => w.calls.some((c) => c.url.endsWith('/rpc/delete_my_account'));

test('the client secret is an ES256 JWT Apple can check, for the identifier that asked', async () => {
  const s = await clientSecret({ teamId: 'TEAM123456', keyId: 'KEY1234567', privateKey: pem }, CLIENTS.app.clientId, 1_700_000_000_000);
  const [h, p, sig] = s.split('.');
  assert.deepEqual(JSON.parse(Buffer.from(h, 'base64url')), { alg: 'ES256', kid: 'KEY1234567' });
  assert.deepEqual(jwtClaims(s), { iss: 'TEAM123456', iat: 1_700_000_000, exp: 1_700_000_300, aud: 'https://appleid.apple.com', sub: 'com.learningischange.centmemo' });
  const ok = await crypto.subtle.verify({ name: 'ECDSA', hash: 'SHA-256' }, keys.publicKey, Buffer.from(sig, 'base64url'), new TextEncoder().encode(h + '.' + p));
  assert.ok(ok, 'signature verifies with the public key');
});

test('a key pasted with literal \\n line breaks still signs', async () => {
  const s = await clientSecret({ teamId: 'T', keyId: 'K', privateKey: pem.replace(/\n/g, '\\n') }, 'x');
  assert.equal(s.split('.').length, 3);
});

test('app: trades the code, revokes the refresh token, then deletes', async () => {
  const w = world();
  const r = await run(w, { code: 'c-app', client: 'app' });
  assert.deepEqual(r, { status: 200, body: { deleted: true, revoked: true } });
  const order = w.calls.map((c) => new URL(c.url).pathname);
  assert.deepEqual(order, ['/auth/v1/user', '/auth/token', '/auth/revoke', '/rest/v1/shares', '/rest/v1/rpc/delete_my_account',
    '/storage/v1/object/list/attachments', '/storage/v1/object/list/shared']);
  const t = w.form('/auth/token');
  assert.equal(t.get('client_id'), 'com.learningischange.centmemo');
  assert.equal(t.get('code'), 'c-app');
  assert.equal(t.get('grant_type'), 'authorization_code');
  assert.equal(t.get('redirect_uri'), null);
  const v = w.form('/auth/revoke');
  assert.equal(v.get('token'), 'apple-refresh');
  assert.equal(v.get('token_type_hint'), 'refresh_token');
  assert.equal(jwtClaims(v.get('client_secret')).sub, 'com.learningischange.centmemo');
});

test('web: the Services ID and the same redirect the popup used', async () => {
  const w = world();
  const r = await run(w, { code: 'c-web', client: 'web' });
  assert.equal(r.body.revoked, true);
  const t = w.form('/auth/token');
  assert.equal(t.get('client_id'), 'com.learningischange.centmemo.web');
  assert.equal(t.get('redirect_uri'), 'https://centmemo.com/');
});

test('no refresh token: revokes the access token', async () => {
  const w = world({ token: { status: 200, body: { id_token: fakeJwt({ sub: SUB }), access_token: 'apple-access' } } });
  assert.equal((await run(w, { code: 'c', client: 'app' })).body.revoked, true);
  assert.equal(w.form('/auth/revoke').get('token_type_hint'), 'access_token');
});

test('a code from a different Apple ID: nothing is revoked or deleted', async () => {
  const w = world({ token: { status: 200, body: { id_token: fakeJwt({ sub: 'someone-else' }), refresh_token: 'r' } } });
  const r = await run(w, { code: 'c', client: 'app' });
  assert.equal(r.status, 409);
  assert.ok(!w.calls.some((c) => c.url.endsWith('/auth/revoke')));
  assert.ok(!deleted(w));
});

for (const [name, opts, body, env, reason] of [
  ['no code (popup blocked, old app)', {}, { client: 'app' }, ENV, 'no_code'],
  ['Apple refuses the code', { token: { status: 400, body: { error: 'invalid_grant' } } }, { code: 'c', client: 'app' }, ENV, 'token_invalid_grant'],
  ['the key is not set on the server', {}, { code: 'c', client: 'app' }, { SUPABASE_URL: ENV.SUPABASE_URL, SUPABASE_ANON_KEY: 'anon', SUPABASE_SERVICE_ROLE_KEY: 'service' }, 'not_configured'],
  ['Apple refuses the revocation', { revoke: 400 }, { code: 'c', client: 'app' }, ENV, 'revoke_400'],
  ['an unknown client', {}, { code: 'c', client: 'tv' }, ENV, 'unknown_client'],
]) {
  test(`still deleted, and says so, when ${name}`, async () => {
    const w = world(opts);
    const r = await run(w, body, env);
    assert.deepEqual(r, { status: 200, body: { deleted: true, revoked: false, reason } });
    assert.ok(deleted(w));
  });
}

test('the synthetic accounts never reach Apple', async () => {
  const w = world({ email: 'test-owner@centmemo.com', identities: [{ provider: 'email' }] });
  const r = await run(w, {});
  assert.deepEqual(r.body, { deleted: true, revoked: false, reason: 'not_apple' });
  assert.ok(!w.calls.some((c) => c.url.startsWith('https://appleid.apple.com')));
});

test("a connector's session is refused before anything is called", async () => {
  const w = world();
  const r = await run(w, { code: 'c', client: 'app' }, ENV, fakeJwt({ sub: 'user-1', client_id: 'claude' }));
  assert.equal(r.status, 403);
  assert.equal(w.calls.length, 0);
});

test('signed out: 401, nothing called', async () => {
  const r = await handleDelete(new Request('https://fn.test/', { method: 'POST' }), { env: ENV, fetch: async () => { throw new Error('called'); } });
  assert.equal(r.status, 401);
});

test("the database's refusal comes back in its own words", async () => {
  const w = world({ rpc: 400 });
  const r = await run(w, { code: 'c', client: 'app' });
  assert.equal(r.status, 403);
  assert.equal(r.body.message, 'refused by the database');
});

test('the web may call it (CORS preflight)', async () => {
  const r = await handleDelete(new Request('https://fn.test/', { method: 'OPTIONS' }), { env: ENV });
  assert.equal(r.status, 204);
  assert.equal(r.headers.get('access-control-allow-origin'), 'https://centmemo.com');
});

// MEASURES (function): deleting their account leaves no private photo or drawing behind
// IF RED (1): do not deploy delete-account
// SEEN RED: supabase/functions/delete-account/apple.js: `pass < 100; pass++` -> `pass < 1; pass++`
test('every file goes, past the first thousand, and only after the account is gone', async () => {
  const w = world({ files: 3500 });
  await run(w, { code: 'c', client: 'app' });
  assert.equal(w.held.length, 0);
  const path = w.calls.map((c) => new URL(c.url).pathname);
  assert.ok(path.indexOf('/storage/v1/object/attachments') > path.indexOf('/rest/v1/rpc/delete_my_account'));
});

// MEASURES (function): a passing storage error does not leave their private photos behind for good
// IF RED (1): do not deploy delete-account
// SEEN RED: supabase/functions/delete-account/apple.js: `i < 3 && !done` -> `i < 1 && !done`
test('a storage error after the account is gone is tried again', async () => {
  const w = world({ files: 3, storageErrors: 2 });
  await run(w, { code: 'c', client: 'app' });
  assert.equal(w.held.length, 0);
});

// MEASURES (function): a refused deletion does not cost them their photos and drawings
// IF RED (1): do not deploy delete-account
// SEEN RED: supabase/functions/delete-account/apple.js: `const codes = (await sr.json()).map((s) => s.code);` -> `const codes = (await sr.json()).map((s) => s.code); await emptyFolder(f, env.SUPABASE_URL, env.SUPABASE_SERVICE_ROLE_KEY, 'attachments', user.id);`
test('no file is touched when the deletion is refused', async () => {
  const otherID = { status: 200, body: { id_token: fakeJwt({ sub: 'x' }), refresh_token: 'r' } };
  for (const opts of [{ files: 3, token: otherID }, { files: 3, rpc: 400 }]) {
    const w = world(opts);
    await run(w, { code: 'c', client: 'app' });
    assert.equal(w.held.length, 3);
    assert.ok(!w.calls.some((c) => c.url.includes('/storage/')));
  }
});
