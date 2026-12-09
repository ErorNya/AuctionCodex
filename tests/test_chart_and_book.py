"""The price chart's scale and normal range, the order book beside it and the best time to post."""
import unittest

from test_addon import SETUP, run


class ChartAndBookTests(unittest.TestCase):
    def test_scale_range_and_levels(self):
        run(SETUP + """local M = AuctionCodex.Market
        local low, high = M.chartScale(995, 1005, 1000)
        assert(low == 900 and high == 1100, low .. ' ' .. high)
        assert(M.chartScale(5, 5) == 4)
        local a, b, mid = M.normalRange({ { v = 10 }, { v = 20 }, { v = 30 }, { v = 40 }, { v = 50 } })
        assert(a == 20 and b == 40 and mid == 30 and M.normalRange({ { v = 1 } }) == nil)
        local levels = M.levels({ { unit = 20, qty = 1 }, { unit = 10, qty = 2 }, { unit = 20, qty = 4 } })
        assert(#levels == 2 and levels[1].total == 2 and levels[2].qty == 5 and levels[2].total == 7)""")

    def test_best_time_to_post(self):
        run(SETUP + """local M = AuctionCodex.Market
        local h = {}
        local base = os.time({ year = 2026, month = 11, day = 1, hour = 3 })
        for d = 0, 13 do
            for part = 0, 3 do
                local dear = part == 3
                M.recordTiming(h, dear and 130 or 100, base + d * 86400 + part * 21600, dear and 50 or 100)
            end
        end
        local best = M.postTime(h, base)
        assert(best.part == 4 and best.price > 1.1 and best.listed < 1, best.part)
        assert(M.postTime({}, base) == nil)
        assert(AuctionCodex.UI.postTimeText(h, base):find('(18-24)', 1, true))""")

    def test_the_window_lists_levels_and_a_click_shops(self):
        run(SETUP + """local F, UI = AuctionCodex, AuctionCodex.UI
        F.db.shopping = {}
        F.Trade.prices['c:100'] = { at = F.Engine.clock(), rows = { { unit = 10, qty = 3 }, { unit = 12, qty = 2 } } }
        UI.showHistory('c:100')
        local rows = UI.historyFrame.book.rows
        assert(rows[1].level.total == 3 and rows[2].level.total == 5)
        rows[2]:GetScript('OnClick')(rows[2])
        assert(F.db.shopping['c:100'].max == 12 and F.db.shopping['c:100'].qty == 5)
        UI.hoverChart(UI.historyFrame.chart, 10)""")


if __name__ == "__main__":
    unittest.main()
