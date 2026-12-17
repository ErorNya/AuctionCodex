"""Exercise the actual Sell, Auctions and Bids controls and their async server replies."""

import unittest

from test_addon import SETUP, run


BASE = SETUP + """
local F = ForeverFlip
local T, UI = F.Trade, F.UI
local function visible(text, kind)
    for _, w in ipairs(widgets) do
        if w:GetText() == text and w:IsVisible() and (not kind or w.kind == kind) then return w end
    end
end
local function row()
    for _, w in ipairs(widgets) do
        local entry = rawget(w, 'entry')
        if type(entry) == 'table' and entry.auction and w:IsVisible() then return w end
    end
end
local function sell()
    putBag(0, 1, 10, 3)
    T.clickPrice = function() return 40506 end
    UI.win.show('sell')
    UI.selectAuctionItem(F.AH.readBags()[1])
    local fields = {}
    for _, w in ipairs(widgets) do
        if w.kind == 'EditBox' and w:IsVisible() then fields[#fields + 1] = w end
    end
    assert(#fields == 4)
    return visible('Create Auction', 'Button'), fields
end
"""


class SellFormTests(unittest.TestCase):
    def test_right_click_both_bag_views_prepares_only_the_available_stock(self):
        run(BASE + """
        enableHooks()
        function ContainerFrameItemButton_OnClick() end
        local modified = false
        IsModifierKeyDown=function() return modified end
        putBag(0,1,10,20)
        putBag(1,2,10,15)
        putBag(1,3,10,3)
        bags[0][1].isLocked=true
        bags[1][3].isBound=true
        UI.win.show('sell')
        local grid, quantity
        for _,w in ipairs(widgets) do
            if w:IsVisible() and rawget(w,'bagItem') and w.bagItem.slot==2 then grid=w end
            if w.kind=='EditBox' and w:IsVisible() then quantity=quantity or w end
        end
        assert(grid and grid.clicks[2]=='RightButtonUp')
        grid.scripts.OnClick(grid, 'RightButton')
        assert(visible('In bags 35  ·  Available 15') and quantity:GetText()=='15')
        bags[0][1].isLocked=false
        fire('ITEM_LOCK_CHANGED',0,1)
        UI.refreshHousePage()
        assert(visible('In your bags · 35') and quantity:GetText()=='35')
        quantity:SetText('9')
        C_AuctionHouse.GetAvailablePostCount=function() return 12 end
        UI.refreshHousePage()
        assert(visible('In bags 35  ·  Available 12') and quantity:GetText()=='9')
        local cell={GetBagID=function() return 1 end,GetID=function() return 2 end}
        modified=true
        ContainerFrameItemButton_OnClick(cell,'RightButton')
        modified=false
        ContainerFrameItemButton_OnClick(cell,'LeftButton')
        assert(quantity:GetText()=='9')
        ContainerFrameItemButton_OnClick(cell,'RightButton')
        assert(quantity:GetText()=='12' and not lastCall('PostCommodity'))
        assert(#soldToVendor==0 and bags[1][2].stackCount==15)
        """)

    def test_hidden_native_form_releases_only_its_own_selection(self):
        run(BASE + """
        enableHooks()
        putBag(0,1,10,20)
        putBag(1,2,10,15)
        local loc={GetBagAndSlot=function() return 0,1 end}
        local house=AuctionHouseFrame
        house.CommoditiesSellFrame={GetItem=function(self) return self.item end,
            SetItem=function(self,item) assert(self.item==loc and item==nil);self.item=nil end}
        function house:SetPostItem(item)
            self.CommoditiesSellFrame.item=item
            bags[0][1].isLocked=true
        end
        UI.win.show('sell')
        house:SetPostItem(loc)
        assert(not house.CommoditiesSellFrame.item)
        bags[0][1].isLocked=false
        fire('ITEM_LOCK_CHANGED',0,1)
        UI.refreshHousePage()
        assert(visible('In your bags · 35') and not lastCall('PostCommodity'))
        UI.win.show('buy')
        house:SetPostItem(loc)
        assert(house.CommoditiesSellFrame.item==loc)
        """)

    def test_bag_grid_checks_the_slot_and_keeps_user_prices_after_a_late_search(self):
        run(BASE + """
        putBag(0,1,10,3)
        putBag(0,2,10,2)
        putBag(0,3,10,6)
        bags[0][2].isLocked=true
        bags[0][3].isBound=true
        C_AuctionHouse.GetAvailablePostCount=function() return 11 end
        UI.win.show('sell')
        local cells,fields={},{}
        for _,w in ipairs(widgets) do
            if w:IsVisible() and rawget(w,'bagItem') then cells[w.bagItem.slot]=w end
            if w.kind=='EditBox' and w:IsVisible() then fields[#fields+1]=w end
        end
        local post=visible('Create Auction','Button')
        assert(cells[1] and cells[2] and not cells[2]:IsEnabled() and not cells[3])
        cells[1]:Click()
        assert(fields[1]:GetText()=='3' and not post:IsEnabled())
        assert(F.Deals.search and F.Deals.search.key=='c:10')
        fields[4]:SetText('77')
        answer()
        UI.refreshHousePage()
        assert(fields[4]:GetText()=='77' and post:IsEnabled())
        fields[1]:SetText('4')
        assert(not post:IsEnabled())
        fields[1]:SetText('2')
        post:Click()
        local sent=assert(lastCall('PostCommodity'))
        assert(sent[4]==2 and sent[5]%100==77)
        fire('AUCTION_HOUSE_AUCTION_CREATED',816)
        F.Engine.message='scan_done'
        UI.refreshHousePage()
        assert(fields[1]:GetText()=='' and not post:IsEnabled())
        """)

    def test_scroll_to_next_bag_page_and_revalidate_before_selecting(self):
        run(BASE + """
        for i=1,30 do putBag(math.floor((i-1)/16),1+(i-1)%16,10,i) end
        UI.win.show('sell')
        local first
        for _,w in ipairs(widgets) do
            if rawget(w,'bagItem') and w:IsVisible() then first=w;break end
        end
        assert(first and first.bagItem.count==1 and visible('1 / 2'))
        first.parent.scripts.OnMouseWheel(first.parent,-1)
        assert(first.bagItem.count==29 and visible('2 / 2'))
        putBag(1,13,30,1)
        first:Click()
        assert(not F.Deals.searching() and not visible('Create Auction','Button'):IsEnabled())
        """)

    def test_forever_keeps_edited_copper_and_quantity_after_a_delayed_warning(self):
        run(BASE + """
        local confirmed
        C_AuctionHouse.ConfirmPostCommodity = function(_, duration, qty, price)
            assert(not confirmed and duration == 3 and qty == 2 and price == 40507)
            confirmed = true
        end
        local post, fields = sell()
        fields[1]:SetText('2')
        fields[4]:SetText('7')
        post:Click()
        assert(lastCall('PostCommodity')[5] == 40507 and not post:IsEnabled())
        fire('AUCTION_HOUSE_POST_WARNING')
        UI.refreshHousePage()
        assert(T.pendingPost and visible('Confirm') and post:IsEnabled())
        assert(not confirmed and fields[1]:GetText() == '2' and fields[4]:GetText() == '7')
        post:Click()
        assert(confirmed and not T.pendingPost)
        fire('AUCTION_HOUSE_AUCTION_CREATED', 801)
        UI.refreshHousePage()
        assert(not post:IsEnabled() and fields[1]:GetText() == '')
        local c = F.Engine.char()
        local e = c.journal[#c.journal]
        assert(e.kind == 'post' and e.amount == 81014 and e.qty == 2 and e.hours == 24)
        """)

    def test_lock_or_slot_replacement_before_click_prevents_a_post(self):
        run(BASE + """
        local post = sell()
        assert(post:IsEnabled())
        bags[0][1].isLocked = true
        post:Click()
        assert(not lastCall('PostCommodity') and not post:IsEnabled())
        bags[0][1].isLocked = false
        now = now + 1
        UI.refreshHousePage()
        assert(post:IsEnabled())
        putBag(0, 1, 30, 1)
        now = now + 1
        UI.refreshHousePage()
        assert(not post:IsEnabled() and not lastCall('PostItem'))
        """)

    def test_late_creation_is_booked_even_after_the_window_closes(self):
        run(BASE + """
        local post = sell()
        post:Click()
        fire('AUCTION_HOUSE_CLOSED')
        fire('AUCTION_HOUSE_AUCTION_CREATED', 801)
        local c = F.Engine.char()
        assert(#c.journal == 1 and c.journal[1].amount == 3 * 40506)
        assert(c.listings[1].ids[1] == 801)
        """)

    def test_editing_after_a_warning_requires_a_new_request_even_if_reverted(self):
        run(BASE + """
        local post, fields = sell()
        postNeedsConfirm = true
        post:Click()
        assert(T.pendingPost and visible('Confirm'))
        fields[1]:SetText('2')
        UI.refreshHousePage()
        assert(not T.pendingPost and not visible('Confirm'))
        fields[1]:SetText('3')
        UI.refreshHousePage()
        C_AuctionHouse.ConfirmPostCommodity = function() error('unreviewed post') end
        post:Click()
        assert(T.pendingPost and visible('Confirm'))
        """)

    def test_reopening_the_house_never_confirms_an_earlier_request(self):
        run(BASE + """
        putBag(0, 1, 30, 1)
        local item = F.AH.bagItems()[1]
        postNeedsConfirm = true
        assert(select(2, T.post(item, 1, 29900, 3)) == 'confirm')
        fire('AUCTION_HOUSE_CLOSED')
        fire('AUCTION_HOUSE_SHOW')
        assert(select(2, T.post(item, 1, 29900, 3)) == 'confirm')
        assert(not lastCall('ConfirmPostItem'))
        """)

    def test_missing_confirmation_api_never_records_or_repeats_a_post(self):
        run(BASE + """
        sell()
        postNeedsConfirm = true
        local item = F.AH.bagItems()[1]
        local first, firstWhy = T.post(item, 3, 40506, 3)
        assert(first and firstWhy == 'confirm' and T.pendingPost)
        C_AuctionHouse.ConfirmPostCommodity = nil
        local sent = assert(lastCall('PostCommodity'))
        local ok, why = T.post(item, 3, 40506, 3)
        assert(not ok and why == 'post_unavailable')
        assert(lastCall('PostCommodity') == sent)
        assert(not T.pendingPost and not T.lastItem and not T.lastPost)
        assert(not (F.db.lastPosted and F.db.lastPosted['c:10']))
        """)

    def test_missing_or_broken_item_confirmation_never_sends_a_second_post(self):
        run(BASE + """
        putBag(0, 1, 30, 1)
        local item = F.AH.bagItems()[1]
        postNeedsConfirm = true
        for _, reason in ipairs({'post_unavailable', 'error'}) do
            assert(select(2, T.post(item, 1, 29900, 3)) == 'confirm')
            local sent = assert(lastCall('PostItem'))
            C_AuctionHouse.ConfirmPostItem = nil
            if reason == 'error' then C_AuctionHouse.ConfirmPostItem = function() error('declined') end end
            local ok, why = T.post(item, 1, 29900, 3)
            assert(not ok and why == reason)
            assert(not T.pendingPost and not T.lastItem and not T.lastPost and lastCall('PostItem') == sent)
        end
        """)

    def test_rejection_revokes_the_warning_without_overwriting_a_known_price(self):
        run(BASE + """
        local post = sell()
        F.db.lastPosted = {['c:10'] = 30000}
        post:Click()
        fire('AUCTION_HOUSE_POST_ERROR')
        UI.refreshHousePage()
        assert(F.Engine.message == 'post_rejected' and post:IsEnabled())
        assert(not T.pendingPost and not T.lastItem and not T.lastPost)
        fire('AUCTION_HOUSE_POST_WARNING')
        assert(not T.pendingPost and F.db.lastPosted['c:10'] == 30000)
        postNeedsConfirm = true
        post:Click()
        assert(T.pendingPost)
        fire('AUCTION_HOUSE_POST_ERROR')
        UI.refreshHousePage()
        assert(not T.pendingPost and not visible('Confirm'))
        assert(#F.Engine.char().journal == 0 and F.db.lastPosted['c:10'] == 30000)
        """)

    def test_events_during_post_are_never_lost_or_treated_as_another_post(self):
        run(BASE + """
        sell()
        local item = F.AH.bagItems()[1]
        C_AuctionHouse.PostCommodity = function() fire('AUCTION_HOUSE_POST_ERROR') return true end
        local ok, why = T.post(item, 3, 40506, 3)
        assert(not ok and why == 'post_rejected' and not T.pendingPost and not T.postingNow())
        C_AuctionHouse.PostCommodity = function() fire('AUCTION_HOUSE_POST_WARNING') return false end
        assert(select(2, T.post(item, 3, 40506, 3)) == 'confirm' and T.pendingPost)
        C_AuctionHouse.ConfirmPostCommodity = function() fire('AUCTION_HOUSE_AUCTION_CREATED', 812) end
        assert(select(2, T.post(item, 3, 40506, 3)) == 'post_sent')
        fire('AUCTION_HOUSE_POST_ERROR')
        assert(T.lastItem.completed and not T.pendingPost and not T.lastPost)
        assert(#F.Engine.char().journal == 1 and F.db.lastPosted['c:10'] == 40506)
        """)

    def test_repeated_or_malformed_creation_ids_do_not_complete_two_auctions(self):
        run(BASE + """
        putBag(0, 1, 30, 1)
        putBag(0, 2, 30, 1)
        C_AuctionHouse.GetAvailablePostCount=function() return 2 end
        assert(T.post(F.AH.bagItems()[1], 2, 29900, 3))
        for _, id in ipairs({0, -3, 2.5, 'x', 0/0}) do fire('AUCTION_HOUSE_AUCTION_CREATED', id) end
        assert(#F.Engine.char().journal == 0)
        fire('AUCTION_HOUSE_AUCTION_CREATED', 777)
        fire('AUCTION_HOUSE_AUCTION_CREATED', 777)
        fire('AUCTION_HOUSE_POST_ERROR')
        assert(T.postingNow() and #T.lastPost.ids == 1)
        fire('AUCTION_HOUSE_AUCTION_CREATED', 778)
        assert(not T.postingNow() and #F.Engine.char().journal == 1 and T.lastItem.completed)
        """)

    def test_a_warning_for_a_closed_form_never_confirms_a_new_listing(self):
        run(BASE + """
        local post = sell()
        post:Click()
        UI.win.show('buy')
        fire('AUCTION_HOUSE_POST_WARNING')
        assert(not T.pendingPost and not T.postingNow())
        UI.win.show('sell')
        UI.refreshHousePage()
        assert(not post:IsEnabled() and not visible('Confirm'))
        """)

    def test_retail_shows_actual_hours_and_accepts_only_whole_silver(self):
        run(BASE + """
        GetBuildInfo = function() return '12.0.1','1','Nov 1 2026',120001 end
        fire('AUCTION_HOUSE_CLOSED')
        fire('AUCTION_HOUSE_SHOW')
        local post, fields = sell()
        assert(visible('48 Hours', 'Button') and not fields[4]:IsEnabled())
        assert(fields[4]:GetText() == '0')
        visible('48 Hours', 'Button'):Click()
        visible('12 Hours', 'Button'):Click()
        post:Click()
        local call = lastCall('PostCommodity')
        assert(call and call[3] == 1 and call[5] == 40500)
        assert(T.lastPost.hours == 12)
        """)


class OwnedAuctionTests(unittest.TestCase):
    def test_live_fee_requires_two_matching_clicks_and_checks_the_auction_again(self):
        run(BASE + """
        local fee=80
        C_AuctionHouse.GetCancelCost=function() return fee end
        owned={{auctionID=710,itemKey={itemID=30},quantity=1,buyoutAmount=220,timeLeftSeconds=3600}}
        UI.win.show('mine')
        assert(lastCall('QueryOwnedAuctions'))
        fire('OWNED_AUCTIONS_UPDATED')
        UI.refreshHousePage()
        row():Click()
        local cancel=assert(visible('Cancel Auction','Button'))
        cancel:Click()
        assert(not lastCall('CancelAuction') and cancel:GetText()=='Confirm')
        fee=125
        cancel:Click()
        assert(not lastCall('CancelAuction') and cancel:GetText()=='Confirm')
        owned[1].status=1
        cancel:Click()
        assert(not lastCall('CancelAuction') and not cancel:IsEnabled())
        owned[1].status=0
        UI.refreshHousePage()
        row():Click()
        cancel:Click()
        assert(not lastCall('CancelAuction'))
        cancel:Click()
        assert(lastCall('CancelAuction')[2]==710 and not cancel:IsEnabled())
        """)

    def test_unavailable_cancel_fee_or_explicit_refusal_does_not_record_a_cancellation(self):
        run(BASE + """
        owned={{auctionID=711,itemKey={itemID=30},quantity=1,buyoutAmount=220,timeLeftSeconds=3600}}
        C_AuctionHouse.GetCancelCost=function() error('late') end
        UI.win.show('mine')
        row():Click()
        local cancel=visible('Cancel Auction','Button')
        assert(not cancel:IsEnabled())
        C_AuctionHouse.GetCancelCost=function() return 0 end
        C_AuctionHouse.CancelAuction=function() return false end
        UI.refreshHousePage()
        assert(cancel:IsEnabled())
        cancel:Click()
        assert(not T.cancelled[711] and T.canCancel(row().entry.auction))
        """)

    def test_unavailable_bids_never_show_owned_listings(self):
        run(BASE + """
        owned = {{ auctionID=701, itemKey={itemID=30}, quantity=1, buyoutAmount=220, timeLeftSeconds=3600 }}
        fire('OWNED_AUCTIONS_UPDATED')
        UI.win.show('mine')
        assert(row() and row().entry.auction.auctionID == 701)
        C_AuctionHouse.GetBidInfo = nil
        visible('BIDS').parent:Click()
        assert(not row() and not visible('Cancel Auction', 'Button'))
        """)

    def test_bid_only_owned_listing_has_no_buyout(self):
        run(BASE + """
        owned = {{ auctionID=702, itemKey={itemID=30}, quantity=1, bidAmount=130, timeLeftSeconds=3600 }}
        fire('OWNED_AUCTIONS_UPDATED')
        UI.win.show('mine')
        assert(row().cells[2]:GetText() ~= '-' and row().cells[3]:GetText() == '-')
        """)

    def test_tab_switch_drops_cancel_selection_and_a_new_click_cancels_once(self):
        run(BASE + """
        owned = {{ auctionID=703, itemKey={itemID=30}, quantity=1, buyoutAmount=220, timeLeftSeconds=3600 }}
        fire('OWNED_AUCTIONS_UPDATED')
        UI.win.show('mine')
        local cancel = visible('Cancel Auction', 'Button')
        row():Click()
        assert(cancel:IsEnabled())
        UI.win.show('buy')
        UI.win.show('mine')
        assert(not cancel:IsEnabled())
        cancel:Click()
        assert(not lastCall('CancelAuction'))
        row():Click()
        cancel:Click()
        assert(lastCall('CancelAuction')[2] == 703 and not cancel:IsEnabled())
        """)


if __name__ == '__main__':
    unittest.main()
