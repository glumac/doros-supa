// Pure: the Doros app icon (Dock, Finder, ⌘Tab) as an SVG on Apple's 1024 px icon grid.
// generate.ts renders it into an .iconset with resvg and packs electron/assets/icon.icns
// with iconutil (`npm run icon:generate`). Same tomato colors as the menu bar.
import { TOMATO_COLORS } from "../tomatoIcon";

export const APP_ICON_SIZE = 1024;

/** The images `iconutil -c icns` expects in a .iconset folder. */
export const ICONSET: ReadonlyArray<{ name: string; pixels: number }> = [16, 32, 128, 256, 512].flatMap(
  (pt) => [
    { name: `icon_${pt}x${pt}.png`, pixels: pt },
    { name: `icon_${pt}x${pt}@2x.png`, pixels: pt * 2 },
  ],
);

// macOS (Big Sur and later) grid: an 824 px rounded tile centred on the 1024 canvas,
// leaving room for its shadow.
const TILE = { x: 100, y: 100, size: 824, radius: 185 };

/** Calyx: five pointed sepals around the stem, as one path. */
function calyx(cx: number, cy: number): string {
  const tips = [
    [-150, 10],
    [-95, -70],
    [0, -40],
    [95, -70],
    [150, 10],
  ];
  const inner = [
    [-55, 5],
    [-35, -30],
    [35, -30],
    [55, 5],
  ];
  const pts: string[] = [];
  tips.forEach(([tx, ty], i) => {
    pts.push(`${cx + tx!},${cy + ty!}`);
    const n = inner[i];
    if (n) pts.push(`${cx + n[0]!},${cy + n[1]!}`);
  });
  pts.push(`${cx + 45},${cy + 45}`, `${cx},${cy + 30}`, `${cx - 45},${cy + 45}`);
  return `M${pts.join(" L")} Z`;
}

export function buildAppIconSvg(): string {
  const { body, leaf } = TOMATO_COLORS;
  const s = APP_ICON_SIZE;
  const cx = 512;
  const cy = 590;
  return [
    `<svg xmlns="http://www.w3.org/2000/svg" width="${s}" height="${s}" viewBox="0 0 ${s} ${s}">`,
    `  <defs>`,
    `    <linearGradient id="tile" x1="0" y1="0" x2="0" y2="1">`,
    `      <stop offset="0" stop-color="#FFF8EE"/>`,
    `      <stop offset="1" stop-color="#F5DFC6"/>`,
    `    </linearGradient>`,
    `    <radialGradient id="body" cx="0.38" cy="0.34" r="0.75">`,
    `      <stop offset="0" stop-color="#FF7A6B"/>`,
    `      <stop offset="0.45" stop-color="${body}"/>`,
    `      <stop offset="1" stop-color="#A91B17"/>`,
    `    </radialGradient>`,
    `    <linearGradient id="leaf" x1="0" y1="0" x2="0" y2="1">`,
    `      <stop offset="0" stop-color="#66BB6A"/>`,
    `      <stop offset="1" stop-color="#2E7D32"/>`,
    `    </linearGradient>`,
    `    <filter id="tileShadow" x="-10%" y="-10%" width="120%" height="125%">`,
    `      <feDropShadow dx="0" dy="12" stdDeviation="14" flood-color="#000000" flood-opacity="0.28"/>`,
    `    </filter>`,
    `    <filter id="soft" x="-20%" y="-20%" width="140%" height="140%">`,
    `      <feGaussianBlur stdDeviation="18"/>`,
    `    </filter>`,
    `  </defs>`,
    `  <rect x="${TILE.x}" y="${TILE.y}" width="${TILE.size}" height="${TILE.size}" rx="${TILE.radius}" fill="url(#tile)" filter="url(#tileShadow)"/>`,
    // Shadow the tomato casts on the tile.
    `  <ellipse cx="${cx}" cy="${cy + 250}" rx="250" ry="38" fill="#7A1512" opacity="0.22" filter="url(#soft)"/>`,
    // Body, with two faint ribs and a highlight.
    `  <ellipse cx="${cx}" cy="${cy}" rx="300" ry="262" fill="url(#body)"/>`,
    `  <path d="M${cx - 120},${cy - 225} C${cx - 190},${cy - 120} ${cx - 190},${cy + 120} ${cx - 110},${cy + 240}" fill="none" stroke="#8E1512" stroke-width="10" stroke-linecap="round" opacity="0.18"/>`,
    `  <path d="M${cx + 120},${cy - 225} C${cx + 190},${cy - 120} ${cx + 190},${cy + 120} ${cx + 110},${cy + 240}" fill="none" stroke="#8E1512" stroke-width="10" stroke-linecap="round" opacity="0.18"/>`,
    `  <ellipse cx="${cx - 140}" cy="${cy - 110}" rx="78" ry="44" transform="rotate(-28 ${cx - 140} ${cy - 110})" fill="#FFFFFF" opacity="0.4"/>`,
    // Calyx and stem.
    `  <path d="${calyx(cx, cy - 245)}" fill="url(#leaf)" stroke="#2E7D32" stroke-width="6" stroke-linejoin="round"/>`,
    `  <rect x="${cx - 16}" y="${cy - 345}" width="32" height="110" rx="16" fill="${leaf}" stroke="#2E7D32" stroke-width="6"/>`,
    `</svg>`,
  ].join("\n");
}
