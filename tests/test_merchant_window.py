"""The merchant window: purchases, layout, scrolling and refresh."""

import unittest

from test_addon import AXE, QUIET_SETUP, SETUP, run


class MerchantTests(unittest.TestCase):
    def test_items_that_do_not_stack_are_bought_one_call_each_and_only_what_fits(self):
        run(QUIET_SETUP + AXE + '''local offer = axeOffer(9)
        freeBagSlots = 5
        local ok, bought = F.Merchant.buy(offer)
        assert(ok and bought == 5, 'only what the bags hold: ' .. tostring(bought))
        assert(#merchantBought == 5 and merchantBought[1][2] == 1, 'one item per call (no Internal Bag Error)')''')

    def test_the_sell_list_holds_what_a_merchant_pays_most_for_except_hidden(self):
        run(QUIET_SETUP + '''F.db.settings.vendorMargin = 0
        addItem(71, 'Murloc Fin', 28, 'commodity'); addItem(72, 'Healing Potion', 75, 'commodity')
        addItem(73, 'Silk Cloth', 150, 'commodity'); addItem(74, 'Wool Cloth', 33, 'commodity')
        putBag(0, 1, 71, 4); putBag(0, 2, 72, 1); putBag(0, 3, 73, 2); putBag(0, 4, 74, 5)
        local history = F.Data.market(F.db, F.Engine.scope()).history
        for _, k in ipairs({ 'c:71', 'c:72', 'c:73' }) do history[k] = { scan = { at = now, market = 20 } } end
        history['c:74'] = { scan = { at = now, market = 5000 } } -- the auction house pays more
        T.hide('c:72', 'Healing Potion')
        local keys = {}
        for _, v in ipairs(T.vendorSellList()) do keys[#keys + 1] = v.key end
        assert(table.concat(keys, ',') == 'c:73,c:71', table.concat(keys, ','))
        MerchantFrame:Show()
        local stacks, money = T.sellAllToVendor()
        assert(stacks == 2 and money == 412 and soldToVendor[1].itemID == 73)''')

    def test_the_merchant_tab_and_button_sell_the_list(self):
        run(QUIET_SETUP + '''F.db.settings.vendorMargin = 0
        addItem(71, 'Murloc Fin', 28, 'commodity'); putBag(0, 1, 71, 4)
        F.Data.market(F.db, F.Engine.scope()).history['c:71'] = { scan = { at = now, market = 20 } }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        assert(UI.merchantButton:IsShown() and UI.merchantButton:GetText():find('^Sell %(1%)'), UI.merchantButton:GetText())
        UI.merchantTab:Click()
        assert(UI.merchantView:IsShown() and UI.merchantView.sellRows[1]:IsShown())
        UI.merchantView.sellAll:Click()
        assert(#soldToVendor == 1, 'one click sells it all')''')

class MerchantLayoutTests(unittest.TestCase):
    def test_one_sell_button_at_a_time_and_tooltips_on_rows(self):
        run(QUIET_SETUP + '''F.db.settings.vendorMargin = 0
        addItem(71, 'Murloc Fin', 28, 'commodity'); putBag(0, 1, 71, 4)
        F.Data.market(F.db, F.Engine.scope()).history['c:71'] = { scan = { at = now, market = 20 } }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        assert(UI.merchantButton:IsShown(), 'the Merchant tab has the button')
        UI.merchantTab:Click()
        assert(not UI.merchantButton:IsShown(), 'the Forever Flip tab has Sell all instead')
        UI.merchantSelect(false)
        assert(UI.merchantButton:IsShown(), 'back on the Merchant tab')
        local row = UI.merchantView.sellRows[1]
        assert(row.bag == 0 and row.slot == 1 and type(row.scripts.OnEnter) == 'function', 'the row shows the bag item tooltip')
        fire('MERCHANT_CLOSED')
        assert(not UI.merchantButton:IsShown() and not UI.merchantView:IsShown())''')

class MerchantScrollTests(unittest.TestCase):
    def test_more_offers_than_rows_scroll_with_the_mouse_wheel(self):
        run(QUIET_SETUP + '''local h = F.Data.market(F.db, F.Engine.scope()).history
        merchantItems = {}
        for i = 1, 7 do
            local id = 600 + i
            addItem(id, 'Ware ' .. i, 5, 'commodity')
            h['c:' .. id] = { scan = { at = now, market = 500 + i }, flow = { hours = 20, sold = { 48, 48, 48, 48 }, pairs = 3, at = now, market = 500 + i } }
            merchantItems[i] = { id = id, price = 100 }
        end
        MerchantFrame:Show(); fire('MERCHANT_SHOW'); UI.merchantTab:Click()
        local view = UI.merchantView
        assert(view.buyTitle:GetText():find('1%-3 / 7'), view.buyTitle:GetText())
        view.buyWheel(nil, -1); view.buyWheel(nil, -1); view.buyWheel(nil, -1); view.buyWheel(nil, -1)
        assert(view.buyTitle:GetText():find('5%-7 / 7'), 'scrolled to the end: ' .. view.buyTitle:GetText())''')

    def test_a_price_line_too_wide_for_the_row_drops_its_labels(self):
        # Vendor 36s 40c • AH 46s 00c ran onto a second line, over the next offer.
        run(QUIET_SETUP + '''measureText = true
        local h = F.Data.market(F.db, F.Engine.scope()).history
        addItem(601, 'Fine Light Crossbow', 5, 'commodity')
        h['c:601'] = { scan = { at = now, market = 4600 }, flow = { hours = 20, sold = { 48, 48, 48, 48 }, pairs = 3, at = now, market = 4600 } }
        merchantItems = { { id = 601, price = 3640 } }
        MerchantFrame:Show(); fire('MERCHANT_SHOW'); UI.merchantTab:Click()
        local row = UI.merchantView.rows[1]
        assert(row:IsShown() and row.prices:GetText():find('Vendor', 1, true), row.prices:GetText())
        assert(row.gain:GetText():find('each', 1, true), row.gain:GetText())
        row.prices.GetWidth = function() return 60 end
        row.gain.GetWidth = function() return 60 end
        UI.merchant(true)
        assert(not row.prices:GetText():find('Vendor', 1, true) and row.prices:GetText():find('->', 1, true), row.prices:GetText())
        assert(not row.gain:GetText():find('each', 1, true) and row.gain:GetText():find('/day', 1, true), row.gain:GetText())''')


    def test_the_deals_total_ends_before_sell_at_and_shows_whole_on_hover(self):
        # "Deals: 5 • all: cost ..., profit ..., expected 33s" ran under Sell at and its box.
        run(QUIET_SETUP + '''measureText = true
        local fs = UI.pageText
        fs:SetText('Deals: 5  •  all: cost 6g 18s, profit 1g 83s, expected 33s')
        fs.GetLeft = function() return 100 end
        UI.dealCheckLabel:Show(); UI.runStop:Hide(); UI.runButton:Hide()
        UI.dealCheckLabel.GetLeft = function() return 400 end
        UI.fitPageText()
        assert(fs.width == 400 - 100 - UI.PAGE_TEXT_GAP, tostring(fs.width))
        assert(UI.pageCut == fs:GetText(), 'the whole line on hover')
        UI.dealCheckLabel.GetLeft = function() return 900 end
        UI.fitPageText()
        assert(fs.width == 0 and UI.pageCut == nil, 'room enough: nothing cut')
        UI.dealCheckLabel:Hide(); UI.runButton:Show(); UI.runStop:Show()
        UI.runStop.GetLeft = function() return 300 end
        UI.runButton.GetLeft = function() return 380 end
        UI.fitPageText()
        assert(fs.width == 0, 'Buy first and Stop are in the footer, not on this line')''')

class MerchantRefreshTests(unittest.TestCase):
    def test_the_sell_list_empties_once_the_bags_settle(self):
        run(QUIET_SETUP + '''F.db.settings.vendorMargin = 0
        addItem(71, 'Murloc Fin', 28, 'commodity'); putBag(0, 1, 71, 4)
        F.Data.market(F.db, F.Engine.scope()).history['c:71'] = { scan = { at = now, market = 20 } }
        MerchantFrame:Show(); fire('MERCHANT_SHOW'); UI.merchantTab:Click()
        assert(UI.merchantView.sellRows[1]:IsShown(), 'listed before the sale')
        F.Trade.sellAllToVendor(); run(0.1); fire('BAG_UPDATE_DELAYED')
        assert(not UI.merchantView.sellRows[1]:IsShown(), 'gone without another click')''')



class MerchantWindowTests(unittest.TestCase):
    def test_game_window_gives_back_a_visible_frame_even_when_it_was_read_faded(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        local alpha, scale = 0, 1 -- the game's frame still fading in when ours opened
        function MerchantFrame:SetAlpha(a) alpha = a end
        function MerchantFrame:GetAlpha() return alpha end
        function MerchantFrame:SetScale(s) scale = s end
        function MerchantFrame:GetScale() return scale end
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local MW = UI.merchantWin
        MW.game:Click()
        assert(MerchantFrame:IsShown() and alpha == 1 and scale == 1, 'the game window is back: ' .. alpha .. ' ' .. scale)''')

    def test_game_window_puts_the_frame_back_where_the_panel_layout_had_it(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        local scale, points = 1, { { 'TOPLEFT', UIParent, 'TOPLEFT', 16, -116 } }
        function MerchantFrame:SetScale(s) scale = s end
        function MerchantFrame:GetScale() return scale end
        function MerchantFrame:GetNumPoints() return #points end
        function MerchantFrame:GetPoint(i) return unpack(points[i]) end
        function MerchantFrame:ClearAllPoints() points = {} end
        function MerchantFrame:SetPoint(p, rel, rp, x, y) points[#points + 1] = { p, rel, rp, x, y } end
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        -- the game's panel layout runs while the frame is shrunk: offsets divided by its scale
        points = { { 'TOPLEFT', UIParent, 'TOPLEFT', 16 / scale, -116 / scale } }
        UI.merchantWin.game:Click()
        assert(scale == 1 and #points == 1 and points[1][4] == 16 and points[1][5] == -116,
            'back on screen: ' .. tostring(points[1] and points[1][4]))''')

    def test_game_window_brings_the_frame_on_screen_when_the_layout_ran_after_it_opened(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        local scale, points = 1, {} -- the merchant event came before the panel layout anchored it
        function MerchantFrame:SetScale(s) scale = s end
        function MerchantFrame:GetScale() return scale end
        function MerchantFrame:GetNumPoints() return #points end
        function MerchantFrame:GetPoint(i) return unpack(points[i]) end
        function MerchantFrame:ClearAllPoints() points = {} end
        function MerchantFrame:SetPoint(p, rel, rp, x, y) points[#points + 1] = { p, rel, rp, x, y } end
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        points = { { 'TOPLEFT', UIParent, 'TOPLEFT', 16 / scale, -116 / scale } }
        UI.merchantWin.game:Click()
        assert(scale == 1 and #points == 1 and points[1][4] == 16 and points[1][5] == -116,
            'on screen: ' .. tostring(points[1] and points[1][4]))''')

    def test_the_game_window_is_parked_at_its_size_not_shrunk(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        enableHooks()
        function UpdateUIPanelPositions() MerchantFrame:ClearAllPoints(); MerchantFrame:SetPoint('TOPLEFT', UIParent, 'TOPLEFT', 16, -116) end
        local scale, alpha, points = 1, 1, {}
        function MerchantFrame:SetScale(s) scale = s end
        function MerchantFrame:GetScale() return scale end
        function MerchantFrame:SetAlpha(a) alpha = a end
        function MerchantFrame:GetAlpha() return alpha end
        function MerchantFrame:GetNumPoints() return #points end
        function MerchantFrame:GetPoint(i) return unpack(points[i]) end
        function MerchantFrame:ClearAllPoints() points = {} end
        function MerchantFrame:SetPoint(p, rel, rp, x, y) points[#points + 1] = { p, rel, rp, x, y } end
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        MerchantFrame:Show(); UpdateUIPanelPositions(); fire('MERCHANT_SHOW')
        assert(scale == 1 and alpha == 0 and points[1][4] == -4000, 'parked off screen at its size')
        UpdateUIPanelPositions() -- another panel opened: the layout brings it back
        assert(points[1][4] == -4000, 'parked again')
        UI.merchantWin.game:Click()
        assert(alpha == 1 and points[1][4] == 16 and points[1][5] == -116, 'back where the layout had it')
        UpdateUIPanelPositions()
        assert(points[1][4] == 16, 'the game window stays when it is the one in front')''')

    def test_game_window_gives_the_tabs_back_their_width(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        local scale = 1
        function MerchantFrame:SetScale(s) scale = s end
        function MerchantFrame:GetScale() return scale end
        local widths = {}
        for i = 1, 2 do
            local tab = CreateFrame('Button', 'MerchantFrameTab' .. i, MerchantFrame)
            widths[i] = 90 + i
            function tab:GetWidth() return widths[i] end
            function tab:SetWidth(w) widths[i] = w end
        end
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        -- the game sizes a tab to its caption while the frame is shrunk
        widths[1] = 14186
        UI.merchantWin.game:Click()
        assert(widths[1] == 91 and widths[2] == 92, 'tab widths: ' .. widths[1] .. ' ' .. widths[2])''')

    def test_game_window_keeps_a_frame_the_player_sees(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        local points = {}
        function MerchantFrame:GetNumPoints() return #points end
        function MerchantFrame:GetPoint(i) return unpack(points[i]) end
        function MerchantFrame:ClearAllPoints() points = {} end
        function MerchantFrame:SetPoint(p, rel, rp, x, y) points[#points + 1] = { p, rel, rp, x, y } end
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        points = { { 'TOPLEFT', UIParent, 'TOPLEFT', 300, -200 } } -- moved by another addon
        UI.merchantWin.game:Click()
        assert(points[1][4] == 300 and points[1][5] == -200, 'left where it was')''')

    def test_a_click_buys_the_amount_set_and_rows_say_what_you_hold(self):
        run(SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        putBag(0, 1, 72, 7)
        local bought
        F.Compat.merchantBuy = function(i, qty) bought = { i, qty } end
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local MW = UI.merchantWin
        local row = MW.goods[1]
        assert(row.price:GetText():find('you have 7', 1, true), row.price:GetText())
        MW.amount:SetText('5')
        row:Click()
        assert(bought and bought[1] == 1 and bought[2] == 5, 'five bought with one click')
        merchantItems[1].available=2
        row:Click()
        assert(bought[2]==2,'use current stock when a merchant sells out')''')

    def test_long_totals_share_the_footer_with_the_wallet_and_repair_cost(self):
        run(SETUP + r'''
        local F, UI=ForeverFlip, ForeverFlip.UI
        F.Compat.repairCost=function() return 12345678 end
        F.Trade.vendorSellList=function()
            return {{bag=0,slot=1,id=10,key='c:10',price=12345678,count=1}}
        end
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local win, sell=UI.merchantWin, UI.merchantButton
        win.money.GetStringWidth=function() return 140 end
        UI.merchant(true)
        assert(sell:IsShown() and sell:GetText()=='Sell (1)', sell:GetText())
        assert(win.repair:GetSize()+sell:GetSize()+140+52<=win.frame:GetSize())
        tooltipLines={}
        sell.scripts.OnEnter(sell)
        assert(table.concat(tooltipLines):find(sell.fullSale,1,true))
        ''')


if __name__ == "__main__":
    unittest.main()
