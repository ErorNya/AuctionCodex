// Draws the line icons of the Auction Codex window (the side menu, the toolbar buttons and the metrics
// beside the price chart) from the Lucide SVGs in svg/ (ISC, see svg/LICENSE-lucide.txt).
//
//     cd tools/icons && npm install && node render.mjs
//
// Each icon is drawn white on transparent at 32 x 32 pixels; the game tints it with SetVertexColor.
// Writes AuctionCodex/Media/Codex-icon-<name>.tga (what the game reads: 32-bit, alpha, origin top left)
// and tools/mockup/png/icon-<name>.png (the same picture, to look at).
import { Resvg } from "@resvg/resvg-js";
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = join(HERE, "..", "..");
const MEDIA = join(ROOT, "AuctionCodex", "Media");
const PNG = join(ROOT, "tools", "mockup", "png");
const SIZE = 32;
// The concept's icons are drawn a little lighter than Lucide's 2 px stroke.
const STROKE = "1.75";

function tga(width, height, rgba) {
    const header = Buffer.alloc(18);
    header[2] = 2; // uncompressed true colour
    header.writeUInt16LE(width, 12);
    header.writeUInt16LE(height, 14);
    header[16] = 32;
    header[17] = 0x28; // origin top left, 8 alpha bits
    const data = Buffer.alloc(width * height * 4);
    for (let i = 0; i < width * height; i++) {
        data[i * 4] = rgba[i * 4 + 2];
        data[i * 4 + 1] = rgba[i * 4 + 1];
        data[i * 4 + 2] = rgba[i * 4];
        data[i * 4 + 3] = rgba[i * 4 + 3];
    }
    return Buffer.concat([header, data]);
}

let count = 0;
for (const file of readdirSync(join(HERE, "svg")).filter((f) => f.endsWith(".svg")).sort()) {
    const name = file.replace(/\.svg$/, "");
    const svg = readFileSync(join(HERE, "svg", file), "utf8")
        .replaceAll("currentColor", "#ffffff")
        .replace(/stroke-width="2"/, `stroke-width="${STROKE}"`);
    const image = new Resvg(svg, { fitTo: { mode: "width", value: SIZE }, background: "rgba(0,0,0,0)" }).render();
    writeFileSync(join(MEDIA, `Codex-icon-${name}.tga`), tga(image.width, image.height, image.pixels));
    writeFileSync(join(PNG, `icon-${name}.png`), image.asPng());
    count++;
}
console.log(`wrote ${count} icons`);
