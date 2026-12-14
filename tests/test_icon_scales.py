"""Tinted line icons keep their edges when a window leaves the 1:1 grid."""

import unittest

from test_addon import ADDON, runtime


class IconScaleTests(unittest.TestCase):
    def test_fractional_masks_have_straight_alpha_and_transparent_gutters(self):
        ui = runtime(False).globals().AuctionCodex.UI
        pixels = (ADDON / "Media" / "Codex-icons.tga").read_bytes()[18:]
        boxes = set()
        for name, n in ui.ICONS.items():
            with self.subTest(icon=name):
                box = ui.smallIconCoord(n)
                if name.startswith("coin-"):
                    self.assertIsNone(box)
                    continue
                left, right, top, bottom = (int(value * 512) for value in box)
                self.assertGreater(left, 64)
                self.assertGreater(top, 448)
                self.assertLess(max(right, bottom), 512)
                self.assertEqual((right - left, bottom - top), (18, 18))
                coverage = set()
                for y in range(top - 1, bottom + 1):
                    for x in range(left - 1, right + 1):
                        index = y * 512 + x
                        self.assertNotIn(index, boxes)
                        boxes.add(index)
                        pixel = pixels[index * 4:index * 4 + 4]
                        self.assertEqual(pixel[:3], b"\xff\xff\xff")
                        if left <= x < right and top <= y < bottom:
                            coverage.add(pixel[3])
                        else:
                            self.assertEqual(pixel[3], 0)
                self.assertTrue(any(0 < alpha < 255 for alpha in coverage))

    def test_scale_changes_respect_the_current_art_and_full_colour_coins(self):
        runtime(False).execute("""
            local UI = AuctionCodex.UI
            local T = UI.theme
            local icon = {ratio=1}
            function icon:SetTexture(path) self.path = path end
            function icon:SetTexCoord(l,r,t,b) self.box = {l,r,t,b} end
            function icon:GetEffectiveScale() return self.ratio end
            function UIParent:GetEffectiveScale() return 1 end
            function UIParent:GetHeight() return 1080 end
            GetPhysicalScreenSize = function() return 1920,1080 end
            local function expect(...)
                for i,value in ipairs({...}) do assert(icon.box[i]==value) end
            end
            T.asset(icon, "control-close")
            expect(T.iconCoord("x"))
            icon.ratio = 1.098
            T.refreshEdges()
            expect(UI.smallIconCoord(UI.ICONS.x))
            T.asset(icon, "icon-search")
            expect(UI.smallIconCoord(UI.ICONS.search))
            local parent = {GetEffectiveScale = function() return icon.ratio end}
            icon.GetEffectiveScale = nil
            function icon:GetParent() return parent end
            icon.ratio = 1
            T.refreshIcons()
            expect(T.iconCoord("search"))
            icon.ratio = .92
            T.refreshIcons()
            expect(UI.smallIconCoord(UI.ICONS.search))
            T.releaseIcon(icon)
            icon:SetTexCoord(.1,.2,.3,.4)
            icon.ratio = 1.098
            T.refreshIcons()
            expect(.1,.2,.3,.4)
            for _,coin in ipairs({"coin-gold","coin-silver","coin-copper"}) do
                T.asset(icon,coin)
                expect(T.iconCoord(coin))
            end
            T.asset(icon,"fracture-run")
            T.refreshIcons()
            expect(0,1,0,1)
        """)
