// Decision 072: the pages that can hold a person's session run only our own code and
// Apple's sign-in script, and say so in a Content-Security-Policy the browser enforces.
// `node tests/web_security.test.mjs --write` puts the policy in after an inline script changes.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';

const at = (p) => new URL('../' + p, import.meta.url);
const read = (p) => readFileSync(at(p), 'utf8');
const SERVER = 'https://qucsmmazfalbyduxlavl.supabase.co', APPLE = 'https://appleid.apple.com', APPLE_JS = 'https://appleid.cdn-apple.com';
export const PAGES = { 'index.html': true, 'oauth/consent/index.html': true, 's/index.html': false };  // true: signs in with Apple
const hash = (s, alg = 'sha256') => createHash(alg).update(s).digest('base64');
const inline = (html) => [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => `'sha256-${hash(m[1])}'`);
const outside = (html) => [...html.matchAll(/<script[^>]*src="(https?:[^"]+)"/g)].map((m) => m[1]);
export function policy(html, apple) {
  return ["default-src 'none'", `script-src 'self' ${[...(apple ? [APPLE_JS] : []), ...inline(html)].join(' ')}`, "style-src 'self' 'unsafe-inline'",
    `img-src 'self' data: blob: ${SERVER}`, `connect-src 'self' ${SERVER}${apple ? ' ' + APPLE : ''}`, "font-src 'self'", "manifest-src 'self'",
    `frame-src ${apple ? APPLE : "'none'"}`, `form-action 'self'${apple ? ' ' + APPLE : ''}`, "base-uri 'none'"].join('; ');
}
const TAG = /[ \t]*<meta http-equiv="Content-Security-Policy"[^>]*>\n/;

if (process.argv.includes('--write')) {
  for (const [p, apple] of Object.entries(PAGES)) {
    const html = read(p).replace(TAG, '');
    writeFileSync(at(p), html.replace(/([ \t]*<meta charset=[^>]*>\n)/i, `$1  <meta http-equiv="Content-Security-Policy" content="${policy(html, apple)}">\n`));
  }
} else {
  for (const [p, apple] of Object.entries(PAGES)) {
    test(p + ' carries its exact policy', () => assert.ok(read(p).includes(`content="${policy(read(p), apple)}"`), 'run: node tests/web_security.test.mjs --write'));
    test(p + ' loads no outside script but Apple’s', () => assert.deepEqual(outside(read(p)).filter((u) => !u.startsWith(APPLE_JS + '/')), []));
  }
  test('no page asks another company for anything but Apple’s sign-in', () => {
    for (const p of [...Object.keys(PAGES), 'privacy/index.html', 'connect/index.html', 'support/index.html', 'terms/index.html', 'brand/index.html']) {
      const asked = [...read(p).matchAll(/<(?:link[^>]*rel="(?:stylesheet|preconnect)"|script|img|iframe)[^>]*(?:href|src)="(https?:[^"]+)"/g)].map((m) => m[1]);
      assert.deepEqual(asked.filter((u) => !u.startsWith(APPLE_JS + '/') && !u.startsWith('https://centmemo.com')), [], p);
    }
  });
  test('the sign-in library is the published one, byte for byte', () => {
    // supabase-js 2.117.2 dist/umd/supabase.js, from the npm tarball whose integrity was checked 2026-12-09.
    assert.equal(createHash('sha256').update(readFileSync(at('js/vendor/supabase-2.117.2.js'))).digest('hex'), '59d39487c3589843b410322d8a3d562ce022aba1e5ccb16898ef3fb2a0da2ecd');
  });
  test('negative control: a changed inline script no longer matches its policy', () => {
    assert.ok(!read('s/index.html').includes(policy(read('s/index.html').replace('<script>', '<script>evil();'), false)));
  });
}
