"""Edges of sales tracking and of receiving other players' scans that no other test pinned: scans too
close together to compare, a part numbered past its scan's total, and the player's own server scan
coming back from another player."""

import unittest

from test_addon import SETUP, run

SHARE = SETUP + '''local F = ForeverFlip
local Sh = F.Share
C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function() end }
F.db.settings.shareReceive = true
'''


class CloseScanTests(unittest.TestCase):
    def test_an_old_scan_can_be_replaced_without_treating_missing_lots_as_sales(self):
        run('''local F=ForeverFlip
        enableTimeLeft()
        addItem(10,"Ore",1,"commodity")
        addItem(11,"Cloth",1,"commodity")
        for i=1,20 do addAuction(i<=11 and 10 or 11,100,1) end
        fullScan()
        local scope=F.Engine.scope()
        local h=F.Data.market(F.db,scope).history["c:11"]
        local lots=h.lots
        assert(lots and F.Scan.last.total==20)
        now=now+F.Scan.RECENT+1
        for i=20,12,-1 do auctions[i]=nil end
        assert(not F.Scan.isShort(scope,11))
        fullScan()
        assert(F.Scan.last.total==11)
        assert(h.lots==lots,"55% of the previous house cannot prove a sale")''')

    def test_scans_under_five_minutes_apart_record_no_sales(self):
        # The lots of two scans a few minutes apart: what changed between them is not measured.
        run('''local S=ForeverFlip.Scan
        local h={}
        S.trackLots(h,{100,5,3},now)
        now=now+120
        local sold=S.trackLots(h,{100,2,3},now)
        assert(sold==0 and not h.sales, tostring(sold))
        now=now+900
        sold=S.trackLots(h,{100,1,3},now)
        assert(sold==1, tostring(sold))''')


class ReceivingTests(unittest.TestCase):
    def test_a_part_numbered_past_its_total_is_dropped(self):
        # Parts 1 and 3 of a scan of 2 parts: counting part 3 would make the scan look complete
        # with part 2 missing.
        run(SHARE + '''Sh.onMessage(Sh.PREFIX, 'ab:1:2:FF3|x', 'GUILD', 'Other-Realm')
        Sh.onMessage(Sh.PREFIX, 'ab:3:2:yz', 'GUILD', 'Other-Realm')
        assert(#Sh.pending == 0, #Sh.pending)
        Sh.onMessage(Sh.PREFIX, 'ab:2:2:yz', 'GUILD', 'Other-Realm')
        assert(#Sh.pending == 1 and Sh.pending[1].text == 'FF3|xyz', Sh.pending[1] and Sh.pending[1].text)''')

    def test_the_players_own_server_scan_from_someone_else_is_not_merged(self):
        # Another player read the same server answer a minute later: it holds nothing new.
        run(SHARE + '''fullScan()
        local snap = Sh.snapshot()
        assert(snap and #snap.items > 0)
        snap.at = snap.at + 60
        local merged, why = Sh.merge(snap, 'Other', 'GUILD')
        assert(not merged and why == 'duplicate', tostring(why))''')


if __name__ == "__main__":
    unittest.main()
