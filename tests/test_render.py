"""The picture of the addon's windows (tools/render/render.py) can be drawn: the real Lua runs, the layout
resolves and nothing is left out of the frame."""

import math
import pathlib
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools" / "render"))

import render  # noqa: E402


class RenderTests(unittest.TestCase):
    def test_chart_strokes_rotate_around_their_subpixel_centres(self):
        lua = render.load()
        line = lua.execute("""
            local t = UIParent:CreateTexture()
            t:SetTexture('ForeverFlip/Media/Codex-stroke')
            t:SetSize(22, 4)
            t:SetPoint('CENTER', UIParent, 'TOPLEFT', 24.25, -20.75)
            return t
        """)
        for zoom in (0.65, 1, 1.25, 2):
            for angle in (math.pi / 4, -math.pi / 4, math.pi / 2, 0):
                with self.subTest(zoom=zoom, angle=angle):
                    line.SetRotation(line, angle)
                    p = render.Painter(lua, (50, 50), zoom)
                    p.img.paste((0, 0, 0, 0), (0, 0, *p.img.size))
                    p.draw_region(line, 1)
                    alpha = p.img.getchannel("A")
                    # Check the extent along the rotated line and the direction in screen coordinates.
                    cx, cy = 24.25 * zoom, 20.75 * zoom
                    dx, dy = 8 * math.cos(angle) * zoom, -8 * math.sin(angle) * zoom
                    for side in (-1, 1):
                        self.assertGreater(alpha.getpixel((int(cx + side * dx), int(cy + side * dy))), 0)
                    self.assertEqual(alpha.getpixel((int(cx - dy), int(cy + dx))), 0)
                    left, top, right, bottom = alpha.getbbox()
                    pixels = [(x + .5, y + .5, alpha.getpixel((x, y)))
                              for x in range(left, right) for y in range(top, bottom)]
                    mass = sum(a for x, y, a in pixels)
                    self.assertAlmostEqual(sum(x * a for x, y, a in pixels) / mass, cx, delta=.15)
                    self.assertAlmostEqual(sum(y * a for x, y, a in pixels) / mass, cy, delta=.15)
                    self.assertTrue(any(0 < a < 200 for x, y, a in pixels))

    def test_all_preview_scenes_are_drawn(self):
        for what in ("expert", "simple", "details", "merchant"):
            with tempfile.TemporaryDirectory() as tmp:
                out = pathlib.Path(tmp) / f"{what}.png"
                render.main(str(out), what)
                self.assertGreater(out.stat().st_size, 5000, what)


if __name__ == "__main__":
    unittest.main()
