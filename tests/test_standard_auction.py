import unittest

from test_addon import run, runtime, source
from test_window import HOUSE


DISPLAY = """
    local F, UI, house = ForeverFlip, ForeverFlip.UI, AuctionHouseFrame
    UI.show("settings:display")
    local button = UI.standardAuctionButton
    assert(button:IsVisible() and button:IsEnabled())
"""


class StandardAuctionTests(unittest.TestCase):
    def test_button_restores_the_original_frame_and_preserves_this_visit(self):
        runtime(False).execute(HOUSE + """
            house.alpha, house.scale, house.strata = .92, .85, "HIGH"
            function house:GetAlpha() return self.alpha end
            local points = { { "TOPLEFT", UIParent, "TOPLEFT", 77, -51 } }
            function house:GetNumPoints() return #points end
            function house:GetPoint(i) return unpack(points[i]) end
            function house:ClearAllPoints() points = {} end
            function house:SetPoint(...) points[#points + 1] = { ... } end
            local browse = CreateFrame("Frame", nil, house)
            house.BrowseResultsFrame = browse
            local clicks = 0
            house.Tabs[1]:SetScript("OnClick", function() clicks = clicks + 1 end)
            local s = F.db.settings
            s.openSimple, s.startTab, s.openPage = false, "codex", "shop"
            fire("AUCTION_HOUSE_SHOW")
        """ + DISPLAY + """
            F.Engine.spent = 351
            local count = #calls
            button:Click()
            assert(F.AH.isOpen() and F.AH.playerUse() == "buy" and not F.Engine.screen().covers)
            assert(not UI.win.frame:IsShown() and not UI.frame:IsShown() and not UI.canShowStandardAuction())
            assert(house.alpha == .92 and house.scale == .85 and house.strata == "HIGH")
            assert(#points == 1 and points[1][2] == UIParent and points[1][4] == 77 and points[1][5] == -51)
            assert(not rawget(house, "codexBg") and not rawget(browse, "codexBg"))
            assert(#calls == count and clicks == 0 and F.Engine.spent == 351)
            assert(not s.openSimple and s.startTab == "codex" and s.openPage == "shop")
            UI.tabButton:Click()
            assert(UI.frame:IsVisible() and UI.settingsTab == "display" and house.alpha == 0)
            assert(F.Engine.screen().covers and not F.AH.nativeShown())
            button:Click()
            fire("AUCTION_HOUSE_CLOSED")
            fire("AUCTION_HOUSE_SHOW")
            assert(UI.win.view == "codex" and UI.frame:IsVisible() and UI.section == "shop")
        """)

    def test_button_rechecks_availability_before_leaving(self):
        run(DISPLAY + """
            local function available(expected)
                UI.refresh()
                assert(button:IsEnabled() == expected and UI.canShowStandardAuction() == expected)
                if not expected then
                    assert(not UI.showStandardAuction())
                    assert(UI.frame:IsVisible() and UI.win.view == "codex")
                end
            end
            F.Trade.op = {state="awaiting"}
            button:Click()
            assert(F.Trade.op.state == "awaiting" and UI.frame:IsVisible())
            available(false)
            F.Trade.op = nil
            F.Trade.lastPost = {at=now, ids={}, auctions=1}
            available(false)
            F.Trade.lastPost = nil
            InCombatLockdown = function() return true end
            available(false)
            InCombatLockdown = nil
            house:Hide()
            available(false)
            house:Show()
            available(true)
        """)

    def test_open_quote_and_trading_keys_cannot_act_behind_the_standard_window(self):
        run(DISPLAY + """
            local E, T = F.Engine, F.Trade
            T.op = {state="quoted", id=10, qty=2}
            button:Click()
            assert(not T.op and lastCall("CancelCommoditiesPurchase"))
            local count = #calls
            local input = 0
            E.input = function() input = input + 1 end
            E.keyBuy()
            E.keyBuyNext()
            E.keyPost()
            E.keyCancel()
            assert(input == 0 and #calls == count)
            UI.tabButton:Click()
            UI.selected = nil
            E.keyBuy()
            assert(input == 1)
        """)

    def test_post_confirmation_cannot_survive_a_switch(self):
        run(DISPLAY + """
            local T = F.Trade
            T.lastItem = {key="i:10"}
            T.lastPost = {at=now, ids={}, auctions=1}
            T.onPostWarning()
            assert(T.pendingPost)
            UI.showWelcome()
            button:Click()
            assert(not T.pendingPost and not T.lastItem and not lastCall("PostItem"))
            assert(not UI.welcomeFrame:IsShown() and UI.win.view == "standard")
        """)

    def test_return_via_the_bundled_tab_and_recovery_from_a_blocked_tab(self):
        lua = runtime(False)
        lua.execute("strmatch = string.match")
        for name in ("LibStub.lua", "LibAHTab.lua"):
            lua.execute(source(name).read_text(encoding="utf-8"))
        lua.execute("""
            enableHooks()
            local make = CreateFrame
            function CreateFrame(kind, ...)
                local w = make(kind, ...)
                function w:IsObjectType(name) return self.kind == name end
                return w
            end
            function PanelTemplates_TabResize() end
            function PanelTemplates_SelectTab(tab) tab:Disable() end
            function PanelTemplates_DeselectTab(tab) tab:Enable() end
            local house = AuctionHouseFrame
            local browse = CreateFrame("Frame", nil, house)
            house.BrowseResultsFrame = browse
            local buy = house.Tabs[1]
            buy:Disable()
            function house:SetDisplayMode(mode)
                browse:SetShown(#mode > 0)
                if #mode > 0 then buy:Disable() end
            end
            local clicks = 0
            buy:SetScript("OnClick", function()
                clicks = clicks + 1
                house:SetDisplayMode({"BrowseResultsFrame"})
            end)
            fire("AUCTION_HOUSE_SHOW")
        """ + DISPLAY + """
            local tab = UI.tabLib:GetButton("ForeverFlip")
            button:Click()
            for i = 1, 3 do
                assert(UI.win.view == "standard" and browse:IsShown() and not UI.tabPage:IsShown())
                tab:Click()
                assert(UI.win.view == "codex" and not browse:IsShown() and UI.tabPage:IsShown())
                assert(button:IsEnabled() and button:IsVisible())
                button:Click()
                assert(clicks == i)
            end
            tab:Click()
            local root = UI.tabLibRoot
            root:GetScript("OnUpdate")(root, .5)
            root:GetScript("OnUpdate")(root, 1.5)
            assert(not UI.win.more:IsShown() and not root:GetScript("OnUpdate"))
            local other = CreateFrame("Frame", nil, house)
            UI.tabLib:CreateTab("Example", other, "Example")
            assert(UI.win.more:IsVisible() and UI.settingsTab == "display" and UI.frame:IsVisible())
            UI.win.more:Click()
            UI.win.menu.rows[1]:Click()
            assert(UI.win.view == "other" and other:IsVisible())
            local second = CreateFrame("Frame", nil, house)
            UI.tabLib:CreateTab("Second", second, "Second")
            for _, index in ipairs({2, 1}) do
                UI.win.more:Click()
                assert(UI.win.menu:IsVisible() and UI.win.menu.rows[index]:IsVisible())
                UI.win.menu.rows[index]:Click()
                assert(UI.win.view == "other" and not UI.win.menu:IsShown())
                assert(other:IsVisible() == (index == 1) and second:IsVisible() == (index == 2))
            end
            UI.win.show("codex")
            assert(other:IsShown() and not UI.tabPage:IsShown())
            button:Click()
            assert(browse:IsShown() and not other:IsShown() and clicks == 4)
            tab:Click()
            buy:Disable()
            UI.refresh()
            assert(not button:IsEnabled())
            buy:Enable()
            buy:SetScript("OnClick", function() error("blocked") end)
            assert(not UI.showStandardAuction() and UI.frame:IsVisible() and UI.win.view == "codex")
            buy:SetScript("OnClick", function() end)
            assert(not UI.showStandardAuction() and UI.frame:IsVisible())
        """)
