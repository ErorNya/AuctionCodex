// Draws the line icons of Auction Codex (menu, buttons, metrics, scroll arrows, the Simple mode steps)
// from the Lucide SVGs in svg/ (ISC, see svg/LICENSE-lucide.txt) into one sheet, so the whole UI reads
// one icon file.
//
//     cd tools/icons && npm install && node render.mjs
//
// Each icon is drawn white on transparent in a 32 x 32 cell of an 8 x 8 sheet; the game tints it with
// SetVertexColor and cuts its cell with SetTexCoord. Writes AuctionCodex/Media/Codex-icons.tga (32-bit,
// alpha, origin top left), AuctionCodex/UI/UIIcons.lua (which cell holds which icon) and
// tools/mockup/png/icon-<name>.png (each icon alone, to look at).
import { Resvg } from "@resvg/resvg-js";
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = join(HERE, "..", "..");
const MEDIA = join(ROOT, "AuctionCodex", "Media");
const PNG = join(ROOT, "tools", "mockup", "png");
const CELL = 32;
const GRID = 8;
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

const names = readdirSync(join(HERE, "svg"))
    .filter((f) => f.endsWith(".svg"))
    .map((f) => f.replace(/\.svg$/, ""))
    .sort();
if (names.length > GRID * GRID) throw new Error(`${names.length} icons do not fit ${GRID * GRID} cells`);
const side = CELL * GRID;
const sheet = new Uint8Array(side * side * 4);
const index = [];
names.forEach((name, n) => {
    const svg = readFileSync(join(HERE, "svg", `${name}.svg`), "utf8")
        .replaceAll("currentColor", "#ffffff")
        .replace(/stroke-width="2"/, `stroke-width="${STROKE}"`);
    const image = new Resvg(svg, { fitTo: { mode: "width", value: CELL }, background: "rgba(0,0,0,0)" }).render();
    const cx = (n % GRID) * CELL;
    const cy = Math.floor(n / GRID) * CELL;
    for (let y = 0; y < image.height; y++) {
        for (let x = 0; x < image.width; x++) {
            const from = (y * image.width + x) * 4;
            const to = ((cy + y) * side + cx + x) * 4;
            for (let k = 0; k < 4; k++) sheet[to + k] = image.pixels[from + k];
        }
    }
    writeFileSync(join(PNG, `icon-${name}.png`), image.asPng());
    index.push(`    ["${name}"] = ${n},`);
});
writeFileSync(join(MEDIA, "Codex-icons.tga"), tga(side, side, sheet));
writeFileSync(
    join(ROOT, "AuctionCodex", "UI", "UIIcons.lua"),
    [
        "-- Written by tools/icons/render.mjs: the cell of each line icon in Media/Codex-icons.tga, counted",
        `-- from 0, left to right and top to bottom, ${GRID} cells of ${CELL} px a row.`,
        "AuctionCodex.UI.ICONS = {",
        ...index,
        "}",
        "",
    ].join("\n"),
);
console.log(`wrote ${names.length} icons`);
