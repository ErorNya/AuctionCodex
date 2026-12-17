import unittest

from test_addon import run


BASE = """
local F=ForeverFlip
local S, A, B, M=F.Scan, F.AH, F.Bids, F.Market
local scope=F.Engine.scope()
local history=F.Data.market(F.db,scope).history
F.db.settings.autoVerify=false
local function begin()
    assert(S.start())
    fire('REPLICATE_ITEM_LIST_UPDATE')
    assert(S.job and S.job.state=='reading')
    for i=1,100 do
        S.step()
        if S.job.state=='recovering' then return end
    end
    error('reading did not end')
end
local function finish()
    for i=1,100 do
        S.step()
        if not S.job then return end
    end
    error('scan did not finish')
end
"""


class FullScanPipelineTests(unittest.TestCase):
    def test_unread_items_remain_unknown_after_reload(self):
        run(BASE + """
        addItem(40,'Wool',1,'commodity')
        addAuction(40,20,3)
        items[40].cached=false
        begin()
        now=now+S.RECOVER+1
        finish()
        S.save()
        S.last=nil
        assert(S.restore(scope))
        assert(not S.notListed('c:40',7200))
        assert(S.notListed('c:41',7200))
        """)

    def test_partial_group_does_not_discard_an_older_unverified_lead(self):
        run(BASE + """
        F.db.settings.rawScans=false
        addItem(40,'Wool',100,'commodity')
        addAuction(40,200,3)
        addAuction(40,5,7)
        local lead={key='c:40',kind='commodity',id=40,mode='vendor',found=now-950,profit=95}
        F.Deals.replace({lead},scope)
        local original=A.replicateRow
        A.replicateRow=function(i,reuse)
            local row=original(i,reuse)
            if i==1 then row.complete=false end
            return row
        end
        begin()
        now=now+S.RECOVER+1
        finish()
        assert(S.last.unread[40] and F.Deals.get('c:40')==lead)
        assert(not lead.verified and not F.Trade.scanPrice(lead.key))
        F.Deals.verifyCallback(lead.key,{},true)
        assert(not F.Deals.get(lead.key))
        """)

    def test_partial_item_does_not_replace_complete_lots_or_record_sales(self):
        run(BASE + """
        F.db.settings.rawScans=false
        enableTimeLeft()
        addItem(40,'Wool',1,'commodity')
        addAuction(40,20,3)
        addAuction(40,20,7)
        local key='c:40'
        local lots=M.packLots({20,10,3})
        local h={lots=lots,lotsAt=now-900,scan={at=now-900,low=20},units=10}
        history[key]=h
        local original=A.replicateRow
        A.replicateRow=function(i,reuse)
            local row=original(i,reuse)
            if i==1 then row.complete=false end
            return row
        end
        begin()
        now=now+S.RECOVER+1
        finish()
        assert(S.last.read==1 and S.last.unread[40] and S.listedUnits(key)==nil)
        assert(h.lots==lots and h.units==10 and not h.sales and not h.pending)
        assert(not F.Trade.scanPrice(key))
        """)

    def test_timeout_marks_each_id_without_reading_the_rows_again(self):
        run(BASE + """
        for id=1,3 do
            addItem(id,'Cloth '..id,2,'commodity')
            items[id].cached=false
            for i=1,600 do addAuction(id,20,2) end
        end
        local info,reads=C_AuctionHouse.GetReplicateItemInfo,0
        C_AuctionHouse.GetReplicateItemInfo=function(i) reads=reads+1 return info(i) end
        begin()
        local before=reads
        now=now+S.RECOVER+1
        finish()
        assert(reads==before and S.last.skipped==1800)
        for id=1,3 do
            assert(S.last.unread[id] and S.listedUnits('c:'..id)==nil)
        end
        """)

    def test_delayed_gear_keeps_its_variants_and_scan_order_across_chunks(self):
        for chunk in (1, 2, 4, 5, 9, 5000):
            with self.subTest(chunk=chunk):
                run(BASE + f"F.Raw.SLICE={chunk}\n" + r"""
                local R=F.Raw
                F.db.settings.rawScans=true
                enableTimeLeft()
                addItem(40,'Ring',1,'gear')
                addItem(50,'Cloth',1,'commodity')
                addItem(60,'Other',1,'item')
                addAuction(50,90,3)
                addAuction(50,200,4)
                addAuction(40,100,1,'Smith','Ring of Power')
                addAuction(60,300,1)
                addAuction(50,560,2)
                addAuction(50,560,2)
                addAuction(40,120,1,'Me','Ring of Speed')
                addAuction(50,90,3)
                local a=addAuction(40,200,1,'Smith','Ring, of Focus')
                a.minBid=5
                a.bid=6
                items[40].cached=false
                items[60].cached=false
                local link=C_AuctionHouse.GetReplicateItemLink
                C_AuctionHouse.GetReplicateItemLink=function(i)
                    if i==2 or i==6 or i==8 then
                        if not items[40].cached then return '|Hitem:40|h[]|h' end
                    end
                    return link(i)
                end
                local info=C_AuctionHouse.GetItemKeyInfo
                C_AuctionHouse.GetItemKeyInfo=function(k)
                    if k.itemID==40 then return {isEquipment=true} end
                    return info(k)
                end
                local calls=0
                local get=C_AuctionHouse.GetReplicateItemInfo
                C_AuctionHouse.GetReplicateItemInfo=function(i) calls=calls+1 return get(i) end
                begin()
                assert(S.job.rawWait)
                items[60].cached=true
                S.step()
                items[40].cached=true
                finish()
                local s=R.saved()[1]
                assert(s.count==9 and calls==13)
                assert(S.last.skipped==0 and S.last.read==8 and S.last.own==1)
                assert(S.last.groups['g:40:ring of power'] and S.last.groups['g:40:ring, of focus'])
                local expected={
                    '50,3,270,0,0,3,0,c,', '50,4,800,0,0,3,0,c,',
                    '40,1,100,0,0,3,0,g,Ring of Power', '60,1,300,0,0,3,0,i,',
                    '50,2,1120,0,0,3,0,c,', '50,2,1120,0,0,3,0,c,',
                    '40,1,120,0,0,3,1,g,Ring of Speed', '50,3,270,0,0,3,0,c,',
                    '40,1,200,5,6,3,0,g,Ring  of Focus'
                }
                local seal=0
                for _,line in ipairs(expected) do seal=R.chain(seal,line) end
                assert(s.rows==table.concat(expected,'\n'),s.rows)
                assert(s.seal==R.chain(seal,s.scope..'|'..s.at..'|9'))
                """)

    def test_raw_recovery_keeps_original_prices_and_unconfirmed_identity(self):
        run(BASE + r"""
        F.Raw.SLICE=2
        F.db.settings.rawScans=true
        addItem(40,'Ring',1,'gear')
        addItem(41,'Cloth',1,'commodity')
        addItem(42,'Shoes',1,'item')
        local a=addAuction(40,100,1)
        local b=addAuction(40,220,1)
        local c=addAuction(40,320,1)
        local d=addAuction(40,420,1)
        local e=addAuction(40,520,1)
        addAuction(42,610,4)
        items[40].cached=false
        items[42].cached=false
        local link=C_AuctionHouse.GetReplicateItemLink
        C_AuctionHouse.GetReplicateItemLink=function(i)
            if not items[40].cached then return nil end
            return link(i)
        end
        begin()
        a.buyout=110
        b.count=2
        c.item=41
        d.owner='Me'
        e.minBid=50
        items[40].cached=true
        now=now+S.RECOVER_MAX+1
        finish()
        local s=F.Raw.saved()[1]
        local lines={'40,1,100,0,0,,0,,','40,1,220,0,0,,0,,','40,1,320,0,0,,0,,',
                     '40,1,420,0,0,,0,,','40,1,520,0,0,,0,,','42,4,2440,0,0,,0,,'}
        local seal=0
        for _,line in ipairs(lines) do seal=F.Raw.chain(seal,line) end
        assert(s.rows==table.concat(lines,'\n'),s.rows)
        assert(s.seal==F.Raw.chain(seal,s.scope..'|'..s.at..'|6'))
        assert(S.last.unread[42] and S.last.unread[40])
        """)

    def test_replaced_recovery_row_cannot_change_original_item_identity(self):
        run(BASE + """
        addItem(40,'Wool',1,'commodity')
        addItem(41,'Silk',1,'commodity')
        local a=addAuction(40,20,3)
        items[40].cached=false
        begin()
        items[40].cached=true
        a.item=41
        finish()
        assert(S.last.read==0 and S.last.skipped==1 and S.last.unread[40])
        assert(not S.last.groups['c:41'] and not S.last.groups['c:40'])
        """)

    def test_a_single_large_item_may_take_longer_than_the_idle_limit(self):
        run(BASE + """
        addItem(40,'Wool',1,'commodity')
        for i=1,1600 do addAuction(40,20,3) end
        items[40].cached=false
        begin()
        items[40].cached=true
        local start=now
        for i=1,12 do
            now=now+10
            S.step()
            if S.job.state~='recovering' then break end
        end
        assert(now-start>S.RECOVER and now-start<S.RECOVER_MAX)
        finish()
        assert(S.last.skipped==0 and S.listedUnits('c:40')==4800)
        """)

    def test_scan_row_storage_is_reused_and_gear_names_stay_distinct(self):
        for raw in ('true', 'false'):
            with self.subTest(raw=raw):
                run(BASE + 'F.db.settings.rawScans=' + raw + """
                addItem(80,'Club',10,'gear')
                addItem(81,'Wool',1,'commodity')
                local a=addAuction(80,400,1,'Smith','Club of Power')
                a.minBid=2
                addAuction(80,400,1,'Smith','Club of Power')
                addAuction(81,20,5,'Trader')
                addAuction(80,300,1,'Sam','Club of Speed')
                addAuction(80,200,1,'Me','Club of Speed')
                enableTimeLeft()
                a.timeLeft=1
                local method=F.db.settings.rawScans and 'replicateRaw' or 'replicateRow'
                local original,seen,reads=A[method],nil,0
                A[method]=function(i,reuse)
                    assert(reuse and (not seen or reuse==seen))
                    seen,reads=reuse,reads+1
                    return original(i,reuse)
                end
                begin()
                assert(seen and reads==5 and #S.job.bids==1 and S.job.bids[1].owner=='Smith')
                finish()
                local power=S.last.groups['g:80:club of power']
                local speed=S.last.groups['g:80:club of speed']
                assert(power.units==2 and power.rows[2].owner=='Smith')
                assert(speed.units==1 and speed.rows[1].owner=='Sam')
                assert(S.last.ownUnits[speed.key]==1 and S.last.groups['c:81'].units==5)
                """)

    def test_prefetch_has_a_frame_bound_and_tolerates_a_removed_cursor(self):
        run(BASE + """
        for i=1,30 do
            history['g:'..i..':first']={}
            history['g:'..i..':second']={}
        end
        local asked,n={},0
        A.requestItem=function(id)
            assert(not asked[id])
            asked[id],n=true,n+1
        end
        S.PREFETCH=7
        assert(S.start())
        S.step()
        assert(n>0 and n<=7 and not S.job.prefetched and S.job.prefetchKey)
        history[S.job.prefetchKey]=nil
        for i=1,12 do S.step() end
        assert(S.job.prefetched and n==30)
        """)

    def test_equal_lots_confirm_suspected_sales_without_matching_again(self):
        run(BASE + """
        local seq,owners={200,3,3},{111}
        local h={lots=M.packLots(seq),lotOwners=M.packOwners(owners),lotsAt=now-900,
            pending=M.packPending({150,2,222}),pendingAt=now-900}
        M.trackSales=function() error('redundant matching') end
        local sold,confirmed=S.trackLots(h,seq,now,owners,'i:40',scope)
        assert(sold==2 and confirmed[150]==2 and not h.pending)
        assert(h.sales.pairs==1 and h.sales.hours==0.25)
        sold,confirmed=S.trackLots(h,seq,now+900,owners,'i:40',scope)
        assert(sold==0 and not next(confirmed) and h.sales.pairs==2)
        """)

    def test_equal_prices_with_different_sellers_still_use_lot_matching(self):
        run(BASE + """
        local seq={200,3,3}
        local h={lots=M.packLots(seq),lotOwners=M.packOwners({111}),lotsAt=now-900}
        local calls,original=0,M.trackSales
        M.trackSales=function(...) calls=calls+1 return original(...) end
        S.trackLots(h,seq,now,{222},'i:40',scope)
        assert(calls==1 and h.lotOwners==M.packOwners({222}))
        """)

    def test_outcome_index_expires_between_evaluation_slices(self):
        run(BASE + """
        local journal=F.Engine.char().journal
        journal[1]={kind='post',key='i:30',qty=4,hours=12,at=now}
        journal[2]={kind='expired',key='i:30',qty=4,lossQty=1,at=now}
        journal[3]={kind='sell',key='i:31',qty=8,at=now}
        local slice={}
        local a=F.Trade.ownOutcomes('i:30',slice)
        assert(a.sold==0 and a.expired==1 and a.hours==12 and a.lot==4)
        journal[4]={kind='sell',key='i:30',qty=2,at=now}
        assert(F.Trade.ownOutcomes('i:31',slice).sold==8)
        assert(F.Trade.ownOutcomes('i:30',slice).sold==0)
        assert(F.Trade.ownOutcomes('i:30',{}).sold==2 and F.Trade.ownOutcomes('i:30').sold==2)
        """)

    def test_purchase_totals_stay_separate_by_key_time_and_house(self):
        run(BASE + """
        local journal=F.Engine.char().journal
        journal[1]={kind='buy',key='i:30',qty=4,at=now-600,scope=scope}
        journal[2]={kind='buy',key='i:31',qty=10,at=now-200,scope=scope}
        journal[3]={kind='buy',key='i:31',qty=1,at=now-100,scope='other'}
        journal[4]={kind='buy',key='i:31',qty=7,at=now-80,scope=scope,merchant=true}
        journal[5]={kind='buy',key='i:31',qty=8,at=now+5,scope=scope}
        local slice={}
        assert(S.ownBought('i:30',now-900,now,scope,slice)==4)
        assert(S.ownBought('i:31',now-900,now,scope,slice)==10)
        assert(S.ownBought('i:31',now-100,now,scope,slice)==0)
        assert(S.ownBought('i:31',now-400,now,scope,slice)==10)
        assert(S.ownBought('i:30',now-400,now,scope,slice)==0)
        assert(S.ownBought('i:30',now-900,now,scope,slice)==4)
        assert(S.ownBought('i:31',now-900,now,'other',slice)==1)
        assert(S.ownBought('i:31',now-900,now+5,scope,slice)==18)
        """)

    def test_missing_browse_answer_does_not_finish_a_quick_scan(self):
        run(BASE + """
        enableBrowse()
        local quick=F.Sniper
        assert(quick.startQuick())
        quick.step()
        C_AuctionHouse.GetBrowseResults=function() error('unavailable') end
        browseAnswer()
        assert(not quick.query and quick.quick and not quick.quick.done and quick.rounds==0)
        """)

    def test_a_full_scan_waits_for_check_all_to_release_the_browse(self):
        run(BASE + """
        enableBrowse()
        addItem(40,'Wool',1,'commodity')
        addItem(41,'Silk',1,'commodity')
        assert(F.Deals.startBatch('deals:all',{'c:40','c:41'},true)==2)
        assert(F.Deals.preFlight() and not S.canStart() and not S.start())
        browseAnswer()
        F.Deals.step()
        assert(not F.Deals.preFlight() and S.canStart())
        """)

    def test_one_browse_read_supplies_the_prices_of_every_gear_version(self):
        run(BASE + """
        enableBrowse()
        addItem(40,'Ring',5000,'item')
        addItem(41,'Necklace',5000,'item')
        F.db.itemKeys={[40]={at=now,list={{l=5,s=0},{l=7,s=0}}}}
        F.Trade.checkPrice('i:40',function() end,true)
        local d=F.Deals
        assert(d.search and d.search.phase=='prices')
        d.search.asked[41]={['6:0']=true}
        local reads=0
        C_AuctionHouse.GetBrowseResults=function()
            reads=reads+1
            return {
                {itemKey={itemID=40,itemLevel=5},minPrice=800,totalQuantity=1},
                {itemKey={itemID=41,itemLevel=6},minPrice=400,totalQuantity=1},
                {itemKey={itemID=40,itemLevel=5},minPrice=700,totalQuantity=1},
            }
        end
        browseAnswer()
        assert(reads==1 and d.versionSeen[40].prices['5:0']==700)
        assert(d.versionSeen[41].prices['6:0']==400)
        assert(#d.search.keys==1 and d.search.keys[1].itemLevel==5)
        """)

    def test_bids_are_ranked_in_slices_and_published_once(self):
        run(BASE + """
        addItem(40,'Ring',50000,'item')
        enableTimeLeft()
        for i=1,5000 do
            local a=addAuction(40,0,1,'Trader')
            a.minBid,a.timeLeft=6000-i,1
        end
        local old,calls=B.candidates,0
        B.value=function() calls=calls+1 return 50000 end
        begin()
        S.step()
        S.step()
        assert(S.job and S.job.bidRank and S.job.bidRank.index>1)
        assert(B.candidates==old and not S.last)
        finish()
        assert(calls==1 and #B.candidates==B.MAX and B.candidates[1].bid==1000)
        assert(F.db.bidCandidates[scope].list==B.candidates)
        """)

    def test_hiding_a_deal_during_bid_ranking_keeps_it_hidden(self):
        run(BASE + """
        addItem(40,'Ring',50000,'item')
        enableTimeLeft()
        addAuction(40,100,1,'Trader')
        for i=1,2500 do
            local a=addAuction(40,0,1,'Trader')
            a.minBid,a.timeLeft=100+i,1
        end
        begin()
        S.step()
        S.step()
        assert(S.job and S.job.bidRank and S.job.deals[1].key=='i:40')
        F.Shopping.block('i:40','Ring')
        finish()
        assert(#B.candidates==0 and not F.Deals.get('i:40'))
        """)

    def test_ranking_refreshes_when_exclusions_change(self):
        run(BASE + """
        local j={scope=scope,bids={}}
        B.value=function() return 50000 end
        for i=1,20 do
            j.bids[i]={key='i:'..i,id=i,bid=100+i,count=1,band=0,owner=i==1 and 'Smith' or 'Trader'}
        end
        local function stop() return true end
        assert(not B.rank(j,history,stop))
        assert(F.Sellers.set('Smith',true))
        assert(not B.rank(j,history,stop))
        F.Shopping.block('i:2','Ring')
        B.finish(j,history)
        assert(#B.candidates==18 and B.candidates[1].key=='i:3')
        """)
