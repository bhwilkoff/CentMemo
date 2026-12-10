// Every color a person can choose (Decisions 059, 074) must (1) read: ink on
// the bold color, and every text pair of the look it sets, in both modes;
// (2) be the look themes.mjs derives from it; and (3) match across
// design-tokens.json, css/styles.css, apple/Core/Ground.swift and Design.swift.
// Run: node tools/test_grounds.mjs
import { readFileSync } from 'node:fs';
import { contrast } from './design_tokens.mjs';
import { lookFor, floors } from './colorsearch/themes.mjs';

const root = new URL('..', import.meta.url);
const read = (p) => readFileSync(new URL(p, root), 'utf8');

export function checkGrounds(tokens, css, swift, design = '') {
  // The bold color marks what needs a memo (docs/DESIGN.md C3-C5): ink text
  // on it at 4.5:1, and visible against the dark page at 3:1.
  const fails = [];
  const b = tokens.color.brand, ink = b.text.light;
  for (const [id, g] of Object.entries(tokens.grounds)) {
    if (id.startsWith('$')) continue;
    const onIt = contrast(ink, g.hex);
    if (onIt < 4.5) fails.push(`${id}: ink on it ${onIt.toFixed(2)} < 4.5`);
    const onDark = contrast(g.hex, b.background.dark);
    if (onDark < 3) fails.push(`${id}: against the dark page ${onDark.toFixed(2)} < 3`);
    const hx = g.hex.replace('#', '').toUpperCase();
    if (!swift.toUpperCase().includes('0X' + hx)) fails.push(`${id}: ${g.hex} missing from Ground.swift`);
    if (g.default) {
      if (!new RegExp(`--color-yours:\\s*${g.hex}`, 'i').test(css)) fails.push(`${id}: default ${g.hex} is not --color-yours in styles.css`);
    } else if (!new RegExp(`data-ground="${id}"\\]\\s*\\{\\s*--color-yours:\\s*${g.hex}`, 'i').test(css)) {
      fails.push(`${id}: ${g.hex} missing from styles.css`);
    }
  }
  // Decision 074: each color sets a whole look that reads and matches everywhere.
  for (const [id, g] of Object.entries(tokens.grounds)) {
    if (id.startsWith('$')) continue;
    if (!g.look) { fails.push(`${id}: no look in design-tokens.json`); continue; }
    if (JSON.stringify(g.look) !== JSON.stringify(lookFor(g.hex))) fails.push(`${id}: look is not what themes.mjs derives (run node tools/colorsearch/themes.mjs --write)`);
    for (const f of floors(g.look)) if (f.ratio < f.min) fails.push(`${id} ${f.mode}: ${f.what} ${f.ratio.toFixed(2)} < ${f.min}`);
    for (const [k, v] of Object.entries(g.look)) {
      if (g.default && (b[k].light !== v.light || b[k].dark !== v.dark)) fails.push(`${id}: default look's ${k} is not the brand token`);
      if (!g.default && !new RegExp(`data-ground="${id}"\\] \\{[^}]*--color-${k.replace(/[A-Z]/g, (c) => '-' + c.toLowerCase())}: ${v.light}`, 'i').test(css)) fails.push(`${id}: ${k} missing from styles.css`);
      for (const m of ['light', 'dark']) if (design && !design.toUpperCase().includes('0X' + v[m].slice(1).toUpperCase())) fails.push(`${id}: ${k} ${m} missing from Design.swift`);
    }
  }
  return fails;
}

const tokens = JSON.parse(read('design-tokens.json'));
const css = read('css/styles.css'), swift = read('apple/Core/Ground.swift'), design = read('apple/Core/Design.swift');
const fails = checkGrounds(tokens, css, swift, design);
for (const f of fails) console.log('  FAIL ' + f);

// Negative control: a planted drift must be caught.
const planted = structuredClone(tokens);
planted.grounds.sky.hex = '#123456';
const caught = checkGrounds(planted, css, swift, design).length > 0;
console.log(caught ? '  ok   control: a drifted ground is caught' : '  FAIL control: drift went unnoticed');
const faint = structuredClone(tokens);
faint.grounds.salmon.look.text.light = faint.grounds.salmon.look.background.light;
const caught2 = checkGrounds(faint, css, swift, design).some((f) => f.includes('text on background'));
console.log(caught2 ? '  ok   control: unreadable text in a look is caught' : '  FAIL control: unreadable look went unnoticed');

const n = Object.keys(tokens.grounds).filter((k) => !k.startsWith('$')).length;
if (fails.length || !caught || !caught2) { console.log(`FAIL: ${fails.length} ground check(s)`); process.exit(1); }
console.log(`PASS: ${n} colors: ink reads on each, each sets a whole look that reads in light and dark, web and Apple match`);
