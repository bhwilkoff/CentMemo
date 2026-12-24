// The Apple apps ask the server to delete the account and touch no picture themselves.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const swift = readFileSync(new URL('../apple/Core/Networking/APIClient.swift', import.meta.url), 'utf8');
const from = swift.indexOf('func deleteAccount(');
const body = swift.slice(from, swift.indexOf('\n    }\n', from)).replace(/\/\/[^\n]*/g, '');

// MEASURES (function): a deletion the server refuses (another Apple ID, no signal) leaves the person's photos and their links' pictures where they were
// IF RED (3): stop the release; a person who keeps their account would lose their pictures
// SEEN RED: apple/Core/Networking/APIClient.swift: `struct Body: Encodable { let code: String?; let client = "app" }` -> `if let links = try? await shares() { await dropSharedPictures(links.map(\.code)) }; struct Body: Encodable { let code: String?; let client = "app" }`
// SOURCE RULE: APIClient has one private session on the network and the Keychain, so this reads the function; the server's half is in tests/apple_revoke.test.mjs
test('deleting the account removes no file from the app: the server does, once the account is gone', () => {
  assert.ok(from > 0 && body.includes('functions/v1/delete-account'), 'control: the function was found, and it asks the server');
  const calls = [...body.matchAll(/await\s+(\w+)\s*\(/g)].map((m) => m[1]);
  assert.deepEqual(calls, ['raw'], 'the one call is the server\'s delete-account');
});
