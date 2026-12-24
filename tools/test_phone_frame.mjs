// tools/phone-frame.html is served with the site, so what it puts in its frame is
// checked: a page of this site, or of this computer (the web-states suite frames
// another port). Runs the page's own script with a stand-in document.
// Run: node tools/test_phone_frame.mjs   (exit 0 = pass)
import { readFileSync } from 'node:fs';

const html = readFileSync(new URL('./phone-frame.html', import.meta.url), 'utf8');
const script = (html.match(/<script>([\s\S]*?)<\/script>/) || [])[1];
let failures = 0;
const ok = (c, m) => { console.log((c ? '  ok   ' : '  FAIL ') + m); if (!c) failures++; };
ok(!!script, 'the page has its one script');

/** What the frame is given when the page is opened at `page`. */
function framed(page) {
  const frame = { src: '' }, at = new URL(page);
  const location = { href: at.href, search: at.search, origin: at.origin, protocol: at.protocol, host: at.host, hostname: at.hostname };
  new Function('location', 'document', 'URL', 'URLSearchParams', script)(location, { getElementById: () => frame }, URL, URLSearchParams);
  return new URL(frame.src, at).href;
}
const SITE = 'https://centmemo.com/tools/phone-frame.html', q = (src) => SITE + '?src=' + encodeURIComponent(src);

ok(framed(SITE) === 'https://centmemo.com/', 'with no address it frames the home page');
ok(framed(q('/privacy/')) === 'https://centmemo.com/privacy/', 'a path of this site is framed');
for (const src of ['javascript:alert(document.domain)', ' JavaScript:alert(1)', 'java\tscript:alert(1)', 'data:text/html,<p>x</p>', 'blob:https://centmemo.com/1']) {
  ok(framed(q(src)) === 'https://centmemo.com/', 'not an address of a page, so the home page instead: ' + JSON.stringify(src));
}
for (const src of ['https://example.com/', '//example.com/sign-in', 'https://centmemo.com.example.com/', 'http://127.0.0.1:8794/']) {
  ok(framed(q(src)) === 'https://centmemo.com/', 'another site is never framed under this one: ' + src);
}
const local = 'http://127.0.0.1:8795/tools/phone-frame.html?src=' + encodeURIComponent('http://127.0.0.1:8794/');
ok(framed(local) === 'http://127.0.0.1:8794/', 'on this computer, another port is framed (tools/test_web_states.mjs)');
ok(framed('http://127.0.0.1:8795/tools/phone-frame.html?src=' + encodeURIComponent('https://example.com/')) === 'http://127.0.0.1:8795/', 'and still no other site');

console.log(failures ? `FAIL: ${failures} frame check(s)` : 'PASS: the frame page frames only this site');
process.exit(failures ? 1 : 0);
