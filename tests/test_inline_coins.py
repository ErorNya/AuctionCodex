"""Coins keep the full glyph and its advance when aligned with price digits."""
import struct
import unittest

from test_addon import ADDON, runtime


class InlineCoinTests(unittest.TestCase):
    def test_inline_sizes_are_rasterized_at_native_resolution_and_preserve_baselines(self):
        lua = runtime()
        coords = lua.eval("""
            function(index)
                local texture = {}
                function texture:SetTexture(path) self.path = path end
                function texture:SetTexCoord(l, r, t, b)
                    self.box = {l * 512, r * 512, t * 512, b * 512}
                end
                AuctionCodex.UI.theme.priceCoin(texture, index)
                assert(texture.path == AuctionCodex.UI.theme.PATH .. "icons")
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

        util = lua.globals().AuctionCodex.Util
        used = set()
        for index, key in enumerate("gsc", 1):
            original = tuple(map(int, coords(index)))
            self.assertTrue(art(original))
            for name, size, drop in (
                ("noteMoneyIcons", 9, 0), ("moneyIcons", 11, 3),
                ("rowMoneyIcons", 11, 7),
                ("largeMoneyIcons", 12, 4), ("tileMoneyIcons", 14, 5),
                ("insightMoneyIcons", 16, 5),
            ):
                with self.subTest(key=key, name=name):
                    tag = util[name][key]
                    self.assertTrue(tag.endswith(":255:255:255|t"))
                    self.assertIn(f"Codex-icons:{size}:{size}:0:0:512:512:", tag)
                    box = tuple(map(int, tag.split(":")[7:11]))
                    l, r, t, b = box
                    self.assertEqual((r-l, b-t), (size, size))
                    self.assertNotIn(box, used)
                    used.add(box)
                    glyph = art(box)
                    self.assertGreater(sum(glyph.values()), 0.3 * 255 * size ** 2)
                    self.assertEqual(art((l-1, r+1, t-1, b+1)), glyph)
                    self.assertGreater(sum(0 < v < 255 for v in glyph.values()), size)
                    # Preserve the old baseline, including the lower table-row variant.
                    middle = sum((y-t+.5)*a for (x,y),a in glyph.items()) / sum(glyph.values())
                    self.assertAlmostEqual(middle / size, .5 + drop / 56, delta=.04)
                    colors = {data[18+(x+y*512)*4:21+(x+y*512)*4] for (x,y),a in glyph.items() if a > 160}
                    self.assertGreater(len(colors), 12)


if __name__ == "__main__":
    unittest.main()
