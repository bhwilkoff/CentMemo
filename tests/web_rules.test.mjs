// Look rules the web stylesheet must hold, in every color a person can choose.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const css = readFileSync(new URL('../css/styles.css', import.meta.url), 'utf8');

const rule = (selector) => css.split('\n}').join('}\n').match(new RegExp('^' + selector.replace(/[.*]/g, '\\$&') + '\\s*\\{([^}]*)\\}', 'm'))?.[1] || '';

// MEASURES (design): they cannot find where to type
// IF RED (2): restore the outline
// SEEN RED: css/styles.css: `border: 1px solid var(--color-text-muted);` -> `border: 1px solid var(--color-border);`
// EXPECTS: docs/DESIGN.md "outline is muted ink"
// SOURCE RULE: the stylesheet is the only place this look is decided
test('a text field has an outline that can be seen (textMuted, held to 4.5:1 by the token test)', () => {
  assert.match(rule('.field-input'), /border: 1px solid var\(--color-text-muted\)/);
});

// MEASURES (design): a skipped purchase becomes too faint to read
// IF RED (2): remove the opacity
// SEEN RED: css/styles.css: `.skipped summary {` -> `.skipped .row { opacity: .65; }\n.skipped summary {`
// EXPECTS: docs/DESIGN.md "still a link is never faded"
// SOURCE RULE: the stylesheet is the only place this look is decided
test('rows that stay links are not faded', () => {
  assert.doesNotMatch(css, /\.skipped \.row\s*\{[^}]*opacity/);
});

// MEASURES (design): they miss a theme or a format button with a thumb
// IF RED (2): restore the 44px minimum
// SEEN RED: css/styles.css: `min-width: 44px; min-height: 44px;` -> `min-width: 2.5rem; min-height: 2.5rem;`
// EXPECTS: docs/DESIGN.md "at least 44px tall"
// SOURCE RULE: the stylesheet is the only place this look is decided
test('chips and format buttons are 44px to the touch', () => {
  assert.match(rule('.chip'), /min-height: 44px/);
  assert.match(rule('.fmt'), /min-height: 44px/);
});
