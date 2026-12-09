"""A few lots far below everything else are warned about, never left out of the price; and how many
units to carry to another auction house."""
import unittest

from test_addon import SETUP, run


class DecoyAndCarryTests(unittest.TestCase):
    def test_cliff(self):
        run(SETUP + """local M = AuctionCodex.Market
        local rows = { { unit = 100, qty = 1 }, { unit = 1000, qty = 3 }, { unit = 1100, qty = 4 } }
        local units, low, nextPrice = M.cliff(rows, 1000)
        assert(units == 1 and low == 100 and nextPrice == 1000)
        assert(M.cliff(rows) == 1, 'enough listed to see the jump without a usual price')
        assert(M.cliff({ { unit = 100, qty = 1 }, { unit = 1000, qty = 1 } }, 1000) == 1)
        assert(M.cliff({ { unit = 100, qty = 1 }, { unit = 1000, qty = 1 } }) == nil)
        -- A staircase is a real drop; a cheap majority is the market.
        assert(M.cliff({ { unit = 400, qty = 1 }, { unit = 700, qty = 3 }, { unit = 900, qty = 4 } }, 1000) == nil)
        assert(M.cliff({ { unit = 100, qty = 9 }, { unit = 1000, qty = 1 } }, 1000) == nil)""")

    def test_carry(self):
        run(SETUP + """local M = AuctionCodex.Market
        local sure, most = M.carry(10, 0)
        assert(sure == 5 and most == 10)
        sure, most = M.carry(10, 15)
        assert(sure == 2 and most == 5)
        assert(select(2, M.carry(10, 20)) == 0 and M.carry(1, 0) == 1 and M.carry(0, 0) == 0)""")

    def test_the_warning_follows_the_suggested_price(self):
        run(SETUP + """local F, T = AuctionCodex, AuctionCodex.Trade
        local item = { key = 'g:527:blade', id = 527, kind = 'gear' }
        T.prices[item.key] = { at = F.Engine.clock(), rows = {
            { unit = 100, qty = 1 }, { unit = 5000, qty = 1 }, { unit = 5100, qty = 1 }, { unit = 5200, qty = 1 } } }
        local text = T.decoy(item)
        assert(text and text:find('1', 1, true), tostring(text))
        assert(T.suggest(item) < 100 * 1.01, 'the price is not changed')
        T.prices[item.key].rows[1].unit = 4900
        assert(T.decoy(item) == nil)""")


if __name__ == "__main__":
    unittest.main()
