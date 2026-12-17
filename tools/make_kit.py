"""Draws the shapes every Forever Flip surface is cut from. The game cannot cut a corner off a flat
colour, so each block (window, panel, button, field, menu entry, tooltip) is one of these, white, sliced
by the client (SetTextureSliceMargins) and tinted with SetVertexColor. The corners are the site's
Terminal cut: the top left and bottom right corners cut off at 45 degrees, the other two square.

    Codex-round.tga       a filled square with 7 px cut corners (cards, buttons, fields)
    Codex-ring.tga        its 1 px outline
    Codex-frame.tga       window gradient with 18 px cut corners
    Codex-frame-ring.tga  its 1 px outline
    Codex-frame-lit.tga   two diagonal accent masks at each of the window scales
    Codex-glow.tga        a soft horizontal line with a bright core

The layers of the web model's window surface and controls, in their own colours (not tinted), each a
CSS layer of studio/addon/sketches/forever_flip_web.html drawn as the browser draws it:

    Codex-window-light.tga  the window's light: violet glows at the top left and the bottom right, the
                            lit top edge, the inner top highlight and the inner shade (sliced 20 px)
    Codex-merchant-light.tga  the stock and offers gradients and filtered merchant card surfaces
    Codex-hatch.tga         the fine 135 degree hatch, tiled
    Codex-weave*.tga        prefiltered hatch and ambient light for the two fixed aspect ratios
    Codex-scan.tga          scan progress gradient and two tintable masks
    Codex-allocation.tga    Overview bar colours, profit ramp and empty track
    Codex-rules.tga         filtered card and table dividers at fractional row positions
    Codex-sides.tga         vertical panel strokes over the expert window gradients
    Codex-chip.tga          straight and cut ends of the page tabs at fractional positions
    Codex-toolbar.tga       button surfaces, selection gradients, panel edges and header emblems
    Codex-search.tga        Search and posting fields, blank button surfaces and warning edges
    Codex-simple-controls.tga  Simple window's tab strip and button gradients
    Codex-item-ring.tga     item border and inset shading over the client texture
    Codex-switch.tga        Settings switches, slider rails, shortcut keycaps and selectors
    Codex-shadow.tga        the window's drop shadow, 0 20px 60px (sliced 48 px)
    Codex-btn.tga           a button's fill, #222 to #1c1c1c top to bottom, 7 px cut (sliced 8 px)
    Codex-btn-primary.tga   the primary button's fill, #5d55d6 to #5149c8
    Codex-orb.tga           tile corner glows, icon wells and a tintable fallback
    Codex-tooltip-rule.tga  the item tooltip's rules: a thin pale-gold line fading out at both ends

    python tools/make_kit.py      writes them to ForeverFlip/Media (32-bit TGA, alpha, origin top left)

Run node tools/icons/render.mjs first when rebuilding from scratch or changing emblem.svg.
The header uses its Codex-emblem.tga output.
"""

import pathlib
import struct
import numpy as np

from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
MEDIA = ROOT / "ForeverFlip" / "Media"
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


def clip_ring():
    """Clip the four straight CSS borders after painting the card or button.

    A polygon clip cuts through the rectangular border without adding an
    extra diagonal stroke at the two open ends.
    """
    border = Image.new("L", (SIDE, SIDE), 0)
    ImageDraw.Draw(border).rectangle((0, 0, SIDE - 1, SIDE - 1), outline=255)
    return Image.composite(shape(SIDE, CUT), Image.new("L", border.size), border)


def lit():
    """Accent-tinted diagonal stops, under the window's 80 px inset shadow."""
    sheet = Image.new("L", (64, 64))
    shadow = Image.new("L", (384, 384), 255)
    shadow.paste(0, (129, 129, 384, 384))
    shade = np.asarray(shadow.filter(ImageFilter.GaussianBlur(40)))[128:168, 128:168]
    light = 1 - np.floor(.25 * shade) / 256
    y, x = np.ogrid[:40, :40]
    within = (x > 0) & (y > 0) & (x <= FRAME_CUT) & (y <= FRAME_CUT)
    position = (x + y - 1) / (2 * FRAME_CUT)
    for lower in (False, True):
        # CSS gradient stops include the start but exclude the end.
        stripe = ((position > .5) & (position <= .56) if lower else
                  (position >= .5) & (position < .56))
        ink = (within & stripe) * light * (0.45 / 0.7 if lower else 1)
        mask = Image.fromarray((ink * 255).astype("float32"))
        for i, (sx, sy) in enumerate(((1180 / 1440, 787 / 960), (400 / 392, 599 / 591))):
            part = mask.resize((24, 24), Image.Resampling.LANCZOS, box=(0, 0, 24 / sx, 24 / sy))
            if lower:
                part = part.transpose(Image.Transpose.ROTATE_180)
            sheet.paste(part.convert("L"), (4 + 32 * i, 4 + 32 * lower))
    return sheet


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

    w, h = size
    ys, xs = np.mgrid[0:h, 0:w].astype("float64")
    d = np.sqrt(((xs + 0.5 - cx) / rx) ** 2 + ((ys + 0.5 - cy) / ry) ** 2)
    a = np.clip(1 - d / stop, 0, 1) * peak * 255
    return Image.fromarray(a.astype("uint8"))


def edge_light():
    # The single-pixel accent runs just inside the border. Tint in the addon so that
    # a palette change does not require separate versions of the window texture.
    t = (np.arange(512) + 0.5) / 512
    a = np.interp(t, [0.04, 0.30, 0.75], [0, 1, 0])
    return white(Image.fromarray(np.tile(np.rint(a * 255).astype("uint8"), (2, 1))))


def chart_stroke():
    """Two units of ink including the antialiased edge of the chart polyline."""
    alpha = np.array([0, 0, 175, 255, 255, 175, 0, 0], dtype="uint8")
    return white(Image.fromarray(np.repeat(alpha[:, None], 8, axis=1)))


def allocation_bars():
    """Overview bar materials. Lua sets the width of every fill from live data.

    Filter across the height, including the panel at both edges. Each item
    row has a different subpixel offset because its pitch is 28.21875 px.
    """
    panel = (24, 24, 24)
    atlas = Image.new("RGB", (256, 256), panel)
    for i, colour in enumerate(("#e3a008", "#7775ff", "#ff5a4f", "#85ca70")):
        strip = Image.new("RGB", (8, 960), panel)
        strip.paste(rgba(colour)[:3], (0, 318, 8, 318 + 18))
        band = strip.resize((8, 787), Image.Resampling.LANCZOS)
        atlas.paste(band.crop((0, 258, 8, 278)), (8 * i, 2))

    start = np.array([119, 117, 255])
    end = np.array([165, 163, 255])
    t = (np.arange(116) + .5) / 116
    ramp = np.rint(start + (end - start) * t[:, None]).astype("uint8")
    row = np.pad(ramp, ((2, 2), (0, 0)), mode="edge")
    colours = Image.fromarray(np.repeat(row[None, :, :], 10, axis=0))
    for i in range(6):
        y = round(442.40625 + i * 28.21875)
        strip = Image.new("RGB", (128, 960), panel)
        strip.paste(colours, (0, y))
        strip.paste((43, 43, 43), (120, y, 128, y + 10))
        band = strip.resize((128, 787), Image.Resampling.LANCZOS)
        top = round(y * 787 / 960) - 3
        atlas.paste(band.crop((0, top, 128, top + 15)), (128 * (i % 2), 24 + 16 * (i // 2)))

    # .vbar: a 70 px gradient column with rounded upper corners. Project
    # the standard ramp and its 2 px minimum at each grid column's phase.
    # All heights between the two are scaled by the client as profits change.
    sx, sy = 1180 / 1440, 787 / 960
    pitch = (1072 - 2 * 24 + 22) / 8
    for height in (105, 2):
        x = np.arange(-8, 78)[None, :]
        y = np.arange(-8, height + 8)[:, None]
        radius = min(height, 6)
        dx = np.maximum(0, np.abs(x + .5 - 35) - (35 - radius))
        dy = np.maximum(0, radius - y - .5)
        cover = np.clip(radius + .5 - np.hypot(dx, dy), 0, 1) * ((y >= 0) & (y < height))
        gradient = np.rint(end + (start - end) * (y[..., None] + .5) / height)
        source = Image.fromarray(np.rint(24 + (gradient - 24) * cover[..., None]).astype("uint8"))
        projected = round(height * sy) + 6
        top = round(811 * sy) - projected + 3
        for i in range(8):
            centre = 322 + 24 - 11 + (i + .5) * pitch
            left = round(centre * sx) - 32
            u, v = 8 - round(centre - 35), 8 - (811 - height)
            box = (left / sx + u, top / sy + v, (left + 64) / sx + u, (top + projected) / sy + v)
            at = ((1 + i % 3) * 64, (i // 3) * 8) if height == 2 else ((i % 4) * 64, 72 + (i // 4) * 92)
            atlas.paste(source.resize((64, projected), Image.Resampling.LANCZOS, box=box), at)
    return atlas


def table_item_frame(phase):
    """Filter the 1 px outline and inner shadow of a 32 px inventory icon."""
    sx, sy = 1180 / 1440, 787 / 960
    # The first column begins at the card inset. Leave room on all sides for
    # the filter footprint, even when the frame lands between UI units.
    x = (304 + 14 + 16) * sx
    left = round(x - 15.5)
    y = 16 + phase / 4
    box = (24 + (left - x) / sx, 24 - y / sy, 24 + (left + 31 - x) / sx, 24 + (32 - y) / sy)

    def project(values):
        src = Image.fromarray(values.astype("float32"))
        return np.asarray(src.resize((31, 32), Image.Resampling.LANCZOS, box=box))

    def rounded(inset):
        a = np.maximum(0, abs(np.arange(48) + .5 - 24) - 11)
        return np.clip(5.5 - inset - np.hypot(a[:, None], a[None, :]), 0, 1)

    inner = rounded(1)
    mask = Image.fromarray(np.rint(inner * 255).astype("uint8"))
    shade = .6 * (1 - np.asarray(mask.filter(ImageFilter.GaussianBlur(3))) / 255)
    border = project(rounded(0) - inner)
    shadow = project(shade * inner)
    alpha = border + shadow
    # Represent the dark fringe of the reconstruction filter in alpha.
    # No panel fill is baked into the transparent centre.
    ink = border[:, :, None] * np.array([74, 74, 85])
    base = (24 + 28) / 2  # mean of the normal and striped row surfaces
    pixel = ink + (1 - alpha[:, :, None]) * base
    alpha = np.clip(np.maximum(alpha, 1 - pixel.min(axis=2) / base), 0, 1)
    rgba = np.zeros((32, 31, 4))
    rgba[:, :, :3] = np.where(alpha[:, :, None] > 0, (pixel - base) / np.maximum(alpha[:, :, None], 1e-6) + base, 0)
    rgba[:, :, 3] = 255 * alpha
    return Image.fromarray(np.rint(np.clip(rgba, 0, 255)).astype("uint8"))


def table_rules():
    """Project a one-pixel collapsed border between two flat fills.

    The 43 px row pitch is fractional after scaling. Store the same stroke
    at the 960 offsets of the design grid, with bleed for bilinear sampling.
    """
    panel, stripe, head, line = 24, 28, 30, 43
    scale = 787 / 960
    styles = [(head, panel, line), (panel, stripe, 37),
              (stripe, panel, 35), (panel, panel, 35),
              (panel, panel, line), (21, 21, line),
              (22, head, line), (21, head, 38),
              (20, panel, line), (21, panel, line),
              *((panel, window, line) for window in range(18, 22))]
    # Lanczos-3, centred on each destination pixel. A source pixel at
    # index zero is the line, with the two surfaces on either side.
    # Keep the coarser 128 in-between phases for freely placed panels.
    phase = np.r_[np.arange(960) / 960, (np.arange(128) + .5) / 128] - .5
    target = np.arange(-3, 5)[:, None] + .5 - phase
    src = np.arange(-9, 10)
    d = target[:, :, None] - (src + .5) * scale
    weights = np.where(abs(d) < 3, np.sinc(d) * np.sinc(d / 3), 0)
    weights /= weights.sum(axis=-1, keepdims=True)
    strips = []
    for before, after, stroke in styles:
        values = np.where(src < 0, before, np.where(src == 0, stroke, after))
        strips.append(np.rint(weights @ values))
    atlas = Image.new("RGBA", (1024, 256))
    def paste(samples, top):
        atlas.paste(Image.fromarray(np.repeat(samples, 4, axis=1).astype("uint8")), (0, top))
    rows = np.vstack(strips[:4])[:, :960]
    for band in range(4):
        paste(rows[:, band * 256:(band + 1) * 256], band * 32)
    # The final band leaves 256 columns. Pack one full-precision phase
    # per column of the flat Settings separator, in four eight-pixel rows.
    for band in range(4):
        samples = strips[4][:, band * 256:min(960, (band + 1) * 256)]
        atlas.paste(Image.fromarray(samples.astype("uint8")), (768, 96 + band * 8))
    paste(np.vstack(strips[4:])[:, 960:], 128)
    # The chart has two SVG grid strokes centred at .33 and .66 of an
    # 86-pixel plot. Apply source-pixel coverage before the window filter.
    for i, fraction in enumerate((.33, .66)):
        center = (86 * fraction) % 1
        coverage = np.maximum(0, 1 - np.abs(src + .5 - center))
        values = np.rint(panel + (line - panel) * coverage)
        paste(np.rint(weights[:, 960:] @ values), 208 + i * 8)

    def settings_edges(surface, selected):
        if selected:
            return
        # The two fixed Settings columns share the first panel edge with
        # the toolbar. Their other edges fall on fractional design rows.
        # Store only the straight stretch of each border over the weave,
        # including the four-step coverage of the clipped outer pixel.
        # Slots correspond to the card boundaries in UISettings.lua.
        for i, (at, lower, coverage) in enumerate((
            (324, True, 1), (337, False, .5), (433, True, 1),
            (446, False, .5), (478, True, .5), (491, False, 1),
            (561, True, 1), (595, True, .5), (853, True, .5),
            (370, True, 1), (383, False, .5), (397, True, .75),
            (410, False, 1), (453, True, 1), (466, False, 1),
            (515, True, 1), (528, False, .5), (632, True, 1),
            (663, True, .75), (798, True, 1),
        )):
            patch = surface[at-10:at+11].copy()
            if lower:
                patch[:10] = panel
            else:
                patch[11:] = panel
            patch[10] = np.rint(patch[10] * (1 - coverage) + line * coverage)
            top = (round(at * scale) - 2) / scale - at + 10
            strip = Image.fromarray(patch.astype("uint8")).resize(
                (1180, 5), Image.Resampling.LANCZOS, box=(0, top, 1440, top + 5 / scale))
            left = 248 if i < 9 else 708
            bleed = np.pad(np.asarray(strip)[:, left:left+450], ((1, 2), (0, 0), (0, 0)), mode="edge")
            atlas.paste(Image.fromarray(bleed), (512, 128 + i * 8) if i < 16 else (0, 224 + (i - 16) * 8))

    weave(header=settings_edges)
    # The last column holds the four quarter-pixel phases of a transparent
    # item frame. The item itself comes from the game at draw time.
    for phase in range(4):
        atlas.paste(table_item_frame(phase), (992, 128 + phase * 32))
    return atlas


def header_marks(atlas, compact=False):
    """Filter header emblems at their design size before scaling the window."""
    # tools/icons/render.mjs supplies the full-size artwork. Keep both versions
    # transparent so the tab can still be selected, hovered and recoloured.
    with Image.open(MEDIA / "Codex-emblem.tga") as source:
        emblem = source.convert("RGBA")
    with Image.open(MEDIA / "LogoMini.tga") as source:
        mini = source.convert("RGBA")
    sx, sy = (400 / 392, 599 / 591) if compact else (1180 / 1440, 787 / 960)
    pad = 6
    marks = ((34, 15, 13, 436),) if compact else ((40, 23, 14, 936), (22, 661, 22, 984))
    for side, x, y, u in marks:
        src = Image.new("RGBA", (side + 2 * pad, side + 2 * pad))
        src.paste((mini if side <= 22 else emblem).resize((side, side), Image.Resampling.LANCZOS), (pad, pad))
        width, height = round(side * sx), round(side * sy)
        left, top = pad + round(x * sx) / sx - x, pad + round(y * sy) / sy - y
        box = (left, top, left + width / sx, top + height / sy)
        atlas.paste(src.resize((width, height), Image.Resampling.LANCZOS, box=box), (u, 4 if compact else 336))


def toolbar_buttons():
    """Project the expert toolbar's blank button surfaces, leaving the labels and icons live."""
    atlas = Image.new("RGBA", (1024, 512))
    weave(controls=atlas)
    chart_tabs(atlas)
    header_marks(atlas)
    # Faction marker with the same 8 px soft shadow as the header. Tint
    # once in Lua, so neutral and faction houses share the same mask.
    disc = Image.new("L", (32 * S, 32 * S))
    radius = 3.5 * S
    lo, hi = 16 * S - radius, 16 * S + radius - 1
    ImageDraw.Draw(disc).ellipse((lo, lo, hi, hi), fill=255)
    halo = disc.filter(ImageFilter.GaussianBlur(4 * S))
    halo.paste(255, mask=disc)
    atlas.paste(white(halo.resize((26, 26), Image.Resampling.LANCZOS)), (48, 432))
    return atlas


def chart_tabs(atlas):
    """Selected chart tabs, with a 6 px radius and a one-pixel violet outline.

    The tab's translucent fill and border sit on the panel's solid #181818.
    Round the two edges separately. The chart card on a page with a scroll
    gutter starts half a design pixel lower, extending the bottom edge.
    """
    sx, sy = 1180 / 1440, 787 / 960
    pad = 8
    for i, (left, right) in enumerate(((558, 672), (676, 813), (817, 961))):
        x0, x1 = round(left * sx) - 2, round(right * sx) + 2
        for row, bottom in enumerate((768, 769)):
            top = 746
            width, height = right - left + 2 * pad, bottom - top + 2 * pad
            blank = Image.new("RGB", (width * S, height * S), (24, 24, 24))
            draw = ImageDraw.Draw(blank)
            draw.rounded_rectangle(
                (pad * S, pad * S, (width - pad) * S - 1, (height - pad) * S - 1),
                radius=6 * S, fill=(35, 35, 52), outline=(69, 68, 134), width=S)
            blank = blank.resize((width, height), Image.Resampling.BOX)
            y0, y1 = 611 - 2, 630 + row + 2
            box = (x0 / sx - left + pad, y0 / sy - top + pad,
                   x1 / sx - left + pad, y1 / sy - top + pad)
            pixels = blank.resize((x1 - x0, y1 - y0), Image.Resampling.LANCZOS, box=box)
            bleed = np.pad(np.asarray(pixels), ((2, 2), (2, 2), (0, 0)), mode="edge")
            atlas.paste(Image.fromarray(bleed), (128 + i * 128, 432 + row * 32))


def setting_selectors(atlas, centers, track_height):
    """Unlabelled Appearance and Opening controls, one tile per selection.

    Draw in design pixels, then sample at each row's fractional position.
    The addon supplies the labels, individual hit targets and hover feedback.
    """
    sx, sy = 1180 / 1440, 787 / 960
    panel, pad = "#181818", 12
    right = 852 - 19

    def store(src, left, top, center, width, height, u, v):
        x = pad + (round(right * sx) + 4 - width) / sx - left
        y = pad + (round(center * sy) - height / 2) / sy - top
        tile = src.resize((width, height), Image.Resampling.LANCZOS,
                          box=(x, y, x + width / sx, y + height / sy))
        atlas.paste(tile, (u, v))

    # 24 px swatches with 6 px gaps. The selected swatch keeps its
    # one-pixel outer shadow while taking a second, white inner border.
    colors = ("#7775ff", "#1fc48a", "#e3a008", "#17b8cc", "#ec5f9e")
    top = round(centers[0] - 12)
    for selected in range(len(colors)):
        src = Image.new("RGB", (144 + 2 * pad, 24 + 2 * pad), panel)
        draw = ImageDraw.Draw(src)
        for i, color in enumerate(colors):
            x = pad + i * 30
            draw.rectangle((x - 1, pad - 1, x + 24, pad + 24), "#4a4a4a")
            draw.rectangle((x, pad, x + 23, pad + 23), color,
                           outline="#fff" if selected == i else None, width=2)
        store(src, right - 144, top, centers[0], 128, 30,
              256 + selected % 2 * 128, 1 + selected // 2 * 32)

    # Boundaries snapped from the card rows, including the two 36 px
    # controls in Opening. The gaps and 4 px insets are part of the track.
    slot = 0
    groups = ((52, 58, 51), (51, 63, 52), (41, 104), (92, 96))
    for center, spans in zip(centers[1:], groups):
        top = round(center - track_height / 2)
        height = round(center + track_height / 2) - top
        width = 8 + sum(spans) + 2 * (len(spans) - 1)
        left = right - width
        track = Image.new("RGB", (width + 2 * pad, height + 2 * pad), panel)
        ImageDraw.Draw(track).rounded_rectangle(
            (pad, pad, pad + width - 1, pad + height - 1), radius=2,
            fill="#0e0e0e", outline="#2b2b2b")
        x = pad + 4
        for span in spans:
            src = track.copy()
            ImageDraw.Draw(src).rectangle((x, pad + 4, x + span - 1, pad + height - 5),
                                         "#222222", "#4a4a4a")
            store(src, left, top, center, round(right * sx) - round(left * sx) + 8, 38,
                  260, 97 + slot * 41)
            x += span + 2
            slot += 1


def setting_switches():
    """Project the 44 × 24 track and 18 × 18 knob at the two card insets.

    Each logical row has a vertical sampling phase. Generate both states
    independently of the player's choices. The left 256 px hold the two
    columns of pairs indexed by switchSlot in UISettings.lua.
    """
    sx, sy = 1180 / 1440, 787 / 960
    atlas = Image.new("RGBA", (512, 512))
    panel, pad = "#181818", 12

    rails, choices = [], []

    def card(slot, side, top, heights, sliders=(), selectors=0):
        x = (852 if side == 1 else 1413) - 19 - 44
        left = pad + (round(x * sx) - 4) / sx - x
        y = top + 40
        for i, height in enumerate(heights):
            # Centre the knob between the two rules. The first row
            # shares the header's lower border.
            center = y + (height + (i > 0)) / 2
            start = int(center + .5) - 12
            y += height
            if i in sliders:
                rails.append(start + 12)
                continue
            if i < selectors:
                choices.append(center)
                continue
            up = pad + (int(start * sy + .5) - 3) / sy - start
            box = (left, up, left + 44 / sx, up + 26 / sy)
            for on in (False, True):
                src = Image.new("RGB", (44 + 2 * pad, 24 + 2 * pad), panel)
                draw = ImageDraw.Draw(src)
                draw.rectangle((pad, pad, pad + 43, pad + 23), "#7775ff" if on else "#4a4a4a")
                knob = pad + (23 if on else 3)
                draw.rectangle((knob, pad + 3, knob + 17, pad + 20), "#fff" if on else "#ddd")
                tile = src.resize((44, 26), Image.Resampling.LANCZOS, box=box)
                atlas.paste(tile, (slot // 16 * 128 + on * 64 + 10, slot % 16 * 32 + 3))
            slot += 1
        return y + 1 + 12  # bottom edge and the inter-card gap

    row, note, wrapped, selector = 46, 55.4375, 72.3125, 54.546875
    top = card(0, 1, 183, [wrapped - 1, wrapped, note, note], sliders=(0, 1, 2))
    card(1, 1, top, [row] * 5)
    top = card(6, 2, 183, [row, note, wrapped])
    card(9, 2, top, [note - 1, note, wrapped], sliders=(1, 2))
    opening = card(10, 1, 183, [note - 1, note, selector, row], selectors=3)
    card(None, 1, opening, [selector - 1, selector], selectors=2)
    setting_selectors(atlas, choices, selector - 19)  # two 9 px insets and one top rule
    top = card(11, 2, 183, [row, note, row])
    keys = card(14, 2, top, [row, row])
    top = card(16, 1, 183, [row, note])
    card(18, 1, top, [row] * 4)
    card(22, 2, 183, [row] * 5)
    # A range has a one-pixel rim around a six-pixel groove. Stretch
    # only along its length so the fill still follows the live draft.
    for i, center in enumerate(rails):
        up = 16 + (int(center * sy + .5) - 7) / sy - center
        for active in (False, True):
            src = Image.new("RGB", (16, 32), panel)
            ImageDraw.Draw(src).rectangle((0, 12, 15, 19), "#7775ff" if active else "#3b3b3b", "#858585")
            tile = src.resize((16, 14), Image.Resampling.LANCZOS, box=(0, up, 16, up + 14 / sy))
            atlas.paste(tile, (130 + 108 * active, (11 + i) * 32 + 9))
    # The five keycaps sit between the two slider strips. The text is
    # a separate native label centred in each 90 × 25 design box.
    cap = Image.new("RGB", ((90 + 2 * pad) * S, (25 + 2 * pad) * S), panel)
    ImageDraw.Draw(cap).rounded_rectangle(
        (pad * S, pad * S, (pad + 90) * S - 1, (pad + 25) * S - 1),
        radius=6 * S, fill="#0e0e0e", outline="#4a4a4a", width=S)
    cap = cap.resize((90 + 2 * pad, 25 + 2 * pad), Image.Resampling.BOX)
    x = 1413 - 19 - 90
    left = pad + (round(x * sx) - 4) / sx - x
    for i in range(5):
        center = keys + 40 + row * (i + .5) + (.5 if i else 0)
        y = int(center - 12.5 + .5)
        up = pad + (round(y * sy) - 4) / sy - y
        tile = cap.resize((82, 29), Image.Resampling.LANCZOS, box=(left, up, left + 82 / sx, up + 29 / sy))
        atlas.paste(tile, (151, (11 + i) * 32 + 1))
    return atlas


def simple_controls():
    """Keep the compact bar and each of its selected segments independent."""
    atlas = Image.new("RGBA", (512, 256))
    weave(compact=True, controls=atlas)
    header_marks(atlas, compact=True)
    return atlas


def simple_tabs(surface, atlas):
    # .stabs is a 362 x 38 strip with one-pixel borders, 3 px padding
    # and two 2 px gaps. Snap each segment separately before filtering.
    tabbar = surface.copy()
    tabbar[57:95, 15:377] = 43
    tabbar[58:94, 16:376] = 14

    def store(pixels, box, u, v):
        image = Image.fromarray(pixels.astype("uint8")).resize((400, 599), Image.Resampling.LANCZOS)
        patch = np.asarray(image.crop(box))
        atlas.paste(Image.fromarray(np.pad(patch, ((2, 2), (2, 2), (0, 0)), mode="edge")), (u, v))

    store(tabbar, (13, 56, 387, 98), 0, 0)
    # Expert mode has a single-pixel square outline over the window.
    tabbar[[13, 46], 299:333] = 43
    tabbar[13:47, [299, 332]] = 43
    store(tabbar, (303, 11, 342, 50), 384, 0)
    for i, (left, right) in enumerate(((19, 136), (138, 254), (256, 373))):
        segment = tabbar.copy()
        segment[61:91, left:right] = 74
        segment[62:90, left + 1:right - 1] = 34
        x = round(left * 400 / 392)
        store(segment, (x - 2, 60, round(right * 400 / 392) + 2, 94), 128 * i, 48)


def search_controls():
    """Search, posting controls and the undercut warning share the window weave."""
    atlas = Image.new("RGBA", (1024, 256))

    def layer(surface, selected):
        if selected:
            return
        # Compose the 40 px input and its one-pixel stroke before filtering
        # so the fill and frame meet the surrounding material at one phase.
        sx, sy = 1180 / 1440, 787 / 960
        for left, top, right, v in ((349, 81, 1207, 0), (303, 183, 1413, 44)):
            patch = surface[top-8:top+48].copy()
            patch[8:48, left:right] = 74
            patch[9:47, left+1:right-1] = 14
            x0, x1 = round(left * sx) - 3, round(right * sx) + 3
            y0 = (round(top * sy) - 3) / sy - top + 8
            area = (x0 / sx, y0, x1 / sx, y0 + 39 / sy)
            strip = Image.fromarray(patch.astype("uint8")).resize(
                (x1 - x0, 39), Image.Resampling.LANCZOS, box=area)
            bleed = np.pad(np.asarray(strip), ((2, 2), (2, 2), (0, 0)), mode="edge")
            atlas.paste(Image.fromarray(bleed), (0, v))
        button_edges(surface, atlas, search=True)

        # Undercuts overlays the same material with a translucent red
        # card. Filter the fill and its stroke together, retaining only
        # the straight edges between the two clipped corners.
        warning = surface.copy()
        red = np.array(rgba("#ff5a4f")[:3])
        for rows, alpha in ((slice(183, 241), 25 / 255), ([183, 240], 140 / 255)):
            warning[rows] = np.rint(red * alpha) + np.rint(warning[rows] * (1 - alpha))
        filtered = Image.fromarray(warning.astype("uint8")).resize((1180, 787), Image.Resampling.LANCZOS)
        for top, bottom, v in ((148, 153, 88), (194, 200, 98)):
            strip = filtered.crop((256, top, 1150, bottom))
            bleed = np.pad(np.asarray(strip), ((2, 2), (2, 2), (0, 0)), mode="edge")
            atlas.paste(Image.fromarray(bleed), (0, v))

    weave(header=layer)
    return atlas


def button_edges(surface, atlas, compact=False, search=False):
    """Include the filter fringe in the default button artwork."""
    sx, sy = (400 / 392, 599 / 591) if compact else (1180 / 1440, 787 / 960)
    pad = 8
    primary = ((93, 85, 214), (81, 73, 200), (93, 85, 214))
    normal = ((34, 34, 34), (28, 28, 28), (74, 74, 74))

    def button(left, top, width, height, u, v, palette, card=False, disabled=False, standalone=False, footer=False):
        y, x = np.ogrid[-pad:height+pad, -pad:width+pad]
        start, end, border = map(np.array, palette)
        # The gradient spans the padding box inside the 1 px CSS border.
        t = (y - .5) / (height - 2)
        if compact:
            # Each horizontal group shares one 362 px gradient raster.
            noise = gradient_dither(x + left, y, 362, -15, 1 if palette == primary else 0)
        elif footer and (disabled or palette == primary):
            # Composited page actions have a local gradient origin.
            noise = gradient_dither(x, y, 1440, 0, 0)
        elif standalone:
            # The Sell action has its own layer. Its gradient begins at
            # the padding edge, one pixel below the top of the layer.
            noise = gradient_dither(x, y, 1440, 0, 1)
        else:
            noise = gradient_dither(x + left, y + top, 1440, 12, 72)
        colour = channel(start + (end - start) * t[..., None] + noise[..., None])
        edge = np.minimum(np.minimum(x, width - 1 - x), np.minimum(y, height - 1 - y))
        colour[edge == 0] = border
        # The two 8 px cuts bisect the pixels on their diagonals.
        diagonal = np.minimum(x + y, width + height - 2 - x - y)
        cover = np.where(edge < 0, 0, np.clip(diagonal - 6.5, 0, 1))
        if compact:
            # The compact strip starts a quarter pixel below the snapped
            # top edge. The primary control ends a quarter pixel above it.
            cover[pad + (height - 1 if palette == primary else 0)] *= .75
        elif standalone:
            # The line box below the action takes a quarter pixel off the bottom.
            cover[pad + height - 1] *= .75
        if disabled:
            cover *= .45 if footer else .42

        # Round both edges independently. The 160 px buttons land at different
        # offsets within a logical pixel, giving widths of 131 and 132.
        x0, x1 = round(left * sx) - 2, round((left + width) * sx) + 2
        y0, y1 = round(top * sy) - 2, round((top + height) * sy) + 2
        # The toolbar's bottom border ends nearly half a pixel after its
        # snapped coordinate, so its trailing lobe reaches a third sample.
        if not compact and top == 81 and not search:
            y1 += 1
        box = (x0 / sx - left + pad, y0 / sy - top + pad,
               x1 / sx - left + pad, y1 / sy - top + pad)

        # Composite the border over the bare window before filtering. The
        # remaining two texels on each side isolate adjacent atlas entries.
        base = 24 if card else surface[top-pad:top+height+pad, left-pad:left+width+pad]
        if compact or (footer and disabled):
            opacity = np.rint(255 * cover[..., None]) / 255
            pixels = np.rint(base * (1 - opacity)) + np.rint(colour * opacity)
        else:
            pixels = np.rint(base + (colour - base) * cover[..., None])
        source = Image.fromarray(pixels.astype("uint8"))
        pixels = source.resize((x1 - x0, y1 - y0), Image.Resampling.LANCZOS, box=box)
        bleed = np.pad(np.asarray(pixels), ((2, 2), (2, 2), (0, 0)), mode="edge")
        atlas.paste(Image.fromarray(bleed), (u, v))

    if search:
        # The filter glyph and caption, live query, active filter mark and
        # favorite star are all separate widgets in UIHouse.
        button(1217, 81, 109, 40, 736, 0, normal)
        button(1336, 81, 81, 40, 840, 0, primary)
        button(299, 81, 40, 40, 920, 0, normal)
        button(299, 81, 40, 40, 968, 0, (*normal[:2], (230, 184, 77)))
        # Both posting rows use the same material. Filter each blank
        # field at its own pixel phase, with the selected style available
        # for every choice. Prices, coins and labels stay live.
        neutral = ((14, 14, 14), (14, 14, 14), (74, 74, 74))
        chosen = ((41, 40, 59), (41, 40, 59), (119, 117, 255))
        for i, left in enumerate((521, 595, 681, 755, 829, 915, 1001, 1075, 1149, 1223)):
            button(left, 903, 70, 40, i * 68, 112, neutral)
            if i < 2 or i >= 6:
                button(left, 903, 70, 40, i * 68, 156, chosen)
        # Two states per footer slot. Both retain the surrounding weave
        # and the edge phase at the default width. See UITheme.footerButton.
        for u, off, v, left, width, palette in (
            (0, 680, 112, 303, 110, normal), (100, 780, 112, 423, 110, normal),
            (200, 880, 112, 1057, 116, normal), (308, 680, 156, 1183, 110, normal),
            (408, 780, 156, 1303, 110, primary), (508, 880, 156, 1277, 136, primary),
        ):
            button(left, 903, width, 40, u, 200, palette, footer=True)
            button(left, 903, width, 40, off, v, palette,
                   disabled=True, footer=True)
        return
    if compact:
        button(15, 105, 177, 36, 0, 88, normal)
        button(200, 105, 177, 36, 192, 88, normal)
        button(15, 526, 362, 50, 0, 136, primary, disabled=True)
        button(15, 526, 362, 50, 0, 196, primary)
        return

    # The mode toggle has a transparent interior and a one-pixel frame.
    # Carry the header material through the frame at the same sample phase.
    patch = surface[:64, 1320:1384].copy()
    patch[[17, 50], 15:49] = 43
    patch[17:51, [15, 48]] = 43
    source = Image.fromarray(patch.astype("uint8"))
    box = (1092 / sx - 1320, 11 / sy, 1124 / sx - 1320, 44 / sy)
    mode = source.resize((32, 33), Image.Resampling.LANCZOS, box=box)
    atlas.paste(Image.fromarray(np.pad(np.asarray(mode), ((2, 2), (2, 2), (0, 0)), mode="edge")), (0, 430))
    button(303, 81, 236, 44, 0, 0, primary)
    button(551, 81, 160, 44, 204, 0, normal)
    button(723, 81, 160, 44, 348, 0, normal)
    # Full-width action on the 400 px Sell card, inside its padding and border.
    button(42, 836, 362, 46, 360, 312, primary, card=True, disabled=True, standalone=True)
    # Deal actions sit on a flat card. The batch action is narrower
    # than Buy, so Check price and Cancel have different pixel phases.
    for left, width, u, v, palette in (
        (312, 108, 512, 424, normal),
        (1003, 108, 616, 424, normal),
        (1121, 76, 720, 424, normal),
        (1218, 190, 800, 424, primary),
        (1049, 108, 616, 468, normal),
        (1167, 76, 720, 468, normal),
    ):
        button(left, 894, width, 40, u, v, palette, card=True, disabled=True)
    button(1264, 894, 144, 40, 800, 468, primary, card=True)


def scan_ramp():
    """Project the 3 px scan line and retain its two tintable stops for other palettes."""
    atlas = Image.new("RGBA", (256, 16))
    t = (np.arange(256) + 0.5) / 256
    # The 3 CSS pixel line covers about 2.46 native units.
    coverage = np.array([.58, 1, 1, .68])[:, None]
    light = t * coverage
    base = (coverage - light) / (1 - light)
    atlas.paste(white(Image.fromarray(np.rint(255 * np.vstack((base, light))).astype("uint8"))))

    # The design has a 232 px track inset 15 px into the scan card. Filter
    # both rounded ends against the panel before scaling the live fill.
    left, top, width, height, pad = 38, 886, 232, 3, 8
    y, x = np.ogrid[-pad:height+pad, -pad:width+pad]
    start, end = np.array((119, 117, 255)), np.array((165, 163, 255))
    noise = gradient_dither(left + x, top + y, 1440, 12, 72)
    ramp = (x + .5) / width
    colour = channel(start + (end - start) * ramp[..., None] + noise[..., None])
    dx = np.maximum(0, np.abs(x + .5 - width / 2) - (width - height) / 2)
    distance = np.hypot(dx, y + .5 - height / 2)
    cover = np.clip((height + 1) / 2 - distance, 0, 1)
    source = Image.fromarray(np.rint(24 + (colour - 24) * cover[..., None]).astype("uint8"))
    sx, sy = 1180 / 1440, 787 / 960
    x0, y0 = round(left * sx) - 2, round(top * sy) - 2
    box = (x0 / sx - left + pad, y0 / sy - top + pad,
           (x0 + 195) / sx - left + pad, (y0 + 7) / sy - top + pad)
    atlas.paste(source.resize((195, 7), Image.Resampling.LANCZOS, box=box), (0, 8))
    return atlas


def frame_fill():
    """The centre stretches between fixed 20 px margins in the window nine-slice."""
    t = np.clip((np.arange(FRAME) + 0.5 - 20) / (FRAME - 40), 0, 1)
    tone = Image.fromarray(np.tile(np.rint(22 - 2*t).astype("uint8")[:, None], (1, FRAME)))
    return Image.merge("RGBA", (tone, tone, tone, shape(FRAME, FRAME_CUT)))


def gradient_rank(x, y, width, left, top, overlap=0):
    """Ordered dither in design space, before scaling the material.

    The design raster uses half-width tiles (rounded up to a 32 px
    boundary), 256 px high. A one-pixel overlap at each edge keeps
    neighbouring samples continuous, but shifts the 8x8 dither phase.
    """
    pitch = ((width + 63) // 64) * 32 - 2
    u = (x + left - overlap) % pitch + overlap
    v = (y + top - overlap) % 254 + overlap
    rank = 0
    for bit in (1, 2, 4):
        rank = 4 * rank + 2 * ((v // bit) % 2) + ((u // bit) % 2)
    return rank


def gradient_dither(x, y, width, left, top):
    """Keep the one-pixel tile overlap and byte precision of the 64 dither levels."""
    rank = gradient_rank(x, y, width, left, top, overlap=1)
    return np.rint((rank + .5) * 255 / 64) / 255 - .5


def channel(value):
    """Quantize premultiplied components at 12-bit precision before the final byte."""
    return np.rint(np.floor(value * 4096 / 255) * 255 / 4096)


def chip_edges():
    """Filter the two outlines and the selected bevel over the window hatch.

    Widths vary with captions, counts and locale. Project each possible
    boundary of the tab strip, including its local gradient and shadow.
    One repeated pixel around each cell keeps neighbouring strips apart.
    """
    sx, sy = 1180 / 1440, 787 / 960
    atlas = np.zeros((1024, 1024, 4), dtype="uint8")
    top, height, pad = 137, 34, 10
    y, x = np.ogrid[-pad:height+pad, -pad:pad]
    inside = (y >= 0) & (y < height)
    bevel = np.clip(x + y - 4.5, 0, 1)
    accent = rgba("#7775ff")[:3]
    first, end = 303, 1417

    def edges(surface, selected):
        if selected:
            return
        band = surface[top-pad:top+height+pad]
        for boundary in range(first, end + 1):
            center = int(boundary * sx + .5)
            bare = band[:, boundary-pad:boundary+pad].astype("uint8")
            for kind in range(3):
                right = kind == 1
                patch = bare.copy()
                fill = inside & ((x < 0) if right else (x >= 0))
                patch[fill] = 24
                patch[fill & ((y == 0) | (y == height-1) | (x == (-1 if right else 0)))] = 43
                if kind == 2:
                    patch[fill & (x < 2)] = accent
                    # The 2 px accent meets the 1 px bottom border at a
                    # diagonal. Its final two samples cover 3/4 and 1/4.
                    coverage = np.array([[.75], [.25]])
                    patch[pad+height-1, pad:pad+2] = np.rint(43 + (np.array(accent) - 43) * coverage)
                    patch = np.rint(bare + (patch.astype(float) - bare) * bevel[..., None]).astype("uint8")
                left = (center - (5 if right else 2)) / sx - boundary + pad
                start = 110 / sy - top + pad
                box = left, start, left + 7 / sx, start + 32 / sy
                strip = Image.fromarray(patch).resize((7, 32), Image.Resampling.LANCZOS, box=box)
                slot = (boundary - first) * 3 + kind
                u, v = slot % 113 * 9, slot // 113 * 34
                tile = atlas[v:v+34, u:u+9]
                tile[:, :, :3] = np.pad(np.asarray(strip), ((1, 1), (1, 1), (0, 0)), mode="edge")
                tile[:, :, 3] = 255

    weave(header=edges)
    return Image.fromarray(atlas)


def card_sides(surface):
    """Six-pixel strokes for the common columns of the expert grid."""
    atlas = Image.new("RGBA", (128, 1024))
    # Sidebar, main column, settings and the two detail layouts. A right
    # border occupies the design pixel just before its grid line.
    starts = (23, 303, 864, 1083, 1087, 299, 437)
    ends = (285, 852, 1071, 1075, 1413, 1417, 423)
    sx = 1180 / 1440
    for i, x in enumerate(starts + ends):
        begin = i < len(starts)
        patch = surface[:, x-10:x+10].copy()
        # Keep the third sample before the snapped edge. On tall, narrow
        # crops Pillow may filter vertically first. Explicit passes keep
        # rounding in the same order as the surrounding window material.
        origin = (round(x * sx) - 3) / sx - x + 10
        # Header sides meet #1e1e1e. Only the upper part of the window
        # needs this second material, so it fits below the full-height one.
        for fill, first, last, offset in ((24, 0, 787, 4), (30, 100, 316, 704)):
            if begin:
                patch[:, 10], patch[:, 11:] = 43, fill
            else:
                patch[:, :9], patch[:, 9] = fill, 43
            stripe = Image.fromarray(patch.astype("uint8")).resize(
                (6, 960), Image.Resampling.LANCZOS, box=(origin, 0, origin + 6 / sx, 960))
            stripe = stripe.resize((6, 787), Image.Resampling.LANCZOS)
            bleed = np.pad(np.asarray(stripe)[first:last], ((4, 4), (1, 2), (0, 0)), mode="edge")
            atlas.paste(Image.fromarray(bleed), (i * 9, first + offset - 4))
    return atlas


def weave(compact=False, controls=None, sides=False, header=None, merchant=False):
    """Filter the window's fine hatch together with its gradients.

    The lines are only a pixel thick at design size. Tiling a resampled
    square introduces a beat at every seam and banding on the two-tone ramp.
    Draw in design units, then filter once to the game's logical scale.
    The fixed expert layout includes the two straight frame rules.
    The accent and all interactive elements remain individual regions.
    """
    w, h = (392, 591) if compact else (1440, 960)
    size = (400, 599) if compact else (1180, 787)
    if merchant:
        w, h = 732, 684
        size = (600, 560)
    y, x = np.ogrid[:h, :w]
    noise = gradient_dither(x, y, w, 68 if compact else 12, 12 if compact else 72)

    tone = channel(22 - 2 * (y - .5) / (h - 2) + noise)
    hatch = np.minimum(3, channel(3 + noise))
    tone += hatch * (((x + y - 1) / np.sqrt(2) % 10) < 1)
    rgb = np.repeat(tone[:, :, None], 3, axis=2)

    def composite(dst, color, alpha, dither):
        # Round premultiplied components separately. A dithered component
        # must never exceed coverage or tint a fully transparent pixel.
        src = np.clip(color * alpha + dither, 0, 255 * alpha)
        dst[:] = np.rint(dst * (1 - channel(255 * alpha) / 255)) + channel(src)

    for color, cx, cy, rx, ry, strength in (
        ("#a5a3ff", 1, 1, .55, .45, .07),
        ("#7775ff", .08, 0, .60, .40, .10),
    ):
        r = np.hypot(((x - .5) / (w - 2) - cx) / rx, ((y - .5) / (h - 2) - cy) / ry)
        alpha = (np.clip(1 - r / .7, 0, 1) * strength)[:, :, None]
        composite(rgb, rgba(color)[:3], alpha, noise[:, :, None])
    if merchant:
        return Image.fromarray(rgb.astype("uint8")).resize(size, Image.Resampling.LANCZOS)
    # Inset 0 0 80px. Fit the shadow falloff in design space, before
    # projection. Two even passes and a final odd pass keep the centre
    # on the pixel grid for the slightly narrower vertical falloff.
    def opening(length, width, leading):
        box = np.full(width, 1 / width)
        last = width | 1
        kernel = np.convolve(np.convolve(box, box), np.full(last, 1 / last))
        interior = np.ones(length)
        interior[0], interior[-1] = leading, .5
        return np.convolve(interior, kernel, mode="same")

    # The leading column touches the opening. The other three edges
    # straddle it. Combine the two axes before rounding corner coverage.
    vertical = opening(h, 82, .5)
    if not compact:
        # The lower inset of the expert window has a tighter contact
        # shadow and a softer falloff. Blend in design space so the
        # same shadow passes through the side and panel edge textures.
        distance = np.arange(h - 1, -1, -1)
        spread = np.maximum(0, 1 - ((distance - 32) / 32)**2)**2
        contact = np.maximum(0, 1 - (distance / 16)**2)**2
        vertical += spread * (opening(h, 86, .5) - vertical)
        vertical += contact * (opening(h, 81, .5) - vertical)
    shade = np.rint(255 * (1 - vertical[:, None] * opening(w, 83, 1)[None, :]))
    alpha = np.floor(shade * int(.25 * 255) / 256)

    def finish(surface, selected=False):
        surface = np.rint(surface * (1 - alpha / 255)[:, :, None])
        # The inset highlight blends over the expert header's coloured glint.
        # Quantize its coverage before compositing, as for the header wash.
        light = .04 if compact else round(.04 * 255) / 255
        surface[1] = np.rint(surface[1] * (1 - light) + 255 * light)
        if not compact:
            opacity = round(.025 * 255) / 255
            ramp = opacity * (1 - (y[1:66] - .5) / 65)
            composite(surface[1:66], 255, ramp[:, :, None], noise[1:66, :, None])
            # The frame and header rules take up one source pixel each.
            surface[66] = 43
            surface[0] = surface[-1] = surface[:, 0] = surface[:, -1] = 43
            if selected and controls is not None:
                button_edges(surface, controls)
                # The borders at the fixed layout's common baselines meet
                # the weave on one side and a flat fill on the other. Filter
                # only the edge of the stroke. Each live panel takes its own
                # horizontal span, leaving its label, corners and fill intact.
                for i, (at, fill, lower) in enumerate((
                    (137, 24, False), (170, 24, True),  # tabs
                    (183, 24, False), (260, 24, True),  # totals
                    (183, 30, False), (235, 30, False), (273, 30, False),  # lists
                    (693, 24, True), (724, 24, True),
                    (737, 24, False), (872, 24, True),  # detail
                    (873, 24, True),  # detail on a page with a scroll gutter
                    (885, 24, False), (942, 24, True),  # actions
                    (930, 24, True), (229, 30, False),  # full-height lists
                    (133, 30, False), (134, 30, False),  # auction house lists
                    (840, 24, True), (892, 24, True), (932, 24, True),
                    (853, 24, False), (914, 24, True),  # buy actions
                    (81, 24, False), (914, 24, True), (892, 24, True),
                    (932, 24, True), (708, 24, False), (942, 24, True),  # left column
                    (273, 24, False), (381, 24, True),  # gold allocation
                    (394, 24, False), (614, 24, True), (563, 24, True),  # earnings, hours
                    (627, 24, False), (853, 24, True),  # profit by strategy
                    (253, 30, False),  # table below the price-war summary
                )):
                    patch = surface[at-10:at+11].copy()
                    if lower:
                        patch[:10] = fill
                    else:
                        patch[11:] = fill
                    # The card's cut path clips fractional edges. A collapsed
                    # table header below the totals paints over its own fill.
                    # The anti-aliased clip uses four coverage steps.
                    # The bottom edge of the inset history cards has 8-bit half coverage.
                    coverage = {253: .5, 273: .75, 614: .5, 853: .75 if lower else .5, 873: 127 / 255}.get(at, 1)
                    if at == 273 and fill == 30:
                        patch[10] = 38
                    else:
                        patch[10] = np.rint(patch[10] * (1 - coverage) + 43 * coverage)
                    sy = size[1] / h
                    # Near a half-pixel boundary the leading filter lobe
                    # of these headers extends one sample farther.
                    lead = 3 if at in (273, 885) else 2
                    top = (round(at * sy) - lead) / sy - at + 10
                    strip = Image.fromarray(patch.astype("uint8")).resize(
                        (size[0], lead + 3), Image.Resampling.LANCZOS, box=(0, top, w, top + (lead + 3) / sy))
                    span = slice(0, 360) if 23 <= i <= 28 else slice(240, 1168)
                    bleed = np.pad(np.asarray(strip)[:, span], ((1, 4 - lead), (0, 0), (0, 0)), mode="edge")
                    controls.paste(Image.fromarray(bleed), (0, 128 + i * 8))
            if selected:
                # The selected header gradient ends at a two-pixel accent
                # border. All tab widths sample from the same material.
                ramp = (10 / 255) * (y[1:64] - .5) / 63
                composite(surface[1:64], 255, ramp[:, :, None], noise[1:64, :, None])
                surface[64:66] = rgba("#7775ff")[:3]
                # A 3 px gap follows each 39 px navigation target. The
                # separator before the last one adds 16 design pixels.
                ramp = (1 - (x[:, 23:285] - 22.5) / 262)[:, :, None]
                for i in range(6):
                    start = 81 + i * 42 + (16 if i == 5 else 0)
                    sl = np.s_[start:start+39, 23:285]
                    # A single active button must not pick up a neighbour's
                    # wash across the narrow gap. Filter it in isolation,
                    # including the weave on each side of the button.
                    if controls is not None:
                        bare = surface[sl].copy()
                    composite(surface[sl], rgba("#29283b")[:3], ramp, noise[sl][:, :, None])
                    if controls is not None:
                        # The three-pixel accent ends in two semicircles.
                        # Sample their coverage together with the gradient.
                        cap = Image.new("L", (3 * S, 25 * S))
                        ImageDraw.Draw(cap).rounded_rectangle((0, 0, cap.width - 1, cap.height - 1),
                                                             radius=1.5 * S, fill=255)
                        coverage = np.asarray(cap.resize((3, 25), Image.Resampling.BOX))[:, :, None] / 255
                        bar = surface[start + 7:start + 32, 23:26]
                        bar[:] = np.rint(bar * (1 - coverage) + rgba("#7775ff")[:3] * coverage)
                        top = round(start * size[1] / h)
                        patch = Image.fromarray(surface.astype("uint8")).resize(size, Image.Resampling.LANCZOS)
                        tile = patch.crop((16, top - 3, 237, top + 35))
                        bleed = np.pad(np.asarray(tile), ((2, 2), (4, 4), (0, 0)), mode="edge")
                        controls.paste(Image.fromarray(bleed), (512 + 256 * (i % 2), 42 * (i // 2)))
                        surface[sl] = bare
                if controls is not None:
                    # One design-pixel rule inset by four, six pixels into
                    # the gap before Settings. Store it separately from the rows.
                    line = 81 + 5 * 42 + 6
                    surface[line, 23 + 4:285 - 4] = 43
                    center = round(line * size[1] / h)
                    strip = Image.fromarray(surface.astype("uint8")).resize(size, Image.Resampling.LANCZOS)
                    controls.paste(strip.crop((12, center - 5, 241, center + 7)), (12, 498))
            if header is not None:
                # Supply the bare header and sidebar to tools/icons/header.py.
                return header(surface, selected)
        if compact and controls is not None:
            simple_tabs(surface, controls)
            button_edges(surface, controls, compact=True)
            return
        if sides:
            return card_sides(surface)
        return Image.fromarray(surface.astype("uint8")).resize(size, Image.LANCZOS)

    if header is not None:
        finish(rgb)
        finish(rgb, selected=True)
        return
    if compact and controls is not None:
        return finish(rgb)
    img = finish(rgb) if controls is None else None
    if sides:
        return img
    if not compact:
        # Filter the top glint with the dark frame to retain its falloff on
        # both sides. A separate strip lets other palettes tint the bare edge.
        edge = np.interp((x - .5) / (w - 2), [.04, .30, .75], [0, .60, 0])
        composite(rgb[1:2], rgba("#7775ff")[:3], edge[:, :, None], noise[1:2, :, None])
        if controls is not None:
            active = finish(rgb, selected=True)
            def swatch(box, u, v):
                bleed = np.pad(np.asarray(active.crop(box)), ((4, 4), (4, 4), (0, 0)), mode="edge")
                controls.paste(Image.fromarray(bleed), (u, v))
            swatch((232, 0, 736, 57), 0, 56)
            return
        glint = finish(rgb).crop((24, 0, 920, 4))
    # Pack five regions with a four-texel gutter for filtering. The short
    # side of the remainder fits four times across the unused strip.
    side = 512 if compact else 1024
    atlas = Image.new("RGBA", (side, side))
    material = np.asarray(img.convert("RGBA")).copy()
    yy, xx = np.ogrid[:size[1], :size[0]]
    cut = round(18 * size[0] / w)
    outside = (xx + yy < cut) | (xx + yy >= sum(size) - cut - 1)
    material[outside, 3] = 0
    pixels = Image.fromarray(np.pad(material, ((4, 4), (4, 4), (0, 0)), mode="edge"))

    def pack(x, y, width, height, u, v):
        atlas.paste(pixels.crop((x, y, x + width + 8, y + height + 8)), (u, v))

    width, height = size
    if compact:
        pack(0, 0, width, 504, 0, 0)
        for i in range(4):
            pack(i * 100, 504, 100, height - 504, 408, i * 128)
    else:
        pack(0, 0, 1016, height, 0, 0)
        for i in range(4):
            pack(1016, i * 197, width - 1016, min(197, height - i * 197), i * 256, 800)
        atlas.paste(Image.fromarray(np.pad(np.asarray(glint), ((4, 4), (4, 4), (0, 0)), mode="edge")), (0, 1008))
    return atlas


def merchant_light():
    """Borderless auction weave with two extensible card interiors."""
    atlas = Image.new("RGBA", (1024, 1024))

    def store(pixels, v):
        bleed = np.pad(np.asarray(pixels), ((4, 4), (4, 4), (0, 0)), mode="edge")
        atlas.paste(Image.fromarray(bleed), (0, v - 4))

    store(weave(merchant=True), 4)
    # Match the panel and alternate row colours in the auction lists.
    # A short top highlight keeps the rule crisp on a stretched card.
    for v, base in ((576, 24), (656, 28)):
        y, x = np.ogrid[:68, :576]
        tone = channel(base + 3 * np.maximum(0, 1 - y / 5)**2 + gradient_dither(x, y, 576, 0, 0))
        store(np.repeat(tone[:, :, None], 3, axis=2).astype("uint8"), v)
    return atlas


def window_light(simple=False):
    """Project the glows and 80 CSS pixel inset shadow at the window's aspect ratio."""
    w, h = (256, 512) if simple else (512, 256)
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    # Project the two glows and inner shadow through the frame's fixed
    # margins. A distance measured in source texels otherwise stretches
    # three times as far down the frame as it does along the header.
    def project(source, extent):
        return np.interp(np.arange(source)+.5, [0,20,source-20,source], [0,20,extent-20,extent])

    width, height = (400, 599) if simple else (1180, 787)
    x = project(w, width)[None, :]
    y = project(h, height)[:, None]
    for colour, cx, cy, rx, ry, opacity in (
        ("#a5a3ff", 1, 1, .55, .45, .07),
        ("#7775ff", .08, 0, .60, .40, .10),
    ):
        r = np.hypot((x/width-cx)/rx, (y/height-cy)/ry)
        alpha = opacity * 255 * np.clip(1 - r/.7, 0, 1)
        img = over(img, rgba(colour)[:3], Image.fromarray(np.rint(alpha).astype("uint8")))
    # Inset CSS shadow. Convolve a rectangular opening with the projected
    # blur radius before sampling the reduced texture.
    pad = 128
    shadow = Image.new("L", (width+2*pad, height+2*pad), 255)
    shadow.paste(0, (pad, pad, pad+width, pad+height))
    blur = shadow.filter(ImageFilter.GaussianBlur(40 * width / (392 if simple else 1440)))
    shade = np.asarray(blur)[pad+y.astype(int), pad+x.astype(int)]
    img = over(img, (0, 0, 0), Image.fromarray(np.rint(.25*shade).astype("uint8")))
    # inset 0 1px 0 rgba(255,255,255,.04): the highlight under the top edge
    top = Image.new("L", (w, h), 0)
    ImageDraw.Draw(top).line([(0, 1), (w, 1)], fill=int(0.04 * 255))
    img = over(img, (255, 255, 255), top)
    # cut to the window's shape, as the fill under it
    mask = shape(FRAME, FRAME_CUT).resize((FRAME, FRAME))
    full = Image.new("L", (w, h), 255)
    m = FRAME_CUT + 2
    full.paste(mask.crop((0, 0, m, m)), (0, 0))
    full.paste(mask.crop((FRAME - m, FRAME - m, FRAME, FRAME)), (w - m, h - m))
    a = Image.fromarray((np.asarray(img.split()[3], "float64") * np.asarray(full, "float64") / 255).astype("uint8"))
    img.putalpha(a)
    return img


def tab_surface(active, border):
    """The unselected chip is rectangular. Only the leading corner is clipped."""
    y, x = np.indices((SIDE*S, SIDE*S))
    visible = x+y >= 5*S if active else np.ones_like(x, dtype=bool)
    if border:
        visible &= (x<S) | (y<S) | (x>=(SIDE-1)*S) | (y>=(SIDE-1)*S)
    return white(Image.fromarray(visible.astype("uint8")*255).resize((SIDE, SIDE), Image.LANCZOS))


def keycap(edge=False):
    """The small rounded rectangle used by shortcuts, chart tabs and pagers."""
    mask = Image.new("L", (SIDE * S, SIDE * S))
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, SIDE * S - 1, SIDE * S - 1), radius=4 * S,
        fill=None if edge else 255, outline=255, width=S,
    )
    return white(mask.resize((SIDE, SIDE), Image.LANCZOS))


def item_edge():
    """Scale the .ico border and its 6px inset shadow together, leaving the item visible."""
    scale = 1180 / 1440
    side, pad = SIDE * S, 8 * S
    size = (side + 2 * pad,) * 2
    outer = Image.new("L", size)
    inner = Image.new("L", size)
    for mask, inset in ((outer, 0), (inner, round(scale * S))):
        lo = pad + inset
        hi = pad + side - 1 - inset
        ImageDraw.Draw(mask).rounded_rectangle((lo, lo, hi, hi), radius=round(5 * scale * S) - inset, fill=255)
    blur = inner.filter(ImageFilter.GaussianBlur(3 * scale * S))
    shadow = np.rint(.6 * (255 - np.asarray(blur)) * (np.asarray(inner) / 255))
    stroke = np.asarray(outer) - np.asarray(inner)
    ink = Image.new("RGBA", size, "#4a4a55")
    ink.putalpha(Image.fromarray(stroke))
    shade = Image.new("RGBA", size, "black")
    shade.putalpha(Image.fromarray(shadow.astype("uint8")))
    edge = Image.alpha_composite(shade, ink)
    return edge.resize((SIDE, SIDE), Image.LANCZOS, box=(pad, pad, pad + side, pad + side))


def hatch():
    """22 cycles in 256 units gives the scaled 135-degree, 10 CSS pixel repeat."""
    y, x = np.indices((256*S, 256*S))
    # Start on the inner edge of the frame. The first UI unit projects
    # slightly further in than the reference's one-pixel CSS border.
    lines = (x + y + 1 + .36*S)*22 % (256*S) < (256*S)/10
    return white(Image.fromarray(lines.astype("uint8")*255).resize((256,256), Image.LANCZOS))


def details():
    for active, name in [(True, "tab"), (False, "square")]:
        for ring in [False, True]:
            suffix = "-ring" if ring else ""
            tga(tab_surface(active, ring), MEDIA / f"Codex-{name}{suffix}.tga")
    tga(white(Image.linear_gradient("L").rotate(-90).resize((128, 2))), MEDIA / "Codex-fade.tga")
    tga(keycap(), MEDIA / "Codex-keycap.tga")
    tga(keycap(True), MEDIA / "Codex-keycap-ring.tga")
    tga(item_edge(), MEDIA / "Codex-item-ring.tga")
    tga(hatch(), MEDIA / "Codex-hatch.tga")


def shadow():
    side, pad = 128, 48
    big = Image.new("L", (side, side), 0)
    ImageDraw.Draw(big).rectangle([pad, pad, side - pad - 1, side - pad - 1], fill=255)
    return Image.merge("RGBA", (*Image.new("RGB", (side, side), (0, 0, 0)).split(), big.filter(ImageFilter.GaussianBlur(20))))


def fill(top, bottom):

    a, b = np.array(rgba(top)[:3], "float64"), np.array(rgba(bottom)[:3], "float64")
    t = ((np.arange(SIDE) + 0.5) / SIDE)[:, None, None]
    rgb = np.broadcast_to(a + (b - a) * t, (SIDE, SIDE, 3)).round().astype("uint8")
    img = Image.fromarray(np.ascontiguousarray(rgb)).convert("RGBA")
    img.putalpha(shape(SIDE, CUT))
    return img


def orb():
    """Project the summary tile's side strokes, corner glow and icon well.

    The 90px circle uses farthest-corner sizing. Its centre sits 15px from
    each inside edge. Filter the glow with the adjacent rule and the
    window material, retaining coverage at half-pixel column boundaries.
    """
    atlas = Image.new("RGBA", (256, 256))
    sx, sy = 1180 / 1440, 787 / 960
    colors = ("#7775ff", "#8cace0", "#85ca70", "#e3a008", "#ff5a4f")

    def store(image, u, v):
        bleed = np.pad(np.asarray(image), ((1, 1), (1, 1), (0, 0)), mode="edge")
        atlas.paste(Image.fromarray(bleed), (u, v))

    def edges(surface, selected):
        if selected:
            return
        for band, (span, order) in enumerate(((1114, (0, 1, 2, 3)), (1110, (2, 0, 4, 3)))):
            pitch = (span + 12) / 4
            for i, index in enumerate(order):
                left = 303 + pitch * i
                right = left + pitch - 12
                start, end = int(left + .5), int(right + .5)
                y, x = np.mgrid[172:272, start-10:end+10]
                base = surface[172:272, start-10:end+10]
                color = np.array(rgba(colors[index])[:3])
                distance = np.hypot(x + .5 - (end - 16), y + .5 - 199)
                alpha = .12 * np.clip(1 - distance / (45 * np.sqrt(2) * .7), 0, 1)[:, :, None]
                noise = gradient_dither(x, y, 1440, 12, 72)[:, :, None]
                src = channel(np.clip(color * alpha + noise, 0, 255 * alpha))
                tone = src + np.rint(24 * (1 - channel(255 * alpha) / 255))
                tone[(x == start) | (x == end - 1) | (y == 183) | (y == 260)] = 43
                # The border snaps to whole pixels before the 8px polygon clip.
                cover = np.clip(np.minimum(x + 1 - left, right - x), 0, 1)
                cover *= (x >= start) & (y >= 183) & (y < 261)
                cover *= np.clip(x + y - left - 183 - 6.5, 0, 1)
                cover *= np.clip(right + 261.375 - x - y - 8.5, 0, 1)
                source = Image.fromarray(np.rint(base + (tone - base) * cover[..., None]).astype("uint8"))
                for pos, width, u, v in (
                    (round(left * sx) - 3, 11, 13 * (4 * band + i), 144),
                    (round(right * sx) - 51, 54, 56 * i, 72 * band),
                ):
                    a = pos / sx - start + 10
                    box = (a, 147 / sy - 172, a + width / sx, 217 / sy - 172)
                    store(source.resize((width, 70), Image.Resampling.LANCZOS, box=box), u, v)

                # The icon well is composited separately from its live icon.
                # Quantize the pre-multiplied components before summing them.
                origin = int(left + 17 + .5)
                well = Image.new("RGB", (52, 52), (24, 24, 24))
                fill = tuple((np.rint(24 * .84) + np.rint(color * .16)).astype(int))
                ImageDraw.Draw(well).rounded_rectangle((8, 8, 43, 43), 2, fill)
                x0 = round((left + 17) * sx) - 3
                box = (x0 / sx - origin + 8, 164 / sy - 196,
                       (x0 + 36) / sx - origin + 8, 200 / sy - 196)
                store(well.resize((36, 36), Image.Resampling.LANCZOS, box=box),
                      38 * i + (0 if band else 104), 216 if band else 144)

    weave(header=edges)
    atlas.paste(white(radial((64, 64), 32, 32, 45.25, 45.25, 1.0)), (192, 192))
    return atlas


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
    tga(weave(), MEDIA / "Codex-weave.tga")
    tga(search_controls(), MEDIA / "Codex-search.tga")
    tga(weave(compact=True), MEDIA / "Codex-weave-small.tga")
    tga(white(shape(SIDE, CUT)), MEDIA / "Codex-round.tga")
    tga(white(clip_ring()), MEDIA / "Codex-clip-ring.tga")
    tga(white(shape(SIDE, CUT, width=1)), MEDIA / "Codex-ring.tga")
    tga(frame_fill(), MEDIA / "Codex-frame.tga")
    tga(merchant_light(), MEDIA / "Codex-merchant-light.tga")
    tga(white(shape(FRAME, FRAME_CUT, width=1)), MEDIA / "Codex-frame-ring.tga")
    tga(white(lit()), MEDIA / "Codex-frame-lit.tga")
    tga(white(glow()), MEDIA / "Codex-glow.tga")
    tga(edge_light(), MEDIA / "Codex-edge.tga")
    tga(chart_stroke(), MEDIA / "Codex-stroke.tga")
    tga(allocation_bars(), MEDIA / "Codex-allocation.tga")
    tga(table_rules(), MEDIA / "Codex-rules.tga")
    tga(weave(sides=True), MEDIA / "Codex-sides.tga")
    tga(chip_edges(), MEDIA / "Codex-chip.tga")
    tga(toolbar_buttons(), MEDIA / "Codex-toolbar.tga")
    tga(simple_controls(), MEDIA / "Codex-simple-controls.tga")
    tga(setting_switches(), MEDIA / "Codex-switch.tga")
    tga(scan_ramp(), MEDIA / "Codex-scan.tga")
    tga(window_light(), MEDIA / "Codex-window-light.tga")
    tga(window_light(simple=True), MEDIA / "Codex-simple-light.tga")
    details()
    tga(shadow(), MEDIA / "Codex-shadow.tga")
    tga(fill("#222222", "#1c1c1c"), MEDIA / "Codex-btn.tga")
    tga(fill("#5d55d6", "#5149c8"), MEDIA / "Codex-btn-primary.tga")
    tga(orb(), MEDIA / "Codex-orb.tga")
    tga(tooltip_rule(), MEDIA / "Codex-tooltip-rule.tga")
    print("wrote the kit and the window layers to", MEDIA)


if __name__ == "__main__":
    main()
