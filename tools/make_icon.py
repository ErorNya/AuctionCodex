"""Draws the Auction Codex emblem (AuctionCodex/Media/Logo.tga) shown in the game's AddOns list, the
minimap button and simple mode.

The emblem: an octagonal frame, silver turning violet at the upper right; inside it a silver "A" with
no crossbar, its left leg reddening towards the foot; a violet bar under the "A" in place of the
crossbar; and a stepped price line, red to pink to violet, climbing from the lower left to the right
side of the frame. The inside of the frame is ink, so the emblem reads on any background.

Every shape is drawn in a 0..1 square, eight times larger than the result, and shrunk. The result is
128 x 128 pixels, a 32-bit TGA with alpha, origin top left, which the game reads as is.

    python tools/make_icon.py              writes AuctionCodex/Media/Logo.tga
    python tools/make_icon.py out.png 512  also writes a larger PNG to look at
"""

import pathlib
import struct
import sys

from PIL import Image, ImageChops, ImageDraw

SIZE = 128
S = 8  # supersampling
OUT = pathlib.Path(__file__).resolve().parent.parent / "AuctionCodex" / "Media" / "Logo.tga"

INK = (20, 20, 24)
SILVER = (214, 214, 220)
WHITE = (246, 246, 248)
SHADE = (88, 88, 96)
VIOLET = (118, 60, 255)
VIOLET_DARK = (70, 34, 160)
PINK = (222, 70, 170)
RED = (238, 66, 76)

# Every point below is measured on the emblem as drawn in the concept, in the frame's own box: u from
# the frame's left edge (0) to its right edge (1), v from its top (0) to its bottom (1).
PAD = 0.03
CUT = 0.17  # the cut corners of the octagon
FRAME = 0.016  # line width of the frame
LINE_WIDTH = 0.017  # line width of the price line
OCTAGON = [(CUT, 0), (1 - CUT, 0), (1, CUT), (1, 1 - CUT), (1 - CUT, 1), (CUT, 1), (0, 1 - CUT), (0, CUT)]

# The "A": two legs from one apex, no crossbar. The left leg ends at the price line.
APEX, INNER_APEX = (0.502, 0.169), (0.502, 0.370)
FOOT_L, INNER_FOOT_L = (0.118, 0.823), (0.232, 0.823)
FOOT_R, INNER_FOOT_R = (0.886, 0.823), (0.772, 0.823)
# The bar under the "A", in place of the crossbar, violet darkening to the right under the right leg.
BAR = [(0.474, 0.702), (0.726, 0.702), (0.766, 0.806), (0.424, 0.806)]
# The stepped price line, from the left side of the frame to its right side.
LINE = [
    (0.0, 0.805),
    (0.137, 0.684),
    (0.304, 0.668),
    (0.398, 0.546),
    (0.545, 0.526),
    (0.659, 0.366),
    (0.786, 0.342),
    (0.886, 0.245),
    (1.0, 0.236),
]


def at(u, v):
    """A point of the frame's box in the 0..1 canvas."""
    return PAD + u * (1 - 2 * PAD), PAD + v * (1 - 2 * PAD)


def px(points, n):
    return [tuple(c * n for c in at(u, v)) for u, v in points]


def mask(n, draw):
    m = Image.new("L", (n, n), 0)
    draw(ImageDraw.Draw(m))
    return m


def field(n, colour):
    """An RGB image of n x n whose colour at (u, v) of the frame's box is colour(u, v); drawn coarse and
    enlarged."""
    step = 96
    img = Image.new("RGB", (step, step))
    data = []
    for i in range(step * step):
        x, y = (i % step + 0.5) / step, (i // step + 0.5) / step
        data.append(colour((x - PAD) / (1 - 2 * PAD), (y - PAD) / (1 - 2 * PAD)))
    img.putdata(data)
    return img.resize((n, n), Image.BILINEAR)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def ramp(stops, t):
    t = max(0.0, min(1.0, t))
    for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
        if t <= t1:
            return mix(c0, c1, (t - t0) / (t1 - t0) if t1 > t0 else 0)
    return stops[-1][1]


def layer(base, colours, shape):
    base.paste(colours, (0, 0), shape)


def draw(size):
    n = size * S
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    w = round(FRAME * n)

    # The ink plate inside the frame, so the emblem reads on any background.
    plate = mask(n, lambda d: d.polygon(px(OCTAGON, n), fill=255))
    layer(img, Image.new("RGB", (n, n), INK), plate)

    # The bar, under the right leg.
    bar = mask(n, lambda d: d.polygon(px(BAR, n), fill=255))
    layer(img, field(n, lambda u, v: ramp([(0, VIOLET), (0.45, VIOLET), (1, VIOLET_DARK)], (u - 0.43) / 0.32)), bar)

    # The left leg: white at the apex reddening downwards, cut off by the price line.
    above = [(0, -0.1)] + LINE + [(1, -0.1)]
    left = ImageChops.multiply(
        mask(n, lambda d: d.polygon(px([APEX, FOOT_L, INNER_FOOT_L, INNER_APEX], n), fill=255)),
        mask(n, lambda d: d.polygon(px(above, n), fill=255)),
    )
    layer(img, field(n, lambda u, v: ramp([(0, WHITE), (0.45, (240, 232, 234)), (0.68, (242, 150, 156)), (0.88, RED), (1, RED)], (v - 0.17) / 0.5)), left)

    # The right leg: white, shaded where the price line crosses it, light again at the foot.
    right = mask(n, lambda d: d.polygon(px([APEX, FOOT_R, INNER_FOOT_R, INNER_APEX], n), fill=255))
    shade = field(n, lambda u, v: ramp([(0, WHITE), (0.3, (232, 232, 236)), (0.42, SHADE), (0.62, (176, 176, 184)), (1, (232, 232, 236))], (v - 0.17) / 0.65))
    layer(img, shade, right)

    # The price line, red to pink to violet.
    line = mask(n, lambda d: d.line(px(LINE, n), fill=255, width=round(LINE_WIDTH * n), joint="curve"))
    layer(img, field(n, lambda u, v: ramp([(0, RED), (0.28, RED), (0.48, PINK), (0.68, VIOLET), (1, VIOLET)], u)), ImageChops.multiply(line, plate))

    # The frame: silver, violet along the top right.
    pts = px(OCTAGON, n)
    ring = mask(n, lambda d: d.line(pts + pts[:2], fill=255, width=w, joint="curve"))
    frame = field(n, lambda u, v: ramp([(0, WHITE), (0.55, SILVER), (0.64, (196, 190, 236)), (0.74, VIOLET), (1, VIOLET)], (u - v + 1) / 2))
    layer(img, frame, ring)

    return img.resize((size, size), Image.LANCZOS)


def write_tga(img, path):
    w, h = img.size
    # TGA type 2 (uncompressed true colour), 32 bits, origin top left (descriptor bit 5), 8 alpha bits.
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 0x28)
    data = bytearray()
    for r, g, b, a in img.getdata():
        data += bytes((b, g, r, a))
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(header + bytes(data))
    print(f"wrote {path} ({len(header) + len(data)} bytes)")


def main():
    write_tga(draw(SIZE), OUT)
    if len(sys.argv) > 1:
        big = int(sys.argv[2]) if len(sys.argv) > 2 else 512
        draw(big).save(sys.argv[1])
        print(f"wrote {sys.argv[1]}")


if __name__ == "__main__":
    main()
