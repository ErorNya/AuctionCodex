"""Draws the three shapes every Auction Codex surface is cut from. The game cannot round a flat colour,
so each rounded block (window, panel, button, field, menu entry, tooltip) is one of these, white, sliced
by the client (SetTextureSliceMargins) and tinted with SetVertexColor:

    Codex-round.tga   a filled rounded square, corner radius 6 px
    Codex-ring.tga    its 1 px outline
    Codex-glow.tga    a soft horizontal line with a bright core (the header and footer lines)

    python tools/make_kit.py      writes them to AuctionCodex/Media (32-bit TGA, alpha, origin top left)

The icons are tools/icons/render.mjs; the emblem is Media/Logo.tga.
"""

import pathlib
import struct

from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
MEDIA = ROOT / "AuctionCodex" / "Media"
S = 8  # drawn this many times larger, then shrunk, for smooth edges
SIDE, RADIUS = 32, 6


def tga(img, path):
    img = img.convert("RGBA")
    w, h = img.size
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 0x28)
    r, g, b, a = img.split()
    path.write_bytes(header + Image.merge("RGBA", (b, g, r, a)).tobytes())


def white(mask):
    return Image.merge("RGBA", (*Image.new("RGB", mask.size, (255, 255, 255)).split(), mask))


def rounded(inset=0.0, width=None):
    big = Image.new("L", (SIDE * S, SIDE * S), 0)
    d = ImageDraw.Draw(big)
    box = [inset * S, inset * S, (SIDE - inset) * S - 1, (SIDE - inset) * S - 1]
    if width is None:
        d.rounded_rectangle(box, RADIUS * S, fill=255)
    else:
        d.rounded_rectangle(box, RADIUS * S, outline=255, width=int(width * S))
    return big.resize((SIDE, SIDE), Image.LANCZOS)


def glow():
    w, h = 64, 16
    big = Image.new("L", (w, h * S), 0)
    d = ImageDraw.Draw(big)
    d.rectangle([0, h * S // 2 - 3 * S, w, h * S // 2 + 3 * S], fill=110)
    halo = big.filter(ImageFilter.GaussianBlur(2.5 * S))
    ImageDraw.Draw(halo).rectangle([0, h * S // 2 - S // 2, w, h * S // 2 + S // 2], fill=255)
    return halo.resize((w, h), Image.LANCZOS)


def main():
    tga(white(rounded()), MEDIA / "Codex-round.tga")
    tga(white(rounded(width=1)), MEDIA / "Codex-ring.tga")
    tga(white(glow()), MEDIA / "Codex-glow.tga")
    print("wrote Codex-round, Codex-ring, Codex-glow")


if __name__ == "__main__":
    main()
