"""Scan work limits and invariants shared by full scans, repricing and live checks."""
import unittest

from test_addon import run


class MarketWorkTests(unittest.TestCase):
    def test_journal_snapshot_expires_before_the_next_slice_and_live_trade(self):
        run('''
        local F = AuctionCodex
        local S, D = F.Scan, F.Deals
        local c, settings = F.Engine.char(), F.db.settings
        settings.median, settings.medianDayGold, settings.medianShare = true, 10, 1
        for id=1,301 do
            addItem(id, 'Item '..id, 0, 'item')
            addAuction(id, 5000, 1)
        end
        local reads, spent = {}, D.medianSpent
        D.medianSpent = function(t)
            local amount = spent(t)
            reads[#reads+1] = amount
            return amount
        end
        assert(S.start())
        fire('REPLICATE_ITEM_LIST_UPDATE')
        while S.job and S.job.state ~= 'finishing' do S.step() end
        S.step()
        assert(S.job and #reads==1 and reads[1]==0)
        c.journal[1]={kind='buy', strategy='median', amount=95000, at=now}
        assert(D.medianRoom()==5000 and #reads==2)
        c.journal[2]={kind='buy', strategy='median', amount=5000, at=now}
        S.step()
        assert(#reads==3 and reads[3]==100000)
        while S.job do S.step() end
        money=money+1; S.onMoney()
        while S.repricing do S.step() end
        assert(#reads==7, 'one journal walk for each 100-item reprice slice')
        ''')

    def test_bids_buyouts_packed_lots_and_retained_rows(self):
        run('''
        local F = AuctionCodex
        C_AuctionHouse.GetReplicateItemTimeLeft = function() return 1 end
        addItem(40,'Ring',500,'item')
        for i=50,1,-1 do addAuction(40, i, 1).minBid=1 end
        addAuction(40, 0, 1).minBid=1
        addAuction(40, 4, 1, 'Me').minBid=1
        local key, seen = F.AH.keyFor, 0
        F.AH.keyFor = function(...)
            seen=seen+1
            return key(...)
        end
        fullScan()
        local last = F.Scan.last
        local h = F.Data.market(F.db, last.scope).history['i:40']
        local g = last.groups['i:40']
        assert(last.own==1 and last.read==50 and seen==52, tostring(seen))
        assert(#F.Bids.current()>0 and g.units==50 and #g.rows==40)
        for i,r in ipairs(g.rows) do assert(r.unit==i) end
        assert(#F.Market.unpackLots(h.lots)==150 and #F.Market.unpackOwners(h.lotOwners)==50)
        assert(not g.seq and not g.owners and not g.buckets)
        assert(F.Trade.scanPrice('i:40').rows[1].unit==1)
        ''')

    def test_single_row_and_unsorted_deals_match_full_sort_and_emit_once(self):
        run('''
        local F = AuctionCodex
        local D, scope = F.Deals, F.Engine.scope()
        D.replace({}, scope)
        local original, sorts = table.sort, 0
        table.sort = function(t,fn)
            if t==D.list then sorts=sorts+1 end
            return original(t,fn)
        end
        local function add(i,p,v)
            local version = F.Engine.version
            D.add({key='i:'..i, profit=p, verified=v},scope)
            assert(F.Engine.version==version+1)
        end
        local function expect(keys)
            local actual={}
            for i,d in ipairs(D.list) do actual[i]=d.key end
            assert(table.concat(actual,',')==keys, table.concat(actual,','))
        end
        add(1,1); add(3,3); add(2,3); add(4,0,now)
        expect('i:4,i:2,i:3,i:1')
        add(1,9); add(4,0); add(2,1,now)
        expect('i:2,i:1,i:3,i:4')
        assert(sorts==0)
        D.list[1].verified=nil
        D.list[4].profit=12
        add(3,2)
        expect('i:4,i:1,i:3,i:2')
        assert(sorts==1)
        ''')

    def test_daily_boundaries_and_weighted_sale_percentiles(self):
        run('''
        local M = AuctionCodex.Market
        local day=math.floor(now/86400)
        local h={sales={b={}},days={
            {d=day,m=600},{d=day-1,m=700},{d=day-M.MEDIAN_DAYS,m=1},{d=day+1,m=2}
        }, scan={market=650}, flow={market=590}}
        local target,n,short=M.usualTarget(h,now)
        assert(n==2 and target==590 and short)
        h.flow=nil
        assert(M.usualTarget(h,now)==600)
        local b=h.sales.b
        M.bucketAdd(b, 100, 5)
        M.bucketAdd(b, 200, 3)
        M.bucketAdd(b, 900, 2)
        assert(M.salePrice(h)==100 and M.saleCap(h)==200 and M.paidTop(h)==300)
        assert(select('#',M.salePrice(h))==1 and select('#',M.medianTarget(h,now))==2)
        ''')
