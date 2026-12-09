"""Vendor reagent estimates, crafted materials, mail stock, own-auction notices, sales seen
between searches and market warnings."""

import unittest

from test_addon import SETUP, run

BASE = SETUP + '''local F=AuctionCodex;local C,T,M=F.Crafting,F.Trade,F.Market
'''

# Bolt (50) from 2 cloth (10); Shirt (60) from 3 bolts and a thread.
CRAFTS = BASE + '''
addItem(50,'Bolt of Linen Cloth',100,'commodity');addItem(60,'Linen Shirt',50,'commodity')
addItem(2320,'Coarse Thread',10,'commodity')
for i=1,4 do addAuction(50,900,1) end
for i=1,4 do addAuction(60,50000,1) end
fullScan()
local c=F.Engine.char()
c.recipes={[1]={name='Bolt',out=50,n=1,r={{10,2}}},[2]={name='Shirt',out=60,n=1,r={{50,3},{2320,1}}}}
local history=F.Data.market(F.db,F.Engine.scope()).history
local cloth=history['c:10'].scan.market
'''


class VendorEstimateTests(unittest.TestCase):
    def test_a_common_reagent_is_estimated_until_a_merchant_is_seen(self):
        run(BASE + '''addItem(2320,'Coarse Thread',10,'commodity');addItem(51,'Odd Thing',10,'commodity')
        addItem(5173,'Deathweed',10,'commodity')
        local price, estimated = C.merchantPrice(5173)
        assert(price==40 and estimated, tostring(price))
        price, estimated = C.merchantPrice(2320)
        assert(price==10 and not estimated, 'the game price of a profession supply')
        assert(C.merchantPrice(51)==nil, 'only listed reagents are estimated')
        C.rememberMerchantPrice(2320,25)
        price, estimated = C.merchantPrice(2320)
        assert(price==25 and not estimated)''')


class CraftedMaterialTests(unittest.TestCase):
    def test_a_material_cheaper_to_make_is_priced_by_its_materials(self):
        run(CRAFTS + '''local unit, source = C.materialCost(history, 50)
        assert(source=='craft' and unit==2*cloth, tostring(unit))
        for _, p in ipairs(C.profits()) do
            if p.id==2 then assert(p.cost==math.floor(6*cloth+10), p.cost) end
        end''')

    def test_shop_materials_lists_what_to_buy_for_the_made_material(self):
        run(CRAFTS + '''assert(C.shopMaterials(2,1)==2)
        assert(F.Shopping.entry('c:10').qty==6 and F.Shopping.entry('c:2320').qty==1)
        assert(F.Shopping.entry('c:50')==nil, 'the bolts are made')''')

    def test_the_plan_makes_it_instead_of_buying_it(self):
        run(CRAFTS + '''local plan=C.plan(2);assert(plan and plan.crafts>0)
        local bolt=plan.materials[1]
        assert(bolt.make==3*plan.crafts and bolt.buy==0, bolt.make)''')

    def test_a_product_is_called_unsold_only_after_it_was_watched(self):
        run(CRAFTS + '''F.Deals.saleability=function() return {known=true,perDay=0} end
        local function shirt() for _, p in ipairs(C.profits()) do if p.id==2 then return p end end end
        history['c:60'].sales={pairs=1,hours=0.25}
        assert(not shirt().neverSold, 'a quarter of an hour proves nothing')
        history['c:60'].sales.hours=M.WATCHED_HOURS;F.Engine.changed() -- the rows are kept until something changes
        assert(shirt().neverSold)''')

    def test_the_profit_rows_are_kept_until_something_changes(self):
        run(CRAFTS + '''local first = C.profits()
        assert(C.profits() == first, 'asked again: the same rows')
        F.Engine.changed();assert(C.profits() ~= first, 'a change makes new rows')
        local second = C.profits();C.rememberMerchantPrice(10, 7)
        assert(C.profits() ~= second, 'a merchant price makes new rows')
        local third = C.profits();F.db.settings.hideUnlearned = true
        assert(C.profits() ~= third, 'the setting makes new rows')''')

    def test_unlearned_and_cooldown_recipes_supply_nothing(self):
        run(CRAFTS + '''c.recipes[1].learned=false
        local _, source = C.materialCost(history, 50);assert(source=='auction')
        c.recipes[1].learned=nil;c.recipes[17187]=c.recipes[1];c.recipes[1]=nil
        _, source = C.materialCost(history, 50);assert(source=='auction')''')

    def test_recipes_that_make_each_other_end(self):
        run(CRAFTS + '''c.recipes[3]={name='Unpick',out=10,n=1,r={{50,1}}}
        assert(C.materialCost(history, 50))''')


class MailStockTests(unittest.TestCase):
    def test_items_in_the_mail_count_as_stock(self):
        run(BASE + '''inbox={ {subject='Auction expired: Linen Cloth', items=2, attach={{10,20},{10,5}}},
                  {subject='COD', items=1, cod=100, attach={{10,99}}} }
        fire('MAIL_SHOW');fire('MAIL_INBOX_UPDATE')
        assert(C.have(10)==25, C.have(10));assert(C.have(10,true)==0)
        assert(F.Advisor.warehouse()[1].total==25)''')


class NoticeTests(unittest.TestCase):
    def test_a_cancelled_auction_back_in_the_bags_is_said_once(self):
        run(BASE + '''local a={auctionID=7,qty=2,key='c:10',name='Linen Cloth',price=100}
        assert(T.cancelAuction(a))
        local n=#printed;fire('BAG_UPDATE_DELAYED');assert(#printed==n)
        bags[0]=bags[0] or {};bags[0][9]={itemID=10,stackCount=2}
        fire('BAG_UPDATE_DELAYED')
        assert(#printed==n+1 and printed[#printed]:find('back in your bags',1,true), tostring(printed[#printed]))
        fire('BAG_UPDATE_DELAYED');assert(#printed==n+1)''')

    def test_an_undercut_is_said_once_for_each_price(self):
        run(BASE + '''T.owned={{auctionID=7,qty=2,key='c:10',name='Linen Cloth',price=100}}
        T.prices['c:10']={at=F.Engine.clock(),rows={{unit=80,qty=50}}}
        local n=#printed;T.noticeUndercuts();T.noticeUndercuts()
        assert(#printed==n+1 and printed[#printed]:find('Undercut: Linen Cloth',1,true), tostring(printed[#printed]))
        F.db.settings.tellAuctions=false;T.prices['c:10'].rows[1].unit=70;T.noticeUndercuts()
        assert(#printed==n+1)''')


class SearchSalesTests(unittest.TestCase):
    def test_only_what_buyers_could_have_taken_counts(self):
        run(BASE + '''local function rows(...) local t={...};local out={}
            for i=1,#t,2 do out[#out+1]={unit=t[i],qty=t[i+1],band=3} end return out end
        local s=M.lookSales(rows(10,5,20,5), rows(10,2,20,5), 600);assert(s[10]==3 and not s[20])
        s=M.lookSales(rows(10,5,20,5), rows(10,5,20,1), 600);assert(next(s)==nil, 'cancelled above a lot that stayed')
        assert(M.lookSales(rows(10,5), rows(9,5), 600)==nil, 'posted again cheaper')
        s=M.lookSales(rows(10,5,20,5), rows(20,5,30,2), 600);assert(s[10]==3)
        s=M.lookSales({{unit=10,qty=5,band=0}}, {}, 600);assert(next(s)==nil, 'may have expired')''')

    def test_two_looks_add_sales_when_no_scan_covers_them(self):
        run(BASE + '''enableTimeLeft();fullScan()
        local scope=F.Engine.scope();local h=F.Data.market(F.db,scope).history['c:10']
        local function look(qty) return F.Scan.observeSearch('c:10',{{unit=60,qty=qty,band=3}},scope,'') end
        now=now+4*3600;assert(look(40)==nil, 'the first look is only a base')
        now=now+60;assert(look(1)==nil, 'too soon')
        now=now+600;assert(look(30)==10)
        h.lotsAt=now;now=now+600;assert(look(20)==nil, 'a recent scan will count these')''')


    def test_a_price_check_is_a_look(self):
        run(BASE + '''enableTimeLeft();fullScan();now=now+60;assert(T.checkPrice('c:10'));answer()
        assert(next(F.Scan.looks), 'the search was seen')''')


class WarningTests(unittest.TestCase):
    def test_flood_crowd_and_drop(self):
        run(BASE + '''local day=math.floor(now/86400)
        local h={units=50, scan={at=now,market=80,was=100,wasAt=now-3600}, days={
            {d=day-3,n=10,o=2},{d=day-2,n=12,o=3},{d=day-1,n=11,o=2},{d=day,n=50,o=9}}}
        local w=M.warnings(h,now)
        assert(w.flood.usual==11 and w.crowd.usual==2 and w.drop.was==100)
        assert(#F.UI.warningLines(h,now)==3)
        assert(next(M.warnings(h,now+2*86400))==nil, 'an old scan warns of nothing')''')

    def test_a_scan_keeps_the_price_before_and_the_sellers(self):
        run(BASE + '''enableTimeLeft();fullScan();now=now+3600;fullScan()
        local h=F.Data.market(F.db,F.Engine.scope()).history['c:10']
        assert(h.scan.was and h.scan.wasAt, 'the scan before is kept')
        assert(h.days[#h.days].o, 'the sellers are counted')''')


if __name__ == '__main__':
    unittest.main()
