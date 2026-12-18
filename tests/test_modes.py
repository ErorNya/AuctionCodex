"""The welcome page of the first opening, and the two modes: the small simple window and the tab."""
import unittest

from test_addon import SETUP, run

SIMPLE = SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
F.db.settings.mode = 'simple'
"""


class ModeTests(unittest.TestCase):
    def test_welcome_simple_choice_survives_reopening(self):
        run(SIMPLE + """F.db.introSeen = nil
        UI.auctionHouseShown()
        UI.welcomeFrame.simpleChoice:Click()
        UI.welcomeFrame.go(5)
        UI.welcomeFrame.nextButton:Click()
        assert(F.db.settings.openSimple and UI.simple:IsShown())
        fire('AUCTION_HOUSE_CLOSED')
        assert(not UI.simple:IsShown())
        fire('AUCTION_HOUSE_SHOW')
        assert(UI.simple:IsShown() and UI.win.view == 'buy')
        """)

    def test_the_welcome_page_shows_once_and_picks_the_mode(self):
        run(SIMPLE + """F.db.introSeen = nil
        UI.auctionHouseShown()
        assert(UI.welcomeFrame:IsShown() and not F.db.introSeen and not UI.win.frame:IsShown())
        fire('AUCTION_HOUSE_CLOSED')
        assert(not F.db.introSeen, 'closing the house before the end keeps the setup for next time')
        fire('AUCTION_HOUSE_SHOW')
        assert(UI.welcomeFrame:IsShown() and not UI.win.frame:IsShown())
        UI.welcomeFrame.expertChoice:Click()
        UI.welcomeFrame.skip:Click()
        assert(not UI.welcomeFrame:IsShown() and F.db.settings.mode == 'expert' and F.db.introSeen)
        assert(UI.win.frame:IsShown() and UI.frame:IsShown(), 'the window opens once the setup ends')
        UI.auctionHouseShown()
        assert(not UI.welcomeFrame:IsShown() and not (UI.simple and UI.simple:IsShown()))""")

    def test_simple_mode_centres_the_pair_and_expert_moves_back(self):
        run(SIMPLE + """F.db.settings.simpleAt = nil
        UI.auctionHouseShown()
        local win, at = UI.win.frame, {"TOP", UIParent, "TOP", -26, -75}
        function win:GetPoint() return unpack(at) end
        function win:SetPoint(...) at = {...} end
        local function x() return at[4] end
        local alone = x()
        UI.setMode('simple')
        assert(UI.simple:IsShown() and UI.simple.dockWidth > 0)
        assert(math.abs(x() - (alone - UI.simple.dockWidth / 2)) < 0.01, 'half the small window to the left')
        UI.setMode('simple')
        assert(math.abs(x() - (alone - UI.simple.dockWidth / 2)) < 0.01, 'not twice')
        UI.setMode('expert')
        assert(math.abs(x() - alone) < 0.01, 'back where it was')""")

    def test_the_house_opens_on_our_window_and_simple_mode_is_a_choice(self):
        run(SIMPLE + """UI.auctionHouseShown()
        assert(UI.win.frame:IsShown() and UI.frame:IsShown(), 'our window, not the game frame')
        assert(not (UI.simple and UI.simple:IsShown()) and F.db.settings.mode == 'expert')
        UI.setMode('simple')
        assert(UI.simple:IsShown() and UI.win.frame:IsShown() and UI.win.view == 'buy',
            'simple mode: our Buy tab and the small window beside it')
        UI.frame:Hide()
        local screen = F.Engine.screen()
        assert(screen.simple and screen.shown and not screen.covers and screen.section == 'deals')
        for _, tab in ipairs({ 'sell', 'auctions', 'buy' }) do
            UI.simple.tabs[tab]:Click()
            assert(UI.simpleState.tab == tab)
        end
        UI.simple.expert:Click()
        assert(not UI.simple:IsShown() and F.db.settings.mode == 'expert' and UI.win.view == 'codex')
        UI.modeButton:Click()
        assert(UI.simple:IsShown())
        fire('AUCTION_HOUSE_CLOSED')
        assert(not UI.simple:IsShown())""")

    def test_simple_control_surfaces_follow_selection_and_buy_readiness(self):
        run(SIMPLE + """UI.showSimple()
        UI.frame:Hide()
        local w = UI.simple
        for _, name in ipairs({'sell', 'auctions', 'buy'}) do
            w.tabs[name]:Click()
            UI.refreshSimple()
            for id, tab in pairs(w.tabs) do
                assert(tab.segFill:IsShown() == (id == name))
                tab:GetScript('OnEnter')(tab)
                tab:GetScript('OnLeave')(tab)
                assert(tab.segFill:IsShown() == (id == name))
            end
        end
        local b, width = w.main, 370
        b.GetWidth = function() return width end
        b.GetHeight = function() return 51 end
        local slice = b.codexSlice
        assert(not b:IsEnabled() and slice.artStyle == 'btn-blue-off')
        slice:set('btn-blue-off') -- the mock has no secure SetEnabled hook
        assert(slice.art:IsShown() and not slice.m:IsShown())
        F.Trade.op = {state='quoted', cost=150}
        UI.refreshSimple()
        assert(not b:IsEnabled())
        F.Trade.op=nil
        fullScan()
        local d=assert(F.Deals.get('c:10','all'))
        F.Engine.emit('select',d.key)
        F.Trade.op = {state='quoted', key=d.key, route=F.Deals.routeOf(d), cost=150}
        UI.refreshSimple()
        assert(b:IsEnabled() and b:GetText():find('Confirm') and slice.artStyle == 'btn-blue')
        slice:set('btn-blue')
        assert(slice.art:IsShown() and not slice.m:IsShown())
        width = 385
        slice:show(true)
        assert(not slice.art:IsShown() and slice.m:IsShown())
        width = 370
        F.db.settings.accent = 'cyan'
        UI.theme.applyPreferences()
        assert(not slice.art:IsShown() and slice.m:IsShown() and b:IsEnabled())""")

    def test_each_mode_leaves_the_other(self):
        run(SIMPLE + """local clicks = 0
        AuctionHouseFrame.BuyTab = CreateFrame('Button')
        AuctionHouseFrame.BuyTab:SetScript('OnClick', function() clicks = clicks + 1 end)
        UI.setMode('simple')
        assert(UI.simple:IsShown() and UI.win.view == 'buy')
        UI.frame:GetScript('OnShow')(UI.frame)
        assert(not UI.simple:IsShown(), 'the tab closes the small window')""")

    def test_the_progress_bar_follows_the_scan(self):
        run(SIMPLE + """UI.frame:Hide()
        UI.showSimple()
        assert(UI.simple.progress.text:GetText():find('scan'))
        F.Scan.progress = function() return 'scan_reading', 50, 200 end
        local value
        UI.simple.progress.SetValue = function(_, v) value = v end
        UI.refresh()
        assert(value == 0.25 and UI.simple.progress.text:GetText():find('50'))""")

    def test_sell_reads_prices_at_once_and_the_wheel_presses_the_button(self):
        run(SIMPLE + """local asked, posts = 0, 0
        F.Trade.readPrices = function(list) asked = asked + #list end
        F.Trade.toPostAll = function() return { { key = 'c:10', id = 10, kind = 'commodity', count = 1 } } end
        F.Trade.postAll = function() posts = posts + 1 return true end
        F.Trade.postReady = function() return true end
        F.Trade.wayReady = function() return true end
        F.AH.isOpen = function() return true end
        local bound = {}
        SetOverrideBindingClick = function(_, _, key, name) bound[key] = name end
        ClearOverrideBindings = function() bound = {} end
        UI.frame:Hide()
        UI.showSimple()
        UI.simple.tabs.sell:Click()
        UI.refresh()
        assert(asked == 1, 'prices are asked once, without a click')
        UI.simple.main:GetScript('OnEnter')(UI.simple.main)
        assert(bound.MOUSEWHEELDOWN == 'ForeverFlipWheelPost')
        UI.simple.wheelPress:Click()
        assert(posts == 1)
        UI.simple.main:GetScript('OnLeave')(UI.simple.main)
        assert(not bound.MOUSEWHEELDOWN)""")

    def test_shift_click_searches_the_name_in_the_buy_tab(self):
        run(SIMPLE + """fullScan()
        UI.frame:Hide()
        UI.showSimple()
        UI.refresh()
        local text, asked
        AuctionHouseFrame.SearchBar = CreateFrame('Frame')
        AuctionHouseFrame.SearchBar.SearchBox = CreateFrame('EditBox')
        F.AH.playerBrowse = function(name) asked = name end
        F.AH.isOpen = function() return true end
        IsModifiedClick = function(kind) return kind == 'CHATLINK' end
        local row = UI.simple.rows[1]
        row:Click()
        text = AuctionHouseFrame.SearchBar.SearchBox:GetText()
        assert(asked and asked == text and not asked:find('[', 1, true), tostring(asked))
        assert(UI.simpleState.selected == nil, 'a search is not a pick')""")

    def test_a_deal_is_picked_and_bought_from_the_simple_window(self):
        run(SIMPLE + """fullScan()
        UI.showSimple()
        UI.frame:Hide()
        UI.refresh()
        local row = UI.simple.rows[1]
        assert(row:IsShown() and row.key, 'a deal is listed')
        local hovered
        UI.showTooltip = function(_, key) hovered = key end
        row:GetScript('OnEnter')(row)
        assert(hovered == row.key and UI.simple.amount:GetText() == 'Profit')
        row:Click()
        assert(UI.simpleState.selected == row.key)
        UI.simple.second:Click()
        UI.simple.main:Click()
        UI.refresh()""")

    def test_check_all_checks_the_open_list_and_stops(self):
        run(SIMPLE + """fullScan()
        UI.showSimple()
        UI.frame:Hide()
        UI.refresh()
        assert(UI.simple.second:GetText() == 'Check all')
        UI.simple.second:Click()
        local _, total, active = F.Deals.batchProgress('deals:all')
        assert(active and total == #F.Deals.list, tostring(total))
        UI.refresh()
        assert(UI.simple.second:GetText() == 'Stop')
        UI.simple.second:Click()
        assert(not F.Deals.stoppingWork())""")

    def test_the_buy_keys_act_on_the_highlighted_deal_not_the_tabs(self):
        run(SIMPLE + """fullScan()
        UI.showSimple()
        UI.frame:Hide()
        UI.refresh()
        local row = UI.simple.rows[1]
        row:Click()
        UI.selected, UI.section, UI.filter = 'c:999', 'deals', 'vendor' -- what the tab last showed
        local bought, run_
        F.Trade.buy = function(key) bought = key return true end
        F.Trade.runClick = function() run_ = true return true end
        F.Engine.keyBuy()
        assert(bought == row.key, tostring(bought))
        bought = nil
        F.Engine.keyBuyNext()
        assert(not run_, 'the vendor run is not on screen')""")

    def test_the_wheel_is_given_back_as_combat_starts(self):
        run(SIMPLE + """local bound = {}
        SetOverrideBindingClick = function(_, _, key, name) bound[key] = name end
        ClearOverrideBindings = function() bound = {} end
        UI.frame:Hide()
        UI.showSimple()
        UI.simple.tabs.sell:Click()
        UI.simple.main:GetScript('OnEnter')(UI.simple.main)
        assert(bound.MOUSEWHEELUP)
        local press = UI.simple.wheelPress
        press:GetScript('OnEvent')(press, 'PLAYER_REGEN_DISABLED')
        assert(not bound.MOUSEWHEELUP)""")

    def test_the_price_shown_is_the_price_a_click_posts_at(self):
        run(SIMPLE + """local T = F.Trade
        T.scanPrice = function() return nil end
        T.suggest = function() return 899, 957, 900, 'undercut' end
        assert(T.clickPrice({ key = 'c:10', kind = 'commodity' }) == 957)
        F.db.settings.belowMin = 'hold'
        assert(T.clickPrice({ key = 'c:10', kind = 'commodity' }) == nil)""")

    def test_patient_posts_at_the_median_and_quick_at_the_undercut(self):
        run(SIMPLE + """local T = F.Trade
        T.scanPrice = function() return nil end
        T.suggest = function() return 900, 500, 901, 'undercut' end
        T.patientPrice = function(key, quick) return math.max(1200, quick + 1) end
        assert(T.clickPrice({ key = 'c:10', kind = 'commodity' }) == 900)
        F.db.settings.saleMode = 'patient'
        assert(T.clickPrice({ key = 'c:10', kind = 'commodity' }) == 1200)""")

    def test_the_lowest_price_is_yours_only_when_your_lot_is_that_cheap(self):
        run(SIMPLE + """local id = 10
        F.Sniper.low = function() return { price = 500, at = now, own = true } end
        F.AH.kindOf = function() return 'commodity' end
        F.Trade.owned = { { id = id, price = 1249 } }
        local _, _, own = UI.lowestFor({}, 'c:10', id, now)
        assert(not own)
        F.Trade.owned = { { id = id, price = 500 } }
        _, _, own = UI.lowestFor({}, 'c:10', id, now)
        assert(own)""")


if __name__ == "__main__":
    unittest.main()
