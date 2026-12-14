"""Journal, analytics and routes under the real UI's simulated auction session."""
import unittest
from test_addon import SETUP, run

VIEW = SETUP + """
local F, UI = AuctionCodex, AuctionCodex.UI
local c = F.Engine.char()
"""


class ViewWorkTests(unittest.TestCase):
    def test_journal_batches_only_visible_fees_and_refreshes_estimates(self):
        run(VIEW + """
        c.lots, c.lotsJoined = {}, 1
        for i=1,60 do
            c.lots[i]={id=i,at=now-i,mode="flip",key="c:"..(10+i%2),name="Cloth",
                qty=2,cost=100+i,received=250,sold=2,left=0,lost=0}
        end
        UI.show("journal")
        UI.lotTable.sortIndex, UI.lotTable.descending = 5, true
        local batches, rows = 0, 0
        local evidence, row = F.Data.lossEvidenceFor, UI.lotRow
        F.Data.lossEvidenceFor = function(...)
            batches=batches+1
            return evidence(...)
        end
        UI.lotRow = function(...) rows=rows+1; return row(...) end
        UI.refreshJournal()
        assert(rows==UI.lotTable.size and batches==0)
        assert(UI.lotTable.rows[1].lotID==60 and c.lots[1].id==1)
        c.lots[60].lost, c.lots[59].lost = 23, 45
        c.journal = {{kind="cancel",key="c:10",amount=23,estimated=true},
                     {kind="expired",key="c:11",amount=45}}
        UI.refreshJournal()
        local shown = UI.lotTable.rows
        assert(batches==1 and shown[1].cols[5]:GetText():find("~"))
        assert(not shown[2].cols[5]:GetText():find("~"))
        c.journal[1].estimated=nil
        c.stats["c:11"]={lost=46}
        UI.refreshJournal()
        assert(batches==2 and not shown[1].cols[7]:GetText():find("~"))
        assert(shown[2].cols[7]:GetText():find("~"))
        c.lots[58].left=1
        UI.lotTable.sortIndex=8
        UI.refreshJournal()
        assert(UI.lotTable.sorted[60].id==58)
        """)

    def test_prices_initialize_localized_results_once_and_keep_the_stock_count(self):
        run(VIEW + """
        fullScan()
        local stale = now-4*86400
        for i,mode in ipairs({"shop","disenchant","vendor","flip","flip","flip"}) do
            local k="c:"..(100+i)
            c.positions[k]={qty=3,cost=300,mode=mode,since=stale}
            if i>3 then c.stats[k]={bought=3,sold=0,days=0,profit=0} end
        end
        c.stats["c:105"].lastSale=now-20
        c.positions["c:106"].since=now-3*86400
        addItem(104, "Copper Modulator", 100, "commodity")
        c.stats["c:104"].name="Saved foreign name"
        local work, market, trades = 0,0,0
        local results, fetch, stats = F.Analytics.results, F.Analytics.market, F.Trade.itemStats
        F.Analytics.results=function(...) work=work+1; return results(...) end
        F.Analytics.market=function(...) market=market+1; return fetch(...) end
        F.Trade.itemStats=function(...) trades=trades+1; return stats(...) end
        UI.show("stats")
        assert(trades==1)
        local found
        for _,r in ipairs(UI.statsTable.rows) do
            if r.key=="c:104" then found=r.name:GetText() end
        end
        assert(found and found:find("Copper Modulator",1,true),found)
        trades=0
        UI.refreshStats()
        assert(UI.priceList:IsShown() and work==0 and market==0 and trades==0)
        assert(UI.statsText:GetText():find(": 2",1,true),UI.statsText:GetText())
        UI.marketPanel:Show()
        UI.refreshStats()
        assert(market==1 and work==0)
        UI.marketView="results"
        UI.refreshStats()
        assert(work==1 and trades==0)
        UI.marketPanel:Hide()
        UI.statsToggle:Click()
        assert(UI.tradeList:IsShown() and trades==1)
        local staleRows=0
        for _,s in ipairs(UI.statsTable.sorted) do if s.stale then staleRows=staleRows+1 end end
        assert(staleRows==2 and F.Trade.staleCount()==staleRows)
        c.positions["c:104"].qty=0
        UI.statsToggle:Click()
        assert(UI.statsText:GetText():find(": 1",1,true))
        """)

    def test_price_table_scroll_follows_pointer_and_only_prices_visible_items(self):
        run(VIEW + """
        local deals = F.Deals.list
        for i=1,70 do
            addItem(i, "Ore "..i, 500, "commodity")
            deals[i]={key="c:"..i,id=i,link=link(i),mode="vendor",qty=1,cost=i,profit=500-i}
        end
        UI.show("stats")
        local t=UI.priceTable
        local row=t.rows[1]
        local owner=rawget(row,"iconTip") or row
        function GameTooltip:SetOwner(w) self.owner=w end
        function GameTooltip:IsOwned(w) return self.owner==w end
        function GameTooltip:SetHyperlink(s) self.last=s end
        owner:GetScript("OnEnter")(owner)
        local first=GameTooltip.last
        local usual,n=F.Market.usual,0
        F.Market.usual=function(...) n=n+1; return usual(...) end
        t.scroll(1)
        assert(n==t.size,n)
        assert(row.link~=first and GameTooltip.last==row.link)
        t.headers[2]:Click()
        assert(t.sorted[1].key==deals[1].key and #t.sorted==70)
        for i,d in ipairs(deals) do assert(d.id==i) end
        """)

    def test_empty_auction_portfolio_makes_no_price_claim(self):
        run(VIEW + """
        F.Trade.owned={}
        UI.show("analytics")
        local note=UI.analyticsKpis.tiles[3].sub
        assert(note:GetText()=="No active auctions",note:GetText())
        F.Trade.owned={{price=130,qty=3,key="c:10"}}
        UI.refreshAnalytics()
        assert(note:GetText()=="No cheaper listings",note:GetText())
        """)

    def test_transfer_distinguishes_unscanned_empty_and_single_house(self):
        run(VIEW + """
        UI.show("transfer")
        local s=UI.transferState
        assert(not s.take:IsEnabled() and s.table.empty:GetText():find("Scan both"))
        local from,to=F.Transfer.houses("out")
        for _,scope in ipairs({from,to}) do F.Data.market(F.db,scope).syncScanAt=now end
        UI.refreshTransfer()
        assert(not s.take:IsEnabled() and s.table.empty:GetText():find("requirements"))
        F.Engine.homeSide=function() return nil end
        UI.refreshTransfer()
        assert(not s.take:IsEnabled() and s.table.empty:GetText():find("No transfer route"))
        assert(s.help:GetText()=="" and F.Transfer.trip()==nil)
        """)
