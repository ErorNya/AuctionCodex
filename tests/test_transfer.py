"""The Between houses strategy: the trip between the faction's auction house and the neutral one."""
import unittest

from test_addon import SETUP, run

TWO_HOUSES = """local F, UI = AuctionCodex, AuctionCodex.UI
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
F.db.settings.minProfit = 0
"""


class TransferTests(unittest.TestCase):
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

    def test_the_trip_page_draws(self):
        run(SETUP + TWO_HOUSES + """UI.show('transfer')
        UI.refresh()
        assert(F.Transfer.start('out'))
        UI.refresh()""")


if __name__ == "__main__":
    unittest.main()
