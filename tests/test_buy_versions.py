"""The Buy table may receive several item keys for one item ID."""
import unittest

from test_addon import SETUP, run
from test_buy_navigation import BUY, ORE


GEAR = BUY + SETUP + """
fullScan()
local healing = 'Northern Shortsword of Healing'
local nature = 'Northern Shortsword of Nature Protection'
local function gear(level, suffix, price, quantity)
    return {itemKey={itemID=20, itemLevel=level, itemSuffix=suffix, battlePetSpeciesID=0},
            minPrice=price, totalQuantity=quantity}
end
local function show(results)
    input:SetText('Northern Shortsword')
    search:Click()
    browseShown=results
    fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
end
local function row(title)
    return label(title).parent.entry
end
local function noPurchase()
    assert(not lastCall('PlaceBid') and not lastCall('StartCommoditiesPurchase') and not T.op)
end
"""


STARS = """
local function favorites()
    for _, w in ipairs(widgets) do
        if w.kind=='Button' and w.parent==search.parent and w:GetText()=='' then
            w:Click()
            return
        end
    end
    error('missing favorites toggle')
end
local function pageCalls()
    local n=0
    for _,c in ipairs(calls) do if c[1]=='RequestMoreBrowseResults' then n=n+1 end end
    return n
end
local function buyRow(title)
    for _, w in ipairs(widgets) do
        local e=w:IsVisible() and w.entry
        if type(e)=='table' and e.title==title then return w end
    end
end
"""


INSPECT = GEAR + """
local requests={}
local original=C_AuctionHouse.SendSearchQuery
C_AuctionHouse.SendSearchQuery=function(...)
    requests[#requests+1]={...}
    return original(...)
end
local get=C_Item.GetItemInfo
C_Item.GetItemInfo=function(item)
    if item==link(20,healing) then return healing,item,3,44,18 end
    if item==link(20,nature) then return nature,item,2,44,22 end
    return get(item)
end
local function expand(low,high,skip)
    input:SetText('Northern Shortsword')
    button('Filter'):Click()
    local apply=button('Apply')
    local a,b=editBoxes(apply.parent)
    a:SetText(low or '')
    b:SetText(high or '')
    if skip then toggle(skip) end
    apply:Click()
    browseAnswer()
    local entry=label('Northern Shortsword · View variants').parent
    entry.scripts.OnClick(entry,'LeftButton')
end
"""


class BuyVersions(unittest.TestCase):
    def test_bid_only_gear_opens_its_exact_level_and_never_uses_a_buyout(self):
        run(GEAR + """
        F.db.itemKeys={}
        local C=C_AuctionHouse
        C.GetItemKeySampleLink=function(k) return link(20,healing) end
        local bid=addAuction(20,0,1,'Third',healing)
        bid.minBid=3200
        C.GetNumItemSearchResults=function() return 1 end
        C.GetItemSearchResultInfo=function(k,i)
            assert(k.itemLevel==42 and k.itemSuffix==123)
            return {auctionID=bid.id,quantity=1,itemLink=link(20,healing),minBid=3200,owners={'Third'}}
        end
        show({gear(42,123,0,1)})
        assert(row(healing).price==0)
        label(healing).parent:Click()
        assert(F.Deals.search and F.Deals.search.phase=='keys')
        answer()
        assert(visible('CURRENT BID') and not button('Buyout'):IsEnabled())
        local found=false
        for _,w in ipairs(widgets) do
            local e=rawget(w,'entry')
            if w:IsVisible() and e and e.lot and e.lot.auctionID==bid.id then found=true end
        end
        assert(found,'missing bid-only gear')
        noPurchase()
        """)

    def test_gear_name_lookup_keeps_bid_only_level_alongside_buyouts(self):
        run(GEAR + """
        F.db.itemKeys={}
        local C=C_AuctionHouse
        local key=F.Util.key('gear',20,healing)
        C.HasFullBrowseResults=function() return true end
        C.GetBrowseResults=function() return {gear(11,101,900,1),gear(12,102,0,1)} end
        local ids={}
        C.SendSearchQuery=function(k) ids[#ids+1]=k.itemLevel end
        local complete
        assert(F.Deals.enqueue(key,function(_,rows,done) complete=done end,nil,nil,nil,nil,true))
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        answer()
        assert(complete and #ids==2 and ids[1]==11 and ids[2]==12)
        noPurchase()
        """)

    def test_expansion_keeps_level_bounds_separate_from_price_checks(self):
        run(INSPECT + """
        expand('19','25')
        assert(#requests==1 and requests[1][4]==19 and requests[1][5]==25)
        answer()
        assert(not visible(healing) and row(nature).price==800)
        label(nature).parent:Click()
        assert(button('Back') and not visible('Check price','Button'))
        run(2)
        assert(#requests==2 and #requests[2]==3)
        answer()
        assert(not next(F.Shopping.orders))
        noPurchase()
        """)

    def test_expansion_filters_lots_by_their_own_rarity_instead_of_base_id(self):
        run(INSPECT + """
        expand(nil,nil,'Uncommon')
        assert(#requests==1 and #requests[1]==3)
        answer()
        assert(row(healing).price==400 and not visible(nature))
        noPurchase()
        """)

    def test_overlapping_inspections_keep_their_own_one_sided_limits(self):
        run(INSPECT + """
        local same=gear(44,0,400,1).itemKey
        local function read() end
        local limits={minLevel=19}
        assert(F.Deals.inspectVersion(same,read,limits))
        limits.minLevel,limits.maxLevel=nil,19
        assert(F.Deals.inspectVersion(same,read,limits))
        limits.maxLevel=30
        assert(#requests==1 and requests[1][4]==19 and requests[1][5]==0)
        answer()
        run(2)
        assert(#requests==2 and requests[2][4]==0 and requests[2][5]==19)
        answer()
        assert(not F.Deals.search)
        noPurchase()
        """)

    def test_favorite_inside_a_bucket_remains_inspectable_but_has_no_order_key(self):
        run(GEAR + STARS + """
        local bucket='Northern Shortsword · View variants'
        input:SetText('Northern Shortsword')
        search:Click()
        browseAnswer()
        local pick=label(bucket).parent
        pick.scripts.OnClick(pick,'LeftButton')
        answer()
        local star=label(healing).parent
        star.scripts.OnClick(star,'RightButton')
        search:Click()
        browseAnswer()
        favorites()
        local group=assert(buyRow(bucket),'favorite hidden behind an unidentified bucket')
        assert(not visible('Check price','Button') and not next(F.Shopping.orders))
        group.scripts.OnClick(group,'LeftButton')
        run(2)  -- Allow for the normal gap between two item searches.
        answer()
        assert(buyRow(healing) and not buyRow(nature) and not buyRow(bucket))
        assert(not next(F.Shopping.orders))
        noPurchase()
        """)

    def test_empty_favorites_do_not_fetch_the_entire_auction_house(self):
        run(ORE + STARS + """
        favorites()
        run(2)
        assert(pageCalls()==0 and not browsePendingNow() and not visible('Search…'))
        """)

    def test_favorites_skip_filtered_pages_once_and_stop_on_first_match(self):
        run(ORE + STARS + """
        F.db.settings.favorites['c:74']=true
        throttleReady=false
        favorites()
        assert(visible('Search…') and not visible('No items found') and pageCalls()==0)
        throttleReady=true
        fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
        run(1)
        UI.refreshHousePage()
        assert(pageCalls()==1 and browsePendingNow())
        browseAnswer()
        assert(buyRow('Gold Ore') and not buyRow('Copper Ore'))
        assert(pageCalls()==1 and not browsePendingNow() and not visible('Search…'))
        """)

    def test_filter_keeps_loading_empty_pages_until_complete_and_stops_on_failure(self):
        for fail in (True, False):
            with self.subTest(fail=fail):
                run(ORE + STARS + """
                button('Filter'):Click()
                local apply=button('Apply')
                local _,_,_,minimum=editBoxes(apply.parent)
                minimum:SetText('99')
                apply:Click()
                browseAnswer()
                assert(pageCalls()==1 and visible('Search…'))
                browseAnswer()
                assert(pageCalls()==2 and visible('Search…'))
                """ + ("""
                fire('AUCTION_HOUSE_BROWSE_FAILURE')
                assert(visible('The auction house is busy. Try again in a moment.'))
                """ if fail else """
                browseAnswer()
                assert(visible('No items found') and not browsePendingNow())
                """) + """
                run(2)
                assert(pageCalls()==2 and not visible('Search…'))
                """)

    def test_page_that_does_not_progress_cannot_trigger_an_auto_fetch_loop(self):
        run(ORE + STARS + """
        F.db.settings.favorites['c:75']=true
        favorites()
        assert(pageCalls()==1)
        fire('AUCTION_HOUSE_BROWSE_RESULTS_ADDED',{})
        run(3)
        assert(pageCalls()==1 and not visible('Search…'))
        """)

    def test_cold_gear_cache_never_treats_an_unidentified_bucket_as_plain_gear(self):
        run(BUY + SETUP + """
        input:SetText('Northern Shortsword')
        search:Click()
        browseAnswer()
        local pick=label('Northern Shortsword · View variants').parent
        pick.scripts.OnClick(pick,'LeftButton')
        answer()
        assert(label('Northern Shortsword of Healing').parent.entry.price==400)
        assert(label('Northern Shortsword of Nature Protection').parent.entry.price==800)
        assert(not T.op and not next(F.Shopping.orders) and not lastCall('PlaceBid'))
        """)

    def test_previous_name_reply_does_not_consume_the_new_search(self):
        run(BUY + """
        addItem(71,'Copper Ore',8,'commodity'); addAuction(71,16,2)
        addItem(72,'Iron Ore',8,'commodity'); addAuction(72,17,2)
        input:SetText('Copper')
        search:Click()
        input:SetText('IRON')
        search:Click()
        assert(query().searchString=='IRON')
        browseShown={{itemKey={itemID=71}, minPrice=16, totalQuantity=2}}
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        assert(not visible('Copper Ore'))
        browseShown={{itemKey={itemID=72}, minPrice=17, totalQuantity=2}}
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        assert(visible('Iron Ore') and not visible('Copper Ore'))
        """)

    def test_missing_and_failed_item_data_do_not_leave_search_busy(self):
        for event in ("fire('ITEM_DATA_LOAD_RESULT',84,false)", "run(F.Shopping.LOOKUP_TIMEOUT+2)"):
            with self.subTest(event=event):
                run(BUY + """
                addItem(84,'Wool Cloth',20,'commodity')
                addAuction(84,123,3)
                items[84].cached=false
                input:SetText('Wool')
                search:Click()
                browseAnswer()
                assert(visible('Search…'))
                """ + event + """
                UI.refreshHousePage()
                assert(not visible('Search…') and not visible('Wool Cloth'))
                assert(visible('Item data unavailable. Try searching again.'))
                """)

    def test_exact_sample_links_preserve_names_prices_and_favorites_across_pages(self):
        run(GEAR + """
        C_AuctionHouse.GetItemKeySampleLink=function(k)
            return link(k.itemID,k.itemSuffix==11 and healing or nature)
        end
        C_AuctionHouse.HasFullBrowseResults=function() return false end
        show({gear(18,11,410,2),gear(18,12,810,1)})
        assert(row(healing).key==F.Util.key('gear',20,healing))
        assert(row(nature).price==810 and row(healing).price==410)
        fire('AUCTION_HOUSE_BROWSE_RESULTS_ADDED',{gear(19,11,410,3),gear(20,11,450,4)})
        assert(row(healing).count==9 and row(nature).count==1 and row(healing).price==410)
        local star=label(nature).parent
        star.scripts.OnClick(star,'RightButton')
        assert(F.db.settings.favorites[F.Util.key('gear',20,nature)])
        assert(not F.db.settings.favorites[F.Util.key('gear',20,healing)])
        assert(not lastCall('SendSearchQuery'))
        noPurchase()
        """)

    def test_key_name_and_cached_ending_cannot_be_substituted_for_a_different_version(self):
        run(GEAR + """
        local info=C_AuctionHouse.GetItemKeyInfo
        C_AuctionHouse.GetItemKeyInfo=function(k)
            local d=info(k)
            if k.itemLevel==23 then d.itemName=nature end
            return d
        end
        F.db.itemKeys={[20]={at=F.Engine.clock(),list={{l=22,s=11,e=string.lower(healing)}}}}
        C_AuctionHouse.GetItemKeySampleLink=function() return link(30) end
        show({gear(22,11,420,1),gear(23,11,820,2),gear(24,11,1,1)})
        assert(row(healing).price==420 and row(nature).price==820)
        assert(not visible('Linen Bag') and not visible('Northern Shortsword','FontString'))
        assert(row('Northern Shortsword · View variants').price==1)
        noPurchase()
        """)

    def test_unidentified_version_expands_on_click_without_order_or_quote(self):
        run(GEAR + """
        input:SetText('Northern Shortsword')
        search:Click()
        browseAnswer()
        local entry=label('Northern Shortsword · View variants').parent
        assert(not lastCall('SendSearchQuery'))
        entry.scripts.OnClick(entry,'RightButton')
        assert(not next(F.db.settings.favorites) and not lastCall('SendSearchQuery'))
        entry.scripts.OnClick(entry,'LeftButton')
        assert(lastCall('SendSearchQuery')[2]==20)
        assert(not visible('Check price','Button') and not next(F.Shopping.orders))
        answer()
        assert(row(healing).price==400 and row(healing).count==2)
        assert(row(nature).price==800 and row(nature).count==2)
        assert(not visible('Northern Shortsword · View variants'))
        label(nature).parent:Click()
        assert(visible('Back') and not next(F.Shopping.orders))
        assert(not visible('QUANTITY') and visible('CURRENT BID'))
        assert(not button('Buyout'):IsEnabled())
        assert(not visible('Buy','Button'))
        noPurchase()
        """)

    def test_quantity_total_follows_price_verification_and_discounted_server_quote(self):
        run(ORE + """
        label('Copper Ore').parent:Click()
        local quantity=quantityField()
        assert(visible('QUANTITY') and visible('TOTAL'))
        answer()
        quantity:SetText('3')
        assert(not button('Buy'):IsEnabled() and not F.Deals.browseOffer)
        quantity:SetText('2')
        local action=button('Buy (2 clicks)')
        local total=label(F.Util.exactMoney(32,true))
        assert(action:IsEnabled())
        assert(not F.Deals.search)
        action:Click()
        fire('COMMODITY_PRICE_UPDATED',15,30)
        UI.refreshHousePage()
        assert(T.op.state=='quoted' and total:GetText()==F.Util.exactMoney(30,true))
        assert(action:GetText()=='Confirm '..F.Util.tradeMoney(30))
        assert(visible(UI.quoteText(T.op)))
        quantity:SetText('1')
        assert(total:GetText()==F.Util.exactMoney(16,true) and not T.op)
        assert(lastCall('CancelCommoditiesPurchase') and not lastCall('ConfirmCommoditiesPurchase'))
        """)

    def test_late_version_results_cannot_replace_a_new_query(self):
        run(GEAR + """
        show({gear(20,133,400,2)})
        local entry=label('Northern Shortsword · View variants').parent
        entry.scripts.OnClick(entry,'LeftButton')
        assert(F.Deals.search.keys[1].itemSuffix==133 and F.Deals.search.keys[1].itemLevel==20)
        input:SetText('Linen')
        search:Click()
        answer()
        run(1)
        if browsePendingNow() then browseAnswer() end
        assert(visible('Linen Cloth') and not visible(healing) and not visible(nature))
        noPurchase()
        """)

    def test_delayed_item_data_restores_filtered_result_without_another_query(self):
        run(BUY + """
        addItem(84,'Wool Cloth',20,'commodity')
        addAuction(84,123,3)
        items[84].cached=false
        input:SetText('Wool')
        search:Click()
        browseAnswer()
        assert(not visible('Wool Cloth'))
        local initial=lastCall('SendBrowseQuery')
        items[84].cached=true
        fire('ITEM_DATA_LOAD_RESULT',84,true)
        UI.refreshHousePage()
        assert(label('Wool Cloth').parent.entry.price==123 and initial==lastCall('SendBrowseQuery'))
        """)
