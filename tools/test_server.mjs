// Which CentMemo server the server suites talk to, and as whom.
// By default the deployed project, with the synthetic accounts in ~/.centmemo/test-users.json.
// tools/local_stack/test.sh sets CENTMEMO_SERVER, CENTMEMO_KEY and CENTMEMO_USERS to the
// stand-in on this computer, so the same checks run with no password from the owner's Mac.
import { readFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { homedir } from 'node:os';
import path from 'node:path';

// The web app names the deployed project and its publishable key; nothing else here repeats them.
const site = readFileSync(new URL('../js/api.js', import.meta.url), 'utf8');
const DEPLOYED = site.match(/https:\/\/[a-z0-9]+\.supabase\.co/)[0], DEPLOYED_KEY = site.match(/sb_publishable_[^']+/)[0];
export const PROJECT = process.env.CENTMEMO_SERVER || DEPLOYED;
export const KEY = process.env.CENTMEMO_KEY || DEPLOYED_KEY;
export const LOCAL = PROJECT !== DEPLOYED;
export const users = JSON.parse(readFileSync(process.env.CENTMEMO_USERS || homedir() + '/.centmemo/test-users.json', 'utf8'));
// Where supabase-js keeps a session: named by the server's first host label.
export const STORAGE_KEY = `sb-${new URL(PROJECT).hostname.split('.')[0]}-auth-token`;

const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.woff2': 'font/woff2', '.csv': 'text/csv', '.webmanifest': 'application/manifest+json' };

// The site's own files. For the stand-in, its address takes the deployed one's place
// (in js/api.js and in each page's Content-Security-Policy); nothing else is changed.
export function serveSite(root, port) {
  const server = createServer((req, res) => {
    let file = path.join(root, path.normalize(decodeURIComponent(new URL(req.url, 'http://x').pathname)));
    if (file.endsWith('/')) file += 'index.html';
    if (!file.startsWith(root)) { res.writeHead(403); return res.end(); }
    let body;
    try { body = readFileSync(file); } catch (_) { res.writeHead(404); return res.end('not found'); }
    const ext = path.extname(file);
    if (LOCAL && (ext === '.html' || ext === '.js')) {
      body = body.toString().replaceAll(DEPLOYED, PROJECT).replaceAll(DEPLOYED_KEY, KEY);
    }
    res.writeHead(200, { 'content-type': TYPES[ext] || 'application/octet-stream', 'cache-control': 'no-store' });
    res.end(body);
  });
  server.listen(port, '127.0.0.1');
  return { kill: () => server.close() };
}
