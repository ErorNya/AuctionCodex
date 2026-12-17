"""Both themes use the same observations, source priority and gap boundaries."""
import unittest

from test_addon import run


BASE = """
local F, M = ForeverFlip, ForeverFlip.Market
local key, day = "c:2589", 20100
local hour = day * 24 + 6
local now = hour * 3600
"""


class SharedHistoryTests(unittest.TestCase):
    def test_external_lows_only_fill_missing_days(self):
        run(BASE + """
        local h = {days={}, sharedDays=M.ringPut(nil,day-1,900,30), mo=M.ringPut(nil,day,700,30)}
        for i=2,0,-1 do
            table.insert(h.days,{d=day-i,m=10+i,min=10+i,auctionator=true})
        end
        local p=M.rangePrices(h,now,"month")
        assert(#p==3 and p[1].auctionator and p[1].v==12 and p[2].v==900 and p[3].v==700)
        local days,slots=F.historyBuckets(key,h,{},now,"month")
        assert(slots[day-2].min==12 and not slots[day-2].m)
        assert(not slots[day-1].min and slots[day-1].m==900)
        local s=M.priceSeries(days,{},now,30,86400)
        assert(#s.usual==2 and #s.auctionator==1 and #s.cheap==0)
        local text=F.observedTimes(s)
        assert(not text:find("Auctionator") and text:find("Best time to buy"))
        assert(h.days[3].m==10 and h.days[3].auctionator)
        """)

    def test_display_copy_gets_the_verified_quote_and_older_own_scan(self):
        run(BASE + """
        local market=F.Data.market(F.db,F.Engine.scope())
        local h={shared={from="community",at=now,m=420}}
        market.history[key],market.siteAt=h,now
        local copy={days={}}
        local days=F.historyBuckets(key,copy,{},now,"hours",h)
        assert(#days==1 and days[1].m==420)
        assert(#F.historyBuckets("c:99",copy,{},now,"hours",h)==0)
        h.scan={at=now,market=630}
        days=F.historyBuckets(key,copy,{},now,"hours",h)
        assert(days[1].m==630 and not days[1].site)
        h.scan.recovered=true
        days=F.historyBuckets(key,copy,{},now,"hours",h)
        assert(days[1].m==420)
        assert(not copy.shared and not h.siteHours)
        """)

    def test_midnight_and_hour_boundaries_never_connect_across_a_gap(self):
        run(BASE + """
        for _,unit in ipairs({3600,86400}) do
            local slot=math.floor(now/unit)
            local endAt=slot*unit
            local s=M.priceSeries({{d=slot-2,m=100},{d=slot,m=200},{d=slot+1,m=500}}, {},endAt,7,unit)
            assert(#s.usual==2 and s.high==200 and s.unit==unit)
            local dots=0
            F.historyCurve({},s,function(t) return (t-s.from)/unit*40 end,function(v) return v end,
                function() dots=dots+1 end)
            assert(dots==2, "a missing bucket must not be interpolated")
        end
        """)

    def test_curve_between_observations_stays_within_their_bounds(self):
        run(BASE + """
        local values={120,400,410,70,70,180}
        local days={}
        for i,v in ipairs(values) do days[i]={d=hour-7+i,m=v} end
        local s=M.priceSeries(days,{},now,24,3600)
        local n=0
        F.historyCurve({},s,function(t) return 50*(t-s.usual[1].t)/3600 end,function(v) return v end,
            function(_,x,y,w)
                if w==2 then
                    local i=math.floor(x/50)+1
                    assert(y>=math.min(values[i],values[i+1]) and y<=math.max(values[i],values[i+1]))
                    n=n+1
                end
            end)
        assert(n>100)
        """)
