"""The price chart's ranges: 24 hours (a point an hour) and 7 or 31 days (a point a day). The hours
and the month are kept as one short string each (Market.ringPut), so the saved data stays small."""

import unittest

from test_addon import run


class ChartRanges(unittest.TestCase):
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


if __name__ == '__main__':
    unittest.main()
