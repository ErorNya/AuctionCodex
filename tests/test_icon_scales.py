"""Tinted line icons keep their edges when a window leaves the 1:1 grid."""

import unittest

from test_addon import ADDON, runtime


class IconScaleTests(unittest.TestCase):
    def test_scale_changes_respect_the_current_art_and_full_colour_coins(self):
        runtime(False).execute("""
            local UI = AuctionCodex.UI
            local T = UI.theme
            local icon = {ratio=1}
            function icon:SetTexture(path) self.path = path end
            function icon:SetTexCoord(l,r,t,b) self.box = {l,r,t,b} end
            function icon:GetEffectiveScale() return self.ratio end
            function icon:GetWidth() return 16 end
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
            local function expectSize(size)
                assert((icon.box[2]-icon.box[1])*512 == size)
            end
            expectSize(18)
            T.asset(icon, "icon-search")
            expectSize(18)
            expect(T.iconCoord("search",icon))
            local parent = {GetEffectiveScale = function() return icon.ratio end}
            icon.GetEffectiveScale = nil
            function icon:GetParent() return parent end
            icon.ratio = 1
            T.refreshIcons()
            expect(T.iconCoord("search"))
            icon.ratio = .92
            T.refreshIcons()
            expectSize(14)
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

    def test_sized_art_follows_physical_pixels_at_native_fractional_and_high_scale(self):
        lua = runtime(False)
        get = lua.eval("""
            function(name, width, ratio)
                local T = AuctionCodex.UI.theme
                local texture = {}
                function texture:GetWidth() return width end
                function texture:GetEffectiveScale() return ratio end
                function UIParent:GetEffectiveScale() return 1 end
                function UIParent:GetHeight() return 1080 end
                GetPhysicalScreenSize = function() return 1920,1080 end
                return T.iconCoord(name, texture)
            end
        """)
        pixels = (ADDON / "Media" / "Codex-icons.tga").read_bytes()[18:]
        used = set()
        for name in lua.globals().AuctionCodex.UI.ICONS.keys():
            if name.startswith("coin-"):
                continue
            for width, scale, size in [(12, 1, 12), (12, 1.17, 14), (15.57, 1, 16), (15.57, 1.17, 18),
                                       (16, 1.25, 20), (15.57, 1.42, 22), (16, 2, 36)]:
                with self.subTest(name=name, pixels=size):
                    l, r, t, b = [round(v * 512) for v in get(name, width, scale)]
                    self.assertEqual((r - l, b - t), (size, size))
                    self.assertGreaterEqual(min(l, t), 1)
                    self.assertLess(max(r, b), 512)
                    alpha = []
                    for y in range(t - 1, b + 1):
                        for x in range(l - 1, r + 1):
                            offset = (y * 512 + x) * 4
                            self.assertNotIn(offset, used)
                            used.add(offset)
                            self.assertEqual(pixels[offset:offset+3], b"\xff\xff\xff")
                            a = pixels[offset + 3]
                            if x in (l-1, r) or y in (t-1, b):
                                self.assertEqual(a, 0)
                            else:
                                alpha.append(a)
                    self.assertTrue(any(0 < a < 255 for a in alpha))
                    if name != "slot":
                        self.assertGreater(max(alpha), 165)

    def test_item_icon_rejects_empty_file_ids(self):
        runtime(False).execute("""
            local UI = AuctionCodex.UI
            for _, value in ipairs({0, "", 134400}) do
                AuctionCodex.Compat.itemIcon = function() return value end
                assert(UI.shared.icon(12345):find("Codex%-goods%-"))
            end
        """)
