import unittest

from test_addon import run
from test_median_resale import BASE


RESET = BASE + """
auctions = {}
history(0)
addAuction(10,7000,1)
addAuction(10,12000,10)
fullScan()
local d = assert(D.get('c:10'))
assert(d.strategy=='median' and d.weak and not d.sure and not d.ev)
"""


class ScanDiagnosticTests(unittest.TestCase):
    def test_vendor_rejections_are_disjoint_and_survive_restore(self):
        run("""
        local F=ForeverFlip
        local settings=F.db.settings
        settings.sniper=false
        settings.vendorMinProfit,settings.vendorMinDeal,settings.vendorMinROI=10,1000,0.05
        for id,v in ipairs({1000,1000,30000,2000}) do addItem(id,'Sample '..id,v,'commodity') end
        for id,u in ipairs({995,950,29000,400}) do addAuction(id,u,1) end
        fullScan()
        local function check()
            local stats=F.Scan.last.stats
            assert(stats.items==4 and stats.belowVendor==4 and stats.vendorDeals==1)
            local refused=stats.vendorReasons
            assert(refused.unit==1 and refused.total==1 and refused.roi==1 and not refused.other)
            local sum=stats.resaleDeals
            for _,count in pairs(stats.resaleReasons) do sum=sum+count end
            assert(sum==stats.items)
        end
        check()
        F.Scan.save()
        F.Scan.last=nil
        assert(F.Scan.restore(F.Engine.scope()))
        check()
        """)

    def test_leave_lots_rejection_is_separate_from_profit_and_seller_checks(self):
        run("""
        local F=ForeverFlip
        F.db.settings.sniper=false
        F.db.settings.leaveLots=1
        addItem(10,'Sample',2000,'commodity')
        addAuction(10,100,1)
        fullScan()
        local stats=F.Scan.last.stats
        assert(stats.belowVendor==1 and stats.vendorDeals==0 and stats.vendorReasons.leave==1)
        """)

    def test_reset_keeps_the_resale_rejection_and_reports_unknown_sales(self):
        run(RESET + """
        local s=F.Scan.last.stats
        assert(s.resetDeals==1 and s.resetWeak==1 and s.resetNoSales==1)
        assert(s.resetNoSure==1 and s.resetLowSure==0)
        assert(s.resaleDeals==0 and s.resaleReasons.collecting==1)
        assert(not s.reasons.collecting)
        """)

    def test_alternate_vendor_and_resale_are_both_counted(self):
        run(BASE + """
        auctions={}
        history(8)
        addAuction(10,40,1)
        addAuction(10,10000,10)
        fullScan()
        local s=F.Scan.last.stats
        assert(s.resaleDeals==1 and s.vendorDeals==1)
        assert(not next(s.vendorReasons) and not next(s.resaleReasons))
        """)


class ExpectedProfitTests(unittest.TestCase):
    def test_one_unit_also_uses_the_purchase_adjusted_return(self):
        run(BASE + """
        local d=assert(judge(history(8)))
        d.key,d.qty,d.ev='c:10',1,456
        assert(UI.dealExpected(d,now)==456)
        """)

    def test_legacy_unpriced_reset_is_excluded_from_both_expected_totals(self):
        run(RESET + """
        d.ev=d.profit
        assert(not UI.dealExpected(d,now))
        UI.show('deals:median')
        local v, label
        UI.kpis.tiles[4].set=function(_,text,_,note) v,label=text,note end
        UI.refreshDeals()
        assert(v=='—' and label=='Sure for 0/1 deals',tostring(v)..' '..tostring(label))
        UI.show('analytics')
        UI.analyticsKpis.tiles[4].set=function(_,text,_,note) v,label=text,note end
        UI.refreshAnalytics()
        assert(v=='-' and label=='Sure for 0/1 deals')
        """)

    def test_approximate_sure_weights_the_reset_and_may_show_a_loss(self):
        run(RESET + """
        d.profit,d.risk,d.ev=1000,100,1000
        D.otherEstimate=function() return {sure=.03,perDay=.05,n=4,peers=true} end
        local ev,sure,approx=UI.dealExpected(d,now)
        assert(approx and sure==.03 and ev==-67,tostring(ev))
        local lines=table.concat(UI.dealDetail(d,{known=true,perDay=.05},nil,now),' ')
        assert(lines:find('about Sure 3%',1,true) and lines:find('~'..UI.signed(-67),1,true),lines)
        local v
        UI.show('deals:median')
        UI.kpis.tiles[4].set=function(_,text) v=text end
        UI.refreshDeals()
        assert(v==F.Util.tileMoney(0),v)
        UI.show('analytics')
        UI.analyticsKpis.tiles[4].set=function(_,text) v=text end
        UI.refreshAnalytics()
        assert(v==F.Util.tileMoney(0),v)
        """)

    def test_expected_tooltips_explain_loss_and_keep_the_overview_link(self):
        run(RESET + """
        d.profit,d.risk,d.ev=1000,100,1000
        D.otherEstimate=function() return {sure=.03,perDay=.05,n=4,peers=true} end
        local function check(target)
            tooltipLines={}
            target.scripts.OnEnter(target)
            local note=table.concat(tooltipLines," ")
            assert(note:find("deposit × chance of no sale",1,true),note)
            assert(note:find("lost deposits can outweigh",1,true),note)
            assert(note:find("similar items • 1",1,true),note)
            assert(note:find(UI.signed(-67),1,true),note)
            target.scripts.OnLeave(target)
        end
        UI.show('deals:median')
        check(UI.kpis.tiles[4])
        UI.show('analytics')
        local target=UI.analyticsKpis.tiles[4].target
        check(target)
        target:Click()
        assert(UI.section=='deals' and UI.filter=='all')
        F.Locale.apply('uk')
        UI.show('deals:median')
        local tile=UI.kpis.tiles[4]
        tooltipLines={}
        tile.scripts.OnEnter(tile)
        local note=table.concat(tooltipLines," ")
        assert(note:find("втрати застав",1,true) and note:find("схожими предметами",1,true),note)
        """)

    def test_expected_breakdown_excludes_reviews_and_distinguishes_vendor_offers(self):
        run(BASE + """
        local vendor={mode='vendor',profit=42,offer={profit=90}}
        local list={vendor,{mode='flip',ev=-67,profit=1000},{mode='flip',strategy='median'},
            {mode='vendor',profit=400,review=true}}
        UI.show('analytics')
        F.Deals.list=list
        UI.analyticsTiles({profit=0})
        local tile=UI.analyticsKpis.tiles[4]
        assert(tile.value:GetText()==F.Util.tileMoney(42))
        assert(UI.dealTotals(list,now,false).expected==-25)
        assert(tile.note:find('2 of 3',1,true) and tile.note:find('without an estimate',1,true),tile.note)
        assert(tile.note:find(UI.signed(42),1,true) and tile.note:find(UI.signed(-67),1,true),tile.note)
        local totals=UI.dealTotals({vendor},now,true)
        local note=UI.expectedNote(totals)
        assert(totals.expected==90 and note:find('No auction deposit',1,true),note)
        assert(not note:find('Resale',1,true))
        """)

    def test_direct_lot_probability_preserves_full_quantity_risk(self):
        run(BASE + """
        local d=assert(judge(history(8)))
        d.key='c:10'
        assert(d.qty>1 and d.ev)
        assert(UI.dealExpected(d,now)==d.ev)
        """)


class GearEstimateTests(unittest.TestCase):
    def test_budgeted_gear_work_never_publishes_an_incomplete_median(self):
        run(BASE + """
        local h=market.history
        for i=1,40 do h['g:500:sample '..i]={scan={market=i}} end
        local count,t=0,0
        M.saleability=function(_,p) return {known=true,perDay=p} end
        M.confidence=function(_,p) count=count+1 return p/100 end
        debugprofilestop=function() t=t+3 return t end
        assert(not D.siblingEstimate('g:500:new',now))
        assert(count>0 and count<40)
        assert(not D.peerEstimate(20,now))
        for _=1,4 do D.step() end
        local e=assert(D.siblingEstimate('g:500:new',now))
        assert(count==40 and e.n==40 and e.perDay==20.5 and e.sure==.2)
        local p=assert(D.peerEstimate(16,now))
        assert(p.n==25 and p.perDay==20 and p.sure==.2 and count==40)
        F.Scan.last={at=now+1}
        h['g:500:sample 41']={scan={market=41}}
        assert(not D.siblingEstimate('g:500:new',now+1))
        for _=1,4 do D.step() end
        assert(D.siblingEstimate('g:500:new',now+1).n==41)
        """)


if __name__ == '__main__':
    unittest.main()
