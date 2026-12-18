"""The maintainer's list of 18 December 2026: the item panel's captions, the Advisor's buttons and
note, the Rivals footer, the tooltip default and the other fixes of that round."""

import unittest

from test_addon import SETUP, SNIPE, run
from test_advisor import ADVISOR
from test_median_resale import BASE
from test_transfer import TWO_HOUSES
from test_crafting import CRAFT


class AdvisorLayoutTests(unittest.TestCase):
    def test_the_rivals_note_stays_above_ignore_seller(self):
        run(ADVISOR + '''
        local UI = F.UI
        F.db.rivals = { [F.Engine.scope()] = { Bob = { under = 6, cheapest = 6, items = { ['c:10'] = true }, at = now } } }
        local bottom
        UI.show('advisor:plan'); UI.refresh()
        UI.advisorNote.SetPoint = function(_, point, _, _, _, y)
            if point == 'BOTTOMLEFT' then bottom = y end
        end
        UI.show('advisor:rivals'); UI.refresh()
        assert(UI.advisorButtons.sellers:IsShown() and UI.advisorNote:IsShown())
        assert(bottom and bottom >= UI.PAGE_ROW, 'the note sits above the button row: ' .. tostring(bottom))''')


class TooltipDefaultTests(unittest.TestCase):
    def test_tooltip_lines_show_without_shift_on_a_new_profile(self):
        run(SETUP + '''assert(ForeverFlip.Data.DEFAULTS.tooltipShift == false)
        assert(ForeverFlip.db.settings.tooltipShift == false)''')


class ItemPanelTests(unittest.TestCase):
    def test_short_captions_leave_room_for_the_weekday(self):
        run(SETUP + '''local L = ForeverFlip.Locale.text
        local seen = {}
        for _, w in ipairs(widgets) do
            local t = rawget(w, 'text')
            if t then seen[t] = true end
        end
        assert(seen[L('Buy on')] and seen[L('Sell on')], 'short captions on the stat card')
        assert(not seen[L('Best time to buy')], 'the long caption is only the hover title')''')


class ShoppingListTests(unittest.TestCase):
    def test_remove_all_asks_then_empties_the_list_and_keeps_orders(self):
        run(SETUP + '''local F, UI = ForeverFlip, ForeverFlip.UI
        StaticPopupDialogs = {}
        local shown
        StaticPopup_Show = function(which) shown = which end
        assert(F.Shopping.add('c:10', 500, 20, 'Linen Cloth'))
        assert(F.Shopping.add('c:20', 900, 5, 'Wool Cloth'))
        assert(F.Shopping.order('c:30', 100, 1, 'Silk'))
        UI.show('shop'); UI.refresh()
        assert(UI.shopRemoveAll:IsShown() and UI.shopRemoveAll:IsEnabled())
        UI.shopRemoveAll:Click()
        assert(shown == 'FOREVERFLIP_SHOP_CLEAR' and #F.Shopping.keys() == 2, 'asked first, nothing removed yet')
        StaticPopupDialogs.FOREVERFLIP_SHOP_CLEAR.OnAccept()
        assert(#F.Shopping.keys() == 0 and F.Shopping.orderEntry('c:30'), 'the list is empty, the order stays')
        UI.refresh()
        assert(not UI.shopRemoveAll:IsEnabled())''')


class DealNoticeTests(unittest.TestCase):
    def test_a_commodity_deal_notice_names_the_item_not_its_key(self):
        run(SNIPE + '''fullScan();ForeverFlip.db.settings.autoVerify=true;ForeverFlip.db.settings.sniper=true
        addAuction(40,200,4)
        run(1.1);answer()
        local banner=ForeverFlip.UI.dealNotice
        local caption=banner.caption:GetText()
        assert(banner:IsShown() and caption~='c:40' and not caption:find('^c:'), caption)
        assert(caption==ForeverFlip.Util.itemInfo(40), caption)''')


class SiteSalesTests(unittest.TestCase):
    def test_resale_without_own_sales_takes_est_day_and_sure_from_the_site(self):
        run(BASE + '''local h = { days = {} }
        for i = 1, 5 do h.days[i] = { d = today - (5 - i), m = 10000, min = 10000, n = 10 } end
        local ctx = { kind = 'commodity', history = h, now = now, budget = 10000000, itemBudget = 10000000,
            deposit = function() return 0 end, settings = { minProfit = 100, minROI = 0.01 } }
        local d, why = M.evaluate(rows, ctx)
        assert(not d and why == 'collecting', 'no sales of its own, no site: still learned ' .. tostring(why))
        ctx.siteDemand = function(price) return { pairs = 2, perDay = 12, sold = 12, hours = 24, site = true } end
        ctx.siteSure = function() return 0.7 end
        d = assert(M.evaluate(rows, ctx), 'the site sales make it a deal')
        assert(d.mode == 'flip' and d.siteSales and d.perDay == 12, tostring(d.perDay))
        assert(d.review == nil, 'a deal, not a review row')''')

    def test_site_demand_reads_the_community_rate_of_the_current_house(self):
        run(BASE + '''local h = { days = {}, community = { s = 24, h = 24 } }
        for i = 1, 5 do h.days[i] = { d = today - (5 - i), m = 10000, min = 10000, n = 10 } end
        market.history['c:10'] = h
        local site = assert(D.siteDemand('c:10', h, 10000, now))
        assert(site.site and site.pairs == 2 and math.abs(site.perDay - 24 * D.COMMUNITY_SHARE) < 1e-9)
        h.community.h = 4
        assert(D.siteDemand('c:10', h, 10000, now).pairs == 1, 'four hours of site data count as one pair')
        h.community = nil
        assert(D.siteDemand('c:10', h, 10000, now) == nil)''')


class BetweenHousesTests(unittest.TestCase):
    def test_est_day_and_sure_are_those_of_the_house_sold_in(self):
        run(SETUP + TWO_HOUSES + '''local D = F.Deals
        local there = F.Data.market(F.db, neutral)
        there.history['c:100'] = { days = { { d = math.floor(now / 86400), m = 260, min = 260, n = 50 } },
            community = { s = 40, h = 24 } }
        local here = F.Data.market(F.db, home)
        here.history['c:100'] = { days = { { d = math.floor(now / 86400), m = 100, min = 100, n = 50 } } }
        local perDay, sure, site = D.houseSales(neutral, 'c:100', 260, now)
        assert(perDay and perDay > 0 and site, 'the selling house has a site rate')
        assert(D.houseSales(home, 'c:100', 100, now) == nil, 'the buying house has no sales figure')
        UI.show('transfer'); UI.refresh()
        local r = UI.transferState.table.rows[1]
        assert(r.cols[5]:GetText():find(string.format('%.1f', perDay), 1, true), r.cols[5]:GetText())
        assert(sure == nil or r.cols[6]:GetText() ~= '-', 'Sure is shown when the selling house has one')''')


class CraftingPageTests(unittest.TestCase):
    def test_shop_materials_buys_on_the_crafting_page(self):
        run(CRAFT + '''local UI, T, Sh = F.UI, F.Trade, F.Shopping
        fire('TRADE_SKILL_SHOW')
        UI.show('crafting'); UI.craftTable.rows[1]:Click(); UI.refresh()
        UI.craftCount:SetText('1'); UI.refreshCrafting()
        UI.craftShop:Click()
        assert(UI.materialRun, 'a run starts')
        assert(UI.section == 'crafting' and Sh.saved('c:10'), 'the material is on the list, the page stays')
        -- The product's own check (the row click) goes first, then the material's.
        while F.Deals.search do answer(); run(1) end
        UI.refresh()
        UI.craftShop:Click()
        assert(T.op and T.op.key == 'c:10' and T.op.route == 'shop', 'the second click asks the price')
        fire('COMMODITY_PRICE_UPDATED', 2, T.op.cost); UI.refresh()
        assert(UI.craftShop:GetText() == F.Locale.text('Confirm purchase'), UI.craftShop:GetText())
        now = now + 1; UI.craftShop:Click()
        assert(lastCall('ConfirmCommoditiesPurchase'), 'the third click confirms')''')

    def test_a_material_made_of_a_made_material_is_costed_three_steps_down(self):
        run(SETUP + '''local F, C = ForeverFlip, ForeverFlip.Crafting
        -- Ore (61) makes a bar (62), the bar a part (63), the part a frame (64), the frame goes into a
        -- product: only the ore is cheap to buy.
        for id, p in pairs({ [61] = 10, [62] = 100000, [63] = 100000, [64] = 100000 }) do
            addItem(id, 'Item ' .. id, 1, 'commodity')
            for _ = 1, 4 do addAuction(id, p, 5) end
        end
        fullScan()
        local history = F.Data.market(F.db, F.Engine.scope()).history
        F.Engine.char().recipes = {
            [100] = { name = 'Bar', out = 62, n = 1, r = { { 61, 2 } }, learned = true },
            [101] = { name = 'Part', out = 63, n = 1, r = { { 62, 2 } }, learned = true },
            [102] = { name = 'Frame', out = 64, n = 1, r = { { 63, 2 } }, learned = true },
        }
        local ctx = C.context()
        local unit, source = C.materialCost(history, 64, ctx, 99)
        assert(source == 'craft' and unit == 2 * 2 * 2 * 10, 'frame from parts from bars from ore: ' .. tostring(unit))
        local out = C.expand({ [64] = 1 }, history, ctx)
        assert(out[61] == 8 and not out[62] and not out[63], 'one frame takes eight ore and nothing dear')''')

class LevellingPageTests(unittest.TestCase):
    PLAN = SETUP + '''local F, UI = ForeverFlip, ForeverFlip.UI
    local P, state = F.Levelling, UI.levelling
    addItem(2589, 'Linen Cloth', 10, 'commodity')
    for _ = 1, 4 do addAuction(2589, 120, 50) end
    fullScan()
    P.have = function() return 0 end
    UI.show('levelling')
    state.line = 129
    UI.levelFrom:SetText('1'); UI.levelTo:SetText('30')
    UI.levelPlan:Click()
    '''

    def test_shop_materials_buys_on_the_levelling_page(self):
        run(self.PLAN + '''assert(UI.levelShop:IsEnabled())
        UI.levelShop:Click()
        assert(UI.section == 'levelling' and UI.materialRun and UI.materialRun.owner == 'level', 'it stays on Levelling')
        assert(F.Shopping.saved('c:2589'), 'Linen Cloth is on the list at its usual cost')
        UI.refresh()
        assert(UI.levelShop:GetText():find('Linen Cloth', 1, true) and UI.levelStop:IsShown() and not UI.levelPlan:IsShown())
        UI.levelStop:Click(); UI.refresh()
        assert(not UI.materialRun and UI.levelPlan:IsShown())''')

    def test_the_route_shows_where_a_product_sells(self):
        run(self.PLAN + '''local t = UI.levelTable
        assert(#t.headers >= 7 or t.headers[7], 'Sells at, Est./day and Sure columns')
        local r = t.rows[1]
        assert(r.cols[5]:GetText() and r.cols[6]:GetText() and r.cols[7]:GetText())''')

    def test_the_materials_hover_is_one_row_each_dearest_first_and_capped(self):
        run(self.PLAN + '''local lines = { 'Training 1g' }
        for i = 1, 30 do
            UI.materialLine(lines, 'Buy ' .. i .. ' x Cloth Have 0 Need ' .. i .. ' Each 1s Cost ' .. i .. 's',
                2589, i .. ' x Cloth', 'Have 0', 'Each 1s', 'Cost ' .. i .. 's', i, i * 100, i .. 's')
        end
        state.detail.lines.set(lines, 'hover')
        tooltipLines = {}
        state.detail.scripts.OnEnter(state.detail)
        local all = table.concat(tooltipLines, '|')
        assert(not all:find('Have 0', 1, true), 'no Have/Need/Each per line: ' .. all)
        assert(#tooltipLines <= UI.MATERIAL_TIP_ROWS + 2, #tooltipLines)
        assert(all:find('30 x Cloth', 1, true) and all:find('and 18 more', 1, true), all)''')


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
        assert(bought and bought[1] == 1 and bought[2] == 5, 'five bought with one click')''')


class PurchasePlannerTests(unittest.TestCase):
    def test_an_entry_outside_its_hours_or_budget_is_no_deal(self):
        run(SETUP + '''local F = ForeverFlip
        local Sh = F.Shopping
        assert(Sh.add('c:10', 500, 20, 'Linen Cloth'))
        local hour = date('*t', now).hour
        Sh.setPlan('c:10', { from = (hour + 2) % 24, to = (hour + 4) % 24 })
        local why, opens = Sh.waiting('c:10')
        assert(why == 'hours' and opens == (hour + 2) % 24 and Sh.entry('c:10') == nil, 'outside its hours')
        Sh.setPlan('c:10', { from = hour, to = (hour + 1) % 24 })
        assert(Sh.waiting('c:10') == nil and Sh.entry('c:10').qty == 20, 'inside its hours')
        Sh.setPlan('c:10', { budget = 2000 })
        assert(Sh.entry('c:10').qty == 4, 'the budget buys four at 500')
        local rule = Sh.saved('c:10')
        Sh.bought('c:10', 4, 'shop', { shoppingRule = rule, cost = 2000 })
        assert(Sh.waiting('c:10') == 'budget' and Sh.entry('c:10') == nil, 'the budget is spent')
        Sh.add('c:10', 600, 10, 'Linen Cloth')
        assert(Sh.saved('c:10').plan and Sh.saved('c:10').plan.spent == 2000, 'an edit keeps the plan')
        -- The budget's buy of today counts: two buys a day leave one.
        Sh.setPlan('c:10', { perDay = 2 })
        assert(Sh.waiting('c:10') == nil, tostring(Sh.waiting('c:10')))
        Sh.bought('c:10', 1, 'shop', { shoppingRule = Sh.saved('c:10'), cost = 600 })
        assert(Sh.waiting('c:10') == 'today', 'two buys a day')
        now = now + 86400
        assert(Sh.waiting('c:10') == nil, 'a new day')
        Sh.setPlan('c:10', nil)
        assert(Sh.saved('c:10').plan == nil)''')

    def test_the_planner_panel_saves_and_the_row_says_what_it_waits_for(self):
        run(SETUP + '''local F, UI = ForeverFlip, ForeverFlip.UI
        local Sh = F.Shopping
        assert(Sh.add('c:10', 500, 20, 'Linen Cloth'))
        UI.show('shop'); UI.refresh()
        UI.selectShopping('c:10'); UI.refresh()
        assert(UI.shopPlanButton:IsShown() and UI.shopPlanButton:IsEnabled())
        UI.shopPlanButton:Click()
        local f = UI.shopPlanner
        assert(f:IsShown(), 'the planner opens over the chart')
        local hour = date('*t', now).hour
        f.from:SetText(tostring((hour + 3) % 24)); f.to:SetText(tostring((hour + 5) % 24))
        f.budget:SetText('1g')
        f.save:Click(); UI.refresh()
        local p = Sh.saved('c:10').plan
        assert(p.from == (hour + 3) % 24 and p.budget == 10000 and not f:IsShown())
        local row
        for _, r in ipairs(UI.shopTable.rows) do if r:IsShown() and r.key == 'c:10' then row = r end end
        row = row or UI.shopTable.rows[1]
        assert(row.cols[4]:GetText():find('waits until', 1, true), row.cols[4]:GetText())''')


if __name__ == '__main__':
    unittest.main()
