import unittest

from test_addon import run


class WindowCornerTests(unittest.TestCase):
    def test_fractional_frame_measurements_keep_the_cutout_material(self):
        run("""
            local T = ForeverFlip.UI.theme
            for _, layout in ipairs({"expertLayout", "simpleLayout"}) do
                local frame = CreateFrame("Frame")
                frame[layout] = true
                local expert = layout == "expertLayout"
                for _, offset in ipairs({-.37, -.00012, 0, .00012, .37}) do
                    function frame:GetWidth() return (expert and 1180 or 400) + offset end
                    function frame:GetHeight() return (expert and 787 or 599) - offset end
                    local box = T.box(frame, "BACKGROUND", -8, "window")
                    assert(box.frameRules == expert)
                    assert(not box.sheen and not box.hatch and not box.light)
                    assert(box.lit:IsShown() and box.litEnd:IsShown())
                end
            end
        """)

    def test_resizable_overlays_leave_both_diagonals_clear(self):
        run("""
            local T = ForeverFlip.UI.theme
            local frame = CreateFrame("Frame")
            local create = frame.CreateTexture
            local tiles = {}
            function frame:CreateTexture(...)
                local t = create(self, ...)
                function t:SetTexture(name)
                    if name == T.PATH .. "hatch" then tiles[#tiles + 1] = self end
                end
                function t:SetPoint(point, _, _, x, y)
                    if point == "TOPLEFT" then self.x, self.y = x, -y end
                end
                return t
            end
            function frame:GetWidth() return self.width end
            function frame:GetHeight() return self.height end
            frame:SetSize(566, 416)
            local box = T.box(frame, "BACKGROUND", -8, "window")
            assert(box.sheen.x + box.sheen.y >= 18)
            for _, size in ipairs({{566,416}, {522.25, 518.7}, {288,154}}) do
                local w, h = unpack(size)
                frame:SetSize(w, h)
                box.arrange()
                local area = 0
                for _, t in ipairs(tiles) do
                    if t:IsShown() then
                        assert(t.x + t.y >= 18)
                        assert(w + h - t.x - t.y - t.width - t.height >= 17.999)
                        area = area + t.width * t.height
                    end
                end
                assert(area > (w - 2) * (h - 2) - 700)
            end
            box:show(false)
            for _, t in ipairs(tiles) do assert(not t:IsShown()) end
        """)
