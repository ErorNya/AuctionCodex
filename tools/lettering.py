"""Build the addon's lettering from its OFL Inter faces (fonttools, freetype-py).

The game has no letter-spacing control. Keep the labels as FontStrings for
translation, colour changes and text measurement. All faces use Inter-OFL.txt.
The advances.json inputs are the advances from measure_shared.py in 2048 units per em.
"""
from copy import deepcopy
from pathlib import Path
from ctypes import byref
import freetype
from fontTools import subset
from fontTools.ttLib import TTFont, newTable
from fontTools.ttLib.tables.ttProgram import Program
from fontTools.ttLib.tables._g_l_y_f import GlyphCoordinates

MEDIA = Path(__file__).resolve().parents[1] / "ForeverFlip" / "Media"
SOURCE = MEDIA / "Inter-SemiBold.ttf"


def legible_l(font, source):
    glyphs = font["glyf"]
    name = font.getBestCmap()[ord("l")]
    original = glyphs[name]
    alternate = deepcopy(TTFont(source, recalcTimestamp=False)["glyf"]["l.ss02"])
    alternate.removeHinting()
    stem = original.xMax - original.xMin
    sx = max(1.05, stem / (alternate.coordinates[5][0] - alternate.xMin))
    sy = original.yMax / alternate.yMax
    ink = round((alternate.xMax - alternate.xMin) * sx)
    width = max(font["hmtx"][name][0], ink + 234)
    left = round((width - ink) * .59)
    alternate.coordinates = GlyphCoordinates([
        (round((x - alternate.xMin) * sx) + left, round(y * sy)) for x, y in alternate.coordinates
    ])
    alternate.recalcBounds(glyphs)
    glyphs[name] = alternate
    font["hmtx"][name] = width, left


def text_face(weight):
    source = MEDIA / ("Inter-" + weight + ".ttf")
    font = TTFont(source, recalcTimestamp=False)
    family = "Codex " + weight
    for key, value in {1: family, 2: "Regular", 3: family+" 1.0", 4: family, 6: family.replace(" ", ""), 16: family, 17: "Regular"}.items():
        font["name"].setName(value, key, 3, 1, 0x409)
    legible_l(font, source)
    font.save(MEDIA / ("Codex-" + weight + ".ttf"))


def build(brand):
    font = TTFont(SOURCE, recalcTimestamp=False)
    units = font["head"].unitsPerEm
    family = "Codex Display" if brand else "Codex Caption"
    opt = subset.Options()
    opt.layout_features = []
    opt.hinting = False
    opt.name_IDs = [0, 1, 2, 3, 4, 5, 6, 13, 14]
    tool = subset.Subsetter(options=opt)
    if brand:
        tool.populate(text=" FOREVERFLIP")
    else:
        tool.populate(unicodes=[c for c in font.getBestCmap() if c < 0x530 or 0x1e00 <= c < 0x2300])
    tool.subset(font)
    for tag in ("GPOS", "GSUB", "GDEF", "kern"):
        if tag in font:
            del font[tag]
    names = font["name"]
    for key, value in {1: family, 2: "Regular", 3: family+" 1.0", 4: family, 6: family.replace(" ", "")}.items():
        names.setName(value, key, 3, 1, 0x409)
    glyphs = font["glyf"]
    metrics = font["hmtx"].metrics
    face = freetype.Face(str(SOURCE))
    if brand:
        # Match the spacing of the Forever Flip outline in tools/icons/wordmark.svg.
        grid_metrics(font)
        # Advance, ink width and optical centre in 17-unit design space.
        display = {
            " ": (6.4, 0, 0), "F": (13, 10.8, 6.5), "O": (16, 13.5, 8),
            "R": (15, 12.3, 7.5), "E": (13, 10.5, 6.5), "V": (15, 13.6, 7.5),
            "L": (12, 10, 6), "I": (6, 3.5, 3), "P": (14, 11.6, 7),
        }
        # Heavy display faces carry more weight in the stems than in
        # their crossbars. Keep the cap line independent of that weight.
        stem, bar = round(.106 * units), round(.068 * units)
        cap_scale = 12.25 * units / (17 * (font["OS/2"].sCapHeight + bar))
    for code, name in font.getBestCmap().items():
        if not (32 <= code < 127 or 0x400 <= code < 0x500):
            continue
        glyph = glyphs[name]
        old, left = metrics[name]
        if brand:
            advance, ink, center = display[chr(code)]
        width = round(units * advance / 17) if brand else round(units * .719)
        if glyph.numberOfContours == 0:
            metrics[name] = width, left
            continue
        if glyph.isComposite():
            continue
        face.load_char(chr(code), freetype.FT_LOAD_NO_SCALE | freetype.FT_LOAD_NO_HINTING)
        outline = face.glyph.outline
        if brand:
            if freetype.FT_Outline_EmboldenXY(byref(outline._FT_Outline), stem, bar):
                raise RuntimeError(name)
        points = outline.points
        assert len(points) == len(glyph.coordinates)
        lo, hi = min(x for x, y in points), max(x for x, y in points)
        if brand:
            sx, sy = ink * units / (17 * (hi - lo)), cap_scale
            dx = (center - ink / 2) * units / 17 - lo * sx
            dy = -.4 * units / 17
        else:
            sx, sy = min(1, (width - .09 * units) / (hi - lo)), .93
            dx, dy = (width - (hi-lo)*sx)/2 - lo*sx, 0
        glyph.coordinates = GlyphCoordinates([(round(x*sx+dx), round(y*sy+dy)) for x,y in points])
        glyph.recalcBounds(glyphs)
        metrics[name] = width, glyph.xMin
    if not brand:
        legible_l(font, SOURCE)
    font.save(MEDIA / (family.replace(" ", "-") + ".ttf"))


def caption(chart=False):
    """Cascadia Mono semibold plus spacing for labels (SIL OFL, Cascadia-OFL.txt)."""
    from fontTools.varLib.instancer import instantiateVariableFont
    weight, tracking = 650, .12 if chart else .14
    source = TTFont(MEDIA / "CascadiaMono.ttf", recalcTimestamp=False)
    opts = subset.Options()
    opts.hinting = False
    opts.layout_features = []
    opts.name_IDs = [0, 1, 2, 3, 4, 5, 6, 13, 14]
    tool = subset.Subsetter(options=opts)
    tool.populate(unicodes=[c for c in source.getBestCmap() if c < 0x530 or 0x1e00 <= c < 0x2300])
    tool.subset(source)
    font = instantiateVariableFont(source, {"wght": weight}, inplace=True)
    family = "Codex Chart" if chart else "Codex Mono"
    for key, value in {1: family, 2: "Regular", 3: family+" 1.0", 4: family, 6: family.replace(" ", "-")}.items():
        font["name"].setName(value, key, 3, 1, 0x409)
    em = font["head"].unitsPerEm
    for name,(width,left) in list(font["hmtx"].metrics.items()):
        if width <= 0:
            continue
        font["hmtx"].metrics[name] = (width + round(em * tracking), left)
    if chart:
        # The smaller chart selectors need a full cap height at eight
        # units. Scale the outlines before TrueType grid fitting.
        glyphs = font["glyf"]
        for name in font.getGlyphOrder():
            glyph = glyphs[name]
            if glyph.isComposite():
                for component in glyph.components:
                    if hasattr(component, "y"):
                        component.y = round(component.y * 1.08)
            elif glyph.numberOfContours:
                glyph.coordinates = GlyphCoordinates([(x, round(y * 1.08)) for x, y in glyph.coordinates])
    font.save(MEDIA / (family.replace(" ", "-") + ".ttf"))


def grid_metrics(font):
    """Use the measured horizontal metrics at small sizes.

    Our reshaped outlines no longer have Inter's original hint instructions.
    Set the standard TrueType rounding mode explicitly, with no point moves.
    This keeps grid fitting from inflating narrow advances like t and f.
    """
    for tag in ("fpgm", "prep"):
        font[tag] = newTable(tag)
        font[tag].program = Program()
        font[tag].program.fromAssembly(["RTG[ ]"])


def body(file, ratio, weight, height=1.0, grid=False):
    """Match measured advances in em, using only the supplied Inter outlines."""
    import json

    widths = json.loads(Path(__file__).with_name("advances.json").read_text())
    source = MEDIA / "Inter-Regular.ttf"
    font = TTFont(source, recalcTimestamp=False)
    options = subset.Options()
    options.hinting = False
    options.layout_features = []
    options.name_IDs = [0, 1, 2, 3, 4, 5, 6, 13, 14]
    tool = subset.Subsetter(options=options)
    tool.populate(unicodes=font.getBestCmap().keys())
    tool.subset(font)
    if grid:
        grid_metrics(font)
    family = "Codex " + file
    for key, value in {1: family, 2: "Regular", 3: family+" 1.0", 4: family, 6: family.replace(" ", "")}.items():
        font["name"].setName(value, key, 3, 1, 0x409)
    glyphs = font["glyf"]
    metrics = font["hmtx"].metrics
    face = freetype.Face(str(source))
    updated = set()
    for code, name in font.getBestCmap().items():
        if str(code) not in widths or name in updated:
            continue
        updated.add(name)
        glyph = glyphs[name]
        old, left = metrics[name]
        width = round(widths[str(code)] * ratio)
        # The 15.5 CSS pixel body projects to 12.70 px. At twelve
        # units the word space and the d/g/q bowls each fall just
        # below half a pixel. Round those ties up on the native grid.
        if file == "Body" and chr(code) in " dgq":
            width += 8
        if old <= 0 or width <= 0 or width > (1.65 if grid and code == 49 else 1.4)*old or width < .67*old:
            continue
        if glyph.numberOfContours == 0:
            metrics[name] = width, left
            continue
        if glyph.isComposite():
            continue
        face.load_char(chr(code), freetype.FT_LOAD_NO_SCALE | freetype.FT_LOAD_NO_HINTING)
        outline = face.glyph.outline
        if weight and freetype.FT_Outline_Embolden(byref(outline._FT_Outline), weight):
            raise RuntimeError(name)
        points = outline.points
        assert len(points) == len(glyph.coordinates)
        # Centre narrow numerals (in particular 1) on the same advance
        # as the other digits without widening the stroke.
        sx = width/(old+weight)
        if grid and 48 <= code <= 57:
            sx = min(1, sx)
        dx = (width - (old+weight)*sx) / 2
        glyph.coordinates = GlyphCoordinates([(round(x*sx+dx), round(y*height)) for x,y in points])
        glyph.recalcBounds(glyphs)
        metrics[name] = width, glyph.xMin
    legible_l(font, source)
    font.save(MEDIA / ("Codex-"+file+".ttf"))


if __name__ == "__main__":
    text_face('Regular')
    text_face('SemiBold')
    build(True)
    build(False)
    caption()
    caption(chart=True)
    # Compensate for rounding down at the two primary text sizes.
    body("Body", 15.5 * 1180 / 1440 / 12, 12, .96, grid=True)
    body("Small", 11.25 / 11, 12, .96, grid=True)
    # The 14.5 px status line projects to just under 12 units. The
    # compact window instead projects the stacked figures above 1:1.
    body("Status", .977, 38, 1.02, grid=True)
    body("Figures", 1.059, 16, .96, grid=True)
    # Merchant has a wider, shorter viewport. Its four offer lines have
    # room for the original advances and a lower cap height.
    body("Merchant", 14 * 600 / 660 / 10, 28, .90)
