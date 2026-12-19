"""The Between houses strategy: the trip between the faction's auction house and the neutral one."""
import unittest

from test_addon import SETUP, run

TWO_HOUSES = """local F, UI = ForeverFlip, ForeverFlip.UI
local home, neutral = F.Transfer.houses('out')
assert(home and neutral:match('%-Neutral$'), tostring(home))
assert(F.Engine.scope() == home, F.Engine.scope())
F.Advisor.houses = function()
    return { { from = home, to = neutral, key = 'c:100', name = 'Cloth', fresh = true, gain = 1,
        buy = 100, profit = 100, sell = 260, carry = 10, carryMost = 20, perDay = 20, listed = 0 },
        { from = neutral, to = home, key = 'c:100', name = 'Cloth', fresh = false, gain = 2,
        buy = 100, profit = 200, sell = 320, carry = 10, carryMost = 20, perDay = 20, listed = 0 } }, 2
end
F.AH.freeBagSlots = function() return 16 end
F.Market.postDeposit = function(_, _, qty) return qty * 4.2 end
F.db.settings.minProfit = 0
"""


class TransferTests(unittest.TestCase):
    def test_stack_uses_destination_cut_and_actual_minimum_deposit(self):
        run(SETUP + """
        local F = ForeverFlip
        local home, neutral = F.Transfer.houses('out')
        F.db.settings.minProfit = 0
        F.Market.postDeposit = function(id, kind, qty)
            assert(id == 100 and kind == 'commodity')
            return math.max(100, qty * 5)
        end
        F.Advisor.houses = function()
            return {{from=home,to=neutral,key='c:100',name='Cloth',fresh=true,gain=1,
                buy=100,profit=100,sell=260,carry=10,carryMost=20,stack=20}}
        end
        -- 10 x 260 less the neutral house's 15% cut and 5 x 100 deposit.
        local plan=F.Transfer.plan('out',100000,16)
        assert(plan.cost==1000 and plan.profit==710 and plan.lines[1].max==136)
        -- A smaller stack cannot earn 25% after the same minimum deposit.
        assert(#F.Transfer.plan('out',1000,16).lines==0)
        F.AH.freeBagSlots = function() return 16 end
        assert(F.Transfer.start('out'))
        local e=F.Transfer.trip().items['c:100']
        F.Shopping.bought('c:100',4,'transfer',{cost=480, shopMax=e.max, resell=e.sell})
        assert(e.cost==1080 and e.profit==630 and e.bought==4)
        F.Shopping.bought('c:100',6,'transfer',{cost=690, shopMax=e.max, resell=e.sell})
        assert(e.cost==1170 and e.profit==540 and e.bought==10)
        """)

    def test_a_trip_fits_the_money_and_keeps_a_return(self):
        run(SETUP + TWO_HOUSES + """local plan = F.Transfer.plan('out', 100000, 16)
        assert(#plan.lines == 1 and plan.lines[1].qty == 10, #plan.lines)
        assert(plan.lines[1].max == 160 and plan.cost == 1000 and plan.profit == 1000)
        assert(F.Transfer.plan('out', 1000, 16).lines[1].qty == 3) -- one item takes 30% of it
        assert(#F.Transfer.plan('out', 100000, 0).lines == 0)
        assert(#F.Transfer.plan('back', 100000, 16).lines == 0) -- that price is a day old""")

    def test_a_trip_is_bought_at_one_house_and_posted_at_the_other(self):
        run(SETUP + TWO_HOUSES + """assert(F.Transfer.start('out'))
        local e = F.Shopping.entry('c:100')
        assert(e.transfer and e.max == 160 and e.qty == 10 and e.resell == 260)
        assert(F.Transfer.wanted()[1] == 'c:100')
        local deal = F.Shopping.evaluate({ { unit = 150, qty = 4 }, { unit = 200, qty = 9 } }, 'c:100', 100000)
        assert(deal.transfer and deal.qty == 4 and deal.profit == 4 * 200 - 600, deal.profit)
        F.Shopping.bought('c:100', 3, 'median') -- not the trip's purchase
        assert(F.Shopping.entry('c:100').qty == 10)
        F.Shopping.bought('c:100', 4, 'transfer')
        assert(F.Shopping.entry('c:100').qty == 6)
        F.Data.addPosition(F.Engine.char(), 'c:100', 'Cloth', 4, 600, 'flip', 260, F.Engine.clock(), nil, 'addon', nil,
            'transfer')
        assert(F.Transfer.carrying('c:100'))
        F.Engine.house = 'Neutral'
        assert(not F.Transfer.carrying('c:100') and not F.Shopping.entry('c:100'))
        F.Engine.house = nil
        F.Transfer.cancel()
        assert(not F.Transfer.carrying('c:100') and not F.Shopping.entry('c:100'))""")

    def test_route_controls_live_in_footer_and_trip_preserves_the_plan_cost(self):
        run(SETUP + TWO_HOUSES + """
        UI.show('transfer')
        local t=UI.transferState
        local r=t.table.rows[1]
        assert(t.route.parent==t.take.parent and t.totals.parent==t.swap.parent and t.route.parent==t.swap.parent)
        assert(t.route:GetText():find('Alliance AH.*Neutral AH') and not t.totals:GetText():find('Alliance AH') and not t.totals:GetText():find('Neutral AH'), 'compact scan ages under route')
        tooltipLines={};t.route.scripts.OnEnter(t.route)
        assert(table.concat(tooltipLines,'|'):find('never scanned'), 'the scan ages show on the route hover')
        assert(t.take:IsEnabled() and t.swap:IsShown() and UI.transferCount()==1)
        assert(r.name:GetText()=='Cloth' and r.cols[1]:GetText()=='10')
        assert(r.cols[2]:GetText()==F.Util.tableMoney(160) and r.cols[3]:GetText()==F.Util.tableMoney(260))
        local before=t.table.activeWidths
        local width=765
        function t.area:GetWidth() return width end
        UI.refreshTransfer()
        local w=t.table.activeWidths
        assert(w~=before and w[3]==w[4] and w[2]>70)
        assert(w[2]+w[3]+w[4]+w[5]<width*.67)
        UI.refreshTransfer()
        assert(t.table.activeWidths==w)
        t.swap:Click()
        assert(t.route:GetText():find('Neutral AH.*Alliance AH'))
        assert(not t.take:IsEnabled() and not r:IsShown() and UI.transferCount()==0)
        t.swap:Click()
        local cost
        local summary=t.summary
        t.summary=function(n,price,profit,sell)
            cost=price
            summary(n,price,profit,sell)
        end
        UI.refreshTransfer()
        assert(cost==1000)
        t.take:Click()
        local trip=F.Transfer.trip()
        assert(trip and trip.items['c:100'].cost==1000 and cost==1000)
        assert(not t.swap:IsShown() and not t.take:IsShown() and t.check:IsEnabled() and t.cancel:IsShown())
        assert(t.table.rows[1].cols[1]:GetText()=='0 / 10')
        assert(t.route:GetText():find('Trip under way'))
        t.cancel:Click()
        assert(not F.Transfer.trip() and t.swap:IsShown() and t.take:IsShown())
        """)

    def test_live_scan_date_updates_the_correct_side_of_the_route(self):
        run(SETUP + TWO_HOUSES + """
        F.Scan.last={scope=home, at=now}
        assert(F.Transfer.scannedAt(home)==now and F.Transfer.scannedAt(neutral)==nil)
        F.Data.market(F.db,home).syncScanAt=now-100
        assert(F.Transfer.scannedAt(home)==now)
        F.Scan.last={scope=neutral, at=now-300}
        assert(F.Transfer.scannedAt(home)==now-100 and F.Transfer.scannedAt(neutral)==now-300)
        """)

    def test_the_trip_page_draws(self):
        run(SETUP + TWO_HOUSES + """UI.show('transfer')
        UI.refresh()
        assert(F.Transfer.start('out'))
        UI.refresh()""")

    def test_strategy_tiles_name_their_amounts(self):
        run(SETUP + TWO_HOUSES + """UI.show('transfer'); UI.refresh()
        local tiles=F.UI.transferState.summary.tiles
        assert(tiles[1].sub:GetText()=='1 routes shown',tiles[1].sub:GetText())
        assert(tiles[2].sub:GetText()=='purchase cost',tiles[2].sub:GetText())
        assert(tiles[3].sub:GetText()=='after fees',tiles[3].sub:GetText())
        assert(tiles[4].sub:GetText()=='at the selling house',tiles[4].sub:GetText())
        """)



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


if __name__ == "__main__":
    unittest.main()
