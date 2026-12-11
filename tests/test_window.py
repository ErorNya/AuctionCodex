"""The expert window: the game's auction house frame stays shown (hiding it ends the session) and is
sized and placed as our own window; simple mode gives it back its own size."""

import unittest
from test_addon import run


class WindowTests(unittest.TestCase):
    def test_expert_mode_sizes_the_house_as_our_window_and_simple_mode_restores_it(self):
        out = run("""
            local F = AuctionCodex
            AuctionHouseFrame = AuctionHouseFrame or CreateFrame("Frame", "AuctionHouseFrame", UIParent)
            F.db.settings.mode = "expert"
            F.UI.placeWindow()
            local w, h = AuctionHouseFrame:GetSize()
            F.db.settings.mode = "simple"
            F.UI.placeWindow()
            local w2, h2 = AuctionHouseFrame:GetSize()
            return w .. "x" .. h .. " " .. w2 .. "x" .. h2
        """)
        self.assertEqual(out, "1180x740 800x538")


if __name__ == "__main__":
    unittest.main()
