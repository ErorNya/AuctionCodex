"""The Advisor and the changes that came with it: the whole-deal vendor minimum, the gap rule of a
market reset, the long price, turnover, the stock review, prices that learn from sell-through,
posting groups, rivals named by price checks, the sniper's catch, the community's sales, the
bids' chance to hold, the warehouse, limited merchants, the craft queue, the houses, the login
report, the holidays and the pages that show all of it."""

import unittest

import lupa.lua51 as lupa

from test_addon import HERE, SETUP, load_lua, run, toc_files
from test_median_resale import BASE

ADVISOR = SETUP + '''local F, A, M, D, T = ForeverFlip, ForeverFlip.Advisor, ForeverFlip.Market, ForeverFlip.Deals, ForeverFlip.Trade
local market = F.Data.market(F.db, F.Engine.scope())
local c = F.Data.char(F.db, F.Engine.owner())
-- An item that sells about 24 a day at 1g: sales seen at 1g over many scan pairs.
local function selling(key, price, perScan)
    local h = market.history[key] or { days = { { d = math.floor(now / 86400), m = price, min = price, n = 50 } } }
    for _ = 1, 40 do M.recordSales(h, { [price] = perScan or 1 }, 3600, now) end
    h.scan = { at = now, market = price, above = { 0, 0, 0, 0 } }
    market.history[key] = h
    D.sureCache = {}
    return h
end
'''


class VendorDealMinimumTests(unittest.TestCase):
    def test_a_vendor_offer_below_the_whole_deal_minimum_is_left_out(self):
        run(SETUP + '''local M = ForeverFlip.Market
        local rows = { { unit = 1000, qty = 64 } }
        local s = { vendorMinProfit = 1, vendorMinDeal = 1000, vendorMinROI = 0.05 }
        local d, why = M.evaluate(rows, { kind = 'gear', vendor = 1006, budget = 10^9, now = now, settings = s })
        assert(not d and why == 'small', '64 lots for 3.84 silver: ' .. tostring(why))
        d = M.evaluate({ { unit = 800, qty = 64 } }, { kind = 'gear', vendor = 1006, budget = 10^9, now = now, settings = s })
        assert(d and d.mode == 'vendor' and d.profit == 64 * 206, 'a real deal stays')
        assert(ForeverFlip.Data.DEFAULTS.vendorMinDeal == 1000 and ForeverFlip.Data.DEFAULTS.vendorMinROI == 0.05)''')


class GapRuleTests(unittest.TestCase):
    def test_the_gap_is_where_cheap_lots_end_and_asking_prices_begin(self):
        run(SETUP + '''local M = ForeverFlip.Market
        assert(M.gapPrice({ { unit = 100, qty = 5 }, { unit = 110, qty = 5 }, { unit = 400, qty = 5 } }) == 110)
        assert(M.gapPrice({ { unit = 100, qty = 1 }, { unit = 400, qty = 20 } }) == nil, 'under 15% of the units: not yet')
        assert(M.gapPrice({ { unit = 100, qty = 5 }, { unit = 120, qty = 5 } }) == nil, 'no jump')''')

    def test_a_reset_relists_under_the_gap_unless_sales_were_seen_above_it(self):
        run(BASE + '''local h = history(8)
        rows = { { unit = 2000, qty = 5 }, { unit = 3000, qty = 5 }, { unit = 9000, qty = 20 } }
        local paid = M.paidTop
        M.paidTop = function() return nil end
        local d = assert(judge(h))
        assert(d.exit <= 3000, 'relisted at the jump, not at 1g: ' .. d.exit)
        M.paidTop = paid
        d = assert(judge(h))
        assert(d.exit > 3000, 'buyers paid 1g: the dearer lots are a market: ' .. d.exit)''')


class LongPriceTests(unittest.TestCase):
    def test_the_long_price_moves_slowly_towards_the_usual_price(self):
        run(SETUP + '''local M = ForeverFlip.Market
        local h = { days = {} }
        M.recordLong(h, 1000, now, nil)
        assert(h.lp == 1000, 'the first price')
        M.recordLong(h, 2000, now + 30 * 86400, now)
        assert(math.abs(h.lp - 1500) < 1e-6, 'half way after a half-life: ' .. h.lp)
        local bare = {}
        M.recordLong(bare, 1000, now, nil)
        assert(bare.lp == nil, 'items without daily records keep no long price')''')

    def test_a_peak_or_dip_is_told_once_the_long_price_is_a_week_old(self):
        run(SETUP + '''local M = ForeverFlip.Market
        local h = { days = {}, scan = { at = now, market = 2600 } }
        M.recordLong(h, 2000, now - 86400, nil)
        assert(h.lpAt == now - 86400 and M.longTrend(h, now) == nil, 'a day-old long price says nothing')
        h.lp, h.lpAt = 2000, now - 8 * 86400
        local state, ratio, long = M.longTrend(h, now)
        assert(state == 'peak' and math.abs(ratio - 1.3) < 1e-9 and long == 2000, tostring(state))
        h.scan.market = 1400
        assert(M.longTrend(h, now) == 'dip')
        h.scan.market = 2100
        assert(M.longTrend(h, now) == 'normal')
        local old = { days = {}, lp = 2000 }
        M.recordLong(old, 2100, now, now - 3600)
        assert(old.lpAt == now, 'a long price kept before lpAt counts from now')''')

    def test_a_resale_on_a_peak_is_less_sure_above_the_long_price(self):
        run(SETUP + '''local M = ForeverFlip.Market
        local rows = { { unit = 900, qty = 2 }, { unit = 999, qty = 1 }, { unit = 7800, qty = 16 } }
        local h = { days = {}, scan = { at = now, market = 7800 },
            flow = { hours = 24, sold = { 30, 30, 30, 30 }, pairs = 4, at = now, market = 7800 } }
        local ctx = { kind = 'gear', vendor = 800, budget = 1000000, history = h, market = 7800, now = now,
            settings = { minProfit = 100, minROI = 0.2 } }
        local plain = assert(M.evaluate(rows, ctx))
        assert(plain.peak == nil)
        h.lp, h.lpAt = 3000, now - 8 * 86400
        local d = assert(M.evaluate(rows, ctx))
        assert(d.peak == 7800 / 3000 and d.long == 3000, 'marked as a peak')
        assert(d.exit == plain.exit and d.expected < plain.expected, 'the same exit, less money expected')
        local sure = M.PEAK_SURE
        M.PEAK_SURE = 0.1
        d = assert(M.evaluate(rows, ctx))
        M.PEAK_SURE = sure
        assert(d.exitWhy == 'long' and d.exit == 3900, 'the top of the long band wins: ' .. d.exit)''')


class TurnoverTests(unittest.TestCase):
    def test_fast_money_ranks_by_return_a_day(self):
        run(ADVISOR + '''
        local slow = { key = 'c:1', mode = 'flip', profit = 1000, cost = 1000, qty = 10, perDay = 1 }
        local fast = { key = 'c:2', mode = 'flip', profit = 200, cost = 1000, qty = 2, perDay = 24 }
        local t1, d1 = A.turnover(slow)
        local t2 = A.turnover(fast)
        assert(d1 == 10 and math.abs(t1 - 0.1) < 1e-9, 'all of it back in ten days: 10% a day')
        assert(t2 > t1, 'a fifth back in two hours beats double in ten days')
        assert(A.turnover({ mode = 'vendor', profit = 10, cost = 100 }) > 1, 'a merchant pays at once')
        D.list = { slow, fast }
        local list = A.fastDeals(5)
        assert(#list == 2 and list[1].deal == fast)''')


class StockReviewTests(unittest.TestCase):
    def test_stock_below_its_cost_that_sells_slowly_is_sold_now(self):
        run(ADVISOR + '''
        selling('c:10', 5000, 0.05)
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 20, 20 * 8000, 'flip', 9000, now - 86400)
        local r = A.positions()[1]
        assert(r.key == 'c:10' and r.unit == 8000 and r.exit <= 5000 and r.days > 2, tostring(r.exit))
        assert(r.verdict == 'sell_now' and r.result < 0, r.verdict)
        selling('c:30', 50000, 2)
        F.Data.addPosition(c, 'c:30', 'Linen Bag', 1, 10000, 'flip', 40000, now)
        for _, p in ipairs(A.positions()) do
            if p.key == 'c:30' then assert(p.verdict == 'hold', p.verdict) end
        end''')

    def test_a_merchant_paying_more_wins(self):
        run(ADVISOR + '''
        selling('c:10', 90, 2)
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 5, 300, 'flip', 95, now)
        assert(A.positions()[1].verdict == 'vendor', 'the vendor pays 1s, the market 90c')''')


class AdaptivePriceTests(unittest.TestCase):
    def test_an_item_whose_posts_nearly_always_sold_goes_above_the_cheapest(self):
        run(ADVISOR + '''
        c.rates = { ['linen cloth'] = { sold = 19, failed = 1 } }
        local item = { key = 'c:10', id = 10, kind = 'commodity', name = 'Linen Cloth' }
        local up = A.adaptivePrice(item, 99, 100, 200)
        assert(up and up > 100 and up <= 110, tostring(up))
        assert(A.adaptivePrice(item, 99, 100, 105) == 105, 'never above the usual price')
        c.rates['linen cloth'] = { sold = 6, failed = 4 }
        assert(A.adaptivePrice(item, 99, 100, 200) == nil, 'often unsold: no')
        c.rates['linen cloth'] = { sold = 3, failed = 0 }
        assert(A.adaptivePrice(item, 99, 100, 200) == nil, 'too few posts to tell')''')

    def test_the_post_price_learns_only_when_switched_on(self):
        run(ADVISOR + '''fullScan()
        c.rates = { ['linen cloth'] = { sold = 20, failed = 0 } }
        local item = { key = 'c:10', id = 10, kind = 'commodity', name = 'Linen Cloth' }
        T.prices['c:10'] = { rows = { { unit = 100, qty = 5 } }, at = now }
        local p1, _, _, why1 = T.suggest(item)
        F.db.settings.adaptivePrice = true
        local p2, _, _, why2 = T.suggest(item)
        assert(why1 == 'undercut' and p1 == 99, why1 .. ' ' .. p1)
        if why2 == 'adaptive' then assert(p2 > 100, p2) end
        assert(ForeverFlip.UI.priceWhy(110, 'adaptive', 100, nil):find('nearly always'))''')


class RivalTests(unittest.TestCase):
    def test_a_price_check_names_who_undercuts_the_player(self):
        run(ADVISOR + '''
        addAuction(10, 50, 5, 'Bob')
        F.db.lastPosted = { ['c:10'] = 90 }
        T.checkPrice('c:10'); run(1.1); answer()
        local r = A.rivals()[1]
        assert(r and r.name == 'Bob' and r.under == 1 and r.cheapest == 1 and r.items == 1, r and r.name)
        for _ = 1, 5 do A.noteRival('c:10', { { unit = 80, owner = 'Bob', auctionID = 7000 } }) end
        assert(A.rivals()[1].under == 2, 'one lot checked five times counts once')
        for i = 1, 4 do A.noteRival('c:10', { { unit = 80, owner = 'Bob', auctionID = 7000 + i } }) end
        assert(A.rivals()[1].avoid, 'six undercuts: not worth fighting')
        A.noteRival('c:10', { { unit = 1, owner = 'Me' } })
        for _, x in ipairs(A.rivals()) do assert(x.name ~= 'Me', 'the player is no rival') end''')


class SniperCatchTests(unittest.TestCase):
    def test_found_and_bought_give_the_gold_an_hour(self):
        run(ADVISOR + '''
        assert(A.sniperRate() == nil, 'nothing measured')
        local running = false
        F.Sniper.active = function() return running end
        A.onFound({ key = 'c:30', profit = 5000 })
        assert(A.stats().found == 0, 'the sniper is off: not its catch')
        running = true
        A.onFound({ key = 'c:10', profit = 5000 })
        A.onFound({ key = 'c:10', profit = 5000 })
        A.onBought({ key = 'c:40', mode = 'vendor', exit = 100, qty = 30, cost = 1000 })
        assert(A.stats().bought == 0, 'never found: not counted')
        A.onBought({ key = 'c:10', mode = 'vendor', exit = 100, qty = 30, cost = 1000 })
        local s = A.stats()
        assert(s.found == 1 and s.foundProfit == 5000, 'the same lot counts once')
        assert(s.bought == 1 and s.boughtProfit == 2000)
        s.seconds = 1800
        local found, _, bought, share = A.sniperRate()
        assert(found == 10000 and bought == 4000 and share == 1)''')


class CommunitySalesTests(unittest.TestCase):
    def test_units_gone_between_community_scans_feed_a_thin_estimate(self):
        run(ADVISOR + '''
        local h = { days = {} }
        market.history['c:10'] = h
        F.Raw.communitySales(market.history, {
            { at = now - 7200, units = { ['c:10'] = 100 } },
            { at = now - 3600, units = { ['c:10'] = 90 } },
            { at = now, units = { ['c:10'] = 80 } },
            { at = now + 86400, units = { ['c:10'] = 0 } },
        })
        assert(h.community and h.community.s == 20 and h.community.h == 2, 'the day-long gap is no pair')
        assert(D.communityRate(h, 100) == 20 / 2 * 24 * 0.5)
        h.community.h = 1
        assert(D.communityRate(h, 100) == nil, 'under two hours watched')''')


class BidChanceTests(unittest.TestCase):
    def test_a_bid_ending_soon_goes_first_at_the_same_profit(self):
        run(SETUP + '''local B = ForeverFlip.Bids
        assert(B.WIN[0] > B.WIN[1])''')


class WarehouseTests(unittest.TestCase):
    def test_the_stock_of_every_character_of_the_realm_adds_up(self):
        run(ADVISOR + '''
        putBag(0, 1, 10, 20)
        A.snapshot(false)
        local alt = F.Data.char(F.db, F.Engine.realm() .. '-Alt')
        alt.stock = { bags = { [10] = 5 }, bank = { [10] = 3 } }
        local other = F.Data.char(F.db, 'Elsewhere-Far')
        other.stock = { bags = { [10] = 100 } }
        local w = A.warehouse()
        assert(#w == 1 and w[1].total == 28 and w[1].owners.Alt == 8 and w[1].owners.Me == 20, tostring(w[1].total))
        F.Engine.hardcore = function() return true end
        A.cache.warehouse = nil
        assert(A.warehouse()[1].total == 28, 'a hardcore realm: owners carry no (HC)')''')


class LimitedMerchantTests(unittest.TestCase):
    def test_a_merchant_selling_a_few_at_a_time_is_remembered(self):
        run(ADVISOR + '''
        selling(F.AH.keyFor(30) or 'i:30', 50000, 1)
        merchantItems = { { id = 30, price = 10000, available = 2 }, { id = 10, price = 10 } }
        F.Merchant.learnLimited(now)
        assert(F.db.limited[30] and F.db.limited[30].full == 2 and not F.db.limited[10], 'only limited items')
        local l = A.limited()[1]
        assert(l.id == 30 and l.each > 0 and l.visit == l.each * 2)''')


class CraftQueueTests(unittest.TestCase):
    def test_the_removed_craft_queue_leaves_no_saved_queue_and_no_plan_row(self):
        run(ADVISOR + '''
        c.recipes = { [500] = { name = 'Bolt of Linen', out = 30, n = 1, r = { { 10, 2 } } } }
        c.craftQueue = { [500] = 3 }
        F.db.schemaVersion = #F.Data.MIGRATIONS - 1
        F.Data.migrate(F.db)
        assert(c.craftQueue == nil and F.db.schemaVersion == #F.Data.MIGRATIONS)
        assert(A.queueCraft == nil and A.queue == nil and A.shopQueue == nil)
        for _, a in ipairs(A.plan()) do assert(a.id ~= 'craft', 'no queue row') end''')


class HouseTests(unittest.TestCase):
    def test_an_item_cheap_here_and_selling_in_the_neutral_house(self):
        run(ADVISOR + '''
        local here = F.Engine.scope()
        local h = market.history['c:10'] or { days = {} }
        h.scan = { at = now, market = 100, above = { 0, 0, 0, 0 }, low = 100 }
        market.history['c:10'] = h
        local neutral = F.Data.market(F.db, F.Engine.realm() .. '-Neutral')
        local nh = { days = { { d = math.floor(now / 86400), m = 300, min = 300, n = 50 } } }
        for _ = 1, 40 do M.recordSales(nh, { [300] = 1 }, 3600, now) end
        nh.scan = { at = now, market = 300, above = { 0, 0, 0, 0 } }
        neutral.history['c:10'] = nh
        local list, scopes = A.houses()
        assert(scopes == 2, scopes)
        local row = list[1]
        local deposit = M.unitDeposit(10, 'commodity', nil, 'c:10', 300)
        assert(row and row.from == here and row.to:find('Neutral') and math.abs(row.gain - (300 * 0.85 - deposit * 5 - 100) / 100) < 1e-9)''')


class LoginReportTests(unittest.TestCase):
    def test_what_happened_while_away(self):
        run(ADVISOR + '''
        A.reported = nil
        c.lastSeen = now - 3600
        c.journal = { { at = now - 60, kind = 'sell', qty = 3, amount = 3000 }, { at = now - 30, kind = 'expired' },
            { at = now - 7200, kind = 'sell', qty = 9, amount = 1 } }
        A.login()
        local text = A.report()
        assert(text and text:find('3 sold') and text:find('1 auctions'), tostring(text))
        assert(A.report() == nil, 'once a session')
        A.logout()
        assert(c.lastSeen == now)''')


class HolidayTests(unittest.TestCase):
    def test_holidays_come_from_the_calendar_when_the_client_has_one(self):
        run(SETUP + '''local C = ForeverFlip.Compat
        assert(#C.holidays(14) == 0, 'no calendar: none')
        local t = os.date('*t', now)
        C_Calendar = {
            OpenCalendar = function() end,
            GetMonthInfo = function() return { month = t.month, year = t.year } end,
            GetNumDayEvents = function(offset, day) return (offset == 0 and day == t.day) and 2 or 0 end,
            GetDayEvent = function(_, _, i)
                return i == 1 and { title = 'Hallow\\'s End', calendarType = 'HOLIDAY' } or { title = 'Raid', calendarType = 'GUILD_EVENT' }
            end,
        }
        local list = C.holidays(14)
        assert(#list == 1 and list[1].title == "Hallow's End" and list[1].day == 0)
        C_Calendar = nil''')


class PresetTests(unittest.TestCase):
    def test_a_hardcore_preset_and_a_new_profile_with_the_sniper(self):
        run(SETUP + '''local D, A = ForeverFlip.Data, ForeverFlip.Advisor
        assert(D.PRESETS.hardcore.spendShare < D.PRESETS.careful.spendShare)
        assert(A.hardcore() == false)''')
        lua = lupa.LuaRuntime(unpack_returned_tuples=True)
        load_lua(lua, HERE / 'mock.lua')
        for path in toc_files():
            load_lua(lua, path)
        lua.execute("ForeverFlipData=nil;fire('ADDON_LOADED','ForeverFlip')")
        self.assertTrue(lua.eval('ForeverFlip.db.settings.sniper'))
        lua.execute("ForeverFlipData={settings={sniper=false}};fire('ADDON_LOADED','ForeverFlip')")


class PageTests(unittest.TestCase):
    def test_a_quick_turnover_row_opens_its_deal(self):
        run(ADVISOR + '''fullScan()
        local UI, D = F.UI, F.Deals
        UI.show('advisor:plan'); UI.refresh()
        local t=UI.advisorTables.plan
        if UI.advisorButtons.details:IsShown() then
            assert(t.brief and not UI.advisorNote:IsShown() and not t.headers[2]:IsShown())
            UI.advisorButtons.details:Click()
            assert(not t.brief and not UI.advisorNote:IsShown() and t.headers[2]:IsShown(), 'the Plan has no note')
        end
        local row
        for _, r in ipairs(UI.advisorTables.plan.rows) do
            if r:IsShown() and r.action == 'fast' then row = r; break end
        end
        assert(row, 'a quick turnover is listed')
        local key = row.fastKey
        row:Click()
        assert(UI.section == 'deals' and UI.selected == key, tostring(UI.selected))
        local seen
        for _, r in ipairs(UI.dealView().rows) do
            if r:IsShown() and r.key == key then seen = true end
        end
        assert(seen, 'its row is in view')''')

    def test_gathering_and_warehouse_filters_keep_the_active_choice_visible(self):
        run(ADVISOR + """
        local UI = F.UI
        local function check(active, inactive)
            local a, b = UI.advisorButtons[active], UI.advisorButtons[inactive]
            assert(a:IsVisible() and not a:IsEnabled() and a.ffSlice.name == 'tab-active', active)
            assert(b:IsVisible() and b:IsEnabled() and b.ffSlice.name == 'chip', inactive)
            b:Click()
            assert(b:IsVisible() and not b:IsEnabled() and b.ffSlice.name == 'tab-active')
            assert(a:IsEnabled() and a.ffSlice.name == 'chip')
        end
        UI.show('advisor:gather')
        check('gather_mining', 'gather_skinning')
        assert(UI.advisorGather == 'skinning')
        UI.show('advisor:stock')
        check('stock_chars', 'stock_merchants')
        assert(UI.advisorStock == 'merchants')
        UI.show('advisor:gather')
        check('gather_skinning', 'gather_cloth')
        assert(UI.advisorGather == 'cloth')
        """)

    def test_every_advisor_view_draws(self):
        run(ADVISOR + '''fullScan()
        local UI = F.UI
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 5, 300, 'flip', 95, now)
        F.db.rivals = { [F.Engine.scope()] = { Bob = { under = 6, cheapest = 6, items = { ['c:10'] = true }, at = now } } }
        for _, view in ipairs({ 'plan', 'positions', 'gather', 'houses', 'rivals', 'stock' }) do
            UI.show('advisor:' .. view)
            assert(UI.section == 'advisor' and UI.advisorView == view, view)
            UI.refresh()
            assert(UI.advisorText:GetText() ~= nil, view)
        end
        UI.show('advisor:positions'); UI.refresh()
        assert(UI.advisorTables.positions.rows[1]:IsShown(), 'the stock is listed')
        UI.show('advisor:rivals'); UI.refresh()
        assert(UI.advisorTables.rivals.rows[1].name:GetText() == 'Bob')
        UI.advisorStock = 'merchants'; UI.show('advisor:stock'); UI.refresh()
        UI.show('advisor:plan'); UI.refresh()
        assert(not UI.advisorButtons.adaptive and not UI.advisorButtons.sniper and not UI.advisorReset,
            'the Plan has no sniper, learning prices or reset buttons')
        assert(not UI.advisorNote:IsShown() and UI.advisorText:GetText() == '', 'no money and sniper block')
        local box
        UI.show('settings:safety')
        for _, w in ipairs(widgets) do if rawget(w, 'setting') == 'adaptivePrice' then box = w end end
        assert(box, 'Learning prices moved to Settings')
        box:SetChecked(true); box:Click()
        assert(F.db.settings.adaptivePrice == true)''')


class ImprovementTests(unittest.TestCase):
    def test_posting_gains_only_what_is_above_the_merchant(self):
        run(ADVISOR + '''
        putBag(0, 1, 10, 4)
        F.Trade.toPostAll = function() return { { key = 'c:10', id = 10 } } end
        F.Trade.quote = function() return { net = 500, vendor = 100 } end
        local post
        for _, a in ipairs(A.plan()) do if a.id == 'post' then post = a end end
        assert(post and post.gold == 4 * 400, tostring(post and post.gold))
        assert(post.items[1].gold == 1600, 'its items are named')''')

    def test_one_holder_is_named_without_the_number(self):
        run(ADVISOR + '''
        local UI = F.UI
        putBag(0, 1, 10, 5)
        A.snapshot(false)
        UI.advisorStock = 'chars'; UI.show('advisor:stock'); UI.refresh()
        local row = UI.advisorTables.chars.rows[1]
        assert(row.cols[1]:GetText() == 'Me', row.cols[1]:GetText())
        F.Data.char(F.db, F.Engine.realm() .. '-Alt').stock = { bags = { [10] = 3 } }
        A.cache.warehouse = nil
        UI.refresh()
        assert(row.cols[1]:GetText() == 'Alt 3, Me 5', row.cols[1]:GetText())''')

    def test_a_rival_row_names_the_item_and_opens_it(self):
        run(ADVISOR + """
        local UI = F.UI
        putBag(0, 1, 10, 5)
        local key = F.AH.bagItems()[1].key
        A.noteRival(key, { { unit = 80, owner = 'Bob', auctionID = 1 } })
        assert(A.rivals()[1].keys[1] == key)
        UI.show('advisor:rivals'); UI.refresh()
        local row = UI.advisorTables.rivals.rows[1]
        assert(row.cols[1]:GetText() ~= '-' and row.cols[5]:GetText():find('Fine'), row.cols[5]:GetText())
        assert(UI.advisorTables.rivals.rowTooltip(row))
        row:Click()
        assert(UI.section == 'sell' and UI.sellSelected.key == key)""")

    def test_old_undercuts_stop_counting_and_the_warning_follows_the_cheapest(self):
        run(ADVISOR + '''
        F.db.lastPosted = { ['c:10'] = 90 }
        for i = 1, 5 do A.noteRival('c:10', { { unit = 80, owner = 'Bob', auctionID = i } }) end
        local name, n = A.rivalOn('c:10')
        assert(name == 'Bob' and n == 5, tostring(name))
        assert(F.UI.rivalLine('c:10'):find('Bob'))
        A.noteRival('c:10', { { unit = 80, owner = 'Ann' } })
        assert(A.rivalOn('c:10') == nil, 'someone else is the cheapest now')
        now = now + A.RIVAL_WEEK + 1
        for _, r in ipairs(A.rivals()) do assert(r.under == 0 and not r.avoid, 'a week later') end''')

    def test_an_old_buy_price_of_another_house_is_marked_and_the_sniper_figures_reset(self):
        run(ADVISOR + '''
        local h = { days = {}, scan = { at = now - 2 * 86400, market = 100, low = 100 } }
        market.history['c:10'] = h
        local neutral = F.Data.market(F.db, F.Engine.realm() .. '-Neutral')
        local nh = { days = { { d = math.floor(now / 86400), m = 300, min = 300, n = 50 } } }
        for _ = 1, 40 do M.recordSales(nh, { [300] = 1 }, 3600, now) end
        nh.scan = { at = now, market = 300, above = { 0, 0, 0, 0 } }
        neutral.history['c:10'] = nh
        local row = A.compareHouses()[1]
        assert(row and row.fresh == false and row.at == now - 2 * 86400)
        A.stats().found = 9
        A.resetSniper()
        assert(A.stats().found == 0)''')

    def test_a_stock_row_opens_the_item_on_my_items(self):
        run(ADVISOR + '''
        local UI = F.UI
        putBag(0, 1, 10, 5)
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 5, 300, 'flip', 95, now)
        local key = F.AH.bagItems()[1].key
        UI.show('advisor:positions'); UI.refresh()
        UI.advisorTables.positions.rows[1]:Click()
        assert(UI.section == 'sell' and UI.sellSelected and UI.sellSelected.key == key, tostring(UI.section))
        assert(UI.sellStock('c:999') == false, 'not in the bags')''')


class UnifiedTests(unittest.TestCase):
    def test_stock_for_own_use_and_bound_things_stay_out(self):
        run(ADVISOR + '''
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 5, 300, 'shop', nil, now)
        assert(#A.positions() == 0 and A.capital().stock == 0)
        putBag(0, 1, 10, 5)
        bags[0][1].isBound = true
        A.snapshot(false)
        assert(c.stock.bags[10] == nil, 'bound: not in the warehouse')''')

    def test_the_stock_review_asks_the_price_my_items_would(self):
        run(ADVISOR + '''
        selling('c:30', 50000, 2)
        F.Data.addPosition(c, 'c:30', 'Linen Bag', 1, 10000, 'flip', 40000, now)
        local r, q = A.positions()[1], T.quote('c:30')
        assert(r.exit == q.post and r.net == q.net and not r.floored, tostring(r.exit) .. ' ' .. tostring(q.post))''')

    def test_the_basket_fits_the_gold_and_skips_past_losers(self):
        run(ADVISOR + '''
        F.Engine.wallet = function() return 1000 end
        local function deal(key, cost, expected)
            return { key = key, mode = 'flip', profit = expected * 2, expected = expected, cost = cost, qty = 1, perDay = 24 }
        end
        D.list = { deal('c:1', 600, 300), deal('c:2', 600, 200), deal('c:3', 400, 100), deal('c:4', 100, 900) }
        c.stats['c:4'] = { profit = -500, sold = 1, bought = 3 }
        local b = A.basket()
        assert(#b.deals == 2 and b.deals[1].deal.key == 'c:1' and b.deals[2].deal.key == 'c:3', #b.deals)
        assert(b.cost == 1000 and b.gain == 400, b.gain)
        local lost, sold, got = A.record('c:4')
        assert(lost == 500 and sold == 1 and got == 3)''')

    def test_a_good_day_to_sell_is_named_without_counting_gold_twice(self):
        run(ADVISOR + '''
        putBag(0, 1, 10, 4)
        local key = F.AH.bagItems()[1].key
        T.toPostAll = function() return { { key = key, id = 10 } } end
        market.history[key] = market.history[key] or { days = {} }
        M.timing = function() return { ready = true, now = 1.1, spread = 0.2 } end
        local day
        for _, a in ipairs(A.plan()) do if a.id == 'goodday' then day = a end end
        assert(day and day.gold == nil and day.items[1].note == '+10%')''')


class DevTraceTests(unittest.TestCase):
    def test_item_data_is_one_line_and_click_errors_are_written_down(self):
        run(ADVISOR + '''
        F.db.settings.dev = true
        F.Log.clearTrace()
        for i = 1, 50 do fire('ITEM_DATA_LOAD_RESULT', 100000 + i, i > 2) end
        fire('PLAYER_MONEY')
        local text = table.concat(F.db.trace, ' ')
        assert(text:find('50 items, 2 failed'), text)
        assert(#F.db.trace < 10, #F.db.trace)
        local ok, err = pcall(F.Log.action, 'click Broken', function() error('boom') end)
        assert(not ok and tostring(err):find('boom'), 'the game still gets the error')
        assert(table.concat(F.db.trace, ' '):find('error click Broken'))
        assert(F.Log.action('fine', function(a) return a, 2 end, 1) == 1)
        F.AH.cancel(5)
        assert(table.concat(F.db.trace, ' '):find('ah.cancel auction 5'))
        SlashCmdList.FOREVERFLIP('log')
        assert(table.concat(F.db.trace, ' '):find('slash /ff log'), 'the slash command')''')

    def test_an_item_not_loaded_is_never_shown_as_its_key(self):
        run(ADVISOR + '''
        c.stock = { bags = { [987654] = 1 } }
        A.cache.warehouse = nil
        local e = A.warehouse()[1]
        assert(e.name == 'item:987654', e.name)''')


class AuditTests(unittest.TestCase):
    def test_the_bank_is_read_from_the_clients_bank_containers(self):
        run(ADVISOR + '''
        Enum.BagIndex = { Keyring = -1, Characterbanktab = -2, ReagentBag = 5, CharacterBankTab_1 = 6,
            CharacterBankTab_9 = 14 }
        local bags = F.Compat.bagIndexes()
        assert(#bags == 6 and bags[6] == 5, 'backpack, four bags and the reagent bag')
        local bank = F.Compat.bankIndexes()
        assert(bank[1] == -2 and bank[2] == 6 and bank[#bank] == 14 and #bank == 10, #bank)
        putBag(5, 1, 10, 4)   -- the reagent bag
        putBag(-1, 1, 10, 50) -- the keyring: not the bank
        putBag(-2, 1, 10, 7)
        putBag(14, 1, 10, 2)
        A.snapshot(true)
        assert(c.stock.bags[10] == 4, 'the reagent bag is carried: ' .. tostring(c.stock.bags[10]))
        assert(c.stock.bank[10] == 9, 'the bank and its last tab, no reagent bag or keyring: ' .. tostring(c.stock.bank[10]))
        Enum.BagIndex = nil
        bank = F.Compat.bankIndexes()
        assert(bank[1] == -1 and bank[2] == 5 and bank[#bank] == 11, 'the classic layout without the enum')''')

    def test_what_leaves_the_open_bank_is_not_counted_twice(self):
        run(ADVISOR + '''
        local bank = F.Compat.bankIndexes()[1]
        putBag(bank, 1, 10, 20)
        fire('BANKFRAME_OPENED')
        putBag(bank, 1, 10, 0)
        putBag(0, 1, 10, 20)
        fire('BAG_UPDATE_DELAYED')
        assert(c.stock.bags[10] == 20 and c.stock.bank[10] == 0, tostring(c.stock.bank[10]))
        fire('BANKFRAME_CLOSED')
        assert(not A.bankOpen)''')

    def test_houses_and_warehouse_are_kept_for_a_while(self):
        run(ADVISOR + '''
        local calls = 0
        local real = A.compareHouses
        A.compareHouses = function() calls = calls + 1 return real() end
        A.houses(); A.houses()
        assert(calls == 1, 'once within the cache time')
        now = now + A.CACHE_SECONDS + 1
        A.houses()
        assert(calls == 2, 'again once it is old')
        A.compareHouses = real
        putBag(0, 1, 10, 3)
        A.snapshot(false)
        assert(A.warehouse()[1].total == 3)
        putBag(0, 2, 10, 2)
        assert(A.warehouse()[1].total == 3, 'kept')
        A.snapshot(false)
        assert(A.warehouse()[1].total == 5, 'a new snapshot counts again')''')

    def test_rivals_and_activity_are_bounded(self):
        run(ADVISOR + '''
        A.noteRival('c:10', { { unit = 80, owner = 'Old' } })
        F.db.rivals[F.Engine.scope()].Old.at = now - 31 * 86400
        A.prunedAt = nil
        A.noteRival('c:10', { { unit = 80, owner = 'New' } })
        local names = {}
        for _, r in ipairs(A.rivals()) do names[r.name] = true end
        assert(names.New and not names.Old, 'a seller not seen for a month is forgotten')
        local today = math.floor(now / 86400)
        c.activity = { [today - 40] = 100 }
        F.AH.isOpen = function() return true end
        A.tick(1)
        assert(c.activity[today - 40] == nil and c.activity[today] == 1)''')

    def test_a_new_import_replaces_the_community_sales(self):
        run(ADVISOR + '''
        local h = { days = {}, community = { s = 50, h = 10 } }
        market.history['c:10'] = h
        F.Raw.communitySales(market.history, { { at = now, units = { ['c:20'] = 5 } } })
        assert(h.community == nil, 'no pair watched it this time')''')


class RealmNameTests(unittest.TestCase):
    def test_an_empty_realm_name_keeps_the_house_and_the_character(self):
        run(SETUP + '''local E = ForeverFlip.Engine
        local house, owner = E.scope(), E.owner()
        local real = GetRealmName
        GetRealmName = function() return '' end
        assert(E.scope() == house and E.owner() == owner, E.scope() .. ' ' .. E.owner())
        GetRealmName = real''')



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


if __name__ == '__main__':
    unittest.main()
