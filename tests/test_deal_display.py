import unittest

from test_addon import run
from test_status_ui import SETUP, SALEABILITY


TIP = """
local market = F.Data.market(F.db, F.Engine.scope())
market.scannedAt=now
local function read()
    return (table.concat(tooltipLines," ## "):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""))
end
function GameTooltip:SetOwner(owner) self.owner=owner end
function GameTooltip:GetOwner() return self.owner end
function GameTooltip:IsOwned(owner) return self.owner==owner end
function GameTooltip:SetHyperlink(s)
    self.itemLink=s
    tooltipLines={}
    for _,fn in ipairs(tooltipCalls) do fn(self) end
end
local function hover(r)
    r.iconTip:GetScript("OnEnter")(r.iconTip)
    return read()
end
"""


class DealDisplay(unittest.TestCase):
    def test_current_offer_remains_visible_without_stale_market_recommendations(self):
        run(SETUP + TIP + """
        local d=deal(10)
        d.offer={qty=17,cost=340,profit=1360}
        d.qty,d.cost=0,0
        D.list={d}
        market.scannedAt=now-UI.STALE_AFTER-60
        UI.show("deals:vendor")
        local r=UI.vendorTable.rows[1]
        local tip=hover(r)
        assert(tip:find("17 units",1,true) and tip:find("Available to buy = 0 units",1,true),tip)
        assert(tip:find("data out of date",1,true) and not tip:find("Sure =",1,true),tip)
        now=now+D.FRESH+1
        tip=hover(r)
        assert(tip:find("data out of date",1,true) and not tip:find("17 units",1,true),tip)
        """)

    def test_vendor_full_offer_and_wallet_share_do_not_reuse_the_resale_tooltip(self):
        run(SETUP + TIP + """
        local d, v = deal(10,"flip"),deal(10)
        d.alt,d.exit,d.cost,d.qty = v,850,742,1
        v.offer = {qty=173,cost=128539,profit=346}
        v.exit,v.qty,v.cost,v.maxUnit,v.profit=745,3,2226,744,9
        v.rows={{unit=741,qty=1},{unit=743,qty=2}}
        D.list={d}
        UI.show("deals:flip")
        local resale = hover(UI.dealTable.rows[1])
        assert(resale:find("Sells at = 8s 50c",1,true),resale)
        UI.show("deals:vendor")
        local row=UI.vendorTable.rows[1]
        local tip=hover(row)
        assert(tip:find("Avg each = 7s 43c",1,true) and tip:find("173 units",1,true),tip)
        assert(tip:find("12g 85s 39c",1,true) and tip:find("Available to buy = (3 units)  22s 26c",1,true),tip)
        assert(tip:find("Sells at = 7s 45c",1,true) and tip:find("Sure = 100%",1,true),tip)
        assert(tip:find("Lowest AH price",1,true) and tip:find("7s 41c",1,true),tip)
        assert(not tip:find("8s 50c",1,true),tip)
        v.offer.cost = 128540
        UI.refreshDeals()
        assert(read():find("12g 85s 40c",1,true) and read():find("~7s 43c",1,true),read())
        F.db.settings.moneyStyle="short"
        UI.refreshDeals()
        assert(read():find("12.854g",1,true),read())
        """)

    def test_resale_price_preview_and_demand_follow_the_row_as_it_changes(self):
        run(SALEABILITY + TIP + """
        local r=row("c:10")
        local before=hover(r)
        assert(before:find("Estimated sales / day = ~8.0",1,true),before)
        UI.selected=r.key
        UI.dealCheck={key=r.key,price=811}
        UI.refreshDeals()
        local preview=read()
        assert(preview:find("Sells at = (Check Sure)  8s 11c",1,true),preview)
        local rate=r.cols[5]:GetText():gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
        assert(preview:find("Estimated sales / day = "..rate,1,true),preview)
        UI.dealCheck=nil
        UI.refreshDeals()
        assert(read():find("Sells at = 10s 00c",1,true),read())
        """)

    def test_newest_price_check_replaces_a_stale_low_including_no_listings(self):
        run(SETUP + """
        local key="c:10"
        local history={[key]={days={{d=math.floor(now/86400),min=101}},scan={at=now-20}}}
        F.Trade.prices[key]={at=now,rows={{unit=100}}}
        assert(UI.lowestFor(history,key,10,now)==100)
        F.Trade.prices[key].rows={}
        assert(UI.lowestFor(history,key,10,now)==nil)
        F.Trade.prices[key]={at=now-30,rows={{unit=89}}}
        assert(UI.lowestFor(history,key,10,now)==101)
        """)

    def test_final_quote_distinguishes_total_average_previous_and_single_lot(self):
        run(SETUP + TIP + """
        local d=deal(10)
        d.qty,d.cost,d.exit,d.profit=19,38200,2110,1890
        D.list={d}
        UI.show("deals:vendor")
        UI.selected=d.key
        UI.refreshDeals()
        hover(UI.vendorTable.rows[1])
        local p=UI.dealPrice
        assert(p:IsShown() and p.detail:find("19 units",1,true) and p.detail:find("~20s 11c",1,true),p.detail)
        assert(p.detail:find("Estimated total 3g 82s",1,true),p.detail)
        UI.buyDeal(d.key)
        assert(F.Trade.op and F.Trade.op.state=="quote")
        fire("COMMODITY_PRICE_UPDATED",1347,25600)
        UI.refresh()
        assert(p.detail:find("Final total 2g 56s",1,true) and p.detail:find("was 3g 82s",1,true),p.detail)
        assert(p.detail:find("~13s 47c",1,true) and UI.buyButton:GetText()=="Confirm 2g 56s",p.detail)
        assert(read():find("Final total = (19 units)  2g 56s",1,true) and read():find("Final average = ~13s 47c",1,true),read())
        assert(not lastCall("ConfirmCommoditiesPurchase"))
        d.qty=18
        UI.refresh()
        assert(not F.Trade.op and not UI.buyButton:GetText():find("Confirm"))
        d.kind="item"
        d.lots={{qty=1,unit=11555}}
        local each,total=UI.purchaseSummary(d)
        assert(each:find("1 of 19",1,true) and total:find("1g 15s 55c",1,true),each..total)
        """)

    def test_blocked_item_stops_an_independent_vendor_quote_at_each_step(self):
        run(SETUP + """
        local T,S=F.Trade,F.Shopping
        local d=deal(10)
        D.list={d}
        assert(T.canBuy(d))
        S.block(d.key)
        assert(not T.canBuy(d))
        S.unblock(d.key)
        D.list={d}
        assert(T.buy(d.key,'vendor'))
        T.onQuote(d.cost,d.cost)
        assert(T.op and T.op.state=='quoted')
        S.block(d.key)
        D.list={d}
        assert(not T.confirm())
        assert(lastCall('CancelCommoditiesPurchase') and not lastCall('ConfirmCommoditiesPurchase'))
        assert(not T.op)
        """)

    def test_bad_auction_quote_is_rejected(self):
        run(SETUP + """
        local T=F.Trade
        for _,q in ipairs({{0,80},{101,90},{2,2},{0/0,80},{4,101}}) do
            T.op={state="quote",key="c:10",qty=4,cost=100,kind="commodity",browseOrder={}}
            T.onQuote(q[1],q[2])
            assert(not T.op and lastCall("CancelCommoditiesPurchase"))
        end
        """)

    def test_short_style_is_exact_in_editors_wallet_and_all_sizes(self):
        run(SETUP + """
        local U=F.Util
        F.db.settings.moneyStyle="short"
        U.coins=true
        for _,amount in ipairs({0,1,20,99,100,101,1030,10000,10005,84325,9876543210}) do
            local short=U.plainMoney(amount)
            assert(U.parseMoney(short)==amount,short)
            for _,format in ipairs({U.wallet,U.tableMoney,U.noteMoney,U.tileMoney,U.money,U.largeMoney,
                U.insightMoney,U.tradeMoney,U.exactMoney}) do
                assert(format(amount)==short and format(-amount)==(amount>0 and "-"..short or short),short)
            end
        end
        assert(U.wallet(84325)=="8.4325g")
        """)
