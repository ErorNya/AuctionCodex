"""The bug report, the minimap and compartment buttons, and the
page in the game's Options."""
import unittest

from test_addon import SETUP, run


class LauncherAndReportTests(unittest.TestCase):
    def test_report_is_short_and_names_no_character(self):
        run(SETUP + """local F = AuctionCodex
        UnitName = function() return 'Zyxwen' end
        local me = UnitName('player')
        F.db.errors = { { at = F.Engine.clock(), version = F.version,
            message = me .. ' Interface/AddOns/X: boom in WTF/Account/SECRET#1/x ' .. string.rep('long ', 200) } }
        for i = 1, 60 do F.Log.add('info', 'line ' .. i .. ' ' .. string.rep('y', 200)) end
        local text = F.Report.text()
        assert(#text <= F.Report.MAX, #text)
        assert(text:find('Auction Codex ' .. F.version, 1, true) and text:find('boom', 1, true))
        assert(not text:find('SECRET', 1, true), text)
        assert(not text:find(me, 1, true), text)""")

    def test_options_welcome_and_buttons(self):
        run(SETUP + """local F, UI = AuctionCodex, AuctionCodex.UI
        local added
        Settings = { RegisterCanvasLayoutCategory = function(p, name)
            return { GetID = function() return name end } end,
            RegisterAddOnCategory = function(c) added = c end,
            OpenToCategory = function(id) added.opened = id end }
        Minimap = CreateFrame('Frame')
        Minimap.GetWidth = function() return 140 end
        AddonCompartmentFrame = nil
        UI.enteredWorld()
        assert(added and UI.minimapButton and UI.minimapButton:IsShown())
        UI.optionsFrame:Show()
        if UI.optionsFrame:GetScript('OnShow') then UI.optionsFrame:GetScript('OnShow')(UI.optionsFrame) end
        assert(#UI.optionsFrame.boxes == 5)
        F.db.settings.minimapButton = false
        UI.updateMinimap()
        assert(not UI.minimapButton:IsShown())
        AuctionCodex_OnCompartmentClick('AuctionCodex', 'RightButton')
        assert(added.opened == 'Auction Codex')
        AuctionCodex_OnCompartmentEnter('AuctionCodex', Minimap)
        AuctionCodex_OnCompartmentLeave()""")


if __name__ == "__main__":
    unittest.main()
