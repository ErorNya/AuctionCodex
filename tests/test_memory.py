"""Saved data kept small in memory: packed daily records read the same as full ones."""
import unittest

from test_addon import run


class PackedDayTests(unittest.TestCase):
    def test_logout_packs_shared_records_and_keeps_the_others(self):
        run("""
        local F, U = ForeverFlip, ForeverFlip.Util
        local m = F.Data.market(F.db, F.Engine.scope())
        local shared = {d=20000, m=500, min=450, n=3, cm=500, cmin=450}
        local mixed = {d=20001, m=600, min=400, n=3, cm=700, cmin=400, lm=600, lmin=400}
        local own = {d=20002, m=800, min=750, n=4, lm=800, lmin=750}
        m.history["c:2589"] = {days={shared, mixed, own}}
        F.Data.fitSave(F.db, nil)
        assert(shared[1] == 1 and shared.cm == nil and shared.cmin == nil)
        assert(U.dayShared(shared) and U.dayCm(shared) == 500 and U.dayCmin(shared) == 450)
        assert(mixed[1] == 2 and mixed.cm == 700 and mixed.cmin == 400 and U.dayLm(mixed) == 600)
        assert(own[1] == 2 and own.lm == nil and not U.dayShared(own) and U.dayLm(own) == 800 and U.dayLmin(own) == 750)
        assert(U.dayLm(shared) == nil and U.dayCm(own) == nil)
        local both = {d=20003, m=5, min=4, n=1, cm=5, cmin=4, lm=5, lmin=4}
        U.dayPack(both)
        assert(both[1] == 3 and U.dayCm(both) == 5 and U.dayLmin(both) == 4)
        U.dayOpen(both)
        assert(both[1] == nil and both.cm == 5 and both.cmin == 4 and both.lm == 5 and both.lmin == 4)
        assert(F.Data.daySales(shared) == nil)
        local p = F.Market.dayPrices(m.history["c:2589"].days, 20003 * 86400, 30, "cm")
        assert(#p == 2 and p[1].v == 500 and p[2].v == 700)
        p = F.Market.dayPrices(m.history["c:2589"].days, 20003 * 86400, 30, "lm")
        assert(#p == 2 and p[1].v == 600 and p[2].v == 800)
        """)

    def test_a_scan_opens_a_packed_record_before_changing_its_prices(self):
        run("""
        local U = ForeverFlip.Util
        local d = {1, d=20000, m=500, min=450, n=3}
        U.dayOpen(d)
        assert(d[1] == nil and d.cm == 500 and d.cmin == 450)
        d.m, d.min = 300, 200
        assert(U.dayCm(d) == 500 and U.dayCmin(d) == 450)
        """)

    def test_a_shared_scan_merges_into_a_packed_record(self):
        run("""
        local F, U = ForeverFlip, ForeverFlip.Util
        local h = {days={{1, d=20000, m=500, min=450, n=3}}}
        F.Share.mergeDay(h, 20000, {m=520, min=300, n=5}, true)
        local d = h.days[1]
        assert(d.cm == 500 and d.cmin == 450 and d.min == 300 and d.lm == 520 and d.lmin == 300)
        """)


    def test_own_scan_reopens_a_packed_own_record(self):
        run("""
        local U = ForeverFlip.Util
        local d = {2, d=20000, m=500, min=450, n=3}
        U.dayOpen(d)
        assert(d[1] == nil and d.lm == 500 and d.lmin == 450 and d.cm == nil)
        """)


class JoinTests(unittest.TestCase):
    def test_concat_matches_table_concat(self):
        run("""
        local U = ForeverFlip.Util
        local NL = string.char(10)
        assert(U.concat({}, ",") == "" and U.concat({"a"}, ",") == "a" and U.concat({7}) == "7")
        for _, n in ipairs({2, 31, 32, 33, 63, 64, 65, 1023, 1024, 1025, 4096, 40000}) do
            local list = {}
            for i = 1, n do
                list[i] = i % 7 == 0 and "" or tostring(i * 37)
            end
            assert(U.concat(list, NL) == table.concat(list, NL), n)
            assert(U.concat(list) == table.concat(list), n)
            assert(#list == n)
        end
        """)

    def test_joining_a_scan_leaves_little_garbage(self):
        run("""
        local U = ForeverFlip.Util
        local NL = string.char(10)
        local list = {}
        for i = 1, 4096 do
            list[i] = "12345," .. i .. ",250000,0,0,3,0,c,"
        end
        local function garbage(join)
            collectgarbage("collect")
            collectgarbage("stop")
            local before = collectgarbage("count")
            local text = join(list, NL)
            local made = collectgarbage("count") - before
            collectgarbage("restart")
            return made, #text
        end
        garbage(U.concat) -- the first call grows the list it keeps
        local mine, size = garbage(U.concat)
        -- table.concat is not the yardstick: its buffer is the C library's BUFSIZ, 512 bytes on Windows
        -- (620 KB of garbage here) and 8 KB on Linux (436 KB), while U.concat makes 434 KB on both.
        assert(mine < 4 * size / 1024, mine .. " KB for " .. size / 1024 .. " KB of text")
        """)


if __name__ == "__main__":
    unittest.main()
