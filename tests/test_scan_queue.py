import unittest

from test_addon import SETUP, run


BASE = SETUP + '''
local F, D, A = ForeverFlip, ForeverFlip.Deals, ForeverFlip.AH
F.db.settings.autoVerify = false
enableBrowse()
local function count(name)
    local n = 0
    for _, c in ipairs(calls) do if c[1] == name then n = n + 1 end end
    return n
end
local function keys(n)
    local list = {}
    for i = 1, n do
        local id = 10000 + i
        addItem(id, 'Item ' .. i, 100, 'commodity')
        list[i] = 'c:' .. id
    end
    return list
end
'''


class CheckAllQueueTests(unittest.TestCase):
    def test_prefetch_wait_is_shared_across_the_batch(self):
        run(BASE + """
        local list=keys(3)
        A.keyInfoReady=function() return false end
        D.startBatch('journal',list,false)
        assert(not D.search)
        now=now+2.01
        for _,k in ipairs(list) do
            D.step()
            assert(D.search and D.search.key==k,k)
            answer()
            now=now+0.25
        end
        assert(D.batch.done==3 and D.batch.failed==0)
        """)

    def test_crafting_skips_unlisted_commodities_only_after_a_complete_mixed_answer(self):
        run(BASE + """
        local T=F.Trade
        local list=keys(80)
        addAuction(10001,52,10)
        addAuction(10051,62,20)
        D.startBatch('crafting',list,false)
        assert(D.pre and #D.pre.ids==80)
        browseAnswer()
        D.step()
        assert(D.search.key==list[1] and D.batch.done==0)
        assert(not T.prices[list[20]] and D.pending(list[20]))
        answer()
        assert(D.batch.done==50 and D.batch.settled==49)
        assert(T.prices[list[1]].rows[1].unit==52 and #T.prices[list[2]].rows==0)
        now=now+.25
        D.step()
        assert(D.search.key==list[51])
        answer()
        assert(not D.batch.active and D.batch.done==80 and D.batch.settled==78)
        assert(count('SendSearchQuery')==2 and T.prices[list[51]].rows[1].qty==20)
        assert(not D.pending() and not D.get(list[51]))
        """)

    def test_price_check_empty_or_failed_response_falls_back_to_real_search(self):
        for result in ('empty','failed','foreign'):
            with self.subTest(result=result):
                run(BASE + """
                local list=keys(51)
                local result='""" + result + """'
                D.startBatch('journal',list,false)
                assert(D.pre)
                if result=='foreign' then D.onForeignBrowse() end
                if result=='failed' then fire('AUCTION_HOUSE_BROWSE_FAILURE') else browseAnswer() end
                D.step()
                assert(D.search and D.search.key==list[1] and D.batch.done==0)
                assert(not F.Trade.prices[list[2]])
                """)

    def test_negative_scan_cannot_replace_newer_live_prices(self):
        run(BASE + """
        local k='c:10'
        F.Scan.last={scope=F.Engine.scope(),at=now-20,listed={}}
        F.Trade.prices[k]={rows={{unit=80,qty=3}},at=now-10}
        assert(not F.Scan.notListed(k))
        D.startBatch('crafting',{k},false)
        assert(D.search and D.search.key==k and F.Trade.prices[k].rows[1].unit==80)
        """)

    def test_nested_sweep_preserves_versions_for_the_remaining_callbacks(self):
        run(BASE + '''
        local outer,inner
        local gear='g:20:northern shortsword of healing'
        D.enqueue('i:30',function()
            local rows={['northern shortsword of healing']={{unit=80,qty=1}}}
            D.shareSweep(20,'other',rows,{{itemID=20,itemSuffix=1}})
        end)
        D.enqueue('i:30',function() outer=D.versions end)
        D.enqueue(gear,function() inner=D.versions end)
        fire('ITEM_SEARCH_RESULTS_UPDATED',{itemID=30,itemLevel=5,itemSuffix=0})
        assert(inner and inner[1].itemID==20 and inner[1].itemSuffix==1)
        assert(outer and outer[1].itemID==30 and outer[1].itemLevel==5)
        ''')

    def test_price_rejections_and_automatic_checks_survive_wallet_gains(self):
        for automatic, present in [(False, True), (True, True), (True, False)]:
            with self.subTest(automatic=automatic, present=present):
                run(BASE + '''
                fullScan()
                local key, last = 'c:10', F.Scan.last
                assert(D.get(key) and F.Trade.scanPrice(key))
                last.waitVendor[10] = {last.groups[key]}
                auctions = {}
                ''' + ('addAuction(10,5000,8)' if present else '') + '''
                ''' + ('now=now+D.QUICK_AGE+1; assert(D.quickCheck(now))' if automatic else
                       "assert(D.startBatch('deals:all',{key,'i:30'},true)==2)") + '''
                browseAnswer()
                D.step()
                assert(not D.get(key) and not F.Trade.scanPrice(key))
                F.Scan.itemLoaded(10)
                money = money + 100
                F.Scan.onMoney()
                assert(F.Scan.repricing)
                while F.Scan.repricing do F.Scan.step() end
                assert(not D.get(key))
                D.verifyCallback(key,{{unit=60,qty=5}},true)
                assert(D.get(key).verified and F.Trade.scanPrice(key).rows[1].unit==60)
                ''')

    def test_manual_callback_and_batch_share_a_single_evaluation(self):
        for early in (True, False):
            with self.subTest(early=early):
                run(BASE + '''
                local evaluated, notified, evaluate = 0, 0, D.evaluate
                D.evaluate = function(...)
                    evaluated = evaluated + 1
                    return evaluate(...)
                end
                D.startBatch('deals:all', {'c:10','i:30'}, true)
                ''' + ('' if early else 'browseAnswer(); D.step()') + '''
                local function checked(deal)
                    assert(deal and deal.key=='c:10' and deal.verified)
                    notified = notified + 1
                end
                assert(D.verify('c:10',checked))
                assert(D.search.key=='c:10')
                answer()
                assert(evaluated==1 and notified==1 and D.batch.done==1)
                ''')

    def test_malformed_gear_results_cannot_remove_a_deal(self):
        run(BASE + '''
        fullScan()
        local key = F.Util.key('gear',20,'Northern Shortsword of Nature Protection')
        assert(D.get(key) and D.verify(key))
        assert(D.search.phase=='browse')
        C_AuctionHouse.GetBrowseResults=function()
            return {{itemKey={itemID=999},totalQuantity=1}}
        end
        browseAnswer()
        assert(not D.search and D.get(key) and not D.get(key).verified)
        ''')

    def test_partial_gear_pages_cannot_prove_an_ending_is_absent(self):
        run(BASE + '''
        fullScan()
        local key = F.Util.key('gear',20,'Northern Shortsword of Nature Protection')
        assert(D.get(key) and D.verify(key))
        C_AuctionHouse.HasFullBrowseResults=function() return false end
        for i=1,4 do
            assert(D.search.phase=='browse')
            browseAnswer()
        end
        assert(not D.search and D.get(key) and not D.get(key).verified)
        assert(count('RequestMoreBrowseResults')==3 and count('SendSearchQuery')==0)
        ''')

    def test_absence_invalidates_the_scan_without_pricing_nonexistent_auctions(self):
        run(BASE + '''
        fullScan()
        assert(D.get('c:10'))
        auctions = {}
        local evaluated, evaluate = 0, D.evaluate
        D.evaluate = function(...)
            evaluated = evaluated + 1
            return evaluate(...)
        end
        D.startBatch('deals:all', {'c:10', 'i:30'}, true)
        browseAnswer()
        D.step()
        assert(D.lastBatch.settled == 2 and not D.get('c:10'))
        assert(#F.Scan.last.checkedGroups['c:10'].rows == 0)
        assert(#F.Scan.last.checkedGroups['i:30'].rows == 0)
        assert(evaluated == 0)
        local called = false
        D.verifyCallback('c:10', {}, true, function(deal)
            assert(not deal)
            called = true
        end)
        assert(called and evaluated == 1)
        ''')

    def test_multiple_windows_settle_missing_items_without_waiting_for_exact_searches(self):
        run(BASE + '''
        local list = keys(225)
        list[#list + 1] = list[1]
        assert(D.startBatch('deals:all', list, true) == 225)
        for i, size in ipairs({100, 100, 25}) do
            assert(D.preFlight() and #D.pre.ids == size, i)
            browseAnswer()
            run(0.1)
            assert(D.batch.done == math.min(i * 100, 225))
        end
        assert(D.lastBatch.total == 225 and D.lastBatch.settled == 225)
        assert(not D.batch.active and not D.search and not D.pending())
        assert(count('SearchForItemKeys') == 3 and count('SendSearchQuery') == 0)
        ''')

    def test_exact_results_and_clicks_go_before_the_next_window(self):
        run(BASE + '''
        D.PRE_IDS = 2
        local list = keys(4)
        addAuction(10001, 50, 1)
        D.startBatch('deals:all', list, true)
        browseAnswer()
        run(0.1)
        assert(D.search.key == list[1] and D.batch.done == 0 and D.pending(list[2]))
        D.verify('c:10')
        answer()
        assert(D.batch.done==2 and D.batch.settled==1 and not D.pending(list[2]))
        throttleReady = false
        run(0.3)
        assert(not D.preFlight() and not D.search)
        throttleReady = true
        run(0.1)
        assert(D.search.key == 'c:10' and not D.preFlight())
        answer()
        run(0.3)
        assert(D.preFlight() and D.pre.ids[1] == 10003)
        browseAnswer()
        run(0.1)
        assert(D.lastBatch.settled == 3 and not D.batch.active)
        ''')

    def test_a_short_throttle_at_start_does_not_cost_an_exact_search_per_key(self):
        run(BASE + '''
        local list = keys(35)
        throttleReady = false
        D.startBatch('deals:all', list, true)
        run(0.5)
        assert(D.pending(list[35]) and not D.preFlight() and not D.search)
        throttleReady = true
        run(0.1)
        assert(D.preFlight() and #D.pre.ids == 35)
        browseAnswer()
        run(0.1)
        assert(D.lastBatch.settled == 35 and not D.pending())
        ''')

    def test_a_click_during_the_query_is_shared_with_its_batch_even_with_a_cached_reply(self):
        run(BASE + '''
        local list = keys(3)
        addAuction(10003, 30, 2)
        local evaluated, evaluate = 0, D.evaluate
        D.evaluate = function(...)
            evaluated = evaluated + 1
            return evaluate(...)
        end
        D.startBatch('deals:all', list, true)
        assert(D.preFlight())
        D.verify(list[3])
        assert(D.search.key == list[3] and not D.preFlight())
        answer()
        assert(evaluated == 1, evaluated)
        for i = 1, 2 do
            run(0.3)
            assert(D.search.key == list[i])
            answer()
        end
        assert(not D.batch.active and not D.pending())
        assert(D.batch.done == 3 and D.batch.failed == 0)
        assert(count('SendSearchQuery') == 3)
        ''')

    def test_browse_failure_and_foreign_answers_fall_back_to_exact_checks(self):
        for failure in ("fire('AUCTION_HOUSE_BROWSE_FAILURE')",
                        "D.onForeignBrowse(); browseAnswer()",
                        "D.onPreBrowse({}, true, true)",
                        "C_AuctionHouse.GetBrowseResults = function() error('unavailable') end; browseAnswer()",
                        "C_AuctionHouse.GetBrowseResults = function() return {{itemKey={itemID=10001}}} end; browseAnswer()",
                        "D.onPreBrowse({{id=899,minPrice=5,qty=1}}, true)"):
            with self.subTest(failure=failure):
                run(BASE + '''
                local list = keys(5)
                D.startBatch('deals:all', list, true)
                ''' + failure + '''
                run(0.1)
                assert(not D.preFlight() and D.search.key == list[1])
                for i = 1, 5 do
                    assert(D.search.key == list[i])
                    answer()
                    run(0.3)
                end
                assert(D.lastBatch.settled == 0 and D.lastBatch.failed == 0)
                assert(count('SearchForItemKeys') == 1)
                ''')

    def test_paginated_price_checks_wait_for_the_whole_answer(self):
        run(BASE + '''
        enableBrowse(1)
        local list = keys(3)
        addAuction(10001, 50)
        addAuction(10003, 50)
        D.startBatch('deals:all', list, true)
        browseAnswer()
        D.step()
        assert(D.preFlight() and D.batch.done == 0 and not D.search)
        browseAnswer()
        D.step()
        assert(D.batch.done == 0 and D.pending(list[2]))
        assert(D.search.key == list[1] and D.pending(list[3]))
        answer()
        assert(D.batch.done==2 and D.batch.settled==1 and not D.pending(list[2]))
        ''')

    def test_an_unavailable_next_page_falls_back_to_exact_queries_at_once(self):
        for failure in ("D.PRE_PAGES = 0", "A.browseMore = function() error('unavailable') end"):
            with self.subTest(failure=failure):
                run(BASE + '''
                enableBrowse(1)
                local list = keys(3)
                addAuction(10001, 50)
                addAuction(10003, 50)
                D.startBatch('deals:all', list, true)
                ''' + failure + '''
                browseAnswer()
                D.step()
                assert(not D.preFlight() and not D.batch.settled)
                assert(D.search.key == list[1] and D.pending(list[2]) and D.pending(list[3]))
                ''')

    def test_stopping_precheck_does_not_leave_a_live_query_or_accept_a_late_answer(self):
        run(BASE + '''
        local list = keys(4)
        D.startBatch('deals:all', list, true)
        D.stopAll()
        assert(not D.preFlight() and not D.batch)
        D.startBatch('deals:all', {'c:10','c:40'}, true)
        D.onPreBrowse({}, true)
        run(0.1)
        assert(not D.batch.settled and D.search.key == 'c:10')
        ''')

    def test_pending_empty_rows_wait_and_do_not_erase_a_later_manual_price(self):
        run(BASE + '''
        local list=keys(3)
        F.Scan.notListed=function(k) return k==list[2] end
        D.startBatch('sell',list,false)
        assert(D.pending(list[2]) and not F.Trade.prices[list[2]] and D.batch.done==0)
        now=now+1
        local manual={at=now,rows={{qty=10,unit=333}}}
        F.Trade.prices[list[2]]=manual
        answer()
        assert(F.Trade.prices[list[2]]==manual and not D.pending(list[2]) and D.batch.done==2)
        run(.3)
        assert(D.search.key==list[3])
        answer()
        assert(not D.batch.active and D.batch.done==3)
        ''')

    def test_paginated_listings_resume_when_the_server_is_ready(self):
        run(BASE + '''
        local complete,returned,requested=false,nil,0
        A.rows=function() return {{qty=1,unit=100}},complete,1 end
        A.more=function() requested=requested+1 end
        assert(D.enqueue('c:10',function(k,rows,whole) returned=whole end,nil,nil,nil,nil,true))
        throttleReady=false
        D.onResults(10)
        D.onResults(10)
        D.step()
        assert(not returned and D.search.waitPage and requested==0)
        now=now+.25
        throttleReady=true
        D.step()
        assert(requested==1 and not D.search.waitPage)
        complete=true
        D.onResults(10)
        assert(returned and not D.search)
        ''')

    def test_every_route_counts_even_on_a_filtered_page(self):
        run(BASE + '''
        local list = keys(3)
        D.view = 'vendor'
        D.list = {
            {key=list[1],mode='flip',exit=500,alt={mode='vendor',exit=100}},
            {key=list[2],mode='vendor',exit=100,median={strategy='median',exit=500}},
            {key=list[3],mode='vendor',exit=100},
        }
        for id=10001,10003 do addAuction(id,200,1) end
        D.startBatch('deals:vendor', list, true)
        browseAnswer()
        D.step()
        assert(D.batch.done==0 and D.get(list[3]) and D.pending(list[3]))
        assert(D.search.key == list[1] and D.pending(list[2]))
        answer()
        run(0.3)
        assert(D.search.key==list[2] and D.pending(list[3]))
        answer()
        assert(D.batch.settled == 1 and not D.get(list[3]) and D.batch.done==3)
        ''')

    def test_a_paused_batch_checks_the_current_page_a_bounded_number_of_times(self):
        run(BASE + '''
        F.UI.show('sell')
        D.startBatch('deals:all', keys(250), true)
        if D.preFlight() then fire('AUCTION_HOUSE_BROWSE_FAILURE'); D.step() end
        local reads, screen = 0, F.Engine.screen
        F.Engine.screen = function() reads = reads + 1; return screen() end
        D.step()
        assert(reads < 20, reads)
        assert(not D.search and D.batch.active)
        ''')

    def test_a_quick_scan_retries_dropped_exact_checks_with_the_sniper_off(self):
        run(BASE + '''
        local S = F.Sniper
        assert(S.startQuick())
        S.quick.done = true
        S.candidates = {{key='c:10',score=1}}
        D.step()
        assert(D.search and D.search.key == 'c:10')
        fire('AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED')
        run(0.2)
        assert(S.quick and D.backgroundRetry and not D.search)
        run(2)
        assert(D.search and D.search.key == 'c:10' and not D.backgroundRetry)
        answer()
        run(0.1)
        assert(not S.quick)
        ''')

    def test_automatic_work_does_not_preempt_a_quick_scan(self):
        run(BASE + '''
        fullScan()
        F.db.settings.autoVerify = true
        local S = F.Sniper
        assert(S.startQuick())
        D.step()
        assert(not D.search)
        now = now + D.QUICK_AGE
        D.step()
        assert(not D.search and not D.preFlight())
        S.quick.done = true
        S.candidates = {{key='c:10',score=1}}
        D.step()
        assert(D.search and D.search.source == 'sniper')
        ''')


if __name__ == '__main__':
    unittest.main()
