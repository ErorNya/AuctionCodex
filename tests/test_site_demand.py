"""Site observations and local lot counts describe one market, even after a replay."""

import unittest

from test_addon import SETUP, run
from test_lot_sales import SCANS


DAY = SCANS + '''
local D, S, scope = F.Data, F.Share, F.Engine.scope()
local market = D.market(F.db,scope)
local h, day = market.history['c:10'], math.floor(now / 86400)
local function site(sold)
    S.mergeDay(h,day,{m=130,min=20,n=880,s=sold},false,true)
end
local function buy(n)
    auctions[1].count=auctions[1].count-n
    auctions[1].buyout=60*auctions[1].count
    scan()
end
local function exported()
    for _,it in ipairs(S.snapshot().items) do
        if it.key=='c:10' then return it end
    end
end
'''


class SharedDaySales(unittest.TestCase):
    def test_import_between_local_scans_never_adds_the_same_sales_twice(self):
        run(DAY + '''
        site(3)
        buy(2)
        local d=h.days[#h.days]
        assert(d.s==3, d.s)
        assert(exported().days[1].s==2)
        site(3)
        buy(2)
        assert(d.s==4 and exported().days[1].s==4)
        site(3)
        assert(d.s==4)
        ''')

    def test_local_then_site_then_rebuild_and_rollback_preserve_both_sources(self):
        run(DAY + '''
        buy(2)
        site(3)
        local d=h.days[#h.days]
        assert(d.s==3 and exported().days[1].s==2)
        D.commitStats(market,{['c:10']={sales={},daySold={[day]=1}}},now)
        assert(d.s==3 and exported().days[1].s==1)
        assert(D.rollbackStats(market))
        assert(d.s==3 and exported().days[1].s==2)
        buy(2)
        assert(d.s==4)
        D.commitStats(market,{['c:10']={sales={},daySold={[day]=1}}},now)
        assert(d.s==3 and exported().days[1].s==1)
        assert(D.rollbackStats(market))
        assert(d.s==4 and exported().days[1].s==4)
        ''')

    def test_sharing_keeps_site_only_rows_and_mixed_prices_out_of_the_players_scan(self):
        run(DAY + '''
        site(3)
        local foreign={}
        market.history['i:777']=foreign
        S.mergeDay(foreign,day,{m=888,min=2,n=999,s=122},false,true)
        S.mergeDay(h,day-1,{m=120,min=10,n=500,s=4},false,true)
        local d=h.days[#h.days]
        assert(d.min==20 and d.lmin==60 and d.cm==130)
        local function check(snap)
            local found=false
            for _,it in ipairs(snap.items) do
                assert(it.key~='i:777')
                if it.key=='c:10' then
                    found=true
                    assert(it.min==60 and #it.days==1)
                    local mine=it.days[1]
                    assert(mine.min==60 and mine.m==d.lm and mine.n==h.units)
                    assert((mine.s or 0)==0)
                end
            end
            assert(found)
        end
        check(S.snapshot())
        check(S.decode(S.build(true).text))
        ''')

    def test_legacy_mixed_day_never_reexports_ambiguous_units(self):
        run(DAY + '''
        local d=h.days[#h.days]
        d.s,d.cm=10,100
        buy(2)
        assert(d.s==10 and exported().days[1].s==2)
        ''')

    def test_mixed_counts_survive_a_reload_and_clear_with_the_old_sales_model(self):
        run(DAY + '''
        site(3)
        buy(2)
        local db=D.open(F.db)
        local days=db.markets[scope].history['c:10'].days
        local d=days[#days]
        local mine, shared=D.daySales(d)
        assert(mine==2 and shared==3)
        D.addDaySales(d,2)
        assert(d.s==4 and exported().days[1].s==4)
        db.salesModel=D.SALES_MODEL-1
        D.cleanSales(db)
        assert(not d.s and not d.ls and not d.cs and d.lm and d.cm)
        ''')

    def test_old_backups_restore_ambiguous_daily_totals_as_external(self):
        run(DAY + '''
        site(3)
        market.statsBackup={items={['c:10']={s={day,9}}}}
        assert(D.rollbackStats(market))
        local d=h.days[#h.days]
        assert(d.s==9 and not exported().days[1].s)
        D.addDaySales(d,2)
        assert(d.s==9 and exported().days[1].s==2)
        ''')


SITE = SETUP + '''
local F, UI = ForeverFlip, ForeverFlip.UI
local D, M, S, scope = F.Deals, F.Market, F.Share, F.Engine.scope()
local key, at = 'c:10', now-60
local text = 'FF3|'..scope..'|'..S.enc(at)..'|c:10,2s,28,5,'
ForeverFlipShared={scans={text}, official={[scope]=at}, revisions={[scope]='ab.01'},
    sales={[scope]='c:10,8,6o'}}
assert(F.Raw.importCommunity()==1)
local market=F.db.markets[scope]
local h=market.history[key]
'''


class SiteDemand(unittest.TestCase):
    def test_tooltip_and_sell_use_the_same_source_and_explain_the_uncertainty(self):
        run(SITE + '''
        tooltipLines={}
        GameTooltip.itemLink=link(10)
        for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
        local tip=table.concat(tooltipLines, ' | ')
        assert(tip:find('shared by Site',1,true),tip)
        assert(tip:find('Estimated sales / day',1,true) and tip:find(UI.siteDemandNote(),1,true),tip)
        F.db.settings.autoScan=false
        F.db.settings.autoVerify=false
        putBag(0,1,10,2)
        F.AH.invalidateBags()
        UI.show('sell:sale')
        UI.selectSell(F.AH.bagItems()[1])
        assert(UI.sellSelected and UI.sellSelected.key==key)
        UI.refreshSell()
        UI.sellPrice:SetText('2s')
        UI.refreshSell()
        local text=UI.sellBox.full()
        assert(text:find(UI.siteDemandNote(),1,true),text)
        assert(text:find(UI.C.warn..'~2.0|r',1,true),text)
        assert(UI.sellInsight.metrics[3]:GetText()=='~1.0 d',UI.sellInsight.metrics[3]:GetText())
        ''')

    def test_stale_site_demand_is_muted_and_never_blends_into_a_fresh_local_sample(self):
        run(SITE + '''
        local later=at+4*3600
        local c=D.checkAt(key,100,2,nil,nil,0,later)
        local text=table.concat(UI.checkLines(c),' | ')
        assert(text:find(UI.C.dim..'~4.0|r',1,true) and text:find('Site (old data)',1,true),text)
        local v=UI.insights[1]
        UI.fillInsight(v,{key=key,qty=2},h,later)
        assert(v.siteDemand and v.siteDemand.stale)
        M.recordSales(h,{},900,later)
        local e=D.rateOf(key,h,100,later)
        assert(e.known and e.perDay==0 and not e.siteAt and not e.stale)
        UI.fillInsight(v,{key=key,qty=2},h,later)
        assert(not v.siteDemand and v.metrics[3]:GetText()=='—')
        ''')

    def test_blended_rate_shows_both_ages_and_keeps_the_older_age(self):
        run(SITE + '''
        local v=UI.insights[1]
        M.recordSales(h,{},900,now)
        UI.fillInsight(v,{key=key,qty=2},h,now)
        assert(v.siteDemand.age==60 and v.siteDemand.at==now and v.siteDemand.siteAt==at)
        local t=v.demandHit
        tooltipLines={}
        t.scripts.OnEnter(t)
        local tip=table.concat(tooltipLines,' | ')
        assert(tip:find('FF · just now',1,true) and tip:find('Site · 1 min ago',1,true),tip)
        assert(tip:find(UI.siteDemandNote(),1,true),tip)
        t.scripts.OnLeave(t)
        ''')

    def test_rate_belongs_to_the_matching_house_key_and_snapshot(self):
        run(SITE + '''
        local e=D.rateOf(key,h,100,now)
        assert(e.known and e.perDay==4 and e.siteOnly and e.siteAt==at and e.age==60 and not e.stale)
        assert(D.rateOf(key,h,200,now).perDay==2)
        assert(not D.rateOf('c:11',h,100,now).known)
        assert(not D.rateOf(key,h,100,at-601).known)
        assert(not D.rateOf(key,h,100,at+S.MAX_AGE+1).known)
        local old=D.rateOf(key,h,100,at+4*3600)
        assert(old.stale and old.age==4*3600)
        market.siteAt=at-3600
        assert(not D.rateOf(key,h,100,now).known)
        market.siteAt=at
        F.Engine.scope=function() return 'Realm-Neutral' end
        assert(not D.rateOf(key,h,100,now).known)
        ''')

    def test_imported_volume_cannot_overwhelm_lot_evidence_or_raise_a_reliable_zero(self):
        run(SITE + '''
        h.community.s=1000000
        for i=1,8 do
            M.recordSales(h,{},900,now)
            local q=M.quality(h,100,now)
            local e=D.rateOf(key,h,100,now)
            assert(e.known and e.perDay<=q.perDayHigh, e.perDay)
            if q.reliable then
                assert(e.perDay==0 and not e.siteAt)
            else
                assert(e.siteAt==at and not e.siteOnly and UI.rateSource(e)=='FF + Site')
            end
        end
        assert(M.quality(h,100,now).reliable)
        assert(M.salePrice(h)==nil and not M.saleEvidence(h))
        ''')

    def test_check_history_and_cards_share_the_same_estimate_without_inventing_sales(self):
        run(SITE + '''
        local c=D.checkAt(key,100,2,nil,nil,0,now)
        assert(c.sale.perDay==4 and c.thin and not c.sure and not c.quality.reliable)
        assert(table.concat(UI.checkLines(c),' '):find('Site',1,true))
        UI.showHistory(key)
        local summary=UI.historyFrame.summary:GetText()
        assert(summary:find('4.0',1,true) and summary:find('Site',1,true),summary)
        assert(not summary:find('Usual -',1,true))
        for _,v in ipairs(UI.insights) do
            local original, label = v.setMetric
            v.setMetric=function(i,value,note)
                if i==3 then label=note end
                original(i,value,note)
            end
            UI.fillInsight(v,{key=key,qty=2,price=10},h,now)
            assert(v.metrics[3]:GetText()=='~12 h' and label=='Site',v.metrics[3]:GetText())
            UI.fillInsight(v,{key=key,qty=2,sellPrice=200},h,now)
            assert(v.metrics[3]:GetText()=='~1.0 d' and label=='Site')
            UI.fillInsight(v,{key=key,qty=2,perDay=2},h,now)
            assert(v.metrics[3]:GetText()=='~1.0 d' and not label)
            UI.fillInsight(v,{key=key,qty=2,vendor=true},h,now)
            assert(v.metrics[3]:GetText()=='at once' and label=='merchant')
            UI.fillInsight(v,nil,nil,now)
            assert(v.metrics[3]:GetText()=='—' and not label)
            v.setMetric=original
        end
        assert(not h.sales and not h.scan and not M.salePrice(h))
        ''')


if __name__ == '__main__':
    unittest.main()
