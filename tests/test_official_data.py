"""Blizzard's data from the AuctionCodex_Official addon: its sales, and Between houses without a scan."""

import unittest

from test_addon import SETUP, run

BASE = SETUP + '''local F, R, A = AuctionCodex, AuctionCodex.Raw, AuctionCodex.Advisor
local home, neutral = F.Engine.realm() .. '-Alliance', F.Engine.realm() .. '-Neutral'
'''


class OfficialDataTests(unittest.TestCase):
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
        AuctionCodexShared = { generated = now, scans = { text }, sales = { [home] = 'c:10,u,6o' } }
        assert(R.importCommunity() == 1)
        local c = F.db.markets[home].history['c:10'].community
        assert(c and c.s == 30 and c.h == 24, 'one scan makes no pair: the official figure must stand')''')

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

    def test_the_source_is_named_blizzard(self):
        run(BASE + '''assert(R.official(home) == nil)
        AuctionCodexShared = { official = { [home] = now - 60 }, scans = {} }
        assert(R.official(home) == now - 60)''')


if __name__ == "__main__":
    unittest.main()
