import unittest

from test_addon import run
from test_analytics_model import BASE as REPLAY


class ScanAggregationTests(unittest.TestCase):
    def test_raw_replay_skips_a_partially_read_group(self):
        run(REPLAY + """
        ForeverFlipRaw={format=R.FORMAT,scans={
            rawScan(scope,t0,A),
            rawScan(scope,t0+900,B,{'10,3,60,,,3,0,,'}),
            rawScan(scope,t0+1800,A)
        }}
        rebuild()
        local sales=market.history['c:10'].sales
        local part,lot=M.soldAbove(sales,1)
        assert(sales.pairs==1 and part==0 and lot==0)
        """)

    def test_raw_rows_and_seals_survive_reuse_and_slice_boundaries(self):
        run(r'''
        local F = ForeverFlip
        local R = F.Raw
        local kind = 'gear'
        F.AH.kindOf = function() return kind end
        local j = {raw={}, scope='Realm-Alliance', finishAt=now}
        R.SLICE = 2
        local row = {id=20, count=1, buyout=8000, minBid=100, bid=0, band=3, own=false,
            link='|Hitem:20|h[Рукавиці, of Nature]|h'}
        local lines, seal = {}, 0
        local function chain(line)
            local h = 0
            for i=1,#line do h=(h*31+line:byte(i))%2147483647 end
            seal=(seal*1000003+h+1)%2147483647
        end
        local function capture(r, line)
            R.capture(j,r)
            lines[#lines+1]=line
            chain(line)
            assert(j.rawSeal==seal)
        end
        for i=1,3 do
            capture(row, '20,1,8000,100,0,3,0,g,Рукавиці  of Nature')
            assert(row.name=='Рукавиці, of Nature')
        end
        capture(nil, '')
        row.link='|Hitem:20|h[Ring]|h'
        capture(row, '20,1,8000,100,0,3,0,g,Ring')
        row.bid=120
        capture(row, '20,1,8000,100,120,3,0,g,Ring')
        row.own=true
        capture(row, '20,1,8000,100,120,3,1,g,Ring')
        kind=nil
        capture(row, '20,1,8000,100,120,3,1,,')
        assert(row.name==nil)
        kind='item'
        capture(row, '20,1,8000,100,120,3,1,i,')
        R.pack(j)
        assert(not j.raw and j.rawText==table.concat(lines,'\n') and not ForeverFlipRaw)
        R.finish(j)
        R.finish(j)
        assert(#R.saved()==1)
        chain(j.scope..'|'..now..'|'..#lines)
        local saved=R.saved()[1]
        assert(saved.rows==table.concat(lines,'\n') and saved.count==#lines and saved.seal==seal)
        assert(not j.rawPrevious)
        ''')

    def test_expired_item_names_are_sealed_incrementally_without_inventing_variants(self):
        run(r"""
        local F,R=ForeverFlip,ForeverFlip.Raw
        local j={raw={},scope='Realm-Alliance',finishAt=now}
        local kind
        F.AH.kindOf=function() return kind end
        local row={id=40,count=3,buyout=300,minBid=0,bid=0,band=1,own=false}
        local r={id=50,count=1,buyout=90,minBid=1,bid=0,band=3,own=false}
        local seal,n=0,0
        local function line(a,s)
            R.capture(j,a,true)
            seal=R.chain(seal,s)
            n=n+1
        end
        kind='item'
        for i=1,R.SLICE+701 do line(r,'50,1,90,1,0,3,0,i,') end
        kind=nil
        for i=1,R.SLICE*2 do line(row,'40,3,300,0,0,1,0,,') end
        line(nil,'')
        kind='item'
        for i=1,R.SLICE+19 do line(r,'50,1,90,1,0,3,0,i,') end
        local steps=0
        while not R.sealRecovered(j,function() return true end) do
            steps=steps+1
            assert(steps<80)
        end
        assert(steps>20 and not j.rawWait and j.rawSeal==seal)
        R.finish(j)
        local entry=R.saved()[1]
        assert(entry.count==n and entry.seal==R.chain(seal,j.scope..'|'..now..'|'..n))
        assert(not entry.rows:find(',g,',1,true))
        """)

    def test_same_price_lots_from_different_sellers_are_bounded(self):
        run('''
        local M = ForeverFlip.Market
        local seq, old, new, tags = {}, {}, {}, {}
        for i=1,M.LOTS do
            seq[#seq+1]=100
            seq[#seq+1]=1
            seq[#seq+1]=3
            old[i]=M.ownerTag('A'..i,tags)
            new[i]=M.ownerTag('B'..i,tags)
            assert(old[i]==M.ownerTag('A'..i) and new[i]==M.ownerTag('B'..i,tags))
        end
        local work=0
        debug.sethook(function() work=work+100 end, '', 100)
        local sold, _, gone, fresh = M.trackSales(seq,seq,900,old,new)
        debug.sethook()
        assert(sold==0 and #gone==0 and fresh['100:1']==0)
        assert(work<200000, work)
        new[2]=0
        local n,prices=M.trackSales({100,4,3},{100,1,3,100,2,3},900,old,new)
        assert(n==2 and prices[100]==2)
        ''')

    def test_equal_asks_skip_repricing_and_keep_the_winning_lots(self):
        run('''
        local M=ForeverFlip.Market
        local rows,h={},{}
        for i=1,40 do rows[i]={unit=i<=4 and 1000 or 5000,qty=1,auctionID=i} end
        M.recordSales(h,{[5000]=100},86400,now)
        h.sales.pairs=6
        local prices,deposits=0,0
        local d=M.evaluate(rows,{
            kind='commodity',usual=5000,budget=1000000,history=h,now=now,
            undercut=function(p) prices=prices+1; return p-1 end,
            deposit=function() deposits=deposits+1; return 100 end,
        })
        assert(d and d.qty==4 and d.cost==4000 and d.exit==4999 and #d.lots==4)
        assert(prices==2 and deposits==1)
        for i,r in ipairs(d.lots) do assert(r.auctionID==i and r~=rows[i]) end
        ''')

    def test_rings_keep_gaps_and_replay_older_or_shorter_histories(self):
        run('''
        local M=ForeverFlip.Market
        local s=M.ringPut(nil,10,120,4)
        assert(s=='10:,,,120')
        s=M.ringPut(s,12,240,4)
        assert(s=='12:,120,,240')
        s=M.ringPut(s,12,250,4)
        assert(s=='12:,120,,250')
        s=M.ringPut(s,11,220,4)
        assert(s=='12:,120,220,250' and M.ringPut(s,8,90,4)==s)
        assert(M.ringPut('10:100,200',11,300,4)=='11:,100,200,300')
        assert(M.ringPut('12:100,x,200',12,300,3)=='12:100,,300')
        ''')
