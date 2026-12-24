// delete-account: deleting a CentMemo account also ends the person's Sign in
// with Apple link (App Review 5.1.1(v); Apple's TN3194). The app has just asked
// Apple for a fresh authorization code; this trades it for Apple's tokens,
// revokes them, and then deletes the account. No Apple token is ever stored.
//
// Apple never keeps a person's data from being deleted: if the link can't be
// ended (no code, Apple refuses, the key isn't set), the account is still
// deleted and the answer says revoked: false, so the app can say so. The one
// refusal is a code from a different Apple ID than the account's.
//
// Plain JS with every outside call passed in, so tests/apple_revoke.test.mjs
// runs it under node. index.ts is the Deno entry.

export const APPLE = 'https://appleid.apple.com';
// The code's client must match the identifier that asked Apple for it.
export const CLIENTS = {
  app: { clientId: 'com.learningischange.centmemo' },
  web: { clientId: 'com.learningischange.centmemo.web', redirectUri: 'https://centmemo.com/' },
};
const SYNTHETIC = /^(review|test-[a-z0-9-]+)@centmemo\.com$/;
export const isSynthetic = (email) => SYNTHETIC.test(String(email || '').toLowerCase());

const CORS = {
  'access-control-allow-origin': 'https://centmemo.com',
  'access-control-allow-headers': 'authorization, x-client-info, apikey, content-type',
  'access-control-allow-methods': 'POST, OPTIONS',
  vary: 'origin',
};
const reply = (status, body) => new Response(JSON.stringify(body), {
  status, headers: { ...CORS, 'content-type': 'application/json', 'cache-control': 'no-store' },
});

const b64url = (bytes) => btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const b64urlJSON = (o) => b64url(new TextEncoder().encode(JSON.stringify(o)));
export function jwtClaims(token) {
  const p = String(token).split('.')[1] || '';
  try { return JSON.parse(atob(p.replace(/-/g, '+').replace(/_/g, '/').padEnd(Math.ceil(p.length / 4) * 4, '='))); }
  catch { return {}; }
}

/** The three secrets, or null when any is missing. */
export function appleConfig(env) {
  const teamId = env.APPLE_TEAM_ID, keyId = env.APPLE_SIWA_KEY_ID, privateKey = env.APPLE_SIWA_PRIVATE_KEY;
  return teamId && keyId && privateKey ? { teamId, keyId, privateKey } : null;
}

/** Apple's client secret: an ES256 JWT signed with the Sign in with Apple key, good for five minutes. */
export async function clientSecret({ teamId, keyId, privateKey }, clientId, now = Date.now()) {
  const body = privateKey.replace(/\\n/g, '\n').replace(/-----[A-Z ]+-----/g, '').replace(/\s/g, '');
  const der = Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
  const iat = Math.floor(now / 1000);
  const input = b64urlJSON({ alg: 'ES256', kid: keyId }) + '.' +
    b64urlJSON({ iss: teamId, iat, exp: iat + 300, aud: APPLE, sub: clientId });
  const sig = new Uint8Array(await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, new TextEncoder().encode(input)));
  return input + '.' + b64url(sig);
}

export class OtherAppleID extends Error {}

/** Trades the code for Apple's tokens and revokes them. { revoked, reason? }; throws OtherAppleID. */
export async function endAppleLink({ code, client, appleSub, config, fetch: f, now }) {
  if (!code) return { revoked: false, reason: 'no_code' };
  const c = CLIENTS[client];
  if (!c) return { revoked: false, reason: 'unknown_client' };
  if (!config) return { revoked: false, reason: 'not_configured' };
  let secret;
  try { secret = await clientSecret(config, c.clientId, now); } catch { return { revoked: false, reason: 'bad_key' }; }
  const post = (path, fields) => f(APPLE + path, {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ client_id: c.clientId, client_secret: secret, ...fields }).toString(),
  });
  let r, t;
  try {
    r = await post('/auth/token', { code, grant_type: 'authorization_code', ...(c.redirectUri ? { redirect_uri: c.redirectUri } : {}) });
    t = await r.json().catch(() => ({}));
  } catch { return { revoked: false, reason: 'apple_unreachable' }; }
  if (!r.ok) return { revoked: false, reason: 'token_' + (t.error || r.status) };
  if (!t.id_token || jwtClaims(t.id_token).sub !== appleSub) throw new OtherAppleID('other_apple_id');
  const token = t.refresh_token || t.access_token;
  if (!token) return { revoked: false, reason: 'no_token' };
  try {
    r = await post('/auth/revoke', { token, token_type_hint: t.refresh_token ? 'refresh_token' : 'access_token' });
  } catch { return { revoked: false, reason: 'apple_unreachable' }; }
  return r.ok ? { revoked: true } : { revoked: false, reason: 'revoke_' + r.status };
}

// Storage files are not removed by the database's cascade. They go here, with the service
// role, and only after the account is gone: a refused deletion keeps every file.
async function emptyFolder(f, base, key, bucket, folder) {
  const headers = { authorization: 'Bearer ' + key, apikey: key, 'content-type': 'application/json' };
  // 1,000 names a page; each pass removes what it listed, so the next starts over.
  for (let pass = 0; pass < 100; pass++) {
    const l = await f(base + '/storage/v1/object/list/' + bucket, { method: 'POST', headers, body: JSON.stringify({ prefix: folder, limit: 1000 }) });
    if (!l.ok) return false;
    const names = (await l.json()).map((o) => folder + '/' + o.name);
    if (!names.length) return true;
    const d = await f(base + '/storage/v1/object/' + bucket, { method: 'DELETE', headers, body: JSON.stringify({ prefixes: names }) });
    if (!d.ok) return false;
  }
  return false;
}

/** POST { code?, client: 'app' | 'web' } with the person's own session. */
export async function handleDelete(req, { env, fetch: f = fetch, now } = {}) {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
  if (req.method !== 'POST') return reply(405, { message: 'Use POST.' });
  const auth = req.headers.get('authorization') || '';
  const jwt = auth.replace(/^Bearer /, '');
  if (!jwt || jwt === auth) return reply(401, { message: 'Sign in to delete your account.' });
  // A connector's session (it carries a client_id) never deletes, and never reaches Apple.
  if (jwtClaims(jwt).client_id) return reply(403, { message: 'Deleting an account is done by the person, in CentMemo.' });
  const apikey = env.SUPABASE_ANON_KEY;
  // Without it the files would be left behind with no owner to delete them.
  if (!env.SUPABASE_SERVICE_ROLE_KEY) return reply(500, { message: 'CentMemo couldn’t delete your account. Try again.' });
  const ur = await f(env.SUPABASE_URL + '/auth/v1/user', { headers: { authorization: auth, apikey } });
  if (!ur.ok) return reply(401, { message: 'Sign in to delete your account.' });
  const user = await ur.json();
  let body = {};
  try { body = await req.json(); } catch { /* no code: still deleted */ }
  let apple = { revoked: false, reason: 'not_apple' };
  const ident = (user.identities || []).find((i) => i.provider === 'apple');
  if (ident && !isSynthetic(user.email)) {
    try {
      apple = await endAppleLink({
        code: body.code, client: body.client, appleSub: (ident.identity_data && ident.identity_data.sub) || ident.id,
        config: appleConfig(env), fetch: f, now,
      });
    } catch (e) {
      if (e instanceof OtherAppleID) return reply(409, { message: 'That Apple ID isn’t the one this account uses. Choose the Apple ID you sign in with.' });
      throw e;
    }
    if (!apple.revoked) console.log('delete-account: Apple link not ended:', apple.reason);
  }
  // The links' codes name their public pictures, and go with the account: read them first.
  const sr = await f(env.SUPABASE_URL + '/rest/v1/shares?select=code', { headers: { authorization: auth, apikey } });
  if (!sr.ok) return reply(500, { message: 'CentMemo couldn’t delete your account. Try again.' });
  const codes = (await sr.json()).map((s) => s.code);
  const d = await f(env.SUPABASE_URL + '/rest/v1/rpc/delete_my_account', {
    method: 'POST', headers: { authorization: auth, apikey, 'content-type': 'application/json' }, body: '{}',
  });
  if (!d.ok) {
    const e = await d.json().catch(() => ({}));
    return reply(d.status === 401 ? 401 : 403, { message: e.message || 'CentMemo couldn’t delete this account. Try again.' });
  }
  const folders = [['attachments', user.id], ...codes.map((c) => ['shared', c])];
  for (const [bucket, folder] of folders) {
    // The account is gone, so nobody can ask again: a passing storage error gets two more tries.
    let done = false;
    for (let i = 0; i < 3 && !done; i++) {
      done = await emptyFolder(f, env.SUPABASE_URL, env.SUPABASE_SERVICE_ROLE_KEY, bucket, folder).catch(() => false);
    }
    if (!done) console.error('delete-account: files left behind in', bucket, folder);
  }
  return reply(200, apple.revoked ? { deleted: true, revoked: true } : { deleted: true, revoked: false, reason: apple.reason });
}
