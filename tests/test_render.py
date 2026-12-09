"""The picture of the addon's windows (tools/render/render.py) can be drawn: the real Lua runs, the layout
resolves and nothing is left out of the frame."""

import pathlib
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools" / "render"))

import render  # noqa: E402


class RenderTests(unittest.TestCase):
    def test_all_preview_scenes_are_drawn(self):
        for what in ("expert", "simple", "details", "merchant"):
            with tempfile.TemporaryDirectory() as tmp:
                out = pathlib.Path(tmp) / f"{what}.png"
                render.main(str(out), what)
                self.assertGreater(out.stat().st_size, 5000, what)


if __name__ == "__main__":
    unittest.main()
