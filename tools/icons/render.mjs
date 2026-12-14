// Draws the line icons of Auction Codex from the supplied sketch (terminal.json) and
// from the Lucide SVGs in svg/ (ISC, see svg/LICENSE-lucide.txt) into one sheet, so the whole UI reads
// one icon file. The three full-colour coins in money/ come from the Auction Codex web sketch.
//
//     cd tools/icons && npm install && node render.mjs
//
// Each icon is drawn white on transparent, 56 px inside a 64 x 64 cell of an 8 x 8 sheet (4 px clear
// round it, so the game's smaller copies of the sheet do not blur one icon into the next); the game tints it with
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
const CELL = 64;
const PAD = 4;
const GRID = 8;
const atlasOnly = process.argv.includes("--atlas-only");
// The last seven cells hold a second set of 18 px masks. Keep a transparent
// gutter around each, and keep the three colour coin slots empty here.
const small = { x: 66, y: 450, columns: 21, stride: 21, size: 18 };
const samples = 8;
// The model draws Lucide's own 2 px stroke; at 32 px cells 1.75 came out thin and grey at 13 px.
const STROKE = "2";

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

// The Terminal sketch supplies these paths. Keep existing cell numbers stable
// when replacing the generic versions and append only the newly added symbols.
// Render the addon's full-colour mark separately. The one-colour sheet is tinted at runtime.
const emblem = new Resvg(readFileSync(join(HERE, "emblem.svg"), "utf8"), {
    fitTo: {mode: "width", value: 128},
}).render();
if (!atlasOnly) writeFileSync(join(MEDIA, "Codex-emblem.tga"), tga(emblem.width, emblem.height, emblem.pixels));

const terminal = JSON.parse(readFileSync(join(HERE, "terminal.json"), "utf8"));
const names = readdirSync(join(HERE, "svg"))
    .filter((f) => f.endsWith(".svg"))
    .map((f) => f.replace(/\.svg$/, ""))
    .sort();
// Append these after the line icons to keep existing cell numbers stable.
const coins = ["coin-gold", "coin-silver", "coin-copper"];
names.push(...coins, ...Object.keys(terminal).filter(name => !names.includes(name)));
if (names.length > 57) throw new Error("The compact masks reserve cells 57-63");
const side = CELL * GRID;
const sheet = new Uint8Array(side * side * 4);

function smallMask(svg, n) {
    const width = small.size * samples;
    const pixels = new Resvg(svg, {fitTo: {mode: "width", value: width}}).render().pixels;
    const left = small.x + n % small.columns * small.stride;
    const top = small.y + Math.floor(n / small.columns) * small.stride;
    // Resvg returns premultiplied RGBA. WoW tints a straight-alpha texture:
    // store white even under fully transparent pixels so filtering keeps the tint.
    for (let y = -1; y <= small.size; y++) {
        for (let x = -1; x <= small.size; x++) {
            const to = ((top + y) * side + left + x) * 4;
            sheet[to] = sheet[to + 1] = sheet[to + 2] = 255;
            if (x < 0 || y < 0 || x >= small.size || y >= small.size) continue;
            let coverage = 0;
            for (let j = 0; j < samples; j++) {
                const start = ((y * samples + j) * width + x * samples) * 4;
                for (let i = 0; i < samples; i++) coverage += pixels[start + i * 4 + 3];
            }
            sheet[to + 3] = Math.round(coverage / (samples * samples));
        }
    }
}

const index = [];
names.forEach((name, n) => {
    const source = terminal[name]
        ? `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="${["split","expert","search","crosshair","check"].includes(name) ? 2 : 1.7}">${terminal[name]}</svg>`
        : readFileSync(join(HERE, coins.includes(name) ? "money" : "svg", `${name}.svg`), "utf8");
    const svg = source
        .replaceAll("currentColor", "#ffffff")
        .replace(/stroke-width="2"/, `stroke-width="${STROKE}"`);
    const image = new Resvg(svg, { fitTo: { mode: "width", value: CELL - 2 * PAD }, background: "rgba(0,0,0,0)" }).render();
    const pixels = image.pixels;
    const cx = (n % GRID) * CELL + PAD;
    const cy = Math.floor(n / GRID) * CELL + PAD;
    for (let y = 0; y < image.height; y++) {
        for (let x = 0; x < image.width; x++) {
            const from = (y * image.width + x) * 4;
            const to = ((cy + y) * side + cx + x) * 4;
            for (let k = 0; k < 4; k++) sheet[to + k] = pixels[from + k];
        }
    }
    if (!coins.includes(name)) smallMask(svg, n);
    if (!atlasOnly) writeFileSync(join(PNG, `icon-${name}.png`), image.asPng());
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
        "-- The small white masks use their original indices. Coins only have full-colour art.",
        "function AuctionCodex.UI.smallIconCoord(n)",
        `    if n >= ${names.indexOf(coins[0])} and n <= ${names.indexOf(coins.at(-1))} then return end`,
        `    local x = ${small.x} + n % ${small.columns} * ${small.stride}`,
        `    local y = ${small.y} + math.floor(n / ${small.columns}) * ${small.stride}`,
        `    return x / ${side}, (x + ${small.size}) / ${side}, y / ${side}, (y + ${small.size}) / ${side}`,
        "end",
        "",
    ].join("\n"),
);
console.log(`wrote ${names.length} icons`);
