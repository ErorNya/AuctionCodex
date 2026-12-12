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

The layers of the web model's window surface and controls, in their own colours (not tinted), each a
CSS layer of studio/addon/sketches/auction_codex_web.html drawn as the browser draws it:

    Codex-window-light.tga  the window's light: violet glows at the top left and the bottom right, the
                            lit top edge, the inner top highlight and the inner shade (sliced 20 px)
    Codex-hatch.tga         the fine 135 degree hatch, tiled
    Codex-shadow.tga        the window's drop shadow, 0 20px 60px (sliced 48 px)
    Codex-btn.tga           a button's fill, #222 to #1c1c1c top to bottom, 7 px cut (sliced 8 px)
    Codex-btn-primary.tga   the primary button's fill, #5d55d6 to #5149c8
    Codex-orb.tga           a tile's corner glow, a white disc fading out at 70%
    Codex-tooltip-rule.tga  the item tooltip's rules: a thin pale-gold line fading out at both ends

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


def rgba(hexcode, alpha=1.0):
    h = hexcode.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), int(round(alpha * 255)))


def over(base, color, mask):
    """Paints `color` (r, g, b) on `base` through `mask` (L, 0-255 as the colour's alpha)."""
    layer = Image.new("RGBA", base.size, color + (0,))
    layer.putalpha(mask)
    return Image.alpha_composite(base, layer)


def radial(size, cx, cy, rx, ry, peak, stop=0.7):
    """A radial-gradient(rx ry at cx cy, colour peak, transparent stop) as a mask."""
    import numpy as np

    w, h = size
    ys, xs = np.mgrid[0:h, 0:w].astype("float64")
    d = np.sqrt(((xs + 0.5 - cx) / rx) ** 2 + ((ys + 0.5 - cy) / ry) ** 2)
    a = np.clip(1 - d / stop, 0, 1) * peak * 255
    return Image.fromarray(a.astype("uint8"))


def window_light():
    import numpy as np

    w, h = 512, 256
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    accent, accent2 = rgba("#7775ff")[:3], rgba("#a5a3ff")[:3]
    # radial-gradient(60% 40% at 8% 0%, accent 10%, transparent 70%)
    img = over(img, accent, radial((w, h), 0.08 * w, 0, 0.6 * w, 0.4 * h, 0.10))
    # radial-gradient(55% 45% at 100% 100%, accent2 7%, transparent 70%)
    img = over(img, accent2, radial((w, h), w, h, 0.55 * w, 0.45 * h, 0.07))
    # inset 0 0 80px rgba(0,0,0,.25): the shade grows towards every edge
    ys, xs = np.mgrid[0:h, 0:w].astype("float64")
    edge = np.minimum(np.minimum(xs, w - 1 - xs), np.minimum(ys, h - 1 - ys))
    shade = np.clip(1 - edge / 40.0, 0, 1) ** 2 * 0.25 * 255
    img = over(img, (0, 0, 0), Image.fromarray(shade.astype("uint8")))
    # inset 0 1px 0 rgba(255,255,255,.04): the highlight under the top edge
    top = Image.new("L", (w, h), 0)
    ImageDraw.Draw(top).line([(0, 1), (w, 1)], fill=int(0.04 * 255))
    img = over(img, (255, 255, 255), top)
    # linear-gradient(90deg, transparent 4%, accent 60% at 30%, transparent 75%) top/100% 1px
    line = np.zeros((h, w))
    t = (np.arange(w) + 0.5) / w
    ramp = np.where(t < 0.3, np.clip((t - 0.04) / 0.26, 0, 1), np.clip((0.75 - t) / 0.45, 0, 1))
    line[0, :] = ramp * 0.6 * 255
    img = over(img, accent, Image.fromarray(line.astype("uint8")))
    # cut to the window's shape, as the fill under it
    mask = shape(FRAME, FRAME_CUT).resize((FRAME, FRAME))
    full = Image.new("L", (w, h), 255)
    m = FRAME_CUT + 2
    full.paste(mask.crop((0, 0, m, m)), (0, 0))
    full.paste(mask.crop((FRAME - m, FRAME - m, FRAME, FRAME)), (w - m, h - m))
    a = Image.fromarray((np.asarray(img.split()[3], "float64") * np.asarray(full, "float64") / 255).astype("uint8"))
    img.putalpha(a)
    return img


def hatch():
    """repeating-linear-gradient(135deg, white 0 1px, transparent 1px 10px), white for SetVertexColor."""
    side = 16
    big = Image.new("L", (side * S, side * S), 0)
    d = ImageDraw.Draw(big)
    for k in range(-2, 3):
        o = k * side * S
        d.line([(o, side * S), (o + side * S, 0)], fill=255, width=S)
    return white(big.resize((side, side), Image.LANCZOS))


def shadow():
    side, pad = 128, 48
    big = Image.new("L", (side, side), 0)
    ImageDraw.Draw(big).rectangle([pad, pad, side - pad - 1, side - pad - 1], fill=255)
    return Image.merge("RGBA", (*Image.new("RGB", (side, side), (0, 0, 0)).split(), big.filter(ImageFilter.GaussianBlur(20))))


def fill(top, bottom):
    import numpy as np

    a, b = np.array(rgba(top)[:3], "float64"), np.array(rgba(bottom)[:3], "float64")
    t = ((np.arange(SIDE) + 0.5) / SIDE)[:, None, None]
    rgb = np.broadcast_to(a + (b - a) * t, (SIDE, SIDE, 3)).round().astype("uint8")
    img = Image.fromarray(np.ascontiguousarray(rgb)).convert("RGBA")
    img.putalpha(shape(SIDE, CUT))
    return img


def orb():
    return white(radial((64, 64), 32, 32, 32, 32, 1.0))


def tooltip_rule():
    # The tooltip's rule of the 10 December build: a 1 px pale-gold line on a 64x2 strip, fading in
    # over the first and last eighth, at 65% (Codex-tooltip-rule.tga).
    img = Image.new("RGBA", (64, 2), (0, 0, 0, 0))
    for x in range(64):
        edge = min(x, 63 - x)
        a = 0 if edge == 0 else round(165 * min(1.0, edge / 8) ** 0.6)
        img.putpixel((x, 0), (217, 201, 145, a))
    return img


def main():
    tga(white(shape(SIDE, CUT)), MEDIA / "Codex-round.tga")
    tga(white(shape(SIDE, CUT, width=1)), MEDIA / "Codex-ring.tga")
    tga(white(shape(FRAME, FRAME_CUT)), MEDIA / "Codex-frame.tga")
    tga(white(shape(FRAME, FRAME_CUT, width=1)), MEDIA / "Codex-frame-ring.tga")
    tga(white(lit(FRAME, FRAME_CUT, 2)), MEDIA / "Codex-frame-lit.tga")
    tga(white(glow()), MEDIA / "Codex-glow.tga")
    tga(window_light(), MEDIA / "Codex-window-light.tga")
    tga(hatch(), MEDIA / "Codex-hatch.tga")
    tga(shadow(), MEDIA / "Codex-shadow.tga")
    tga(fill("#222222", "#1c1c1c"), MEDIA / "Codex-btn.tga")
    tga(fill("#5d55d6", "#5149c8"), MEDIA / "Codex-btn-primary.tga")
    tga(orb(), MEDIA / "Codex-orb.tga")
    tga(tooltip_rule(), MEDIA / "Codex-tooltip-rule.tga")
    print("wrote the kit and the window layers to", MEDIA)


if __name__ == "__main__":
    main()
