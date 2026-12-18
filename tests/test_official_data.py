"""Blizzard's data from the ForeverFlip_Official addon: its sales, and Between houses without a scan."""

import unittest

from test_addon import SETUP, run

BASE = SETUP + '''local F, R, A = ForeverFlip, ForeverFlip.Raw, ForeverFlip.Advisor
local home, neutral = F.Engine.realm() .. '-Alliance', F.Engine.realm() .. '-Neutral'
'''


class OfficialDataTests(unittest.TestCase):
    def test_upgrading_a_seven_day_cached_scan_reads_the_full_history_once(self):
        run(BASE + '''for _,revision in ipairs({"ab", "ab.01"}) do
            F.db.markets = {}
            local m=F.Data.market(F.db,home)
            m.history["c:10"]={}
            m.siteRevision, m.siteAt="ab", now
            F.db.sharedSeen={[home.."@"..now]=now}
            local text="FF3|"..home.."|"..F.Share.enc(now).."|c:10,a,9,1,t.8.9.1.0//0.a/n.b"
            ForeverFlipShared={scans={text},official={[home]=now},revisions={[home]=revision}}
            assert(R.importCommunity()==1 and R.importCommunity()==0)
            local h=m.history["c:10"]
            local month=F.Market.rangePrices(h,now,"month")
            local hours=F.Market.rangePrices(h,now,"hours")
            assert(month[1].d==math.floor(now/86400)-29 and month[1].v==9)
            assert(hours[1].d==math.floor(now/3600)-23 and hours[1].v==11)
        end''')

    def test_large_site_spikes_reach_the_chart_without_changing_trading_prices(self):
        run(BASE + '''F.db.markets = {}
        local h={scan={at=now-60,market=20}}
        F.Data.market(F.db,home).history["c:10"]=h
        local text="FF3|"..home.."|"..F.Share.enc(now).."|c:10,rs,2,4,1.3.zi.4.0"
        ForeverFlipShared={scans={text},official={[home]=now},revisions={[home]="ab.01"}}
        assert(R.importCommunity()==1)
        assert(not h.shared and not h.days and F.Market.usual(h)==20)
        local week=F.Market.rangePrices(h,now,"week")
        assert(#week==2 and week[1].v==1278 and week[2].v==1000)
        assert(F.Market.rangePrices(h,now,"hours")[1].v==1000)
        ''')

    def test_hourly_tail_without_days_and_new_revisions_fill_gaps_around_local_prices(self):
        run(BASE + '''F.db.markets = {}
        F.db.settings.shareReceive=false
        local M,S=F.Market,F.Share
        local hour,today = math.floor(now / 3600),math.floor(now / 86400)
        F.Scan.last={scope=home,at=now}
        S.hold(home,now)
        local h={days={{d=today,m=123,lm=123}},hr=M.ringPut(nil,hour-2,130,24)}
        F.Data.market(F.db,home).history["c:10"]=h
        local function update(n)
            local text="FF3|"..home.."|"..S.enc(now).."|c:10,"..S.enc(n)..",9,2,//2.a/3."..S.enc(n-1)
            ForeverFlipShared={scans={text},official={[home]=now},revisions={[home]=tostring(n)}}
            assert(R.importCommunity()==1 and R.importCommunity()==0)
        end
        update(120)
        update(140)
        local q=R.siteQuote(home,"c:10",h,now)
        local points=M.rangePrices(h,now,"hours",q)
        assert(#points==3 and points[1].d==hour-3 and points[1].v==139)
        assert(points[2].v==130 and not points[2].site and points[3].v==140)
        assert(h.days[1].cm==140 and M.rangePrices(h,now,"week",q)[1].v==123)
        ''')

    def test_imported_hours_accumulate_without_replacing_local_points_or_counting_reloads(self):
        run(BASE + '''F.db.markets = {}
        F.db.settings.shareReceive=false
        local M, S = F.Market, F.Share
        local hour = math.floor(now / 3600)
        local function update(slot, price)
            local stamp=slot*3600
            local text="FF3|"..home.."|"..S.enc(stamp).."|c:10,"..S.enc(price)..",9,2,"
            ForeverFlipShared={scans={text},official={[home]=stamp},revisions={[home]=tostring(price)}}
            assert(R.importCommunity()==1)
            assert(R.importCommunity()==0)
        end
        update(hour-25,100)
        update(hour-4,120)
        local h=F.db.markets[home].history["c:10"]
        assert(not h.siteHours)
        update(hour-3,130)
        update(hour-3,135)
        update(hour,140)
        local q=R.siteQuote(home,"c:10",h,now)
        local points=M.rangePrices(h,now,"hours",q)
        assert(#points==3 and points[1].v==120 and points[2].v==135 and points[3].v==140)
        assert(points[2].d==hour-3 and points[3].d==hour)
        assert(not h.scan and not h.hr and not h.mo)
        h.hr=M.ringPut(nil,hour-3,150,M.HOURS_KEPT)
        points=M.rangePrices(h,now,"hours",q)
        assert(#points==3 and points[2].v==150 and not points[2].site and points[1].site)
        assert(#M.rangePrices(h,now+86400,"hours",q)==0)
        ''')

    def test_daily_site_history_keeps_a_month_without_expanding_the_trading_window(self):
        run(BASE + '''F.db.markets = {}
        F.db.settings.shareReceive=false
        local M,S=F.Market,F.Share
        local initial=math.floor(now/86400)*86400
        for day=0,34 do
            now=initial+day*86400
            local text="FF3|"..home.."|"..S.enc(now).."|c:10,"..S.enc(100+day)..",9,2,"
            ForeverFlipShared={scans={text},official={[home]=now},revisions={[home]=tostring(day)}}
            assert(R.importCommunity()==1)
        end
        local h=F.db.markets[home].history["c:10"]
        local month=M.rangePrices(h,now,"month")
        assert(#month==30 and month[1].v==105 and month[30].v==134)
        assert(#M.rangePrices(h,now,"week")==7)
        assert(#h.days==F.Scan.DAYS and not h.scan and not h.hr and not h.mo)
        local with=M.marketReference(h,now)
        local without=M.marketReference({days=h.days},now)
        assert(with.combined.n==14 and with.combined.median==without.combined.median)
        h.mo=M.ringPut(nil,month[1].d,200,M.MONTH_KEPT)
        assert(M.rangePrices(h,now,"month")[1].v==200)
        assert(#M.rangePrices(h,now+30*86400,"month")==0)
        ''')

    def test_a_day_of_sales_replaces_what_the_scans_tell(self):
        run(BASE + '''local history = { ['c:10'] = { community = { s = 99, h = 3 } }, ['i:20'] = {},
            ['g:30:#0'] = { community = { s = 1, h = 3 } } }
        R.officialSales(history, 'c:10,u,6o;i:20,2,a;junk')
        assert(history['c:10'].community.s == 30 and history['c:10'].community.h == 24)
        assert(history['i:20'].community.s == 2 and history['i:20'].community.h == 1)
        assert(history['g:30:#0'].community == nil, 'not seen selling in the official day')''')

    def test_the_login_import_keeps_the_official_sales(self):
        run(BASE + '''F.db.markets = {}
        F.db.settings.shareReceive = true
        local S = F.Share
        local text = 'FF1|' .. home .. '|' .. S.enc(now - 600) .. '|c:10,2s,2s,5'
        ForeverFlipShared = { generated = now, scans = { text }, sales = { [home] = 'c:10,u,6o' } }
        assert(R.importCommunity() == 1)
        local c = F.db.markets[home].history['c:10'].community
        assert(c and c.s == 30 and c.h == 24, 'one scan makes no pair: the official figure must stand')''')

    def test_site_prices_are_independent_of_guild_sharing_and_revisions_are_idempotent(self):
        run(BASE + '''F.db.markets = {}
        F.db.settings.shareReceive = false
        local at, S = now - 60, F.Share
        local function scan(n)
            return "FF3|" .. home .. "|" .. S.enc(at) .. "|c:10," .. S.enc(n) .. ",2s,5,"
        end
        ForeverFlipShared = { scans={scan(150), "FF1|" .. home .. "|" .. S.enc(at+1) .. "|c:11,2s,2s,9"},
            official={[home]=at}, sales={[home]="c:10,8,6o"}, revisions={[home]="first"} }
        assert(R.importCommunity()==1)
        local m=F.db.markets[home]
        local h=m.history['c:10']
        assert(not m.history['c:11'] and h.shared.m==150 and not h.scan and not F.Deals.get('c:10'))
        assert(F.Deals.rateOf('c:10',h,150,now,1).perDay==4)
        assert(F.Deals.sureAt('c:10',150,1,now)==nil)
        S.decodeSome=function() error('unchanged site pack decoded twice') end
        assert(R.importCommunity()==0)''')

    def test_site_correction_with_the_same_time_never_overrides_a_newer_local_scan(self):
        run(BASE + '''local at=now-60
        local function update(n)
            local text = "FF3|"..home.."|"..F.Share.enc(at).."|c:10,"..F.Share.enc(n)..",2s,5,"
            ForeverFlipShared = {scans={text}, official={[home]=at}, revisions={[home]=tostring(n)}}
            assert(R.importCommunity()==1)
        end
        update(120)
        local h=F.db.markets[home].history["c:10"]
        h.scan={market=200,at=now}
        update(140)
        assert(h.shared.m==140 and F.Market.usual(h)==200)
        assert(F.Market.rangePrices(h,now,"month")[1].v==140)
        assert(R.importCommunity()==0)''')

    def test_sales_revision_refreshes_without_reloading_unchanged_quotes(self):
        run(BASE + '''F.db.markets = {}
        F.db.settings.shareReceive=false
        local at=now-60
        local text="FF3|"..home.."|"..F.Share.enc(at).."|c:10,a,9,2,"
        ForeverFlipShared={scans={text}, official={[home]=at}, revisions={[home]="ab.01"},
            sales={[home]="c:10,8,6o"}}
        assert(R.importCommunity()==1)
        local h=F.db.markets[home].history["c:10"]
        local first=h.community
        F.Share.decodeBegin=function() error("unchanged prices parsed twice") end
        assert(R.importCommunity()==0 and h.community==first)
        ForeverFlipShared.revisions[home]="ab.02"
        ForeverFlipShared.sales[home]="c:10,a,6o"
        assert(R.importCommunity()==0 and h.community.s==10 and h.shared.m==10)
        ForeverFlipShared.revisions[home]="ab.03"
        ForeverFlipShared.sales[home]=""
        assert(R.importCommunity()==0 and h.community==nil)
        ''')

    def test_restoring_an_older_file_keeps_newer_prices_and_sales_in_each_house(self):
        run(BASE + '''F.db.markets = {}
        F.db.settings.shareReceive=false
        local function load(scope, at, sold)
            local text = "FF3|"..scope.."|"..F.Share.enc(at).."|c:10,"..sold..",2,3,"
            ForeverFlipShared={scans={text}, official={[scope]=at}, revisions={[scope]=sold..".02"},
                sales={[scope]="c:10,"..sold..",6o"}}
            return R.importCommunity()
        end
        F.db.sharedSeen={invalid="yesterday",[home.."@"..(now-60)]="broken"}
        assert(load(home, now-60, "8")==1)
        assert(load(neutral, now-120, "7")==1)
        assert(load(home, now-120, "5")==0)
        local m=F.db.markets[home]
        assert(m.siteAt==now-60 and R.official(home)==now-60 and m.siteSalesRevision=="8.02")
        assert(m.history["c:10"].community.s==8 and m.history["c:10"].shared.m==8)
        assert(F.db.markets[neutral].history["c:10"].community.s==7)
        assert(not F.db.sharedSeen.invalid)
        assert(load(home, now-60, "9")==1 and m.history["c:10"].community.s==9)''')

    def test_expired_or_future_site_sales_cannot_replace_the_players_estimate(self):
        run(BASE + '''local m=F.Data.market(F.db,home)
        m.history["c:10"]={community={s=3,h=4}}
        for _,at in ipairs({now-8*86400,now+601}) do
            local text="FF1|"..home.."|"..F.Share.enc(at).."|c:10,2s,2s,5"
            ForeverFlipShared={scans={text},official={[home]=at},sales={[home]="c:10,8,6o"}}
            assert(R.importCommunity()==0 and R.official(home)==nil)
            assert(m.history["c:10"].community.s==3 and not m.syncScanAt)
        end''')

    def test_hardcore_import_is_local_to_the_appropriate_region_and_side(self):
        run(BASE + '''F.Engine.hardcore=function() return true end
        F.Engine.realmName=function() return "EU Normal" end
        local s="EU Hardcore-Horde"
        local us="US Hardcore-Horde"
        local function scan(scope)
            return "FF1|"..scope.."|"..F.Share.enc(now).."|c:10,2s,2s,5"
        end
        ForeverFlipShared={scans={scan(s),scan(us)}, official={[s]=now,[us]=now}, sales={[s]="c:10,8,6o"}}
        assert(R.importCommunity()==1)
        local scope="EU Normal (HC)-Horde"
        assert(F.db.markets[scope].history["c:10"].community.s==8)
        assert(not F.db.markets[us] and R.official(scope)==now)
        ForeverFlipPlans={plans={{scope=s,id=1,items={{item=10,quantity=2,max=100}}}}}
        assert(F.Plans.find("c:10",scope) and not F.Plans.find("c:10","EU Normal-Horde"))''')

    def test_between_houses_uses_a_house_never_scanned(self):
        run(BASE + '''F.db.markets = {}
        local from, to = F.Data.market(F.db, neutral), F.Data.market(F.db, home)
        from.history['c:10'] = { shared = { at = now - 600, m = 120, min = 100, n = 50 } }
        to.history['c:10'] = { shared = { at = now - 600, m = 1000, min = 900, n = 3 },
            community = { s = 40, h = 20 } }
        for key, c in pairs({ ['c:11'] = { s = 40, h = 2 }, ['c:12'] = { s = 2, h = 20 }, ['g:13:#0'] = { s = 40, h = 20 } }) do
            from.history[key] = { shared = { at = now - 600, m = 120, min = 100, n = 50 } }
            to.history[key] = { shared = { at = now - 600, m = 1000, min = 900, n = 3 }, community = c }
        end
        from.syncScanAt = now - 600
        local row
        for _, r in ipairs(A.compareHouses()) do
            if r.from == neutral and r.to == home then row = r end
        end
        assert(row, 'a trip from Blizzard data alone')
        assert(row.key == 'c:10')
        for _, r in ipairs(A.compareHouses()) do
            assert(r.key == 'c:10', 'too little watched, too little sold, or gear: ' .. r.key)
        end
        assert(row.buy == 100 and row.fresh and row.listed == 3 and row.perDay > 1)
        assert(F.Transfer.scannedAt(neutral) == now - 600)''')

    def test_sure_reads_the_sites_sales_when_no_scan_pair_measured_the_item(self):
        run(BASE + '''F.db.markets = {}
        local m = F.Data.market(F.db, F.Engine.scope())
        m.history['c:10'] = { scan = { at = now - 60, market = 100 }, community = { s = 400, h = 20 } }
        m.history['c:11'] = { scan = { at = now - 60, market = 100 } }
        local sure, approx = F.Deals.sureOf('c:10', 100, 1, now)
        assert(approx and sure and sure > 0.3 and sure <= F.Market.RATE_SURE_MAX, tostring(sure))
        assert(F.Deals.sureOf('c:11', 100, 1, now) == nil, 'no site rate, no Sure')
        -- Far above the usual price the site's units count less, and Sure falls.
        local dear = F.Deals.sureOf('c:10', 100000, 1, now)
        assert(dear and dear < sure, tostring(dear))
        -- With the item's own sales measured, the site's rate is only their prior.
        local quiet = { pairs = 1, hours = 2, at = now - 60, sure = 0, lots = 0, log = {} }
        local h = { scan = { at = now - 60, market = 100 }, sales = quiet }
        local alone = F.Market.confidence(h, 100, 1, now)
        local helped = F.Market.confidence(h, 100, 1, now, 1, nil, nil, 20)
        assert(helped > alone, tostring(alone) .. ' ' .. tostring(helped))''')

    def test_the_source_is_named_blizzard(self):
        run(BASE + '''assert(R.official(home) == nil)
        ForeverFlipShared = { official = { [home] = now - 60 }, scans = {} }
        assert(R.official(home) == now - 60)''')


if __name__ == "__main__":
    unittest.main()
