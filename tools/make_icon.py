"""Draws the Auction Codex icon (AuctionCodex/Media/Logo.tga) shown in the game's AddOns list, the
minimap and the window headers.

An ink-black rounded square with a blue "C" cut by one thin bone-coloured fracture line, the mark of
the concept (Codex Fracture). The image is drawn with plain Python (no image library): 64 x 64
pixels, 32-bit TGA with alpha, which the game reads as is.

    python tools/make_icon.py
"""

import math
import pathlib
import struct

SIZE = 64
SAMPLES = 4  # anti-aliasing: 4 x 4 samples per pixel
OUT = pathlib.Path(__file__).resolve().parent.parent / "AuctionCodex" / "Media" / "Logo.tga"

INK = (13, 13, 13)
EDGE = (56, 56, 60)
BLUE = (82, 100, 255)
BLUE_DEEP = (41, 36, 235)
BONE = (233, 231, 223)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def rounded(x, y, half=0.94, radius=0.3):
    """Distance outside the rounded square (negative inside), x and y in -1..1."""
    qx, qy = abs(x) - (half - radius), abs(y) - (half - radius)
    outside = math.hypot(max(qx, 0), max(qy, 0))
    return outside + min(max(qx, qy), 0) - radius


def colour(x, y):
    d = rounded(x, y)
    if d > 0:
        return None
    face = INK
    if d > -0.045:
        face = EDGE
    r = math.hypot(x, y)
    angle = math.degrees(math.atan2(y, x))
    # The "C": a ring open to the right, its two ends cut straight.
    if 0.40 <= r <= 0.64 and abs(angle) > 42:
        base = mix(BLUE_DEEP, BLUE, max(0.0, min(1.0, 0.5 - (x + y) * 0.6)))
        # The fracture: a thin line from the lower left to the upper right through the ring; the
        # lower part of the "C" sits a little lower than the upper one, as if it had slipped.
        line = abs((x - 0.05) * 0.8 + (y + 0.05) * 0.8)
        if line < 0.035:
            return BONE
        return base
    # The fracture line goes on over the plate, thinner and dimmer.
    line = abs((x - 0.05) * 0.8 + (y + 0.05) * 0.8)
    if line < 0.02 and r < 0.8:
        return mix(face, BONE, 0.45)
    return face


def pixel(px, py):
    total = [0.0, 0.0, 0.0]
    covered = 0
    for sy in range(SAMPLES):
        for sx in range(SAMPLES):
            x = ((px + (sx + 0.5) / SAMPLES) / SIZE) * 2 - 1
            y = ((py + (sy + 0.5) / SAMPLES) / SIZE) * 2 - 1
            c = colour(x, y)
            if c:
                covered += 1
                for i in range(3):
                    total[i] += c[i]
    if covered == 0:
        return 0, 0, 0, 0
    alpha = covered / (SAMPLES * SAMPLES)
    return tuple(int(round(c / covered)) for c in total) + (int(round(alpha * 255)),)


def main():
    rows = []
    for py in range(SIZE):
        rows.append([pixel(px, py) for px in range(SIZE)])
    # TGA type 2 (uncompressed true colour), 32 bits, origin top left (descriptor bit 5), 8 alpha bits.
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28)
    data = bytearray()
    for row in rows:
        for r, g, b, a in row:
            data += bytes((b, g, r, a))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_bytes(header + bytes(data))
    print(f"wrote {OUT} ({len(header) + len(data)} bytes)")


if __name__ == "__main__":
    main()
