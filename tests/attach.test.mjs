import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
const A = createRequire(import.meta.url)('../js/attach.js');

// MEASURES (feature): a picture added on the web is kept without where it was taken
// IF RED (3): stop the merge; a person's location would be stored with their memo
// SEEN RED: js/attach.js: `type: 'image/jpeg', encode: true` -> `type: 'image/jpeg', encode: false`
test('a picture is kept as a new JPEG, never the original with its location', () => {
  for (const kind of ['photo', 'file']) {
    assert.deepEqual(A.plan({ name: 'a.heic', type: 'image/heic', size: 9e6 }, kind), { ext: 'jpg', type: 'image/jpeg', encode: true });
  }
});

// MEASURES (function): a PDF over 5 MB is refused in words before the server refuses it
// IF RED (2): fix before merging; the person would see only "Try again"
// SEEN RED: js/attach.js: `if (file.size > MAX_BYTES)` -> `if (false)`
test('a PDF is a file, not a photo, and must fit the 5 MB bucket', () => {
  const pdf = { name: 'receipt.pdf', type: 'application/pdf', size: A.MAX_BYTES };
  assert.deepEqual(A.plan(pdf, 'file'), { ext: 'pdf', type: 'application/pdf', encode: false });
  assert.match(A.plan({ ...pdf, size: A.MAX_BYTES + 1 }, 'file').error, /5 MB/);
  assert.equal(A.plan(pdf, 'photo').error, 'Choose a picture.');
  assert.equal(A.plan({ name: 'x.PDF', type: '', size: 10 }, 'file').ext, 'pdf');
});

// MEASURES (function): a file the memo can't show (not a PDF, not a picture) is never kept
// IF RED (2): fix before merging; the person would find a file that opens as nothing
// SEEN RED: js/attach.js: `if (!/^image\//.test(file.type)) return` -> `if (false) return`
test('anything else is not kept', () => {
  const p = A.plan({ name: 'n.txt', type: 'text/plain', size: 1 }, 'file');
  assert.ok(p.error && !p.ext);
});

// MEASURES (function): a camera picture is brought to the size the iPhone keeps, and a small one is not enlarged
// IF RED (2): fix before merging; large photos would be refused or small ones blurred
// SEEN RED: js/attach.js: `Math.min(1, MAX_SIDE` -> `Math.max(1, MAX_SIDE`
test('a long side is brought to 1600 px and a small picture is left alone', () => {
  assert.deepEqual(A.fit(4032, 3024), { width: 1600, height: 1200 });
  assert.deepEqual(A.fit(3024, 4032), { width: 1200, height: 1600 });
  assert.deepEqual(A.fit(640, 480), { width: 640, height: 480 });
});
