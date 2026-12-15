// Draws the line icons of Auction Codex from the supplied sketch (terminal.json) and
// from the Lucide SVGs in svg/ (ISC, see svg/LICENSE-lucide.txt) into one sheet, so the whole UI reads
// one icon file. The three full-colour coins in money/ come from the Auction Codex web sketch.
//
//     cd tools/icons && npm install && node render.mjs
//
// Each cell contains prefiltered variants for several physical sizes. The game
// tints the white masks and cuts a single variant with SetTexCoord. Writes
// AuctionCodex/Media/Codex-icons.tga (32-bit,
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
// Pack the most common physical control sizes in each 64 px cell. The
// previous 18 px row fits below the grid. All slots include clear gutters.
const sizes = [[12,29,46], [14,46,46], [16,44,26], [18], [20,42,2], [22,2,40], [36,2,2]];
// Price strings cannot request a filtering mode. Draw each inline size with
// its exact baseline baked in. The 32 px variant remains for edit boxes.
const price = [[9,39,2,0], [11,50,2,3], [11,42,37,7], [12,39,16,4], [14,2,39,5], [16,20,39,5]];
// Keep the large coin separate from the inline slots.
const largeCoin = [32,2,2];
const samples = 8;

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
const occupied = new Uint8Array(side * side);

function rect(n, [size, x, y]) {
    if (size === small.size) {
        return [small.x + n % small.columns * small.stride, small.y + Math.floor(n / small.columns) * small.stride];
    }
    return [(n % GRID) * CELL + x, Math.floor(n / GRID) * CELL + y];
}

function raster(svg, n, slot, color) {
    const [size, , , drop] = slot;
    const [left, top] = rect(n, slot);
    const width = size * samples;
    if (left < 1 || top < 1 || left + size >= side || top + size >= side) throw new Error("Missing atlas gutter");
    if (color) {
        // Shift the art inside the viewBox, keeping the escape's original advance.
        if (drop) svg = svg.replace('viewBox="0 0 64 64"', 'viewBox="0 -' + (64 * drop / 56) + ' 64 64"');
    } else {
        // Optical weight for thin strokes. Do not thicken every detail in a
        // small outline. The dotted slot and filled symbols have their own ink.
        // An odd-width horizontal stroke belongs on a pixel centre.
        if (names[n] === "minus" && size <= 16) svg = svg.replace("M5 12h14", "M5 " + (12 + 12 / size) + "h14");
        const weight = size <= 14 ? 2.25 : size <= 18 ? 2.05 : 1.9;
        svg = svg.replace(/stroke-width="(?:1\.7|2)"/, 'stroke-width="' + weight + '"');
    }
    const pixels = new Resvg(svg, {fitTo: {mode: "width", value: width}}).render().pixels;
    // Resvg outputs premultiplied RGBA. Average coverage before unpremultiplying
    // once for WoW's straight-alpha sampler. White masks stay white at zero alpha.
    for (let y = -1; y <= size; y++) {
        for (let x = -1; x <= size; x++) {
            const to = ((top + y) * side + left + x) * 4;
            if (occupied[to / 4]) throw new Error("Overlapping slots for " + names[n]);
            occupied[to / 4] = 1;
            if (!color) sheet.fill(255, to, to + 3);
            if (x < 0 || y < 0 || x >= size || y >= size) continue;
            let a = 0, r = 0, g = 0, b = 0;
            for (let j = 0; j < samples; j++) {
                const start = ((y * samples + j) * width + x * samples) * 4;
                for (let k = start; k < start + samples * 4; k += 4) {
                    a += pixels[k + 3];
                    if (color) {
                        r += pixels[k];
                        g += pixels[k + 1];
                        b += pixels[k + 2];
                    }
                }
            }
            if (color && a) {
                sheet[to] = Math.min(255, Math.round(255 * r / a));
                sheet[to + 1] = Math.min(255, Math.round(255 * g / a));
                sheet[to + 2] = Math.min(255, Math.round(255 * b / a));
            }
            sheet[to + 3] = Math.round(a / (samples * samples));
        }
    }
    if (color) {
        // Bleed the edge colour one texel into transparent space, otherwise
        // fractional UI scaling multiplies a dark fringe into the coin.
        for (let y = 0; y < size; y++) {
            for (let x = 0; x < size; x++) {
                const at = ((top + y) * side + left + x) * 4;
                if (sheet[at + 3]) continue;
                let best = at;
                for (const delta of [4, -4, side * 4, -side * 4]) {
                    if (sheet[at + delta + 3] > sheet[best + 3]) best = at + delta;
                }
                sheet.copyWithin(at, best, best + 3);
            }
        }
    }
}

const index = [];
names.forEach((name, n) => {
    const source = terminal[name]
        ? `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="${["split","expert","search","crosshair","check"].includes(name) ? 2 : 1.7}">${terminal[name]}</svg>`
        : readFileSync(join(HERE, coins.includes(name) ? "money" : "svg", `${name}.svg`), "utf8");
    const svg = source.replaceAll("currentColor", "#ffffff");
    const color = coins.includes(name);
    for (const slot of color ? [largeCoin, ...price] : sizes) raster(svg, n, slot, color);
    if (!atlasOnly) {
        const image = new Resvg(svg, {fitTo: {mode: "width", value: CELL - 2 * PAD}}).render();
        writeFileSync(join(PNG, `icon-${name}.png`), image.asPng());
    }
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
        // Keep all crop coordinates derived from the same layout as the pixels.
        "-- Pick the nearest prefiltered mask for the physical width of a control.",
        "local masks = {",
        ...sizes.filter(([size]) => size !== small.size).map(([size,x,y]) => '    ['+size+'] = { '+x+', '+y+' },'),
        "}",
        "local coins = {",
        ...price.map(([size,x,y,drop]) => '    ['+(size*10+drop)+'] = { '+x+', '+y+' },'),
        "}",
        "",
        "function AuctionCodex.UI.iconPixels(n, width, drop)",
        "    local x, y = n % 8 * 64, math.floor(n / 8) * 64",
        "    if n >= " + names.indexOf(coins[0]) + " and n <= " + names.indexOf(coins.at(-1)) + " then",
        "        local slot = drop and coins[width * 10 + drop]",
        "        if slot then",
        "            return x + slot[1], y + slot[2], width",
        "        end",
        "        return x + " + largeCoin[1] + ", y + " + largeCoin[2] + ", " + largeCoin[0],
        "    end",
        "    local size = width > 25 and 36 or math.max(12, math.min(22, math.floor(width / 2 + 0.5) * 2))",
        "    if size == 18 then",
        `        return ${small.x} + n % ${small.columns} * ${small.stride}, ${small.y} + math.floor(n / ${small.columns}) * ${small.stride}, ${small.size}`,
        "    end",
        "    local slot = masks[size]",
        "    return x + slot[1], y + slot[2], size",
        "end",
        "",
    ].join("\n"),
);
console.log(`wrote ${names.length} icons`);
