"""Addon-only regressions for the Studio comparison, without the Studio inventory helper."""
import unittest

from test_addon import run, runtime

BASE = "local F = ForeverFlip; local UI = F.UI\n"

BUY = BASE + """
addItem(71, "Copper Ore", 8, "commodity")
F.Scan.last = {scope=F.Engine.scope(), at=now, stats={}, groups={
    ["c:71"]={id=71, rows={{unit=18, qty=4}}}
}}
local shifted, inserted = true, nil
IsShiftKeyDown = function() return shifted end
local function insert(linkText) inserted=linkText; return true end
local function visible(text)
    for _,w in ipairs(widgets) do
        if w:GetText()==text and w:IsVisible() then return w end
    end
end
local function openBuy()
    UI.win.show("buy")
    return assert(visible("Copper Ore"), "missing Buy row").parent
end
"""


class WindowParityTests(unittest.TestCase):
    def test_heading_capitals_preserve_utf8_and_game_escapes(self):
        run(BASE + r"""
        local caps = UI.theme.caps
        local icon = "|TInterface\\Icons\\CopperOre:12|t"
        local atlas = "|A:auctionhouse-icon:12:12|a"
        local link = "|Hitem:71|h"
        local text = "|cffaAbBcCКупити item|r " .. icon .. atlas .. "|n" .. link .. "[Мідь ore]|h"
        assert(caps(text) == "|cffaAbBcCКупити ITEM|r " .. icon .. atlas .. "|n" .. link .. "[Мідь ORE]|h")
        assert(caps("|cnRare_Color:blue|r") == "|cnRare_Color:BLUE|r")
        assert(caps(caps(text)) == caps(text))
        assert(caps(nil) == nil)
        """)

    def test_ukrainian_window_tab_and_table_headings_keep_their_utf8_bytes(self):
        runtime(open_ah=False).execute(BASE + r"""
        -- Some Windows locales uppercase UTF-8 continuation bytes as single-byte letters.
        local upper = string.upper
        string.upper = function(s)
            assert(not s:find("[\128-\255]"), "UTF-8 passed to byte-wise upper")
            return upper(s)
        end
        F.db.settings.language = "uk"
        F.Locale.apply("uk")
        fire("AUCTION_HOUSE_SHOW")
        UI.show("levelling")
        assert(UI.win.tabs.buy.label:GetText() == "Купити")
        local h = UI.levelTable.headers[3]
        assert(h:GetText() == "Крафтів" and h.text == "Крафтів")
        assert(UI.levelBuyTable.headers[1].text == "Матеріал")
        """)

    def test_buy_shift_click_links_without_selecting_or_changing_favorites(self):
        for api in ("ChatFrameUtil={InsertLink=insert}",
                    "ChatEdit_InsertLink=insert",
                    "ChatFrameUtil={InsertLink=insert}; ChatEdit_InsertLink=function() error('legacy alias') end"):
            with self.subTest(api=api):
                run(BUY + api + """
                local row = openBuy()
                row:Click()
                assert(inserted==link(71), "the chat line receives the item link")
                assert(not visible("Back") and not F.db.settings.favorites["c:71"])
                assert(visible("Right click items to favorite them · Shift click a row to link it"))
                shifted, inserted = false, nil
                row:Click()
                assert(visible("Back") and not inserted)
                visible("Back"):Click()
                row.scripts.OnClick(row, "RightButton")
                assert(F.db.settings.favorites["c:71"] and not inserted)
                """)

    def test_buy_shift_click_falls_back_when_linking_is_unavailable(self):
        run(BUY + """
        local row = openBuy()
        assert(visible("Right click items to favorite them"))
        row:Click()
        assert(visible("Back"))
        visible("Back"):Click()
        row.scripts.OnClick(row, "RightButton")
        assert(F.db.settings.favorites["c:71"])
        """)

    def test_buy_shift_click_selects_the_row_when_chat_declines_the_link(self):
        run(BUY + """
        ChatFrameUtil = {InsertLink=function(text) inserted=text; return false end}
        openBuy():Click()
        assert(inserted==link(71) and visible("Back"))
        """)

    def test_inventory_helper_is_not_part_of_the_addon(self):
        run(BASE + """
        F.db.settings.mode = "simple"
        for _, name in ipairs({'buy','sell','mine','codex'}) do
            UI.win.show(name)
            assert(not UI.houseBags, 'the game supplies its own backpack')
            for _, w in ipairs(widgets) do
                assert(w:GetText() ~= 'Backpack', 'the auction form must not create an inventory')
            end
        end
        """)

    def test_sell_form_needs_an_item_for_price_quantity_and_duration(self):
        run(BASE + """
        enableHooks()
        addItem(71, "Copper Ore", 8, "commodity")
        putBag(0, 1, 71, 3)
        F.Trade.clickPrice = function() return 40506 end
        UI.win.show("sell")
        local function check(enabled, available)
            local fields, duration, count, post = {}, nil, nil, nil
            for _, w in ipairs(widgets) do
                if w:IsVisible() then
                    if w.kind == "EditBox" then
                        assert(w:IsEnabled() == enabled)
                        fields[#fields+1] = w:GetText()
                    elseif w.kind == "Button" and w:GetText()=="24 Hours" then
                        duration = w
                    elseif w.kind == "Button" and w:GetText()=="Create Auction" then
                        post = w
                    elseif (w:GetText() or ""):find("In your bags · ", 1, true) then
                        count = w:GetText()
                    end
                end
            end
            assert(duration and duration:IsEnabled() == enabled)
            assert(count == (available and "In your bags · " .. available or nil))
            if not enabled or available < 3 then assert(post and not post:IsEnabled()) end
            assert(#fields == 4 and table.concat(fields,",") == (enabled and "3,4,5,6" or ",,,"))
        end
        check(false)
        UI.selectAuctionItem(F.AH.readBags()[1])
        check(true, 3)
        F.AH.postCount = function() return 2 end
        UI.refreshHousePage()
        check(true, 2)
        UI.win.show("buy")
        UI.win.show("sell")
        check(false)
        """)

    def test_sell_follows_accepted_native_bag_clicks_without_posting(self):
        run(BASE + """
        enableHooks()
        local house = AuctionHouseFrame
        local selected, posted, calls = nil, false, 0
        house.ItemSellFrame = {GetItem=function(self) return self.item end}
        house.CommoditiesSellFrame = {GetItem=house.ItemSellFrame.GetItem}
        function house:SetPostItem(loc)
            calls = calls + 1
            if loc.rejected then return end
            self.ItemSellFrame.item, self.CommoditiesSellFrame.item = nil, nil
            self[loc.frame].item = loc
        end
        local function pick(bag, slot, frame, rejected)
            house:SetPostItem({frame=frame, rejected=rejected,
                GetBagAndSlot=function() return bag,slot end})
        end
        addItem(71, "Copper Ore", 8, "commodity")
        addItem(72, "Copper Belt", 10, "gear")
        putBag(0, 1, 71, 3)
        putBag(1, 3, 71, 6)
        putBag(1, 4, 72, 1)
        putBag(1, 5, 72, 1)
        bags[1][5].isBound = true
        putBag(1, 6, 72, 1)
        bags[1][6].isLocked = true
        local picks = 0
        F.Trade.clickPrice = function(item) picks = picks + 1; selected = item; return 123 end
        F.Trade.post = function() posted = true end
        UI.win.show("sell")
        pick(1, 3, "CommoditiesSellFrame")
        assert(selected and selected.bag == 1 and selected.slot == 3 and selected.count == 6)
        pick(1, 4, "ItemSellFrame")
        assert(selected.id == 72 and selected.slot == 4)
        selected = nil
        pick(1, 5, "ItemSellFrame")
        pick(1, 6, "ItemSellFrame")
        pick(0, 1, "CommoditiesSellFrame", true)
        pick(1, 7, "ItemSellFrame")
        UI.win.show("buy")
        pick(0, 1, "CommoditiesSellFrame")
        UI.win.show("sell")
        assert(not selected and picks == 2)
        pick(0, 1, "CommoditiesSellFrame")
        assert(selected and selected.count == 3 and picks == 3)
        selected = nil
        UI.win.hide()
        pick(1, 4, "ItemSellFrame")
        assert(not selected and not posted and calls == 9)
        assert(#soldToVendor == 0 and bags[1][3].stackCount == 6)
        """)

    def test_inventory_display_does_not_change_sale_priority(self):
        run(BASE + """
        F.db.settings.vendorMargin = 0
        local history = F.Data.market(F.db, F.Engine.scope()).history
        for slot=1,2 do
            local id=70+slot
            addItem(id, 'Item '..slot, slot*200, 'commodity')
            putBag(0,slot,id,1)
            history['c:'..id] = { scan = { at=now,market=20 } }
        end
        MerchantFrame:Show()
        fire('MERCHANT_SHOW')
        UI.merchantTab:Click()
        local rows = UI.merchantView.sellRows
        assert(rows[1].slot==1 and rows[2].slot==2)
        assert(F.Trade.vendorSellList()[1].slot==2)
        """)

    def test_merchant_return_cancels_native_purchase_and_repair_without_trading(self):
        run(BASE + r"""
        local closed, repairs, repairing = 0, 0, false
        function CloseMerchant() closed=closed+1 end
        function InRepairMode() return repairing end
        function MerchantRepairItemButton_OnClick()
            repairs=repairs+1
            repairing=not repairing
        end
        local split, unrelated = 'merchant', 0
        function MerchantFrame_CloseStackSplitFrame()
            if split=='merchant' then split=nil end
        end
        local pending = {
            CONFIRM_PURCHASE_TOKEN_ITEM=true, CONFIRM_PURCHASE_NONREFUNDABLE_ITEM=true,
            CONFIRM_HIGH_COST_ITEM=true, CONFIRM_PURCHASE_ITEM_DELAYED=true,
        }
        function StaticPopup_Hide(which)
            if not pending[which] then unrelated=unrelated+1 end
            pending[which]=nil
        end
        MerchantFrame:Show()
        fire('MERCHANT_SHOW')
        local win = UI.merchantWin
        win.tabs.buyback:Click()
        win.game:Click()
        repairing=true
        fire('MERCHANT_UPDATE')
        assert(split and repairing and pending.CONFIRM_HIGH_COST_ITEM)
        win.back:Click()
        assert(not split and not repairing and repairs==1)
        assert(not next(pending) and unrelated==0)
        assert(win.frame:IsShown() and win.view=='buyback')
        split='bag'
        StaticPopup_Hide=nil
        win.game:Click()
        win.back:Click()
        assert(split=='bag' and not repairing and repairs==1)
        assert(closed==0 and #merchantBought==0 and MerchantFrame:IsShown())
        """)

    def test_merchant_return_with_legacy_or_unavailable_native_handlers(self):
        run(BASE + r"""
        MerchantFrame:Show()
        fire('MERCHANT_SHOW')
        local win = UI.merchantWin
        local repairs, removed = 0, nil
        function InRepairMode() return true end
        function HideRepairCursor() repairs=repairs+1 end
        function MerchantFrame:UnregisterEvent(event) removed=event end
        function MerchantFrame_CloseStackSplitFrame() error('unavailable') end
        win.game:Click()
        win.back:Click()
        assert(win.frame:IsShown() and repairs==1 and removed=='PLAYER_MONEY')
        function InRepairMode() error('unavailable') end
        win.game:Click()
        win.back:Click()
        assert(win.frame:IsShown() and repairs==1 and #merchantBought==0)
        """)

    def test_merchant_keeps_square_art_and_readable_actions_in_the_fixed_window(self):
        run(BASE + """
        MerchantFrame:Show()
        fire('MERCHANT_SHOW')
        local win, view = UI.merchantWin, UI.merchantView
        local width, height = win.frame:GetSize()
        assert(width == 460 and height == 590)
        local function icons(rows, minimum)
            for _, row in ipairs(rows) do
                local w, h = row.icon:GetSize()
                assert(w == h and w >= minimum, 'distorted item icon: '..w..' x '..h)
            end
        end
        icons(win.goods, 30)
        icons(win.buyback, 30)
        icons(view.sellRows, 20)
        icons(view.rows, 32)
        for _, row in ipairs(view.rows) do
            assert(row.buy.labelHeight >= 28)
        end
        assert(view.sellGear.labelHeight >= 28 and view.sellAll.labelHeight >= 28)
        assert(#win.goods == 10 and #win.buyback == 12)
        assert(#view.sellRows == 4 and #view.rows == 3)
        """)

    def test_merchant_reflows_for_wrapped_npc_and_live_font_changes(self):
        run(BASE + """
        local npc = "Tom"
        function UnitName(unit) return unit == "npc" and npc or "Player" end
        measureText, CHAR_WIDTH = true, 7
        MerchantFrame:Show()
        fire('MERCHANT_SHOW')
        UI.merchantTab:Click()
        local win, view = UI.merchantWin, UI.merchantView
        local row = view.rows[1]
        assert(win.headerHeight == 46 and not win.nameMore:IsShown())
        function row:SetHeight(h) self.offerHeight=h end
        npc = "Harlan Bagley the Tailor"
        UI.merchant(true)
        assert(win.headerHeight == 56 and win.nameMore:IsShown())
        assert(win.name:GetText() .. " " .. win.nameMore:GetText() == npc)
        local s = ForeverFlip.db.settings
        s.textSize = "large"
        UI.theme.applyPreferences()
        local tall = row.offerHeight
        assert(row.plainFill:IsShown() and not row.material[1]:IsShown())
        s.textSize = "normal"
        UI.theme.applyPreferences()
        assert(row.offerHeight < tall and not row.plainFill:IsShown() and row.material[1]:IsShown())
        npc = "Tom"
        UI.merchant(true)
        assert(win.headerHeight == 46 and not win.nameMore:IsShown())
        """)

    def test_merchant_stripes_hide_on_empty_slots_and_scale_with_the_panel(self):
        run(BASE + """
        MerchantFrame:Show()
        fire("MERCHANT_SHOW")
        UI.merchantTab:Click()
        local view = UI.merchantView
        local stripe = view.sellRows[2]
        local rows = {}
        ForeverFlip.Trade.vendorSellList = function() return rows end
        UI.merchant(true)
        assert(not stripe.material[1]:IsShown())
        local item = {id=71, key="c:71", count=1, price=50, link="Linen Cloth"}
        rows[1], rows[2] = item, item
        UI.merchant(true)
        assert(stripe:IsShown() and stripe.material[1]:IsShown() and stripe.material[2]:IsShown())
        local native = UI.theme.nativePixels
        UI.theme.nativePixels = function() return false end
        UI.merchant(true)
        assert(not stripe.material[1]:IsShown() and stripe.plainFill:IsShown())
        UI.theme.nativePixels = native
        rows[2] = nil
        UI.merchant(true)
        assert(not stripe:IsShown() and not stripe.material[2]:IsShown())
        """)

    def test_merchant_buyback_checks_the_displayed_item_and_cost_at_click(self):
        run(BASE + """
        local item = {name="Thread", link="item:71", price=120, stack=3}
        local bought = {}
        F.Compat.buybackCount = function() return item and 1 or 0 end
        F.Compat.buybackGoods = function(i)
            assert(i<=F.Compat.buybackCount(), "do not query a removed buyback slot")
            return item
        end
        F.Compat.buyback = function(i) bought[#bought+1]=i end
        MerchantFrame:Show()
        fire("MERCHANT_SHOW")
        local win = UI.merchantWin
        win.tabs.buyback:Click()
        local row = win.buyback[1]
        item.link = "item:72"
        row:Click()
        assert(#bought==0 and row.link=="item:72", "a sale replaced the slot before MERCHANT_UPDATE")
        item.price = 130
        row:Click()
        item.stack = 4
        row:Click()
        assert(#bought==0 and row.count:GetText()=="4")
        row:Click()
        assert(#bought==1 and bought[1]==1, "an unchanged slot still buys back")
        item.link=nil
        UI.merchant(true)
        item.name="Another item"
        row:Click()
        assert(#bought==1 and row.name:GetText()==item.name)
        item=nil
        row:Click()
        assert(#bought==1 and not row:IsShown())
        """)

    def test_merchant_item_tooltips_follow_the_row_under_a_stationary_pointer(self):
        run(BASE + """
        for i=1,20 do
            addItem(70+i,"Cloth "..i,10)
            merchantItems[i]={id=70+i,price=10}
        end
        local offers, stacks = {}, {}
        for i=1,5 do
            offers[i]={name="Offer "..i,index=i,qty=i,unit=10,exit=100,each=80,perDay=5}
            stacks[i]={id=70+i,bag=0,slot=i,price=10,count=1}
        end
        F.Merchant.offers=function() return offers end
        F.Trade.vendorSellList=function() return stacks end
        local tip, owner, index, slot = GameTooltip
        function tip:SetOwner(o) owner=o end
        function tip:IsOwned(o) return owner==o end
        function tip:GetOwner() return owner end
        function tip:SetMerchantItem(i) index=i end
        function tip:SetBagItem(_,s) slot=s end
        local function enter(row) row:GetScript("OnEnter")(row) end
        MerchantFrame:Show()
        fire("MERCHANT_SHOW")
        local win, view = UI.merchantWin, UI.merchantView
        enter(win.goods[1])
        assert(index==1)
        win.pages.goods:GetScript("OnMouseWheel")(win.pages.goods,-1)
        assert(tip:IsShown() and index==11 and win.goods[1].goods==11)
        win.tabs.codex:Click()
        enter(view.rows[1])
        assert(index==1)
        view.buyWheel(nil,-1)
        assert(tip:IsShown() and index==2)
        enter(view.sellRows[1])
        assert(slot==1)
        view.sellWheel(nil,-1)
        assert(tip:IsShown() and slot==2)
        stacks={}
        UI.merchant(true)
        assert(not tip:IsShown())
        tip:SetOwner(UIParent)
        tip:Show()
        view.buyWheel(nil,1)
        assert(tip:IsShown() and owner==UIParent)
        """)

    def test_merchant_offer_pages_are_reversible_and_only_a_new_visit_resets_scroll(self):
        run(BASE + """
        local offers, stacks = {}, {}
        F.Merchant.offers=function() return offers end
        F.Trade.vendorSellList=function() return stacks end
        MerchantFrame:Show()
        fire("MERCHANT_SHOW")
        local win, view = UI.merchantWin, UI.merchantView
        win.tabs.codex:Click()
        for n=1,10 do
            offers[n]={name="Offer "..n,index=n,qty=1,unit=10,exit=100,each=80,perDay=5}
            stacks[n]={id=70+n,key="Item "..n,bag=0,slot=n,count=1,price=10}
            UI.merchant(true)
            local starts={1}
            while view.pager[2]:IsEnabled() do
                local start=math.min(starts[#starts]+3,n-2)
                view.pager[2]:Click()
                assert(start>starts[#starts] and view.rows[1].index==start)
                assert(view.rows[3]:IsShown() and view.rows[3].index==start+2)
                starts[#starts+1]=start
            end
            for i=#starts-1,1,-1 do
                view.pager[1]:Click()
                assert(view.rows[1].index==starts[i], "back from a full last page of "..n)
            end
            assert(not view.pager[1]:IsEnabled())
        end
        view.pager[2]:Click()
        view.sellWheel(nil,-1)
        win.game:Click()
        win.back:Click()
        assert(view.buyOffset==3 and view.sellOffset==1)
        MerchantFrame:Hide()
        fire("MERCHANT_CLOSED")
        MerchantFrame:Show()
        fire("MERCHANT_SHOW")
        win.tabs.codex:Click()
        assert(view.buyOffset==0 and view.sellOffset==0)
        """)

    def test_empty_merchant_offers_cannot_be_paged(self):
        run(BASE + """
        MerchantFrame:Show()
        fire('MERCHANT_SHOW')
        UI.merchantTab:Click()
        local view = UI.merchantView
        assert(view.buyNote:IsShown())
        assert(not view.pager[1]:IsEnabled() and not view.pager[2]:IsEnabled())
        assert(view.buyOffset==0)
        """)

    def test_sold_out_goods_stay_visible_and_restock_without_a_bag_change(self):
        run(BASE + """
        addItem(70, 'Thread', 5, 'commodity')
        merchantItems = {{id=70, price=10, available=0}}
        MerchantFrame:Show()
        fire('MERCHANT_SHOW')
        local win = UI.merchantWin
        local row = win.goods[1]
        assert(row:IsShown() and not row:IsEnabled() and row.price:GetText():find('0 left'))
        row:Click()
        assert(#merchantBought == 0)
        assert(win.foot.events.MERCHANT_UPDATE)
        merchantItems[1].available = 3
        win.foot:GetScript('OnEvent')(win.foot, 'MERCHANT_UPDATE')
        assert(row:IsEnabled() and row.price:GetText():find('3 left'))
        row:Click()
        assert(#merchantBought == 1 and merchantBought[1][2] == 1)
        win.page('buyback')
        assert(win.buybackEmpty:IsShown())
        assert(win.buybackEmpty:GetText() == 'Items you sell to this merchant can be bought back here.')
        """)

    def test_merchant_click_checks_current_stock_before_buying(self):
        run(BASE + """
        addItem(70, 'Thread', 5, 'commodity')
        merchantItems = {{id=70, price=10, available=7}}
        MerchantFrame:Show()
        fire('MERCHANT_SHOW')
        local row = UI.merchantWin.goods[1]
        merchantItems[1].available = 0
        row:Click()
        IsShiftKeyDown = function() return true end
        row:Click()
        assert(#merchantBought == 0, 'sold out before the stock event reached the window')
        merchantItems[1].available = 3
        row:Click()
        assert(#merchantBought == 1 and merchantBought[1][2] == 3)
        merchantItems[1].available = -1
        UI.merchant(true)
        assert(row:IsEnabled() and not row.price:GetText():find('left'))
        row:Click()
        assert(#merchantBought == 2 and merchantBought[2][2] == 200)
        """)

    def test_merchant_refreshes_changed_price_or_bundle_before_a_purchase(self):
        run(BASE + """
        addItem(70, 'Thread', 5, 'commodity')
        addItem(71, 'Dye', 10, 'commodity')
        merchantItems = {{id=70, price=10}}
        GetMerchantItemLink = nil
        MerchantFrame:Show()
        fire('MERCHANT_SHOW')
        local row = UI.merchantWin.goods[1]
        for _, change in ipairs({{'price',12}, {'quantity',5}, {'extended',true}, {'id',71}}) do
            merchantItems[1][change[1]] = change[2]
            row:Click()
            assert(#merchantBought == 0, change[1])
        end
        assert(row.name:GetText()=='Dye')
        row:Click()
        assert(#merchantBought==1)
        merchantItems = {}
        row:Click()
        assert(#merchantBought==1 and not row:IsShown())
        """)

    def test_merchant_click_ignores_replaced_or_unpurchasable_goods(self):
        run(BASE + """
        addItem(70, 'Thread', 5, 'commodity')
        addItem(71, 'Dye', 10, 'commodity')
        merchantItems = {{id=70, price=10}}
        MerchantFrame:Show()
        fire('MERCHANT_SHOW')
        local row = UI.merchantWin.goods[1]
        merchantItems[1].id = 71
        row:Click()
        assert(#merchantBought == 0, 'the slot now holds a different item')
        merchantItems[1].id = 70
        local info = C_MerchantFrame.GetItemInfo
        C_MerchantFrame.GetItemInfo = function(index)
            local g = info(index)
            if g then g.isPurchasable = false end
            return g
        end
        row:Click()
        assert(#merchantBought == 0)
        UI.merchant(true)
        assert(not row:IsEnabled())
        """)
