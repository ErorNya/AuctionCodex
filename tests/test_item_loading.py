"""Item data is asked for within a time budget each frame."""
import unittest

from test_addon import run


class ItemPumpTests(unittest.TestCase):
    def test_a_slow_frame_stops_the_batch(self):
        run("""local A = AuctionCodex.AH
        local asked, ms = 0, 0
        C_Item = C_Item or {}
        C_Item.IsItemDataCachedByID = function() return false end
        C_Item.RequestLoadItemDataByID = function() asked, ms = asked + 1, ms + 1 end
        debugprofilestop = function() return ms end
        for id = 900001, 900050 do A.requestItem(id) end
        A.pump(1e9)
        assert(asked == A.ITEM_MS, asked)
        A.pump(1e9 + 1)
        assert(asked == 2 * A.ITEM_MS, 'the rest follow in later frames')""")


if __name__ == '__main__':
    unittest.main()
