"""Продажі відображаються в кількісному графіку Deals."""

import unittest

from test_addon import run


class SalesChartTests(unittest.TestCase):
    def test_mixed_days_and_hourly_sales_never_count_the_same_purchase_twice(self):
        run("""
        local F,M=ForeverFlip,ForeverFlip.Market
        local day=math.floor(now/86400)
        local h={days={{d=day-18,cm=100,lm=90,s=7,ls=4,cs=7},{d=day,lm=90,cm=100,s=4,ls=4,cs=3}},
            sales={log={now..':100:4:p','bad', (now+1)..':100:12:l'}},
            siteSoldHours=M.ringPut(nil,math.floor(now/3600),3,24)}
        M.trimDays(h,1)
        local mine=M.dailySales(h,now)
        local site=M.dailySales(h,now,nil,true)
        assert(mine.units==8 and site.units==10)
        local hours=M.salesPoints(h,now,'hours')
        assert(#hours==1 and hours[1].v==4 and not hours[1].site)
        local month=M.salesPoints(h,now,'month')
        assert(#month==2 and month[1].v==7 and month[1].site and month[2].v==4 and not month[2].site)
        """)

    def test_sales_points_group_log_entries_by_selected_time_slot(self):
        run("""
        local F,M=ForeverFlip,ForeverFlip.Market
        local day=math.floor(now/86400)*86400
        local h={sales={log={
            string.format('%d:100:2:l',day-2*86400),
            string.format('%d:100:3:p',day-2*86400+3600),
            string.format('%d:100:4:l',day-3600),
            string.format('%d:100:9:l',day-8*86400)}}}
        local points,unit,first,last=M.salesPoints(h,now,'week')
        assert(unit==86400 and last-first+1==7)
        assert(#points==2 and points[1].d==math.floor((day-2*86400)/86400))
        assert(points[1].v==5 and points[2].v==4)
        """)

    def test_sells_in_opens_sales_quantity_and_chart_hover_shows_units(self):
        run("""
        local F,UI=ForeverFlip,ForeverFlip.UI
        local day=math.floor(now/86400)*86400
        local h={sales={log={
            string.format('%d:100:2:l',day-2*86400),
            string.format('%d:100:3:p',day-2*86400+3600),
            string.format('%d:100:4:l',day-3600)}}}
        local v=UI.dealInsight
        v.spark.GetLeft=function() return 0 end
        v.spark.GetRight=function() return 300 end
        v.spark.GetWidth=function() return 300 end
        v.spark.GetHeight=function() return 70 end
        v.h,v.now=h,now
        UI.dealChartRange='week'
        UI.dealChartView='history'
        v.paintView()
        v.demandHit:Click()
        assert(UI.dealChartView=='sales')
        assert(v.tabs[4].label:GetText()=='Sales' and v.tabs[4].view=='sales')
        assert(#v.drawn==2 and v.drawn[1].v==5 and v.drawn[2].v==4)
        assert(v.coverage=='2/7 days',v.coverage)
        GetCursorPosition=function() return 200,0 end
        v.spark.scripts.OnEnter(v.spark)
        v.spark.scripts.OnUpdate()
        assert(v.chartTip:IsShown())
        assert(v.chartTipText:GetText():find('5 units sold',1,true),v.chartTipText:GetText())
        v.spark.scripts.OnLeave(v.spark)
        assert(not v.chartTip:IsShown())
        """)


if __name__ == '__main__':
    unittest.main()
