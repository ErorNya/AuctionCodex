"""What the books take from the wallet and from a cancel: an item purchase is booked only when its
own price leaves the wallet, a cancel gives up only its units' share of the post's deposit, and a
check lets a deal be bought for Deals.FRESH seconds and no longer."""

import unittest

from test_addon import SETUP, run

ITEM = SETUP + '''fullScan()
local F=ForeverFlip;local D,T,U=F.Deals,F.Trade,F.Util
local key=U.key('gear',20,'Northern Shortsword of Nature Protection')
local c=F.Data.char(F.db,F.Engine.owner())
'''


class ItemPurchaseMoneyTests(unittest.TestCase):
    def test_a_smaller_cost_while_a_purchase_waits_is_not_the_purchase(self):
        # A repair or a deposit leaves the wallet while the item purchase waits for its answer.
        run(ITEM + '''C_AuctionHouse.PlaceBid=function() end
        D.verify(key);answer();assert(T.buy(key))
        local op=T.op;assert(op and op.state=='awaiting' and op.cost==800)
        money=money-50;fire('PLAYER_MONEY')
        assert(T.op==op and not c.positions[key],'50c is not the 8s purchase')
        money=money-800;fire('PLAYER_MONEY')
        assert(not T.op and c.positions[key] and c.positions[key].qty==1,'the purchase price left: booked')''')


class CancelDepositTests(unittest.TestCase):
    def test_a_cancel_gives_up_only_its_units_share_of_the_deposit(self):
        # One post of five Linen Bags paid 5s of deposits; cancelling one of its auctions loses 1s.
        run(SETUP + '''local F=ForeverFlip;local T=F.Trade
        local c=F.Data.char(F.db,F.Engine.owner())
        c.listings={{key='i:30',name='Linen Bag',qty=5,open=5,ids={6,7,8,9,10},auctions=5,
            price=25000,deposit=500,at=now,scope=F.Engine.scope()}}
        owned={{auctionID=6,itemKey={itemID=30},quantity=1,buyoutAmount=25000,status=0,timeLeftSeconds=43200}}
        fire('OWNED_AUCTIONS_UPDATED')
        local a;for _,o in ipairs(T.owned) do if o.auctionID==6 then a=o end end
        assert(a and T.cancelAuction(a))
        local rec=c.cancels[6]
        assert(rec and rec.lost==100 and not rec.estimated, rec and rec.lost)''')


class FreshCheckTests(unittest.TestCase):
    def test_a_check_is_good_for_buying_five_minutes(self):
        run(ITEM + '''D.verify(key);answer()
        assert(T.canBuy(D.get(key)),'just checked')
        run(D.FRESH-10);assert(T.canBuy(D.get(key)),'still within the window')
        run(20);assert(not T.canBuy(D.get(key)),'past Deals.FRESH it must be checked again')
        assert(D.FRESH==300)''')


if __name__ == "__main__":
    unittest.main()
