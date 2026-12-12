"""More, in the window's header: other addons' auction-house tabs only, never the game's own."""
import unittest

from test_addon import SETUP, run


class MoreTests(unittest.TestCase):
    def test_more_lists_only_other_addons_tabs(self):
        run(SETUP + """local F, UI = AuctionCodex, AuctionCodex.UI
        F.db.introSeen = true
        local function tab(name, text)
            local b = CreateFrame('Button', name)
            b.GetName = function() return name end
            b.GetText = function() return text end
            return b
        end
        AuctionHouseFrame.Tabs = { tab('AuctionHouseFrameBuyTab', 'Buy'), tab('AuctionHouseFrameSellTab', 'Sell'),
            tab('AuctionHouseFrameAuctionsTab', 'Auctions'), tab('AuctionHouseFrameTokenTab', 'Token') }
        local ours = tab('LibAHFrame-1.0-AuctionCodex', 'Auction Codex')
        UI.tabLib = { internalState = { Tabs = { ours } }, GetButton = function() return ours end }
        UI.auctionHouseShown()
        assert(#UI.win.otherTabs() == 0, 'the game tabs and ours are not other addons')
        assert(not UI.win.more:IsShown(), 'More hides without another addon')
        local clicked
        local other = tab('LibAHFrame-1.0-AuctionatorTabs_Shopping', 'Shopping')
        other:SetScript('OnClick', function() clicked = true end)
        table.insert(UI.tabLib.internalState.Tabs, other)
        UI.win.show('codex')
        local list = UI.win.otherTabs()
        assert(#list == 1, 'count ' .. #list)
        assert(list[1].name == 'Shopping', tostring(list[1].name))
        assert(UI.win.more:IsShown(), 'more shown')
        UI.win.show('other', other)
        assert(UI.win.view == 'other', 'view')
        assert(clicked, 'clicked')
        assert(not UI.frame:IsShown(), 'its own page, in our window')""")


if __name__ == "__main__":
    unittest.main()
