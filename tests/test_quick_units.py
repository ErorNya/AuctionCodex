"""Units that sell within the hour set no price: one cheap unit priced a whole stock."""

import unittest

from test_addon import run

BASE = '''local F=AuctionCodex;local M,T=F.Market,F.Trade
local history=F.Data.market(F.db,F.Engine.scope()).history
local function sells(units)
    history['c:10']={ scan={at=now,market=280}, sales={ pairs=5, hours=24, at=now, b={}, bl={}, log={}, soldAt={} } }
    M.bucketAdd(history['c:10'].sales.b,285,units)
end
local function check(first)
    T.prices['c:10']={ at=now, rows={ {unit=188,qty=first}, {unit=272,qty=50} } }
end
'''


class QuickUnitTests(unittest.TestCase):
    def test_a_unit_gone_within_the_hour_sets_no_price(self):
        run(BASE + '''sells(600);check(1)
        local price,_,cheapest,_,passed,lowest=T.suggest({key='c:10',id=10,kind='commodity'})
        assert(cheapest==272 and passed==1 and lowest==188,tostring(cheapest))
        assert(price==271,price)
        assert(T.freshCheapest('c:10')==272)
        assert(T.ownedStatus({key='c:10',price=271})=='cheapest','not undercut by it')''')

    def test_a_wall_or_a_slow_item_is_undercut_as_before(self):
        run(BASE + '''sells(600);check(400)
        local _,_,cheapest,_,passed=T.suggest({key='c:10',id=10,kind='commodity'})
        assert(cheapest==188 and passed==0,cheapest)
        sells(3);check(1)
        assert(T.freshCheapest('c:10')==188)
        assert(T.ownedStatus({key='c:10',price=271})=='undercut')''')


if __name__ == '__main__':
    unittest.main()
