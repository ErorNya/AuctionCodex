"""More, in the window's header: other addons' auction-house tabs only, never the game's own."""
import unittest

from test_addon import SETUP, run, runtime
from test_window import HOUSE


class MoreTests(unittest.TestCase):
    def test_more_stays_above_the_embedded_house_and_switches_directly_between_pages(self):
        runtime(False).execute(HOUSE + """
            local W = F.UI.win
            local make = CreateFrame
            function CreateFrame(...)
                local frame = make(...)
                function frame:SetFrameStrata(name)
                    -- Moving a live child between strata can reset its level.
                    if rawget(self,'strata') and self.strata ~= name then self.level = 0 end
                    self.strata = name
                end
                function frame:GetFrameLevel()
                    return rawget(self, 'level') or 10
                end
                function frame:SetFrameLevel(level) self.level = level end
                function frame:Raise() self.raised = true end
                function frame:SetScale(scale) self.scale = scale end
                function frame:GetScale() return rawget(self, "scale") or 1 end
                function frame:GetFrameStrata()
                    return rawget(self, 'strata') or self.parent:GetFrameStrata()
                end
                function frame:EnableMouse(on) self.mouse = on end
                return frame
            end
            F.db.introSeen = true
            fire('AUCTION_HOUSE_SHOW')
            local pages, selected = {'Shopping', 'Selling', 'Cancelling', 'Auctionator'}
            local tabs = {}
            for i, name in ipairs(pages) do
                local tab = CreateFrame('Button', nil, house)
                tab:SetText(name)
                tab:SetScript('OnClick', function()
                    selected = name
                    house:SetFrameStrata("DIALOG")
                    house:SetFrameLevel(500)
                end)
                tabs[i] = tab
            end
            F.UI.tabLib = { internalState = { Tabs = tabs } }
            W.refreshMore()
            local order = { MEDIUM = 1, HIGH = 2, DIALOG = 3, FULLSCREEN = 4, FULLSCREEN_DIALOG = 5 }
            local function aboveHouse(button)
                return button:IsVisible() and order[button:GetFrameStrata()] > order[house:GetFrameStrata()]
            end
            local function header()
                assert(W.head:IsVisible() and W.close:IsVisible() and W.purse:IsVisible())
                for _, b in pairs(W.tabs) do assert(b:IsVisible() and b:IsEnabled()) end
                assert(W.head:GetFrameLevel() > 0 and order[W.head:GetFrameStrata()] > order[W.frame:GetFrameStrata()])
                assert(W.more:IsVisible() and W.more:IsEnabled())
            end
            for i, name in ipairs(pages) do
                header()
                W.more:Click()
                assert(W.menu:IsVisible() and W.menu.rows[i].label:GetText() == name)
                W.menu.rows[i]:Click()
                assert(selected == name and W.view == 'other' and not W.menu:IsShown())
                assert(house.alpha == 1 and aboveHouse(W.more), 'the embedded page covers More')
                W.frame:SetScale(.85)
                W.more:Click()
                header()
                assert(W.menu:IsVisible() and W.menu.mouse and aboveHouse(W.menu.rows[1]))
                assert(W.menu.parent == UIParent and W.menu:GetScale() == .85 and W.menu.raised)
                assert(W.menu.rows[1].mouse and W.menu:GetFrameStrata() == 'FULLSCREEN_DIALOG')
                assert(selected == name and W.view == 'other', 'opening the list must keep the active page')
                W.more:Click()
                assert(not W.menu:IsShown() and selected == name)
            end
            for _, key in ipairs({'codex', 'buy', 'sell', 'mine', 'codex'}) do
                W.more:Click()
                W.tabs[key]:Click()
                assert(W.view == key and not W.menu:IsShown())
                assert(house.alpha == 0 and house.strata == 'MEDIUM')
                if key == 'codex' then F.UI.show('settings:display') end
                header()
                W.more:Click()
                assert(W.menu:IsVisible())
                W.menu.rows[2]:Click()
                assert(W.view == 'other' and selected == 'Selling' and not W.menu:IsShown())
                header()
                W.more:Click()
                local down = W.menu:GetScript('OnEvent')
                down(W.menu,'GLOBAL_MOUSE_DOWN')
                assert(W.menu:IsVisible(), 'mouse down over the dropdown must reach its rows')
                pointerAway = true
                down(W.menu,'GLOBAL_MOUSE_DOWN')
                pointerAway = false
                assert(not W.menu:IsShown() and W.view == 'other')
            end
            W.more:Click()
            W.hide()
            assert(not W.menu:IsShown() and house.alpha == 1 and house.strata == 'MEDIUM')
        """)

    def test_more_lists_only_other_addons_tabs(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        F.db.introSeen = true
        local function tab(name, text)
            local b = CreateFrame('Button', name)
            b.GetName = function() return name end
            b.GetText = function() return text end
            return b
        end
        AuctionHouseFrame.Tabs = { tab('AuctionHouseFrameBuyTab', 'Buy'), tab('AuctionHouseFrameSellTab', 'Sell'),
            tab('AuctionHouseFrameAuctionsTab', 'Auctions'), tab('AuctionHouseFrameTokenTab', 'Token') }
        local ours = tab('LibAHFrame-1.0-ForeverFlip', 'Forever Flip')
        UI.tabLib = { internalState = { Tabs = { ours } }, GetButton = function() return ours end }
        UI.auctionHouseShown()
        assert(#UI.win.otherTabs() == 0, 'the game tabs and ours are not other addons')
        assert(not UI.win.more:IsShown(), 'More hides without another addon')
        local clicked
        local other = tab('LibAHFrame-1.0-AuctionatorTabs_Shopping', 'Shopping')
        other:SetScript('OnClick', function() clicked = true end)
        table.insert(UI.tabLib.internalState.Tabs, other)
        -- The other addon registered after our AUCTION_HOUSE_SHOW handler.
        local root = UI.tabRoot
        root:GetScript('OnUpdate')(root, .5)
        local list = UI.win.otherTabs()
        assert(#list == 1, 'count ' .. #list)
        assert(list[1].name == 'Shopping', tostring(list[1].name))
        assert(UI.win.more:IsShown(), 'more shown')
        UI.win.more:Click()
        assert(UI.win.menu.rows[1].label:GetText() == 'Shopping')
        table.insert(UI.tabLib.internalState.Tabs, tab('LibAHFrame-1.0-AuctionatorTabs_Selling', 'Selling'))
        root:GetScript('OnUpdate')(root, 1.5)
        assert(UI.win.menu.rows[2]:IsVisible() and UI.win.menu.rows[2].label:GetText() == 'Selling')
        UI.win.menu.rows[1]:Click()
        assert(UI.win.view == 'other', 'view')
        assert(clicked, 'clicked')
        assert(not UI.frame:IsShown(), 'its own page, in our window')""")

    def test_tab_added_to_the_game_list_after_the_first_recheck(self):
        runtime(False).execute(HOUSE + """
            local UI = F.UI
            local W = UI.win
            house.Tabs = {CreateFrame('Button'), CreateFrame('Button'), CreateFrame('Button')}
            fire('AUCTION_HOUSE_SHOW')
            local root = UI.tabRoot
            local tab = CreateFrame('Button', 'OtherTab', house)
            tab:SetText('Wishlist')
            tab:Hide()
            table.insert(house.Tabs, tab)
            root:GetScript('OnUpdate')(root, .5)
            assert(not W.more:IsShown())
            tab:Show()
            local alphaOnClick
            tab:SetScript('OnClick', function() alphaOnClick = house.alpha end)
            root:GetScript('OnUpdate')(root, 1.5)
            assert(W.more:IsVisible() and W.view == 'codex' and not root:GetScript('OnUpdate'))
            W.more:Click()
            assert(W.menu.rows[1].label:GetText() == 'Wishlist')
            W.menu.rows[1]:Click()
            assert(not W.menu:IsShown() and W.view == 'other' and alphaOnClick == 1)
            W.tabs.codex:Click()
            tab:Hide()
            W.more:Click()
            assert(not W.menu:IsShown() and not W.more:IsShown())
        """)


if __name__ == "__main__":
    unittest.main()
