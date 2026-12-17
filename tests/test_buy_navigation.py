"""Exercise the actual Buy widgets, including delayed auction house events, in Lua 5.1."""
import unittest

from test_addon import run
from test_deal_display import TIP


BUY = """
local F = ForeverFlip
local A, UI, T = F.AH, F.UI, F.Trade
F.db.settings.autoScan = false
F.db.settings.autoVerify = false
Enum.AuctionHouseFilter = {
    UncollectedOnly=1, UsableOnly=2, PoorQuality=6, CommonQuality=7,
    UncommonQuality=8, RareQuality=9, EpicQuality=10, LegendaryQuality=11,
}
enableBrowse(2)
enableHooks()
A.browseHooked=false
A.hookBrowse()
local function visible(text, kind)
    for _, w in ipairs(widgets) do
        if w:IsVisible() and (not kind or w.kind==kind) and w:GetText()==text then return w end
    end
    return nil
end
local function button(text)
    return assert(visible(text, 'Button'), 'missing button '..text)
end
local function label(text)
    return assert(visible(text, 'FontString'), 'missing label '..text)
end
local function toggle(text)
    local box = label(text).parent
    assert(box.kind=='CheckButton')
    -- WoW toggles the value before firing OnClick. The mock leaves it untouched.
    box:SetChecked(not box:GetChecked())
    box:Click()
end
local function query()
    return assert(lastCall('SendBrowseQuery'), 'no player query')[2]
end
local function editBoxes(parent)
    local out={}
    for _, w in ipairs(widgets) do
        if w:IsVisible() and w.kind=='EditBox' and w.parent==parent then out[#out+1]=w end
    end
    return unpack(out)
end
UI.win.show('buy')
local search = button('Search')
local input = editBoxes(search.parent)
local function quantityField()
    return assert(editBoxes(label('QUANTITY').parent))
end
"""

ORE = BUY + """
for i,name in ipairs({'Copper Ore','Iron Ore','Silver Ore','Gold Ore','Tin Ore'}) do
    addItem(70+i,name,8,'commodity')
    addAuction(70+i,15+i,2*i)
end
input:SetText('Ore')
search:Click()
browseAnswer()
local rows = label('Copper Ore').parent.parent
local function more()
    rows.scripts.OnMouseWheel(rows, -1)
end
local function quoteCopper()
    label('Copper Ore').parent:Click()
    assert(visible('Back') and not visible('Check price') and F.Deals.search)
    answer()
    local action=button('Buy (2 clicks)')
    action:Click()
    fire('COMMODITY_PRICE_UPDATED',16,16)
    assert(T.op and T.op.state=='quoted')
    return action
end
"""


SIMPLE = BUY + """
F.db.settings.mode='simple'
addItem(71,'Copper Ore',100,'commodity')
addAuction(71,16,2)
fullScan()
UI.showSimple()
local copper=UI.simple.rows[1]
assert(copper.key=='c:71' and copper:IsVisible())
IsModifiedClick=function(kind) return kind=='CHATLINK' end
local function buyRow(id)
    for _, widget in ipairs(widgets) do
        local entry=rawget(widget,'entry')
        if entry and entry.id==id and widget:IsVisible() then return widget end
    end
    return nil
end
local function filterIndicator()
    local filter=button('Filter')
    for _,w in ipairs(widgets) do
        if w.parent==filter and w.kind=='Texture' and select(2,w:GetSize())==2 then return w end
    end
    error('missing filter indicator')
end
"""


LISTINGS = BUY + """
addItem(71,'Rusty Hatchet',18,'item')
local cheap=addAuction(71,7900,1,'First')
local second=addAuction(71,8000,1,'Second')
second.minBid=4100
local bidOnly=addAuction(71,0,1,'Third')
bidOnly.minBid=3200
addAuction(71,10,1,'Me')
local get=C_AuctionHouse.GetItemSearchResultInfo
C_AuctionHouse.GetItemSearchResultInfo=function(key,index)
    local r=get(key,index)
    if r then
        r.timeLeft = r.auctionID==cheap.id and 2 or 3
        if r.auctionID==second.id then r.bidAmount,r.bidIncrement=4200,100 end
    end
    return r
end
input:SetText('Hatchet')
search:Click()
browseAnswer()
label('Rusty Hatchet').parent:Click()
assert(not visible('Check price') and not lastCall('PlaceBid') and F.Deals.search)
answer()
local function lot(id)
    for _,w in ipairs(widgets) do
        local e=rawget(w,'entry')
        if w:IsVisible() and e and e.lot and e.lot.auctionID==id then return w end
    end
end
"""

class ListingControls(unittest.TestCase):
    def test_partial_pages_wait_for_throttle_and_do_not_create_partial_orders(self):
        run(BUY + """
        addItem(71,"Copper Ore",8,"commodity")
        addAuction(71,101,2)
        input:SetText("Ore")
        search:Click()
        browseAnswer()
        label("Copper Ore").parent:Click()
        local full,asked=false,0
        C_AuctionHouse.HasFullCommoditySearchResults=function() return full end
        C_AuctionHouse.RequestMoreCommoditySearchResults=function(id) assert(id==71) asked=asked+1 end
        throttleReady=false
        answer()
        assert(F.Deals.search.waitPage and asked==0 and not F.Deals.browseOffer)
        run(0.5)
        assert(asked==0 and not lastCall("StartCommoditiesPurchase"))
        throttleReady=true
        run(0.5)
        assert(asked==1 and not F.Deals.browseOffer)
        answer()
        assert(asked==1 and not F.Deals.browseOffer)
        addAuction(71,110,4)
        full=true
        fire("COMMODITY_SEARCH_RESULTS_ADDED",71)
        assert(not F.Deals.search and visible("6 available"))
        quantityField():SetText("5")
        assert(F.Deals.browseOffer.cost==532 and not lastCall("StartCommoditiesPurchase"))
        """)

    def test_missing_page_disables_trade_and_allows_refresh(self):
        run(ORE + """
        label("Copper Ore").parent:Click()
        C_AuctionHouse.HasFullCommoditySearchResults=function() return false end
        C_AuctionHouse.RequestMoreCommoditySearchResults=function() return false end
        answer()
        assert(not F.Deals.search and not F.Deals.browseOffer)
        assert(visible("Incomplete results. Press Refresh to try again."))
        assert(not button("Buy"):IsEnabled() and button("Refresh"):IsEnabled())
        C_AuctionHouse.HasFullCommoditySearchResults=function() return true end
        button("Refresh"):Click()
        run(1)
        answer()
        assert(F.Deals.browseOffer.cost==16 and not T.op)
        """)

    def test_same_price_group_buys_and_books_one_auction(self):
        run(LISTINGS.replace("input:SetText('Hatchet')", """
        addAuction(71,7900,1,'First')
        addAuction(71,7900,1,'First')
        input:SetText('Hatchet')
        """) + TIP + """
        assert(visible('5 available') and lot(cheap.id).entry.count==3)
        local row=lot(cheap.id)
        row:GetScript('OnEnter')(row)
        assert(read():find('Available = 3',1,true) and read():find('Buyout = 79s',1,true),read())
        local other=lot(second.id)
        other:GetScript('OnEnter')(other)
        assert(read():find('Buyout = 80s',1,true) and read():find('Next bid = 43s',1,true),read())
        assert(read():find('Seller = Second',1,true) and not read():find('79s',1,true),read())
        row:Click()
        assert(F.Deals.browseOffer.qty==1 and F.Deals.browseOffer.cost==7900)
        button("Buyout"):Click()
        assert(T.op.qty==1 and T.op.cost==7900 and T.op.auctionID==cheap.id)
        T.onItemBought(cheap.id)
        local j=F.Engine.char().journal
        assert(j[#j].qty==1 and j[#j].amount==7900 and F.Engine.spent==7900)
        """)

    def test_hover_follows_quantity_and_changed_quote_without_extra_searches(self):
        run(BUY + TIP + """
        function GameTooltip:SetItemByID(id) self:SetHyperlink(link(id)) end
        addItem(71,'Copper Ore',8,'commodity')
        addAuction(71,101,2)
        addAuction(71,110,4)
        input:SetText('Ore')
        search:Click()
        browseAnswer()
        label('Copper Ore').parent:Click()
        answer()
        local request=lastCall('SendSearchQuery')
        local level
        for _,w in ipairs(widgets) do
            if w:IsVisible() and rawget(w,'entry') and w.entry.through==6 then level=w end
        end
        level:GetScript('OnEnter')(level)
        assert(read():find('Price each = 1s 10c',1,true) and read():find('Running total = 6s 42c',1,true),read())
        assert(not read():find('Your order',1,true),read())
        quantityField():SetText('3')
        assert(read():find('Estimated total = 3s 12c',1,true) and read():find('Quantity = 3',1,true),read())
        button("Buy (2 clicks)"):Click()
        fire("COMMODITY_PRICE_UPDATED",100,300)
        UI.refreshHousePage()
        assert(read():find("Final total = 3s",1,true) and read():find("Avg each = 1s",1,true),read())
        assert(not read():find("3s 12c",1,true),read())
        assert(request==lastCall('SendSearchQuery') and not lastCall('ConfirmCommoditiesPurchase'))
        """)

    def test_select_individual_buyout_and_return_to_search(self):
        run(LISTINGS + """
        assert(visible('3 available') and visible('Medium') and visible('Long'))
        assert(lot(cheap.id) and lot(second.id) and lot(bidOnly.id) and not lot(4))
        assert(F.Deals.browseOffer.cost==7900)
        lot(second.id):Click()
        assert(visible('Next bid 43s') and button('Bid'):IsEnabled())
        local selected=F.Deals.browseOffer
        assert(selected.cost==8000 and selected.lots[1].auctionID==second.id)
        assert(not lastCall('PlaceBid'))
        button('Buyout'):Click()
        local purchase=assert(lastCall('PlaceBid'))
        assert(purchase[2]==second.id and purchase[3]==8000)
        assert(T.op.qty==1 and T.op.auctionID==second.id)
        local request=lastCall('SendBrowseQuery')
        button('Back'):Click()
        assert(lastCall('SendBrowseQuery')==request and input:GetText()=='Hatchet')
        assert(visible('Rusty Hatchet') and not visible('Back') and T.op.state=='awaiting')
        """)

    def test_bid_only_row_requires_explicit_bid_and_records_actual_amount(self):
        run(LISTINGS+"""
        lot(bidOnly.id):Click()
        assert(not button('Buyout'):IsEnabled() and not F.Deals.browseOffer)
        local bid=button('Bid')
        local amount=editBoxes(bid.parent)
        amount:SetText('31s')
        assert(not bid:IsEnabled())
        amount:SetText('34s 2c')
        bid:Click()
        assert(not lastCall('PlaceBid') and button('Confirm bid'))
        amount:SetText('35s')
        assert(button('Bid') and not lastCall('PlaceBid'))
        bid:Click()
        bid:Click()
        local sent=assert(lastCall('PlaceBid'))
        assert(sent[2]==bidOnly.id and sent[3]==3500)
        assert(F.Engine.char().bids[sent[2]].amount==3500 and not T.op)
        assert(not bid:IsEnabled() and not F.Deals.browseOffer)
        """)

    def test_invalid_money_and_expired_bid_confirmation_do_not_spend(self):
        run(LISTINGS+"""
        lot(bidOnly.id):Click()
        local bid=button('Bid')
        local amount=editBoxes(bid.parent)
        for _,value in ipairs({'43s10s','32scc','41s 1g','0.35999g','4g1g','1 33s'}) do
            amount:SetText(value)
            assert(not bid:IsEnabled(),value)
        end
        amount:SetText('0.45g')
        bid:Click()
        assert(button('Confirm bid'))
        now=now+11
        bid:Click()
        assert(not lastCall('PlaceBid') and button('Confirm bid'))
        now=now+60
        UI.refreshHousePage()
        assert(not bid:IsEnabled() and not lastCall('PlaceBid') and button('Bid'))
        """)

    def test_changed_listing_and_invalid_bid_never_use_a_different_auction(self):
        run(LISTINGS+"""
        lot(second.id):Click()
        local bid=button('Bid')
        local amount=editBoxes(bid.parent)
        amount:SetText('80s')
        assert(not bid:IsEnabled())
        amount:SetText('43s')
        bid:Click()
        second.buyout=8300
        bid:Click()
        button('Buyout'):Click()
        assert(not lastCall('PlaceBid') and not T.op)
        """)

    def test_ignored_seller_and_replaced_search_disable_both_actions(self):
        run(LISTINGS+"""
        F.Sellers.set('Second',true)
        lot(second.id):Click()
        assert(not button('Bid'):IsEnabled() and not button('Buyout'):IsEnabled())
        lot(cheap.id):Click()
        assert(button('Buyout'):IsEnabled())
        F.AH.noteItemSearch({itemID=12})
        UI.refreshHousePage()
        assert(not button('Buyout'):IsEnabled() and not F.Deals.browseOffer and not T.op)
        """)

    def test_quantity_levels_and_local_changes_preserve_search_and_sort(self):
        run(BUY+"""
        addItem(71,'Copper Ore',8,'commodity')
        addAuction(71,101,2)
        addAuction(71,110,4)
        addAuction(71,110,3)
        input:SetText('Ore')
        search:Click()
        browseAnswer()
        label('Copper Ore').parent:Click()
        answer()
        local last=lastCall('SendSearchQuery')
        assert(visible('9 available'))
        local level
        for _,w in ipairs(widgets) do
            if w:IsVisible() and rawget(w,'entry') and w.entry.through==9 then level=w end
        end
        assert(level.entry.count==7)
        level:Click()
        assert(quantityField():GetText()=='9' and F.Deals.browseOffer.cost==972)
        quantityField():SetText('3')
        assert(F.Deals.browseOffer.cost==312 and F.Deals.browseOffer.maxUnit==110)
        assert(last==lastCall('SendSearchQuery') and not lastCall('StartCommoditiesPurchase'))
        now=now+F.Deals.FRESH+1
        UI.refreshHousePage()
        assert(not F.Deals.browseOffer and not button('Buy'):IsEnabled())
        """)

class BuyNavigationTests(unittest.TestCase):
    def test_multiple_price_levels_purchase_with_private_order_and_no_automatic_confirmation(self):
        run(BUY + """
        addItem(71,'Copper Ore',8,'commodity')
        addAuction(71,16,2)
        addAuction(71,24,4)
        local existing={qty=4,max=15,resell=90}
        F.Shopping.orders['c:71']=existing
        input:SetText('Ore')
        search:Click()
        browseAnswer()
        label('Copper Ore').parent:Click()
        answer()
        local quantity=quantityField()
        quantity:SetText('4')
        local action=button('Buy (2 clicks)')
        local deal=assert(F.Deals.forPurchase('c:71','browse'))
        assert(deal.qty==4 and deal.cost==80 and deal.maxUnit==24 and #deal.lots==2)
        assert(action:IsEnabled() and not lastCall('StartCommoditiesPurchase'))
        action:Click()
        fire('COMMODITY_PRICE_UPDATED',20,80)
        UI.refreshHousePage()
        assert(T.op.state=='quoted' and not action:IsEnabled())
        action:Click()
        assert(not lastCall('ConfirmCommoditiesPurchase'))
        now=now+1
        UI.refreshHousePage()
        assert(action:IsEnabled())
        action:Click()
        assert(T.op.state=='awaiting' and lastCall('ConfirmCommoditiesPurchase')[3]==4)
        fire('COMMODITY_PURCHASE_SUCCEEDED')
        UI.refreshHousePage()
        local e=F.Engine.char().journal
        assert(not T.op and e[#e].qty==4 and e[#e].amount==80)
        assert(F.Shopping.orders['c:71']==existing and existing.qty==4)
        assert(not F.Deals.forPurchase('c:71','browse'))
        """)

    def test_malformed_or_raised_quote_never_confirms_or_leaves_an_order(self):
        for total in ('0', '-1', '16.5', '20', '0/0'):
            with self.subTest(total=total):
                run(ORE + """
                label('Copper Ore').parent:Click()
                answer()
                local action=button('Buy (2 clicks)')
                action:Click()
                fire('COMMODITY_PRICE_UPDATED',16,"""+total+""")
                UI.refreshHousePage()
                assert(not T.op and not next(F.Shopping.orders))
                assert(lastCall('CancelCommoditiesPurchase') and not lastCall('ConfirmCommoditiesPurchase'))
                assert(not F.Deals.searching() and not action:IsEnabled() and button('Refresh'):IsEnabled())
                """)

    def test_insufficient_gold_or_a_changed_spending_limit_cancels_the_quote(self):
        for edit in ("money=10", "F.db.settings.spendLimit=1;F.Engine.spent=9990"):
            with self.subTest(edit=edit):
                run(ORE + """
                local action=quoteCopper()
                """ + edit + """
                now=now+1
                UI.refreshHousePage()
                action:Click()
                assert(not T.op and lastCall('CancelCommoditiesPurchase'))
                assert(not lastCall('ConfirmCommoditiesPurchase'))
                """)

    def test_a_replaced_selection_or_quantity_cannot_reuse_a_delayed_check(self):
        run(ORE + """
        label('Copper Ore').parent:Click()
        local quantity=quantityField()
        assert(not quantity:IsEnabled())
        quantity:SetText('2')
        answer()
        assert(F.Deals.browseOffer.qty==2 and F.Deals.browseOffer.cost==32)
        now=now+1
        button('Refresh'):Click()
        assert(not F.Deals.browseOffer)
        button('Back'):Click()
        label('Iron Ore').parent:Click()
        answer()
        assert(not F.Deals.browseOffer and not T.op and visible('Loading auctions…'))
        """)

    def test_theme_keeps_favorite_focus_and_validation_outlines(self):
        run(BUY + """
        local theme=UI.theme
        local star
        for _,w in ipairs(widgets) do
            if w.kind=='Button' and w.parent==search.parent and w:GetText()=='' then star=w end
        end
        assert(star):Click()
        local b,s=input.codexField,star.codexSlice
        local function tint(self,r,g,b) self.tint={r,g,b} end
        b.ring.SetVertexColor,s.ring.SetVertexColor=tint,tint
        local function check(box,color)
            assert(box.ring:IsShown())
            for i=1,3 do assert(box.ring.tint[i]==color[i]) end
        end
        input:GetScript('OnEditFocusGained')(input)
        F.db.settings.accent='amber'
        theme.applyPreferences()
        check(b,theme.rgb.word)
        check(s,theme.rgb.coin)
        input:GetScript('OnEditFocusLost')(input)
        theme.fieldOutline(input,theme.rgb.red)
        theme.applyPreferences()
        check(b,theme.rgb.red)
        star:Click()
        check(s,theme.rgb.hair)
        """)

    def test_search_focus_and_scaling_keep_the_query_and_filters_live(self):
        run(BUY + """
        local b=input.codexField
        function input:GetWidth() return self.width end
        function input:GetHeight() return 35 end
        UI.theme.refreshEdges()
        local function check(filtered)
            assert(b.art:IsShown()==filtered)
            assert(b.m:IsShown()~=filtered and b.ring:IsShown()~=filtered)
        end
        check(true)
        input:GetScript('OnEditFocusGained')(input)
        assert(not input.ghost:IsShown())
        check(false)
        input:SetText('Ore')
        input:GetScript('OnEditFocusLost')(input)
        check(true)
        assert(not input.ghost:IsShown())
        local ratio=UI.theme.pixelRatio
        UI.theme.pixelRatio=function() return .85 end
        UI.theme.refreshEdges()
        check(false)
        UI.theme.pixelRatio=ratio
        UI.theme.refreshEdges()
        check(true)
        UI.theme.fieldOutline(input, UI.theme.rgb.red)
        check(false)
        UI.theme.fieldOutline(input, nil)
        check(true)
        button('Filter'):Click()
        toggle('Usable Only')
        button('Apply'):Click()
        assert(query().searchString=='Ore' and input:GetText()=='Ore')
        """)

    def test_simple_shift_search_replaces_the_visible_query_and_restores_filters_on_exit(self):
        run(SIMPLE + """
        input:SetText('Silk')
        label('Armor').parent:Click()
        label('Cloth').parent:Click()
        label('Chest').parent:Click()
        button('Filter'):Click()
        local apply=button('Apply')
        local low,high,quality,minimum=editBoxes(apply.parent)
        low:SetText('25'); quality:SetText('4'); minimum:SetText('3')
        toggle('Usable Only')
        apply:Click()
        local indicator=filterIndicator()
        assert(indicator:IsVisible())
        local before=A.browseSerial
        addAuction(71,16,5) -- the local scan still has only two
        copper:Click()
        assert(UI.win.view=='buy' and input:IsVisible() and input:GetText()=='Copper Ore')
        assert(not indicator:IsVisible() and not visible('Chest'))
        assert(A.browseSerial==before+1, 'a single new query')
        local q=query()
        assert(q.searchString=='Copper Ore' and #q.itemClassFilters==0 and #q.filters==0)
        assert(not q.minLevel and not q.maxLevel)
        browseAnswer()
        assert(buyRow(71).entry.count==7 and not UI.simpleState.selected)
        UI.win.show('sell'); UI.win.show('buy')
        assert(input:GetText()=='Silk' and visible('Chest') and indicator:IsVisible())
        button('Filter'):Click()
        assert(low:GetText()=='25' and quality:GetText()=='4' and minimum:GetText()=='3')
        assert(label('Usable Only').parent:GetChecked())
        apply:Click()
        assert(#query().itemClassFilters==2 and query().itemClassFilters[1].inventoryType==5)
        """)

    def test_explicit_category_and_filter_changes_after_shift_search_survive_tab_switch(self):
        run(SIMPLE + """
        label('Weapons').parent:Click()
        copper:Click()
        input:SetText('Ore')
        search:Click()
        assert(#query().itemClassFilters==0)
        label('Trade Goods').parent:Click()
        label('Metal & Stone').parent:Click()
        button('Filter'):Click()
        toggle('Uncollected Only')
        button('Apply'):Click()
        UI.win.show('sell'); UI.win.show('buy')
        assert(input:GetText()=='Ore' and visible('Metal & Stone') and filterIndicator():IsVisible())
        search:Click()
        local q=query()
        assert(#q.itemClassFilters==1 and q.itemClassFilters[1].subClassID==7)
        assert(#q.filters==1 and q.filters[1]==Enum.AuctionHouseFilter.UncollectedOnly)
        """)

    def test_shift_lookup_bypasses_favorites_and_ignores_a_replaced_reply(self):
        run(SIMPLE + """
        addItem(72,'Iron Ore',1,'commodity'); addAuction(72,17,1)
        local favorite
        for _,w in ipairs(widgets) do
            if w.kind=='Button' and w.parent==search.parent and w:GetText()=='' then favorite=w end
        end
        assert(favorite):Click()
        assert(not buyRow(71))
        copper:Click()
        C_AuctionHouse.SendBrowseQuery({searchString='Iron',sorts={},filters={},itemClassFilters={}})
        browseAnswer()
        assert(not buyRow(72))
        copper:Click()
        browseAnswer()
        assert(buyRow(71) and not F.db.settings.favorites['c:71'])
        UI.win.show('sell'); UI.win.show('buy')
        assert(not buyRow(71), 'previous favorites mode restored')
        """)

    def test_simple_shift_click_while_typing_chat_does_not_change_buy(self):
        run(SIMPLE + """
        local inserted
        ChatFrameUtil={GetActiveWindow=function() return {} end,
            InsertLink=function(s) inserted=s; return true end}
        input:SetText('Iron')
        local before=A.browseSerial
        copper:Click()
        assert(inserted==link(71) and input:GetText()=='Iron' and A.browseSerial==before)
        """)

    def test_shift_lookup_cancels_the_previous_quote_without_confirming_it(self):
        run(SIMPLE + """
        addItem(72,'Iron Ore',1,'commodity'); addAuction(72,17,1)
        input:SetText('Iron')
        search:Click()
        browseAnswer()
        buyRow(72):Click()
        answer()
        local action=button('Buy (2 clicks)')
        action:Click()
        fire('COMMODITY_PRICE_UPDATED',17,17)
        assert(T.op and T.op.state=='quoted')
        copper:Click()
        assert(not T.op and lastCall('CancelCommoditiesPurchase') and not action:IsVisible())
        browseAnswer()
        assert(buyRow(71) and not buyRow(72))
        assert(not lastCall('ConfirmCommoditiesPurchase') and not lastCall('PlaceBid'))
        """)

    def test_shift_lookup_waits_for_the_server_without_unfiltered_retry(self):
        run(SIMPLE + """
        throttleReady=false
        local before=A.browseSerial
        copper:Click()
        assert(input:GetText()=='Copper Ore' and A.browseSerial==before)
        throttleReady=true
        fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
        run(1)
        assert(A.browseSerial==before+1 and query().searchString=='Copper Ore')
        browseAnswer()
        assert(buyRow(71))
        """)

    def test_category_expansion_sends_only_the_selected_branch(self):
        run(BUY + """
        input:SetText('Cloth')
        local goods = label('Trade Goods').parent
        assert(not visible('Cloth','FontString'))
        goods:Click()
        local cloth = label('Cloth').parent
        local group = query().itemClassFilters
        assert(#group==9)
        for i, sub in ipairs({1,5,6,7,8,9,12,10,11}) do
            assert(group[i].classID==7 and group[i].subClassID==sub)
        end
        local serial=A.browseSerial
        goods:Click()
        assert(not cloth:IsVisible())
        goods:Click()
        assert(cloth:IsVisible() and A.browseSerial==serial, 'expanding alone does not search')
        cloth:Click()
        local q=query()
        assert(q.searchString=='Cloth' and #q.itemClassFilters==1 and #q.filters==0)
        local entry=q.itemClassFilters[1]
        assert(entry.classID==7 and entry.subClassID==5 and entry.inventoryType==nil)
        label('Containers').parent:Click()
        assert(not cloth:IsVisible() and visible('Regular Bags'))
        label('Regular Bags').parent:Click()
        local bags=query().itemClassFilters
        assert(#bags==2 and bags[1].classID==1 and bags[1].subClassID==0 and bags[2].subClassID==1)
        label('All').parent:Click()
        assert(not visible('Regular Bags') and #query().itemClassFilters==0)
        assert(input:GetText()=='Cloth')
        """)

    def test_armor_uses_inventory_types_and_includes_robes(self):
        run(BUY + """
        label('Armor').parent:Click()
        label('Plate').parent:Click()
        local entries=query().itemClassFilters
        assert(#entries==11 and entries[1].inventoryType==nil)
        for i,slot in ipairs({1,3,5,6,7,8,9,10,28,20}) do
            local e=entries[i+1]
            assert(e.classID==4 and e.subClassID==4 and e.inventoryType==slot)
        end
        """)

    def test_chest_limits_cloth_to_chests_and_robes_until_parent_selected(self):
        run(BUY + """
        label('Armor').parent:Click()
        local cloth=label('Cloth').parent
        cloth:Click()
        local broader=query().itemClassFilters
        assert(#broader>2)
        label('Chest').parent:Click()
        local slots=query().itemClassFilters
        assert(#slots==2)
        for i,slot in ipairs({5,20}) do
            assert(slots[i].classID==4 and slots[i].subClassID==1 and slots[i].inventoryType==slot)
        end
        cloth:Click()
        local restored=query().itemClassFilters
        assert(#restored==#broader)
        for i,entry in ipairs(restored) do
            assert(entry.classID==4 and entry.subClassID==1 and entry.inventoryType==broader[i].inventoryType)
        end
        local serial=A.browseSerial
        local expanded=visible('Chest')~=nil
        cloth:Click()
        assert((visible('Chest')~=nil)~=expanded and A.browseSerial==serial)
        cloth:Click()
        assert((visible('Chest')~=nil)==expanded and A.browseSerial==serial)
        """)

    def test_level_range_quality_shortcut_and_independent_checkboxes(self):
        run(BUY + """
        label('Trade Goods').parent:Click()
        label('Cloth').parent:Click()
        button('Filter'):Click()
        local apply=button('Apply')
        local low,high,quality,minimum=editBoxes(apply.parent)
        low:SetText('35'); high:SetText('34')
        local serial=A.browseSerial
        apply:Click()
        assert(visible('Minimum level exceeds maximum level') and A.browseSerial==serial)
        low:SetText('15'); minimum:SetText('12')
        quality:SetText('9')
        assert(quality:GetText()=='5' and not label('Epic').parent:GetChecked())
        quality:SetText('3')
        assert(not label('Uncommon').parent:GetChecked() and label('Rare').parent:GetChecked())
        toggle('Epic')
        assert(quality:GetText()=='', 'noncontiguous qualities have no minimum shortcut')
        toggle('Usable Only'); toggle('Uncollected Only')
        high.scripts.OnEnterPressed(high)
        local q=query()
        assert(not apply:IsVisible() and q.minLevel==15 and q.maxLevel==34)
        assert(#q.itemClassFilters==1 and q.itemClassFilters[1].subClassID==5)
        table.sort(q.filters)
        assert(table.concat(q.filters,',')=='1,2,9,11')
        button('Filter'):Click()
        assert(minimum:GetText()=='12' and not label('Epic').parent:GetChecked())
        assert(label('Rare').parent:GetChecked() and label('Legendary').parent:GetChecked())
        low:SetText('8')
        low.scripts.OnEscapePressed(low)
        button('Filter'):Click()
        assert(low:GetText()=='15', 'Escape discards edits')
        button('Reset'):Click()
        q=query()
        assert(not q.minLevel and not q.maxLevel and #q.filters==0)
        assert(#q.itemClassFilters==1 and q.itemClassFilters[1].subClassID==5)
        button('Filter'):Click()
        assert(minimum:GetText()=='' and not label('Usable Only').parent:GetChecked())
        assert(not label('Uncollected Only').parent:GetChecked() and label('Epic').parent:GetChecked())
        """)

    def test_empty_rarity_selection_never_sends_an_unfiltered_query(self):
        run(BUY + """
        button('Filter'):Click()
        for _, name in ipairs({'Poor','Common','Uncommon','Rare','Epic','Legendary'}) do toggle(name) end
        button('Apply'):Click()
        assert(not lastCall('SendBrowseQuery') and visible('No items found'))
        """)

    def test_unavailable_item_class_does_not_break_local_preview_or_match_a_category(self):
        run(BUY + """
        addItem(71,'Copper Ore',8,'commodity')
        F.Scan.last={scope=F.Engine.scope(),at=now,stats={},groups={
            ['c:71']={id=71,rows={{unit=18,qty=4}}}
        }}
        C_AuctionHouse.SendBrowseQuery=nil
        C_Item.GetItemInfoInstant=function() error('lookup unavailable') end
        C_Item.IsItemDataCachedByID=function() error('cache unavailable') end
        label('All').parent:Click()
        assert(visible('Copper Ore'))
        label('Trade Goods').parent:Click()
        assert(not visible('Copper Ore') and visible('Filters unavailable'))
        """)

    def test_broad_server_page_cannot_fill_cloth_with_other_items(self):
        run(BUY + """
        addItem(71,'Linen Cloth',8,'commodity')
        addItem(72,'Copper Ore',8,'commodity')
        addAuction(71,12,10)
        addAuction(72,10,20)
        C_Item.GetItemInfoInstant=function(id)
            return id, '', '', '', 1, 7, id==71 and 5 or 7
        end
        label('Trade Goods').parent:Click()
        label('Cloth').parent:Click()
        browseAnswer()
        assert(visible('Linen Cloth') and not visible('Copper Ore'))
        label('Metal & Stone').parent:Click()
        browseAnswer()
        assert(not visible('Linen Cloth') and visible('Copper Ore'))
        """)

    def test_minimum_available_is_applied_locally_to_server_rows(self):
        run(ORE + """
        button('Filter'):Click()
        local apply=button('Apply')
        local _,_,_,minimum=editBoxes(apply.parent)
        minimum:SetText('4')
        apply:Click()
        browseAnswer()
        assert(not visible('Copper Ore') and visible('Iron Ore'))
        more(); browseAnswer()
        assert(visible('Silver Ore') and not visible('Copper Ore'))
        """)

    def test_wheel_loads_pages_once_and_preserves_earlier_rows(self):
        run(ORE + """
        assert(visible('Iron Ore') and not visible('Silver Ore'))
        more(); more()
        assert(browsePendingNow())
        browseAnswer()
        assert(visible('Copper Ore') and visible('Gold Ore') and not visible('Tin Ore'))
        more(); browseAnswer()
        assert(visible('Copper Ore') and visible('Silver Ore') and visible('Tin Ore'))
        more()
        local count=0
        for _,call in ipairs(calls) do
            if call[1]=='RequestMoreBrowseResults' then count=count+1 end
        end
        assert(count==2 and not browsePendingNow())
        """)

    def test_edited_input_and_foreign_browse_invalidate_outstanding_replies(self):
        run(ORE + """
        input:SetText('Silver')
        input.scripts.OnEnterPressed(input)
        input:SetText('Gold')
        browseAnswer()
        assert(not visible('Silver Ore'))
        search:Click()
        C_AuctionHouse.SendBrowseQuery({searchString='Tin',sorts={},filters={},itemClassFilters={}})
        browseAnswer()
        assert(not visible('Tin Ore'), 'another browse replaced this search')
        search:Click()
        browseAnswer()
        assert(visible('Gold Ore') and not visible('Tin Ore'))
        """)

    def test_busy_house_defers_new_query_and_ignores_the_previous_reply(self):
        run(BUY + """
        addItem(71,'Copper Ore',8,'commodity'); addAuction(71,16,2)
        addItem(72,'Iron Ore',8,'commodity'); addAuction(72,17,2)
        input:SetText('Copper')
        search:Click()
        throttleReady=false
        input:SetText('Iron')
        search:Click()
        assert(query().searchString=='Copper')
        browseAnswer()
        assert(not visible('Copper Ore'))
        run(2)
        assert(not browsePendingNow())
        throttleReady=true
        fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
        run(1)
        assert(A.browseSerial==2 and query().searchString=='Iron')
        browseAnswer()
        assert(visible('Iron Ore') and not visible('Copper Ore'))
        """)

    def test_failed_next_page_preserves_rows_and_rejects_late_additions(self):
        run(ORE + """
        more()
        fire('AUCTION_HOUSE_BROWSE_FAILURE')
        assert(visible('The auction house is busy. Try again in a moment.'))
        assert(visible('Copper Ore') and visible('Iron Ore'))
        browseAnswer()
        assert(not visible('Silver Ore') and not visible('Gold Ore'))
        assert(A.browseSerial==1, 'a page failure must not restart the search')
        """)

    def test_unanswered_query_times_out_without_more_input_and_ignores_late_reply(self):
        run(BUY + """
        addItem(71,'Copper Ore',8,'commodity'); addAuction(71,16,2)
        input:SetText('Copper')
        search:Click()
        assert(visible('Search…'))
        run(F.Shopping.LOOKUP_TIMEOUT+3)
        assert(visible('The auction house is busy. Try again in a moment.'), 'request should time out while idle')
        browseAnswer()
        assert(not visible('Copper Ore'))
        search:Click()
        browseAnswer()
        assert(visible('Copper Ore'))
        """)

    def test_changing_row_restores_old_order_and_ignores_old_price_check(self):
        run(ORE + """
        assert(F.Shopping.order('c:71', 20, 2, 'Copper Ore'))
        local old=F.Shopping.orderEntry('c:71')
        label('Copper Ore').parent:Click()
        local check=button('Refresh')
        assert(F.Deals.search and F.Shopping.orderEntry('c:71')==old)
        button('Back'):Click()
        label('Iron Ore').parent:Click()
        assert(F.Shopping.orderEntry('c:71')==old)
        answer()
        assert(check:IsVisible() and not check:IsEnabled() and visible('Loading auctions…'))
        assert(not F.Deals.browseOffer)
        assert(not T.op and not lastCall('StartCommoditiesPurchase') and not lastCall('PlaceBid'))
        """)

    def test_price_check_started_before_the_next_page_can_finish_after_it(self):
        run(ORE + """
        more()
        label('Copper Ore').parent:Click()
        local action=button('Buy')
        assert(not F.Shopping.orderEntry('c:71') and F.Deals.search)
        browseAnswer()
        assert(action:IsVisible() and not F.Shopping.orderEntry('c:71'))
        answer()
        assert(not F.Shopping.orderEntry('c:71'))
        assert(action:IsEnabled() and action:GetText()=='Buy (2 clicks)')
        assert(not lastCall('StartCommoditiesPurchase') and not lastCall('PlaceBid'))
        """)

    def test_pagination_keeps_an_unchanged_quote_but_drops_a_repriced_row(self):
        run(ORE + """
        more()
        local action=quoteCopper()
        local quote=T.op
        browseAnswer()
        assert(not visible('Silver Ore') and action:IsVisible() and T.op==quote)
        assert(not lastCall('CancelCommoditiesPurchase'))
        fire('AUCTION_HOUSE_BROWSE_RESULTS_ADDED', {
            {itemKey={itemID=71,itemLevel=0,itemSuffix=0,battlePetSpeciesID=0},minPrice=14,totalQuantity=2}
        })
        assert(visible('Silver Ore') and not action:IsVisible() and not T.op and lastCall('CancelCommoditiesPurchase'))
        assert(not lastCall('ConfirmCommoditiesPurchase'))
        """)

    def test_category_change_cancels_the_quote_and_drops_the_selection(self):
        run(ORE + """
        local action=quoteCopper()
        more()
        assert(not browsePendingNow(), 'do not request more while an item is selected')
        label('Trade Goods').parent:Click()
        assert(not action:IsVisible() and not T.op and lastCall('CancelCommoditiesPurchase'))
        assert(not lastCall('ConfirmCommoditiesPurchase') and not lastCall('PlaceBid'))
        """)
