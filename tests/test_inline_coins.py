"""Coins keep the full glyph and its advance when aligned with price digits."""
import struct
import unittest

from test_addon import ADDON, runtime


class InlineCoinTests(unittest.TestCase):
    def test_inline_sizes_share_full_art_with_the_edit_boxes(self):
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
        for index, key in enumerate("gsc", 1):
            original = tuple(map(int, coords(index)))
            glyph = art(original)
            self.assertTrue(glyph)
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
                    left, right, top, bottom = original
                    self.assertEqual(box, (left, right, top - drop, bottom - drop))
                    self.assertEqual(art(box), glyph)


if __name__ == "__main__":
    unittest.main()
