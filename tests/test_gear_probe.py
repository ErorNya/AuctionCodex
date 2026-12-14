"""/acx probe saves the links of the full scan's auctions."""

import unittest

from test_addon import SETUP, run


class GearProbeTests(unittest.TestCase):
    def test_it_saves_one_entry_a_link(self):
        run(SETUP + '''local F=AuctionCodex
        SlashCmdList.AUCTIONCODEX('probe')
        assert(not F.db.probe,'nothing to read before a full scan')
        fullScan()
        SlashCmdList.AUCTIONCODEX('probe')
        local p=F.db.probe
        assert(p and p.auctions==F.AH.replicateCount() and p.sampled>0,p and p.sampled)
        local body,name=next(p.links)
        assert(body:find('^item:%d') and name~='',body)''')


if __name__ == '__main__':
    unittest.main()
