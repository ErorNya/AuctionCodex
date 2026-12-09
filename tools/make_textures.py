"""Draws the Auction Codex textures: the rounded, glossy blocks of the concept (buttons, menu boxes,
fields, tiles, the window and its panels). The game cannot round a flat colour, so every block that has
a rounded edge is a picture; UITheme.lua cuts it in three (or nine) pieces and stretches the middle.

    python tools/make_textures.py        writes AuctionCodex/Media/Codex-*.tga and tools/mockup/png/*.png

The PNG files are the same pictures for the mock-up and for looking at; the TGA files are what the game
reads (32-bit, alpha, origin top left). Every picture is drawn four times larger and shrunk, so its
edges are smooth.
"""

import pathlib
import struct

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
MEDIA = ROOT / "AuctionCodex" / "Media"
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


GOLD = rgb("#ecd88f")  # the concept's Deals edge, brighter than the old #d9c991
C3 = (64, 32)  # the canvas of a three-piece block: 8 pixels at each end, the middle stretches
C9 = (64, 64)


SOURCE = ROOT / "tools" / "mockup" / "source"


def _keep(values, height):
    """`values` (one per row of a crop) cut to `height`: rows go from the flat middle, so the rims stay."""
    if len(values) <= height:
        return values + [values[-1]] * (height - len(values))
    return values[: height // 2] + values[len(values) - (height - height // 2) :]


def _lum(c):
    return 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]


def from_concept(name, height, radius=4, shade=1.0, rim=None, depth=2):
    """A three-piece block rebuilt from a crop of the concept itself (tools/mockup/source, the crops the
    concept mock-up was matched against, with their text painted out). Only two things are read from the
    crop: its vertical profile (the median of each row, so no trace of a label is left; the top rows are
    the top rim and gloss, the bottom rows the bottom rim) and its outermost `depth` columns on each side
    (the side rims). The block is then drawn from those alone, so the stretched middle and the ends are
    the same colour: cutting the crop's own 8 pixel ends left a visible step where the concept darkens
    towards its edges. The last row of every crop is the window behind the block and is dropped."""
    with Image.open(SOURCE / f"{name}.png") as source:
        crop = source.convert("RGB")
    w, h = crop.size
    h -= 1
    profile = []
    for y in range(h):
        row = sorted(crop.crop((10, y, w - 10, y + 1)).getdata())
        profile.append(row[len(row) // 2])
    mid = h // 2

    def rim_x(xs):
        return max(xs, key=lambda x: _lum(crop.getpixel((x, mid))))

    lx, rx = rim_x(range(0, 3)), rim_x(range(w - 3, w))
    left = [[crop.getpixel((lx + d, y)) for y in range(h)] for d in range(depth)]
    right = [[crop.getpixel((rx - d, y)) for y in range(h)] for d in range(depth)]
    sides = [[tuple((a[i] + b[i]) // 2 for i in range(3)) for a, b in zip(lc, rc)] for lc, rc in zip(left, right)]
    profile = _keep(profile, height)
    sides = [_keep(col, height) for col in sides]
    if rim:
        # The concept's gold edge is two pixels: the rim, and half of it inside.
        def half(c):
            return tuple((x + y) // 2 for x, y in zip(rim, c))

        profile[1], profile[-2] = half(profile[1]), half(profile[-2])
        profile[0] = profile[-1] = rim
        if len(sides) > 1:
            sides[1] = [half(c) for c in sides[1]]
        sides[0] = [rim] * height
    wide = 64
    r = float(radius)
    cw, ch = wide * S, 32 * S
    img = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    px = img.load()
    for sy in range(height * S):
        fy = (sy + 0.5) / S
        y = min(int(fy), height - 1)
        for sx in range(cw):
            fx = (sx + 0.5) / S
            # Distance in from the rounded edge, and whether a side or the top/bottom is nearest.
            cx = min(max(fx, r), wide - r)
            cy = min(max(fy, r), height - r)
            if cx != fx and cy != fy:
                d = r - ((fx - cx) ** 2 + (fy - cy) ** 2) ** 0.5
                near_side = abs(fx - cx) > abs(fy - cy)
            else:
                dx, dy = min(fx, wide - fx), min(fy, height - fy)
                d, near_side = min(dx, dy), dx < dy
            if d <= 0:
                continue
            k = int(d)
            if near_side and k < depth:
                c = sides[k][y]
            elif k < depth and not near_side:
                c = profile[k] if fy < height / 2 else profile[height - 1 - k]
            else:
                c = profile[y]
            px[sx, sy] = tuple(round(v * shade) for v in c) + (255,)
    return img.convert("RGBa").resize(C3, Image.LANCZOS).convert("RGBA")


def th(height=20, radius=4):
    """A column header: a tile with rounded top corners and an open bottom, as each column of the
    concept's table has. The block is drawn taller than the texture shows, so its bottom is cut off."""
    tile = block((64, 32), (64, height + 8), radius, rgb("#121212"), rgb("#0a0a0a"), rgb("#2c2c2c"),
                 inner=(255, 255, 255, 7), gloss=0.03, vignette=0.15)
    clear = Image.new("RGBA", (64, 32 - height), (0, 0, 0, 0))
    tile.paste(clear, (0, height))
    return tile


def window_art():
    """The window, nine pieces of 16 pixels: as the concept draws it, a metal rim that is bright along the
    top and bottom and dimmer down the sides, a dark line either side of it, the corners rounded except
    the bottom right one, which is cut on a slant."""
    n = C9[0] * S
    r, edge = 8 * S, 1 * S

    def outline(inset):
        a, b = inset, n - 1 - inset
        img = Image.new("L", (n, n), 0)
        d = ImageDraw.Draw(img)
        d.rounded_rectangle([a, a, b, b], max(r - inset, 1), fill=255)
        # The cut corner: from 14 pixels left of the corner along the bottom to 8 up the side.
        d.polygon([(b - 14 * S + inset * 0.6, b + 1), (b + 1, b + 1), (b + 1, b - 8 * S + inset * 0.6)], fill=0)
        return img

    outer, rim_in, body_in = outline(0), outline(edge), outline(edge + round(1.5 * S))
    inner_line = outline(edge + round(2.5 * S))
    art = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    art.paste((4, 5, 7, 255), (0, 0), outer)  # the dark line outside the rim
    # The rim: bright where it runs across (top and bottom), dimmer where it runs down (the sides).
    rim = Image.new("RGB", (n, n))
    px = rim.load()
    bright, dim = rgb("#a9abae"), rgb("#55575a")
    for y in range(n):
        for x in range(n):
            dx, dy = min(x, n - 1 - x), min(y, n - 1 - y)
            t = dx / (dx + dy + 1)
            px[x, y] = tuple(round(dim[i] + (bright[i] - dim[i]) * t) for i in range(3))
    art.paste(rim, (0, 0), rim_in)
    art.paste((3, 4, 6), (0, 0), body_in)  # the dark line inside it
    body = gradient(n, n, rgb("#1d1e20"), rgb("#131415"))
    art.paste(body, (0, 0), inner_line)
    shade = inner_line.filter(ImageFilter.GaussianBlur(2 * S))
    edge_dark = ImageChops.multiply(ImageChops.invert(shade), inner_line).point(lambda v: int(v * 0.22))
    art = Image.alpha_composite(art, Image.merge("RGBA", (*Image.new("RGB", (n, n), (0, 0, 0)).split(), edge_dark)))
    return art.convert("RGBa").resize(C9, Image.LANCZOS).convert("RGBA")


def build():
    # Buttons, 22 high: the concept's own buttons.
    save("btn-gray", from_concept("btn-gray", 22))
    save("btn-red", from_concept("btn-red", 22))
    save("btn-blue", from_concept("btn-blue", 22))
    # Disabled: the same faces a little darker, so the caption stays readable and Buy stays blue.
    save("btn-off", from_concept("btn-gray", 22, shade=0.8))
    save("btn-blue-off", from_concept("btn-blue", 22, shade=0.6))
    save("btn-light", _white(C3, (64, 22), 4, 0.1))
    pressed = _white(C3, (64, 22), 4, 0.32)
    pressed = Image.merge("RGBA", (*Image.new("RGB", C3).split(), pressed.getchannel("A")))
    save("btn-pressed", pressed)
    # Menu boxes, 21 high: the concept's top and sub entries and its selected entry (gold rim).
    save("nav-top", from_concept("nav-top", 21))
    save("nav-sub", from_concept("nav-sub", 21))
    save("nav-top-sel", from_concept("nav-top", 21, shade=0.6, rim=GOLD))
    save("nav-sub-sel", from_concept("nav-sel", 21))
    save("nav-light", _white(C3, (64, 21), 4, 0.08))
    # Tabs, 21 high, are menu boxes too.
    save("tab-idle", from_concept("nav-top", 21))
    save("tab-active", from_concept("nav-sel", 21))
    # Fields: the edit box (the concept's), the status line, a table header tile.
    save("field", from_concept("field", 24, radius=4))
    save("field-focus", from_concept("field", 24, radius=4, rim=GOLD))
    save("status", block(C3, (64, 31), 4, rgb("#1a1a18"), rgb("#121211"), rgb("#2c2c2a"), inner=(255, 255, 255, 12), gloss=0, vignette=0.2))
    save("tile", th())
    save("money", block(C3, (64, 22), 4, rgb("#050606"), rgb("#0a0b0b"), rgb("#2a2a2a"), gloss=0, vignette=0.3))
    # The window and a panel, nine pieces: 16 pixels at each corner (6 for a panel).
    save("window", window_art())
    save("wordmark", wordmark())
    save("panel", block((32, 32), (32, 32), 5, rgb("#171718"), rgb("#121213"), rgb("#2c2c2d"), gloss=0, vignette=0.42))
    build_details()


def glyph(size, draw):
    """Draw transparent icon art at the same supersampling as the window slices."""
    img = Image.new("RGBA", (size[0] * S, size[1] * S))
    draw(ImageDraw.Draw(img))
    return img.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def stroke(draw, points, color, width=1):
    draw.line([(round(x * S), round(y * S)) for x, y in points], fill=color, width=round(width * S))


def build_details():
    # The concept's header line, in pieces the window stretches between: it runs low from the left
    # edge, steps up once (fracture-step), runs a long way brightening (fracture-run), turns blue and
    # steps up again in red (fracture-header), and fades out to the right (fracture-run, mirrored).
    # Each stroke has a dark edge under it, as the concept's line has, so it reads as a groove.
    def step_up(d):
        stroke(d, [(0, 12.5), (2, 12.5), (12, 6.5), (16, 6.5)], (0, 0, 0, 170))
        stroke(d, [(0, 11.5), (2, 11.5), (12, 5.5), (16, 5.5)], "#6f7072")

    def header_break(d):
        stroke(d, [(0, 11.5), (22, 11.5)], (70, 96, 255, 70), 4)
        stroke(d, [(22, 11.5), (32, 5.5), (40, 5.5)], (255, 70, 50, 70), 4)
        stroke(d, [(0, 12.5), (22, 12.5), (32, 6.5), (64, 6.5)], (0, 0, 0, 170))
        stroke(d, [(0, 11.5), (22, 11.5)], "#5b6dff", 2)
        stroke(d, [(22, 11.5), (32, 5.5), (40, 5.5)], "#ff3b28", 1.6)
        stroke(d, [(40, 5.5), (64, 5.5)], "#b4b4b6")

    def run(size):
        img = Image.new("RGBA", size)
        px = img.load()
        lo, hi = rgb("#3c3c3e"), rgb("#b4b4b6")
        for x in range(size[0]):
            k = (x / (size[0] - 1)) ** 1.6
            px[x, 1] = tuple(round(lo[i] + (hi[i] - lo[i]) * k) for i in range(3)) + (255,)
            px[x, 2] = (0, 0, 0, 170)
        return img

    def footer_break(d):
        # The concept's notch under the bottom rim, before the cut corner: a blue wedge falling to a
        # point and a red one rising back, on a soft glow of their own colours.
        def poly(points, colour):
            d.polygon([(round(x * S), round(y * S)) for x, y in points], fill=colour)

        poly([(19, 3.5), (31, 3.5), (30, 9), (18, 4.5)], (70, 90, 255, 70))
        poly([(29, 3.5), (42, 3.5), (43, 4.5), (31, 9)], (255, 60, 40, 70))
        poly([(20, 4), (31, 4), (30.5, 8)], "#4f63ff")
        poly([(29.5, 4), (41, 4), (30.5, 8)], "#ff3d2a")
        stroke(d, [(21, 4.6), (30.5, 7.6)], (190, 200, 255, 160), 0.8)

    save("fracture-step", glyph((16, 16), step_up))
    save("fracture-header", glyph((64, 16), header_break))
    save("fracture-run", run((64, 4)))
    save("fracture-footer", glyph((64, 16), footer_break))

    def cross(d):
        stroke(d, [(2.5, 2.5), (13.5, 13.5)], "#f6f4ee", 2.1)
        stroke(d, [(13.5, 2.5), (2.5, 13.5)], "#f6f4ee", 2.1)

    save("control-close", glyph((16, 16), cross))

    def minus(d):
        stroke(d, [(2.5, 8), (13.5, 8)], "#f6f4ee", 2.1)

    save("control-min", glyph((16, 16), minus))
    save("check-box", block((16, 16), (16, 16), 3, rgb("#1c1c1e"), rgb("#0e0e10"), rgb("#66676d"), gloss=0.08))

    def check(d):
        stroke(d, [(3.5, 8), (6.6, 11), (12.5, 4.5)], "#7788ff", 1.7)

    save("check-mark", glyph((16, 16), check))
    save("scroll-track", block((8, 32), (8, 32), 3, rgb("#0b0b0c"), rgb("#0e0e0f"), rgb("#222224"), gloss=0, vignette=0))
    # The sides carry the bevel. The track and thumb use vertical 8 px caps.
    thumb = block((8, 32), (8, 32), 4, rgb("#67696c"), rgb("#505256"), rgb("#8b8d90"), gloss=0, vignette=0.18)
    save("scroll-thumb", thumb)

    def arrow(d):
        d.polygon([(3 * S, 10.5 * S), (8 * S, 4.5 * S), (13 * S, 10.5 * S)], fill="#f6f4ee")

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


def _tracked(d, x, y, text, font, track, fill, weight=0):
    """Draws `text` letter by letter with `track` pixels between letters, each letter thickened by
    `weight` pixels on every side; returns the end x."""
    for ch in text:
        d.text((x + weight, y), ch, font=font, fill=fill, stroke_width=weight, stroke_fill=fill)
        x += font.getlength(ch) + 2 * weight + track
    return x - track


def _tracked_width(text, font, track, weight=0):
    return sum(font.getlength(ch) + 2 * weight for ch in text) + track * (len(text) - 1)


def wordmark():
    """AUCTION CODEX in Segoe UI Bold (AUCTION bone white, CODEX blue) with the spaced THE CODE OF VALUE
    under it, drawn at 4x and shrunk to a crisp 1024 x 256 picture. The game shows it at 181-258 pixels
    wide, so it is always shrunk, never blown up. The layout is the concept lockup's
    (tools/mockup/source/wordmark.png, 256 x 64) scaled four times: the capitals fill rows 3-24, the
    tagline rows 34-42 and ends at x 186, which UITheme's header line relies on."""
    k = 4 * S
    size = (256 * k, 64 * k)
    fonts = pathlib.Path("C:/Windows/Fonts")
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    left = 5 * k
    # The capitals: pick the size whose cap height is 21 crop pixels, then fit the width to 244. The
    # concept's letters are heavier than Segoe UI Bold, so each is thickened by 0.55 crop pixels.
    big = ImageFont.truetype(str(fonts / "segoeuib.ttf"), 100)
    cap = big.getbbox("H")[3] - big.getbbox("H")[1]
    weight = round(0.55 * k)
    px = int(100 * (21 * k - 2 * weight) / cap)
    track = 0.0
    while True:
        big = ImageFont.truetype(str(fonts / "segoeuib.ttf"), px)
        t = px * track
        space = big.getlength(" ") * 1.0
        total = _tracked_width("AUCTION", big, t, weight) + space + _tracked_width("CODEX", big, t, weight)
        if total <= 244 * k - left:
            break
        px -= 4
    top = big.getbbox("H")[1]
    y = 3.5 * k - top + weight
    mask_w = Image.new("L", size, 0)
    x = _tracked(ImageDraw.Draw(mask_w), left, y, "AUCTION", big, t, 255, weight)
    mask_b = Image.new("L", size, 0)
    _tracked(ImageDraw.Draw(mask_b), x + space, y, "CODEX", big, t, 255, weight)
    # The tagline: Segoe UI Semibold, lighter and dimmer than the wordmark, tracked out to end at x 186.
    semi = fonts / "seguisb.ttf" if (fonts / "seguisb.ttf").exists() else fonts / "segoeuib.ttf"
    tag = ImageFont.truetype(str(semi), 10)
    cap = tag.getbbox("H")[3] - tag.getbbox("H")[1]
    tag = ImageFont.truetype(str(semi), int(10 * 8 * k / cap))
    line = "THE CODE OF VALUE"
    tw = round(0.05 * k)
    letters = sum(tag.getlength(ch) + 2 * tw for ch in line)
    tt = (186 * k - left - letters) / (len(line) - 1)
    mask_t = Image.new("L", size, 0)
    _tracked(ImageDraw.Draw(mask_t), left + 0.5 * k, 34.5 * k - tag.getbbox("H")[1], line, tag, tt, 255, tw)
    # A dark shadow a pixel under every letter, and a faint glow round the white, as in the concept.
    letters_all = ImageChops.lighter(ImageChops.lighter(mask_w, mask_b), mask_t)
    shadow = ImageChops.offset(letters_all, 0, round(1.2 * k)).filter(ImageFilter.GaussianBlur(1.2 * k))
    out = Image.alpha_composite(out, Image.merge("RGBA", (*Image.new("RGB", size, (0, 0, 0)).split(), shadow.point(lambda v: int(v * 0.85)))))
    glow = mask_w.filter(ImageFilter.GaussianBlur(2.5 * k)).point(lambda v: int(v * 0.16))
    out = Image.alpha_composite(out, Image.merge("RGBA", (*Image.new("RGB", size, (255, 255, 255)).split(), glow)))
    for mask, top_c, bottom_c in (
        (mask_w, rgb("#fcfbf8"), rgb("#e2ded4")),
        (mask_b, rgb("#506efd"), rgb("#2c48d2")),
        (mask_t, rgb("#d8d8d8"), rgb("#b4b4b4")),
    ):
        box = mask.getbbox()
        fill = Image.new("RGB", size, top_c)
        if box:
            fill.paste(gradient(size[0], box[3] - box[1], top_c, bottom_c), (0, box[1]))
        out = Image.alpha_composite(out, Image.merge("RGBA", (*fill.split(), mask)))
    return out.convert("RGBa").resize((1024, 256), Image.LANCZOS).convert("RGBA")


def wordmark_drawn():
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
