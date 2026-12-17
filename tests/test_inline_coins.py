"""Coins keep the full glyph and its advance when aligned with price digits."""
import struct
import unittest

from test_addon import ADDON, runtime


class InlineCoinTests(unittest.TestCase):
    def test_scaled_prices_use_the_page_and_window_font_sizes(self):
        lua = runtime()
        refresh = lua.eval("""
            function(page, window, delta)
                local UI = ForeverFlip.UI
                function UIParent:GetEffectiveScale() return 1 end
                function UIParent:GetHeight() return 1080 end
                GetPhysicalScreenSize = function() return 1920,1080 end
                function UI.frame:GetEffectiveScale() return page end
                function UI.win.frame:GetEffectiveScale() return window end
                UI.theme.textDelta = delta
                UI.theme.refreshIcons()
                return ForeverFlip.Util
            end
        """)
        alpha = (ADDON / "Media" / "Codex-icons.tga").read_bytes()[21::4]
        fields = ("noteMoneyIcons", "moneyIcons", "rowMoneyIcons",
                  "tileMoneyIcons", "insightMoneyIcons", "largeMoneyIcons")
        for page, window, delta, sizes in (
            (1, 1, 0, (9, 11, 11, 20, 32, 14)),
            (1.17, 1.17, 0, (9, 13, 13, 24, 32, 16)),
            (.92, 1, 1, (9, 11, 11, 20, 24, 15)),
            (1.42, 1.25, -1, (11, 15, 15, 32, 32, 16)),
            (2, 2, 0, (15, 24, 24, 32, 32, 32)),
        ):
            util = refresh(page, window, delta)
            for field, size in zip(fields, sizes):
                for key in "gsc":
                    with self.subTest(page=page, window=window, field=field, key=key):
                        l, r, t, b = map(int, util[field][key].split(":")[7:11])
                        self.assertEqual((r - l, b - t), (size, size))
                        self.assertTrue(0 < l < r < 512 and 0 < t < b < 512)
                        ink = sum(sum(alpha[y*512+l:y*512+r]) for y in range(t, b))
                        self.assertGreater(ink, 0.3 * 255 * size ** 2)
                        self.assertFalse(any(alpha[y*512+x] for y in range(t-1, b+1)
                                             for x in range(l-1, r+1)
                                             if y in (t-1, b) or x in (l-1, r)))

    def test_inline_sizes_are_rasterized_at_native_resolution_and_preserve_baselines(self):
        lua = runtime()
        coords = lua.eval("""
            function(index)
                local texture = {}
                function texture:SetTexture(path) self.path = path end
                function texture:SetTexCoord(l, r, t, b)
                    self.box = {l * 512, r * 512, t * 512, b * 512}
                end
                ForeverFlip.UI.theme.priceCoin(texture, index)
                assert(texture.path == ForeverFlip.UI.theme.PATH .. "icons")
                return unpack(texture.box)
            end
        """)
        data = (ADDON / "Media" / "Codex-icons.tga").read_bytes()
        self.assertEqual(struct.unpack_from("<HHBB", data, 12), (512, 512, 32, 40))
        alpha = data[21::4]

        def art(box):
            left, right, top, bottom = box
            return {(x, y): alpha[y * 512 + x] for y in range(top, bottom)
                    for x in range(left, right) if alpha[y * 512 + x]}

        util = lua.globals().ForeverFlip.Util
        for index, key in enumerate("gsc", 1):
            original = tuple(map(int, coords(index)))
            self.assertTrue(art(original))
            for name, size in (
                ("noteMoneyIcons", 9), ("moneyIcons", 11), ("rowMoneyIcons", 11),
                ("largeMoneyIcons", 12), ("tileMoneyIcons", 14), ("insightMoneyIcons", 16),
            ):
                with self.subTest(key=key, name=name):
                    tag = util[name][key]
                    self.assertTrue(tag.endswith(":255:255:255|t"))
                    self.assertIn(f"Codex-icons:{size}:{size}:0:1:512:512:", tag)
                    box = tuple(map(int, tag.split(":")[7:11]))
                    l, r, t, b = box
                    self.assertEqual((r-l, b-t), (size, size))
                    if name == "rowMoneyIcons":
                        self.assertEqual(tag, util.moneyIcons[key])
                    glyph = art(box)
                    self.assertGreater(sum(glyph.values()), 0.3 * 255 * size ** 2)
                    self.assertEqual(art((l-1, r+1, t-1, b+1)), glyph)
                    self.assertGreater(sum(0 < v < 255 for v in glyph.values()), size)
                    middle = sum((y-t+.5)*a for (x,y),a in glyph.items()) / sum(glyph.values())
                    self.assertAlmostEqual(middle / size, .5, delta=.03)
                    colors = {data[18+(x+y*512)*4:21+(x+y*512)*4] for (x,y),a in glyph.items() if a > 160}
                    self.assertGreater(len(colors), 12)


if __name__ == "__main__":
    unittest.main()
