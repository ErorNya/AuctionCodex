import unittest

from test_addon import run


class CommodityDepthTests(unittest.TestCase):
    def test_fragmented_offer_matches_one_stack_at_the_profit_threshold(self):
        run("""
        local F=ForeverFlip
        local s=F.db.settings
        s.vendorMinProfit,s.vendorMinDeal,s.vendorMinROI=5,1000,0.05
        addItem(10,"Split",100,"commodity")
        addItem(11,"Combined",100,"commodity")
        for i=1,100 do addAuction(10,90,1) end
        addAuction(11,90,100)
        fullScan()
        local g=F.Scan.last.groups["c:10"]
        assert(#g.rows==F.Scan.ROWS and g.units==100)
        local a,b=assert(F.Deals.get("c:10")),assert(F.Deals.get("c:11"))
        assert(a.qty==100 and a.cost==9000 and a.profit==1000)
        assert(a.qty==b.qty and a.cost==b.cost and a.profit==b.profit)
        assert(F.Scan.last.stats.vendorDeals==2)
        """)

    def test_only_same_price_overflow_survives_a_falling_boundary(self):
        run("""
        local F=ForeverFlip
        F.db.settings.leaveLots=3
        addItem(10,"Split",100,"commodity")
        for i=1,45 do addAuction(10,90,10,"Higher") end
        for i=1,42 do addAuction(10,80,2,"Middle") end
        for i=1,4 do addAuction(10,60,1,"Lower") end
        fullScan()
        local g=F.Scan.last.groups["c:10"]
        local count=0
        for _,r in ipairs(g.rows) do count=count+r.qty end
        assert(g.units==538 and count==88 and not g.tailOwners and not g.tailQty)
        local d=assert(F.Deals.get("c:10"))
        assert(d.qty==85 and d.cost==4*60+81*80)
        local names=F.Sellers.details(d)
        assert(#names==2)
        """)

    def test_ignored_owners_still_apply_to_the_entire_pooled_price(self):
        run("""
        local F=ForeverFlip
        F.Sellers.set("Ignored",true)
        addItem(10,"Mixed",100,"commodity")
        addItem(11,"Blocked",100,"commodity")
        for i=1,50 do
            addAuction(10,90,2,"Ignored")
            addAuction(11,90,2,"Ignored")
        end
        addAuction(10,90,7,"Other")
        addAuction(11,91,7,"Other")
        fullScan()
        assert(not F.Deals.get("c:11"))
        local d=assert(F.Deals.get("c:10"))
        local names,uncertain=F.Sellers.details(d)
        assert(d.qty==107 and #names==2 and uncertain)
        F.Sellers.set("Other",true)
        assert(not F.Deals.get("c:10"))
        """)

    def test_individual_auctions_are_never_combined(self):
        run("""
        local F=ForeverFlip
        addItem(10,"Separate",100,"item")
        for i=1,60 do addAuction(10,90,1) end
        fullScan()
        local g=F.Scan.last.groups["i:10"]
        assert(g.units==60 and #g.rows==F.Scan.ROWS)
        for _,r in ipairs(g.rows) do assert(r.qty==1) end
        assert(F.Deals.get("i:10").qty==F.Scan.ROWS)
        """)
