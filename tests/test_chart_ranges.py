"""The price chart's ranges: 24 hours (a point an hour) and 7 or 30 days (a point a day). The hours
and the month are kept as one short string each (Market.ringPut), so the saved data stays small."""

import unittest

from test_addon import run


class ChartRanges(unittest.TestCase):
    def test_one_site_pack_supplies_all_ranges_on_every_price_history_card(self):
        run("""
            local F, UI = ForeverFlip, ForeverFlip.UI
            local S, scope = F.Share, F.Engine.scope()
            local days, hours = {}, {}
            for o=0,30 do days[#days+1] = {o=o,m=500-o,min=100,n=2,s=0} end
            for o=1,24 do hours[#hours+1] = S.enc(o)..'.'..S.enc(300-o) end
            local scan = S.encode({scope=scope,at=now,history=true,
                items={{key='c:10',m=500,min=100,n=2,days=days}}})..'//'..table.concat(hours,'/')
            ForeverFlipShared = {scans={scan},official={[scope]=now},revisions={[scope]='ab.01'}}
            F.db.settings.shareReceive=false
            assert(F.Raw.importCommunity()==1)
            assert(F.Raw.importCommunity()==0)
            local h=F.db.markets[scope].history['c:10']
            assert(#h.days==F.Scan.DAYS and #S.decode(scan).items[1].days==7)
            assert(not h.scan and not h.mo and not h.hr)
            assert(#UI.insights>1)
            for _,v in ipairs(UI.insights) do
                assert(v.ranges[3].label:GetText()=='30 D')
                v.spark.GetWidth=function() return 300 end
                v.spark.GetHeight=function() return 70 end
                UI.previewMarket(v, 'c:10', nil, true)
            end
            UI.dealInsight.ranges[3]:Click()
            for _,v in ipairs(UI.insights) do
                assert(v.source:GetText()=='Site · 30/30 days', v.source:GetText())
                assert(#v.drawn==30 and v.drawn[1].v==471 and v.drawn[30].v==500)
                assert(v.xy[1].x==0 and v.xy[30].x==300)
            end
            UI.dealInsight.ranges[1]:Click()
            for _,v in ipairs(UI.insights) do
                assert(v.source:GetText()=='Site · 24/24 h', v.source:GetText())
                assert(#v.drawn==24 and v.drawn[1].v==277 and v.drawn[24].v==500)
            end
            UI.dealInsight.ranges[2]:Click()
            assert(#UI.dealInsight.drawn==7 and UI.dealInsight.drawn[1].v==494)
        """)

    def test_site_preview_shows_real_coverage_and_distinguishes_the_quote_from_the_median(self):
        run("""
            local F, UI = ForeverFlip, ForeverFlip.UI
            local v, scope = UI.dealInsight, F.Engine.scope()
            local key, at = 'g:10164:#14321', now-60
            local prices = {299999,157949,186663,80567,27233,399900,249900}
            local days = {}
            for i,n in ipairs(prices) do
                days[i]={o=i-1,m=n,min=n,n=1,s=0}
            end
            local scan = F.Share.encode({scope=scope,at=at,history=true,
                items={{key=key,m=299999,min=299999,n=1,days=days}}})
            ForeverFlipShared = {scans={scan},official={[scope]=at},revisions={[scope]='ab.01'}}
            F.db.settings.shareReceive=false
            assert(F.Raw.importCommunity()==1)
            v.spark.GetWidth=function() return 300 end
            v.spark.GetHeight=function() return 70 end
            UI.dealChartRange='month'
            UI.previewMarket(v, key, nil, true, 10164, 'Templar Chestplate')
            assert(v.prompt:IsShown() and v.source:GetText()=='Site · 7/30 days', v.source:GetText())
            assert(#v.drawn==7 and math.abs(v.xy[1].x - 300*23/29)<.0001 and v.xy[7].x==300)
            assert(v.site.m==299999 and v.median==186663)
            assert(v.price:GetText():find('18g',1,true) and v.change:GetText():find('+20.0%',1,true))
            tooltipLines={}
            v.itemTip.scripts.OnEnter(v.itemTip)
            local lines=table.concat(tooltipLines, ' ')
            assert(lines:find('Website price',1,true) and lines:find('29g',1,true))
            assert(lines:find('Displayed median',1,true) and lines:find('18g',1,true))
            assert(lines:find('7/30 days',1,true) and lines:find('up to 30 days',1,true))
            UI.dealChartRange='week'
            v.paintView()
            assert(v.source:GetText()=='Site · 7/7 days' and v.xy[1].x==0)
            UI.dealChartRange='hours'
            v.paintView()
            assert(v.source:GetText()=='Site · 1/24 h')
            assert(#v.drawn==1 and v.drawn[1].v==299999 and v.dot:IsShown() and not v.empty:IsShown())
            for _,line in ipairs(v.lines) do assert(not line:IsShown()) end
            UI.dealChartView='sell'
            v.paintView()
            assert(v.source:GetText()=='Site · 1/24 h' and v.coverage=='1/24 h' and not v.dot:IsShown())
            assert(not v.extreme and #v.drawn==1 and not v.empty:IsShown())
            UI.dealChartView='history'
            UI.previewMarket(v,nil)
            assert(not v.site and not v.median and not v.coverage and v.empty:IsShown())
            assert(not v.source:GetText():find('Site',1,true))
        """)

    def test_site_attribution_requires_the_same_market_item_and_timestamp_and_preserves_local_prices(self):
        run("""
            local F, UI = ForeverFlip, ForeverFlip.UI
            local v, scope = UI.dealInsight, F.Engine.scope()
            local market, key = F.Data.market(F.db,scope), 'g:10164:#14321'
            local day, hour = math.floor(now / 86400), math.floor(now / 3600)
            local h = {shared={from='community',at=now,m=300},days={{d=day,m=200,lm=200}},
                scan={at=now,market=200,low=175},hr=F.Market.ringPut(nil,hour,200,24)}
            market.siteAt,market.history[key]=now,h
            assert(not F.Raw.siteQuote(scope,'g:10164:#14331',h,now))
            assert(not F.Raw.siteQuote(scope..'-other',key,h,now))
            assert(not F.Raw.siteQuote(scope,key,h,now+F.Share.MAX_AGE+1))
            market.siteAt=now-1
            assert(not F.Raw.siteQuote(scope,key,h,now))
            market.siteAt=now
            h.shared.from='Guildmate'
            assert(not F.Raw.siteQuote(scope,key,h,now))
            h.shared.from='community'
            UI.dealChartRange='hours'
            UI.previewMarket(v,key,nil,false)
            assert(v.site and not v.median and v.localLow==175 and v.source:GetText()=='FF + Site · 1/24 h')
            assert(#v.drawn==1 and v.drawn[1].v==200 and not v.drawn[1].site)
            h.shared.at,market.siteAt=now-3600,now-3600
            UI.fillInsight(v,{key=key,source='In your bags'},h,now)
            assert(v.source:GetText()=='In your bags' and v.coverage=='2/24 h')
            assert(v.drawn[1].site and v.drawn[1].v==300 and v.drawn[2].v==200)
            assert(#F.Market.ringPoints(h.hr,hour,24)==1)
            UI.previewMarket(v,'g:10164:#14331',nil,true)
            assert(not v.site and not v.median and v.empty:IsShown())
        """)

    def test_wheel_stops_at_both_ends_without_another_refresh(self):
        run("""
            local UI = ForeverFlip.UI
            local tableView, count = UI.dealTable, 0
            UI.refresh = function() count = count + 1 end
            tableView.total, tableView.offset = tableView.size + 4, 0
            tableView.scroll(-1)
            assert(count == 0)
            tableView.scroll(1)
            assert(count == 1 and tableView.offset == 3)
            tableView.scroll(1)
            tableView.scroll(1)
            assert(count == 2 and tableView.offset == 4)
            tableView.scroll(-1)
            assert(count == 3 and tableView.offset == 1)
        """)

    def test_smooth_curve_keeps_real_extrema_and_time_order_across_missing_slots(self):
        run("""
            local v=ForeverFlip.UI.dealInsight
            local spark, create=v.spark, v.spark.CreateTexture
            spark.GetWidth=function() return 360 end
            spark.GetHeight=function() return 70 end
            spark.CreateTexture=function(self,...)
                local tex=create(self,...)
                function tex:SetPoint(_,_,_,x,y) self.x,self.y=x,y end
                function tex:SetSnapToPixelGrid(enabled) self.snap=enabled end
                function tex:SetRoundLayoutToNearestPixel(enabled) self.round=enabled end
                function tex:SetTexelSnappingBias(value) self.bias=value end
                return tex
            end
            local prices={{d=1,v=100},{d=2,v=900},{d=3,v=900},{d=23,v=101},{d=24,v=100},{d=30,v=500}}
            v.draw(prices,1,30)
            local i, prev, lastY=1, -1, v.xy[1].y
            for _,line in ipairs(v.lines) do
                assert(line.snap==false and line.round==false and line.bias==0)
                assert(line.x>prev)
                if line.x>v.xy[i+1].x then
                    i=i+1
                    lastY=v.xy[i].y
                end
                local a,b=v.xy[i],v.xy[i+1]
                assert(line.y>=math.min(a.y,b.y) and line.y<=math.max(a.y,b.y))
                assert((line.y-lastY)*(b.y-a.y)>=0)
                prev,lastY=line.x,line.y
            end
            assert(i==#prices-1 and v.drawn==prices and #v.xy==#prices)
        """)

    def test_scrolling_preserves_the_curve_but_new_samples_and_layout_redraw_it(self):
        run("""
            local view = ForeverFlip.UI.dealInsight
            local width, height = 120, 70
            view.spark.GetWidth = function() return width end
            view.spark.GetHeight = function() return height end
            local points = {{d=3, v=20}, {d=5, v=40}, {d=7, v=30}}
            view.draw(points, 1, 7)
            local line, xy = view.lines[1], view.xy
            local moved, hidden = 0, 0
            local move, hide = line.SetPoint, line.Hide
            function line:SetPoint(...) moved = moved + 1; move(self, ...) end
            function line:Hide() hidden = hidden + 1; hide(self) end
            local fresh = {{d=3, v=20}, {d=5, v=40}, {d=7, v=30}}
            view.draw(fresh, 1, 7)
            assert(view.drawn == fresh and view.xy == xy and moved == 0 and hidden == 0)
            fresh[2].v = 25
            view.draw(fresh, 1, 7)
            assert(moved == 1 and view.xy[2].y < xy[2].y)
            fresh[2].d = 6
            view.draw(fresh, 1, 7)
            assert(moved == 2 and view.xy[2].x == 100)
            view.draw(fresh, 2, 8)
            assert(moved == 3 and view.xy[2].x == 80)
            width, height = 60, 50
            view.draw(fresh, 2, 8)
            assert(moved == 4 and view.xy[2].x == 40 and not view.lines[#view.lines]:IsShown())
            view.draw({})
            assert(not line:IsShown() and view.empty:IsShown() and not view.xy)
            view.draw(fresh, 2, 8)
            assert(moved == 5 and line:IsShown() and not view.empty:IsShown())
        """)

    def test_chart_follows_anchored_width_and_range_without_filling_missing_days(self):
        run("""
            local UI, M = ForeverFlip.UI, ForeverFlip.Market
            local view = UI.dealInsight
            local right = 340
            view.spark.GetLeft = function() return 100 end
            view.spark.GetRight = function() return right end
            view.spark.GetWidth = function() return 200 end -- stale before page layout
            view.spark.GetHeight = function() return 70.5 end
            view.now = 400 * 86400
            view.h = {days = {{d=395, m=200}, {d=397, m=900}, {d=400, m=500}}}
            assert(UI.dealChartRange == "week")
            view.paintView()
            assert(#view.xy == 3 and view.xy[1].x == 40 and view.xy[3].x == 240)
            assert(view.drawn[2].v == 900 and view.xy[2].y > view.xy[3].y)
            assert(view.dot:IsShown() and not view.empty:IsShown())
            right, UI.dealChartRange = 400, "month"
            view.paintView()
            assert(math.abs(view.xy[1].x - 300*24/29)<.0001 and view.xy[3].x == 300)
            UI.dealChartRange = "hours"
            view.paintView()
            assert(not view.xy and not view.dot:IsShown() and view.empty:IsShown())
            for _, line in ipairs(view.lines) do assert(not line:IsShown()) end
            local hour = math.floor(view.now / 3600)
            view.h.hr = M.ringPut(M.ringPut(nil, hour - 1, 200, 24), hour, 400, 24)
            view.paintView()
            assert(#view.xy == 2 and view.xy[1].x > 280 and view.xy[2].x == 300)
            view.draw({{v=200}, {v=200}})
            assert(view.xy[1].y == 70.5 * 6 / 80 and view.xy[2].y == view.xy[1].y)
        """)

    def test_hover_respects_selected_history_tab(self):
        run("""
            local UI = ForeverFlip.UI
            local tab, c = UI.dealInsight.tabs[2], UI.theme.rgb
            local red
            tab.label.SetTextColor = function(_, r) red = r end
            tab.scripts.OnEnter(tab)
            assert(red == c.soft[1])
            tab.scripts.OnLeave(tab)
            assert(red == c.dim[1])
            tab:Click()
            tab.scripts.OnLeave(tab)
            assert(UI.dealChartView == "buy" and red == c.word[1])
            UI.dealInsight.tabs[1]:Click()
            assert(UI.dealChartView == "history" and red == c.dim[1])
        """)

    def test_curve_reuses_the_active_palette_and_a_white_gradient_base(self):
        run("""
            local F, view = ForeverFlip, ForeverFlip.UI.dealInsight
            local spark, create = view.spark, view.spark.CreateTexture
            local fills = {}
            spark.GetWidth = function() return 120 end
            spark.GetHeight = function() return 70.5 end
            CreateColor = function(r, g, b, a) return {r, g, b, a} end
            spark.CreateTexture = function(self, ...)
                local t = create(self, ...)
                t.SetColorTexture = function(s, ...) s.base = {...} end
                t.SetVertexColor = function(s, ...) s.tint = {...} end
                t.SetGradient = function(s, axis, low, high)
                    assert(axis == "VERTICAL")
                    s.low, s.high = low, high
                    fills[s] = true
                end
                return t
            end
            local points = {{v=10}, {v=20}, {v=20}, {v=15}}
            view.draw(points)
            local first = view.lines[1]
            local red = first.tint[1]
            F.db.settings.accent = "emerald"
            F.UI.theme.applyPreferences()
            view.draw(points)
            local c = F.UI.theme.rgb
            assert(view.lines[1] == first and first.tint[1] ~= red and first.tint[1] == c.word[1])
            assert(next(fills))
            for col in pairs(fills) do
                for i = 1, 4 do assert(col.base[i] == 1) end
                assert(col.low[1] == c.blue[1] and col.high[2] == c.blue[2])
                assert(col.low[4] > 0 and col.low[4] < col.high[4] and col.high[4] <= .55)
            end
        """)

    def test_the_ring_keeps_the_last_slots_and_drops_older_ones(self):
        out = run('''
            local M = ForeverFlip.Market
            local s = M.ringPut(nil, 100, 50, 3)
            s = M.ringPut(s, 101, 60, 3)
            s = M.ringPut(s, 101, 65, 3)
            s = M.ringPut(s, 104, 70, 3)
            local p = M.ringPoints(s, 104, 3)
            local line = s
            for _, x in ipairs(p) do line = line .. ' ' .. x.d .. '=' .. x.v end
            return line
        ''')
        # 100 and 101 fell out when 104 came; 102 and 103 had no scan.
        self.assertEqual(out, '104:,,70 104=70')

    def test_a_gap_keeps_the_slots_on_either_side(self):
        out = run('''
            local M = ForeverFlip.Market
            local s = M.ringPut(nil, 10, 5, 24)
            s = M.ringPut(s, 12, 7, 24)
            local line = ''
            for _, x in ipairs(M.ringPoints(s, 12, 24)) do line = line .. x.d .. '=' .. x.v .. ' ' end
            return line
        ''')
        self.assertEqual(out, '10=5 12=7 ')

    def test_the_ranges_read_hours_days_and_the_month(self):
        out = run('''
            local M = ForeverFlip.Market
            local now = 400 * 86400 + 5 * 3600
            local today, hour = 400, math.floor(now / 3600)
            local h = { days = {} }
            for d = today - 13, today do h.days[#h.days + 1] = { d = d, m = 1000 + d - today } end
            h.mo = M.ringPut(nil, today - 20, 777, M.MONTH_KEPT)
            h.hr = M.ringPut(M.ringPut(nil, hour - 2, 11, 24), hour, 13, 24)
            local hours, hu = M.rangePrices(h, now, 'hours')
            local week, wu = M.rangePrices(h, now, 'week')
            local month = M.rangePrices(h, now, 'month')
            return #hours .. ' ' .. hu .. ' ' .. #week .. ' ' .. wu .. ' ' .. #month .. ' ' .. month[1].v
        ''')
        # 2 hourly points; 7 days; the 14 day records and the month's older day.
        self.assertEqual(out, '2 3600 7 86400 15 777')


    def test_sales_chart_uses_30_day_records_when_compact_log_is_missing(self):
        run('''
            local F, UI = ForeverFlip, ForeverFlip.UI
            local today = math.floor(now / 86400)
            local h = {days = {{d=today-2, ls=4}, {d=today, ls=7}}, sales = {}}
            local points, unit, first, last = F.Market.salesPoints(h, now, 'month')
            assert(unit == 86400 and first == today - 29 and last == today)
            assert(#points == 2 and points[1].v == 4 and points[2].v == 7,
                #points .. ' ' .. tostring(points[1] and points[1].v))
            local display = UI.chartHistory('c:10', h, now)
            assert(display.sales == h.sales, 'display history lost sales data')
            local v = UI.dealInsight
            v.spark.GetWidth = function() return 300 end
            v.spark.GetHeight = function() return 70 end
            UI.dealChartRange = 'month'
            UI.dealChartView = 'sales'
            UI.fillInsight(v, {key='c:10', id=10, source='Market reference', price=500}, h, now)
            assert(#v.drawn == 2 and v.drawn[1].v == 4 and v.drawn[2].v == 7,
                #v.drawn)
        ''')

    def test_a_range_gives_its_first_and_last_slot(self):
        out = run('''
            local M = ForeverFlip.Market
            local now = 400 * 86400 + 5 * 3600
            local hour = math.floor(now / 3600)
            local h = { days = {}, hr = M.ringPut(M.ringPut(nil, hour - 1, 11, 24), hour, 13, 24) }
            local _, _, hf, ht = M.rangePrices(h, now, 'hours')
            local _, _, wf, wt = M.rangePrices(h, now, 'week')
            local _, _, mf, mt = M.rangePrices(nil, now, 'month')
            return (ht - hf) .. ' ' .. (hour - ht) .. ' ' .. (wt - wf) .. ' ' .. wt .. ' ' .. (mt - mf)
        ''')
        # Two hours of prices are drawn at the right end of a 24-hour axis, not over all of it.
        self.assertEqual(out, '23 0 6 400 29')


class HourlyPacks(unittest.TestCase):
    """The website pack comes every hour with the whole month of every item. Once one is merged,
    the next login reads only what is new: reading all of it took two minutes and 200 MB."""

    def test_the_next_pack_adds_only_its_new_days_and_hours(self):
        run("""
            local F, S, scope = ForeverFlip, ForeverFlip.Share, ForeverFlip.Engine.scope()
            local day = math.floor(now / 86400)
            local t0 = day * 86400 + 7200
            now = t0 + 3600 + 60
            F.db.settings.shareReceive = false
            local function pack(at, base, keys, rev)
                local items = {}
                for _, key in ipairs(keys) do
                    local days = {}
                    for o = 0, 29 do days[#days + 1] = {o=o, m=base-o, min=base-o, n=2, s=0} end
                    items[#items + 1] = {key=key, m=base, min=base, n=2, days=days}
                end
                local hours = {}
                for o = 0, 23 do hours[#hours + 1] = S.enc(o)..'.'..S.enc(base-100-o) end
                -- One item: its hours follow its days.
                local text = S.encode({scope=scope, at=at, history=true, items=items})..'//'..table.concat(hours, '/')
                ForeverFlipShared = {scans={text}, official={[scope]=at}, revisions={[scope]=rev}}
            end
            local function dayOf(h, d)
                for _, r in ipairs(h.days) do if r.d == d then F.Util.dayOpen(r) return r end end
            end
            pack(t0, 500, {'c:10'}, 'ab.01')
            assert(F.Raw.importCommunity() == 1)
            local h = F.db.markets[scope].history['c:10']
            assert(#h.days == F.Scan.DAYS and dayOf(h, day - 3).m == 497)
            local hours = h.siteHours
            -- An hour later the collector sends other figures for every day: only today's is new.
            pack(t0 + 3600, 900, {'c:10'}, 'cd.01')
            assert(F.Raw.importCommunity() == 1)
            assert(dayOf(h, day).cm == 900, dayOf(h, day).cm)
            assert(dayOf(h, day - 3).m == 497, 'an older day is not read again')
            assert(h.siteHours ~= hours and h.shared.m == 900)
            assert(F.db.markets[scope].siteRevision == '30s:cd')
            -- Charts trimmed at logout (Data.fitSave forgets the revision): the whole month again.
            F.db.markets[scope].siteRevision = nil
            pack(t0 + 3600 + 1800, 700, {'c:10'}, 'ef.01')
            now = t0 + 3600 + 1800 + 60
            assert(F.Raw.importCommunity() == 1)
            assert(dayOf(h, day - 3).cm == 697, dayOf(h, day - 3).cm)
        """)

    def test_an_item_new_to_the_history_gets_its_whole_month(self):
        run("""
            local F, S, scope = ForeverFlip, ForeverFlip.Share, ForeverFlip.Engine.scope()
            local day = math.floor(now / 86400)
            local t0 = day * 86400 + 7200
            now = t0 + 3600 + 60
            F.db.settings.shareReceive = false
            local function pack(at, keys, rev)
                local items = {}
                for _, key in ipairs(keys) do
                    local days = {}
                    for o = 0, 29 do days[#days + 1] = {o=o, m=500-o, min=500-o, n=2, s=0} end
                    items[#items + 1] = {key=key, m=500, min=500, n=2, days=days}
                end
                ForeverFlipShared = {scans={S.encode({scope=scope, at=at, history=true, items=items})},
                    official={[scope]=at}, revisions={[scope]=rev}}
            end
            pack(t0, {'c:10'}, 'ab.01')
            assert(F.Raw.importCommunity() == 1)
            pack(t0 + 3600, {'c:10', 'c:11'}, 'cd.01')
            assert(F.Raw.importCommunity() == 1)
            local h = F.db.markets[scope].history['c:11']
            assert(#h.days == F.Scan.DAYS and h.sharedDays, #h.days)
        """)


if __name__ == '__main__':
    unittest.main()
