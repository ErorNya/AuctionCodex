"""Only a few full scans are kept in the saved file."""

import unittest

from test_addon import SETUP, run


class KeptScanTests(unittest.TestCase):
    def test_scans_over_the_limit_go_at_login_unless_a_rebuild_needs_them(self):
        run(SETUP + '''local F=AuctionCodex
        local function fill() AuctionCodexRaw={scans={}};for i=1,8 do AuctionCodexRaw.scans[i]={scope='x',at=100-i} end end
        F.db.markets={x={history={},statsVersion=0}}
        fill();assert(F.Raw.prune()==0 and #AuctionCodexRaw.scans==8)
        F.db.markets.x.statsVersion=F.Data.STATS_VERSION
        assert(F.Raw.prune()==5 and #AuctionCodexRaw.scans==3 and AuctionCodexRaw.scans[1].at==99)''')


if __name__ == '__main__':
    unittest.main()
