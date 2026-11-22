// @vitest-environment node
import * as fs from "node:fs";
import * as path from "node:path";
import { Resvg } from "@resvg/resvg-js";
import { describe, it, expect } from "vitest";
import { APP_ICON_SIZE, ICONSET, buildAppIconSvg } from "../icon/appIcon";
import { TOMATO_COLORS } from "../tomatoIcon";

const ICNS_PATH = path.join(__dirname, "..", "assets", "icon.icns");

function render(size: number) {
  const r = new Resvg(buildAppIconSvg(), {
    fitTo: { mode: "width", value: size },
    font: { loadSystemFonts: false }, // no text; scanning the system fonts takes seconds
  }).render();
  return { width: r.width, height: r.height, pixels: r.pixels };
}

/** RGBA at (x, y) of a rendered image. */
function pixel(img: ReturnType<typeof render>, x: number, y: number): number[] {
  const i = (y * img.width + x) * 4;
  return Array.from(img.pixels.subarray(i, i + 4));
}

/** Chunk types in an .icns file (after the 8-byte "icns" + length header). */
function icnsChunks(buf: Buffer): string[] {
  expect(buf.subarray(0, 4).toString("ascii")).toBe("icns");
  expect(buf.readUInt32BE(4)).toBe(buf.length);
  const types: string[] = [];
  for (let off = 8; off < buf.length; ) {
    types.push(buf.subarray(off, off + 4).toString("ascii"));
    off += buf.readUInt32BE(off + 4);
  }
  return types;
}

describe("app icon", () => {
  it("lists every image iconutil needs for a macOS .icns, at the right pixel size", () => {
    expect(ICONSET.map((e) => [e.name, e.pixels])).toEqual([
      ["icon_16x16.png", 16],
      ["icon_16x16@2x.png", 32],
      ["icon_32x32.png", 32],
      ["icon_32x32@2x.png", 64],
      ["icon_128x128.png", 128],
      ["icon_128x128@2x.png", 256],
      ["icon_256x256.png", 256],
      ["icon_256x256@2x.png", 512],
      ["icon_512x512.png", 512],
      ["icon_512x512@2x.png", 1024],
    ]);
  });

  it("is a square 1024 canvas using the tray tomato's colors", () => {
    const svg = buildAppIconSvg();
    expect(svg).toContain(`viewBox="0 0 ${APP_ICON_SIZE} ${APP_ICON_SIZE}"`);
    expect(svg).toContain(TOMATO_COLORS.body);
    expect(svg).toContain(TOMATO_COLORS.leaf);
  });

  it("follows the macOS icon grid: transparent margin, tile inside, tomato in the middle", () => {
    const img = render(1024);
    expect([img.width, img.height]).toEqual([1024, 1024]);
    expect(pixel(img, 10, 10)[3]).toBe(0); // outside the rounded tile
    expect(pixel(img, 120, 512)[3]).toBe(255); // inside the tile
    const [r, g, b, a] = pixel(img, 512, 600); // tomato body
    expect(a).toBe(255);
    expect(r).toBeGreaterThan(150);
    expect(g).toBeLessThan(90);
    expect(b).toBeLessThan(90);
  });

  it("renders at the smallest size", () => {
    const img = render(16);
    expect([img.width, img.height]).toEqual([16, 16]);
  });

  it("the committed icon.icns holds every size (regenerate: npm run icon:generate)", () => {
    const types = icnsChunks(fs.readFileSync(ICNS_PATH));
    // 16 (+@2x), 32 (+@2x), 128 (+@2x), 256 (+@2x), 512 (+@2x), as iconutil writes them
    for (const t of ["ic04", "ic11", "ic05", "ic12", "ic07", "ic13", "ic08", "ic14", "ic09", "ic10"]) {
      expect(types).toContain(t);
    }
  });
});
