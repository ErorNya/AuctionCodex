"""One FF3 import, one observation per slot. The reference factors also run in the site's JS tests."""
import unittest

from test_addon import run


FIXTURE = """
local F, UI = ForeverFlip, ForeverFlip.UI
local M,S,scope=F.Market,F.Share,F.Engine.scope()
now=1705878000 -- 21 January 2024, 23:00 UTC
date=function(fmt, at) return os.date("!"..fmt:gsub("^!", ""),at) end
local function pack(dayPattern, hourly, revision, count, skip)
    local days, hours = {}, {}
    for age=0,(count or 14) do
        local v = (dayPattern or {100,90,110,100,100,100,100})[(-age)%7+1] * 100
        days[#days+1] = {o=age, min=v, m=v, n=2, s=0}
    end
    for age=0,23 do
        if not skip or not skip(age) then
            local v=(hourly or {80,100,120,100})[math.floor((23-age)/6)+1] * 100
            hours[#hours+1]=S.enc(age)..'.'..S.enc(v)
        end
    end
    local scan = S.encode({scope=scope,at=now,history=true,
        items={{key='c:10',m=10000,min=10000,n=2,days=days}}})..'//'..table.concat(hours,'/')
    ForeverFlipShared={scans={scan},official={[scope]=now},revisions={[scope]=revision or 'ab.01'}}
    F.db.settings.shareReceive=false
    assert(F.Raw.importCommunity()==1)
    return F.db.markets[scope].history['c:10']
end
local sameDay={100,100,100,100,100,100,100}
local sameHour={100,100,100,100}
"""


class SiteTiming(unittest.TestCase):
    def test_ff3_matches_site_for_fourteen_days_and_one_hourly_block(self):
        run(FIXTURE + """
        local h=pack()
        local result=M.timing(h,now)
        assert(result.ready and result.preliminary and result.model.hours==24 and result.model.dates==14)
        assert(result.low.w==2 and result.low.p==1 and result.high.w==3 and result.high.p==3)
        assert(math.abs(result.low.f-0.8843151922357858)<1e-10,result.low.f)
        assert(math.abs(result.high.f-1.1191267080140326)<1e-10,result.high.f)
        assert(F.Raw.importCommunity()==0)
        assert(M.timing(h,now).spread==result.spread)
        assert(not h.t and not h.scan and not h.hr and not h.mo)
        assert(not M.timing(h,now+86400).ready)
        assert(M.postTime(h,now).part==3 and UI.postTimeText(h,now):find('Site estimate'))
        """)

    def test_repeated_local_hour_wins_and_site_correction_replaces_previous_observation(self):
        run(FIXTURE + """
        local h=pack()
        local hour=math.floor(now/3600)
        for i=0,5 do h.hr=M.ringPut(h.hr,hour-i,6000,24) end
        local r=M.timing(h,now)
        assert(r.low.p==4 and r.model.pn[4]==6 and r.model.hours==24)
        assert(pack(nil,{120,100,80,100},'ac.01')==h)
        local changed=M.timing(h,now)
        assert(changed.high.p==1 and changed.low.p==4 and changed.model.hours==24)
        local original={w={1,1,1.3,1},wn={2,2,2,2},p={1,1.2,0.8},pn={2,2,2}}
        h.t=original
        local mine=M.timing(h,now)
        assert(mine.ready and not mine.preliminary and mine.high.p==2 and h.t==original)
        """)

    def test_missing_periods_never_filled_from_a_day_or_another_house(self):
        run(FIXTURE + """
        local h=pack(nil,nil,'a.1',14,function(i) return i >= 12 end)
        assert(not M.timing(h,now).ready and not M.postTime(h,now))
        local sparse=pack(nil,nil,'b.1',14,function(i) return i >= 13 end)
        assert(not M.timing(sparse,now).ready)
        assert(not M.timing({siteHours=h.siteHours},now).ready)
        assert(not M.timing({days=h.days},now).ready)
        assert(not M.timing(F.Data.market(F.db,scope..'more').history['c:10'],now).ready)
        """)

    def test_flat_axis_is_omitted_and_isolated_spikes_are_not_a_buying_signal(self):
        run(FIXTURE + """
        local h=pack(sameDay,sameHour)
        h.siteHours=M.ringPut(h.siteHours,math.floor(now/3600),1000000000,24)
        assert(M.timing(h,now).flat and not M.postTime(h,now))
        UI.previewMarket(UI.dealInsight,'c:10',nil,true)
        assert(UI.dealInsight.metrics[1]:GetText()=='No clear pattern')
        h=pack(sameDay,nil,'b.1')
        local r=M.timing(h,now)
        assert(r.ready and not r.low.w and r.low.p==1 and UI.slotName(r.low)=='~12 AM - 6 AM')
        assert(UI.postTimeText(h,now):find('12 PM - 6 PM',1,true))
        h=pack(nil,sameHour,'c.1')
        r=M.timing(h,now)
        assert(r.ready and not r.low.p and r.low.w==2 and UI.slotName(r.low)=='~Any time')
        assert(UI.postTimeText(h,now):find('Any time',1,true))
        UI.dealChartView='sell'
        UI.dealInsight.spark.GetWidth=function() return 300 end
        UI.dealInsight.spark.GetHeight=function() return 70 end
        UI.previewMarket(UI.dealInsight,'c:10',nil,true)
        assert(not UI.dealInsight.empty:IsShown())
        """)

    def test_all_insights_use_original_item_history_and_reset_when_selection_changes(self):
        run(FIXTURE + """
        pack()
        for _,v in ipairs(UI.insights) do
            v.spark.GetWidth=function() return 300 end
            v.spark.GetHeight=function() return 70 end
            UI.previewMarket(v,'c:10',nil,true)
            for _,mode in ipairs({'buy','sell'}) do
                UI.dealChartView=mode
                v.paintView()
                assert(v.metrics[1]:GetText()=='~12 AM - 6 AM',v.metrics[1]:GetText())
                assert(v.metrics[2]:GetText()=='~12 PM - 6 PM',v.metrics[2]:GetText())
                assert(v.source:GetText():find('7/7 days',1,true) and not v.empty:IsShown())
            end
            UI.previewMarket(v,nil)
            assert(not v.timing and v.empty:IsShown())
        end
        """)

    def test_hourly_gaps_and_observed_extremes_on_all_cards_and_ranges(self):
        run(FIXTURE + """
        pack(nil,nil,'a.2',29,function(i) return i==9 end)
        for _,v in ipairs(UI.insights) do
            v.spark.GetWidth=function() return 390 end
            v.spark.GetHeight=function() return 70 end
            UI.previewMarket(v,'c:10',nil,true)
        end
        local main=UI.dealInsight
        for tab=2,3 do
            main.tabs[tab]:Click()
            for i,n in ipairs({24,7,30}) do
                main.ranges[i]:Click()
                for _,v in ipairs(UI.insights) do
                    assert(v.slotCount==n and v.ranges[i]:IsShown() and not v.empty:IsShown())
                    if n==24 then
                        assert(#v.drawn==23 and not v.slots[v.slotStart+14] and v.unit==3600)
                        assert(v.extreme.d==v.slotStart+(tab==2 and 5 or 17))
                        assert(v.extreme.v==(tab==2 and 8000 or 12000))
                    else
                        assert(#v.drawn==n and v.unit==86400)
                        assert(v.extreme.v==(tab==2 and 9000 or 11000))
                    end
                end
            end
        end
        main.tabs[1]:Click()
        assert(not main.slots and not main.extreme and #main.drawn==30 and main.dot:IsShown())
        """)

    def test_flat_sparse_and_expired_site_hours_do_not_claim_a_forecast(self):
        run(FIXTURE + """
        local h=pack(nil,nil,'a.1',14,function(i) return i>=4 end)
        local r=M.timing(h,now)
        assert(not r.ready and r.model.dates==14 and r.model.hours==4)
        local later=now+86400
        for i=0,23 do h.hr=M.ringPut(h.hr,math.floor(later/3600)-i,10000+i*500,24) end
        assert(not M.timing(h,later).preliminary)
        h.t={w={1,1,1,1},wn={1,1,1,1},p={1,1,1},pn={2,2,2}}
        assert(M.timing(h,now).flat and UI.postTimeText(h,now):find("No clear pattern"))
        """)

    def test_weekdays_stay_utc_but_hourly_observations_follow_the_client_clock(self):
        run(FIXTURE + """
        local h=pack()
        date=function(fmt,at) return os.date("!"..fmt,at+21600) end
        local r=M.timing(h,now)
        assert(r.low.w==2 and r.low.p==2 and r.high.w==3 and r.high.p==4)
        """)
