"""Draws the shapes every Auction Codex surface is cut from. The game cannot cut a corner off a flat
colour, so each block (window, panel, button, field, menu entry, tooltip) is one of these, white, sliced
by the client (SetTextureSliceMargins) and tinted with SetVertexColor. The corners are the site's
Terminal cut: the top left and bottom right corners cut off at 45 degrees, the other two square.

    Codex-round.tga       a filled square with 7 px cut corners (cards, buttons, fields)
    Codex-ring.tga        its 1 px outline
    Codex-frame.tga       a filled square with 18 px cut corners (the windows)
    Codex-frame-ring.tga  its 1 px outline
    Codex-frame-lit.tga   only the two cut edges, 2 px, tinted the accent: the windows' lit corners
    Codex-glow.tga        a soft horizontal line with a bright core

    python tools/make_kit.py      writes them to AuctionCodex/Media (32-bit TGA, alpha, origin top left)

The icons are tools/icons/render.mjs; the emblem is Media/Logo.tga.
"""

import pathlib
import struct

from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
MEDIA = ROOT / "AuctionCodex" / "Media"
S = 8  # drawn this many times larger, then shrunk, for smooth edges
SIDE, CUT = 32, 7  # cards, buttons and fields: sliced 8 px in UITheme.lua
FRAME, FRAME_CUT = 64, 18  # windows: sliced 20 px


def tga(img, path):
    img = img.convert("RGBA")
    w, h = img.size
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 0x28)
    r, g, b, a = img.split()
    path.write_bytes(header + Image.merge("RGBA", (b, g, r, a)).tobytes())


def white(mask):
    return Image.merge("RGBA", (*Image.new("RGB", mask.size, (255, 255, 255)).split(), mask))


def cut(side, corner, inset=0.0):
    """The cut square's outline as points, `inset` pixels in, scaled up S times."""
    a, b, c = inset * S, (side - inset) * S - 1, corner * S
    return [(a + c, a), (b, a), (b, b - c), (b - c, b), (a, b), (a, a + c)]


def shape(side, corner, width=None):
    big = Image.new("L", (side * S, side * S), 0)
    d = ImageDraw.Draw(big)
    points = cut(side, corner, 0 if width is None else width / 2)
    if width is None:
        d.polygon(points, fill=255)
    else:
        d.line(points + points[:1], fill=255, width=int(width * S), joint="curve")
    return big.resize((side, side), Image.LANCZOS)


def lit(side, corner, width):
    """Only the two cut edges of the outline."""
    big = Image.new("L", (side * S, side * S), 0)
    d = ImageDraw.Draw(big)
    p = cut(side, corner, width / 2)
    d.line([p[5], p[0]], fill=255, width=int(width * S))
    d.line([p[2], p[3]], fill=255, width=int(width * S))
    return big.resize((side, side), Image.LANCZOS)


def glow():
    w, h = 64, 16
    big = Image.new("L", (w, h * S), 0)
    d = ImageDraw.Draw(big)
    d.rectangle([0, h * S // 2 - 3 * S, w, h * S // 2 + 3 * S], fill=110)
    halo = big.filter(ImageFilter.GaussianBlur(2.5 * S))
    ImageDraw.Draw(halo).rectangle([0, h * S // 2 - S // 2, w, h * S // 2 + S // 2], fill=255)
    return halo.resize((w, h), Image.LANCZOS)


def main():
    tga(white(shape(SIDE, CUT)), MEDIA / "Codex-round.tga")
    tga(white(shape(SIDE, CUT, width=1)), MEDIA / "Codex-ring.tga")
    tga(white(shape(FRAME, FRAME_CUT)), MEDIA / "Codex-frame.tga")
    tga(white(shape(FRAME, FRAME_CUT, width=1)), MEDIA / "Codex-frame-ring.tga")
    tga(white(lit(FRAME, FRAME_CUT, 2)), MEDIA / "Codex-frame-lit.tga")
    tga(white(glow()), MEDIA / "Codex-glow.tga")
    print("wrote Codex-round, Codex-ring, Codex-frame, Codex-frame-ring, Codex-frame-lit, Codex-glow")


if __name__ == "__main__":
    main()
