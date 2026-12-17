"""The Modern price history popup uses the chart's selected time range and source."""

import unittest

from test_addon import run
from test_auctionator import BASE, PRICES


class ModernHistoryTests(unittest.TestCase):
    def test_ranges_switch_observations_without_changing_the_reference(self):
        run(BASE + """
        local M,U=F.Market,F.Util
        local day,hour=math.floor(now/86400),math.floor(now/3600)
        local h={days={{d=day,min=79,s=7}},shared={from='community',at=now,m=100}}
        local market=F.Data.market(F.db,F.Engine.scope())
        market.siteAt,history['c:10']=now,h
        for i=29,0,-1 do h.sharedDays=M.ringPut(h.sharedDays,day-i,100+i,30) end
        for i=23,0,-1 do h.siteHours=M.ringPut(h.siteHours,hour-i,100+i,24) end
        h.hr=M.ringPut(nil,hour-2,85,24)
        h.mo=M.ringPut(nil,day,111,30)
        local original=h.sharedDays
        UI.showHistory('c:10',link(10))
        local w=UI.historyFrame
        local reference=w.reference:GetText()
        local function check(range,n,unit,low,high)
            assert(w.range==range and not w.ranges[range]:IsEnabled())
            assert(w.chart.series.unit==unit and #w.chart.series.usual==n)
            assert(w.timing:GetText():find('Observed low') and w.timing:GetText():find('Observed high'))
            assert(w.timing:GetText():find(U.exactMoney(low),1,true),w.timing:GetText())
            assert(w.timing:GetText():find(U.exactMoney(high),1,true),w.timing:GetText())
            assert(w.reference:GetText()==reference and w.link==link(10))
        end
        check('month',30,86400,101,129)
        assert(w.summary:GetText():find('units sold per day') and not w.summary:GetText():find('Sells at %-'))
        assert(#w.bars==30 and w.bars[30].price:IsShown() and w.bars[30].cheap:IsShown())
        assert(w.bars[30].sold:IsShown() and not w.bars[1].sold:IsShown())
        w.ranges.week:Click()
        check('week',7,86400,101,111)
        assert(w.bars[7].sold:IsShown() and not w.bars[8].price:IsShown())
        w.ranges.hours:Click()
        check('hours',24,3600,85,123)
        assert(w.summary:GetText():find('Hourly prices') and not w.summary:GetText():find('units sold per day'))
        assert(not w.bars[24].cheap:IsShown() and not w.bars[24].sold:IsShown())
        UI.hoverChart(w.chart,UI.CHART.width)
        assert(w.chart.cross:IsShown() and w.chart.read:GetText():find(date('%H:%M',hour*3600),1,true))
        UI.showHistory('c:20')
        assert(w.range=='hours' and w.chart.empty:IsShown() and w.timing:GetText()=='')
        assert(not w.chart.cross:IsShown() and w.chart.read:GetText()=='')
        assert(h.sharedDays==original and not h.days[1].m)
        checkErrors()
        """)

    def test_imported_lows_are_daily_only_and_never_fill_missing_hours(self):
        run(PRICES + """
        local key,M='c:10',F.Market
        UI.showHistory(key)
        local w=UI.historyFrame
        assert(w.timing:GetText():find('Auctionator') and w.chart.legend:GetText():find('Auctionator'))
        w.ranges.week:Click()
        assert(#w.chart.series.auctionator==7 and #w.chart.series.usual==0)
        UI.hoverChart(w.chart,UI.CHART.width)
        assert(w.chart.read:GetText():find('Auctionator'))
        w.ranges.hours:Click()
        assert(w.chart.empty:IsShown() and w.summary:GetText()=='' and w.timing:GetText()=='')
        assert(not w.chart.legend:GetText():find('Auctionator') and not history[key])
        local hour=math.floor(now/3600)
        local h={shared={from='community',at=now,m=385},siteHours=M.ringPut(nil,hour-3,328,24)}
        local market=F.Data.market(F.db,F.Engine.scope())
        history[key],market.siteAt=h,now
        UI.showHistory(key)
        assert(#w.chart.series.usual==2 and #w.chart.series.gaps>0 and not w.chart.series.auctionator)
        assert(w.bars[21].price:IsShown() and not w.bars[22].price:IsShown() and w.bars[24].price:IsShown())
        assert(w.chart.series.usual[2].v==385 and not h.days)
        w.ranges.month:Click()
        assert(#w.chart.series.auctionator==13 and #w.chart.series.usual==1)
        assert(w.timing:GetText():find('Only one price') and not w.timing:GetText():find('Auctionator'))
        checkErrors()
        """)
