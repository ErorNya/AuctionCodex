"""Exercise the actual Sell, Auctions and Bids controls and their async server replies."""

import unittest

from test_addon import SETUP, run


BASE = SETUP + """
local F = AuctionCodex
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
