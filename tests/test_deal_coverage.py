import unittest

from test_addon import SETUP, run
from test_check_all_bulk import BULK
from test_independent_routes import DEALS as CLOTH
from test_median_resale import DEALS


GEAR = DEALS + """
local key='g:20:northern shortsword of healing'
g.key,g.id,g.kind,g.link=key,20,'gear',link(20)
market.history[key]=h
local s=F.db.settings
s.median,s.medianItemGold,s.medianDayGold,s.medianShare=true,100,100,1
F.Disenchant.active=function() return true end
F.Disenchant.value=function() return 14000 end
addItem(20,'Northern Shortsword',8100,'gear')
assert(F.Shopping.add(key,7000,1,'Sword'))
local scope=F.Engine.scope()
local d=D.evaluate(g,8100,h,now)
D.replace({d},scope)
"""


class RouteCoverageTests(unittest.TestCase):
    def test_one_lot_has_five_independent_uses(self):
        run(GEAR + """
        assert(d.mode=='disenchant' and #D.visible('all')==1)
        local counts={disenchant=18,median=8,flip=8,vendor=3,shop=1}
        local n=0
        for route in D.eachRoute(d) do
            local mode=D.routeOf(route)
            n=n+1
            assert(counts[mode]==route.qty,mode)
            assert(route.key==key and route.id==20 and route.sellerLots)
            assert(D.visible(mode)[1]==route and D.forPurchase(key,mode)==route)
            assert(UI.dealCount(mode)==1)
            counts[mode]=nil
        end
        assert(n==5 and not next(counts))
        for _,mode in ipairs({'disenchant','flip','median','vendor'}) do
            UI.show('deals:'..mode)
            assert(D.get(key)==D.forPurchase(key,mode))
            assert(#select(2,UI.statusTargets())==1)
        end
        """)

    def test_order_does_not_consume_other_uses_or_hide_them_when_it_expires(self):
        run(GEAR + """
        assert(F.Shopping.order(key,7000,1,'Sword',13000))
        d=D.evaluate(g,8100,h,now)
        assert(d.mode=='shop' and d.order and D.route(d,'vendor') and D.route(d,'disenchant'))
        assert(D.route(d,'flip') and D.route(d,'median'))
        F.Shopping.orders[key].max=6000
        d=D.evaluate(g,8100,h,now)
        assert(not D.route(d,'shop') and D.route(d,'vendor') and D.route(d,'disenchant'))
        """)

    def test_profitable_disenchant_can_trail_an_intact_sale(self):
        run(GEAR + """
        F.Disenchant.value=function() return 8000 end
        d=D.evaluate(g,8100,h,now)
        local de=assert(D.route(d,'disenchant'))
        assert(d.mode=='flip' and de.keep>=de.exit and de.profit>0)
        assert(UI.dealDetail(de,nil,h,now)[2]:find('intact'))
        """)

    def test_refusal_shopping_removal_and_late_item_data_are_route_specific(self):
        run(GEAR + """
        D.refused(20)
        assert(not D.forPurchase(key,'vendor'))
        F.Shopping.remove(key)
        assert(not D.forPurchase(key,'shop'))
        assert(D.forPurchase(key,'median') and D.forPurchase(key,'flip') and D.forPurchase(key,'disenchant'))
        F.Scan.last={scope=scope,at=now,stats={vendorKnown=0,belowVendor=0},groups={[key]=g},waitVendor={[20]={g}}}
        F.Scan.itemLoaded(20)
        assert(D.forPurchase(key,'vendor').qty==3 and D.forPurchase(key,'median'))
        assert(D.forPurchase(key,'flip') and D.forPurchase(key,'disenchant'))
        assert(#D.list==1)
        """)

    def test_promoted_reset_keeps_its_numeric_target(self):
        run(GEAR + """
        local reset=D.route(d,'median')
        local vendor=D.route(d,'vendor')
        vendor.median=reset
        D.list={vendor}
        D.refused(20)
        assert(D.list[1]==reset and type(reset.median)=='number')
        assert(not D.forPurchase(key,'flip') and D.forPurchase(key,'median')==reset)
        """)

    def test_exact_results_expire_together_and_save_without_listing_arrays(self):
        run(GEAR + """
        D.verifyCallback(key,rows,true)
        for route in D.eachRoute(D.list[1]) do
            assert(route.verified==now and route.rows==rows and route.sellerLots.scope==scope)
        end
        F.Scan.last={scope=scope,at=now,stats={},groups={}}
        F.Scan.save()
        for route in D.eachRoute(market.last.deals[1]) do assert(not route.rows) end
        assert(D.list[1].rows==rows)
        D.list,F.Scan.last={},nil
        assert(F.Scan.restore(scope))
        local count=0
        for route in D.eachRoute(D.list[1]) do
            count=count+1
            assert(not route.verified and not route.provisional and not route.rows)
        end
        assert(count==5)
        """)

    def test_filter_fallback_details_and_quote_use_the_same_route(self):
        run(CLOTH + """
        local s,UI=F.db.settings,F.UI
        s.allFlip=false
        D.verifyCallback(g.key,rows,true)
        UI.show('deals:all')
        local list=UI.dealsForView('all')
        assert(#list==1 and list[1].mode=='vendor')
        assert(UI.dealCount('all')==1 and D.best().mode=='vendor')
        UI.selectDeal(g.key)
        assert(D.get(g.key)==list[1] and D.forPurchase(g.key)==list[1])
        UI.buyDeal(g.key)
        assert(F.Trade.op.route=='vendor')
        fire('COMMODITY_PRICE_UPDATED',800,F.Trade.op.cost)
        assert(F.Trade.matchesQuote(g.key))
        UI.show('deals:flip')
        assert(not F.Trade.op and not lastCall('ConfirmCommoditiesPurchase'))
        assert(D.forPurchase(g.key).mode=='flip')
        """)

    def test_late_vendor_can_use_more_than_three_prices(self):
        run(SETUP + """
        local F=ForeverFlip
        local s=F.db.settings
        s.vendorMinDeal=160
        F.Deals.replace({},F.Engine.scope())
        local g={key='c:10',kind='commodity',id=10,rows={}}
        for i=1,5 do g.rows[i]={unit=60+i,qty=1} end
        local waiting={key=g.key,rows=F.Sellers.prefix(g.rows,g.kind,3)}
        F.Scan.last={scope=F.Engine.scope(),at=now,stats={vendorKnown=0,belowVendor=0},
            groups={[g.key]=g},waitVendor={[10]={waiting}}}
        F.Scan.itemLoaded(10)
        assert(F.Deals.forPurchase(g.key,'vendor').qty==5)
        assert(not F.Deals.forPurchase(g.key,'flip'))
        """)

    def test_saving_vendor_limits_reuses_only_recent_rows(self):
        run(SETUP + """
        local F,S,UI=ForeverFlip,ForeverFlip.Scan,ForeverFlip.UI
        F.db.settings.vendorMinDeal=1000
        fullScan()
        assert(not F.Deals.forPurchase('c:10','vendor'))
        UI.show('settings:safety')
        for _,b in ipairs(UI.settingBoxes) do
            if b.field[1]=='vendorMinDeal' then b:SetText('1s') end
        end
        UI.saveButton:Click()
        assert(S.repricing)
        while S.repricing do S.step() end
        local d=assert(F.Deals.forPurchase('c:10','vendor'))
        assert(d.profit==600 and not d.verified)
        now=now+301
        S.onSettings()
        assert(not S.repricing)
        """)

    def test_measured_sales_survive_before_same_age_empty_histories(self):
        run(SETUP + """
        local F=ForeverFlip
        local m=F.Data.market(F.db,F.Engine.scope())
        local sold={scan={at=now}}
        F.Market.recordSales(sold,{[7500]=4},900,now)
        for i=1,50 do
            m.history['c:'..i]={scan={at=now},test='value'..i}
        end
        m.history['c:1']=sold
        local count=F.Data.countConstants(F.db)
        local n,dropped=F.Data.fitSave(F.db,nil,count-1,count-85)
        assert(dropped>0 and n<=count-85 and m.history['c:1']==sold)
        """)


class CheckAllControls(unittest.TestCase):
    def test_check_all_screens_prices_and_verifies_the_leading_rows_by_default(self):
        run(BULK + """
        list(48)
        local UI=F.UI
        for _,d in ipairs(D.list) do d.cost,d.qty,d.found=300,5,now end
        UI.show('deals:all')
        UI.bulkButton:Click()
        assert(D.batch.bulk)
        finishLive()
        assert(D.lastBatch.exact==D.BULK_LIVE and D.lastBatch.provisional==48-D.BULK_LIVE)
        """)

    def test_check_all_verifies_every_survivor_with_the_listings_setting(self):
        run(BULK + """
        local keys=list(48)
        local UI=F.UI
        F.db.settings.checkAllListings=true
        for _,d in ipairs(D.list) do d.cost,d.qty,d.found=300,5,now end
        UI.show('deals:all')
        UI.bulkButton:Click()
        assert(D.batch.bulk)
        finishLive()
        UI.refresh()
        assert(D.lastBatch.exact==48 and D.lastBatch.provisional==0)
        for _, k in ipairs(keys) do assert(F.Trade.canBuy(D.get(k))) end
        """)

    def test_control_click_price_screens_then_selection_verifies(self):
        run(BULK + """
        local keys=list(12)
        IsControlKeyDown=function() return true end
        local UI=F.UI
        for _,d in ipairs(D.list) do d.cost,d.qty,d.found=300,5,now end
        UI.show('deals:all')
        UI.bulkButton:Click()
        assert(D.batch.bulk)
        finishLive()
        UI.refresh()
        assert(UI.status:GetText():find('Verified 10') and UI.status:GetText():find('Price only 2'))
        local remaining={}
        for _,d in ipairs(D.list) do
            if d.provisional then remaining[#remaining+1]=d.key end
        end
        assert(#remaining==2 and D.lastBatch.exact==10)
        UI.selectDeal(remaining[1])
        assert(D.search.key==remaining[1] and not F.Trade.canBuy(D.get(remaining[1])))
        answer()
        assert(D.get(remaining[1]).verified and not D.get(remaining[1]).provisional)
        assert(D.get(remaining[2]).provisional)
        """)

    def test_fast_check_button_tracks_the_filtered_list_and_verifies_only_top_rows(self):
        run(BULK + """
        list(14)
        local UI=F.UI
        for _,d in ipairs(D.list) do d.cost,d.qty,d.found=300,5,now end
        UI.show('deals:flip')
        assert(not UI.fastCheck:IsShown())
        UI.show('deals:vendor')
        assert(UI.fastCheck:IsShown() and UI.fastCheck:IsEnabled())
        F.Engine.message='scan_done'
        UI.fastCheck:Click()
        assert(D.batch.bulk and not UI.fastCheck:IsShown() and not F.Engine.message)
        finishLive()
        UI.refresh()
        assert(D.lastBatch.exact==10 and D.lastBatch.provisional==4 and D.lastBatch.failed==0)
        assert(UI.fastCheck:IsShown())
        UI.fastCheck:Click()
        UI.bulkButton:Click()
        assert(not D.batch and UI.fastCheck:IsShown())
        """)

    def test_progress_separates_screened_prices_from_exact_listings(self):
        run(BULK + """
        local UI=F.UI
        D.PRE_IDS=5
        local keys=list(12)
        for _,d in ipairs(D.list) do d.cost,d.qty,d.found=300,5,now end
        UI.show('deals:vendor')
        UI.fastCheck:Click()
        browseAnswer()
        D.step()
        local line,share = UI.runningWork()
        assert(line=='Checking prices 5/12' and share==5/12,line)
        assert(D.batch.done==0 and not D.get(keys[1]).verified)
        D.step()
        browseAnswer()
        D.step()
        D.step()
        browseAnswer()
        D.step()
        line,share=UI.runningWork()
        assert(line=='Checking listings 0/10' and share==0,line)
        assert(D.batch.done==2 and D.batch.provisional==2)
        finishLive()
        assert(D.batch.done==#keys and D.lastBatch.exact==10)
        """)

    def test_shift_click_requests_the_full_exact_pass(self):
        run(BULK + """
        list(4)
        for _,d in ipairs(D.list) do d.cost,d.qty,d.found=300,5,now end
        F.UI.show('deals:vendor')
        IsShiftKeyDown=function() return true end
        F.UI.bulkButton:Click()
        assert(D.batch and not D.batch.bulk and D.batch.total==4)
        browseAnswer()
        D.step()
        assert(D.search)
        """)
