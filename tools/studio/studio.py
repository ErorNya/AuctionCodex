"""Auction Codex UI Studio: edit the addon's look and see it redrawn as you type.

A local page (http://127.0.0.1:8790) that runs the addon's real Lua against the simulated client, as
tools/render/render.py does, with the edits not yet saved put in place of the files on disk. Click a
widget in the picture to see what it is and open the line that made it; change the palette, the
layout numbers, the Ukrainian texts or any Lua file, and the picture follows. Save writes the files.
It draws only what the simulated client knows (see render.py): check the result in the game.

    python tools/studio/studio.py [--port 8790] [--open]
"""

import argparse
import base64
import importlib
import io
import json
import pathlib
import sys
import threading
import time
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent
ADDON = ROOT / "AuctionCodex"
TESTS = ROOT / "tests"
sys.path.insert(0, str(HERE.parent / "render"))

import lupa.lua51 as lupa  # noqa: E402

R = importlib.import_module("render")  # tools/render/render.py

WEB = HERE / "web"
LOCK = threading.Lock()
SCENES = {
    "expert": "Auction house",
    "simple": "Simple mode",
    "details": "Tooltip, history, export, dialog",
    "merchant": "Merchant",
}
SIZES = {"merchant": (436, 590), "details": (1460, 830)}


def toc_files():
    toc = (ADDON / "AuctionCodex.toc").read_text(encoding="utf-8")
    return [
        line.strip().replace("\\", "/")
        for line in toc.splitlines()
        if line.strip().endswith(".lua") and not line.startswith("#")
    ]


def all_files():
    return sorted(p.relative_to(ROOT).as_posix() for p in ADDON.rglob("*.lua") if "Libs" not in p.parts)


def safe_path(rel):
    """A path inside AuctionCodex/ ending in .lua, or None."""
    p = (ROOT / rel).resolve()
    if p.suffix != ".lua" or ADDON.resolve() not in p.parents:
        return None
    return p


def colour_hex(c):
    if not c:
        return None
    return "#%02x%02x%02x" % tuple(max(0, min(255, int(round((c[i] or 0) * 255)))) for i in (1, 2, 3))


def load(lang, overrides):
    lua = R.LUA = lupa.LuaRuntime(unpack_returned_tuples=True)
    R.RAW = None
    lua.execute((TESTS / "mock.lua").read_text(encoding="utf-8"), name="@tests/mock.lua")
    lua.execute((HERE.parent / "render" / "render_patch.lua").read_text(encoding="utf-8"), name="@render_patch.lua")
    lua.execute((HERE / "studio_patch.lua").read_text(encoding="utf-8"), name="@studio_patch.lua")
    lua.execute("enableHooks()")
    lua.execute("studioDeadline = os.clock() + 8")
    for rel in toc_files():
        key = "AuctionCodex/" + rel
        text = overrides.get(key)
        if text is None:
            text = (ADDON / rel).read_text(encoding="utf-8")
        lua.execute(text, name="@" + key)
    # The language asked for wins over the setting and the client.
    lua.execute(
        "local lang = ...; local L = AuctionCodex.Locale; local apply = L.apply; L.apply = function() apply(lang) end",
        lang,
    )
    lua.execute("fire('ADDON_LOADED','AuctionCodex')")
    lua.execute("local s=AuctionCodex.db.settings;s.sniper=false;s.mode='expert'")
    lua.execute("AuctionCodex.db.introSeen=true")
    return lua


class Recorder(R.Painter):
    """The painter of render.py that also notes every widget it draws, with its box in the picture."""

    def __init__(self, lua, size, zoom, pad=0):
        super().__init__(lua, size, zoom)
        self.off = (0, 0)
        self.items = []
        self.ids = {}
        self.stack = []
        # Anchors name the widget they hang on; its number is known once everything is drawn.
        self.pending = []
        self.tag = lua.eval("function(w, n) rawset(w, '_sid', n) end")

    def note(self, w):
        if w in self.ids:
            return self.ids[w]
        x0, y0, x1, y1 = self.box(w)
        n = len(self.items)
        self.ids[w] = n
        self.tag(w, n)
        get = R.get
        kind = get(w, "kind") or "?"
        item = {
            "id": n,
            "kind": kind,
            "parent": self.stack[-1] if self.stack else None,
            "box": [round(x0, 1), round(y0, 1), round(x1, 1), round(y1, 1)],
            "name": get(w, "name") if isinstance(get(w, "name"), str) else None,
            "src": list((get(w, "_src") or {}).values()),
            "size": [get(w, "width"), get(w, "height")],
        }
        text = get(w, "text")
        if isinstance(text, (str, int, float)) and str(text) != "":
            item["text"] = R.strip_codes(str(text))
            item["raw"] = str(text)
            tsrc = get(w, "_tsrc")
            item["tsrc"] = list(tsrc.values()) if tsrc else []
            file, size, flags, c = self.lay.font_of(w)
            item["font"] = {"file": str(file).split("\\")[-1], "size": size, "colour": "#%02x%02x%02x" % c[:3]}
        tex = get(w, "tex")
        if isinstance(tex, str):
            item["tex"] = tex.replace("\\", "/").split("/")[-1]
        if get(w, "color"):
            item["colour"] = colour_hex(get(w, "color"))
        if get(w, "vertex"):
            item["vertex"] = colour_hex(get(w, "vertex"))
        if get(w, "gradient"):
            g = get(w, "gradient")
            item["gradient"] = ["#%02x%02x%02x" % tuple(int(round(255 * (g[i][k] or 0))) for k in ("r", "g", "b")) for i in (2, 3)]
        if get(w, "layer"):
            item["layer"] = get(w, "layer")
        psrc = get(w, "_psrc") or {}
        points = []
        for p in (get(w, "points") or {}).values():
            rel = p["rel"]
            at = get(psrc, p["point"]) if psrc else None
            point = {
                "src": list(at.values()) if at else [],
                "point": p["point"],
                "rel": None,
                "relName": (get(rel, "name") if rel is not None and isinstance(get(rel, "name"), str) else None),
                "relPoint": p["relPoint"],
                "x": p["x"],
                "y": p["y"],
            }
            if rel is not None:
                self.pending.append((point, rel))
            points.append(point)
        item["points"] = points
        for key, name in (("_wsrc", "wsrc"), ("_hsrc", "hsrc")):
            at = get(w, key)
            item[name] = list(at.values()) if at else []
        self.items.append(item)
        return n

    def box(self, w):
        x0, y0, x1, y1 = self.lay.rect(w)
        ox, oy = self.off
        return ((x0 + ox) * self.z, (y0 + oy) * self.z, (x1 + ox) * self.z, (y1 + oy) * self.z)

    def extent(self, roots):
        """The game-unit box around every shown widget under the roots."""
        box = [0, 0, 0, 0]

        def walk(w):
            if R.get(w, "shown") is False:
                return
            r = self.lay.rect(w)
            if r[2] > r[0] and r[3] > r[1]:
                box[0], box[1] = min(box[0], r[0]), min(box[1], r[1])
                box[2], box[3] = max(box[2], r[2]), max(box[3], r[3])
            for c in (R.get(w, "children") or {}).values():
                walk(c)
            for c in (R.get(w, "regions") or {}).values():
                if R.get(c, "shown") is not False:
                    r = self.lay.rect(c)
                    if r[2] > r[0] and r[3] > r[1]:
                        box[2], box[3] = max(box[2], r[2]), max(box[3], r[3])

        for w in roots:
            walk(w)
        return box

    def draw_frame(self, w, alpha=1.0):
        if R.get(w, "shown") is False:
            return
        n = self.note(w)
        self.stack.append(n)
        try:
            super().draw_frame(w, alpha)
        finally:
            self.stack.pop()

    def draw_region(self, r, alpha):
        if R.get(r, "shown") is not False and R.get(r, "layer") != "HIGHLIGHT":
            self.note(r)
        super().draw_region(r, alpha)


def render(scene, page, lang, zoom, overrides, pad=0, bg=None):
    t0 = time.perf_counter()
    out = {"scene": scene, "page": page}
    lua = load(lang, overrides)
    R.build(lua, scene)
    if scene == "expert" and page:
        lua.execute("AuctionCodex.UI.show(...)", page)
        lua.execute("AuctionCodex.UI.refresh()")
    lua.execute("studioDeadline = nil")
    groups = []
    for g in (lua.eval("AuctionCodex.UI.GROUPS") or {}).values():
        groups.append({
            "label": str(R.get(g, "label") or ""),
            "pages": [[str(p[1]), str(p[2])] for p in (R.get(g, "pages") or {}).values()],
        })
    out["groups"] = groups
    g = lua.globals()
    z = zoom or (1.0 if scene in SIZES else 1.2)
    roots = []
    if scene == "merchant":
        roots.append(g.MerchantFrame)
    elif scene != "details":
        roots.append(g.AuctionHouseFrame)
    roots += list((R.get(g.UIParent, "children") or {}).values())
    p = Recorder(lua, SIZES.get(scene, (1040, 600)), z, pad)
    # The picture grows to hold every shown window, also one that hangs off the default area.
    x0, y0, x1, y1 = p.extent(roots)
    base = SIZES.get(scene, (1040, 600))
    p.off = (max(0, -x0) + pad, max(0, -y0) + pad) if pad or x0 < 0 or y0 < 0 else (0, 0)
    w, h = max(base[0], x1 + 16) + p.off[0] + pad, max(base[1], y1 + 16) + p.off[1] + pad
    p.img = R.Image.new("RGBA", (int(w * z), int(h * z)), bg or (58, 40, 22, 255))
    for c in roots:
        p.draw_frame(c)
    for point, rel in p.pending:
        point["rel"] = R.get(rel, "_sid")
    buf = io.BytesIO()
    p.img.convert("RGB").save(buf, "PNG", compress_level=1)
    out["png"] = base64.b64encode(buf.getvalue()).decode()
    out["width"], out["height"] = p.img.size
    out["zoom"] = z
    out["origin"] = [p.off[0] * z, p.off[1] * z]
    out["widgets"] = p.items
    out["ms"] = round((time.perf_counter() - t0) * 1000)
    return out


def search(q, overrides, limit=300):
    hits = []
    if not q:
        return hits
    low = q.lower()
    for rel in all_files():
        text = overrides.get(rel)
        if text is None:
            text = (ROOT / rel).read_text(encoding="utf-8")
        for n, line in enumerate(text.splitlines(), 1):
            if low in line.lower():
                hits.append({"path": rel, "line": n, "text": line.strip()[:240]})
                if len(hits) >= limit:
                    return hits
    return hits


def lua_check(text, name):
    """None if the text compiles as Lua 5.1, else the error."""
    lua = lupa.LuaRuntime()
    f = lua.eval("function(s, n) local f, e = loadstring(s, n); return e end")
    return f(text, "@" + name)


class Handler(BaseHTTPRequestHandler):
    server_version = "CodexStudio"

    def log_message(self, fmt, *args):
        pass

    def send(self, code, body, ctype="application/json; charset=utf-8"):
        if isinstance(body, (dict, list)):
            body = json.dumps(body).encode()
        elif isinstance(body, str):
            body = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n) or b"{}")

    def do_GET(self):
        u = urlparse(self.path)
        q = parse_qs(u.query)
        if u.path == "/":
            return self.send(200, (WEB / "index.html").read_bytes(), "text/html; charset=utf-8")
        if u.path in {"/studio.js", "/design.js", "/vars.js", "/studio.css"}:
            ctype = "text/javascript" if u.path.endswith(".js") else "text/css"
            return self.send(200, (WEB / u.path[1:]).read_bytes(), ctype + "; charset=utf-8")
        if u.path == "/api/files":
            return self.send(200, {"files": all_files(), "loaded": ["AuctionCodex/" + f for f in toc_files()], "scenes": SCENES})
        if u.path == "/api/file":
            p = safe_path(q.get("path", [""])[0])
            if not p or not p.exists():
                return self.send(404, {"error": "no such file"})
            return self.send(200, {"text": p.read_text(encoding="utf-8")})
        self.send(404, {"error": "not found"})

    def do_POST(self):
        u = urlparse(self.path)
        try:
            data = self.body()
        except ValueError:
            return self.send(400, {"error": "bad json"})
        overrides = data.get("overrides") or {}
        if u.path == "/api/render":
            with LOCK:
                try:
                    out = render(data.get("scene", "expert"), data.get("page"), data.get("lang", "en"), data.get("zoom"), overrides)
                except lupa.LuaError as e:
                    return self.send(200, {"error": str(e)})
                except Exception as e:  # a Python error in the painter still reaches the page
                    return self.send(200, {"error": "%s: %s" % (type(e).__name__, e)})
            return self.send(200, out)
        if u.path == "/api/search":
            return self.send(200, {"hits": search(data.get("q", ""), overrides)})
        if u.path == "/api/check":
            return self.send(200, {"error": lua_check(data.get("text", ""), data.get("path", "?"))})
        if u.path == "/api/save":
            saved, errors = [], {}
            for rel, text in (data.get("files") or {}).items():
                p = safe_path(rel)
                if not p:
                    errors[rel] = "not a Lua file of the addon"
                    continue
                err = lua_check(text, rel)
                if err:
                    errors[rel] = err
                    continue
                with open(p, "w", encoding="utf-8", newline="") as f:
                    f.write(text)
                saved.append(rel)
            return self.send(200, {"saved": saved, "errors": errors})
        self.send(404, {"error": "not found"})


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--port", type=int, default=8790)
    ap.add_argument("--open", action="store_true")
    a = ap.parse_args()
    url = "http://127.0.0.1:%d/" % a.port
    try:
        srv = ThreadingHTTPServer(("127.0.0.1", a.port), Handler)
    except OSError:  # already running: a second start just opens it
        if a.open:
            webbrowser.open(url)
        return
    print("Auction Codex UI Studio on", url, flush=True)
    if a.open:
        webbrowser.open(url)
    srv.serve_forever()


if __name__ == "__main__":
    main()
