"""Work spread over frames: scan parts, item answers, mail and Analytics."""

import unittest

from test_addon import QUIET_SETUP, run


class ScanPartsTests(unittest.TestCase):
    def test_a_list_sent_in_parts_is_read_whole(self):
        run(QUIET_SETUP + '''local S = F.Scan
        for i = 1, 60 do addAuction(10, 100 + i, 1) end
        fullScan()
        local full = S.last.total
        now = now + 901; F.db.lastScan = 0
        -- The server sends a tenth of the list, pauses 12 seconds, then the rest.
        local real = C_AuctionHouse.GetNumReplicateItems
        local started = now
        C_AuctionHouse.GetNumReplicateItems = function()
            return now - started < 12 and math.floor(full / 10) or real()
        end
        assert(S.start())
        run(10)
        assert(S.job and S.job.state == 'waiting', 'a part far below the last scan is not read')
        local n = 0
        while S.busy() do run(0.5); n = n + 1; assert(n < 400) end
        assert(S.last.total == full, 'the whole list: ' .. S.last.total .. ' of ' .. full)''')

    def test_a_list_still_growing_at_the_end_of_the_wait_gets_more_time(self):
        run(QUIET_SETUP + '''local S = F.Scan
        for i = 1, 60 do addAuction(10, 100 + i, 1) end
        fullScan()
        local full = S.last.total
        now = now + 901; F.db.lastScan = 0
        local real = C_AuctionHouse.GetNumReplicateItems
        local started = now
        -- A part every 30 seconds until 6 minutes, then the whole list.
        C_AuctionHouse.GetNumReplicateItems = function()
            if now - started >= 360 then return real() end
            return 10 + math.floor((now - started) / 30)
        end
        assert(S.start())
        local n = 0
        while S.busy() do run(1); n = n + 1; assert(n < 900) end
        assert(S.last.total == full, 'waited past 5 minutes for the rest: ' .. S.last.total)''')

    def test_a_list_far_below_the_last_scan_is_never_read(self):
        run(QUIET_SETUP + '''local S = F.Scan
        for i = 1, 60 do addAuction(10, 100 + i, 1) end
        fullScan()
        local before, full = S.last, S.last.total
        now = now + 901; F.db.lastScan = 0
        assert(S.start())
        C_AuctionHouse.GetNumReplicateItems = function() return math.floor(full / 2) + 1 end
        local n = 0
        while S.busy() do run(1); n = n + 1; assert(n < 1200) end
        assert(S.last == before and F.Engine.message == 'scan_partial', 'half of a scan 15 minutes old: a part')''')

    def test_a_house_that_shrank_a_little_or_after_a_break_is_read(self):
        run(QUIET_SETUP + '''local S = F.Scan
        S.last = { scope = F.Engine.scope(), total = 100, at = now }
        assert(not S.isShort(F.Engine.scope(), 90), 'a tenth fewer in 15 minutes: the house')
        assert(S.isShort(F.Engine.scope(), 70), 'under 75%: a part')
        S.last.at = now - S.RECENT - 1
        assert(not S.isShort(F.Engine.scope(), 70), 'after a break the house may have changed more')
        assert(S.isShort(F.Engine.scope(), 40), 'but not to under half')''')

    def test_a_part_of_another_addons_scan_waits_for_the_rest(self):
        run(QUIET_SETUP + '''local S = F.Scan
        for i = 1, 60 do addAuction(10, 100 + i, 1) end
        fullScan()
        local full = S.last.total
        now = now + 901
        local real = C_AuctionHouse.GetNumReplicateItems
        C_AuctionHouse.GetNumReplicateItems = function() return 1024 end
        fire('REPLICATE_ITEM_LIST_UPDATE')
        assert(S.job and S.job.state == 'waiting', 'a part is not read')
        C_AuctionHouse.GetNumReplicateItems = real
        local n = 0
        while S.busy() do run(1); n = n + 1; assert(n < 900) end
        assert(S.last.total == full)''')

    def test_a_partial_answer_does_not_lower_the_measure_of_the_next(self):
        run(QUIET_SETUP + '''local S = F.Scan
        for i = 1, 60 do addAuction(10, 100 + i, 1) end
        fullScan()
        local full = S.last.total
        assert(F.Data.market(F.db, F.Engine.scope()).peak.total == full, 'a complete scan sets the measure')
        -- The server stops at a whole number of its parts: never read; the last complete scan stays.
        local real = C_AuctionHouse.GetNumReplicateItems
        local before = S.last
        now = now + 901; F.db.lastScan = 0
        assert(S.start())
        C_AuctionHouse.GetNumReplicateItems = function() return 1024 end
        run(S.SHORT + 10)
        assert(S.job and S.job.state == 'waiting', 'a part is not read, however quiet')
        local n = 0
        while S.busy() do run(1); n = n + 1; assert(n < 900) end
        assert(S.last == before and F.Engine.message == 'scan_partial', 'not used: ' .. tostring(F.Engine.message))
        assert(S.reference(F.Engine.scope()) == full, 'the measure stays the complete list')
        -- The next answer of the same small size is again held back.
        now = now + 901; F.db.lastScan = 0
        C_AuctionHouse.GetNumReplicateItems = real
        assert(S.start())
        C_AuctionHouse.GetNumReplicateItems = function() return math.floor(full / 10) + 1 end
        run(S.SHORT - 10)
        assert(S.job and S.job.state == 'waiting', 'still a part')
        C_AuctionHouse.GetNumReplicateItems = real''')

    def test_a_whole_number_of_server_parts_is_a_part(self):
        run(QUIET_SETUP + '''local S = F.Scan
        assert(S.isShort(F.Engine.scope(), 54272), '53 parts of 1024: still coming')
        assert(not S.isShort(F.Engine.scope(), 188401), 'a complete list is no multiple')''')

    def test_a_smaller_complete_scan_does_not_lower_the_measure(self):
        run(QUIET_SETUP + '''local S = F.Scan
        local m = F.Data.market(F.db, F.Engine.scope())
        m.peak = { total = 188401, at = now }
        for i = 1, 60 do addAuction(10, 100 + i, 1) end
        S.isShort = function() return false end -- read this small list as complete
        fullScan()
        assert(m.peak.total == 188401, 'kept: ' .. m.peak.total)
        m.peak.at = now - S.PEAK_AGE - 1
        now = now + 901; F.db.lastScan = 0; fullScan()
        assert(m.peak.total == S.last.total, 'an old measure gives way')''')

    def test_sales_measured_from_parts_are_dropped_once(self):
        run(QUIET_SETUP + '''local D = F.Data
        local db = D.open({ salesModel = 3, markets = { R = { peak = { total = 54272, at = now },
            history = { ['c:1'] = { sales = { pairs = 4 }, lots = '1:1:3', lotsAt = now, days = {} } } } } })
        local h = db.markets.R.history['c:1']
        assert(not h.sales and not h.lots and not db.markets.R.peak and db.salesModel == D.SALES_MODEL)''')

class ItemAnswerTests(unittest.TestCase):
    def test_an_answer_under_the_exact_item_key_is_read_there(self):
        run(QUIET_SETUP + '''fullScan()
        F.AH.rows = function(item, key)
            if key and key.itemLevel == 5 then return { { unit = 900, qty = 1, auctionID = 7 } }, true end
            return {}, false
        end
        local got
        T.checkPrice('i:30', function(_, rows, complete) got = { rows = rows, complete = complete } end, true)
        assert(D.search and D.search.key == 'i:30')
        fire('ITEM_SEARCH_RESULTS_UPDATED', { itemID = 30, itemLevel = 5 })
        assert(got and got.complete and #got.rows == 1, 'read under the key the server answered with')''')

    def test_an_item_without_an_answer_is_searched_by_name_next_time(self):
        run(QUIET_SETUP + '''enableBrowse(); fullScan()
        F.AH.search = function() end -- the server never answers the plain search
        T.checkPrice('i:30', function() end, true)
        run(D.FAST_WAIT + 1) -- a check of Check all gives up after D.FAST_WAIT seconds
        assert(D.byName[30], 'remembered')
        run(1)
        assert(D.search and D.search.key == 'i:30' and D.search.phase == 'browse', 'tried again at once by name, like gear')''')

class MailTests(unittest.TestCase):
    def test_a_mail_the_game_keeps_refusing_stops_the_job(self):
        run(QUIET_SETUP + '''inbox = { { sender = 'Auction House', subject = 'Auction expired: Linen Bag', money = 0, items = 1 } }
        AutoLootMailItem = function() end -- the game refuses it
        MailFrame:Show(); fire('MAIL_SHOW'); F.Mail.start()
        run(5)
        assert(not F.Mail.job and F.Engine.message == 'mail_stuck', tostring(F.Engine.message))''')

class AnalyticsInFramesTests(unittest.TestCase):
    def test_a_large_history_is_worked_out_a_slice_per_frame(self):
        run(QUIET_SETUP + '''fullScan()
        local A = F.Analytics
        local history = F.Data.market(F.db, F.Engine.scope()).history
        for i = 1, 3000 do history['i:' .. (6000 + i)] = { scan = { at = now, market = 1000 + i } } end
        A.invalidate()
        local m, working = A.market()
        assert(working, 'not worked out in the call itself')
        local frames = 0
        repeat run(0.05); frames = frames + 1; m, working = A.market() until not working or frames > 500
        assert(not working and m.items >= 3000 and frames > 1, 'ready after ' .. frames .. ' frames')
        A.invalidate()
        local old, again = A.market()
        assert(again and old and old.items >= 3000, 'the previous lists stay on screen meanwhile')''')


if __name__ == "__main__":
    unittest.main()
