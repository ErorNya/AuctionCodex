"""T20: the Today analytics period (the local calendar day) and KPI text that fits its block."""

import unittest

from test_addon import SETUP, run

BASE = SETUP + '''local F = ForeverFlip
local A, UI = F.Analytics, F.UI
local c = F.Data.char(F.db, F.Engine.owner())
local function sell(at, profit, key)
    F.Data.log(c, { at = at, kind = 'sell', key = key or 'c:10', name = 'Linen Cloth', qty = 1,
        amount = profit + 100, profit = profit })
end
'''


class TodayTests(unittest.TestCase):
    def test_the_day_starts_at_local_midnight(self):
        run(BASE + '''local start, stop = A.dayStart(now)
        local t = date('*t', start)
        assert(t.hour == 0 and t.min == 0 and t.sec == 0, 'midnight on the local clock')
        assert(start <= now and now < stop and stop - start >= 23 * 3600 and stop - start <= 25 * 3600)
        assert(date('*t', stop).hour == 0 and date('*t', stop).day ~= t.day, 'the next local day')''')

    def test_today_counts_only_what_came_after_midnight(self):
        run(BASE + '''local start = A.dayStart(now)
        sell(start - 1, 500)           -- one second before midnight: yesterday
        sell(start + 1, 300, 'c:20')   -- one second after: today
        local r = A.results(1, now)
        assert(r.profit == 300 and r.sales == 1 and r.earned == 400, r.profit .. ' ' .. r.sales)
        assert(#r.days == 1 and r.days[1].profit == 300)
        assert(#r.best == 1 and r.best[1].key == 'c:20', 'yesterday is not among today\\'s best')
        -- Just after the next midnight the same sales are yesterday's.
        local _, stop = A.dayStart(now)
        local later = A.results(1, stop + 1)
        assert(later.profit == 0 and later.sales == 0, later.profit)''')

    def test_today_and_the_daily_record_book_a_lost_deposit_alike(self):
        # One rule books an entry into Today and into the daily records: a lost deposit counts in
        # both, and a profit that is not a number in neither.
        run(BASE + '''local start = A.dayStart(now)
        sell(start + 60, 300, 'c:20')
        F.Data.log(c, { at = start + 120, kind = 'expired', key = 'c:30', name = 'Wool Cloth', qty = 1,
            amount = 0, profit = -40 })
        F.Data.log(c, { at = start + 180, kind = 'cancel', key = 'c:40', name = 'Silk Cloth', qty = 1,
            amount = 0, profit = 0 / 0 })
        local r = A.results(1, now)
        assert(r.profit == 260, 'today: ' .. tostring(r.profit))
        local day = F.Data.daily(c)[math.floor((start + 60) / 86400)]
        local day2 = F.Data.daily(c)[math.floor((start + 180) / 86400)]
        local booked = day.profit + (day2 ~= day and day2.profit or 0)
        assert(booked == 260, 'daily record: ' .. tostring(booked))''')

    def test_today_is_split_by_the_hour_for_the_chart(self):
        run(BASE + '''local start = A.dayStart(now)
        sell(start + 60, 300, 'c:20')            -- 00:01
        sell(start + 3 * 3600 + 5, 200, 'c:30')  -- 03:00
        sell(start + 3 * 3600 + 900, 100, 'c:30')
        local r = A.results(1, now)
        assert(#r.hours == 24 and r.hours[1].hour == 0 and r.hours[24].hour == 23)
        assert(r.hours[1].profit == 300 and r.hours[4].profit == 300 and r.hours[2].profit == 0,
            r.hours[1].profit .. ' ' .. r.hours[4].profit)
        local sum = 0
        for _, h in ipairs(r.hours) do sum = sum + h.profit end
        assert(sum == r.profit, 'the hours add up to the day')
        UI = ForeverFlip.UI
        UI.show('analytics'); UI.analyticsDays = 1; UI.refreshAnalytics()
        local shown = 0
        for _, bar in ipairs(UI.bars) do if bar:IsShown() then shown = shown + 1 end end
        assert(shown == 24, 'a bar an hour, not one block: ' .. shown)
        assert(A.results(7, now).hours == nil, 'longer periods stay a bar a day')''')

    def test_the_local_day_is_not_the_utc_day(self):
        # A player three hours east of UTC: their midnight is 21:00 UTC of the day before.
        run(BASE + '''date = function(fmt, t)
            if fmt == '*t' then return os.date('!*t', (t or now) + 3 * 3600) end
            return os.date(fmt, t)
        end
        local start = A.dayStart(now)
        local shifted = now + 3 * 3600
        assert(start == shifted - shifted % 86400 - 3 * 3600, start)
        assert(start % 86400 == 86400 - 3 * 3600, 'not a UTC midnight')
        sell(start + 60, 700)          -- after the player's midnight, before the UTC one when now is late
        local r = A.results(1, now)
        assert(r.profit == 700, r.profit)''')

    def test_the_today_button_shows_the_period(self):
        run(BASE + '''fullScan(); sell(now - 10, 250)
        UI.show('analytics'); UI.periodButtons[1]:Click()
        assert(UI.analyticsDays == 1 and #UI.bars >= 1 and UI.bars[1]:IsShown())
        assert(UI.resultsHead:GetText():find('today', 1, true), UI.resultsHead:GetText())
        assert(UI.chartTitle:GetText() == 'Profit today, by hour', UI.chartTitle:GetText())
        assert(not UI.periodButtons[1]:IsEnabled() and UI.periodButtons[7]:IsEnabled())''')


class OverviewTests(unittest.TestCase):
    def test_bag_allocation_uses_sellable_counts_and_current_quotes(self):
        run(BASE + '''addItem(40, 'Wool', 17, 'commodity')
        putBag(0, 1, 10, 4)
        putBag(0, 2, 30, 1)
        putBag(0, 3, 40, 3)
        fullScan()
        c.positions['c:10'] = { qty = 15, cost = 900, exit = 140, since = now }
        F.db.toVendor = { ['c:40'] = now }
        UI.show('analytics')
        local function check(expected)
            UI.refreshAnalytics()
            local label = UI.overview.goldKeys[4].text:GetText()
            assert(label:find(F.Util.noteMoney(expected), 1, true), label)
        end
        check(4 * 140 + 30000 + 3 * 17)
        F.Trade.hide('c:10')
        check(30000 + 3 * 17)
        assert(c.positions['c:10'].cost == 900 and c.positions['c:10'].qty == 15)''')

    def test_current_projections_count_each_profitable_route_but_exclude_review_rows(self):
        run(BASE + '''sell(now - 60, 1700)
        UI.show('analytics')
        F.Deals.list = {
            {mode='flip', profit=220, alt={mode='vendor', profit=120},
                median={mode='flip', strategy='median',profit=410},
                others={{mode='disenchant',profit=320}}},
            {mode='vendor',profit=570,review=true},
            {mode='flip', profit=110}, {mode='flip', strategy='median', profit=190},
            {mode='vendor', profit=450}, {mode='vendor', profit=-50}
        }
        local function check(flip, median, vendor, disenchant)
            UI.refreshOverview(A.results(7), 7)
            local expected = {flip=flip, median=median, vendor=vendor, disenchant=disenchant}
            for _, col in ipairs(UI.overview.strategies) do
                local value = col.id == "level" and "—" or F.Util.noteMoney(expected[col.id] or 0)
                assert(col.value:GetText() == value, col.id)
                local count = expected[col.id] and expected[col.id] > 0 and (col.id == 'disenchant' and 1 or 2) or 0
                assert(col.count == count, col.id .. ' ' .. col.count)
            end
        end
        check(330, 600, 570, 320)
        F.Deals.list = {}
        check(0, 0, 0, 0)
        assert(A.results(7).profit == 1700)''')


    def test_hourly_drilldown_only_counts_auctions_and_keeps_period_totals(self):
        run(BASE + '''local start = A.dayStart(now)
        sell(start + 60, -35, 'c:10')
        sell(start + 62, 70, 'c:20')
        sell(start + 3600, 250, 'c:10')
        F.Data.log(c, {at=start+68,kind='vendor',key='c:30',name='Wool',qty=4,amount=600,profit=400})
        local r = A.results(1, now, nil, 0)
        assert(r.selectedHour == 0 and r.saleHours[0] == 2 and r.saleHours[1] == 1)
        assert(#r.selectedItems == 2 and r.selectedItems[1].profit == 70 and r.selectedItems[2].profit == -35)
        assert(r.profit == 685 and r.sales == 4 and #r.items == 3 and r.items[1].key == 'c:30')
        UI.show('analytics')
        UI.periodButtons[1]:Click()
        local o = UI.overview
        local earned = UI.analyticsKpis.tiles[1].value:GetText()
        assert(o.hoursCard:GetHeight() == o.earnedCard:GetHeight())
        assert(o.items[1].item.key == 'c:30' and not o.resetHour:IsShown())
        o.hours[0]:Click()
        assert(o.hour == 0 and o.hours[0].marker:IsShown() and o.resetHour:IsShown())
        assert(o.items[1].item.key == 'c:20' and o.items[2].item.profit == -35)
        assert(UI.analyticsKpis.tiles[1].value:GetText() == earned)
        local opened
        UI.showHistory = function(key) opened=key end
        o.items[1].target:Click()
        assert(opened == 'c:20')
        o.hours[7]:Click()
        assert(o.itemsEmpty:IsShown() and not o.items[1].item and not o.items[1].target:IsShown())
        assert(not o.hours[0].marker:IsShown() and o.hours[7].marker:IsShown())
        o.hours[7]:Click()
        assert(not o.hour and not o.itemsEmpty:IsShown())
        o.hours[1]:Click()
        o.resetHour:Click()
        assert(not o.hour and not o.resetHour:IsShown())
        o.hours[1]:Click()
        UI.periodButtons[7]:Click()
        assert(not o.hour and UI.analyticsDays == 7)
        o.hours[1]:Click()
        UI.analyticsScope:Click()
        assert(not o.hour and UI.characterScope)''')

    def test_overview_links_and_empty_state(self):
        run(BASE + '''UI.show('analytics')
        local o = UI.overview
        assert(o.hoursEmpty:IsShown() and o.itemsEmpty:IsShown())
        for h=0,23 do assert(not o.hours[h]:IsShown() and not o.hourBars[h]:IsShown()) end
        for _,tick in ipairs(o.hourTicks) do assert(not tick.text:IsShown()) end
        assert(o.goldKeys[1].segment:IsShown() and o.goldKeys[1].percent > 0)
        local function opens(target, section)
            if target.scripts.OnEnter then
                target.scripts.OnEnter(target)
                target.scripts.OnLeave(target)
            end
            target:Click()
            assert(UI.section==section, UI.section..' vs '..section)
            UI.show('analytics')
        end
        opens(o.allItems, 'stats')
        assert(UI.marketView == 'results' and UI.showTrades and UI.marketPanel:IsShown())
        for i, section in ipairs({'stats','auctions','undercuts','deals'}) do
            opens(UI.analyticsKpis.tiles[i].target, section)
        end
        for i, section in ipairs({'journal','auctions','undercuts','sell'}) do
            opens(o.goldKeys[i].target, section)
        end
        opens(o.goldKeys[1].segment,'journal')''')

    def test_purchased_lots_use_costs_and_losses_and_open_the_right_journal(self):
        run(BASE + '''c.lots = {
            {id=1,at=now-55,key='c:10',mode='flip',qty=3,sold=3,left=0,cost=500,received=400,lost=50},
            {id=2,at=now-65,key='c:20',mode='vendor',qty=2,sold=1,left=1,cost=100,received=110},
            {id=3,at=now-9*86400,key='c:20',mode='vendor',qty=1,sold=1,left=0,cost=100,received=500}
        }
        UI.show('analytics')
        local o, by = UI.overview, {}
        for _,col in ipairs(o.strategies) do by[col.id]=col end
        o.realized:Click()
        assert(o.purchased and o.zero:IsShown() and not o.realized:IsEnabled())
        assert(by.flip.profit == -150 and by.vendor.profit == 60 and by.vendor.sold == 1 and by.vendor.qty == 2)
        UI.periodButtons[30]:Click()
        assert(by.vendor.profit == 460)
        by.vendor.target.scripts.OnEnter(by.vendor.target)
        by.vendor.target:Click()
        assert(UI.section=='journal' and UI.journalFilter=='vendor')
        UI.show('analytics')
        o.projections:Click()
        assert(not o.purchased and not o.zero:IsShown() and not o.projections:IsEnabled())
        by.median.target:Click()
        assert(UI.section=='deals' and UI.filter=='median')''')


class FitTests(unittest.TestCase):
    def test_compact_money_keeps_the_coin(self):
        run(BASE + '''local function plain(x) return (x:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
        local money = UI.compactMoney
        UI.compactMoney = function(...) return plain(money(...)) end
        local big = 1234567 * 10000 + 4500
        assert(UI.compactMoney(big, 1) == plain(F.Util.money(big)))
        assert(UI.compactMoney(big, 2) == '1234567g', UI.compactMoney(big, 2))
        assert(UI.compactMoney(big, 3) == '1.2Mg', UI.compactMoney(big, 3))
        assert(UI.compactMoney(45678 * 10000, 3) == '45.6kg', UI.compactMoney(45678 * 10000, 3))
        assert(UI.compactMoney(-2000 * 10000, 3) == '-2kg', UI.compactMoney(-2000 * 10000, 3))
        assert(UI.compactMoney(5050, 3) == plain(F.Util.money(5050)), 'under a gold nothing is shortened')''')

    def test_every_kpi_line_fits_with_huge_numbers(self):
        run(BASE + '''fullScan()
        for i = 1, 3 do sell(now - i, 987654321098 + i, 'c:' .. (100 + i)) end
        F.Data.log(c, { at = now - 5, kind = 'buy', key = 'c:9', name = 'Wool', qty = 1, amount = 876543210987 })
        c.positions['c:9'] = { qty = 1, cost = 765432109876, mode = 'flip', since = now - 5 * 86400 }
        UI.show('analytics')
        for _, n in ipairs({ 1, 7, 30 }) do
            UI.periodButtons[n]:Click()
            local W = UI.kpiWidth
            assert(UI.textWidth(UI.resultsHead, UI.resultsHead:GetText()) <= W, UI.resultsHead:GetText())
            for line in (UI.resultsText:GetText() .. '\\n'):gmatch('(.-)\\n') do
                assert(UI.textWidth(UI.resultsText, line) <= W, n .. ': ' .. line)
            end
            for id, pair in pairs(UI.resultsPairs) do
                local v = pair.value:GetText()
                assert(UI.textWidth(pair.value, v) <= 2 * (W - 100), id .. ': ' .. v)
            end
            local shown = UI.resultsText:GetText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
            assert(shown:find('Spent on purchases: [%d%.]+[kM]?g'), shown)
        end''')

    def test_the_font_shrinks_when_no_abbreviation_is_enough(self):
        run(BASE + '''local fs = UI.frame:CreateFontString()
        local size = 14
        rawset(fs, 'GetFont', function() return 'Fonts\\\\FRIZQT__.TTF', size, '' end)
        rawset(fs, 'SetFont', function(_, _, s) size = s end)
        local long = string.rep('x', 40)          -- 40 letters: 280 px at 14, 200 px at 10
        local used = UI.fitText(fs, function() return { long } end, 200)
        assert(used[1] == 3 and size == 10, 'shrunk to ' .. size)
        UI.fitText(fs, function() return { 'short' } end, 200)
        assert(size == 14, 'the font comes back when the text fits again')''')


if __name__ == '__main__':
    unittest.main()


class MedianDayTests(unittest.TestCase):
    def test_the_market_reset_day_limit_uses_the_local_day(self):
        # Three hours east of UTC: a purchase at 02:30 local is today, though UTC still says yesterday.
        run(SETUP + '''local F = ForeverFlip
        date = function(fmt, t)
            if fmt == '*t' then return os.date('!*t', (t or now) + 3 * 3600) end
            return os.date(fmt, t)
        end
        local start = F.Analytics.dayStart(now)
        local c = F.Engine.char()
        c.journal = {
            { at = start + 1800, kind = 'buy', strategy = 'median', amount = 500 },
            { at = start - 60, kind = 'buy', strategy = 'median', amount = 9000 },
        }
        assert(F.Deals.medianSpent(start + 7200) == 500, tostring(F.Deals.medianSpent(start + 7200)))''')
