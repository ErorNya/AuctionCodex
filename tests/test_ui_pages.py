"""The auction house pages, their controls and the settings shared by both windows."""

import pathlib
import re
import unittest

from test_addon import SETUP, SNIPE, run, runtime
from test_classic_ui import classic
from test_hidden_items import HIDE
from test_locale import unescape


BASE = SETUP + r'''local F, D, T, UI = ForeverFlip, ForeverFlip.Deals, ForeverFlip.Trade, ForeverFlip.UI
F.db.settings.autoVerify = false; F.db.settings.sniper = false
local function count(name)
    local n = 0
    for _, c in ipairs(calls) do if c[1] == name then n = n + 1 end end
    return n
end
local function shownRows(t)
    local out = {}
    for _, r in ipairs(t.rows) do if r:IsShown() then out[#out + 1] = r end end
    return out
end
-- A row shows an item link without its brackets: |h<name>|h.
local function shownName(r)
    return r.name:GetText():match('|h(.-)|h') or r.name:GetText()
end
'''


# A cloth vendor deal checked and quoted for purchase (the Buy button reads "Confirm").
QUOTED = BASE + r'''fullScan(); D.verify('c:10'); answer()
UI.show('deals:all'); UI.selectDeal('c:10')
UI.buyButton:Click(); fire('COMMODITY_PRICE_UPDATED', 60, 900)
assert(T.op and T.op.state == 'quoted' and T.op.key == 'c:10')
'''


# Two vendor purchases of cloth in the journal: 5 bought two hours ago, 3 now.
LOTS = BASE + r'''local c = F.Data.char(F.db, F.Engine.owner())
local function buy(qty, cost, at)
    F.Data.addPosition(c, 'c:10', 'Linen Cloth', qty, cost, 'vendor', nil, at)
    F.Data.log(c, { kind = 'buy', key = 'c:10', name = 'Linen Cloth', qty = qty, amount = cost, at = at,
        mode = 'vendor' })
end
local function lotRow(lot)
    for _, r in ipairs(UI.lotTable.rows) do if r:IsShown() and r.lotID == lot.id then return r end end
end
'''


# One undercut own auction per item ('Item 01'.. ), each with two cheaper units of a rival.
UNDERCUTS = BASE + r'''fullScan(); F.Scan.last.groups = nil
owned = {}
local h = F.Data.market(F.db, F.Engine.scope()).history
local function undercut(n, id, name, kind)
    addItem(id, name, 10, kind or 'item')
    owned[#owned + 1] = { auctionID = 100 + n, itemKey = { itemID = id }, itemLink = link(id), quantity = 1,
        buyoutAmount = 25000, status = 0, timeLeftSeconds = 43200 }
    local key = (kind == 'commodity' and 'c:' or 'i:') .. id
    T.prices[key] = { rows = { { unit = 20000 + n * 10, qty = 2 } }, at = now }
    h[key] = h[key] or {}
    h[key].flow = { hours = 24, sold = { 6, 6, 6, 6, 6, 6, 6, 6, 6, 6 }, pairs = 4, at = now, market = 25000 }
end
'''


class SelectionQuoteTests(unittest.TestCase):
    def test_ignoring_the_quoted_deal_cancels_its_quote(self):
        run(QUOTED + r'''UI.ignoreButton:Click()
        assert(F.Shopping.blocked('c:10') and UI.selected == nil)
        assert(not T.op and count('CancelCommoditiesPurchase') == 1, 'the quote went with the selection')
        UI.buyButton:Click()
        assert(count('ConfirmCommoditiesPurchase') == 0, 'nothing of the ignored item is bought')''')

    def test_a_page_filter_that_hides_the_quoted_deal_cancels_its_quote(self):
        run(QUOTED + r'''UI.show('deals:flip')
        assert(UI.selected == nil and not T.op)
        UI.buyButton:Click()
        assert(count('ConfirmCommoditiesPurchase') == 0)''')

    def test_buy_with_nothing_selected_cancels_a_quote_instead_of_confirming_it(self):
        run(QUOTED + r'''UI.selected = nil; UI.refresh()
        UI.buyButton:Click()
        assert(not T.op and count('ConfirmCommoditiesPurchase') == 0)''')


class JournalResolveTests(unittest.TestCase):
    def test_vendor_sold_books_only_the_oldest_open_lot_once_at_the_merchant_price(self):
        run(LOTS + r'''buy(5, 300, now - 7200); buy(3, 180, now)
        F.db.vendorSeen[10] = { p = 70, t = now, c = 100 } -- a merchant paid 70c; the client says 100c
        local old, new = c.lots[1], c.lots[2]
        UI.show('journal'); UI.refreshJournal()
        lotRow(new):Click(); UI.journalResolve.vendor:Click()
        assert(old.left == 5 and new.left == 3 and not new.reconciled, 'the newer lot would empty the older one')
        assert(F.Engine.message == 'older_lot', tostring(F.Engine.message))
        lotRow(old):Click(); UI.journalResolve.vendor:Click()
        assert(old.left == 0 and old.received == 350 and old.reconciled == 'vendor', old.received)
        assert(new.left == 3 and new.sold == 0, 'the newer lot is untouched')
        assert(not UI.journalResolve.vendor:IsEnabled() and not UI.journalResolve.held:IsEnabled(), 'resolved once')
        UI.journalResolve.vendor.scripts.OnClick(UI.journalResolve.vendor)
        assert(new.left == 3, 'a repeated click books nothing')
        lotRow(new):Click(); UI.journalResolve.vendor:Click()
        assert(new.left == 0 and new.received == 210, 'now the oldest open lot')''')

    def test_a_resolved_lot_does_not_flag_a_newer_one_unconfirmed(self):
        run(LOTS + r'''buy(5, 300, now - 86400) -- not in the bags (bank)
        UI.show('journal'); UI.refreshJournal()
        lotRow(c.lots[1]):Click(); UI.journalResolve.held:Click()
        buy(3, 180, now); putBag(0, 1, 10, 3) -- all three in the bags
        UI.refreshJournal()
        local text = lotRow(c.lots[2]).cols[6]:GetText()
        assert(not text:find('Unconfirmed', 1, true), text)''')


class BidsPageTests(unittest.TestCase):
    def test_an_ended_bid_cannot_be_bought_out(self):
        run(BASE + r'''local c = F.Data.char(F.db, F.Engine.owner())
        c.bids = { [77] = { key = 'i:30', name = 'Linen Bag', qty = 1, amount = 500, at = now - 60 } }
        myBids = { { auctionID = 77, itemKey = { itemID = 30 }, itemLink = link(30), minBid = 600,
            bidAmount = 500, buyoutAmount = 900, timeLeft = 1, bidder = 'Player-1' } }
        fire('BIDS_UPDATED')
        UI.show('mybids'); UI.myBidTable.rows[1]:Click(); UI.refresh()
        assert(UI.myBidBuyout:IsEnabled(), 'a running auction can be bought out')
        now = now + 60; myBids = {}; fire('BIDS_UPDATED'); UI.refresh() -- gone from the list: it ended
        assert(UI.myBidTable.rows[1].cols[7]:GetText():find('ended', 1, true))
        assert(not UI.myBidBuyout:IsEnabled(), 'the auction is over')''')

    def test_an_open_bid_without_a_name_does_not_break_the_bids_page(self):
        run(BASE + r'''addItem(40, 'Silk Bag', 500, 'item'); items[40].cached = false
        myBids = { { auctionID = 88, itemKey = { itemID = 40 }, minBid = 600, bidAmount = 500,
            buyoutAmount = 0, timeLeft = 1, bidder = 'Player-1' } }
        fire('BIDS_UPDATED')
        UI.show('bids'); UI.refreshBids()
        assert(UI.bidText:GetText():find('Your open bids: 1', 1, true), UI.bidText:GetText())''')


class TableTests(unittest.TestCase):
    def test_item_links_sort_by_their_names(self):
        run(BASE + r'''addItem(300, 'Apple', 10, 'item'); addItem(25, 'Banana', 10, 'item')
        addItem(1000, 'Cherry', 10, 'item'); addItem(7, 'Zucchini', 10, 'item')
        owned = {}
        for i, id in ipairs({ 7, 1000, 300, 25 }) do
            owned[i] = { auctionID = i, itemKey = { itemID = id }, itemLink = link(id), quantity = 1,
                buyoutAmount = 100, status = 0, timeLeftSeconds = 43200 }
        end
        fire('OWNED_AUCTIONS_UPDATED')
        UI.show('auctions'); UI.auctionTable.headers[1]:Click()
        local names = {}
        for _, r in ipairs(shownRows(UI.auctionTable)) do names[#names + 1] = shownName(r) end
        assert(table.concat(names, ',') == 'Apple,Banana,Cherry,Zucchini', table.concat(names, ','))''')

    def test_undercuts_scroll_and_sort_past_the_first_ten(self):
        run(UNDERCUTS + r'''for n = 1, 13 do undercut(n, 500 + n, string.format('Item %02d', n)) end
        fire('OWNED_AUCTIONS_UPDATED')
        assert(#T.fightPlans() == 13)
        UI.show('undercuts')
        local t = UI.undercutTable
        assert(t.headers[1]:GetText() == 'Name', 'the model names the column only: ' .. t.headers[1]:GetText())
        local list = UI.fightList
        function list:GetHeight() return 7 * t.rowHeight + UI.PAGE_SIZE.head + 2 end
        UI.refreshUndercuts()
        assert(t.size == 7 and #shownRows(t) == 7, 'seven rows of thirteen')
        local seen = {}
        for _, r in ipairs(shownRows(t)) do seen[r.plan.auction.auctionID] = true end
        for _ = 1, 6 do t.wheel(nil, -1) end
        assert(t.offset == 6, t.offset)
        for _, r in ipairs(shownRows(t)) do seen[r.plan.auction.auctionID] = true end
        for n = 1, 13 do assert(seen[100 + n], 'plan ' .. n .. ' reachable') end
        t.offset = 0; t.headers[1]:Click(); t.headers[1]:Click() -- Name, Z..A
        assert(shownName(t.rows[1]) == 'Item 13', t.rows[1].name:GetText())''')

    def test_opening_the_last_undercut_keeps_it_visible_when_details_expand(self):
        run(UNDERCUTS + r'''for n = 1, 13 do undercut(n, 500 + n, string.format('Item %02d', n)) end
        fire('OWNED_AUCTIONS_UPDATED')
        UI.show('undercuts')
        local t, list, card = UI.undercutTable, UI.fightList, UI.fightCard
        function list:GetHeight()
            return (card.prompt:IsShown() and 13 or 7) * t.rowHeight + UI.PAGE_SIZE.head + 2
        end
        UI.refreshUndercuts()
        assert(t.size == 13 and card.prompt:IsShown())
        local id = t.rows[13].plan.auction.auctionID
        t.rows[13]:Click()
        assert(UI.fightSelected == id and not card.prompt:IsShown() and t.size == 7)
        assert(t.offset == 6 and t.rows[7].plan.auction.auctionID == id)
        assert(card.close:IsShown())
        card.close:Click()
        assert(not card.close:IsShown())
        assert(not UI.fightSelected and not UI.fightButtons.wait:IsEnabled())
        assert(t.size == 13 and t.offset == 0 and card.prompt:IsShown())''')

    def test_statistics_count_every_stale_item(self):
        run(BASE + r'''local c = F.Data.char(F.db, F.Engine.owner())
        for n = 1, 20 do -- 18 held 5 days without a sale, 2 fresh
            addItem(700 + n, string.format('Stock %02d', n), 10, 'item')
            c.positions['i:' .. (700 + n)] = { qty = 1, cost = 100, since = now - (n <= 18 and 5 or 1) * 86400,
                name = string.format('Stock %02d', n) }
        end
        UI.show('stats')
        local function stale() return tonumber(UI.statsText:GetText():match('stale items[^:]*: (%d+)')) end
        assert(stale() == 18, UI.statsText:GetText())
        for _ = 1, 2 do UI.statsTable.wheel(nil, -1) end
        assert(UI.statsTable.offset > 0 and stale() == 18, 'scrolling does not change it')''')

    def test_my_auctions_count_every_undercut_auction(self):
        run(BASE + r'''owned = {}
        for n = 1, 24 do -- 20 undercut, 4 the cheapest
            addItem(800 + n, string.format('Lot %02d', n), 10, 'item')
            owned[n] = { auctionID = 300 + n, itemKey = { itemID = 800 + n }, itemLink = link(800 + n), quantity = 1,
                buyoutAmount = 25000, status = 0, timeLeftSeconds = 43200 }
        end
        fire('OWNED_AUCTIONS_UPDATED')
        for n = 1, 24 do
            T.prices['i:' .. (800 + n)] = { rows = { { unit = n <= 20 and 20000 or 30000, qty = 1 } }, at = now }
        end
        UI.show('auctions')
        assert(UI.auctionText:GetText():find('Undercut: 20', 1, true), UI.auctionText:GetText())
        for _ = 1, 3 do UI.auctionTable.wheel(nil, -1) end
        assert(UI.auctionTable.offset > 0, 'scrolled')
        assert(UI.auctionText:GetText():find('Undercut: 20', 1, true), UI.auctionText:GetText())''')

    def test_a_short_text_box_can_be_scrolled_with_its_thumb(self):
        run(BASE + r'''local cy = 500
        GetCursorPosition = function() return 0, cy end
        local box, lines = UI.dealBox, {}
        for i = 1, 12 do lines[i] = 'line ' .. i end
        local thumb, track = box.bar.thumb, box.bar.track
        thumb.SetHeight = function(self, h) rawset(self, 'h', h) end -- the mock keeps no height
        box.set(lines, 'test')
        local _, trackHeight = track:GetSize()
        local thumbHeight = rawget(thumb, 'h')
        assert(thumbHeight < trackHeight, thumbHeight .. ' of ' .. trackHeight)
        thumb.scripts.OnMouseDown(thumb); cy = 460; thumb.scripts.OnUpdate(thumb); thumb.scripts.OnMouseUp(thumb)
        assert(box.offset == #lines - box.rows, 'dragged to the end: ' .. box.offset)''')


class UndercutOrderTests(unittest.TestCase):
    def test_buy_out_while_an_order_runs_acts_only_on_that_item(self):
        run(UNDERCUTS + r'''undercut(1, 901, 'Xeno Ring'); undercut(2, 902, 'Yew Staff')
        addAuction(901, 20000, 1, 'Rival'); addAuction(901, 20000, 1, 'Rival')
        fire('OWNED_AUCTIONS_UPDATED')
        UI.show('undercuts')
        local function select(id)
            for _, r in ipairs(shownRows(UI.undercutTable)) do if r.plan.auction.auctionID == id then r:Click() end end
        end
        select(101); UI.fightButtons.buyout:Click()
        assert(T.fightOrder and T.fightOrder.key == 'i:901', 'the order for X')
        for _ = 1, 30 do if D.search then break end run(0.2) end
        if D.search then answer() end
        run(0.1); UI.refresh()
        assert(T.fightOrderReady(), 'X can be bought')
        select(102); UI.refresh()
        local b = UI.fightButtons.buyout
        assert(not b:IsEnabled(), 'Y selected: buy out would act on Y, not on the running order')
        b.scripts.OnClick(b)
        assert(T.fightOrder.key == 'i:901' and not F.Shopping.orderEntry('i:902'), "X's order stays")
        select(101); UI.refresh()
        assert(b:IsEnabled(), 'X selected: its order goes on')''')


    def test_an_order_whose_check_got_no_answer_can_be_checked_again(self):
        run(UNDERCUTS + r'''for n = 1, 4 do undercut(n, 901, 'Cloak') end
        addAuction(901, 20000, 1, 'Rival'); addAuction(901, 20000, 1, 'Rival')
        fire('OWNED_AUCTIONS_UPDATED')
        UI.show('undercuts')
        UI.fightNext:Click()
        assert(T.fightOrder and T.fightOrder.auctionID == 101, 'the top row first')
        run(60); UI.refresh() -- the check never answered
        assert(not F.Deals.pending('i:901'))
        assert(UI.fightNext:IsEnabled(), 'Answer next sends the check again')
        for _, r in ipairs(shownRows(UI.undercutTable)) do if r.plan.auction.auctionID == 103 then r:Click() end end
        UI.refresh()
        assert(UI.fightButtons.buyout:IsEnabled(), 'buy out on another lot of the item carries the order on')
        UI.fightNext:Click()
        assert(F.Deals.pending('i:901') or (D.search and D.search.key == 'i:901'), 'checked again')''')


    def test_an_order_that_ended_says_bought_and_buy_out_stays_open(self):
        run(UNDERCUTS + r'''undercut(1, 901, 'Cloak')
        addAuction(901, 20000, 1, 'Rival')
        fire('OWNED_AUCTIONS_UPDATED')
        UI.show('undercuts')
        shownRows(UI.undercutTable)[1]:Click()
        UI.fightButtons.buyout:Click()
        assert(T.fightOrder, 'the buy-out runs')
        run(60)
        F.Shopping.orders['i:901'] = nil -- its units are bought
        UI.refresh()
        assert(not T.fightOrder)
        local r = shownRows(UI.undercutTable)[1]
        assert(r and r.cols[5]:GetText():find('bought', 1, true), r and r.cols[5]:GetText())
        assert(F.Deals.pending('i:901') or (D.search and D.search.key == 'i:901'), 'checked again')
        run(60); UI.refresh(); r:Click(); UI.refresh()
        assert(UI.fightButtons.buyout:IsEnabled(), 'buy out can be chosen again')''')


class MenuAndStatusTests(unittest.TestCase):
    def test_only_the_open_settings_page_is_highlighted(self):
        run(BASE + r'''local function lit()
            local out = {}
            for _, c in ipairs(UI.categories) do
                for _, s in ipairs(c.subs) do if s:IsShown() and s.selected:IsShown() then out[#out + 1] = s.id end end
            end
            return table.concat(out, ',')
        end
        UI.show('settings:keys'); assert(lit() == 'settings:keys', 'its tab: ' .. lit())
        UI.show('journal:flip'); assert(lit() == 'journal', 'a view opens its page: ' .. lit())''')

    def test_the_run_checking_reason_is_shown_as_text(self):
        run(BASE + r'''F.Engine.notify('run_checking'); UI.refresh()
        local shown = UI.status:GetText()
        assert(shown == 'Checking the current price first: press again when it is ready.', shown)
        F.Locale.apply('uk'); UI.refresh()
        shown = UI.status:GetText()
        assert(shown ~= 'run_checking' and not shown:find('Checking', 1, true), shown)''')

    def test_check_all_on_undercuts_names_the_page(self):
        run(UNDERCUTS + r'''undercut(1, 901, 'Xeno Ring'); undercut(2, 902, 'Yew Staff')
        fire('OWNED_AUCTIONS_UPDATED')
        F.Locale.apply('uk')
        UI.show('undercuts'); F.Engine.message = nil
        UI.bulkButton:Click(); UI.refresh()
        assert(D.batch and D.batch.scope == 'undercuts')
        assert(UI.status:GetText():find(F.Locale.text('Undercuts'), 1, true), UI.status:GetText())''')

    def test_browse_results_cannot_change_codex_row_fonts_or_stripes(self):
        run(BASE + r'''local function tex(name)
            return { GetObjectType = function() return 'Texture' end, GetTexture = function() return name end,
                GetAtlas = function() return name end }
        end
        local text = { GetObjectType = function() return 'FontString' end,
            GetFont = function() return 'Fonts/ARIALN.TTF', 13, '' end, GetText = function() return 'Linen Cloth' end }
        local row = { NormalTexture = tex('stripe'), HighlightTexture = tex('native-highlight') }
        row.GetRegions = function() return tex('stripe'), text end -- the text is the second region
        AuctionHouseFrame.BrowseResultsFrame = { ItemList = { ScrollBox = { ScrollTarget = {
            GetChildren = function() return row end } } } }
        local r = UI.dealTable.rows[2]
        local function guard(self, file)
            if file == 'Fonts/ARIALN.TTF' then self.changed=true end
        end
        r.name.SetFont, r.cols[1].SetFont = guard,guard
        UI.refresh()
        UI.show('deals:flip')
        UI.refresh()
        assert(not rawget(r.name,'changed') and not rawget(r.cols[1],'changed'))
        assert(r.stripe:IsShown() and r.hl:GetAtlas()~='native-highlight')
        assert(not rawget(r,'back'))
        assert(row.NormalTexture:GetAtlas()=='stripe' and text:GetFont()=='Fonts/ARIALN.TTF')
        ''')

    def test_look_report_lists_native_children_without_button_textures(self):
        run(BASE + r'''local a = { GetObjectType = function() return 'Frame' end, Alpha = {} }
        local b = { GetObjectType = function() return 'Button' end, Beta = {} }
        AuctionHouseFrame.CategoriesList = { ScrollBox = { ScrollTarget = {
            GetChildren = function() return a, b end } } }
        local report = table.concat(UI.lookReport(), '\n')
        assert(report:find('list elements: Frame{Alpha} Button{Beta}', 1, true), report)''')


class PricesShownTests(unittest.TestCase):
    def test_cheapest_today_on_the_shopping_list_is_only_today(self):
        run(BASE + r'''F.Shopping.add('c:10', 200, nil, 'Linen Cloth')
        fullScan()
        UI.show('shop')
        assert(UI.shopTable.rows[1].cols[3]:GetText() ~= '-', 'scanned today')
        now = now + 3 * 86400; UI.refresh()
        assert(UI.shopTable.rows[1].cols[3]:GetText() == '-', UI.shopTable.rows[1].cols[3]:GetText())''')

    def test_the_shopping_list_shows_the_saved_rule_not_an_undercuts_order(self):
        run(BASE + r'''local S = F.Shopping
        S.add('c:10', 5000, nil, 'Linen Cloth')
        assert(S.order('c:10', 299, 2, 'Linen Cloth', 300))
        UI.show('shop')
        local r = UI.shopTable.rows[1]
        assert(r.key == 'c:10' and r.cols[1]:GetText() == F.Util.money(5000) and r.cols[2]:GetText() == 'any',
            r.cols[1]:GetText() .. ' / ' .. r.cols[2]:GetText())
        S.block('i:30', 'Linen Bag'); assert(S.order('i:30', 100, 1, 'Linen Bag', 200))
        UI.refresh()
        for _,row in ipairs(shownRows(UI.shopTable)) do assert(row.key~='i:30') end
        UI.show('shop:hidden')
        assert(UI.shopRemove:GetText()=='Show again')
        for _, row in ipairs(shownRows(UI.shopTable)) do if row.key == 'i:30' then row:Click() end end
        UI.shopRemove:Click()
        assert(not S.blocked('i:30'), 'Remove on the ignored row stops ignoring it')''')

    def test_why_the_normal_price_when_nobody_else_sells(self):
        run(BASE + r'''local alone = UI.quoteWhy({ why = 'normal' })
        assert(alone == 'normal price: nobody else sells it now', alone)
        local named = UI.quoteWhy({ why = 'normal', cheapest = 900 })
        assert(named:find(F.Util.money(900), 1, true), named)''')

    def test_price_history_days_are_labelled_with_their_utc_date(self):
        run(BASE + r'''-- A client five hours west of UTC: its local date at a UTC midnight is the day before.
        date = function(fmt, t)
            if fmt:sub(1, 1) == '!' then return os.date(fmt, t) end
            return os.date('!' .. fmt, (t or now) - 5 * 3600)
        end
        fullScan()
        local h = F.Data.market(F.db, F.Engine.scope()).history['c:10']
        local day = h.days[#h.days].d
        UI.showHistory('c:10')
        local label
        for _, bar in ipairs(UI.historyFrame.bars) do
            if bar.label:GetText() ~= '' then label = bar.label:GetText() end
        end
        assert(label == os.date('!%d.%m', day * 86400), tostring(label))''')

    def test_sell_suggestions_name_the_price_the_box_gets(self):
        run(HIDE + r'''F.db.settings.vendorMargin = 0
        F.Data.market(F.db, F.Engine.scope()).history['i:30'] = nil
        F.db.lastPosted = F.db.lastPosted or {}; F.db.lastPosted['i:30'] = 20000 -- posted at 2g before
        F.Data.addPosition(F.Data.char(F.db, F.Engine.owner()), 'i:30', 'Linen Bag', 1, 30000, 'flip', 40000, now)
        UI.show('sell'); UI.refresh(); row('i:30'):Click()
        if F.Deals.search then answer() end
        T.prices['i:30'] = { rows = {}, at = now } -- nobody else sells it
        UI.refresh()
        local price, floor, _, why = T.suggest({ key = 'i:30', id = 30, kind = 'item' })
        assert(why == 'last' and floor > price, tostring(why))
        local text = UI.sellBox.full()
        assert(text:find('your last price ' .. F.Util.money(floor), 1, true), text)
        assert(UI.sellPrice:GetText() == F.Util.plainMoney(floor))''')

    def test_the_sells_at_tooltip_names_the_house_cut(self):
        run(BASE + r'''F.Engine.house = 'Neutral'; F.Engine.applyCut()
        assert(F.Market.CUT == 0.15)
        UI.show('deals:all')
        local header = UI.dealTable.headers[4]
        header.scripts.OnEnter(header)
        assert(GameTooltip:GetText():find('Profit counts the 15% cut', 1, true), GameTooltip:GetText())
        F.Locale.apply('uk')
        header.scripts.OnEnter(header)
        assert(GameTooltip:GetText():find('15% комісії', 1, true), GameTooltip:GetText())''')

    def test_the_ukrainian_separator_is_no_pipe(self):
        run(BASE + r'''F.Locale.apply('uk')
        assert(not F.Locale.text('•'):find('|', 1, true), F.Locale.text('•'))''')


class DealsRepaintTests(unittest.TestCase):
    def test_row_calculations_are_shared_with_sort_filter_and_offscreen_selection(self):
        run(BASE + r'''D.list = {}
        for n = 1, 40 do
            local id = 600 + n
            addItem(id, 'Potion ' .. n, 10, 'commodity')
            D.list[n] = { key = 'c:' .. id, id = id, kind = 'commodity', mode = 'flip', qty = 1,
                cost = 100, profit = 10 + n, maxUnit = 100, exit = 200, found = now }
        end
        UI.show('deals:all')
        local rates, scores, replacement = 0, 0, false
        D.rateOf = function(key)
            rates = rates + 1
            return {known = true, perDay = tonumber(key:sub(3))}
        end
        UI.dealSure = function(d)
            scores = scores + 1
            if d.id == 640 then return replacement and .8 or .6, true end
            if d.id == 601 then return nil, false end
            return .3, false
        end
        local function check(column, offset, expectedRates, expectedScores)
            rates, scores = 0, 0
            UI.dealSort, UI.dealDescending, UI.dealTable.offset = column, true, offset
            UI.refreshDeals()
            assert(rates == expectedRates, 'rate calculations: ' .. rates)
            assert(scores == expectedScores, 'Sure calculations: ' .. scores)
        end
        local count = UI.dealTable.size
        check(5, 0, count, count)
        assert(UI.dealTable.rows[1].cols[6]:GetText():find('~60%', 1, true))
        replacement = true
        check(6, 0, 40, count)
        assert(UI.dealTable.rows[1].cols[6]:GetText():find('~80%', 1, true))
        check(7, 40 - count, count, 40)
        assert(UI.dealSorted[1].id == 640 and UI.dealSorted[40].id == 601)
        UI.selected = 'c:640'
        check(5, 4, count + 1, count)
        F.db.settings.allMinSure = .1
        UI.selected = nil
        check(7, 0, count, 40)
        assert(#UI.dealSorted == 39)
        ''')

    def test_sure_is_worked_out_for_the_rows_in_view_unless_sorted_by_it(self):
        run(BASE + r'''D.list = {}
        for n = 1, 40 do
            local id = 600 + n
            addItem(id, 'Potion ' .. n, 10, 'commodity')
            D.list[n] = { key = 'c:' .. id, id = id, kind = 'commodity', mode = 'flip', qty = 1, cost = 100,
                profit = 10 + n, maxUnit = 100, exit = 200, found = now }
        end
        local asked, sure = {}, D.sure
        D.sure = function(d, ...) asked[d.key] = true; return sure(d, ...) end
        local function counted()
            local n = 0
            for _ in pairs(asked) do n = n + 1 end
            asked = {}
            return n
        end
        UI.show('deals:all'); asked = {}; UI.refreshDeals()
        assert(counted() == #UI.dealTable.rows, 'the rows in view')
        UI.dealSort = 7; UI.refreshDeals()
        assert(counted() == 40, 'sorting by Sure needs every deal')''')

    def test_profit_sorts_by_the_profit_shown(self):
        # Sorted by the expected value (profit times Sure), 271g stood above 580g and the column
        # looked unsorted.
        run(BASE + r'''D.list = {}
        local profits, evs = { 1507, 2465, 271, 580 }, { 437, 419, 122, 104 }
        for n = 1, 4 do
            local id = 600 + n
            addItem(id, 'Potion ' .. n, 10, 'commodity')
            D.list[n] = { key = 'c:' .. id, id = id, kind = 'commodity', mode = 'flip', qty = 1, cost = 100,
                profit = profits[n], ev = evs[n], maxUnit = 100, exit = 200, found = now }
        end
        UI.show('deals:all'); UI.refreshDeals()
        UI.dealSort = 5; UI.dealDescending = true; UI.refreshDeals()
        local got = {}
        for i, d in ipairs(UI.dealSorted) do got[i] = d.profit end
        assert(table.concat(got, ',') == '2465,1507,580,271', table.concat(got, ','))''')


PAGE_BASE = SETUP + r'''local F, D, T, UI = ForeverFlip, ForeverFlip.Deals, ForeverFlip.Trade, ForeverFlip.UI
-- The game's Hide: OnHide runs for the frame and for every descendant that was on screen.
local function gameHide(frame)
    local gone = {}
    for _, w in ipairs(widgets) do
        local f = w
        while f and f ~= frame do f = rawget(f, 'parent') end
        if f == frame and w:IsVisible() then gone[#gone + 1] = w end
    end
    frame:Hide()
    for _, w in ipairs(gone) do
        if w.scripts.OnHide then w.scripts.OnHide(w) end
    end
end
'''


# Settings, Key bindings: the first button waits for a key. The game gives a key press to the
# catcher only while it is on screen.
START_CAPTURE = r'''bound = { W = 'MOVEFORWARD', B = 'OPENALLBAGS' }; saved = 0
function GetBindingKey(cmd) for k, c in pairs(bound) do if c == cmd then return k end end end
function SetBinding(key, cmd) bound[key] = cmd end
function SaveBindings() saved = saved + 1 end
function GetCurrentBindingSet() return 2 end
local function press(key)
    local c = UI.keyCatcher
    if c and c:IsVisible() then c.scripts.OnKeyDown(c, key) end
end
UI.show('settings'); UI.show('settings:keys')
UI.keyButtons[1]:Click()
assert(UI.capturing == 'FOREVERFLIP_BUY' and UI.keyCatcher:IsVisible())
'''
KEYS = PAGE_BASE + START_CAPTURE


SETTINGS = PAGE_BASE + r'''UI.show('settings')
local box = {}
for _, e in ipairs(UI.settingBoxes) do box[e.field[1]] = e end
local function safetyBox(name)
    for _, e in ipairs(UI.safetyBoxes) do if e.field[1] == name then return e end end
end
'''


class KeyCaptureTests(unittest.TestCase):
    def test_classic_captures_a_key_and_releases_the_keyboard(self):
        classic().execute(START_CAPTURE + r'''press('B')
        assert(bound.B == 'FOREVERFLIP_BUY' and saved == 1 and UI.capturing == nil)
        assert(not UI.keyCatcher:IsShown())
        press('W')
        assert(bound.W == 'MOVEFORWARD' and saved == 1)''')

    def test_closing_the_auction_house_ends_a_waiting_capture(self):
        # The pages are in Forever Flip's own window, which goes with the house.
        run(KEYS + r'''gameHide(AuctionHouseFrame); gameHide(UI.win.frame); fire('AUCTION_HOUSE_CLOSED')
        assert(not UI.keyCatcher:IsVisible(), 'the catcher went with the window')
        assert(UI.capturing == nil, 'the capture ended')
        press('W')
        assert(bound.W == 'MOVEFORWARD' and saved == 0, 'W still walks: nothing bound or saved')
        -- Back at the auction house on the key page: no key is swallowed with nothing waiting.
        AuctionHouseFrame:Show(); fire('AUCTION_HOUSE_SHOW'); UI.show('settings:keys')
        assert(not UI.keyCatcher:IsVisible(), 'the catcher does not come back with the page')
        assert(UI.keyButtons[1]:GetText() == 'Not bound', UI.keyButtons[1]:GetText())''')

    def test_another_page_ends_a_waiting_capture(self):
        run(KEYS + r'''UI.show('deals:all')
        assert(UI.capturing == nil and not UI.keyCatcher:IsShown())
        press('B')
        assert(bound.B == 'OPENALLBAGS' and saved == 0)''')

    def test_a_key_pressed_on_the_page_is_still_bound(self):
        run(KEYS + r'''press('B')
        assert(bound.B == 'FOREVERFLIP_BUY' and saved == 1 and UI.capturing == nil)
        assert(not UI.keyCatcher:IsShown())''')


class SettingsSaveTests(unittest.TestCase):
    def test_a_spending_limit_below_one_gold_is_kept(self):
        run(SETTINGS + r'''UI.show('settings:safety')
        local limit = safetyBox('spendLimit')
        limit:SetText('0.5'); UI.saveButton:Click()
        assert(F.db.settings.spendLimit == 0.5 and limit:GetText() == '0.5', tostring(F.db.settings.spendLimit))
        F.Engine.spent = 0
        assert(T.overLimit(6000), 'a 60 silver purchase is over the limit of 50 silver')
        limit:SetText('1,25'); UI.saveButton:Click()
        assert(F.db.settings.spendLimit == 1.25 and F.Engine.message == 'saved', tostring(F.db.settings.spendLimit))''')

    def test_a_safety_box_without_a_number_is_not_announced_as_saved(self):
        run(SETTINGS + r'''UI.show('settings:safety')
        F.db.settings.spendLimit = 3; UI.loadSafety()
        safetyBox('spendLimit'):SetText('50s'); safetyBox('vendorMargin'):SetText('12,5')
        UI.saveButton:Click()
        assert(F.db.settings.spendLimit == 3 and safetyBox('spendLimit'):GetText() == '3', 'the old limit stays')
        assert(F.db.settings.vendorMargin == 12, 'the other box is saved')
        assert(F.Engine.message == 'not_number', tostring(F.Engine.message))''')

    def test_percent_boxes_take_a_decimal_comma_and_a_percent_sign(self):
        run(SETTINGS + r'''box.minROI:SetText('12,5'); box.sellMinReturn:SetText('15%')
        UI.saveButton:Click()
        assert(F.db.settings.minROI == 0.125, tostring(F.db.settings.minROI))
        assert(math.abs(F.db.settings.sellMinReturn - 0.15) < 1e-12, tostring(F.db.settings.sellMinReturn))
        assert(F.Engine.message == 'saved', tostring(F.Engine.message))''')

    def test_a_general_box_without_a_number_is_not_announced_as_saved(self):
        run(SETTINGS + r'''local before = F.db.settings.minROI
        box.minROI:SetText('abc'); box.minProfit:SetText('2g')
        UI.saveButton:Click()
        assert(F.db.settings.minROI == before and F.db.settings.minProfit == 20000)
        assert(F.Engine.message == 'not_number', tostring(F.Engine.message))''')

    def test_a_fractional_percent_survives_an_unrelated_save(self):
        run(SETTINGS + r'''box.undercutPercent:SetText('2.5'); UI.saveButton:Click()
        assert(box.undercutPercent:GetText() == '2.5', box.undercutPercent:GetText())
        box.minProfit:SetText('2g'); UI.saveButton:Click()
        assert(F.db.settings.undercutPercent == 0.025, tostring(F.db.settings.undercutPercent))
        box.undercutPercent:SetText('0,4'); UI.saveButton:Click(); UI.saveButton:Click()
        assert(F.db.settings.undercutPercent == 0.004, '0.4% stays a percent, not one price step')''')


class MerchantPageTests(unittest.TestCase):
    def test_the_merchant_defaults_to_codex_and_switches_only_on_request(self):
        run(PAGE_BASE + r'''local alpha, scale, closed = 1, 1, 0
        function MerchantFrame:SetAlpha(a) alpha = a end
        function MerchantFrame:SetScale(s) scale = s end
        function MerchantFrame:GetScale() return scale end
        function CloseMerchant() closed = closed + 1 end
        addItem(72, 'Linen Cloth', 10); merchantItems[1] = { id = 72, price = 40 }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local MW = UI.merchantWin
        assert(MW.frame:IsShown() and MW.view == 'goods', 'every visit opens on our window')
        assert(alpha == 0 and scale == 1, 'the game frame is out of sight at its size, still shown')
        assert(MW.goods[1]:IsShown(), 'the goods are listed in our window')
        UI.merchantTab:Click()
        assert(UI.merchantView:IsShown() and not MW.pages.goods:IsShown())
        MW.game:Click()
        assert(not MW.frame:IsShown() and MW.back:IsShown() and MerchantFrame:IsShown())
        assert(alpha==1 and scale==1 and closed==0)
        fire('MERCHANT_UPDATE'); fire('PLAYER_MONEY'); UI.merchant(true)
        assert(MW.native and not MW.frame:IsShown() and MW.back:IsShown() and closed==0)
        MW.back:Click()
        assert(MW.frame:IsShown() and MW.view=='codex' and not MW.back:IsShown())
        assert(alpha==0 and scale==1 and closed==0)
        MW.game:Click()
        fire('MERCHANT_CLOSED'); MerchantFrame:Hide()
        assert(not MW.frame:IsShown() and not MW.back:IsShown() and alpha == 1 and scale == 1 and closed == 0)
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        assert(MW.frame:IsShown() and MW.view == 'goods')
        MW.close:Click()
        assert(closed == 1, 'closing our window ends the talk with the merchant')''')

    def test_hiding_the_ui_keeps_the_merchant_conversation(self):
        run(PAGE_BASE + r'''local closed=0
        function CloseMerchant() closed=closed+1 end
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local MW=UI.merchantWin
        MW.tabs.buyback:Click()
        gameHide(UIParent)
        assert(closed==0 and MW.frame:IsShown() and not MW.frame:IsVisible())
        UIParent:Show()
        assert(MW.frame:IsVisible() and MW.view=='buyback')
        gameHide(MW.frame)
        assert(closed==1)''')

    def test_switch_and_escape_restore_native_properties(self):
        run(PAGE_BASE + r'''local m=MerchantFrame
        local alpha, scale, mouse, closed = .87, .92, true, 0
        function m:SetAlpha(a) alpha=a end
        function m:GetAlpha() return alpha end
        function m:SetScale(s) scale=s end
        function m:GetScale() return scale end
        function m:EnableMouse(on) mouse=on end
        function m:IsMouseEnabled() return mouse end
        function CloseMerchant() closed=closed+1 end
        m:Show(); fire('MERCHANT_SHOW')
        local MW=UI.merchantWin
        assert(not mouse and not MW.back:IsShown())
        MW.game:Click()
        assert(alpha==.87 and scale==.92 and mouse and closed==0)
        MW.back:Click()
        assert(not mouse and closed==0)
        gameHide(MW.frame)
        assert(closed==1)
        fire('MERCHANT_CLOSED')
        assert(alpha==.87 and scale==.92 and mouse and not MW.back:IsShown())''')


class RefreshTests(unittest.TestCase):
    def test_the_window_of_a_closed_auction_house_is_not_redrawn(self):
        run(PAGE_BASE + r'''fullScan(); UI.show('sell'); UI.refresh()
        local sells, refreshSell = 0, UI.refreshSell
        UI.refreshSell = function(...) sells = sells + 1; return refreshSell(...) end
        run(3); assert(sells >= 2, 'on screen the page is redrawn: ' .. sells)
        AuctionHouseFrame:Hide(); fire('AUCTION_HOUSE_CLOSED')
        sells = 0
        for _ = 1, 8 do fire('BAG_UPDATE_DELAYED'); run(0.5) end
        UI.refresh()
        assert(UI.frame:IsShown() and sells == 0, 'nobody sees the page: ' .. sells)''')


class AgeTextTests(unittest.TestCase):
    def test_my_auctions_time_left_is_the_games_translated_band(self):
        run(PAGE_BASE + r'''F.Locale.apply('uk'); fullScan()
        owned = {
            { auctionID = 6, itemKey = { itemID = 30 }, quantity = 1, buyoutAmount = 25000, status = 0,
                timeLeftSeconds = 30 },
            { auctionID = 7, itemKey = { itemID = 30 }, quantity = 1, buyoutAmount = 26000, status = 0,
                timeLeftSeconds = 5400 },
        }
        fire('OWNED_AUCTIONS_UPDATED'); UI.show('auctions')
        local got, cells = {}, {}
        for _, r in ipairs(UI.auctionTable.rows) do
            if r:IsShown() then got[r.cols[5]:GetText()] = true; cells[#cells + 1] = r.cols[5]:GetText() end
        end
        -- The game's bands, as its Auctions tab and the model: under 30 min Short, under 2 h Medium.
        assert(got['Короткий'] and got['Середній'], table.concat(cells, ' | '))''')

    def test_scan_age_reads_in_days_not_thousands_of_minutes(self):
        run(PAGE_BASE + r'''fullScan(); F.Scan.last.at = F.Engine.clock() - 2 * 86400 - 60
        F.Engine.message = nil
        UI.show('deals:all')
        local summary, status = UI.summary:GetText(), UI.status:GetText()
        assert(summary:find('Scan: 2 d ago', 1, true), summary)
        assert(status:find('from the scan 2 d ago', 1, true), status)
        UI.show('bids')
        local empty = UI.bidTable.empty:GetText()
        assert(empty:find('The last full scan was 2 d ago:', 1, true), empty)''')


class UndercutCountTests(unittest.TestCase):
    def test_the_count_is_made_from_the_plans_of_the_rows(self):
        run(PAGE_BASE + r'''local got, count = 'none', T.fightCount
        T.fightCount = function(plans) got = plans; return count(plans) end
        UI.show('undercuts')
        assert(type(got) == 'table', 'the plans already made are handed over: ' .. tostring(got))''')


class TooltipDealTests(unittest.TestCase):
    def test_a_closed_neutral_houses_deal_is_not_in_the_tooltip(self):
        runtime(open_ah=False).execute(SETUP + r'''local F = ForeverFlip
        F.db.settings.tooltipPrices = true
        function GetSubZoneText() return 'Ironforge' end
        fire('AUCTION_HOUSE_SHOW'); F.UI.frame:Show(); fullScan()
        fire('AUCTION_HOUSE_CLOSED')
        -- A Linen Bag at 10 silver at the neutral house, below its 20 silver vendor price.
        now = now + 1000
        function GetSubZoneText() return 'Gadgetzan' end
        addAuction(30, 1000, 1)
        fire('AUCTION_HOUSE_SHOW'); fullScan()
        local function dealLine()
            tooltipLines = {}
            GameTooltip.itemName, GameTooltip.itemLink = 'Linen Bag', link(30)
            for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
            for _, l in ipairs(tooltipLines) do
                if tostring(l):find('Deal lots', 1, true) then return l end
            end
        end
        assert(dealLine(), 'shown while the neutral house is open')
        fire('AUCTION_HOUSE_CLOSED'); F.UI.frame:Hide()
        assert(not dealLine(), 'not at the faction house the prices come from')''')


class BidCheckTests(unittest.TestCase):
    def test_check_all_leaves_out_bid_auctions_that_ended(self):
        run(PAGE_BASE + r'''fullScan()
        local list = {
            { key = 'i:30', id = 30, count = 1, value = 100000, bid = 100, profit = 1000, ends = now + 3600 },
            { key = 'c:10', id = 10, count = 1, value = 100000, bid = 100, profit = 900, ends = now + 300 },
        }
        F.db.bidCandidates = { [F.Engine.scope()] = { at = now, list = list } }
        F.Bids.candidates, F.Bids.scope = list, F.Engine.scope()
        UI.show('bids')
        now = now + 600 -- the second auction ends before Check all is pressed
        local scope, keys = UI.statusTargets()
        assert(scope == 'bids' and #keys == 1 and keys[1] == 'i:30', table.concat(keys, ','))''')


class MessageTests(unittest.TestCase):
    def test_every_status_message_is_translated(self):
        source = (pathlib.Path(__file__).resolve().parent.parent / 'ForeverFlip' / 'UI' / 'UI.lua').read_text(encoding='utf-8')
        block = re.search(r'^local MESSAGES = \{\n(.*?)^\}', source, re.S | re.M).group(1)
        messages = dict(re.findall(r'^    (\w+) = "((?:[^"\\]|\\.)*)",', block, re.M))
        self.assertIn('not_number', messages)
        self.assertIn('share_too_large', messages)
        uk = runtime().eval('ForeverFlip.Locale.uk')
        missing = sorted(key for key, text in messages.items() if uk[unescape(text)] is None)
        self.assertEqual(missing, [])



class ItemPanelTests(unittest.TestCase):
    def test_short_captions_leave_room_for_the_weekday(self):
        run(SETUP + '''local L = ForeverFlip.Locale.text
        local seen = {}
        for _, w in ipairs(widgets) do
            local t = rawget(w, 'text')
            if t then seen[t] = true end
        end
        assert(seen[L('Buy on')] and seen[L('Sell on')], 'short captions on the stat card')
        assert(not seen[L('Best time to buy')], 'the long caption is only the hover title')''')

class DealNoticeTests(unittest.TestCase):
    def test_a_commodity_deal_notice_names_the_item_not_its_key(self):
        run(SNIPE + '''fullScan();ForeverFlip.db.settings.autoVerify=true;ForeverFlip.db.settings.sniper=true
        addAuction(40,200,4)
        run(1.1);answer()
        local banner=ForeverFlip.UI.dealNotice
        local caption=banner.caption:GetText()
        assert(banner:IsShown() and caption~='c:40' and not caption:find('^c:'), caption)
        assert(caption==ForeverFlip.Util.itemInfo(40), caption)''')


if __name__ == '__main__':
    unittest.main()
