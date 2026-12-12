"""Auction Codex's own window: a frame of ours on UIParent, dragged by its header and kept where the
player left it. The game's auction house frame stays shown (hiding it ends the session): out of sight
under our window while our pages are open, in our window's body while one of its tabs is open, and
given back as it was in simple mode."""

import unittest
from test_addon import run

HOUSE = """
    local F = AuctionCodex
    AuctionHouseFrame = AuctionHouseFrame or CreateFrame("Frame", "AuctionHouseFrame", UIParent)
    local house = AuctionHouseFrame
    house.alpha, house.scale, house.strata = 1, 1, "MEDIUM"
    function house:SetAlpha(a) self.alpha = a end
    function house:SetScale(s) self.scale = s end
    function house:GetScale() return self.scale end
    function house:SetFrameStrata(s) self.strata = s end
    function house:GetFrameStrata() return self.strata end
    house:Show()
"""


class WindowTests(unittest.TestCase):
    def test_expert_mode_opens_our_window_and_hides_the_game_frame_under_it(self):
        out = run(HOUSE + """
            F.db.settings.mode = "expert"
            F.UI.attach()
            F.UI.auctionHouseShown()
            local win = F.UI.win.frame
            local first = table.concat({ tostring(win:IsShown()), tostring(F.UI.frame:IsShown()),
                house.alpha, house.scale, house.strata }, " ")
            F.UI.win.show("buy")
            local buy = table.concat({ tostring(F.UI.frame:IsShown()), house.alpha, house.scale,
                house.strata }, " ")
            F.UI.setMode("simple")
            local simple = table.concat({ tostring(win:IsShown()), house.alpha, house.scale,
                house.strata }, " ")
            return first .. " | " .. buy .. " | " .. simple
        """)
        self.assertEqual(out, "true true 0 0.001 MEDIUM | false 1 1 HIGH | false 1 1 MEDIUM")

    def test_dragging_the_header_saves_the_place(self):
        out = run(HOUSE + """
            F.db.settings.mode = "expert"
            F.UI.attach()
            F.UI.auctionHouseShown()
            local win = F.UI.win.frame
            function win:GetPoint() return "TOPLEFT", UIParent, "TOPLEFT", 120.4, -200.6 end
            local head = F.UI.win.head
            head.scripts.OnDragStart(head)
            head.scripts.OnDragStop(head)
            local p = F.db.settings.windowPos
            return table.concat(p, " ")
        """)
        self.assertEqual(out, "TOPLEFT TOPLEFT 120 -201")

    def test_closing_the_auction_house_hides_our_window(self):
        out = run(HOUSE + """
            F.db.settings.mode = "expert"
            F.UI.attach()
            F.UI.auctionHouseShown()
            F.UI.auctionHouseClosed()
            return tostring(F.UI.win.frame:IsShown())
        """)
        self.assertEqual(out, "false")


if __name__ == "__main__":
    unittest.main()
