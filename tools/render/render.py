"""Draws the addon's own windows without the game: the real Lua (UI.lua, UITheme.lua ...) runs against the
simulated client of tests/mock.lua, whose widgets remember their anchors, sizes, textures and texts
(render_patch.lua); this file lays them out like the game does and paints them with the real pictures
(ForeverFlip/Media/Codex-*.tga). What it cannot show: the game's own windows and pictures (atlases),
its fonts, and anything that needs the client; those places stay empty here.

    python tools/render/render.py OUT.png [what]

what: expert (Deals, default), simple, details (export, history, tooltip and confirmation), merchant
(merchant:goods, merchant:buyback for those tabs).
"""

import math
import pathlib
import re
import sys

import lupa.lua51 as lupa
from PIL import Image, ImageDraw, ImageFont

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent
ADDON = ROOT / "ForeverFlip"
TESTS = ROOT / "tests"
# Arial stands in for the game's own fonts; where it is missing (Linux CI) the addon's Carlito does.
FONT_FILE = "C:/Windows/Fonts/arial.ttf"
if not pathlib.Path(FONT_FILE).is_file():
    FONT_FILE = str(ADDON / "Media" / "Carlito-Regular.ttf")
FONT_BOLD = "C:/Windows/Fonts/arialbd.ttf"
LAYERS = {"BACKGROUND": 0, "BORDER": 1, "ARTWORK": 2, "OVERLAY": 3}


LUA = None


def load():
    global LUA, RAW
    lua = LUA = lupa.LuaRuntime(unpack_returned_tuples=True)
    RAW = None
    lua.execute((TESTS / "mock.lua").read_text(encoding="utf-8"))
    lua.execute((HERE / "render_patch.lua").read_text(encoding="utf-8"))
    # Text is measured with the real font, as the game does: the tabs, buttons and chips the addon sizes
    # to their words come out as wide as in the game.
    measure = Layout(lua)
    lua.globals().RENDER_MEASURE = lambda w: measure.text_width(w)
    lua.execute("enableHooks()")
    toc = (ADDON / "ForeverFlip.toc").read_text(encoding="utf-8")
    for line in toc.splitlines():
        if line.strip().endswith(".lua") and not line.startswith("#"):
            lua.execute((ADDON / line.strip().replace("\\", "/")).read_text(encoding="utf-8"))
    lua.execute("fire('ADDON_LOADED','ForeverFlip')")
    lua.execute("local s=ForeverFlip.db.settings;s.sniper=false;s.mode='expert'")
    lua.execute("ForeverFlip.db.introSeen=true ForeverFlip.db.seenVersion=ForeverFlip.version")
    return lua


RAW = None


def get(t, key, default=None):
    """A field the widget really has (the simulated widgets answer any missing name with a function)."""
    global RAW
    if RAW is None:
        RAW = LUA.eval("rawget")
    v = RAW(t, key)
    return default if v is None else v


class Layout:
    def __init__(self, lua):
        self.lua = lua
        self.cache = {}
        self.fonts = {}
        # lupa hands out a new Python object for every read of the same Lua table, and those objects compare
        # by identity, so the cache needs the table's own number: without it every anchor was worked out again
        # from the root, a quarter of a million times for one picture of the addon.
        self.ident = lua.eval(
            "(function() local ids, n = setmetatable({}, {__mode = 'k'}), 0 "
            "return function(t) local i = ids[t] if not i then n = n + 1 i = n ids[t] = i end return i end end)()"
        )

    def font_of(self, w):
        """(file, size, flags, colour) of a font string or a button's text."""
        f = get(w, "font")
        obj = get(w, "fontObject") or get(w, "normalFont")
        file = size = flags = None
        colour = get(w, "textColor")
        if f:
            file, size, flags = f[1], f[2], f[3]
        if obj:
            of = get(obj, "font")
            if of and file is None:
                file, size, flags = of[1], of[2], of[3]
            if colour is None and get(obj, "textColor"):
                colour = obj["textColor"]
        c = (255, 255, 255, 255)
        if colour:
            c = tuple(int(round(colour[i] * 255)) for i in (1, 2, 3)) + (int(round((colour[4] or 1) * 255)),)
        return (file or "Fonts\\FRIZQT__.TTF", size or 12, flags or "", c)

    def pil_font(self, file, size):
        # The addon's own fonts (Inter, Cascadia Mono, Carlito) are drawn from their files in Media/.
        own_file = ADDON / "Media" / str(file).replace("/", "\\").split("\\")[-1]
        if "FOREVERFLIP\\MEDIA\\" in str(file).replace("/", "\\").upper() and own_file.is_file():
            k = (str(own_file), size)
            if k not in self.fonts:
                self.fonts[k] = ImageFont.truetype(str(own_file), max(int(round(size)), 6))
            return self.fonts[k]
        own = "CARLITO" in str(file).upper()
        narrow = "ARIALN" in str(file).upper()
        weight = "Bold" if "BOLD" in str(file).upper() else "Regular"
        k = (own, narrow, weight, size)
        if k not in self.fonts:
            if own:
                path = ADDON / "Media" / ("Carlito-%s.ttf" % weight)
                self.fonts[k] = ImageFont.truetype(str(path), max(int(round(size)), 6))
            else:
                self.fonts[k] = ImageFont.truetype(FONT_FILE, max(int(round(size * (0.9 if narrow else 1.0))), 6))
        return self.fonts[k]

    def text_width(self, w):
        raw = str(get(w, "text", "") or "")
        txt = strip_codes(raw)
        parent = get(w, "parent")
        if not txt and parent is not None and get(parent, "fontString") is not None and self.ident(get(parent, "fontString")) == self.ident(w):
            # In the game a button's caption is its font string's text; the mock keeps it on the
            # button, so the font string (and what is anchored to it) takes the button's caption.
            raw = str(get(parent, "text", "") or "")
            txt = strip_codes(raw)
            file, size, _, _ = self.font_of(parent)
            return self.pil_font(file, size).getlength(txt) + self.pictures(raw, size) if txt else 0
        file, size, _, _ = self.font_of(w)
        return self.pil_font(file, size).getlength(txt) + self.pictures(raw, size) if txt else 0

    @staticmethod
    def pictures(raw, size):
        """The width the game gives the pictures in a text (|T...|t, the coins): their own width, or the
        font's height when it is 0, and the 2 px the coin strings leave beside them."""
        total = 0
        for m in re.finditer(r"\|T[^|]*?(?::(\d+))?(?::(\d+))?[^|]*\|t", raw):
            dims = re.search(r":(\d+):(\d+)", m.group(0))
            wide = int(dims.group(1)) if dims and int(dims.group(1)) else size
            total += wide + 2
        return total

    def rect(self, w, stack=()):
        k = self.ident(w)
        if k in self.cache:
            return self.cache[k]
        if k in stack:
            return (0, 0, 0, 0)
        stack = stack + (k,)
        parent = get(w, "parent")
        # An addon may keep its own `points` field on a frame (Cell does); only anchors SetPoint made count.
        pts = get(w, "points")
        points = [p for p in pts.values() if lupa.lua_type(p) == "table" and isinstance(p["point"], str)] if lupa.lua_type(pts) == "table" else []
        width, height = get(w, "width"), get(w, "height")
        kind = get(w, "kind")
        if kind == "FontString":
            if not width:
                width = self.text_width(w)
            if not height:
                height = self.font_of(w)[1] * 1.2
        if not points:
            pr = self.rect(parent, stack) if parent is not None else (0, 0, 0, 0)
            r = (pr[0], pr[1], pr[0] + (width or 0), pr[1] + (height or 0))
            self.cache[k] = r
            return r
        xs, ys = {}, {}
        for p in points:
            rel = p["rel"] or parent
            rr = self.rect(rel, stack) if rel is not None else (0, 0, 1024, 768)
            if p["point"] == "ALL":
                self.cache[k] = rr
                return rr
            hx = {"LEFT": rr[0], "RIGHT": rr[2], "CENTER": (rr[0] + rr[2]) / 2}
            vy = {"TOP": rr[1], "BOTTOM": rr[3], "CENTER": (rr[1] + rr[3]) / 2}
            hp, vp = split(p["relPoint"])
            ax, ay = hx[hp] + (p["x"] or 0), vy[vp] - (p["y"] or 0)
            hm, vm = split(p["point"])
            xs[hm], ys[vm] = ax, ay
        if "LEFT" in xs and "RIGHT" in xs:
            x0, x1 = xs["LEFT"], xs["RIGHT"]
        elif "LEFT" in xs:
            x0 = xs["LEFT"]
            x1 = x0 + (width or 0)
        elif "RIGHT" in xs:
            x1 = xs["RIGHT"]
            x0 = x1 - (width or 0)
        else:
            c = xs["CENTER"]
            x0, x1 = c - (width or 0) / 2, c + (width or 0) / 2
        if "TOP" in ys and "BOTTOM" in ys:
            y0, y1 = ys["TOP"], ys["BOTTOM"]
        elif "TOP" in ys:
            y0 = ys["TOP"]
            y1 = y0 + (height or 0)
        elif "BOTTOM" in ys:
            y1 = ys["BOTTOM"]
            y0 = y1 - (height or 0)
        else:
            c = ys["CENTER"]
            y0, y1 = c - (height or 0) / 2, c + (height or 0) / 2
        r = (x0, y0, x1, y1)
        self.cache[k] = r
        return r


def split(point):
    h = "LEFT" if "LEFT" in point else "RIGHT" if "RIGHT" in point else "CENTER"
    v = "TOP" if "TOP" in point else "BOTTOM" if "BOTTOM" in point else "CENTER"
    return h, v


def strip_codes(text):
    text = re.sub(r"\|c[0-9a-fA-F]{8}", "", text)
    text = re.sub(r"\|H.*?\|h|\|h", "", text).replace("|r", "")
    return re.sub(r"\|T.*?\|t", "  ", text)


COINS = {"gold": (245, 194, 44), "silver": (201, 201, 214), "copper": (208, 122, 60)}


TEX = {}


def texture_file(path):
    name = str(path).replace("/", "\\").split("\\")[-1]
    p = ADDON / "Media" / (name if name.lower().endswith(".tga") else name + ".tga")
    if "Media" in str(path) and p.exists():
        if p not in TEX:
            TEX[p] = Image.open(p).convert("RGBA")
        return TEX[p]
    return None


def nine(src, margins, w, h, z):
    """A texture the client slices (SetTextureSliceMargins): the corners keep their size, the edges
    and the middle stretch."""
    sw, sh = src.size
    l, t, r, b = (int(margins[i]) for i in (1, 2, 3, 4))
    dl, dt, dr, db = (max(1, int(round(v * z))) for v in (l, t, r, b))
    if dl + dr > w:
        dl = dr = w // 2
    if dt + db > h:
        dt = db = h // 2
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    xs, dxs = [0, l, sw - r, sw], [0, dl, w - dr, w]
    ys, dys = [0, t, sh - b, sh], [0, dt, h - db, h]
    for i in range(3):
        for j in range(3):
            dw, dh = dxs[i + 1] - dxs[i], dys[j + 1] - dys[j]
            if dw <= 0 or dh <= 0:
                continue
            part = src.crop((xs[i], ys[j], xs[i + 1], ys[j + 1])).resize((dw, dh), Image.LANCZOS)
            out.paste(part, (dxs[i], dys[j]))
    return out


def rotated_texture(src, box, angle, canvas):
    """Draw a centre-rotated texture directly from its texels, before rounding its screen position."""
    x0, y0, x1, y1 = box
    w, h = x1 - x0, y1 - y0
    if w <= 0 or h <= 0 or not math.isfinite(angle):
        return None
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    c, s = math.cos(angle), math.sin(angle)
    rx, ry = (abs(c) * w + abs(s) * h) / 2, (abs(s) * w + abs(c) * h) / 2
    left, top = max(0, math.floor(cx - rx)), max(0, math.floor(cy - ry))
    width = min(canvas[0], math.ceil(cx + rx)) - left
    height = min(canvas[1], math.ceil(cy + ry)) - top
    if width <= 0 or height <= 0:
        return None
    # Supersample small pieces (including horizontal ones) to cover fractional endpoints.
    # Map each screen sample back to the original texture. Screen y grows down, WoW y grows up.
    n = 4 if width * height <= 65536 else 1
    dx, dy = left - cx, top - cy
    u, v = src.width / w, src.height / h
    matrix = (
        c * u / n, -s * u / n, src.width / 2 + (c * dx - s * dy) * u,
        s * v / n, c * v / n, src.height / 2 + (s * dx + c * dy) * v,
    )
    out = src.transform((width * n, height * n), Image.Transform.AFFINE, matrix, Image.Resampling.BILINEAR)
    if n > 1:
        out = out.resize((width, height), Image.Resampling.BOX)
    return out, left, top


class Painter:
    def __init__(self, lua, size, zoom=1.0):
        self.lay = Layout(lua)
        self.z = zoom
        self.img = Image.new("RGBA", (int(size[0] * zoom), int(size[1] * zoom)), (58, 40, 22, 255))
        self.lua = lua

    def box(self, w):
        """A widget's rectangle in the picture's pixels (the game's units times the zoom)."""
        return tuple(v * self.z for v in self.lay.rect(w))

    def draw_frame(self, w, alpha=1.0):
        if get(w, "shown") is False:
            return
        a = alpha * (1.0 if get(w, "alpha") is None else get(w, "alpha"))
        if a <= 0:
            return
        regions = sorted(
            (get(w, "regions") or {}).values(),
            key=lambda r: (LAYERS.get(get(r, "layer", "ARTWORK"), 2), get(r, "sub", 0)),
        )
        for r in regions:
            self.draw_region(r, a)
        kind = get(w, "kind")
        if kind in {"Button", "EditBox"} and get(w, "text"):
            # A table header's text sits in its own anchored, justified string (the template's Text).
            fs = get(w, "Text") if kind == "Button" else None
            if fs is not None and get(fs, "points") and get(fs, "justify"):
                rawset = LUA.eval("rawset")
                rawset(fs, "text", get(w, "text"))
                self.draw_text(fs, a)
                rawset(fs, "text", None)
            elif kind == "Button" and get(w, "fontString") is not None and get(get(w, "fontString"), "points"):
                # A caption the addon anchored itself (moved right of an icon, T.buttonIcon) is drawn where
                # its font string stands, in the button's font, as the game does.
                fs = get(w, "fontString")
                rawset = LUA.eval("rawset")
                own = get(fs, "font"), get(fs, "fontObject")
                rawset(fs, "text", get(w, "text"))
                if own[0] is None and own[1] is None:
                    rawset(fs, "fontObject", get(w, "normalFont"))
                if not get(fs, "justify"):
                    rawset(fs, "justify", "CENTER")
                    self.draw_text(fs, a)
                    rawset(fs, "justify", None)
                else:
                    self.draw_text(fs, a)
                rawset(fs, "text", None)
                rawset(fs, "fontObject", own[1])
            else:
                self.draw_text(w, a, centre=kind == "Button")
        # A scroll frame shows its child only inside its own box, as the game clips it: drawn whole, the
        # Settings pages ran far below the window.
        clip = get(w, "kind") == "ScrollFrame" or get(w, "scrollChild") is not None
        before = self.img.copy() if clip else None
        for c in (get(w, "children") or {}).values():
            self.draw_frame(c, a)
        if clip:
            x0, y0, x1, y1 = self.box(w)
            W, H = self.img.size
            x0, y0 = max(0, int(round(x0))), max(0, int(round(y0)))
            x1, y1 = min(W, int(round(x1))), min(H, int(round(y1)))
            if x1 > x0 and y1 > y0:
                before.paste(self.img.crop((x0, y0, x1, y1)), (x0, y0))
            self.img = before

    def draw_region(self, r, alpha):
        if get(r, "shown") is False or get(r, "layer") == "HIGHLIGHT":
            return
        a = alpha * (1.0 if get(r, "alpha") is None else get(r, "alpha"))
        if a <= 0:
            return
        if get(r, "kind") == "FontString":
            self.draw_text(r, a)
            return
        box = self.box(r)
        rotation = get(r, "rotation")
        x0, y0, x1, y1 = (int(round(v)) for v in box)
        w, h = x1 - x0, y1 - y0
        if rotation is not None:
            w, h = max(1, w), max(1, h)
        if w <= 0 or h <= 0:
            return
        tex, colour, grad = get(r, "tex"), get(r, "color"), get(r, "gradient")
        piece = None
        if tex:
            src = texture_file(tex)
            if src is None:
                # one of the game's own pictures (an item icon): a stand-in square
                if 8 <= w <= 40 and 8 <= h <= 40:
                    d = ImageDraw.Draw(self.img)
                    d.rectangle([x0, y0, x1 - 1, y1 - 1], fill=(70, 78, 60), outline=(120, 120, 120))
                return
            coord = get(r, "coord")
            if coord:
                sw, sh = src.size
                left, right = (round(coord[i] * sw) for i in (1, 2))
                top, bottom = (round(coord[i] * sh) for i in (3, 4))
                src = src.crop((min(left, right), min(top, bottom), max(left, right), max(top, bottom)))
                if left > right:
                    src = src.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
                if top > bottom:
                    src = src.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
            slice_ = get(r, "slice")
            if slice_:
                piece = nine(src, slice_, w, h, self.z)
            elif rotation is not None:
                piece = src
            else:
                piece = src.resize((w, h), Image.LANCZOS)
            v = get(r, "vertex")
            if v:
                piece = Image.merge(
                    "RGBA",
                    [piece.getchannel(i).point(lambda p, f=v[i + 1]: int(p * f)) for i in range(3)] + [piece.getchannel(3)],
                )
                a *= v[4] if v[4] is not None else 1
        elif grad:
            lo, hi = grad[2], grad[3]
            piece = Image.new("RGBA", (w, h))
            d = ImageDraw.Draw(piece)
            for y in range(h):
                t = y / max(h - 1, 1)
                col = tuple(int(round(255 * (hi[k] + (lo[k] - hi[k]) * t))) for k in ("r", "g", "b"))
                # the colours' own alpha, as the game blends them (a wash fading out)
                ha, la = (hi["a"] if hi["a"] is not None else 1), (lo["a"] if lo["a"] is not None else 1)
                d.line([(0, y), (w, y)], fill=col + (int(round(255 * (ha + (la - ha) * t))),))
        elif colour:
            piece = Image.new("RGBA", (w, h), tuple(int(round(colour[i] * 255)) for i in (1, 2, 3)) + (255,))
            a *= colour[4]
        if piece is None:
            return
        if rotation is not None:
            rotated = rotated_texture(piece, box, rotation, self.img.size)
            if rotated is None:
                return
            piece, x0, y0 = rotated
        if a < 1:
            piece.putalpha(piece.getchannel(3).point(lambda p: int(p * a)))
        self.img.alpha_composite(piece, (max(x0, 0), max(y0, 0))) if x0 >= 0 and y0 >= 0 else self.img.paste(piece, (x0, y0), piece)

    def wrap(self, w, txt):
        """The lines the game shows for a font string with a width: broken at spaces to fit, as many as
        its height or SetMaxLines allows (the last one is then cut with "..." by draw_line)."""
        if not get(w, "isFontString") or get(w, "wordWrap") is False:
            return txt.split(chr(10))
        if not (get(w, "width") or len(get(w, "points") or {}) >= 2):
            return txt.split(chr(10))
        x0, y0, x1, y1 = self.box(w)
        room = x1 - x0
        if room <= 0:
            return txt.split(chr(10))
        file, size, _, _ = self.lay.font_of(w)
        size = size * self.z
        font = self.lay.pil_font(file, size)
        code = re.compile(r"\|c[0-9a-fA-F]{8}|\|r|\|H.*?\|h|\|h|\|T.*?\|t")

        def width(t):
            # A texture in the text (a coin) is about one letter high and wide.
            return font.getlength(code.sub("", t)) + size * 0.9 * len(re.findall(r"\|T.*?\|t", t))

        out = []
        for para in txt.split(chr(10)):
            line, colour = "", ""
            for word in para.split(" "):
                probe = (line + " " + word) if line else word
                if line and width(probe) > room:
                    out.append(line)
                    line = colour + word
                else:
                    line = probe
                for c in re.findall(r"\|c[0-9a-fA-F]{8}|\|r", word):
                    colour = "" if c == "|r" else c
            out.append(line)
        most = get(w, "maxLines") or 0
        height = get(w, "height")
        if height:
            fit = max(1, int((y1 - y0 + size * 0.3) // (size * 1.18)))
            most = min(most, fit) if most else fit
        if most and len(out) > most:
            out = out[: most - 1] + [" ".join(out[most - 1 :])]
        return out

    def draw_text(self, w, alpha, centre=False):
        txt = str(get(w, "text", ""))
        if not txt:
            return
        lines = self.wrap(w, txt)
        if len(lines) > 1:
            # Several lines: each one under the last, from the top of the box.
            size = self.lay.font_of(w)[1] * self.z
            for n, line in enumerate(lines):
                self.draw_line(w, alpha, line, centre, n * size * 1.18 - (len(lines) - 1) * size * 0.59 if centre else n * size * 1.18, multi=True)
            return
        self.draw_line(w, alpha, txt, centre, 0)

    def draw_line(self, w, alpha, txt, centre, dy, multi=False):
        file, size, flags, colour = self.lay.font_of(w)
        size = size * self.z
        if centre:
            fs = get(w, "fontString")
            if fs is not None and get(fs, "textColor"):
                _, _, _, colour = self.lay.font_of(fs)
        font = self.lay.pil_font(file, size)
        x0, y0, x1, y1 = self.box(w)
        txt = re.sub(r"\|H.*?\|h|\|h", "", txt)
        parts = re.split(r"(\|c[0-9a-fA-F]{8}|\|r|\|T.*?\|t)", txt)
        runs, cur = [], colour
        for p in parts:
            if re.fullmatch(r"\|c[0-9a-fA-F]{8}", p):
                cur = tuple(int(p[4 + i : 6 + i], 16) for i in (0, 2, 4)) + (255,)
            elif p == "|r":
                cur = colour
            elif p.startswith("|T"):
                rule = re.search(r"Codex-tooltip-rule:2:(\d+)\|t", p)
                icon = re.search(r"Codex-icons:(\d+):\d+:0:(-?\d+):512:512:(\d+):(\d+):(\d+):(\d+):(\d+):(\d+):(\d+)\|t$", p)
                if rule:
                    runs.append(("rule", int(rule[1])))
                elif icon:
                    runs.append(("icon", tuple(int(v) for v in icon.groups())))
                else:
                    kind = "gold" if "Gold" in p else "silver" if "Silver" in p else "copper" if "Copper" in p else None
                    dims = re.search(r"\.?:(\d+):(\d+)", p)
                    runs.append(("coin", (kind, int(dims[1]) * self.z if dims and int(dims[1]) else None)))
            elif p:
                runs.append((p, cur))
        room = None
        if not multi and (get(w, "width") or len(get(w, "points") or {}) >= 2):
            room = x1 - x0
        def length(run):
            if run[0] == "rule":
                return run[1] * self.z
            if run[0] == "icon":
                return run[1][0] * self.z
            if run[0] == "coin":
                return (run[1][1] + 2 * self.z) if run[1][1] else size * 0.9
            return font.getlength(run[0])
        total = sum(length(r) for r in runs)
        if room is not None and total > room:
            # cut the text to the room, as the game does (the last letters become "...")
            out, used = [], 0
            for t, c in runs:
                if t in {"coin", "rule", "icon"}:
                    used += length((t, c))
                    out.append((t, c))
                    continue
                keep = ""
                for ch in t:
                    if used + font.getlength(keep + ch + "...") > room:
                        break
                    keep += ch
                out.append((keep + "...", c))
                used += font.getlength(keep + "...")
                break
            runs, total = out, sum(length(r) for r in out)
        j = get(w, "justify", "CENTER" if centre else "LEFT")
        x = x0 if j == "LEFT" else x1 - total if j == "RIGHT" else (x0 + x1) / 2 - total / 2
        y = ((y0 + size * 0.6) if multi and not centre else (y0 + y1) / 2 - size * 0.55) + dy
        d = ImageDraw.Draw(self.img)
        for t, c in runs:
            if t == "rule":
                image = texture_file("ForeverFlip/Media/Codex-tooltip-rule.tga").resize((max(1, round(c * self.z)), 2), Image.LANCZOS)
                self.img.alpha_composite(image, (round(x), round(y + size * 0.62)))
                x += c * self.z
                continue
            if t == "icon":
                side, offset_y, l, r, top, b, cr, cg, cb = c
                px = max(1, round(side * self.z))
                image = texture_file("ForeverFlip/Media/Codex-icons.tga").crop((l, top, r, b)).resize((px, px), Image.LANCZOS)
                image = Image.merge("RGBA", [image.getchannel(i).point(lambda v, f=f: v * f // 255) for i, f in enumerate((cr, cg, cb))] + [image.getchannel(3)])
                centre_y = y + font.getmetrics()[0] - size * 0.3 - offset_y * self.z
                self.img.alpha_composite(image, (max(0, round(x)), max(0, round(centre_y - px / 2))))
                x += px
                continue
            if t == "coin":
                col = COINS.get(c[0], (200, 200, 200))
                r = c[1] * 0.42 if c[1] else size * 0.36
                cy = y + size * 0.62
                x0 = x + (2 * self.z if c[1] else 1)
                d.ellipse([x0, cy - r, x0 + 2 * r, cy + r], fill=col, outline=tuple(int(v * 0.6) for v in col))
                x += length((t, c))
                continue
            d.text((x, y), t, font=font, fill=c[:3] + (int(c[3] * alpha),))
            x += font.getlength(t)


# Auctions for the simulated house: cheap commodities, some gear: a full scan finds deals in them.
DATA = """
local s=ForeverFlip.db.settings
s.autoVerify=false;s.autoScan=false;s.vendorMinDeal=0;s.vendorMinROI=0
local goods={{'Raw Tooth',695,13,28},{'Rich Oil',13,498,898},{'Garden Stone',10,1566,1999},
 {'Copper Slime',21,100,159},{'Magnetite',173,106,124},{'Swiftthistle',4,345,939},{'Minor Potion',138,68,88},
 {'Thick Hide',32,248,328},{'Linen Cloth',90,60,100},{'Silk Cloth',44,380,520}}
for i,g in ipairs(goods) do
    addItem(100+i,g[1],g[4],'commodity')
    addAuction(100+i,g[3],g[2])
end
addItem(200,'Belt of the Whale',9000,'gear');addAuction(200,5000,1,'Seller','Belt of the Whale')
addItem(201,'Glimmering Gloves',8800,'gear');addAuction(201,3000,1,'Seller','Glimmering Gloves')
-- Resale deals with sales seen, so Resale, Sure, Est./day and the chart have something to show: a few
-- cheap units under a wall that sells just below it every day.
local resale={{301,'Heavy Hide',60,560,12,840,30,839,22},{302,'Wool Cloth',8,30,80,61,200,60,300},
    {303,'Iron Bar',50,280,20,410,40,409,40}}
for _,r in ipairs(resale) do
    addItem(r[1],r[2],r[3],'commodity');addAuction(r[1],r[4],r[5]);addAuction(r[1],r[6],r[7])
end
-- The bags hold things to sell, and two of your auctions are on sale, one of them undercut.
putBag(0,1,301,6);putBag(0,2,302,40);putBag(0,3,108,8)
owned={{auctionID=901,itemKey={itemID=302},itemLink=link(302),quantity=20,buyoutAmount=70,status=0,timeLeftSeconds=43200},
    {auctionID=902,itemKey={itemID=303},itemLink=link(303),quantity=10,buyoutAmount=400,status=0,timeLeftSeconds=86400}}
fullScan()
local F,M,D=ForeverFlip,ForeverFlip.Market,ForeverFlip.Deals
local history=F.Data.market(F.db,F.Engine.scope()).history
local list={}
for _,d in ipairs(D.list) do list[#list+1]=d end
for _,r in ipairs(resale) do
    local key='c:'..r[1]
    local h=history[key] or {}
    M.recordSales(h,{[r[8]]=r[9]},24*3600,now);h.sales.pairs=4
    history[key]=h
    local rows={{unit=r[4],qty=r[5]},{unit=r[6],qty=r[7]}}
    local d=D.evaluate({key=key,kind='commodity',id=r[1],link=link(r[1]),market=r[6],rows=rows},r[3],h,now)
    if d then list[#list+1]=d end
end
D.replace(list,F.Engine.scope())
F.Trade.prices=F.Trade.prices or {}
F.Trade.prices['c:302']={rows={{unit=58,qty=40}},at=now}
fire('OWNED_AUCTIONS_UPDATED');fire('BAG_UPDATE_DELAYED')
"""

DETAILS = """
local F, ui = ForeverFlip, ForeverFlip.UI
ui.tooltips()
F.db.settings.tooltipPrices = true
local function place(frame, x, y)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -y)
end
ui.showText("Journal as CSV: press Ctrl+A, then Ctrl+C to copy.",
    "Item,Quantity,Buy at,Sell at\\nRaw Tooth,695,13,28\\nRich Oil,13,498,898")
place(ui.exportFrame, 20, 20)
local today = math.floor(now / 86400)
local history = F.Data.market(F.db, F.Engine.scope()).history
local series = history["c:101"]
series.days = {}
-- Fourteen days ending at the price the scan saw (13c), so the lowest of today is not above the median.
for i, m in ipairs({ 21, 20, 22, 19, 18, 19, 17, 18, 16, 15, 16, 14, 14, 13 }) do
    series.days[i] = { d = today - 14 + i, m = m, min = math.max(13, m - 2), s = i, n = i + 2 }
end
ui.showHistory("c:101")
place(ui.historyFrame, 680, 20)
local dialog = CreateFrame("Frame", nil, UIParent)
dialog:SetSize(312, 130)
dialog.HookScript = dialog.SetScript
place(dialog, 700, 744)
local label = dialog:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
label:SetPoint("TOP", dialog, "TOP", 0, -25)
label:SetText("Reset all Forever Flip data?")
dialog.Buttons = {}
for i, text in ipairs({ "Reset", "Cancel" }) do
    local button = CreateFrame("Button", nil, dialog)
    button:SetText(text)
    button:SetSize(116, 22)
    button:SetPoint("BOTTOMLEFT", dialog, "BOTTOMLEFT", 32 + (i - 1) * 128, 16)
    dialog.Buttons[i] = button
end
ui.theme.popup(dialog, true)
local tip = CreateFrame("GameTooltip", "ForeverFlipPreviewTooltip", UIParent)
tip:SetSize(468, 250)
tip.HookScript = tip.SetScript
place(tip, 20, 462)
local line = 0
function tip:AddLine(text, r, g, b)
    line = line + 1
    local label = self:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("TOPLEFT", self, "TOPLEFT", 9, 6 - line * 16)
    label:SetText(text)
    label:SetTextColor(r or 1, g or 1, b or 1)
end
function tip:AddDoubleLine(left, right, lr, lg, lb, rr, rg, rb)
    self:AddLine(left, lr, lg, lb)
    local label = self:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("TOPRIGHT", self, "TOPRIGHT", -9, 6 - line * 16)
    label:SetText(right)
    label:SetTextColor(rr or 1, rg or 1, rb or 1)
end
tip:AddLine("Raw Tooth", 1, 0.94, 0.82)
tip:AddLine("Sell Price: 28c")
measureText = true
tip.itemLink = link(101)
tip.GetItem = GameTooltip.GetItem
ItemRefTooltip = tip
for _, render in ipairs(tooltipCalls) do render(tip) end
tip:SetHeight(22 + line * 16)
"""

MERCHANT = """
local ui = ForeverFlip.UI
MerchantFrame:SetSize(400, 530)
MerchantFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 18, -20)
local title = MerchantFrame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
title:SetPoint("TOP", MerchantFrame, "TOP", 0, -14)
title:SetText("Marda Weller")
MerchantFrame.CloseButton = CreateFrame("Button", nil, MerchantFrame, "UIPanelCloseButton")
MerchantFrame.CloseButton:SetSize(24, 24)
MerchantFrame.CloseButton:SetPoint("TOPRIGHT", MerchantFrame, "TOPRIGHT", -4, -4)
for i, label in ipairs({ "Merchant", "Buyback" }) do
    local tab = CreateFrame("Button", "MerchantFrameTab" .. i, MerchantFrame)
    tab:SetText(label)
    tab:SetSize(86, 24)
    tab:SetPoint("TOPLEFT", MerchantFrame, "BOTTOMLEFT", 8 + (i - 1) * 90, 0)
end
-- Goods on the shelf: two the auction house pays more for (one of them limited), one dearer here.
merchantItems = { { id = 303, price = 100 }, { id = 302, price = 20, available = 3 }, { id = 301, price = 50000 } }
ui.merchant(true)
ui.merchantSelect(true)
"""


def build(lua, what):
    # "expert:<page id>" opens that page of the window, as a click on its menu entry or chip does.
    what, _, page = what.partition(":")
    lua.execute(DATA)
    if what in {"details", "merchant"}:
        lua.execute(DETAILS if what == "details" else MERCHANT)
        # "merchant:goods" and "merchant:buyback" draw those tabs of our merchant window.
        if what == "merchant" and page:
            lua.execute("ForeverFlip.UI.merchantPage(%r)" % page)
        return
    # The game's own size of the auction house window (Blizzard_AuctionHouseFrame.xml).
    lua.execute("AuctionHouseFrame.width, AuctionHouseFrame.height = 800, 538")
    lua.execute("AuctionHouseFrame.points = {{point='TOPLEFT', rel=UIParent, relPoint='TOPLEFT', x=20, y=-20}}")
    if what == "simple":
        lua.execute("ForeverFlip.db.settings.mode='simple'")
    lua.execute("fire('AUCTION_HOUSE_SHOW')")
    if what == "simple":
        # The auction house opens on the big window; the header's mode button switches to the small one.
        lua.execute("ForeverFlip.UI.setMode('simple')")
    if what != "simple":
        lua.execute("ForeverFlip.UI.frame:Show()")
    lua.execute("ForeverFlip.UI.refresh()")
    # The mock knows no frame heights: the menu panel is given the height the layout works out, so
    # the summary under the menu keeps only the lines that fit, as in the game.
    left = lua.eval("ForeverFlip.UI.leftPanel")
    if left is not None and what != "simple":
        x0, y0, x1, y1 = Layout(lua).rect(left)
        lua.execute("local h = ...; ForeverFlip.UI.leftPanel.GetHeight = function() return h end", abs(y1 - y0))
        lua.execute("ForeverFlip.UI.refresh()")
    # The mock knows no sizes that come from anchors alone: every frame laid out by its two sides is
    # given the size the layout works out, and what measures its parent (the figure tiles, the chips)
    # is laid out again with it, as the game does on OnSizeChanged.
    if what != "simple":
        if page:
            lua.execute("ForeverFlip.UI.show(...)", page)
        settle(lua)


def settle(lua):
    lay = Layout(lua)
    seen = set()
    sized = lua.eval(
        "function(w, x, y) rawset(w, 'GetWidth', function() return x end) "
        "rawset(w, 'GetHeight', function() return y end) "
        "rawset(w, 'GetSize', function() return x, y end) end"
    )

    def walk(w):
        k = lay.ident(w)
        if k in seen:
            return
        seen.add(k)
        if get(w, "kind") != "FontString" and lupa.lua_type(get(w, "points")) == "table":
            x0, y0, x1, y1 = lay.rect(w)
            if x1 > x0 and y1 > y0:
                sized(w, x1 - x0, y1 - y0)
        kids = get(w, "children")
        if lupa.lua_type(kids) == "table":
            for c in kids.values():
                walk(c)

    for c in (get(lua.globals().UIParent, "children") or {}).values():
        walk(c)
    lua.execute(
        "local UI = ForeverFlip.UI "
        "if UI.kpis and UI.kpis.place then UI.kpis.place() end "
        "if UI.menuGroup then UI.layoutMenu(UI.menuGroup, UI.menuId) end "
        "UI.refresh()"
    )

def main(out, what="expert"):
    lua = load()
    build(lua, what)
    what = what.partition(":")[0] if what.startswith(("expert", "merchant")) else what
    g = lua.globals()
    # Expert mode is Forever Flip's own window (1180 x 740 where the player left it); the game's frame
    # is out of sight under it, so it is not drawn.
    sizes = {"merchant": (900, 900), "details": (1500, 894), "expert": (1260, 900), "simple": (1640, 900)}
    # The simple window is drawn at the UI scale of a 1080p screen (1.2), as it looks in the game.
    zoom = 1.0 if what in sizes else 1.2
    p = Painter(lua, sizes.get(what, (1040, 600)), zoom)
    if what == "merchant":
        p.draw_frame(g.MerchantFrame)
    elif what not in ("details", "expert"):
        p.draw_frame(g.AuctionHouseFrame)
    for c in (get(g.UIParent, "children") or {}).values():
        p.draw_frame(c)
    p.img.convert("RGB").save(out)
    print("wrote", out)


if __name__ == "__main__":
    main(*sys.argv[1:3])
