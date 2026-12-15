"""Seller exclusions across exact auction IDs, bid updates and pooled commodities."""

import unittest

from test_addon import SETUP, run


ITEM = SETUP + """
enableTimeLeft()
local F=AuctionCodex
local B,D,V,T=F.Bids,F.Deals,F.Sellers,F.Trade
local key="i:30"
local good=addAuction(30,0,1,"Good")
good.minBid=500;good.timeLeft=1
local ignored=addAuction(30,380,1,"Ignored")
ignored.minBid=300;ignored.timeLeft=1
V.set("Ignored",true)
fullScan()
assert(#B.current()==1 and B.get(key).owner=="Good")
local function knownBid()
    myBids={{auctionID=ignored.id,itemKey={itemID=30},bidAmount=200,minBid=300,
        buyoutAmount=380,owners={"Ignored"},bidder="Other"}}
    B.onLive()
    local mine=F.Engine.char().bids[ignored.id]
    assert(mine and mine.outbid and V.status(mine)=="blocked")
    assert(B.mine()[1].advice=="ignored")
    return mine
end
local old=C_AuctionHouse.GetItemSearchResultInfo
local owners
C_AuctionHouse.GetItemSearchResultInfo=function(sk,i)
    local r=old(sk,i)
    if r and r.auctionID==ignored.id then r.owners=owners end
    return r
end
local function checkBid()
    B.check(key);run(.1);answer()
    return B.offer(key)
end
local function checkBuy()
    D.verify(key);run(.1);answer()
    return D.get(key)
end
"""

COMMODITY = SETUP + """
local F=AuctionCodex
local V,D=F.Sellers,F.Deals
addAuction(10,60,2,"Me")
V.set("Seller",true)
fullScan()
local old=C_AuctionHouse.GetCommoditySearchResultInfo
local names={"Seller","Me"}
C_AuctionHouse.GetCommoditySearchResultInfo=function(key,i)
    local r=old(key,i)
    if r and r.unitPrice==60 then r.owners=names end
    return r
end
local function check()
    local rows,complete=F.AH.rows(F.Util.parseKey("c:10"))
    assert(complete and rows[1].unit==60 and rows[1].qty==15 and rows[2].unit==150)
    D.verifyCallback("c:10",rows,complete)
    return D.get("c:10"),V.status(rows[1])
end
"""


class BidSellerTests(unittest.TestCase):
    def test_anonymous_rebid_skips_the_blocked_auction_and_keeps_another_at_the_same_key(self):
        run(ITEM + """
        knownBid()
        assert(checkBid().auctionID==good.id)
        assert(B.place(key))
        local call=lastCall("PlaceBid")
        assert(call[2]==good.id and call[3]==500)
        assert(V.status(F.Engine.char().bids[ignored.id])=="blocked")
        """)

    def test_bid_info_received_after_the_check_stops_the_click(self):
        run(ITEM + """
        assert(checkBid().auctionID==ignored.id)
        knownBid()
        assert(not B.offer(key) and not B.place(key) and not lastCall("PlaceBid"))
        """)

    def test_anonymous_buyout_preserves_raw_prices_and_excludes_the_exact_id(self):
        run(ITEM + """
        knownBid()
        local rows=F.AH.rows(F.Util.parseKey(key))
        assert(rows[1].unit==380 and rows[2].unit==30000)
        assert(not checkBuy() and not T.buy(key) and not lastCall("PlaceBid"))
        """)

    def test_an_empty_update_does_not_forget_a_previous_name_or_its_gear_search(self):
        run(ITEM + """
        local mine=knownBid()
        myBids[1].owners={""}
        B.onLive()
        owners={}
        local _,rows=F.AH.versionRows({itemID=30})
        assert(V.status(mine)=="blocked")
        for _,r in ipairs(rows) do
            if r.auctionID==ignored.id then
                assert(V.status(r)=="blocked")
                return
            end
        end
        error("auction is missing from the price ladder")
        """)

    def test_bid_info_received_after_an_item_check_stops_the_buyout(self):
        run(ITEM + """
        local deal=checkBuy()
        assert(deal and T.canBuy(deal))
        knownBid()
        assert(not D.get(key),"an ignored buyout is still offered")
        assert(not D.addFound(key,380,now),"Quick Scan restored a known ignored buyout")
        assert(not T.canBuy(deal) and not T.buy(key) and not lastCall("PlaceBid"))
        """)

    def test_new_owner_evidence_keeps_other_sellers_and_does_not_refresh_the_click(self):
        run(ITEM + """
        addAuction(30,520,1,"Another")
        local deal=checkBuy()
        assert(deal and deal.lots[1].auctionID==ignored.id)
        knownBid()
        local other=D.get(key)
        assert(other and other.lots[1].unit==520 and not T.canBuy(other))
        assert(not T.canBuy(deal) and not lastCall("PlaceBid"))
        """)

    def test_mixed_owners_and_other_houses_do_not_inherit_the_exclusion(self):
        for setup in ('owners={"Ignored","Good"}', 'mine.scope="Other-Alliance"',
                      'mine.ends=now-1', 'mine.scope=nil'):
            with self.subTest(setup=setup):
                run(ITEM + """
                local mine=knownBid()
                """ + setup + """
                assert(checkBid().auctionID==ignored.id)
                run(1)
                local deal=checkBuy()
                assert(deal and deal.lots[1].auctionID==ignored.id and T.canBuy(deal))
                """)

    def test_player_units_cannot_make_an_otherwise_excluded_commodity_purchasable(self):
        run(COMMODITY + """
        local d,status=check()
        assert(status=="blocked" and not d and not F.Trade.buy("c:10"))
        assert(not lastCall("StartCommoditiesPurchase") and #names==2 and names[2]=="Me")
        """)

    def test_only_confirmed_player_names_are_removed_from_a_commodity_level(self):
        run(COMMODITY + """
        names={"Seller","Me","Good"}
        local d,status=check()
        assert(d and status=="mixed")
        names={"Seller","Me",""}
        d,status=check()
        assert(d and status=="unknown")
        names={"Me"}
        d,status=check()
        assert(d and status=="unknown")
        names={"Seller","Me-Other"}
        d,status=check()
        assert(d and status=="mixed")
        """)
