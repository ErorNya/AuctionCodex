import unittest

from test_addon import SETUP, run


QUICK = """
local F=ForeverFlip
local D, S, A=F.Deals, F.Sniper, F.AH
enableBrowse(6)
F.db.settings.autoVerify=false
"""


class QuickPagingTests(unittest.TestCase):
    def test_partial_round_still_gives_sniper_candidates_time_to_run(self):
        run(SETUP + QUICK + """
        F.db.settings.sniper=true
        S.roundAt=GetTime()-S.BETWEEN-1
        addItem(40,'Wool',100,'commodity')
        addAuction(40,5,1)
        S.step()
        local get=C_AuctionHouse.GetBrowseResults
        C_AuctionHouse.GetBrowseResults=function()
            return {get()[1],{itemKey={itemID=41}}}
        end
        browseAnswer()
        S.step()
        assert(S.rounds==0 and #S.candidates==1)
        assert(S.next()=='c:40')
        """)

    def test_unreadable_pages_keep_valid_prices_without_claiming_full_coverage(self):
        run(QUICK + """
        enableBrowse(1)
        for id=1,2 do
            addItem(id,'Cloth '..id,100,'commodity')
            addAuction(id,200,1)
        end
        assert(S.startQuick())
        S.step()
        local get=C_AuctionHouse.GetBrowseResults
        C_AuctionHouse.GetBrowseResults=function() return {{itemKey={itemID=1}}} end
        browseAnswer()
        C_AuctionHouse.GetBrowseResults=get
        S.step()
        browseAnswer()
        S.step()
        assert(not S.quick and S.rounds==0 and F.Engine.message=='quick_partial')
        assert(S.lastQuick.items==1 and S.low(2).price==200)
        """)

    def test_only_one_page_can_arrive_ahead_of_local_processing(self):
        run(QUICK + """
        for id=1,18 do
            addItem(id,'Cloth '..id,100,'commodity')
            addAuction(id,200,1)
        end
        S.PER_FRAME=2
        assert(S.startQuick())
        S.step()
        browseAnswer()
        S.step()
        assert(S.items==2 and browsePendingNow() and S.inFlight())
        browseAnswer()
        S.step()
        assert(S.items==4 and not browsePendingNow())
        S.step()
        assert(S.items==6 and browsePendingNow())
        browseAnswer()
        assert(S.quick and S.quick.done)
        for i=1,6 do S.step() end
        assert(not S.quick and S.lastQuick.items==18 and S.rounds==1)
        for id=1,18 do assert(S.low(id).price==200) end
        """)

    def test_paused_or_throttled_pages_wait_even_with_work_buffered(self):
        run(QUICK + """
        for id=1,12 do
            addItem(id,'Cloth '..id,100,'commodity')
            addAuction(id,200,1)
        end
        S.PER_FRAME=1
        assert(S.startQuick())
        S.step()
        browseAnswer()
        local holding=D.holding
        D.holding=function() return true end
        S.step()
        assert(not browsePendingNow())
        D.holding=holding
        throttleReady=false
        S.step()
        assert(not browsePendingNow())
        throttleReady=true
        S.step()
        assert(browsePendingNow() and S.items==3)
        """)

    def test_active_sniper_leaves_the_round_to_quick_scan(self):
        run(SETUP + QUICK + """
        enableBrowse(1)
        F.db.settings.sniper=true
        S.candidates={{key='c:10',score=1}}
        assert(S.startQuick())
        S.step()
        assert(browsePendingNow())
        local pages=0
        while not S.quick.done do
            assert(browsePendingNow() and not D.search)
            browseAnswer()
            pages=pages+1
            run(0.1)
            assert(pages<20)
        end
        run(0.5)
        assert(D.search and D.search.source=='sniper')
        """)

    def test_rejected_next_page_frees_the_queue(self):
        run(SETUP + QUICK + """
        enableBrowse(1)
        assert(S.startQuick())
        S.step()
        browseAnswer()
        A.browseMore=function() error('client rejected request') end
        S.step()
        assert(not S.inFlight() and S.quick and S.nextRound>GetTime())
        """)

    def test_another_browse_cannot_complete_a_partial_round(self):
        run(SETUP + QUICK + """
        enableBrowse(1)
        enableHooks()
        A.browseHooked=false
        A.hookBrowse()
        assert(S.startQuick())
        S.step()
        browseAnswer()
        assert(S.query.more)
        C_AuctionHouse.SendBrowseQuery({searchString='Linen'})
        browseAnswer()
        assert(not S.query and S.quick and not S.quick.done)
        assert(S.rounds==0 and not lastCall('RequestMoreBrowseResults'))
        """)

    def test_stopped_scan_does_not_mark_pending_candidates_as_checked(self):
        run(SETUP + QUICK + """
        assert(S.startQuick())
        S.read({{id=10,minPrice=5,qty=1}})
        S.backlog={{id=10,minPrice=3,qty=1}}
        assert(#S.candidates==1 and S.stopQuick())
        S.step()
        assert(S.low(10).price==5 and #S.candidates==0)
        assert(S.startQuick())
        S.read({{id=10,minPrice=5,qty=1}})
        assert(#S.candidates==1)
        """)

    def test_no_query_spends_no_throttle_allowance(self):
        run(QUICK + """
        F.db.settings.sniper=true
        S.nextRound=GetTime()+30
        throttleReady=false
        local forced=A.forced or 0
        for i=1,140 do
            now=now+0.05
            A.ready(true)
            S.step()
        end
        assert(not S.query and (A.forced or 0)==forced)
        """)


class QuickJudgementTests(unittest.TestCase):
    def test_backlog_reuses_item_kind_across_time_slices(self):
        run(SETUP + QUICK + """
        local old, calls, judge = A.kindOf, 0, S.judge
        A.kindOf = function(id) calls=calls+1; return old(id) end
        S.judge = function() end
        S.backlog, S.backlogAt = {}, 1
        for i=1,20 do S.backlog[i]={id=10,minPrice=5,qty=1} end
        local saved, ticks = debugprofilestop, 0
        debugprofilestop = function() ticks=ticks+1; return ticks end
        for i=1,30 do S.step() end
        debugprofilestop = saved
        S.judge = judge
        A.kindOf = old
        assert(calls==1, 'repeated rows asked for kind '..calls..' times')
        """)

    def test_equal_prices_at_two_houses_are_judged_independently(self):
        run(SETUP + QUICK + """
        S.read({{id=10,minPrice=5,qty=1}})
        assert(S.next()=='c:10')
        F.Engine.house='Neutral'
        S.read({{id=10,minPrice=5,qty=2}})
        assert(S.next()=='c:10' and S.low(10).qty==2)
        """)

    def test_a_large_gear_history_is_indexed_across_frames_before_judging(self):
        run(QUICK + """
        addItem(80,'Club',100,'gear')
        local history=F.Data.market(F.db,F.Engine.scope()).history
        for id=1,2000 do history['g:'..id..':item '..id]={} end
        history[false]={}
        history['g:80:club']={}
        history['g:80:'..string.char(208,162)]={}
        S.backlog={{id=80,minPrice=3,qty=1}}
        local ms=0
        debugprofilestop=function() ms=ms+1 return ms end
        S.step()
        assert(S.items==0 and S.backlogAt==1 and not S.judged['g:80:club'])
        for i=1,10 do S.step() end
        assert(S.items==1 and #S.candidates==2 and #S.gearFor(80)==2)
        assert(S.judged['g:80:club'])
        """)

    def test_promoted_candidate_is_reordered_and_survives_eviction(self):
        run(QUICK + """
        S.threshold=function() return 1000 end
        for id=1,200 do
            assert(S.judge('c:'..id,id,500+id,{}))
        end
        assert(S.judge('c:200',200,10,{}))
        assert(S.judge('c:201',201,100,{}))
        assert(#S.candidates==200 and S.next()=='c:200')
        assert(S.next()=='c:201' and S.next()=='c:1')
        S.putBack('c:201')
        assert(S.next()=='c:201')
        assert(S.judge('c:201',201,1,{}))
        assert(S.next()=='c:201' and S.next()=='c:2')
        """)

    def test_one_vendor_lookup_per_item_with_all_endings_evaluated(self):
        run(QUICK + """
        addItem(80,'Club',100,'gear')
        local history=F.Data.market(F.db,F.Engine.scope()).history
        for i=1,10 do history['g:80:club '..i]={} end
        local calls=0
        A.vendorPrice=function() calls=calls+1 return 100 end
        S.read({{id=80,minPrice=5,qty=1}})
        assert(calls==1 and #S.candidates==10 and S.found==1)
        S.read({{id=80,minPrice=5,qty=1}})
        assert(calls==1 and #S.candidates==10 and S.found==1)
        S.read({{id=80,minPrice=1,qty=1}})
        assert(calls==2 and #S.candidates==10 and S.found==2)
        """)

    def test_shopping_ending_does_not_change_the_history_index(self):
        run(QUICK + """
        addItem(80,'Club',1,'gear')
        local history=F.Data.market(F.db,F.Engine.scope()).history
        history['g:80:club of strength']={}
        local wanted='g:80:club of speed'
        F.Shopping.add(wanted,10000,1,'Club')
        S.read({{id=80,minPrice=9000,qty=1}})
        assert(#S.candidates==1 and S.next()==wanted)
        assert(#S.gearFor(80)==1 and S.gearFor(80)[1]=='g:80:club of strength')
        F.Shopping.remove(wanted)
        S.read({{id=80,minPrice=8000,qty=1}})
        assert(#S.candidates==0)
        """)


if __name__ == '__main__':
    unittest.main()
