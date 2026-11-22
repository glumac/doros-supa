// `npm run icon:generate`: renders appIcon.ts at every iconset size with resvg and packs
// electron/assets/icon.icns with macOS's iconutil (run with tsx). Pass `--png <file>` to
// also write the 1024 px PNG (for a preview).
import { execFileSync } from "node:child_process";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { fileURLToPath } from "node:url";
import { Resvg } from "@resvg/resvg-js";
import { APP_ICON_SIZE, ICONSET, buildAppIconSvg } from "./appIcon";

const here = path.dirname(fileURLToPath(import.meta.url));
const out = path.join(here, "..", "assets", "icon.icns");
const svg = buildAppIconSvg();
// No text in the icon, so skip resvg's (slow) system font scan.
const render = (pixels: number) =>
  new Resvg(svg, { fitTo: { mode: "width", value: pixels }, font: { loadSystemFonts: false } }).render().asPng();

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "doros-icon-"));
try {
  const iconset = path.join(tmp, "Doros.iconset");
  fs.mkdirSync(iconset);
  for (const { name, pixels } of ICONSET) fs.writeFileSync(path.join(iconset, name), render(pixels));
  execFileSync("/usr/bin/iconutil", ["-c", "icns", iconset, "-o", out]);
} finally {
  fs.rmSync(tmp, { recursive: true, force: true });
}
console.log(`wrote ${path.relative(process.cwd(), out)}`);

const pngFlag = process.argv.indexOf("--png");
const pngOut = pngFlag >= 0 ? process.argv[pngFlag + 1] : undefined;
if (pngOut) {
  fs.writeFileSync(pngOut, render(APP_ICON_SIZE));
  console.log(`wrote ${pngOut}`);
}
