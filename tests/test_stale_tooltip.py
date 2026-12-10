"""T31: Auction Codex's tooltip block needs auction scan data of the last 24 hours.

Either way of getting them is enough: a complete Full scan in the game, or a scan of the house
brought by the Sync helper. Sync is optional. Older or no data: the block gives way to one warning
that offers both. Lines of the game and of other addons stay. Scans brought by Sync are tested in
the Sync repository (test_sync_stale_tooltip.py)."""

import re
import unittest

from test_addon import SETUP, run

TIP = """
    tooltipLines = {}
    GameTooltip:AddLine('Linen Cloth from the game')
    GameTooltip.itemLink = link(10)
    for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
    return table.concat(tooltipLines, ' ## ')"""


def clean(text):
    return re.sub(r'\|c[0-9a-fA-F]{8}|\|r', '', text)


def tip(code):
    return clean(run(SETUP + code + TIP))


class FullScanTests(unittest.TestCase):
    def test_a_scan_of_today_shows_the_prices(self):
        text = tip("fullScan()")
        self.assertIn('Median AH price', text)
        self.assertNotIn('out of date', text)

    def test_a_scan_a_day_old_shows_only_the_warning_with_both_ways(self):
        text = tip("""fullScan(); local F = AuctionCodex
        F.Data.market(F.db, F.Engine.scope()).scannedAt = F.Engine.clock() - 24 * 3600""")
        self.assertIn('data out of date, not shown', text)
        self.assertIn('Last auction scan data: 24 h ago.', text)
        self.assertIn('Run a Full scan, or Auction Codex Sync and then /reload.', text)
        for gone in ('Median AH price', 'Sure', 'Recommendation', 'Lowest AH price', 'Deal lots'):
            self.assertNotIn(gone, text)
        self.assertIn('Linen Cloth from the game', text)

    def test_one_second_short_of_a_day_still_shows_the_prices(self):
        text = tip("""fullScan(); local F = AuctionCodex
        F.Data.market(F.db, F.Engine.scope()).scannedAt = F.Engine.clock() - 24 * 3600 + 1""")
        self.assertNotIn('out of date', text)

    def test_no_scan_data_at_all_says_to_get_them(self):
        text = tip("""local F = AuctionCodex
        local c = F.Data.char(F.db, F.Engine.owner())
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 1, 50, 'other', nil, now)""")
        self.assertIn('No auction scan data of this house yet.', text)
        self.assertIn('Run a Full scan, or Auction Codex Sync and then /reload.', text)
        self.assertNotIn('You hold', text)

    def test_a_new_scan_lifts_the_block(self):
        text = tip("""local F = AuctionCodex; fullScan()
        F.Data.market(F.db, F.Engine.scope()).scannedAt = F.Engine.clock() - 3 * 86400
        F.db.lastScan = 0; fullScan()""")
        self.assertIn('Median AH price', text)

    def test_without_the_sync_helper_a_fresh_scan_is_enough(self):
        text = tip("fullScan(); AuctionCodexShared = nil")
        self.assertIn('Median AH price', text)


class OneSureTests(unittest.TestCase):
    def test_the_deal_line_says_the_price_of_one_unit_and_no_second_sure(self):
        text = tip("""fullScan(); local F = AuctionCodex
        F.Deals.get = function()
            return { key = 'c:10', mode = 'flip', qty = 12, cost = 36, maxUnit = 4, exit = 75, profit = 180 }
        end""")
        self.assertIn('Deal lots, price each = 3c', text)
        self.assertIn('(dearest 4c)', text)
        self.assertNotIn('to sell all', text)



if __name__ == '__main__':
    unittest.main()
