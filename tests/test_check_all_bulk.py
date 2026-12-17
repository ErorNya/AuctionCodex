import unittest

from bench_check_all import benchmark
from test_addon import SETUP, run


BULK = SETUP + """
local F, D, A, C = ForeverFlip, ForeverFlip.Deals, ForeverFlip.AH, C_AuctionHouse
enableBrowse()
D.BULK_MIN = 2
local function list(n)
    local keys = {}
    local rows = {}
    for i=1,n do
        local id = 10000+i
        addItem(id,"Linen "..i,100,"commodity")
        addAuction(id,60,5)
        keys[i] = "c:"..id
        rows[i] = {key=keys[i],kind="commodity",id=id,mode="vendor",exit=100,profit=200}
    end
    D.list = rows
    return keys
end
local function begin(keys)
    assert(D.startBatch("deals:all",keys,true,true)==#keys)
    assert(D.batch.bulk)
end
local function finish()
    for i=1,100 do
        if not D.batch.active then return end
        now=now+.2
        if browsePendingNow() then browseAnswer() end
        D.step()
        assert(not D.search)
    end
    error("bulk check did not finish")
end
local function finishLive()
    for i=1,200 do
        if not D.batch.active then
            assert(D.batch.done==D.batch.total and not D.pending())
            return
        end
        now=now+.3
        if D.search and not D.search.waitKey then answer()
        elseif D.pre and browsePendingNow() then browseAnswer() end
        D.step()
    end
    error("listing checks did not finish")
end
"""


class BulkCheckTests(unittest.TestCase):
    def test_many_partial_misses_use_one_more_browse_without_recounting_good_rows(self):
        run(BULK + """
        local keys=list(120)
        local get=C.GetBrowseResults
        C.GetBrowseResults=function()
            local rows=get()
            if not D.pre.wide then
                for _,r in ipairs(rows) do
                    if r.itemKey.itemID%2==0 then r.minPrice,r.totalQuantity=0,0 end
                end
            end
            return rows
        end
        begin(keys)
        browseAnswer()
        D.step()
        D.step()
        browseAnswer()
        D.step()
        D.step()
        assert(D.pre.wide and #D.pre.ids==60 and D.batch.done==60)
        assert(not D.pending(keys[1]) and D.pending(keys[2]))
        finish()
        assert(D.lastBatch.provisional==120 and D.batch.done==120 and D.batch.failed==0)
        """)

    def test_live_gear_screening_at_screenshot_scale(self):
        counts = benchmark(True, size=1147, targets=1, versions=24, live=10)
        self.assertEqual((counts["browse"], counts["verified"], counts["provisional"]), (12, 10, 1137))
        self.assertLessEqual(counts["exact"], 30)

    def test_screenshot_size_recovers_a_refused_query_in_one_house_browse(self):
        run(BULK + """
        enableBrowse(150)
        local keys = list(1147)
        local attempts, rescues, browse = 0, 0, C.SendBrowseQuery
        C.SearchForItemKeys = function() attempts=attempts+1; error('refused') end
        C.SendBrowseQuery = function(q)
            assert(q.searchString=='')
            rescues=rescues+1
            browse(q)
        end
        IsControlKeyDown=function() return true end
        F.UI.checkBatch("deals:all",keys,true)
        finishLive()
        local b=D.lastBatch
        assert(attempts==1 and rescues==1)
        assert(b.total==1147 and b.exact==10 and b.provisional==1137)
        assert(b.failed==0 and b.settled==0)
        assert(F.Trade.canBuy(D.get(keys[1])) and not F.Trade.canBuy(D.get(keys[11])))
        """)

    def test_one_unusable_row_does_not_invalidate_99_usable_rows(self):
        for issue in ("zero", "missing", "bid"):
            with self.subTest(issue=issue):
                run(BULK + """
                local issue='""" + issue + """'
                local keys=list(100)
                local get=C.GetBrowseResults
                C.GetBrowseResults=function()
                    local rows=get()
                    for _,r in ipairs(rows) do
                        if r.itemKey.itemID==10027 then
                            r.minPrice=issue=='missing' and 60 or 0
                            r.totalQuantity=issue=='zero' and 0 or issue=='bid' and 1 or nil
                        end
                    end
                    return rows
                end
                begin(keys)
                browseAnswer()
                D.step()
                assert(D.batch.done==99 and D.batch.provisional==99 and D.search.key==keys[27])
                assert(not D.get(keys[27]).verified and not D.get(keys[27]).provisional)
                assert(not D.get(keys[1]).verified and D.get(keys[1]).provisional)
                finishLive()
                assert(D.get(keys[27]).verified and D.batch.exact==1 and D.batch.failed==0)
                """)

    def test_placeholder_on_a_previous_page_is_recovered_from_the_full_snapshot(self):
        run(BULK + """
        enableBrowse(2)
        local keys=list(5)
        local get=C.GetBrowseResults
        local bad
        C.GetBrowseResults=function()
            local rows=get()
            bad='c:'..rows[1].itemKey.itemID
            rows[1].totalQuantity,rows[1].minPrice=0,0
            return rows
        end
        begin(keys)
        browseAnswer()
        assert(D.pre.count==2 and #D.pre.rows==1)
        finishLive()
        assert(D.get(bad).verified and D.lastBatch.provisional==4 and D.batch.exact==1)
        """)

    def test_manual_check_replaces_a_deferred_automatic_listing_check(self):
        run(BULK + """
        D.PRE_IDS=2
        local keys=list(6)
        D.startBatch('deals:all',keys,true,true,1)
        browseAnswer()
        D.step()
        assert(D.pending(keys[1]) and not D.pending(keys[2]))
        D.verify(keys[1])
        assert(D.search and D.search.key==keys[1])
        answer()
        finishLive()
        assert(D.lastBatch.exact==1 and D.lastBatch.provisional==5)
        assert(D.get(keys[1]).verified and not D.get(keys[1]).provisional)
        """)

    def test_failed_live_checks_are_counted_only_after_retry(self):
        run(BULK + """
        local keys=list(3)
        begin(keys)
        fire("AUCTION_HOUSE_BROWSE_FAILURE")
        D.step()
        for i=1,20 do
            if not D.batch.active then break end
            now=now+D.FAST_WAIT+1
            D.step()
        end
        assert(D.batch.retried and D.batch.done==3 and D.lastBatch.failed==3)
        assert(#D.list==3 and D.lastBatch.exact==0 and D.lastBatch.provisional==0)
        for _,d in ipairs(D.list) do assert(not d.verified and not F.Trade.canBuy(d)) end
        """)

    def test_fast_verification_checks_the_first_surviving_rows_in_display_order(self):
        run(BULK + """
        local keys=list(5)
        D.BULK_LIVE=2
        IsControlKeyDown=function() return true end
        F.UI.checkBatch('deals:all',keys,true)
        finishLive()
        assert(D.get(keys[1]).verified and D.get(keys[2]).verified)
        assert(D.get(keys[3]).provisional and D.get(keys[5]).provisional)
        """)

    def test_interleaved_gear_endings_use_one_browse_per_hundred_versions(self):
        counts = benchmark(True)
        self.assertEqual((counts["browse"], counts["pages"]), (14, 0))
        self.assertEqual((counts["exact"], counts["verified"], counts["provisional"]), (0, 0, 1385))

    def test_slow_page_sequence_renews_the_timeout_only_on_progress(self):
        counts = benchmark(True, size=30, targets=3, gap=1.5, page=15)
        self.assertEqual((counts["browse"], counts["pages"]), (1, 5))
        self.assertEqual((counts["provisional"], counts["verified"]), (90, 0))

    def test_the_same_gear_can_be_fully_verified(self):
        counts = benchmark(False, size=12, versions=16, mixed=False)
        self.assertEqual((counts["exact"], counts["verified"], counts["provisional"]), (60, 60, 0))

    def test_explicit_bulk_requires_deals_and_key_browse_support(self):
        run(BULK + """
        assert(D.canBulk("deals:all",2) and D.canBulk("deals:vendor",2))
        assert(not D.canBulk("deals:all",1))
        assert(not D.canBulk("shop",2) and not D.canBulk("auctions",2))
        C.SearchForItemKeys = nil
        assert(not D.canBulk("deals:all",2))
        """)

    def test_legacy_callers_still_verify_every_survivor(self):
        run(BULK + """
        local keys = list(2)
        D.startBatch("deals:all",keys,true)
        browseAnswer()
        D.step()
        assert(not D.batch.bulk and D.search and D.search.key==keys[1])
        """)

    def test_deduplication_does_not_change_default_mode_or_duplicate_work(self):
        run(BULK + """
        local keys = list(2)
        assert(D.startBatch("deals:all",{keys[1], keys[1], keys[2], keys[2]},true,true)==2)
        finish()
        assert(D.batch.bulk and D.batch.provisional==2 and D.batch.done==2 and D.batch.settled==0)
        assert(D.startBatch("deals:all",{keys[1], keys[1]},true,true)==1)
        assert(not D.batch.bulk and D.search and D.search.key==keys[1])
        """)

    def test_bulk_waits_for_the_scan_and_the_throttle(self):
        run(BULK + """
        local keys = list(6)
        local blocking = true
        F.Scan.blocking = function() return blocking end
        begin(keys)
        for i=1,10 do now=now+1; D.step() end
        assert(not D.pre and not D.search and D.batch.done==0)
        blocking,throttleReady = false,false
        for i=1,4 do now=now+1; D.step() end
        assert(not D.pre and not D.search and D.pending(keys[6]))
        throttleReady = true
        finish()
        assert(D.batch.failed==0 and D.lastBatch.provisional==6)
        """)

    def test_live_minimum_is_never_an_actionable_lot(self):
        run(BULK + """
        local keys = list(5)
        local d = D.list[1]
        d.verified, d.cost, d.qty = now-10, 300, 5
        d.alt = {mode="flip",exit=200,verified=d.verified}
        d.median = {strategy="median",mode="flip",exit=500,verified=d.verified}
        d.others = {{mode="shop",exit=1000,verified=d.verified}}
        for _, r in ipairs(auctions) do
            if r.item==10001 then r.buyout=120*r.count end
            if r.item==10002 then r.buyout=100*r.count end
        end
        table.remove(auctions)
        begin(keys)
        finish()
        assert(D.get(keys[1]) and d.qty==5 and d.cost==300)
        for _,route in ipairs({d,d.alt,d.median,d.others[1]}) do
            assert(route.provisional and not route.verified and not F.Trade.canBuy(route))
        end
        assert(not D.get(keys[2]) and not D.get(keys[5]))
        assert(D.lastBatch.bulk and D.lastBatch.provisional==3 and D.lastBatch.settled==2)
        assert(D.batch.done==5 and D.batch.failed==0 and not D.pending())
        """)

    def test_shop_bounds_are_inclusive_across_all_routes(self):
        for mode in ("bulk", "quick", "exact"):
            with self.subTest(mode=mode):
                run(BULK + """
                local mode='""" + mode + """'
                local keys = list(4)
                for i,d in ipairs(D.list) do
                    d.exit = 60
                    d.others = {{mode="shop",exit=10,shopMax=i==4 and 59 or 60}}
                end
                D.list[1].others[1].exit = 60
                D.list[1].others[1].shopMax = nil
                D.list[2].mode = "shop"
                if mode=="bulk" then
                    begin(keys)
                    finish()
                    assert(D.lastBatch.provisional==3 and D.lastBatch.settled==1)
                elseif mode=="quick" then
                    now=now+D.QUICK_AGE+1
                    assert(D.quickCheck(now))
                    browseAnswer()
                    D.step()
                else
                    D.startBatch("deals:all",keys,true)
                    browseAnswer()
                    D.step()
                    assert(D.search and D.search.key==keys[1] and D.batch.done==0 and D.pending(keys[4]))
                    D.verifyCallback=function() end
                    finishLive()
                    assert(D.batch.settled==1)
                end
                assert(#D.list==3 and not D.get(keys[4]))
                """)

    def test_whole_stack_prices_do_not_rule_out_individual_items(self):
        run(BULK + """
        local keys = list(2)
        keys[3] = "i:30"
        D.list[3] = {key="i:30",mode="vendor",exit=1000,kind="item",id=30}
        begin(keys)
        finish()
        assert(D.get("i:30").provisional and D.lastBatch.provisional==3)
        """)

    def test_no_reply_never_deletes_or_marks_checked_before_live_recovery(self):
        for issue in ("failure", "foreign", "timeout", "malformed", "throw"):
            with self.subTest(issue=issue):
                run(BULK + """
                local keys = list(5)
                F.db.settings.autoVerify = true
                local issue = '""" + issue + """'
                if issue=="throw" then C.SearchForItemKeys = function() error("unavailable") end end
                begin(keys)
                if issue=="failure" then fire("AUCTION_HOUSE_BROWSE_FAILURE")
                elseif issue=="foreign" then D.onForeignBrowse(); browseAnswer()
                elseif issue=="timeout" then now=now+D.PRE_WAIT+1
                elseif issue=="malformed" then
                    C.GetBrowseResults = function() return {{itemKey={itemID=10001},minPrice=1}} end
                    browseAnswer()
                end
                D.step()
                assert(D.batch.active and D.batch.failed==0 and D.batch.done==0)
                assert(D.search and #D.requests==#keys-1 and #D.list==#keys)
                for _,d in ipairs(D.list) do assert(not d.provisional and not d.verified) end
                finishLive()
                assert(D.lastBatch.exact==5 and D.batch.failed==0)
                for _,d in ipairs(D.list) do assert(d.verified and not d.provisional) end
                """)

    def test_manual_exact_while_bulk_is_pending_wins(self):
        run(BULK + """
        local keys = list(5)
        begin(keys)
        local called=0
        assert(D.verify(keys[3],function(deal)
            assert(deal and deal.verified)
            called=called+1
        end))
        assert(D.search.key==keys[3])
        answer()
        finish()
        assert(called==1 and D.batch.done==#keys)
        assert(D.get(keys[3]).verified and not D.get(keys[3]).provisional)
        assert(#D.list==#keys)
        """)

    def test_an_existing_exact_request_is_shared_and_not_demoted(self):
        run(BULK + """
        local keys=list(7)
        assert(D.verify(keys[3]))
        begin(keys)
        assert(not D.pre and D.search and D.search.key==keys[3])
        answer()
        finish()
        assert(D.get(keys[3]).verified and D.lastBatch.provisional==6)
        assert(D.batch.done==7 and D.batch.failed==0 and not D.pending())
        """)

    def test_completed_browse_is_not_sent_again_when_a_click_arrives_before_the_next_step(self):
        run(BULK + """
        local keys = list(5)
        begin(keys)
        browseAnswer()
        assert(D.verify(keys[1]))
        D.step()
        assert(D.batch.done==4 and not browsePendingNow() and D.search.key==keys[1])
        answer()
        assert(D.batch.done==5 and not D.batch.active and D.get(keys[1]).verified)
        """)

    def test_repeated_drops_of_a_promoted_check_finish_only_that_key(self):
        run(BULK + """
        local keys=list(5)
        begin(keys)
        browseAnswer()
        assert(D.verify(keys[3]))
        for i=1,20 do
            if D.search then
                assert(D.search.key==keys[3])
                D.onDropped()
            end
            now=now+3
            D.step()
            if not D.batch.active then break end
        end
        assert(not D.batch.active and D.batch.failed==1 and D.batch.provisional==4)
        assert(D.batch.done==#keys and #D.list==#keys and not D.pending())
        """)

    def test_newer_native_search_is_never_overwritten_by_the_browse(self):
        run(BULK + """
        local keys=list(3)
        table.remove(auctions)
        begin(keys)
        D.verifyCallback(keys[3],{{unit=60,qty=5}},true)
        assert(D.get(keys[3]).verified)
        finish()
        assert(D.get(keys[3]).verified and D.lastBatch.provisional==2 and D.batch.done==3)
        """)

    def test_provisional_candidates_become_ready_only_after_their_exact_search(self):
        run(BULK + """
        local keys=list(2)
        begin(keys)
        finish()
        assert(not F.Trade.canBuy(D.get(keys[2])))
        F.Trade.prepareBuy(keys[2])
        assert(D.search and D.search.key==keys[2])
        answer()
        assert(D.get(keys[2]).verified and not D.get(keys[2]).provisional)
        assert(F.Trade.canBuy(D.get(keys[2])))
        """)

    def test_cancelled_browse_cannot_replay_after_reopening(self):
        run(BULK + """
        local keys=list(7)
        begin(keys)
        D.clear()
        browseAnswer()
        D.step()
        assert(not D.batch and not D.pending() and #D.list==7 and not D.list[1].provisional)
        assert(A.foreignRecent())
        """)

    def test_no_bulk_progress_without_a_complete_page_set(self):
        run(BULK + """
        enableBrowse(2)
        local keys = list(5)
        begin(keys)
        throttleReady = false
        browseAnswer()
        D.step()
        assert(D.batch.done==0 and not browsePendingNow())
        throttleReady = true
        finish()
        assert(D.batch.provisional==#keys and D.batch.failed==0)
        """)

    def test_stalled_page_does_not_validate_a_partial_listing(self):
        run(BULK + """
        enableBrowse(2)
        local keys = list(7)
        begin(keys)
        browseAnswer()
        now=now+D.PRE_WAIT+1
        D.step()
        assert(D.batch.active and D.batch.done==0 and D.batch.provisional==0)
        assert(#D.list==7 and D.search and D.pending())
        finishLive()
        assert(D.lastBatch.exact==7 and D.lastBatch.failed==0)
        """)

    def test_duplicates_do_not_consume_pages_and_a_truncated_replacement_removes_nothing(self):
        run(BULK + """
        enableBrowse(2)
        local keys = list(7)
        begin(keys)
        browseAnswer()
        for i=1,10 do fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
        assert(D.pre.pages==1 and not D.pre.overflow)
        C.GetBrowseResults = function() return {} end
        C.HasFullBrowseResults = function() return true end
        fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        D.step()
        assert(#D.list==7 and D.batch.done==0 and D.batch.active)
        finishLive()
        assert(D.lastBatch.exact==7)
        """)

    def test_only_the_requested_keys_of_each_group_change(self):
        run(BULK + """
        local keys = list(7)
        D.PRE_IDS = 2
        begin({keys[1],keys[3],keys[5],keys[7]})
        browseAnswer()
        D.step()
        assert(D.batch.done==2 and not D.pending(keys[1]) and D.pending(keys[5]))
        assert(D.list[1].provisional and not D.list[2].provisional and not D.list[5].provisional)
        finish()
        for i,d in ipairs(D.list) do assert((d.provisional~=nil)==(i%2==1)) end
        assert(D.batch.done==4 and D.batch.provisional==4)
        """)

    def test_excess_pages_are_retried_with_smaller_groups(self):
        run(BULK + """
        enableBrowse(2)
        D.PRE_PAGES = 1
        local keys = list(11)
        begin(keys)
        finish()
        assert(D.batch.provisional==#keys and D.batch.failed==0)
        """)

    def test_failure_does_not_prevent_later_groups(self):
        run(BULK + """
        D.PRE_IDS = 2
        local keys = list(5)
        begin(keys)
        fire("AUCTION_HOUSE_BROWSE_FAILURE")
        D.step()
        finishLive()
        assert(D.batch.done==5 and D.batch.failed==0 and D.batch.provisional==3)
        assert(D.lastBatch.exact==2)
        """)


class BulkPriceRegressionTests(unittest.TestCase):
    def test_initial_added_event_only_contains_the_last_page(self):
        run(BULK + """
        local keys = list(2)
        local rows = {}
        for i=1,2 do
            rows[i] = {itemKey={itemID=10000+i},minPrice=60,totalQuantity=5}
        end
        C.GetBrowseResults = function() return rows end
        C.HasFullBrowseResults = function() return true end
        begin(keys)
        fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",{rows[2]})
        D.step()
        assert(D.lastBatch.provisional==2 and #D.list==2 and D.batch.failed==0)
        """)

    def test_invalid_full_snapshot_after_an_added_event_cannot_rule_out_a_deal(self):
        for snapshot in ("error('unavailable')", "return {}", "return {{itemKey={itemID=10001}},row}"):
            with self.subTest(snapshot=snapshot):
                run(BULK + """
                local keys = list(2)
                local row = {itemKey={itemID=10002},minPrice=60,totalQuantity=5}
                C.GetBrowseResults = function() """ + snapshot + """ end
                C.HasFullBrowseResults = function() return true end
                begin(keys)
                fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",{row})
                D.step()
                assert(#D.list==2 and D.batch.failed==0 and D.batch.active)
                assert(D.search.key==keys[1] and not D.list[1].verified)
                local kept = D.batch.provisional
                finishLive()
                assert(D.lastBatch.exact==2-kept and D.batch.failed==0)
                """)

    def test_a_raised_shopping_maximum_supersedes_the_stored_deal(self):
        run(BULK + """
        local key = "c:10"
        assert(F.Shopping.add(key,80,5,"Linen Cloth"))
        D.verifyCallback(key,{{unit=60,qty=5}},true)
        local previous = D.get(key,"all")
        assert(D.route(previous,"shop").shopMax==80 and D.route(previous,"vendor").exit==100)
        assert(F.Shopping.add(key,150,5,"Linen Cloth"))
        auctions = {}
        addAuction(10,120,5)
        begin({key,"i:30"})
        finish()
        local shop = D.route(D.get(key,"all"),"shop")
        assert(shop and shop.provisional and not F.Trade.canBuy(shop))
        """)

    def test_eliminate_only_the_route_whose_price_no_longer_qualifies(self):
        run(BULK + """
        local key = "c:10"
        assert(F.Shopping.add(key,150,5,"Linen Cloth"))
        D.verifyCallback(key,{{unit=60,qty=5}},true)
        local previous = D.get(key,"all")
        assert(D.route(previous,"vendor") and D.route(previous,"shop"))
        auctions = {}
        addAuction(10,120,5)
        begin({key,"i:30"})
        finish()
        local current = D.get(key,"all")
        assert(not D.route(current,"vendor"))
        local shop = D.route(current,"shop")
        assert(shop and shop.provisional and not shop.verified)
        """)

    def test_distinct_gear_endings_use_their_own_minima_unless_an_aggregate_can_match(self):
        for ambiguity in ("none", "aggregate", "mixed", "name", "ending"):
            with self.subTest(ambiguity=ambiguity):
                run(BULK + """
                local ambiguity = '""" + ambiguity + """'
                F.db.gearEndings = {[20]={
                    [101]="northern shortsword of healing",
                    [102]="northern shortsword of nature protection"
                }}
                F.Util.endingsChanged()
                local keys = {"g:20:#101","g:20:#102"}
                D.list = {}
                for i,key in ipairs(keys) do
                    D.list[i] = {key=key,id=20,kind="gear",mode="vendor",exit=1000}
                end
                local function price(suffix, unit)
                    return {itemKey={itemID=20,itemLevel=18,itemSuffix=suffix},minPrice=unit,totalQuantity=1}
                end
                local rows = {price(101,350),price(102,5000)}
                if ambiguity=="aggregate" then rows[3] = price(0,200) end
                local v = {l=18,s=101}
                if ambiguity=="mixed" then v.mixed=true end
                if ambiguity=="ending" then v.e=F.db.gearEndings[20][102] end
                if ambiguity=="name" then
                    C.GetItemKeyInfo = function(k)
                        return {isEquipment=true,itemName=F.db.gearEndings[20][102]}
                    end
                end
                F.db.itemKeys = {[20]={at=now,list={v}}}
                C.GetBrowseResults = function() return rows end
                C.HasFullBrowseResults = function() return true end
                begin(keys)
                browseAnswer()
                D.step()
                assert(D.get(keys[1]).provisional)
                if ambiguity~="none" then
                    assert(D.get(keys[2]).provisional and D.lastBatch.provisional==2)
                    assert(not D.get(keys[2]).browseUnit)
                else
                    assert(D.get(keys[2]) and D.search.key==keys[2] and D.batch.provisional==1)
                    assert(not D.get(keys[2]).verified and not D.get(keys[2]).provisional)
                end
                """)

    def test_summary_excludes_keys_removed_by_a_newer_exact_result(self):
        run(BULK + """
        local keys = list(2)
        begin(keys)
        D.verifyCallback(keys[1],{},true)
        finish()
        assert(#D.list==1 and D.get(keys[2]).provisional)
        assert(D.batch.done==2 and D.batch.failed==0 and D.lastBatch.provisional==1)
        """)
