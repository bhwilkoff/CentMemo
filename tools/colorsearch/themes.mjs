// Derives a whole look for each color a person can choose (Ben, 2026-12-10:
// "when you pick a color, you want the pencil lines to change, the text color
// to change, and for the app to genuinely look different"). Each brand token
// is the chosen color's hue at a fixed OKLCH lightness and chroma, so every
// look has the same contrast and the same weight, and only the hue moves.
//   node tools/colorsearch/themes.mjs          print the looks as JSON
import { contrast } from '../design_tokens.mjs';

const srgbToLinear = (v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
const linearToSrgb = (v) => (v <= 0.0031308 ? 12.92 * v : 1.055 * v ** (1 / 2.4) - 0.055);

export function hexToOklch(hex) {
  const [r, g, b] = [1, 3, 5].map((i) => srgbToLinear(parseInt(hex.slice(i, i + 2), 16) / 255));
  const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  const L = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s;
  const A = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s;
  const B = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s;
  return [L, Math.hypot(A, B), (Math.atan2(B, A) * 180 / Math.PI + 360) % 360];
}

function oklchToLinear(L, C, H) {
  const a = C * Math.cos(H * Math.PI / 180), b = C * Math.sin(H * Math.PI / 180);
  const l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3;
  const m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3;
  const s = (L - 0.0894841775 * a - 1.291485548 * b) ** 3;
  return [
    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s,
  ];
}

// Largest chroma up to C that stays inside sRGB at this lightness and hue.
export function oklchToHex(L, C, H) {
  let c = C, rgb = oklchToLinear(L, c, H);
  while (rgb.some((v) => v < -1e-4 || v > 1 + 1e-4) && c > 0) { c -= 0.002; rgb = oklchToLinear(L, Math.max(c, 0), H); }
  return '#' + rgb.map((v) => Math.round(Math.min(1, Math.max(0, linearToSrgb(Math.min(1, Math.max(0, v))))) * 255)
    .toString(16).padStart(2, '0')).join('').toUpperCase();
}

// [lightness, chroma] per token and mode. Tuned once, by eye and by the
// contrast floors below; the hue comes from the person's color.
export const RECIPE = {
  primary:    { light: [0.38, 0.11],  dark: [0.85, 0.085] },
  onPrimary:  { light: [0.985, 0.01], dark: [0.24, 0.06] },
  background: { light: [0.955, 0.04], dark: [0.2, 0.028] },
  surface:    { light: [0.99, 0.012], dark: [0.245, 0.032] },
  surfaceAlt: { light: [0.915, 0.05], dark: [0.29, 0.04] },
  text:       { light: [0.25, 0.04],  dark: [0.945, 0.018] },
  textMuted:  { light: [0.45, 0.045], dark: [0.78, 0.035] },
  border:     { light: [0.84, 0.05],  dark: [0.36, 0.045] },
};

export function lookFor(hex) {
  const [, , H] = hexToOklch(hex);
  const look = {};
  for (const [name, r] of Object.entries(RECIPE)) look[name] = { light: oklchToHex(...r.light, H), dark: oklchToHex(...r.dark, H) };
  return look;
}

// The floors every look must clear, in both modes.
export function floors(look) {
  const out = [];
  for (const mode of ['light', 'dark']) {
    const v = (k) => look[k][mode];
    const need = [
      ['text on background', v('text'), v('background'), 7],
      ['text on surface', v('text'), v('surface'), 7],
      ['text on surfaceAlt', v('text'), v('surfaceAlt'), 4.5],
      ['muted on background', v('textMuted'), v('background'), 4.5],
      ['muted on surface', v('textMuted'), v('surface'), 4.5],
      ['pencil on background', v('primary'), v('background'), 4.5],
      ['pencil on surface', v('primary'), v('surface'), 4.5],
      ['on-pencil on pencil', v('onPrimary'), v('primary'), 4.5],
    ];
    for (const [what, a, b, min] of need) out.push({ mode, what, ratio: contrast(a, b), min });
  }
  return out;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const { readFileSync } = await import('node:fs');
  const tokens = JSON.parse(readFileSync(new URL('../../design-tokens.json', import.meta.url), 'utf8'));
  const res = {};
  for (const [id, g] of Object.entries(tokens.grounds)) {
    if (id.startsWith('$')) continue;
    const look = lookFor(g.hex);
    res[id] = look;
    const low = floors(look).filter((f) => f.ratio < f.min);
    const min = Math.min(...floors(look).map((f) => f.ratio / f.min));
    console.error(`${id.padEnd(10)} ${g.hex} pencil ${look.primary.light}/${look.primary.dark} page ${look.background.light}/${look.background.dark} ink ${look.text.light}  ${low.length ? 'FAIL ' + low.map((f) => `${f.mode} ${f.what} ${f.ratio.toFixed(2)}`).join('; ') : 'ok (headroom x' + min.toFixed(2) + ')'}`);
  }
  console.log(JSON.stringify(res, null, 2));
}

// --write: store each color's look in design-tokens.json (grounds.<id>.look),
// and make the default color's look the brand tokens every platform starts from.
if (import.meta.url === `file://${process.argv[1]}` && process.argv.includes('--write')) {
  const { readFileSync, writeFileSync } = await import('node:fs');
  const path = new URL('../../design-tokens.json', import.meta.url);
  const tokens = JSON.parse(readFileSync(path, 'utf8'));
  for (const [id, g] of Object.entries(tokens.grounds)) {
    if (id.startsWith('$')) continue;
    g.look = lookFor(g.hex);
    if (g.default) for (const [k, v] of Object.entries(g.look)) Object.assign(tokens.color.brand[k], v);
  }
  writeFileSync(path, JSON.stringify(tokens, null, 2) + '\n');
  console.error('wrote design-tokens.json');
}
