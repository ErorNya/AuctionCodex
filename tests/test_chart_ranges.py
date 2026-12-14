"""The price chart's ranges: 24 hours (a point an hour) and 7 or 31 days (a point a day). The hours
and the month are kept as one short string each (Market.ringPut), so the saved data stays small."""

import unittest

from test_addon import run


class ChartRanges(unittest.TestCase):
    def test_wheel_stops_at_both_ends_without_another_refresh(self):
        run("""
            local UI = AuctionCodex.UI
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

    def test_scrolling_preserves_the_curve_but_new_samples_and_layout_redraw_it(self):
        run("""
            local view = AuctionCodex.UI.dealInsight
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
            local UI, M = AuctionCodex.UI, AuctionCodex.Market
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
            assert(view.xy[1].x == 250 and view.xy[3].x == 300)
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
            local UI = AuctionCodex.UI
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
            local F, view = AuctionCodex, AuctionCodex.UI.dealInsight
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
            local M = AuctionCodex.Market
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
            local M = AuctionCodex.Market
            local s = M.ringPut(nil, 10, 5, 24)
            s = M.ringPut(s, 12, 7, 24)
            local line = ''
            for _, x in ipairs(M.ringPoints(s, 12, 24)) do line = line .. x.d .. '=' .. x.v .. ' ' end
            return line
        ''')
        self.assertEqual(out, '10=5 12=7 ')

    def test_the_ranges_read_hours_days_and_the_month(self):
        out = run('''
            local M = AuctionCodex.Market
            local now = 400 * 86400 + 5 * 3600
            local today, hour = 400, math.floor(now / 3600)
            local h = { days = {} }
            for d = today - 13, today do h.days[#h.days + 1] = { d = d, m = 1000 + d - today } end
            h.mo = M.ringPut(nil, today - 20, 777, 31)
            h.hr = M.ringPut(M.ringPut(nil, hour - 2, 11, 24), hour, 13, 24)
            local hours, hu = M.rangePrices(h, now, 'hours')
            local week, wu = M.rangePrices(h, now, 'week')
            local month = M.rangePrices(h, now, 'month')
            return #hours .. ' ' .. hu .. ' ' .. #week .. ' ' .. wu .. ' ' .. #month .. ' ' .. month[1].v
        ''')
        # 2 hourly points; 7 days; the 14 day records and the month's older day.
        self.assertEqual(out, '2 3600 7 86400 15 777')


    def test_a_range_gives_its_first_and_last_slot(self):
        out = run('''
            local M = AuctionCodex.Market
            local now = 400 * 86400 + 5 * 3600
            local hour = math.floor(now / 3600)
            local h = { days = {}, hr = M.ringPut(M.ringPut(nil, hour - 1, 11, 24), hour, 13, 24) }
            local _, _, hf, ht = M.rangePrices(h, now, 'hours')
            local _, _, wf, wt = M.rangePrices(h, now, 'week')
            local _, _, mf, mt = M.rangePrices(nil, now, 'month')
            return (ht - hf) .. ' ' .. (hour - ht) .. ' ' .. (wt - wf) .. ' ' .. wt .. ' ' .. (mt - mf)
        ''')
        # Two hours of prices are drawn at the right end of a 24-hour axis, not over all of it.
        self.assertEqual(out, '23 0 6 400 30')


if __name__ == '__main__':
    unittest.main()
