"""Generate transparent expert header, sidebar, toolbar and page tab artwork.

Run python tools/icons/header.py after changing the vectors or window material.
Requires the make_kit dependencies plus Playwright with Chromium installed.
Only the vector painter uses Chromium. The wordmark is drawn at build time
with the system display face. No page capture or font file is packaged here.
"""
import argparse
import json
from pathlib import Path
import sys

import numpy as np
from PIL import Image
from playwright.sync_api import sync_playwright

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import make_kit


# SVG box in the 1440 × 960 design, followed by its atlas origin.
# Tab positions are the header metrics plus the caption advances.
GLYPHS = [
    ("brand", 40, 23, 14, 4, 4),
    ("split", 16, 1344, 26, 68, 4),
    ("close", 18, 1399, 25, 100, 4),
    ("shopping-cart", 16, 320, 25, 4, 54),
    ("tag", 16, 416, 25, 36, 54),
    ("gavel", 16, 521, 25, 68, 54),
    ("mark", 22, 661, 22, 100, 54),
]
PAD = 3  # include the full Lanczos fringe around the glyph
# The toolbar uses flat line caps and its own stroke weights. Round the
# 20 px SVG origins on the design grid before filtering onto the Lua grid.
TOOLBAR = (
    (331, 132, 2.2, '<circle cx="10.5" cy="10.5" r="6.5"/><path d="M15.5 15.5L21 21"/>'),
    (577, 164, 2, '<circle cx="12" cy="12" r="7"/><path d="M12 2v5M12 17v5M2 12h5M17 12h5"/>'),
    (758, 196, 2.4, '<path d="M4 12.5l5 5L20 6.5"/>'),
)
SIDEBAR = ("tag", "shopping-cart", "coins", "lightbulb", "chart-no-axes-column-increasing", "settings")
# Adjacent idle and selected cells in the order of UITheme.chipSlots.
CHIPS = (
    "layout-grid", "refresh-cw", "layers", "gavel", "shopping-bag", "house",
    "sparkles", "hammer", "trending-up", "list", "eye-off", "coins", "clock",
    "down", "route", "tag", "target", "sprout", "swords", "package",
    "chart-no-axes-column-increasing", "book",
)


def sources(sidebar=False):
    paths = json.loads((HERE / "terminal.json").read_text(encoding="utf-8-sig"))
    paths["close"] = '<path d="M6 6l12 12M18 6L6 18"/>'
    emblem = (HERE / "emblem.svg").read_text(encoding="utf-8")
    stroke = ('stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"'
              if sidebar else 'stroke-width="2"')
    return {
        **{name: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" '
                 f'fill="none" stroke="currentColor" {stroke}>{body}</svg>'
           for name, body in paths.items()},
        "brand": emblem,
        "mark": emblem,
    }


def paint_vector(page, svg, tile):
    side = tile.width
    data = np.asarray(tile.convert("RGBA")).ravel().tolist()
    pixels = page.evaluate("""
        async ([svg, size, data]) => {
            const image = new Image(size, size);
            const source = svg.replace("<svg ", `<svg width="${size}" height="${size}" `);
            image.src = "data:image/svg+xml;charset=utf-8," + encodeURIComponent(source);
            await image.decode();
            const canvas = new OffscreenCanvas(size, size);
            const ctx = canvas.getContext("2d", {alpha: false});
            ctx.putImageData(new ImageData(new Uint8ClampedArray(data), size, size), 0, 0);
            ctx.drawImage(image, 0, 0, size, size);
            return Array.from(ctx.getImageData(0, 0, size, size).data);
        }
    """, [svg, side, data])
    return Image.fromarray(np.array(pixels, dtype=np.uint8).reshape((side, side, 4))).convert("RGB")


def isolated_ink(base, painted):
    """Keep the ink and its filtered fringe, leaving the material transparent.

    Filtering an alpha mask alone clips negative Lanczos lobes. Filter the
    painted and bare procedural materials, then solve the source-over blend
    for the least coverage with every foreground channel in [0, 255].
    """
    back = np.asarray(base, dtype=float)
    delta = np.asarray(painted, dtype=float) - back
    dark = -delta / np.maximum(1, back)
    light = delta / np.maximum(1, 255 - back)
    alpha = np.ceil(255 * np.maximum(dark, light).max(axis=2, keepdims=True))
    ink = np.rint(back + 255 * delta / np.maximum(1, alpha))
    ink[alpha[:, :, 0] == 0] = 0
    return Image.fromarray(np.concatenate((ink, alpha), axis=2).astype(np.uint8))


def wordmark(page, source):
    """Draw the two-colour logotype on the same material as the emblem."""
    tile = source.crop((64, 12, 294, 56)).convert("RGBA")
    pixels = page.evaluate("""
        ([w, h, data]) => {
            // Transparent targets use grayscale coverage, so the lettering
            // has no LCD colour fringing when moved or scaled in game.
            const ctx = new OffscreenCanvas(w, h).getContext("2d", {alpha: true});
            ctx.putImageData(new ImageData(new Uint8ClampedArray(data), w, h), 0, 0);
            ctx.font = '800 21px "Segoe UI Variable Display", "Segoe UI", system-ui, sans-serif';
            ctx.letterSpacing = "2.1px";
            const first = "AUCTION ", last = "CODEX";
            const start = 11, baseline = 30;
            const split = start + Math.min(ctx.measureText(first).width, 121);
            ctx.fillStyle = "#eeeeee";
            ctx.fillText(first, start, baseline, 121);
            const gradient = ctx.createLinearGradient(split, 0, split + 82, 0);
            gradient.addColorStop(0, "#5149c8");
            gradient.addColorStop(1, "#a5a3ff");
            ctx.fillStyle = gradient;
            ctx.fillText(last, split, baseline, 83);
            return Array.from(ctx.getImageData(0, 0, w, h).data);
        }
    """, [*tile.size, np.asarray(tile).ravel().tolist()])
    ink = Image.fromarray(np.array(pixels, "uint8").reshape((tile.height, tile.width, 4)))
    painted = source.copy()
    painted.paste(ink.convert("RGB"), (64, 12))
    box = (58 * 1440 / 1180, 18 * 960 / 787, 232 * 1440 / 1180, 39 * 960 / 787)

    def project(image):
        return image.resize((174, 21), Image.Resampling.LANCZOS, box=box)

    return isolated_ink(project(source), project(painted))


def chip_glyphs(page, sidebar, nav):
    """Keep the ink centred as translated captions and counts move the tabs.

    Every icon starts on a whole design pixel. The projected origin can lie
    up to half a logical pixel on either side of the nearest grid point.
    Store that interval in 1/24-pixel steps, with a clear gutter on all sides.
    """
    sx, sy = 1180 / 1440, 787 / 960
    base = Image.new("RGB", (18, 18), "#181818")
    tile = Image.new("RGB", (15, 15), "#181818")
    top = 117 / sy - 147 + 10
    for i, name in enumerate(CHIPS):
        for selected, color in enumerate(("#a4a4a4", "#a5a3ff")):
            svg = nav[name].replace("currentColor", color)
            source = Image.new("RGB", (35, 35), "#181818")
            source.paste(paint_vector(page, svg, tile), (10, 10))
            for row in range(25):
                phase = (row - 12) / 24
                left = 10 - (PAD + phase) / sx
                box = left, top, left + 18 / sx, top + 18 / sy
                ink = source.resize((18, 18), Image.Resampling.LANCZOS, box=box)
                sidebar.paste(isolated_ink(base, ink), (129 + (2 * i + selected) * 20, 1 + row * 20))


def glyph_atlases(page):
    vectors = sources()
    nav = sources(sidebar=True)
    atlas = Image.new("RGBA", (256, 128))
    sidebar = Image.new("RGBA", (1024, 512))
    sx, sy = 1180 / 1440, 787 / 960

    def glyph(source, svg, x, y, side):
        tile = paint_vector(page, svg, source.crop((x, y, x + side, y + side)))
        left, top = round(x * sx) - PAD, round(y * sy) - PAD
        width, height = round(side * sx) + 2 * PAD, round(side * sy) + 2 * PAD
        box = (left / sx, top / sy, (left + width) / sx, (top + height) / sy)
        base = source.resize((width, height), Image.Resampling.LANCZOS, box=box)
        painted = source.copy()
        painted.paste(tile, (x, y))
        result = painted.resize((width, height), Image.Resampling.LANCZOS, box=box)
        return isolated_ink(base, result)

    def layer(surface, selected):
        # Preserve the wide surface so Pillow filters along x before y,
        # the same order used to project the window material.
        source = Image.fromarray(surface[:350].astype(np.uint8))
        if not selected:
            logo = wordmark(page, source)
            atlas.paste(logo.crop((0, 0, 98, 21)), (132, 4))
            atlas.paste(logo.crop((98, 0, 174, 21)), (132, 36))
        for name, side, x, y, u, v in GLYPHS:
            if selected and v == 4:
                continue  # only tabs have a selected state
            color = "#eeeeee" if selected else "#a4a4a4"
            svg = vectors[name].replace("currentColor", color)
            atlas.paste(glyph(source, svg, x, y, side), (u, v + (32 if selected else 0)))

        # 12 px horizontal padding and a 19 px icon in a 39 px button.
        color = "#a5a3ff" if selected else "#a4a4a4"
        for i, name in enumerate(SIDEBAR):
            y = 81 + i * 42 + (16 if i == 5 else 0) + 10
            u, v = 4 + 32 * (i % 3), 4 + 32 * (i // 3) + (64 if selected else 0)
            svg = nav[name].replace("currentColor", color)
            sidebar.paste(glyph(source, svg, 23 + 12, y, 19), (u, v))

    def toolbar():
        # Match the interior of make_kit.button_edges, with transparent
        # gutters. The actual controls, captions and progress remain live.
        y, x = np.ogrid[81:125, :900]
        start = np.where((x < 551)[..., None], [93, 85, 214], [34, 34, 34])
        end = np.where((x < 551)[..., None], [81, 73, 200], [28, 28, 28])
        dither = make_kit.gradient_dither(x, y, 1440, 12, 72)
        fill = start + (end - start) * ((y - 81.5) / 42)[..., None] + dither[..., None]
        source = Image.new("RGB", (900, 125))
        source.paste(Image.fromarray(make_kit.channel(fill).astype("uint8")), (0, 81))
        for left, u, weight, body in TOOLBAR:
            color = "#ffffff" if left < 551 else "#eeeeee"
            svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" '
                   f'fill="none" stroke="{color}" stroke-width="{weight}">{body}</svg>')
            atlas.paste(glyph(source, svg, left, 93, 20), (u, 68))

    make_kit.weave(header=layer)
    toolbar()
    chip_glyphs(page, sidebar, nav)
    return atlas, sidebar


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", nargs="?", type=Path, default=make_kit.MEDIA / "Codex-header.tga")
    args = parser.parse_args()
    with sync_playwright() as pw:
        browser = pw.chromium.launch(channel="chromium", headless=True)
        atlas, sidebar = glyph_atlases(browser.new_page())
        browser.close()
    make_kit.tga(atlas, args.output)
    make_kit.tga(sidebar, args.output.with_name("Codex-sidebar.tga"))


if __name__ == "__main__":
    main()
