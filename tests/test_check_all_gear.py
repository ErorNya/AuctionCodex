import unittest

from test_addon import SETUP, run


GEAR = SETUP + '''
local F, C, D, A = ForeverFlip, C_AuctionHouse, ForeverFlip.Deals, ForeverFlip.AH
enableBrowse()
local nature = 'northern shortsword of nature protection'
local healing = 'northern shortsword of healing'
F.db.gearEndings = {[20]={[101]=nature, [102]=healing, [103]=nature}}
F.Util.endingsChanged()
local function cached(...)
    F.db.itemKeys = {[20]={at=now,list={...}}}
end
local function key(suffix)
    return {itemID=20,itemLevel=18,itemSuffix=suffix}
end
local function target(suffix)
    return 'g:20:#'..suffix
end
'''


class CheckAllGearTests(unittest.TestCase):
    def test_missing_base_key_cannot_remove_a_gear_ending(self):
        for mode in ("exact", "quick"):
            with self.subTest(mode=mode):
                run(GEAR + '''
                local mode="''' + mode + '''"
                D.list={{key=target(101),id=20,kind='gear',mode='vendor',exit=10000}}
                C.GetBrowseResults=function() return {} end
                C.HasFullBrowseResults=function() return true end
                if mode=="quick" then
                    now=now+D.QUICK_AGE+1
                    assert(D.quickCheck(now))
                else
                    D.startBatch('deals:all',{target(101),'c:10'},true)
                end
                browseAnswer()
                D.step()
                assert(D.get(target(101)) and not D.get(target(101)).verified)
                if mode=="exact" then assert(D.search and D.search.key==target(101)) end
                ''')

    def test_bulk_queries_live_gear_keys_and_does_not_cache_empty_aggregate(self):
        run(GEAR + '''
        D.BULK_MIN=2
        cached({l=17,s=102}, {l=18,s=101})
        local query, rows
        C.SearchForItemKeys=function(keys) query=keys end
        C.GetBrowseResults=function() return rows end
        C.HasFullBrowseResults=function() return true end
        D.list={}
        for i=1,2 do D.list[i]={key=target(100+i),kind='gear',id=20,mode='vendor',exit=10000} end
        D.startBatch('deals:all',{target(101),target(102)},true,true)
        assert(#query==2 and query[1].itemLevel==18 and query[1].itemSuffix==101)
        assert(query[2].itemLevel==17 and query[2].itemSuffix==102)
        rows={{itemKey=key(0),minPrice=0,totalQuantity=0}}
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        D.step()
        assert(#D.list==2 and #F.db.itemKeys[20].list==2)
        assert(D.search and D.search.key==target(101))
        assert(D.batch.done==0 and not D.list[1].verified)
        ''')

    def test_unavailable_cached_plain_version_does_not_hold_up_live_gear(self):
        run(GEAR + '''
        cached({l=0,s=0},{l=18,s=101})
        local plain={itemID=20,itemLevel=0,itemSuffix=0}
        C.GetBrowseResults=function()
            return {{itemKey=plain,minPrice=0,totalQuantity=0},{itemKey=key(101),minPrice=100,totalQuantity=1}}
        end
        C.HasFullBrowseResults=function() return true end
        D.list={{key=target(101),id=20,kind='gear',mode='vendor',exit=1000}}
        D.startBatch('deals:all',{target(101)},true)
        browseAnswer()
        assert(D.search and #D.search.keys==1 and D.search.keys[1].itemSuffix==101)
        ''')

    def test_only_a_complete_set_of_recent_explicit_prices_can_skip_the_version_query(self):
        for variant in ("complete", "expired", "missing", "foreign", "zero"):
            with self.subTest(variant=variant):
                run(GEAR + '''
                local variant = "''' + variant + '''"
                local suffix = variant=="zero" and 0 or 103
                cached({l=18,s=101}, {l=18,s=suffix})
                D.list = {{key=target(101),id=20,kind="gear",mode="vendor",exit=1000}}
                local calls = 0
                C.SearchForItemKeys = function() calls=calls+1 end
                C.HasFullBrowseResults = function() return true end
                C.GetBrowseResults = function()
                    local rows = {{itemKey=key(101),minPrice=100,totalQuantity=1}}
                    if variant~="missing" then
                        rows[2] = {itemKey=key(suffix),minPrice=5000,totalQuantity=1}
                    end
                    return rows
                end
                D.startBatch('deals:median',{target(101),'i:30'},true)
                if variant=="foreign" then D.onForeignBrowse() end
                fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
                if variant=="expired" then now=now+D.VERSION_FRESH end
                D.step()
                if variant=="complete" then
                    assert(calls==1 and D.search.phase=='keys' and #D.search.keys==1)
                    assert(D.search.keys[1].itemSuffix==101)
                else
                    assert(calls==2 and D.search.phase=='prices')
                end
                ''')

    def test_an_unexpected_version_cannot_remove_the_requested_ending(self):
        run(GEAR + '''
        cached({l=18,s=101}, {l=18,s=103})
        D.list = {{key=target(101),id=20,kind="gear",mode="vendor",exit=1000}}
        D.startBatch('deals:median',{target(101)},true)
        assert(D.search.phase=="prices")
        C.HasFullBrowseResults = function() return true end
        C.GetBrowseResults = function()
            return {{itemKey=key(0),minPrice=5000,totalQuantity=1}}
        end
        browseAnswer()
        assert(D.search and #D.search.keys==2 and D.get(target(101)))
        assert(not D.versionSeen[20])
        ''')

    def test_skip_only_known_other_endings_and_keep_all_matching_levels(self):
        run(GEAR + '''
        cached({l=17,s=102}, {l=17,s=101}, {l=18,s=101}, {l=18,s=103}, {l=18,s=104}, {l=0,s=0})
        local keys, every = A.cachedKeys(F.Util.parseKey(target(101)))
        assert(not every and #keys == 5)
        assert(keys[1].itemLevel==17 and keys[2].itemLevel==18)
        assert(keys[3].itemSuffix==103 and keys[4].itemSuffix==104 and keys[5].itemSuffix==0)
        cached({l=17,s=102}, {l=18,s=104})
        keys, every = A.cachedKeys(F.Util.parseKey(target(101)))
        assert(every and #keys==2)
        ''')

    def test_mixed_versions_and_conflicting_links_stay_in_the_search(self):
        run(GEAR + '''
        cached({l=18,s=101}, {l=18,s=102}, {l=19,s=102,e=nature})
        local _, _, mixed = A.versionRows(key(102))
        assert(mixed)
        local keys, every = A.cachedKeys(F.Util.parseKey(target(101)))
        assert(every and #keys==3)
        ''')

    def test_one_result_read_per_auction_preserves_mixed_rows_and_sellers(self):
        run(GEAR + '''
        cached({l=18,s=101})
        local read, original, result = 0, C.GetItemSearchResultInfo
        C.GetItemSearchResultInfo = function(k,i)
            read = read + 1
            local r = original(k,i)
            r.owners = {'Merchant'}
            if r.buyoutAmount==800 then r.containsAccountItem = true end
            return r
        end
        D.enqueue(target(101), function(_, rows, complete) result = complete and rows end)
        fire('ITEM_SEARCH_RESULTS_UPDATED',key(101))
        assert(result and #result==1 and result[1].unit==3000)
        assert(result[1].owner=='Merchant' and result[1].searchKey.itemSuffix==101)
        assert(read==5, read)
        ''')

    def test_mixed_versions_are_read_once_and_answer_each_ending_in_table_order(self):
        for level, queries in ((0, 1), (18, 2)):
            with self.subTest(level=level):
                run(GEAR + f"local level,expected={level},{queries} " + '''
        local first,last=target(101),target(102)
        cached({l=level,s=0,mixed=true})
        local original, sent, answers, seen = C.SendSearchQuery, 0, {}, {}
        C.SendSearchQuery=function(k,...)
            if k.itemID==20 then sent=sent+1 end
            return original(k,...)
        end
        local info=C.GetItemSearchResultInfo
        C.GetItemSearchResultInfo=function(k,i)
            local r=info(k,i)
            r.owners={r.buyoutAmount==400 and 'Healer' or 'Nature'}
            return r
        end
        D.verifyCallback=function(k,rows,complete)
            assert(complete and rows)
            answers[#answers+1]=k
            seen[k]=rows
        end
        D.startBatch('deals:median',{first,'c:10',last},true)
        for i=1,20 do
            now=now+.3
            if D.browsing() then browseAnswer()
            elseif D.search and not D.search.waitKey then answer() end
            D.step()
            if not D.batch.active then break end
        end
        assert(D.batch.done==3 and D.batch.failed==0 and not D.batch.active)
        assert(sent==expected and D.batch.reused==1,sent)
        assert(answers[1]==first and answers[2]=='c:10' and answers[3]==last)
        assert(#seen[first]==2 and seen[first][1].unit==800 and seen[first][1].owner=='Nature')
        assert(#seen[last]==2 and seen[last][1].unit==400 and seen[last][1].owner=='Healer')
        ''')

    def test_partial_gear_sweeps_reuse_only_fresh_complete_matching_versions(self):
        for case in ('match','expired','manual','foreign','missing','partial','newer','purchase','promoted'):
            with self.subTest(case=case):
                run(GEAR + f'local scenario="{case}" ' + '''
                local first,last=target(101),target(102)
                cached({l=18,s=0,mixed=true}, {l=18,s=101}, {l=18,s=102})
                A.canSearchKeys=function() return false end
                local sent,results,order,original={}, {}, {}, C.SendSearchQuery
                C.SendSearchQuery=function(k,...)
                    if k.itemID==20 then
                        sent[k.itemSuffix]=(sent[k.itemSuffix] or 0)+1
                    end
                    return original(k,...)
                end
                local function rows(k)
                    local function lot(id,p,name)
                        return {itemKey=k,auctionID=id,itemLink=link(20,name),quantity=1,
                            buyoutAmount=p,owners={'Shop'..id}}
                    end
                    if k.itemSuffix==101 then return {lot(20,300,nature)} end
                    if k.itemSuffix==102 then return {lot(30,400,healing),lot(40,200,healing)} end
                    if scenario=='missing' and sent[0]==1 then return {lot(10,100,nature)} end
                    return {lot(10,100,nature),lot(40,200,healing),lot(50,150,healing)}
                end
                C.GetNumItemSearchResults=function(k) return #rows(k) end
                C.GetItemSearchResultInfo=function(k,i) return rows(k)[i] end
                C.HasFullItemSearchResults=function(k)
                    return scenario~='partial' or k.itemSuffix~=0 or sent[0]~=1
                end
                C.RequestMoreItemSearchResults=function() return false end
                D.verifyCallback=function(k,r,whole)
                    if not r or not whole then return end
                    results[k]=r
                    order[#order+1]=k
                end
                if scenario=='partial' then
                    D.list={{key=first,kind='gear',id=20,mode='vendor',exit=50}}
                    D.VERSION_QUERY=100
                end
                assert(D.startBatch('deals:all',{first,'c:10',last},true))
                local ran,joined
                for i=1,60 do
                    now=now+.3
                    if D.browsing() then browseAnswer()
                    elseif D.search and not D.search.waitKey then answer() end
                    if results[first] and not ran then
                        ran=true
                        if scenario=='expired' then now=now+D.VERSION_FRESH end
                        if scenario=='foreign' then D.batch.versions[20]['18:0'].scope='different' end
                        if scenario=='manual' then assert(D.verify(last)) end
                        if scenario=='newer' then D.versionSeen[20]={at=now+1} end
                        if scenario=='purchase' then
                            local save=D.verify
                            D.verify=function() end
                            D.afterPurchase({key=first,id=20})
                            D.verify=save
                        end
                    end
                    D.step()
                    if scenario=='promoted' and D.search and D.search.reused and not joined then
                        joined=true
                        assert(F.Trade.checkPrice(last,function(_,r,ok) assert(r and ok and #r==3) end))
                    end
                    if not D.batch.active then break end
                end
                assert(D.batch.done==3 and D.batch.failed==0 and not D.batch.active, D.batch.done)
                assert(not D.batch.versions)
                assert(results[first] and #results[first]==2)
                assert(results[last] and #results[last]==3)
                assert(results[last][1].unit==150 and results[last][1].owner=='Shop50' and
                    results[last][1].searchKey.itemSuffix==0)
                assert(results[last][3].unit==400 and results[last][3].searchKey.itemSuffix==102)
                if scenario~='manual' then assert(order[1]==first and order[2]=='c:10' and order[3]==last) end
                if scenario=='promoted' then assert(joined) end
                assert(sent[0]==(scenario=='match' and 1 or 2),tostring(sent[0]))
                assert(sent[101]==1 and sent[102]==(scenario=='promoted' and 2 or 1))
                ''')

    def test_a_complete_sweep_reaches_later_windows_without_repeating_exact_queries(self):
        run(GEAR + '''
        F.db.gearEndings = {}
        F.Util.endingsChanged()
        local first, last = 'g:20:'..nature, 'g:20:'..healing
        cached({l=18,s=101}, {l=18,s=102})
        D.PRE_IDS = 1
        local replies, exact, verified, order = {}, {}, {}, {}
        C.SearchForItemKeys = function(query)
            replies = {}
            for _, k in ipairs(query) do
                if k.itemID==20 then
                    for _,n in ipairs({101,102}) do
                        if k.itemSuffix==0 or k.itemSuffix==n then
                            replies[#replies+1] = {itemKey=key(n),minPrice=100,totalQuantity=1}
                        end
                    end
                end
            end
        end
        C.HasFullBrowseResults = function() return true end
        C.GetBrowseResults = function() return replies end
        C.SendSearchQuery = function(k) exact[#exact+1]=k end
        C.GetNumItemSearchResults = function() return 1 end
        C.GetItemSearchResultInfo = function(k)
            local name = k.itemSuffix==101 and nature or healing
            return {itemLink=link(20,name),quantity=1,buyoutAmount=100,auctionID=k.itemSuffix}
        end
        D.verifyCallback = function(k,rows,complete)
            assert(complete and rows)
            assert(not verified[k])
            order[#order+1]=k
            verified[k] = rows[1] and rows[1].auctionID or true
        end
        D.startBatch('deals:median',{first,'c:10',last},true)
        for i=1,12 do
            now=now+.3
            if D.browsing() then
                fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
            elseif D.search and not D.search.waitKey then
                fire('ITEM_SEARCH_RESULTS_UPDATED',exact[#exact])
            end
            D.step()
            if not D.batch.active then break end
        end
        assert(D.batch.done==3 and D.batch.failed==0 and not D.batch.active)
        assert(verified[first]==101 and verified[last]==102 and verified['c:10'])
        assert(order[1]==first and order[2]=='c:10' and order[3]==last)
        assert(#exact==2, #exact)
        ''')

    def test_a_failed_window_does_not_disable_later_price_checks(self):
        run(GEAR + '''
        D.PRE_IDS = 2
        local keys = {'c:10','i:30','c:100','c:101','c:102'}
        D.startBatch('deals:all',keys,true)
        fire('AUCTION_HOUSE_BROWSE_FAILURE')
        D.step()
        assert(D.search.key=='c:10')
        answer()
        now=now+.3
        D.step()
        assert(D.search.key=='i:30')
        answer()
        for i=1,2 do
            now=now+.3
            D.step()
            assert(D.preFlight() and not D.search)
            browseAnswer()
            D.step()
        end
        assert(not D.batch.active and D.batch.done==5 and D.batch.settled==3)
        ''')

    def test_a_busy_start_shares_the_inflight_search_and_resumes_bulk_checks(self):
        run(GEAR + '''
        D.PRE_IDS = 2
        local keys = {'c:10','c:100','c:101','c:102','i:30'}
        addItem(100,'Cloth',100,'commodity')
        D.verify('i:30')
        D.startBatch('deals:all',keys,true)
        assert(D.search.key=='i:30')
        answer()
        assert(D.batch.done==1 and not D.pending('i:30'))
        for i=1,10 do
            now=now+.3
            D.step()
            if D.preFlight() then browseAnswer() elseif D.search then answer() end
            if not D.batch.active then break end
        end
        assert(not D.batch.active and D.batch.done==5 and D.batch.settled>=2)
        ''')

    def test_the_next_browse_page_waits_for_the_throttle(self):
        run(GEAR + '''
        enableBrowse(1)
        D.startBatch('deals:all',{'c:10','i:30'},true)
        throttleReady = false
        browseAnswer()
        D.step()
        assert(D.preFlight() and not browsePendingNow() and not D.search)
        throttleReady = true
        D.step()
        assert(browsePendingNow())
        browseAnswer()
        D.step()
        assert(not D.preFlight() and D.search.key=='c:10')
        ''')
