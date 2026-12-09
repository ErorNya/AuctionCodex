"""Draws the Auction Codex textures: the rounded, glossy blocks of the concept (buttons, menu boxes,
fields, tiles, the window and its panels). The game cannot round a flat colour, so every block that has
a rounded edge is a picture; UITheme.lua cuts it in three (or nine) pieces and stretches the middle.

    python tools/make_textures.py        writes ForeverFlip/Media/Codex-*.tga and tools/mockup/png/*.png

The PNG files are the same pictures for the mock-up and for looking at; the TGA files are what the game
reads (32-bit, alpha, origin top left). Every picture is drawn four times larger and shrunk, so its
edges are smooth.
"""

import pathlib
import struct

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
MEDIA = ROOT / "ForeverFlip" / "Media"
PNG = ROOT / "tools" / "mockup" / "png"
S = 4  # supersampling


def rgb(h):
    return tuple(int(h[i : i + 2], 16) for i in (1, 3, 5))


def gradient(w, h, top, bottom):
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img)
    for y in range(h):
        t = y / max(h - 1, 1)
        d.line([(0, y), (w, y)], fill=tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    return img


def block(canvas, art, radius, top, bottom, rim, inner=None, glow=None, gloss=0.12, vignette=0.3, rim_alpha=255):
    """One rounded block of `art` = (width, height) pixels in a canvas of `canvas` pixels, top left."""
    cw, ch = canvas[0] * S, canvas[1] * S
    w, h = art[0] * S, art[1] * S
    r = radius * S
    mask = Image.new("L", (cw, ch), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], r, fill=255)
    body = Image.new("RGB", (cw, ch), top)
    body.paste(gradient(cw, h, top, bottom), (0, 0))
    out = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    out.paste(body, (0, 0), mask)
    if vignette:
        inside = Image.new("L", (cw, ch), 0)
        ImageDraw.Draw(inside).rounded_rectangle([2 * S, 2 * S, w - 1 - 2 * S, h - 1 - 2 * S], r, fill=255)
        inside = inside.filter(ImageFilter.GaussianBlur(2.2 * S))
        edge = ImageChops.multiply(ImageChops.invert(inside), mask).point(lambda v: int(v * vignette))
        out = Image.alpha_composite(out, Image.merge("RGBA", (*Image.new("RGB", (cw, ch), (0, 0, 0)).split(), edge)))
    if glow:
        inside = Image.new("L", (cw, ch), 0)
        ImageDraw.Draw(inside).rounded_rectangle([3 * S, 3 * S, w - 1 - 3 * S, h - 1 - 3 * S], r, fill=255)
        inside = inside.filter(ImageFilter.GaussianBlur(3 * S))
        edge = ImageChops.multiply(ImageChops.invert(inside), mask).point(lambda v: int(v * glow[1]))
        out = Image.alpha_composite(out, Image.merge("RGBA", (*Image.new("RGB", (cw, ch), glow[0]).split(), edge)))
    layer = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    if inner:
        d.rounded_rectangle([S, S, w - 1 - S, h - 1 - S], max(r - S, 1), outline=inner, width=S)
    if gloss:
        d.line([(r, S * 2 - 1), (w - r, S * 2 - 1)], fill=(255, 255, 255, int(255 * gloss)), width=S)
    d.rounded_rectangle([0, 0, w - 1, h - 1], r, outline=rim + (rim_alpha,), width=S)
    out = Image.alpha_composite(out, layer)
    small = out.convert("RGBa").resize(canvas, Image.LANCZOS).convert("RGBA")
    return small


def write_tga(path, img):
    w, h = img.size
    data = bytearray()
    for r, g, b, a in img.getdata():
        data += bytes((b, g, r, a))
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8 | 0x20)
    path.write_bytes(header + bytes(data))


def save(name, img):
    PNG.mkdir(parents=True, exist_ok=True)
    img.save(PNG / f"{name}.png")
    write_tga(MEDIA / f"Codex-{name}.tga", img)


GOLD = rgb("#d9c991")
C3 = (64, 32)  # the canvas of a three-piece block: 8 pixels at each end, the middle stretches
C9 = (64, 64)


def build():
    # Buttons, 24 high.
    b = (64, 32), (64, 24)
    save("btn-gray", block(*b, 4, rgb("#3a3a3a"), rgb("#1b1b1b"), rgb("#0c0c0c"), inner=(255, 255, 255, 26)))
    save("btn-red", block(*b, 4, rgb("#8a1c1c"), rgb("#3a0808"), rgb("#2a0505"), inner=(230, 120, 120, 90), gloss=0.2, vignette=0.4))
    save("btn-blue", block(*b, 4, rgb("#4a62ff"), rgb("#1a2cb0"), rgb("#101a78"), inner=(140, 160, 255, 120), gloss=0.28, vignette=0.25))
    save("btn-off", block(*b, 4, rgb("#1b1b1b"), rgb("#141414"), rgb("#0c0c0c"), inner=(255, 255, 255, 10), gloss=0.0, vignette=0.2))
    save("btn-light", _white(C3, (64, 24), 4, 0.1))
    pressed = _white(C3, (64, 24), 4, 0.32)
    pressed = Image.merge("RGBA", (*Image.new("RGB", C3).split(), pressed.getchannel("A")))
    save("btn-pressed", pressed)
    # Menu boxes, 22 high.
    n = (64, 32), (64, 19)
    save("nav-top", block(*n, 5, rgb("#343434"), rgb("#1e1e1e"), rgb("#0a0a0a"), inner=(255, 255, 255, 22)))
    save("nav-sub", block(*n, 5, rgb("#2d2d2d"), rgb("#171717"), rgb("#080808"), inner=(255, 255, 255, 18)))
    save("nav-top-sel", block(*n, 5, rgb("#14120d"), rgb("#0a0a08"), GOLD, inner=(217, 201, 145, 110), gloss=0, vignette=0.1))
    save("nav-sub-sel", block(*n, 5, rgb("#2a2412"), rgb("#14110a"), GOLD, inner=(217, 201, 145, 90), glow=(rgb("#b89f4c"), 0.42), gloss=0, vignette=0))
    save("nav-light", _white(C3, (64, 19), 5, 0.08))
    # Fields: the edit box, the status line, a table header tile.
    save("field", block(C3, (64, 24), 5, rgb("#0b0b0b"), rgb("#0e0e0e"), rgb("#9a9a9a"), gloss=0, vignette=0.15))
    save("field-focus", block(C3, (64, 24), 5, rgb("#0b0b0b"), rgb("#0e0e0e"), GOLD, gloss=0, vignette=0.15))
    save("status", block(C3, (64, 28), 4, rgb("#1a1a18"), rgb("#121211"), rgb("#2c2c2a"), inner=(255, 255, 255, 12), gloss=0, vignette=0.2))
    save("tile", block(C3, (64, 20), 3, rgb("#191919"), rgb("#101010"), rgb("#2c2c2c"), inner=(255, 255, 255, 8), gloss=0.06, vignette=0.2))
    save("money", block(C3, (64, 22), 4, rgb("#050606"), rgb("#0a0b0b"), rgb("#2a2a2a"), gloss=0, vignette=0.3))
    # The window and a panel, nine pieces: 16 pixels at each corner (6 for a panel).
    save("window", block(C9, (64, 64), 12, rgb("#1b1b1c"), rgb("#121213"), rgb("#85878c"), inner=(255, 255, 255, 18), gloss=0, vignette=0.18))
    save("wordmark", wordmark())
    save("panel", block((32, 32), (32, 32), 5, rgb("#131313"), rgb("#101010"), rgb("#262626"), gloss=0, vignette=0.25))
    build_details()


def glyph(size, draw):
    """Draw transparent icon art at the same supersampling as the window slices."""
    img = Image.new("RGBA", (size[0] * S, size[1] * S))
    draw(ImageDraw.Draw(img))
    return img.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def stroke(draw, points, color, width=1):
    draw.line([(round(x * S), round(y * S)) for x, y in points], fill=color, width=round(width * S))


def build_details():
    def header_break(d):
        stroke(d, [(0, 11.5), (10, 11.5), (20, 6.5), (30, 6.5)], "#536780")
        stroke(d, [(30, 6.5), (47, 6.5), (53, 5.5)], "#5264ff", 1.5)
        stroke(d, [(53, 5.5), (58, 2.5), (64, 2.5)], "#ff4938", 1.5)

    def footer_break(d):
        stroke(d, [(0, 7.5), (13, 7.5), (22, 10.5), (28, 8.5)], "#5264ff", 1.5)
        stroke(d, [(22, 10.5), (30, 7.5), (43, 7.5), (52, 4.5)], "#ff4938", 1.5)

    save("fracture-header", glyph((64, 16), header_break))
    save("fracture-footer", glyph((64, 16), footer_break))

    def cross(d):
        stroke(d, [(3, 3), (12, 12)], "#e9e7df", 1.6)
        stroke(d, [(12, 3), (3, 12)], "#e9e7df", 1.6)

    save("control-close", glyph((16, 16), cross))
    save("check-box", block((16, 16), (16, 16), 3, rgb("#1c1c1e"), rgb("#0e0e10"), rgb("#66676d"), gloss=0.08))

    def check(d):
        stroke(d, [(3.5, 8), (6.6, 11), (12.5, 4.5)], "#7788ff", 1.7)

    save("check-mark", glyph((16, 16), check))
    save("scroll-track", block((8, 32), (8, 32), 3, rgb("#0b0b0c"), rgb("#0e0e0f"), rgb("#222224"), gloss=0, vignette=0))
    # The sides carry the bevel. The track and thumb use vertical 8 px caps.
    thumb = block((8, 32), (8, 32), 4, rgb("#67696c"), rgb("#505256"), rgb("#8b8d90"), gloss=0, vignette=0.18)
    save("scroll-thumb", thumb)

    def arrow(d):
        d.polygon([(4 * S, 10 * S), (8 * S, 5 * S), (12 * S, 10 * S)], fill="#e9e7df")

    up = glyph((16, 16), arrow)
    save("scroll-up", up)
    save("scroll-down", up.transpose(Image.Transpose.FLIP_TOP_BOTTOM))
    save("control-left", up.transpose(Image.Transpose.ROTATE_90))
    save("control-right", up.transpose(Image.Transpose.ROTATE_270))
    save("progress", gradient(32, 8, rgb("#7890ff"), rgb("#3147de")).convert("RGBA"))
    rule = Image.new("RGBA", (64, 2))
    for x in range(rule.width):
        rule.putpixel((x, 0), (217, 201, 145, round(165 * min(x, 63 - x, 12) / 12)))
    save("tooltip-rule", rule)
    save("tooltip", block((32, 32), (32, 32), 6, rgb("#171618"), rgb("#101012"), rgb("#909094"),
                          inner=(255, 255, 255, 14), gloss=0, vignette=0.16))
    save("modal", block(C9, C9, 10, rgb("#1c1c1e"), rgb("#111112"), rgb("#878991"),
                        inner=(255, 255, 255, 18), gloss=0, vignette=0.18))
    save("editor", block((32, 32), (32, 32), 5, rgb("#101011"), rgb("#0c0c0d"), rgb("#44454a"),
                         gloss=0, vignette=0))
    save("tab-idle", block(C3, (64, 21), 4, rgb("#242426"), rgb("#131314"), rgb("#3e3f44"),
                           inner=(255, 255, 255, 12), gloss=0.06))
    save("tab-active", block(C3, (64, 21), 4, rgb("#262112"), rgb("#14130e"), GOLD,
                             inner=(227, 206, 126, 48), gloss=0.04))

    def refresh(d):
        d.arc((4 * S, 4 * S, 19 * S, 19 * S), 40, 318, fill="#e9e7df", width=2 * S)
        d.polygon([(x * S, y * S) for x, y in ((19, 3), (19, 10), (12, 9))], fill="#8292ff")

    save("control-refresh", glyph((32, 32), refresh).crop((0, 0, 24, 24)).resize((32, 32), Image.LANCZOS))
    save("item-rim", glyph((32, 32), lambda d: d.rounded_rectangle(
        (0, 0, 32 * S - 1, 32 * S - 1), radius=3 * S, outline="#a2a3a9", width=2 * S,
    )))
    slot = block((64, 64), (40, 40), 5, rgb("#1c1c20"), rgb("#0c0c0d"), rgb("#747781"), gloss=0)
    slot = ImageChops.offset(slot, 12, 12)
    save("merchant-slot", slot)
    name = block((128, 128), (121, 71), 7, rgb("#242427"), rgb("#111114"), rgb("#44454c"), gloss=0.05)
    save("merchant-item", ImageChops.offset(name, 0, 27))

    def star(d):
        points = ((16, 3), (20, 12), (29, 13), (22, 19), (24, 28),
                  (16, 23), (8, 28), (10, 19), (3, 13), (12, 12))
        scaled = [(x * S, y * S) for x, y in points]
        d.polygon(scaled, fill="#453e25")
        d.line(scaled + [scaled[0]], fill="#e1cf8c", width=2 * S, joint="curve")

    save("control-favorite", glyph((32, 32), star))
    save("chart-dot", glyph((8, 8), lambda d: d.ellipse((1, 1, 8 * S - 2, 8 * S - 2), fill="white")))
    chart_bar = Image.new("RGBA", (8, 32), (255, 255, 255, 255))
    chart_bar.putalpha(gradient(8, 32, (255,) * 3, (132,) * 3).convert("L"))
    save("chart-bar", chart_bar)
    build_guide_icons()


def build_guide_icons():
    gold, blue, bone = "#dcc981", "#8191ff", "#e9e7df"

    def scan(d):
        d.ellipse((4 * S, 4 * S, 21 * S, 21 * S), fill="#171c34", outline=blue, width=2 * S)
        stroke(d, [(18, 19), (27, 28)], bone, 3)
        stroke(d, [(8, 12), (12, 8), (16, 8)], bone, 1)

    def coins(d):
        for bottom in (25, 21, 17):
            d.ellipse((6 * S, (bottom - 11) * S, 26 * S, bottom * S),
                      fill="#332b1b", outline=gold, width=1 * S)
        stroke(d, [(13, 10), (18, 10)], bone)

    def bag(d):
        d.rounded_rectangle((7 * S, 10 * S, 25 * S, 26 * S), radius=4 * S,
                            fill="#1e2444", outline=blue, width=2 * S)
        d.arc((12 * S, 5 * S, 20 * S, 14 * S), 180, 360, fill=bone, width=2 * S)
        stroke(d, [(8, 16), (24, 16)], blue)
        stroke(d, [(14, 17), (18, 17)], gold, 2)

    def clock(d):
        d.ellipse((4 * S, 4 * S, 28 * S, 28 * S), fill="#171c34", outline=blue, width=2 * S)
        stroke(d, [(16, 8), (16, 16), (21, 19)], bone, 2)

    def post(d):
        d.rounded_rectangle((4 * S, 7 * S, 28 * S, 25 * S), radius=3 * S,
                            fill="#171c34", outline=blue, width=2 * S)
        stroke(d, [(5, 9), (16, 17), (27, 9)], bone, 1.5)

    def craft(d):
        stroke(d, [(8, 25), (22, 11)], gold, 3)
        d.polygon([(x * S, y * S) for x, y in ((12, 8), (17, 3), (28, 14), (23, 19))], fill=blue)
        stroke(d, [(13, 8), (17, 4), (27, 14)], bone, 1.2)

    def target(d):
        for pad in (5, 10):
            d.ellipse((pad * S, pad * S, (32 - pad) * S, (32 - pad) * S), outline=blue, width=2 * S)
        stroke(d, [(16, 2), (16, 10)], bone)
        stroke(d, [(16, 22), (16, 30)], bone)
        stroke(d, [(2, 16), (10, 16)], bone)
        stroke(d, [(22, 16), (30, 16)], bone)

    def calendar(d):
        d.rounded_rectangle((5 * S, 7 * S, 27 * S, 27 * S), radius=3 * S,
                            fill="#171c34", outline=blue, width=2 * S)
        stroke(d, [(5, 13), (27, 13)], blue, 1.5)
        stroke(d, [(11, 5), (11, 10)], bone, 2)
        stroke(d, [(21, 5), (21, 10)], bone, 2)
        stroke(d, [(12, 19), (15, 22), (21, 17)], gold, 1.8)

    for name, icon in (("guide-scan", scan), ("guide-coins", coins), ("guide-bag", bag),
                       ("guide-clock", clock), ("guide-post", post), ("guide-craft", craft),
                       ("guide-target", target), ("guide-calendar", calendar)):
        save(name, glyph((32, 32), icon))


def wordmark():
    """AUCTION CODEX in a bold sans (AUCTION bone white, CODEX blue) and the spaced tagline under it, on a
    512 x 128 canvas the game shows at 256 x 64."""
    font_file = "C:/Windows/Fonts/segoeuib.ttf"
    size = 62
    while True:
        font = ImageFont.truetype(font_file, size)
        w = font.getlength("AUCTION CODEX")
        if w <= 480:
            break
        size -= 1
    img = Image.new("RGBA", (512, 128), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    x, y = 6, 2
    d.text((x, y), "AUCTION", font=font, fill=rgb("#e9e7df") + (255,))
    x += font.getlength("AUCTION ")
    d.text((x, y), "CODEX", font=font, fill=rgb("#3b5cf0") + (255,))
    small = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 19)
    x, y = 8, 80
    for ch in "THE CODE OF VALUE":
        d.text((x, y), ch, font=small, fill=(214, 214, 214, 255))
        x += small.getlength(ch) + (11 if ch != " " else 12)
    return img


def _white(canvas, art, radius, alpha):
    cw, ch = canvas[0] * S, canvas[1] * S
    mask = Image.new("L", (cw, ch), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, art[0] * S - 1, art[1] * S - 1], radius * S, fill=int(255 * alpha))
    img = Image.merge("RGBA", (*Image.new("RGB", (cw, ch), (255, 255, 255)).split(), mask))
    return img.convert("RGBa").resize(canvas, Image.LANCZOS).convert("RGBA")


def sheet():
    """Preview each game texture on the Codex window colour."""
    names = sorted(p.stem for p in PNG.glob("*.png") if p.stem not in {"sheet", "wordmark"})
    cols, wide, high = 4, 176, 88
    rows = (len(names) + cols - 1) // cols
    out = Image.new("RGB", (cols * wide, 92 + rows * high), (18, 18, 19))
    d = ImageDraw.Draw(out)
    for path, x in ((PNG / "wordmark.png", 14), (MEDIA / "Logo.tga", 280)):
        with Image.open(path) as source:
            im = source.convert("RGBA")
            im.thumbnail((256 if x == 14 else 56, 64), Image.LANCZOS)
            out.paste(im, (x, 12), im)
    for i, name in enumerate(names):
        x, y = (i % cols) * wide + 12, 92 + (i // cols) * high
        d.rounded_rectangle((x, y, x + wide - 12, y + high - 8), 4, fill="#191919", outline="#38383a")
        d.text((x + 8, y + 6), name, fill="#e9e7df")
        with Image.open(PNG / f"{name}.png") as im:
            art = im.crop(im.getbbox())
            art = art.resize((art.width * 2, min(46, art.height * 2)), Image.NEAREST)
            out.paste(art, (x + (wide - 12 - art.width) // 2, y + 25 + (46 - art.height) // 2), art)
    out.save(PNG / "sheet.png")


if __name__ == "__main__":
    build()
    sheet()
    print("wrote", len(list(MEDIA.glob("Codex-*.tga"))), "textures")
