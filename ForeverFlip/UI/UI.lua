-- Auction-house styled window: a top bar, a category list on the left and a
-- results table on the right, action buttons at the bottom. Only templates and atlases of the
-- auction house that are known to exist on WoW Forever are used.
local F = ForeverFlip
local U = F.Util
local L = function(s)
    return F.Locale.text(s)
end
local UI = {}
-- Helpers the Classic window uses from this window's files (Classic.lua keeps the table).
UI.common = {}

-- The tooltip keeps the game's item data and text layout.
function UI.tipShow(tip, item)
    if UI.theme then
        F.Engine.try("theme.tooltip", UI.theme.tooltip, tip, item)
    end
    tip:Show()
end

function UI.closeControl(window)
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function()
        window:Hide()
    end)
    if UI.theme and UI.theme.closeButton then
        UI.theme.closeButton(close)
    end
    return close
end

-- Imported site plans are refreshed from Sync, so Advisor removals are local hides keyed by the
-- site's stable plan and item IDs. The confirmation keeps a row click from changing the plan by
-- accident and gives both window styles the same cleanup behavior.
function UI.confirmAdvisorDelete(kind, label, onAccept)
    if not StaticPopupDialogs or not StaticPopup_Show then
        return false
    end
    local text = kind == "plan" and string.format(L("Remove the plan %s from Advisor?"), tostring(label))
        or kind == "item" and string.format(L("Remove the section %s from Advisor?"), tostring(label))
        or kind == "stock" and string.format(L("Remove the stock row %s from Advisor?"), tostring(label))
        or string.format(L("Remove %s from Advisor?"), tostring(label))
    StaticPopupDialogs.FOREVERFLIP_ADVISOR_DELETE = {
        text = text,
        button1 = L("Remove"),
        button2 = L("Cancel"),
        OnAccept = onAccept,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    UI.popup("FOREVERFLIP_ADVISOR_DELETE", true)
    return true
end

function UI.advisorRightClick(row)
    local plan, item = rawget(row, "advisorPlan"), rawget(row, "advisorItem")
    if plan and item then
        local label = rawget(row, "advisorItemName") or tostring(item.item or item)
        return UI.confirmAdvisorDelete("item", label, function()
            if F.Plans.removeItem(plan, item) then
                F.Advisor.cache.plan = nil
                F.Engine.notify("saved")
                UI.refresh()
            end
        end)
    elseif plan then
        local label = plan.title or plan.id
        return UI.confirmAdvisorDelete("plan", label, function()
            if F.Plans.removePlan(plan) then
                F.Advisor.cache.plan = nil
                F.Engine.notify("saved")
                UI.refresh()
            end
        end)
    elseif rawget(row, "advisorStockScope") and rawget(row, "advisorStockItem") then
        local label = rawget(row, "advisorStockName") or tostring(row.advisorStockItem)
        return UI.confirmAdvisorDelete("stock", label, function()
            if F.Plans.removeStock(row.advisorStockScope, row.advisorStockItem) then
                F.Engine.notify("saved")
                UI.refresh()
            end
        end)
    end
    return false
end
F.UI = UI

-- The colours of the window, by meaning: every page paints with these, not with raw |cff codes,
-- so one meaning has one shade. good: profit, ready, the auction route; bad: loss, a problem;
-- gold: titles and things in progress; dim: secondary text; soft: indented detail lines; warn:
-- thin data, lost deposits; vendor and purple: the vendor and disenchant routes; info: a price or
-- a check the player asked for; head: a section heading in a tooltip.
UI.C = {
    good = "|cff85CA70",
    bad = "|cffFF5A4F",
    gold = "|cff9784FF",
    dim = "|cffA9A9B5",
    soft = "|cff858592",
    warn = "|cffE3A008",
    vendor = "|cffE3A008",
    purple = "|cff9784FF",
    info = "|cff9784FF",
    head = "|cff7863ED",
    rule = "|cff41414E",
    white = "|cffEEEEEE",
}
function UI.paint(kind, text)
    return UI.C[kind] .. tostring(text) .. "|r"
end

-- The sell routes, one colour and name each: the Best columns, the item tooltip and Crafting.
UI.ROUTE = {
    auction = { UI.C.good, "AH" },
    vendor = { UI.C.vendor, "Vendor" },
    disenchant = { UI.C.purple, "Disenchant" },
    craft = { UI.C.good, "Craft" },
}

-- Tooltip blocks that weigh options (the routes of an item, the moves on an own auction): each
-- option a head line, the chosen one marked with ">" and a green word after it, then its detail
-- indented in grey.
function UI.optionHead(best, color, label)
    return (best and "> " or "   ") .. color .. L(label) .. "|r"
end
function UI.optionMark(best, word)
    return best and ("  " .. UI.C.good .. L(word) .. "|r") or ""
end
function UI.optionDetail(s)
    -- Money ends its colour with |r: the grey is taken up again after each amount.
    return "      " .. UI.C.soft .. s:gsub("|r", "|r" .. UI.C.soft) .. "|r"
end

-- A share as a whole percent, rounded half up: one rule for every ROI, Sure and return shown.
function UI.pct(x)
    return math.floor((x or 0) * 100 + 0.5)
end
function UI.pctText(x)
    return string.format("%d%%", UI.pct(x))
end

-- The services never reach into UI: they read what the window shows through Engine.screen and
-- select a row through Engine.emit("select", key).
local screen = {}
F.Engine.screenReader = function()
    local f = UI.frame
    screen.frame = f and true or false
    screen.shown = f and f.IsShown and f:IsShown() and true or false
    -- `covers`: our tab stands over the game's pages; the simple window beside them does not.
    screen.covers, screen.simple = screen.shown, false
    screen.allRoute, screen.housePage = nil, nil
    if not screen.covers and UI.simpleScreen and UI.simpleScreen(screen) then
        return screen
    end
    local win = UI.win
    local page = win and win.view
    if (page == "buy" or page == "sell" or page == "mine") and win.frame and win.frame:IsShown() then
        screen.covers, screen.shown, screen.frame, screen.housePage = true, true, true, page
        screen.section, screen.filter, screen.selected = page, nil, nil
        screen.selectedAt, screen.buyHoverKey, screen.vendorOrder, screen.order = nil, nil, nil, nil
        screen.pointer = win.frame.IsMouseOver and win.frame:IsMouseOver() or false
        return screen
    end
    screen.allRoute = UI.allRoute
    screen.section, screen.filter, screen.selected = UI.section, UI.filter, UI.selected
    screen.selectedAt, screen.buyHoverKey, screen.vendorOrder = UI.selectedAt, UI.buyHoverKey, UI.vendorOrder
    if UI.section == "shop" then
        screen.selected = not UI.shopHidden and UI.shopSelected or nil
        screen.selectedAt, screen.buyHoverKey = UI.shopSelectedAt, nil
    end
    screen.order = UI.order
    -- The pointer over the window, its top bar (40 above) and edge included.
    screen.pointer = screen.shown and f.IsMouseOver and f:IsMouseOver(40, -10, -10, 10) and true or false
    return screen
end

-- The scan button of both windows. It stops a scan it started: it reads Stop scan while one runs.
-- Scan.stop says what became of the request (the answer may still come and be read on reopening).
function UI.scanClick()
    if F.Scan.busy() or F.Scan.wanted then
        F.Scan.stop()
        UI.refresh()
        return
    end
    if F.Sniper.stopQuick() then
        UI.refresh()
        return
    end
    -- During the full scan's 15-minute wait the button offers a quick scan (UIStatus says so).
    if (F.Scan.cooldown() > 0 or not F.Compat.caps.fullScan) and F.Sniper.startQuick() then
        UI.refresh()
        return
    end
    local ok, why = F.Scan.request()
    if not ok then
        F.Engine.notify(why)
    end
end

-- Every bulk button (Check all, Post all, Post AH-worthy, Post next bought, Check prices, Answer
-- next, Cancel next undercut) works down its list as the player sorted it, top to bottom. A page's
-- list: the table that shows it, and the keys of one row (an item key; an auction's ID as well, for
-- the buttons that act per auction; a recipe's product and its materials).
local ORDER_TABLES = {
    sell = "sellTable",
    auctions = "auctionTable",
    undercuts = "undercutTable",
    shop = "shopTable",
    bids = "bidTable",
    mybids = "myBidTable",
    levelling = "levelBuyTable",
    crafting = "craftTable",
    journal = "lotTable",
}
local ORDER_KEYS = {
    auctions = function(a)
        return { a.key, a.auctionID }
    end,
    undercuts = function(plan)
        local a = plan.auction or {}
        return { a.key, a.auctionID }
    end,
    crafting = function(e)
        local keys = { e.out and F.AH.keyFor(e.out) }
        for _, m in ipairs(e.reagents or {}) do
            keys[#keys + 1] = F.AH.keyFor(m[1])
        end
        return keys
    end,
}
local orderCache = {}
local function rowID(scope, e)
    if scope == "levelling" then
        return e.item
    end
    if scope == "auctions" or scope == "mybids" then
        return e.auctionID or e.key
    end
    if scope == "undercuts" then
        local a = e.auction or e
        return a.auctionID or a.key
    end
    if scope == "crafting" then
        return e.id
    end
    if scope == "journal" and e.id then
        return tostring(e.owner or "") .. "/" .. e.id
    end
    return e.key
end

local function orderTable(scope)
    if scope == "transfer" then
        return UI.transferState and UI.transferState.table
    elseif scope == "levelling" and UI.levelling.view ~= "buy" then
        return UI.levelTable
    end
    return ORDER_TABLES[scope] and UI[ORDER_TABLES[scope]]
end

function UI.common.checkRows(scope)
    if scope == "deals" then
        return UI.dealSorted
    end
    local t = orderTable(scope)
    return t and t.sorted
end

function UI.captureOrder(batch)
    if not batch or not batch.active then
        return
    end
    local scope = batch.scope
    local t = orderTable(scope)
    if not (t and t.sorted) then
        return
    end
    local rank = {}
    for i, e in ipairs(t.sorted) do
        local id = rowID(scope, e)
        if id and not rank[id] then
            rank[id] = i
        end
    end
    batch.tableOrder = { view = t, rank = rank, index = t.sortIndex, descending = t.descending }
end

function UI.batchRows(list, rank, scope)
    local ordered, extra, n = {}, {}, 0
    for _, e in ipairs(list) do
        local id = rowID(scope, e)
        local pos = id and rank[id]
        if pos and not ordered[pos] then
            ordered[pos] = e
            n = math.max(n, pos)
        else
            extra[#extra + 1] = e
        end
    end
    local used = 0
    for i = 1, n do
        if ordered[i] then
            used = used + 1
            if used ~= i then
                ordered[used], ordered[i] = ordered[i], nil
            end
        end
    end
    for i, e in ipairs(extra) do
        ordered[used + i] = e
    end
    return ordered
end
-- { [key] = row } of the list `name` (deals, sell, auctions, undercuts, shop, bids, crafting,
-- journal) as last drawn; nil before the page was drawn.
function UI.order(name)
    local list = UI.common.checkRows(name)
    if type(list) ~= "table" then
        return nil
    end
    local cached = orderCache[name]
    if cached and cached.list == list then
        return cached.rank
    end
    local rank, n = {}, 0
    local keysOf = ORDER_KEYS[name]
    for _, e in ipairs(list) do
        local keys = keysOf and keysOf(e) or { e.key }
        for i = 1, table.maxn(keys) do
            local k = keys[i]
            if k ~= nil and rank[k] == nil then
                n = n + 1
                rank[k] = n
            end
        end
    end
    orderCache[name] = { list = list, rank = rank }
    return rank
end
F.Engine.listen("select", function(key)
    UI.selected = key
end)

local DEFAULT_ROW = 20
-- Left-aligned columns after the first (Status) stand this far in from their edge, as in the concept.
UI.LEFT_CELL_INSET = 10
-- The height of a button, as in the concept.
UI.BUTTON_HEIGHT = 22

local MESSAGES = {
    nothing_to_post = "Nothing bought for resale is waiting in the bags.",
    price_unknown = "No price for this item yet: type one, or press Check all.",
    nothing_undercut = "No undercut auction worth reposting. Press Check prices first.",
    bid_placed = "Bid placed. If nobody bids more, the item arrives by mail when the auction ends.",
    bid_won = "Auction won: the item is booked as stock.",
    bid_bought = "Bought out: the item arrives by mail.",
    nothing_to_bid = "That bid is no longer open.",
    hidden = "The item is hidden: it is no longer offered for sale.",
    unhidden = "The item is back in the list for sale.",
    share_queued = "Sending the scan...",
    share_sent = "Scan sent.",
    share_received = "A shared scan was added to the price history.",
    share_invalid = "This text is not an Forever Flip scan.",
    share_too_large = "The scan is too large to share: receivers take at most 5000 parts.",
    other_realm = "The shared scan is from another realm.",
    old = "The shared scan is more than 7 days old.",
    duplicate = "This scan is already in the history.",
    no_guild = "You are not in a guild.",
    no_group = "You are not in a group.",
    no_scan = "Make a full scan first.",
    combat = "Key bindings cannot change in combat.",
    unknown_item = "Unknown item. Shift-click its link, or type its name or item ID at the auction house.",
    looking = "Looking the item up on the auction house...",
    not_listed = "Nobody sells an item of that name now. Shift-click its link, or type its item ID.",
    checking = "Reading the current prices of the items to post (one per second); press again to post the next one.",
    mail_done = "Auction mail taken.",
    mail_closed = "The mailbox was closed.",
    bags_full = "The bags are full.",
    scan_done = "Full scan processed.",
    scan_empty = "The server answered the full scan with an empty list: it sends one list per 15 minutes, counted from the last call (by this or another addon, or another character of the account), and refuses calls in between. The Full scan button counts down to the next one; Quick scan reads the lowest prices meanwhile.",
    quick_done = "Quick scan done: the lowest prices of the whole house are read and the deals among them checked. The full scan is still needed for quantities and sales.",
    quick_partial = "Quick scan incomplete. Some auction results were unreadable. The prices and deals found are kept.",
    quick_timeout = "The quick scan took over 3 minutes and was stopped: the server answers slowly. What it read is kept.",
    quick_stopped = "Quick scan stopped. What it read is kept.",
    scan_timeout = "The server sent no full scan in 10 minutes (it is busy, or another addon or character of the account used the 15-minute window). The next try waits 5 minutes longer for each call left unanswered: an earlier call would start the server's wait again.",
    scan_unsettled = "The full scan list kept changing for 5 minutes and was not read. Next try 15 minutes after this one.",
    scan_partial = "The server sent only a part of the full scan list and stopped. A part is not used (its missing lots would read as bought): the deals and sales of the last complete scan stay. Next try 15 minutes after this one.",
    scan_refused = "The server refused the full scan (internal auction error). Try again when the 15 minutes are over.",
    scan_dropped = "The server threw the full scan request away (too many requests). Next try in 10 seconds.",
    stopped = "Stopped: no check, scan or sale is running now.",
    scan_paused = "The auction house closed while waiting for the full scan: the wait goes on when you open it again.",
    scan_paused_reading = "The auction house closed during the full scan: it is read again when you open it.",
    scan_resumed = "Waiting again for the full scan sent before.",
    scan_other = "Another addon requested a full scan: Forever Flip reads it too.",
    quote_ready = "Price confirmed. Press Confirm purchase.",
    price_changed = "The price changed. The deal is checked again.",
    quote_expired = "The price offer expired. Press Buy again.",
    mail_stuck = "The game kept refusing an auction mail: taking mail stopped. Take it by hand.",
    requote = "The price offer was about to expire; a new one was asked. Press Confirm when it arrives.",
    nothing_to_fight = "No undercut auction is worth answering now.",
    bought = "Purchase recorded.",
    bought_more = "Bought one lot. The resale price counts on the other cheap lots too: press Buy again.",
    buy_failed = "The auction house reported a purchase failure. The deal is checked again.",
    buy_unknown = "No answer from the auction house. Settle the purchase in the Journal.",
    buy_busy = "The auction house is still answering a search: press Buy again in a moment.",
    buy_recheck = "Another item was searched since this lot was read, and the auction house would not sell it: reading it again. Press Buy once more.",
    buy_no_answer = "No answer to the purchase in 30 seconds (no money spent yet). If the money leaves later it is booked then; check before buying the same lot again.",
    bought_late = "The purchase went through after all: booked now.",
    posted = "Auction created.",
    post_sent = "Posting... waiting for the auction house to confirm.",
    buy_dropped = "The auction house threw the purchase away (too many messages): press Buy again.",
    post_busy = "The auction house is busy: press again in a moment.",
    post_dropped = "The auction house threw the post away (too many messages): press again.",
    post_unconfirmed = "The auction house did not confirm the post: check My auctions, then press again.",
    post_partial_unconfirmed = "Only part of the post was confirmed: check My auctions before retrying.",
    post_unavailable = "Posting unavailable. Try the standard auction window.",
    post_rejected = "Post rejected. Check the price and quantity.",
    bag_changed = "The selected bag slot changed. Select the item again before posting.",
    restricted = "The game does not let addons post, buy or cancel right now (combat, a boss, a keystone or a PvP match). Try again once it ends.",
    post_restricted = 'The auction house reported "That action is currently restricted" while posting. Check your auctions before retrying. Type /ff diag for details.',
    craft_nothing = "Nothing to buy: the plan holds no craft, or the bags already hold its materials.",
    open_merchant = "Open a merchant: Forever Flip's button there sells the junk.",
    not_in_bags = "That item is not in your bags (on auction, in the bank or hidden).",
    materials_bought = "You bought all the missing materials.",
    over_cap = "That is more than the limit you set for this auction on My bids.",
    post_refused = "The auction house refused the post (the game said why). The item is skipped until the auction house is opened again.",
    sold = "Sale recorded.",
    verify_first = "Checking the current price first...",
    no_money = "Not enough money.",
    busy = "Wait for the current action.",
    scan_queued = "The full scan starts as soon as the current check ends.",
    scan_cancelled = "Queued full scan cancelled.",
    rebuilding = "Forever Flip is rebuilding its sales statistics from the kept scans: a full scan waits until it ends.",
    closed = "Open the auction house.",
    cooldown = "A full scan is allowed once per 15 minutes.",
    unavailable = "This game client offers no full scan of the auction house.",
    throttled = "The auction house is busy. Try again in a moment.",
    error = "The game refused the action.",
    values = "Check the quantity and the price.",
    not_number = "A box did not hold a number and kept its old value; the others were saved.",
    confirm = "The game asks for a confirmation: press Post again.",
    cancelled = "Auction cancelled. The item comes back by mail; the deposit is lost.",
    spend_limit = "You reached the spending limit for this visit. See Settings → Limits.",
    no_deal = "No deal to buy right now.",
    review_only = "Review only",
    run_done = "Buy first: nothing left to buy. Sell the items at any merchant (Sell all there).",
    run_checking = "Checking the current price first: press again when it is ready.",
    bought_elsewhere = "A purchase made outside Forever Flip was booked from its mail.",
    older_lot = "An older purchase of this item is still open: mark that one first (sales are booked oldest first).",
}

-- Widgets
local function text(parent, font)
    font = font or "GameFontHighlightSmall"
    if UI.theme then
        font = UI.theme.fontName(font)
    end
    local t = parent:CreateFontString(nil, "OVERLAY", font)
    t:SetJustifyH("LEFT")
    return t
end

-- Widens a button whose label does not fit `width`. The game lets a button's text spill past its
-- frame and never cuts it, so a longer translation ran out of a right-anchored button and off the
-- window (the Ukrainian "Sell gear I can't use" needs about 210 px against 180). The text is
-- measured once the button has a font; without one the label's own length is the fallback.
function UI.fitButton(b, width)
    local function fit()
        if b.resetLabel then
            b:resetLabel() -- measured in the normal font, unclipped
        end
        local fs = b.GetFontString and b:GetFontString()
        local caption = (b.GetText and b:GetText()) or ""
        -- GetStringWidth is clipped to the font string's width once one has been set (the frame
        -- grows, the string does not): the unbounded measure is the one that answers the question.
        local need
        if fs and fs.GetUnboundedStringWidth then
            need = fs:GetUnboundedStringWidth()
        elseif fs and fs.GetStringWidth then
            need = fs:GetStringWidth()
        end
        if not need or need <= 0 then
            need = #caption * 7 -- letterfont: about 7 px a character, one line
        end
        b:SetSize(math.max(width or 0, math.ceil(need) + 20), b.labelHeight or UI.BUTTON_HEIGHT)
        if b.fitLabel then
            b:fitLabel() -- the label in the grown button: back to the normal font if it fits now
        end
    end
    fit()
    -- A label set later (the counts of the merchant buttons) is measured then.
    b.fitWidth = fit
    return b
end

-- A label set after the button was laid out ("Rebuilding sales statistics...", "Post AH-worthy
-- (24)", "Buy (2 clicks)") cannot widen the button without pushing its neighbours, so it ran past
-- the frame. Every later label is measured against the button's own width: one that does not fit
-- takes the small font, and one that still does not fit is cut with "..." and shown whole on hover.
-- The wrapper sits on our own button only; the game's frames are never touched.
local SMALL = { "GameFontNormalSmall", "GameFontHighlightSmall", "GameFontDisableSmall" }
local NORMAL = { "GameFontNormal", "GameFontHighlight", "GameFontDisable" }
function UI.labelWidth(b)
    local fs = b.GetFontString and b:GetFontString()
    local need = fs and fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()
    if not need or need <= 0 then
        need = fs and fs.GetStringWidth and fs:GetStringWidth()
    end
    if not need or need <= 0 then
        need = #((b.GetText and b:GetText()) or "") * 7
    end
    return need, fs
end
local function fonts(b, set)
    local theme = UI.theme
    local function pick(name)
        return _G[theme and theme.fontName(name) or name]
    end
    local normal, highlight, disabled = pick(set[1]), pick(set[2]), pick(set[3])
    if theme and UI.ffButtonFonts then
        -- A themed button keeps the face of its variant; only the size is the label's to change.
        normal, highlight, disabled = UI.ffButtonFonts(b, normal, highlight, disabled)
    end
    if normal and b.SetNormalFontObject then
        b:SetNormalFontObject(normal)
        b:SetHighlightFontObject(highlight or normal)
        b:SetDisabledFontObject(disabled or normal)
    end
end
function UI.keepLabelInside(b)
    -- b.smallLabel: a button that sits among the game's own (the merchant's) keeps the small font.
    b.resetLabel = function(self)
        fonts(self, self.smallLabel and SMALL or NORMAL)
        local fs = self.GetFontString and self:GetFontString()
        if fs and fs.SetWidth then
            fs:SetWidth(0) -- unbounded again, so the measure is the label's own
        end
        self.labelCut = nil
    end
    b.fitLabel = function(self)
        local width = (self.GetWidth and self:GetWidth()) or 0
        if width <= 0 then
            return
        end
        local room = width - 14
        self:resetLabel()
        if UI.labelWidth(self) > room then
            fonts(self, SMALL)
            local need, fs = UI.labelWidth(self)
            if need > room and fs and fs.SetWidth then
                if fs.SetWordWrap then
                    fs:SetWordWrap(false)
                end
                fs:SetWidth(room)
                self.labelCut = (self.GetText and self:GetText()) or ""
            end
        end
        if self.labelCut and not self.labelTip then
            -- The whole label on hover, unless the button already explains itself.
            self.labelTip = true
            self:HookScript("OnEnter", function(own)
                if own.labelCut and not GameTooltip:IsOwned(own) then
                    GameTooltip:SetOwner(own, "ANCHOR_TOP")
                    GameTooltip:SetText(own.labelCut, 1, 1, 1, 1, true)
                    UI.tipShow(GameTooltip)
                end
            end)
            self:HookScript("OnLeave", function(own)
                if GameTooltip:IsOwned(own) then
                    GameTooltip:Hide()
                end
            end)
        end
    end
    local setText = b.SetText
    b.SetText = function(self, value)
        setText(self, value)
        self:fitLabel()
    end
end

local function button(parent, label, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 110, UI.BUTTON_HEIGHT)
    b:SetText(L(label))
    -- A label longer than the width would run out of the button: with a right-anchored button it
    -- ran off the window (the Ukrainian "Sell gear I can't use" is 30 letters against 180 px). The
    -- button takes the wider of the two, so a translation never overflows.
    UI.fitButton(b, width or 110)
    UI.keepLabelInside(b)
    b:SetScript("OnClick", function(self, ...)
        F.Engine.input()
        return F.Log.action("click " .. tostring(self:GetText() or label), onClick, self, ...)
    end)
    return UI.skin("button", b, nil, label)
end

local function editbox(parent, width)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(width or 80, 20)
    e:SetAutoFocus(false)
    e:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    e:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    UI.padBox(e)
    return UI.skin("editbox", e)
end

-- Compact rows keep the full category tree above the scan summary.
local NAV_WIDTH, NAV_HEIGHT, NAV_STEP = 215, 32, 34
local NAV_X, NAV_Y = 0, 0
-- Indent secondary views without shrinking the clickable area too far.
local NAV_INDENT = 10

-- A cell of a table row with a tooltip of its own: it takes the hover only, so a click on it still
-- selects the row under it (EnableMouse took the clicks too, and a row could not be picked through
-- its Best or Note cell). Every tooltip region inside a row goes through here.
function UI.hoverOnly(region)
    if region.EnableMouseMotion then
        region:EnableMouseMotion(true)
    elseif region.EnableMouse then
        region:EnableMouse(true)
    end
    if region.SetMouseClickEnabled then
        region:SetMouseClickEnabled(false)
    end
    if region.SetPropagateMouseClicks then
        region:SetPropagateMouseClicks(true)
    end
end

-- A tooltip line of a label and a value. A double line never wraps, so a long one (a long
-- recommendation, Ukrainian text) widened the tooltip past the screen and every wrapped line with
-- it: past UI.TIP_PAIR_MAX letters it becomes one wrapped line, the value after the label.
UI.TIP_PAIR_MAX = 60
-- Letters as shown: colour codes are not shown, and a coin icon (|T...|t) takes about two.
local function letters(s)
    s = tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  ")
    return select(2, s:gsub("[^\128-\191]", ""))
end
function UI.tipPair(tip, left, right, lr, lg, lb, rr, rg, rb)
    right = right or ""
    if letters(left) + letters(right) <= UI.TIP_PAIR_MAX then
        tip:AddDoubleLine(left, right, lr, lg, lb, rr or 1, rg or 1, rb or 1)
    else
        tip:AddLine(left .. (right ~= "" and ("  " .. UI.C.white .. right .. "|r") or ""), lr, lg, lb, true)
    end
end

-- The tooltip of a frame: a gold title and a white body (no title: the body alone), to the right
-- unless `anchor` says otherwise. Every fixed explanation on a button, a box or a column header
-- goes through here, so they all look alike.
function UI.tip(frame, title, body, anchor)
    frame:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, anchor or "ANCHOR_RIGHT")
            if title then
                GameTooltip:SetText(L(title), 1, 0.82, 0, 1, true)
                GameTooltip:AddLine(L(body), 1, 1, 1, true)
            else
                GameTooltip:SetText(L(body), 1, 1, 1, 1, true)
            end
            UI.tipShow(GameTooltip)
        end
    end)
    frame:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

local function category(parent, label, onClick, sub)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(NAV_WIDTH, NAV_HEIGHT)
    row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
    row.selected = row:CreateTexture(nil, "ARTWORK")
    row.selected:Hide()
    local t = text(row, "GameFontNormalSmall")
    t:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    t:SetJustifyH("LEFT")
    t:SetText(L(label))
    row.label = t
    row.isSub = sub or nil
    UI.theme.nav(row)
    t:SetPoint("LEFT", row, "LEFT", 12, 0)
    row:SetScript("OnClick", function(...)
        F.Log.action("menu " .. tostring(label), onClick, ...)
    end)
    return row
end

local function nativeTexture(frame, kind)
    local field = rawget(frame, kind .. "Texture")
    if type(field) == "table" and field.GetTexture then
        return field
    end
    local get = frame["Get" .. kind .. "Texture"]
    if type(get) == "function" then
        local ok, t = pcall(get, frame)
        if ok and type(t) == "table" then
            return t
        end
    end
end

local function nativeCategoryButton()
    local list = AuctionHouseFrame and rawget(AuctionHouseFrame, "CategoriesList")
    if type(list) ~= "table" then
        return nil, nil
    end
    local box = rawget(list, "ScrollBox")
    local target = type(box) == "table" and rawget(box, "ScrollTarget") or nil
    if not target or not target.GetChildren then
        return nil, list
    end
    for _, child in ipairs({ target:GetChildren() }) do
        if nativeTexture(child, "Normal") then
            return child, list
        end
    end
    return nil, list
end

local function describeTexture(t)
    if not t or not t.GetTexture then
        return "none"
    end
    local parts = {}
    local atlas = t.GetAtlas and t:GetAtlas()
    parts[#parts + 1] = atlas and ("atlas " .. tostring(atlas)) or ("file " .. tostring(t:GetTexture()))
    if t.GetTexCoord then
        local c = { t:GetTexCoord() }
        for i, v in ipairs(c) do
            c[i] = string.format("%.3f", tonumber(v) or 0)
        end
        parts[#parts + 1] = "coords " .. table.concat(c, ",")
    end
    if t.GetDrawLayer then
        local layer, sub = t:GetDrawLayer()
        parts[#parts + 1] = "layer " .. tostring(layer) .. ":" .. tostring(sub)
    end
    if t.GetVertexColor then
        local r, g, b, a = t:GetVertexColor()
        parts[#parts + 1] = string.format(
            "color %.2f,%.2f,%.2f,%.2f",
            tonumber(r) or 1,
            tonumber(g) or 1,
            tonumber(b) or 1,
            tonumber(a) or 1
        )
    end
    if t.GetSize then
        local w, h = t:GetSize()
        parts[#parts + 1] = string.format("size %.0fx%.0f", tonumber(w) or 0, tonumber(h) or 0)
    end
    if t.IsShown then
        parts[#parts + 1] = t:IsShown() and "shown" or "hidden"
    end
    return table.concat(parts, "; ")
end

function UI.lookReport()
    local out = {}
    local native, list = nativeCategoryButton()
    out[#out + 1] = "category list: " .. tostring(list ~= nil) .. ", button: " .. tostring(native ~= nil)
    if list and not native then
        local box = rawget(list, "ScrollBox")
        local target = type(box) == "table" and rawget(box, "ScrollTarget") or nil
        local kinds = {}
        local children = target and target.GetChildren and { target:GetChildren() } or {}
        for _, child in ipairs(children) do
            local keys = {}
            for k, v in pairs(child) do
                if type(k) == "string" and type(v) == "table" then
                    keys[#keys + 1] = k
                end
            end
            kinds[#kinds + 1] = tostring(child.GetObjectType and child:GetObjectType())
                .. "{"
                .. table.concat(keys, ",")
                .. "}"
            if #kinds >= 2 then
                break
            end
        end
        out[#out + 1] = "list elements: " .. table.concat(kinds, " ")
    end
    if native then
        local w, h = native:GetSize()
        out[#out + 1] = string.format(
            "button size %.0fx%.0f, type %s",
            w or 0,
            h or 0,
            tostring(native.GetObjectType and native:GetObjectType())
        )
        out[#out + 1] = "normal: " .. describeTexture(nativeTexture(native, "Normal"))
        out[#out + 1] = "highlight: " .. describeTexture(nativeTexture(native, "Highlight"))
        out[#out + 1] = "selected: " .. describeTexture(nativeTexture(native, "Selected"))
        for i, region in ipairs({ native:GetRegions() }) do
            local kind = region.GetObjectType and region:GetObjectType()
            if kind == "Texture" then
                out[#out + 1] = "region "
                    .. i
                    .. " "
                    .. tostring(region.GetDebugName and region:GetDebugName() or "")
                    .. ": "
                    .. describeTexture(region)
            elseif kind == "FontString" then
                local path, size, flags = region:GetFont()
                local r, g, b = region:GetTextColor()
                out[#out + 1] = string.format(
                    "region %d text '%s': font %s %s %s, color %.2f,%.2f,%.2f",
                    i,
                    tostring(region:GetText()),
                    tostring(path),
                    tostring(size),
                    tostring(flags),
                    tonumber(r) or 1,
                    tonumber(g) or 1,
                    tonumber(b) or 1
                )
            end
        end
    end
    local ours = UI.categories and UI.categories[1]
    if ours then
        local w, h = ours:GetSize()
        out[#out + 1] = string.format("Forever Flip button size %.0fx%.0f", tonumber(w) or 0, tonumber(h) or 0)
        out[#out + 1] = "Forever Flip selection: " .. describeTexture(ours.selected)
    end
    return out
end

-- A placeholder while the client is still loading an item texture. Real item
-- artwork always takes precedence over the bundled category glyphs.
local glyphs = {
    { "tooth", "tooth" },
    { "fang", "tooth" },
    { "cloth", "cloth" },
    { "thread", "cloth" },
    { "dust", "dust" },
    { "oil", "oil" },
    { "stone", "stone" },
    { "magnetite", "stone" },
    { "belt", "belt" },
    { "potion", "potion" },
    { "hide", "hide" },
    { "leather", "hide" },
    { "pelt", "hide" },
    { "bar", "bar" },
    { "gloves", "glove" },
    { "leggings", "glove" },
    { "herb", "herb" },
    { "bloom", "herb" },
    { "thistle", "herb" },
    { "sword", "sword" },
    { "hearthstone", "hearth" },
}
local function icon(id)
    local file = F.Compat.itemIcon(id)
    if not id or file and file ~= 0 and file ~= "" and file ~= 134400 then
        return file
    end
    local name = string.lower(U.itemInfo(id) or "")
    local glyph = "ore"
    for _, pair in ipairs(glyphs) do
        if name:find(pair[1], 1, true) then
            glyph = pair[2]
            break
        end
    end
    return "Interface\\AddOns\\ForeverFlip\\Media\\Codex-goods-" .. glyph
end

-- The last name a row showed, per key. While a quick scan checks its finds the client drops items
-- from its cache and loads them again: their names were "item:12047" for a moment, then came back.
UI.shownNames = {}

-- Names come from the client, in its language: a link or a name saved by an earlier session (the
-- journal, the shopping list, recipes) may be in another one, and showed Russian names on an English
-- client. `stored` is used only while the client has not loaded the item.
local function nameOf(key, link, stored)
    -- A stored link is asked again: the client answers with its own words, the suffix kept.
    if U.linkName(link) and U.linkName(link) ~= "" then
        local _, live = U.itemInfo(link)
        if U.linkName(live) and U.linkName(live) ~= "" then
            UI.shownNames[key] = live
            return live
        end
        UI.shownNames[key] = link
        return link
    end
    local item = U.parseKey(key)
    if item then
        -- A gear name saved with its suffix ("of the Eagle") is kept: the item's own name drops it.
        if stored and item.kind == "gear" then
            return stored
        end
        local name, itemLink = U.itemInfo(item.id)
        local found = itemLink or name
        if found and U.linkName(found) ~= "" then
            UI.shownNames[key] = found
            return found
        end
        -- Not loaded yet (Between houses lists items never seen here): asked for, the next
        -- refresh names it.
        if F.AH.requestItem then
            F.AH.requestItem(item.id)
        end
        return UI.shownNames[key] or stored or ("item:" .. item.id)
    end
    return stored or key
end

-- count: the units a row holds (My items), so its tooltip counts the stack as the bag's does.
local function showTooltip(owner, key, link, count)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    UI.tooltipCount = count
    -- A row without a link is shown by the item's ID, which names no ending: its tooltip priced
    -- "other versions" beside a row priced for one of them. The tooltip keeps the row's key.
    local row = U.parseKey(key)
    local view = rawget(owner, "dealView")
    local deal = view and view.deal or not view and row and F.Deals.get(key)
    UI.rowTip = row and not (deal and deal.anyEnding) and { owner = owner, id = row.id, key = key, view = view } or nil
    local ok, err = pcall(function()
        if link then
            GameTooltip:SetHyperlink(link)
        elseif row then
            GameTooltip:SetItemByID(row.id)
        end
    end)
    UI.tooltipCount = nil
    if not ok then
        error(err, 0)
    end
    UI.tipShow(GameTooltip, true)
end

UI.showTooltip = showTooltip

-- Scrolling replaces the item under the pointer without another OnEnter.
function UI.bindRowItem(row, key, link, count, view)
    local owner = rawget(row, "iconTip") or row
    if
        rawget(row, "key") == key
        and rawget(row, "link") == link
        and rawget(row, "tipCount") == count
        and rawget(owner, "dealView") == view
    then
        return
    end
    row.key, row.link, row.tipCount = key, link, count
    row.dealView, owner.dealView = view, view
    if owner ~= row and GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(row) then
        owner = row
    end
    if GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(owner) then
        if key and row:IsVisible() then
            showTooltip(owner, key, link, count)
        else
            GameTooltip:Hide()
        end
    end
end

-- Room on the right of a table for its scrollbar, as in the game's own lists (26 px).
local SCROLL_WIDTH = 14

-- An 8 px track with rounded ends, a three-part thumb sized to the share of the list shown,
-- and an arrow above and below, 9 px to the right of the rows. The track and arrows always show; the
-- thumb only when the list is longer than the rows. Dragging the thumb, clicking the track (a
-- page) or an arrow (one row) and the mouse wheel scroll. `onScroll(offset)` gets the new first
-- row; `bar.update(offset, total, visible)` places the thumb.
local ARROW_W, ARROW_H, TRACK_GAP, CAP = 13, 9, 15, 5
local function atlas(texture, name)
    if UI.atlasTexture then
        UI.atlasTexture(texture, name)
    elseif texture.SetAtlas then
        texture:SetAtlas(name)
    end
end
local function scrollPart(frame, name, fallback, part)
    local tex = frame:CreateTexture(nil, "ARTWORK")
    if UI.theme then
        UI.theme.scrollPart(tex, name, part)
    else
        atlas(tex, fallback)
    end
    return tex
end
local function threePart(frame, name, prefix)
    local top = scrollPart(frame, name, prefix .. "top", 1)
    top:SetSize(CAP, CAP)
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    local bottom = scrollPart(frame, name, prefix .. "bottom", 3)
    bottom:SetSize(CAP, CAP)
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    local middle = scrollPart(frame, name, prefix .. "middle", 2)
    middle:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, 0)
    middle:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT", 0, 0)
    return { top, middle, bottom }
end
function UI.scrollBar(parent, anchor, height, onScroll, wheel)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(CAP, height)
    bar:SetPoint("TOPLEFT", anchor, "BOTTOMRIGHT", 6, 0)
    local track = CreateFrame("Button", nil, bar)
    local trackHeight
    local function fitTrack(h)
        local compact = h <= 2 * TRACK_GAP
        trackHeight = compact and h or h - 2 * TRACK_GAP
        track:ClearAllPoints()
        track:SetPoint("TOP", bar, "TOP", compact and -14 or 0, compact and 0 or -TRACK_GAP)
        track:SetSize(CAP, trackHeight)
    end
    fitTrack(height)
    threePart(track, "scroll-track", "minimal-scrollbar-track-")
    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(CAP)
    thumb:SetPoint("TOP", track, "TOP", 0, 0)
    local thumbParts = threePart(thumb, "scroll-thumb", "minimal-scrollbar-small-thumb-")
    local function shade(part, value)
        if part.SetVertexColor then
            part:SetVertexColor(value, value, value)
        end
    end
    local state = { offset = 0, total = 0, visible = 1, max = 0, thumb = 0 }
    local function light(on)
        for _, part in ipairs(thumbParts) do
            shade(part, on and 1 or 0.62)
        end
    end
    light(false)
    local function scrollTo(offset)
        offset = math.max(0, math.min(state.max, math.floor(offset + 0.5)))
        if offset ~= state.offset then
            onScroll(offset)
        end
    end
    local function arrow(direction)
        local b = CreateFrame("Button", nil, bar)
        b:SetSize(ARROW_W, ARROW_H)
        b:SetPoint(direction, bar, direction, 0, 0)
        local name = direction == "TOP" and "minimal-scrollbar-arrow-top" or "minimal-scrollbar-arrow-bottom"
        local art = direction == "TOP" and "scroll-up" or "scroll-down"
        local tex = scrollPart(b, art, name)
        tex:SetAllPoints()
        local function paint(variant, value)
            if UI.theme then
                shade(tex, b:IsEnabled() and value or 0.35)
            else
                atlas(tex, name .. variant)
            end
        end
        b.ffArrow = function()
            paint("", 0.82)
        end
        b:SetScript("OnEnter", function()
            paint("-over", 1)
        end)
        b:SetScript("OnLeave", b.ffArrow)
        b:SetScript("OnMouseDown", function()
            paint("-down", 0.6)
        end)
        b:SetScript("OnMouseUp", function()
            paint("-over", 1)
        end)
        b:SetScript("OnClick", function()
            scrollTo(state.offset + (direction == "TOP" and -1 or 1))
        end)
        return b
    end
    bar.back, bar.forward = arrow("TOP"), arrow("BOTTOM")
    -- Dragging: the cursor's travel over the free track maps onto the offsets.
    local function cursorY()
        local _, y = GetCursorPosition()
        local scale = bar.GetEffectiveScale and bar:GetEffectiveScale() or 1
        return (y or 0) / ((scale and scale > 0) and scale or 1)
    end
    thumb:SetScript("OnMouseDown", function()
        state.drag = { y = cursorY(), offset = state.offset }
        light(true)
        thumb:SetScript("OnUpdate", function()
            local free = trackHeight - state.thumb
            if not state.drag or free <= 0 then
                return
            end
            local moved = state.drag.y - cursorY()
            scrollTo(state.drag.offset + moved / free * state.max)
        end)
    end)
    thumb:SetScript("OnMouseUp", function()
        state.drag = nil
        thumb:SetScript("OnUpdate", nil)
        light(false)
    end)
    thumb:SetScript("OnEnter", function()
        light(true)
    end)
    thumb:SetScript("OnLeave", function()
        if not state.drag then
            light(false)
        end
    end)
    -- A click on the track pages toward the click.
    track:SetScript("OnMouseDown", function()
        local top = track.GetTop and track:GetTop()
        if not top then
            return
        end
        local y = cursorY()
        local thumbTop = top - (trackHeight - state.thumb) * (state.max > 0 and state.offset / state.max or 0)
        if y > thumbTop then
            scrollTo(state.offset - state.visible)
        elseif y < thumbTop - state.thumb then
            scrollTo(state.offset + state.visible)
        end
    end)
    for _, f in ipairs({ bar, track, thumb, bar.back, bar.forward }) do
        if f.EnableMouseWheel then
            f:EnableMouseWheel(true)
            f:SetScript("OnMouseWheel", wheel)
        end
    end
    function bar.update(offset, total, visible)
        state.offset, state.total, state.visible = offset, total, visible
        state.max = math.max(0, total - visible)
        bar.back:SetEnabled(offset > 0)
        bar.forward:SetEnabled(offset < state.max)
        bar.back.ffArrow()
        bar.forward.ffArrow()
        -- A text block whose lines all fit has no scrollbar at all, as in the concept; a table keeps
        -- its track.
        if bar.autoHide then
            bar:SetShown(state.max > 0)
        end
        if state.max <= 0 then
            thumb:Hide()
            return
        end
        -- The thumb is at least 23 px, but shorter than the track, so it can move: the text boxes'
        -- 22 px track gets a 16 px thumb (its two 8 px caps) with room left to drag and page.
        state.thumb = math.max(math.min(23, trackHeight - 6), math.floor(trackHeight * visible / total))
        thumb:SetHeight(state.thumb)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -math.floor((trackHeight - state.thumb) * offset / state.max + 0.5))
        thumb:Show()
    end
    -- A list whose window grows (the simple window takes the auction house's height) grows its bar.
    function bar.resize(h)
        bar:SetHeight(h)
        fitTrack(h)
    end
    bar.thumb, bar.track = thumb, track
    return bar
end

function UI.common.wrapText(probe)
    -- Does `s` fit one row? Measured by the game's font once the rows have a width; before that
    -- (and in a client without the measure) about WRAP_CHARS letters a row.
    local WRAP_CHARS = 110
    local function fits(s, width)
        if width and probe.GetUnboundedStringWidth then
            probe:SetText(s)
            local w = probe:GetUnboundedStringWidth()
            if w and w > 0 then
                return w <= width
            end
        end
        local plain = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  ")
        local _, letterCount = plain:gsub("[^\128-\191]", "") -- UTF-8: one count per letter
        return letterCount <= WRAP_CHARS
    end
    -- The colour still open at the end of `s` (its last |c code with no |r after it), or nil.
    local function openColour(s)
        local last, at
        for p, code in s:gmatch("()(|c%x%x%x%x%x%x%x%x)") do
            last, at = code, p
        end
        if last and not s:find("|r", at, true) then
            return last
        end
        return nil
    end
    local cache, cached = {}, 0
    local function wrap(line, width)
        local key = tostring(width) .. "\1" .. line
        if cache[key] then
            return cache[key]
        end
        local out = {}
        if fits(line, width) then
            out[1] = line
        else
            local indent = (line:match("^(%s*)") or "") .. "   "
            local current
            for word in line:gmatch("%S+") do
                if not current then
                    current = (line:match("^(%s*)") or "") .. word
                elseif fits(current .. " " .. word, width) then
                    current = current .. " " .. word
                else
                    local colour = openColour(current)
                    out[#out + 1] = current .. (colour and "|r" or "")
                    current = indent .. (colour or "") .. word
                end
            end
            out[#out + 1] = current or line
        end
        if cached > 300 then
            cache, cached = {}, 0
        end
        cache[key], cached = out, cached + 1
        return out
    end
    return wrap
end

-- A block of text lines that scrolls like the tables: the same scrollbar on the right, the mouse
-- wheel, one line per step. A line wider than the block goes on in the next rows, indented, its
-- colour carried over; hovering shows the whole block. box.set(lines) replaces them and keeps the
-- place when the text stays alike.
-- The rows of a materials hover (UI.scrollText): the dearest first, the rest counted.
UI.MATERIAL_TIP_ROWS = 12
function UI.scrollText(parent, rows, top, bottom, height, spacing, inset)
    local LINE = spacing or 14
    inset = inset or 8
    local box = { offset = 0, lines = {}, rows = rows, shown = "" }
    -- One text line per row: a single string that does not wrap shows only its first line in game.
    box.rowTexts = {}
    for i = 1, rows do
        local t = text(parent, "GameFontHighlightSmall")
        t:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -(top or 6) - (i - 1) * LINE)
        t:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -(8 + SCROLL_WIDTH), -(top or 6) - (i - 1) * LINE)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
        box.rowTexts[i] = t
    end
    -- What the rows show now, as one text (the tests and the hover read it).
    box.text = {
        GetText = function()
            return box.shown
        end,
    }
    local anchor = CreateFrame("Frame", nil, parent)
    anchor:SetSize(1, 1)
    anchor:SetPoint("BOTTOMRIGHT", parent, "TOPRIGHT", -(SCROLL_WIDTH + 4), -(top or 6))
    -- Moves the block's first row to `y` below the parent's top (the rows and the scrollbar with it),
    -- when the line above the block is hidden and its place can be used.
    function box.moveTop(y)
        if box.top == y then
            return
        end
        box.top = y
        for i, t in ipairs(box.rowTexts) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -y - (i - 1) * LINE)
            t:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -(8 + SCROLL_WIDTH), -y - (i - 1) * LINE)
        end
        anchor:ClearAllPoints()
        anchor:SetPoint("BOTTOMRIGHT", parent, "TOPRIGHT", -(SCROLL_WIDTH + 4), -y)
    end
    box.top = top or 6
    local probe = box.rowTexts[1]
    local wrap = UI.common.wrapText(probe)
    local function rowsOf(lines)
        local width = probe.GetWidth and probe:GetWidth() or 0
        width = width > 0 and width or nil
        local out = {}
        if box.wrapRows then
            return box.wrapRows(lines, wrap, width)
        end
        for _, line in ipairs(lines) do
            for _, piece in ipairs(wrap(line, width)) do
                out[#out + 1] = piece
            end
        end
        return out
    end
    local function render()
        local shown = {}
        for i = 1, rows do
            local line = box.wrapped[box.offset + i]
            -- A structured row may use separate value and note columns.
            -- Wrapped text and the full hover text retain the same source.
            local label = box.formatRow and box.formatRow(i, line, box.offset + i)
            box.rowTexts[i]:SetText(label or line or "")
            shown[#shown + 1] = line
        end
        box.shown = table.concat(shown, "\n")
        box.bar.update(box.offset, #box.wrapped, rows)
    end
    local function scrollTo(offset)
        box.offset = math.max(0, math.min(math.max(0, #box.wrapped - rows), offset))
        render()
    end
    box.wrapped = {}
    local function wheel(_, delta)
        scrollTo(box.offset - (delta or 0))
    end
    local scrollHeight = height or math.max(ARROW_H * 2 + TRACK_GAP * 2, rows * LINE - (bottom or 0))
    box.bar = UI.scrollBar(parent, anchor, scrollHeight, scrollTo, wheel)
    box.bar.autoHide = true
    if parent.EnableMouseWheel then
        parent:EnableMouseWheel(true)
        parent:SetScript("OnMouseWheel", wheel)
    end
    if parent.EnableMouse then
        parent:EnableMouse(true)
    end
    local hoverText
    local function hideDetail()
        if hoverText and GameTooltip and GameTooltip:IsOwned(parent) then
            GameTooltip:Hide()
        end
        hoverText = nil
    end
    local function showDetail()
        if not GameTooltip or #box.wrapped <= rows then
            hideDetail()
            return
        end
        local value = table.concat(box.lines, "\n")
        if hoverText ~= value or not GameTooltip:IsOwned(parent) or not GameTooltip:IsShown() then
            GameTooltip:SetOwner(parent, "ANCHOR_TOP")
            local materials = box.lines.materials
            if materials then
                -- A list of materials reads as one row each, name and cost, the most expensive
                -- first: printed whole, a levelling plan of 30 materials ran down the screen.
                GameTooltip:SetText(L("Materials to buy"), 1, 0.82, 0)
                local materialsByCost = {}
                for i, line in ipairs(box.lines) do
                    if materials[i] then
                        materialsByCost[#materialsByCost + 1] = materials[i]
                    elseif i > 1 then
                        GameTooltip:AddLine(line, 1, 1, 1, true)
                    end
                end
                table.sort(materialsByCost, function(a, b)
                    return (a.value or 0) > (b.value or 0)
                end)
                for i = 1, math.min(UI.MATERIAL_TIP_ROWS, #materialsByCost) do
                    UI.tipPair(
                        GameTooltip,
                        materialsByCost[i].label,
                        materialsByCost[i].price or materialsByCost[i].cost,
                        1,
                        1,
                        1,
                        1,
                        1,
                        1
                    )
                end
                if #materialsByCost > UI.MATERIAL_TIP_ROWS then
                    GameTooltip:AddLine(
                        string.format(L("and %d more"), #materialsByCost - UI.MATERIAL_TIP_ROWS),
                        0.7,
                        0.7,
                        0.7
                    )
                end
            else
                GameTooltip:SetText(value, 1, 1, 1, 1, true)
            end
            UI.tipShow(GameTooltip)
            hoverText = value
        end
    end
    parent:SetScript("OnEnter", showDetail)
    parent:SetScript("OnLeave", hideDetail)
    -- `key` names the subject (the selected auction): another subject starts at the top, the
    -- same one keeps its place while its numbers change.
    function box.set(lines, key)
        key = key or lines[1] or ""
        if key ~= box.key then
            box.key, box.offset = key, 0
        end
        box.lines = lines
        box.wrapped = rowsOf(lines)
        scrollTo(box.offset)
        if hoverText and GameTooltip and GameTooltip:IsOwned(parent) and GameTooltip:IsShown() then
            showDetail()
        end
    end
    function box.full()
        return table.concat(box.lines, "\n")
    end
    return box
end

-- A results table: header buttons and rows. `columns` = { {label, width, align}, ... }; the first
-- column is the item (icon and name) and takes the remaining width.
-- `size` (optional): { row = the row's height, head = the header's } where a page follows the model's
-- larger table (Deals: 35 and 31, the model's 43 and 38 at 0.82).
function UI.listName(value)
    -- Only recolour the visible label. Tooltips keep the original link.
    return (value:gsub("|cff1eff00", "|cff76c74d"):gsub("|cff00ff00", "|cff76c74d"))
end

function UI.common.tableColumns(t, header, columns, onSort, size, headingRight)
    local metrics = size and UI.theme and UI.theme.metrics.table
    if not onSort then
        -- Built-in sorting: a header click sorts by that column, a second click reverses it. Names
        -- start A to Z, numbers start with the largest.
        onSort = function(index)
            if t.sortIndex == index then
                t.descending = not t.descending
            else
                t.sortIndex, t.descending = index, index ~= 1
            end
            UI.refresh()
        end
    end
    -- A column's fourth field (optional) explains it in a tooltip over its header.
    local function headerCell(label, width, align, index, tip, padding)
        local h = CreateFrame("Button", nil, header, "AuctionHouseTableHeaderStringTemplate")
        if tip then
            UI.tip(h, label, tip, "ANCHOR_TOP")
        end
        h:SetHeight(size and size.head or 20)
        if width then
            h:SetWidth(width)
        end
        h.columnWidth = width
        h:SetText(L(label))
        local fs = h.GetFontString and h:GetFontString()
        if fs then
            fs:ClearAllPoints()
            -- The sort arrow takes the right 11 px; narrow columns (Qty, Sure) keep their names
            -- whole with the rest (the padding was 6 and 16, and "Qty" became "...").
            -- A left-aligned name stands in from its column's edge, over the text of the rows under
            -- it, as in the concept (the item names after their icons, Status after its gap).
            local inset = not UI.classic
                    and align == "LEFT"
                    and (index == 1 and (metrics and metrics.pad - 3 or 6) or padding or UI.LEFT_CELL_INSET)
                or 2
            fs:SetPoint("LEFT", h, "LEFT", inset, size and 1 or 0)
            -- Allow the sort arrow a gap on wide columns. Keep the compact inset for long translations.
            local measure = fs.GetUnboundedStringWidth or fs.GetStringWidth
            local labelWidth = measure and (measure(fs) or 0)
            local pad = width and size and align ~= "LEFT" and labelWidth and labelWidth + 19 <= width and 17 or 11
            -- Generic page tables only reserve the arrow on the selected
            -- sort key. Deals columns always have an arrow slot.
            if size and size == UI.PAGE_SIZE and align ~= "LEFT" then
                h.sortInset = pad
                pad = -headingRight(index)
            end
            fs:SetPoint("RIGHT", h, "RIGHT", -pad, size and 1 or 0)
            fs:SetJustifyH(align or "RIGHT")
            fs:SetWordWrap(false)
            -- A name that still does not fit (a long translation) is cut with "...": the header
            -- then names its column in full when hovered.
            local room = width and width - pad - inset
            if not tip and room and labelWidth and labelWidth > room then
                UI.tip(h, nil, label, "ANCHOR_TOP")
            end
        end
        -- The template's native handler expects a Blizzard owner; use our view instead.
        h:SetScript("OnClick", onSort and function()
            F.Log.action("sort " .. tostring(label), onSort, index)
        end or nil)
        h:SetEnabled(onSort ~= nil)
        if UI.theme then
            -- One continuous header fill already spans these cells.
            UI.theme.header(h, metrics ~= nil)
        end
        h.Arrow:ClearAllPoints()
        h.Arrow:SetPoint("RIGHT", h, "RIGHT", -3, 0)
        h.Arrow:SetSize(8, 8)
        if UI.theme then
            UI.theme.asset(h.Arrow, "scroll-down")
        end
        h.Arrow:Hide()
        t.headers[index] = h
        return h
    end
    -- Right-aligned fixed columns, laid out from the right edge.
    local cells, x = {}, 0
    for i = #columns, 2, -1 do
        local c = columns[i]
        local h = headerCell(c[1], c[2], c[3], i, c[4], c.inset)
        h:SetPoint("TOPRIGHT", header, "TOPRIGHT", -x, 0)
        cells[i] = { x = x, width = c[2], align = c[3], inset = c.inset or UI.LEFT_CELL_INSET }
        x = x + c[2]
    end
    local first = headerCell(columns[1][1], nil, "LEFT", 1, columns[1][4])
    first:SetPoint("TOPLEFT", header, "TOPLEFT", 0, 0)
    first:SetPoint("TOPRIGHT", header, "TOPRIGHT", -x, 0)
    return cells, x, first
end

function UI.common.tableScroll(t, parent, header, rows, height)
    t.offset, t.size = 0, rows
    local function setOffset(offset)
        if offset == t.offset then
            return
        end
        t.offset = offset
        if not (t.redraw and t.redraw(t)) then
            UI.refresh()
        end
    end
    function t.scroll(steps)
        local offset = math.max(0, (t.offset or 0) + steps * 3)
        if t.total then
            offset = math.min(offset, math.max(0, t.total - t.size))
        end
        if UI.classic then
            t.offset = offset
            UI.refresh()
        else
            setOffset(offset)
        end
    end
    local function wheel(_, delta)
        t.scroll(-delta)
    end
    if header.EnableMouseWheel then
        header:EnableMouseWheel(true)
        header:SetScript("OnMouseWheel", wheel)
    end
    t.wheel = wheel
    local bar = UI.scrollBar(parent, header, rows * height, setOffset, wheel)
    t.bar = bar
    if not UI.classic then
        bar.autoHide = true
    end
    UI.padList(t)
    -- A sorted copy of `list` by the chosen column. `value(entry, column)` returns a number, a
    -- string or nil; nil sorts last in both directions, equal values keep the list's order.
    function t.sort(list, value)
        local index = t.sortIndex
        t.setSort(index, t.descending)
        local batch = F.Deals.batch
        local order = batch and batch.active and batch.tableOrder
        if order and order.view == t and index == order.index and t.descending == order.descending then
            t.sorted = UI.batchRows(list, order.rank, batch.scope)
            return t.window(t.sorted)
        end
        local out = {}
        for i, e in ipairs(list) do
            out[i] = e
        end
        t.sorted = out -- the whole list as shown, for the bulk buttons (UI.order)
        if not index then
            return t.window(out)
        end
        local keys, positions = {}, {}
        for i, e in ipairs(out) do
            local v = value(e, index)
            if type(v) == "string" then
                -- An item link sorts by the name it shows, not by its "|Hitem:<id>:..." text.
                local shown = U.linkName(v)
                if shown and shown ~= "" then
                    v = shown
                end
                v = string.lower(v:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
            end
            keys[e], positions[e] = v, i
        end
        table.sort(out, function(a, b)
            local va, vb = keys[a], keys[b]
            if va == nil or vb == nil or type(va) ~= type(vb) or va == vb then
                if (va == nil) ~= (vb == nil) then
                    return vb == nil
                end
                return positions[a] < positions[b]
            end
            if t.descending then
                return va > vb
            end
            return va < vb
        end)
        return t.window(out)
    end
    return bar
end

function UI.common.visibleRows(t, list, title)
    local total, first, bar = #list, t.headers[1], t.bar
    local label = L(title)
    if total <= t.size then
        t.offset = 0
        first:SetText(label)
        bar.update(0, total, t.size)
        return list
    end
    t.offset = math.max(0, math.min(t.offset or 0, total - t.size))
    bar.update(t.offset, total, t.size)
    if UI.classic then
        label = string.format("%s " .. UI.C.dim .. "(%d-%d / %d)|r", label, t.offset + 1, t.offset + t.size, total)
    end
    first:SetText(label)
    local out = {}
    for i = 1, t.size do
        out[i] = list[t.offset + i]
    end
    return out
end

function UI.common.tableVisibility(t, header)
    -- Two tables share one page (the Deals page swaps its columns for the vendor filter): the one
    -- not in use hides every region of its own, header, rows, scrollbar and empty text included.
    t.frame = header
    function t.show(shown)
        header:SetShown(shown)
        for _, r in ipairs(t.rows) do
            r:SetShown(shown and r.key ~= nil)
        end
        if not shown then
            t.empty:Hide()
        end
        t.bar:SetShown(shown and (UI.classic or (t.total or 0) > t.size))
    end
end

-- The button stops before the scrollbar. Its artwork reaches the one-pixel
-- table border on both sides without taking clicks from the scrollbar.
function UI.common.rowWash(texture, row, gutter)
    texture:SetPoint("TOPLEFT", row, "TOPLEFT", -3, 0)
    texture:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", gutter + 3, 0)
end

local function tableRows(t, parent, header, columns, rows, onClick, size, cells, alignName, alignCell, cellRight)
    local metrics = size and UI.theme and UI.theme.metrics.table
    local ROW = t.rowHeight
    for i = 1, rows do
        local r = CreateFrame("Button", nil, parent)
        r:SetHeight(ROW)
        r:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -(i - 1) * ROW)
        r:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, -(i - 1) * ROW)
        if i % 2 == 0 then
            r.stripe = r:CreateTexture(nil, "BACKGROUND")
            UI.atlasTexture(r.stripe, "auctionhouse-rowstripe-1")
            UI.common.rowWash(r.stripe, r, SCROLL_WIDTH)
        end
        if metrics then
            local rule = UI.theme.rect(r, "BACKGROUND", 2, UI.theme.rgb.line, 0.55)
            r.rule = rule
            rule:SetHeight(1)
            -- The collapsed rule straddles the row boundary. Bias just
            -- past half a unit so the two edges never round to one pixel
            -- on the quarter-unit pitch of the normal and compact rows.
            rule:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", -3, -0.55)
            rule:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", SCROLL_WIDTH + 3, -0.55)
        end
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        UI.atlasTexture(hl, "auctionhouse-ui-row-highlight")
        hl:SetBlendMode("ADD")
        r.hl = hl
        r.selected = r:CreateTexture(nil, "ARTWORK")
        UI.atlasTexture(r.selected, "auctionhouse-ui-row-select")
        UI.common.rowWash(hl, r, SCROLL_WIDTH)
        UI.common.rowWash(r.selected, r, SCROLL_WIDTH)
        r.selected:SetBlendMode("ADD")
        r.selected:Hide()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        local iconSize = metrics and ROW == metrics.row and (metrics.icon - 2 * metrics.rim)
            or (size and math.floor(ROW * 0.75) or ROW - 2)
        r.icon:SetSize(iconSize, iconSize)
        r.icon:SetPoint("LEFT", r, "LEFT", metrics and metrics.pad + metrics.rim - 3 or 7, 0)
        if UI.theme then
            r.rim = UI.theme.itemRim(r, r.icon, false, metrics and ROW == metrics.row)
        end
        r.name = text(r, "GameFontHighlight")
        if UI.theme and UI.theme.tableFont then
            r.name:SetFontObject(UI.theme.tableFont())
        end
        local setName = r.name.SetText
        r.name.SetText = function(self, value)
            if type(value) == "string" then
                value = value:gsub("|h%[(.-)%]|h", "|h%1|h")
                value = UI.listName(value)
            end
            return setName(self, value)
        end
        alignName(r)
        r.name:SetWordWrap(false)
        r.cols = {}
        for n = 2, #columns do
            local c = text(r, "GameFontHighlight")
            if UI.theme and UI.theme.numericFont then
                c:SetFontObject(UI.theme.numericFont())
            end
            c.ffRight = cellRight(n, cells[n].x, cells[n].align)
            alignCell(r, c)
            c:SetWidth(cells[n].width - (cells[n].align == "LEFT" and cells[n].inset + 6 or 10))
            c:SetJustifyH(cells[n].align or "RIGHT")
            c:SetWordWrap(false)
            c.ffWidth = cells[n].width - (cells[n].align == "LEFT" and cells[n].inset + 6 or 10)
            r.cols[n - 1] = c
        end
        if r.RegisterForClicks then
            r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        end
        if r.EnableMouseWheel then
            r:EnableMouseWheel(true)
            r:SetScript("OnMouseWheel", t.wheel)
        end
        local function clicked(self, mouse)
            F.Engine.input()
            local key = self.key -- clearing a range may refresh and rebind the row
            if IsModifiedClick and IsModifiedClick("CHATLINK") then
                local item = self.key and U.parseKey(self.key)
                local itemLink = self.link or (item and select(2, U.itemInfo(item.id)))
                if itemLink and F.Compat.insertLink(itemLink) then
                    return -- Shift-click: the item's link into the chat line
                end
            end
            if t.measure and mouse ~= "RightButton" and UI.rangeClick(t, i) then
                return
            end
            if mouse == "RightButton" and t.rightClick and t.rightClick(self) then
                return
            end
            if F.historyClick(self, mouse) then
                return
            end
            onClick(self, key)
        end
        r:SetScript("OnClick", function(self, mouse)
            local what = F.Log.dev() and ("row " .. tostring(self.key or self.name:GetText()) .. " " .. tostring(mouse))
                or "row"
            F.Log.action(what, clicked, self, mouse)
        end)
        -- Hovering a row shows the item with Forever Flip's own block, which already says the price,
        -- profit, Est./day and Sure: the row's columns are not repeated under it (they were seven
        -- extra lines: Qty, Buy at, Sells at, Profit, Est./day, Sure, Status). A row without an item
        -- lists its columns in full, so text cut short in a narrow column can still be read.
        r:SetScript("OnEnter", function(self)
            if not GameTooltip then
                return
            end
            -- A table with a tooltip of its own for its rows (Crafting: UI.craftTooltip).
            if t.rowTooltip and t.rowTooltip(self) then
                return
            end
            if self.key then
                showTooltip(self, self.key, self.link, t == UI.sellTable and self.item and self.item.count or nil)
                return
            end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.name:GetText() or "", 1, 1, 1)
            GameTooltip:AddLine(" ")
            for n = 2, #columns do
                local value = self.cols[n - 1]:GetText()
                if value and value ~= "" then
                    UI.tipPair(GameTooltip, L(columns[n][1]), value, 1, 0.82, 0)
                end
            end
            UI.tipShow(GameTooltip)
        end)
        r:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        if size and size.iconTip then
            local hotspot = CreateFrame("Button", nil, r)
            r.iconTip = hotspot
            hotspot:SetAllPoints(r.icon)
            hotspot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            hotspot:SetScript("OnEnter", function()
                if r.key then
                    showTooltip(hotspot, r.key, r.link, rawget(r, "tipCount"))
                end
            end)
            hotspot:SetScript("OnLeave", function()
                if GameTooltip then
                    GameTooltip:Hide()
                end
            end)
            hotspot:SetScript("OnClick", function(_, mouse)
                clicked(r, mouse)
            end)
            hotspot:EnableMouseWheel(true)
            hotspot:SetScript("OnMouseWheel", t.wheel)
            r:SetScript("OnEnter", nil)
        end
        r:Hide()
        t.rows[i] = r
    end
end

local function table_(parent, columns, rows, onClick, onSort, size)
    local ROW = size and size.row or DEFAULT_ROW
    local normalHeight = ROW
    local HEAD = size and size.head or 20
    local topInset = size and size.top or (size == UI.PAGE_SIZE and 1 or 4)
    local t = { rows = {}, headers = {}, rowHeight = ROW }
    if size and UI.theme and not rawget(parent, "ffBg") then
        UI.theme.panel(parent, UI.theme.rgb.panel, UI.theme.rgb.line)
    end
    local header = CreateFrame("Frame", nil, parent)
    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -topInset)
    -- Room on the right for the scrollbar.
    header:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4 - SCROLL_WIDTH, -topInset)
    header:SetHeight(HEAD)
    local metrics = size and UI.theme and UI.theme.metrics.table
    local textLift = size and 1 or 0
    if metrics then
        -- Paint through the scrollbar gutter without changing any hit targets.
        local band = UI.theme.rect(header, "BACKGROUND", -7, UI.theme.rgb.head)
        band:SetPoint("TOPLEFT", header, "TOPLEFT", -3, 0)
        band:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", SCROLL_WIDTH + 3, 0)
        local function divider(depth, opacity)
            local line = UI.theme.rect(header, "BACKGROUND", -6, UI.theme.rgb.line, opacity)
            line:SetHeight(1)
            line:SetPoint("TOPLEFT", header, "BOTTOMLEFT", -3, -depth)
            line:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", SCROLL_WIDTH + 3, -depth)
            return line
        end
        t.headerRule = divider(0, 0.74)
        -- 50 CSS px on either side of one 1.6-em line of text.
        t.emptyRule = divider((100 + 15.5 * 1.6) * 1180 / 1440, 0.4)
        t.emptyRule:Hide()
    end
    -- Page column spans include the padding between two numeric cells.
    -- Reserve the scrollbar gutter only at the end of the row. The tracked
    -- capitals have a little more trailing space than the figures below.
    local last = #columns
    local endRight = -6
    local function headingRight(index, empty)
        if index < last then
            return -1.5
        end
        if empty then
            return SCROLL_WIDTH + 3 - metrics.pad + 2.5
        end
        return endRight > 0 and endRight + 2.5 or endRight
    end
    local function cellRight(n, offset, align)
        if n == last then
            return endRight
        end
        return -offset - (size == UI.PAGE_SIZE and align ~= "LEFT" and 3 or 6)
    end
    local cells, x, first = UI.common.tableColumns(t, header, columns, onSort, size, headingRight)
    local bar = UI.common.tableScroll(t, parent, header, rows, ROW)
    -- An empty table has no item cells to determine its column widths.
    -- Distribute the space in proportion to the header text and padding,
    -- using the same fixed advance as the monospaced heading. Restore the
    -- data layout as soon as the first row appears. Explicit layouts (the
    -- Journal's optional fee column, for example) retain priority.
    local emptyWidths, emptySpan
    local function fitEmpty(empty)
        if not metrics or #columns < 2 or (t.activeWidths and t.activeWidths ~= emptyWidths) then
            return
        end
        local span = empty and tonumber((header:GetWidth()))
        if not span or span < 700 then
            if emptyWidths and t.activeWidths == emptyWidths then
                t.columnWidths(nil)
            end
            return
        end
        if span ~= emptySpan then
            local total, weights = 0, {}
            local arrow = size.iconTip and 12.29 or 0
            for i, col in ipairs(columns) do
                local heading = L(col[1]):gsub("[\128-\191]", "")
                -- Columns used only by populated Lua rows do not need a
                -- placeholder in the empty market view.
                weights[i] = col.dataOnly and 0 or #heading * 6.5 + 2 * metrics.pad + arrow
                total = total + weights[i]
            end
            local gutter = size.iconTip and 11.9 or 8.6
            for i = 2, #columns do
                weights[i] = weights[i] * (span + 20) / total
            end
            weights[#columns] = weights[#columns] - gutter
            emptyWidths, emptySpan = weights, span
        end
        t.columnWidths(emptyWidths)
    end
    local function alignName(row)
        local lift = textLift - (rawget(row, "baseline") or 0)
        local gap = metrics and metrics.gap + metrics.rim or 7
        row.name:SetPoint("LEFT", row.icon, "RIGHT", gap, lift + (rawget(row, "iconShift") or 0))
        row.name:SetPoint("RIGHT", row, "RIGHT", -x - 4, lift)
    end
    local function alignCell(row, cell)
        local place = rawget(cell, "placeInColumn")
        if place then
            place()
        else
            local lift = rawget(cell, "columnLift") or textLift
            cell:SetPoint("RIGHT", row, "RIGHT", cell.ffRight, lift - (rawget(row, "baseline") or 0))
        end
    end
    -- Project the dividers only after the parent has been laid out. Lists
    -- outside the expert window retain their normal one-pixel rules.
    local ruleOrigin, ruleHeight, ruleCount, ruleLimit, ruleJoined
    local emptyOrigin, emptyLines = nil, 1
    local function emptyDivider()
        if not emptyOrigin then
            return
        end
        local depth = emptyOrigin - ruleOrigin + (101 + 15.5 * 1.6 * emptyLines) * 787 / 960
        UI.theme.tableRule(t.emptyRule, header, ruleOrigin, depth, 3, SCROLL_WIDTH, ruleLimit)
    end
    local function layoutRules(count, available, gap, footerHeight, joined)
        local win = UI.win and UI.win.frame
        if not metrics or normalHeight ~= metrics.row or not win or not win.GetTop or not header.GetBottom then
            return
        end
        local top, bottom = UI.theme.windowTop(header), header:GetBottom()
        if not top or not bottom or top <= bottom then
            return
        end
        local origin = top - bottom
        local limit = available and origin + available
        if available and topInset == 1 and rawget(parent, "ffCard") then
            UI.theme.cardRules(
                header,
                parent,
                true,
                nil,
                gap,
                not joined and footerHeight == 0 and available - count * ROW < 3
            )
        end
        if
            ruleOrigin == origin
            and ruleHeight == ROW
            and ruleCount == count
            and ruleLimit == limit
            and ruleJoined == joined
        then
            return
        end
        ruleOrigin, ruleHeight, ruleCount, ruleLimit = origin, ROW, count, limit
        ruleJoined = joined
        local place = UI.theme.tableRule
        place(t.headerRule, header, origin, 0, 0, SCROLL_WIDTH)
        -- Regular page cards start on the design grid. Snap their top
        -- edge before adding the border and the 38 px header. The KPI
        -- stack above strategy lists leaves a fractional origin instead.
        local scale = 787 / 960
        local emptyStart = origin
        if size == UI.PAGE_SIZE and not rawget(parent, "hintGap") then
            emptyStart = (math.floor((origin - HEAD - topInset) / scale + 0.5) + 1 + 38) * scale
        end
        -- Headers snap to the logical grid. Carry the remaining fraction
        -- into the text baseline, without moving icons or the coin columns.
        local lift = 1 + (size.iconTip and 0.25 or math.max(0, origin - emptyStart))
        if textLift ~= lift then
            textLift = lift
            for _, row in ipairs(t.rows) do
                alignName(row)
                for _, cell in ipairs(row.cols) do
                    alignCell(row, cell)
                end
            end
        end
        emptyOrigin = emptyStart
        emptyDivider()
        -- Avoid accumulating the rounded logical height across a tall list.
        -- Hit targets keep the native row height, including compact mode.
        local pitch = ROW == metrics.row and 43 * 787 / 960 or ROW
        -- Snap the icon centre once. Rounding the panel, header and half
        -- row separately can move the rim a whole pixel on stacked cards.
        local firstCenter = math.floor((origin + ROW / 2) / scale + 0.5) * scale
        local edge
        for i = 1, count do
            local row = t.rows[i]
            local center = origin + (i - 0.5) * ROW
            if ROW == metrics.row and not (joined and i == count) then
                UI.theme.positionItemRim(
                    row.rim,
                    row.icon,
                    center,
                    firstCenter + (i - 1) * pitch,
                    metrics.icon - 2 * metrics.rim
                )
            else
                UI.theme.positionItemRim(
                    row.rim,
                    row.icon,
                    0,
                    0,
                    ROW == metrics.row and metrics.icon - 2 * metrics.rim or math.floor(ROW * 0.75)
                )
            end
            local stripe = rawget(row, "stripe")
            if stripe then
                -- Leave the preceding row's filtered edge clear.
                stripe:SetPoint("TOPLEFT", header, "BOTTOMLEFT", -3, -edge)
            end
            -- When the last row meets the border, the card supplies its divider.
            local border = joined and i == count
            row.rule:SetShown(not border)
            if not border then
                local style = stripe and 2 or (i == count and 3 or 1)
                edge = place(row.rule, header, origin, pitch * i, style, SCROLL_WIDTH, limit)
            end
        end
    end
    -- Right-aligned figures use the normal card inset while the entire
    -- list fits. Reclaim that space for the scrollbar on overflow.
    local function fitGutter(total)
        if size ~= UI.PAGE_SIZE or last < 2 or cells[last].align == "LEFT" then
            return
        end
        local right = total > 0 and total <= t.size and SCROLL_WIDTH + 3 - metrics.pad or -6
        if right == endRight then
            return
        end
        endRight = right
        local h = t.headers[last]
        if not h.sorted and total > 0 then
            h:GetFontString():SetPoint("RIGHT", h, "RIGHT", headingRight(last), 1)
        end
        for _, r in ipairs(t.rows) do
            local cell = r.cols[last - 1]
            if not rawget(cell, "placeInColumn") then
                cell.ffRight = right
                alignCell(r, cell)
            end
        end
    end
    local shortRow, shortBy
    local function fitTail(row, trim)
        -- Keep the text on the same baseline as other full-height rows.
        -- The taller item rim needs a little more clearance at the bottom.
        row:SetHeight(ROW - trim)
        row.baseline = trim / 2
        local iconSize = ROW == metrics.row and metrics.icon or math.floor(ROW * 0.75) + 2 * metrics.rim
        local shift = math.min(row.baseline, math.max(0, (ROW - trim - iconSize) / 2 - 0.5))
        row.icon:SetPoint("LEFT", row, "LEFT", metrics.pad + metrics.rim - 3, -shift)
        row.iconShift = shift
        alignName(row)
        for _, cell in ipairs(row.cols) do
            alignCell(row, cell)
        end
    end
    -- The part of a sorted list the rows show, from the scroll offset; the first header counts.
    function t.window(list)
        local compact = F.db and F.db.settings.compactRows
        local height = compact and normalHeight >= 28 and normalHeight - 5 or normalHeight
        if ROW ~= height then
            if shortRow then
                fitTail(shortRow, 0)
            end
            ROW, t.rowHeight = height, height
            for i, row in ipairs(t.rows) do
                row:SetHeight(ROW)
                row:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -(i - 1) * ROW)
                row:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, -(i - 1) * ROW)
                local side = metrics and ROW == metrics.row and (metrics.icon - 2 * metrics.rim)
                    or math.floor(ROW * 0.75)
                row.icon:SetSize(side, side)
                if metrics and normalHeight == metrics.row then
                    -- Header geometry may be unavailable on a hidden page.
                    UI.theme.positionItemRim(row.rim, row.icon, 0, 0, side)
                end
            end
            ruleHeight = nil
            shortRow, shortBy = nil, nil
            bar.resize(t.size * ROW)
        end
        -- No more rows than the card has room for: the By item page's lists ran past its card and
        -- out of the window. The rows past it stay empty (and hidden by the page's fill).
        local footerHeight = rawget(parent, "footerHeight") or 0
        local room = tonumber((parent:GetHeight()))
        if footerHeight > 0 and parent.GetTop and parent.GetBottom then
            -- Opening the market panel moves the top anchor. On the first
            -- refresh GetHeight can still describe the unexpanded list.
            local top, bottom = parent:GetTop(), parent:GetBottom()
            if top and bottom and top > bottom then
                room = top - bottom
            end
        end
        local available, gap, trim
        if room and room > 0 then
            -- A footer sharing the table card has its own controls and scroll area.
            available = room - HEAD - topInset * 2 - footerHeight
            local fit = math.max(1, math.min(rows, math.floor(available / ROW)))
            if fit ~= t.size then
                t.size = fit
                bar.resize(fit * ROW)
            end
            -- Take a tight hint gap out of the last row's padding only.
            -- Keep the whole icon, rim and at least 1.5 units on each side.
            local inset = rawget(parent, "hintGap")
            if inset and rawget(parent, "cardInset") then
                local slack = available - math.min(fit, #list) * ROW
                if metrics and #list >= fit and slack >= 0 and slack < inset then
                    local iconSize = ROW == metrics.row and metrics.icon or math.floor(ROW * 0.75) + 2 * metrics.rim
                    trim = math.min(inset - slack, ROW - iconSize - 3)
                    if trim <= 0 then
                        trim = nil
                    end
                end
                gap = math.max(0, math.min(inset, slack + (trim or 0)))
                parent.cardInset(gap)
                available = available - gap
            end
        end
        local tail = trim and t.rows[t.size]
        if shortRow ~= tail or shortBy ~= trim then
            if shortRow and shortRow ~= tail then
                fitTail(shortRow, 0)
            end
            if tail then
                fitTail(tail, trim)
            end
            bar.resize(t.size * ROW - (trim or 0))
            shortRow, shortBy = tail, trim
        end
        local total = #list
        t.total = total
        if t.emptyRule then
            t.emptyRule:SetShown(total == 0 and room and room >= HEAD + topInset + 104 or false)
            layoutRules(math.min(total, t.size), available, gap, footerHeight, trim ~= nil)
        end
        fitEmpty(total == 0)
        fitGutter(total)
        return UI.common.visibleRows(t, list, columns[1][1])
    end
    function t.setSort(index, descending)
        for i, h in ipairs(t.headers) do
            local inset = rawget(h, "sortInset")
            if inset and h.sorted ~= (i == index) then
                h.sorted = i == index
                local right = headingRight(i, emptyWidths and t.activeWidths == emptyWidths)
                h:GetFontString():SetPoint("RIGHT", h, "RIGHT", h.sorted and -inset or right, 1)
            end
            if i == index then
                h.Arrow:Show()
            else
                h.Arrow:Hide()
            end
            if UI.theme then
                -- A cell of the icon sheet cannot be flipped by its corners: each way has its icon.
                UI.theme.asset(h.Arrow, descending and "chevron-down" or "chevron-up")
            else
                h.Arrow:SetTexCoord(0, 1, descending and 0 or 1, descending and 1 or 0)
            end
        end
    end
    tableRows(t, parent, header, columns, rows, onClick, size, cells, alignName, alignCell, cellRight)
    -- Optional columns can collapse when a whole result set has no data
    -- for them. Re-anchor the same widgets so sorting, tooltips and row
    -- actions always address the original column index.
    function t.columnWidths(widths)
        if t.activeWidths == widths then
            return
        end
        t.activeWidths = widths
        local right = 0
        for n = #columns, 2, -1 do
            local spec, h = cells[n], t.headers[n]
            -- Hidden controls retain their natural size and only stop
            -- contributing to the offset of the next visible column.
            local requested = widths and widths[n] or spec.width
            local visible = requested > 0
            local width = visible and requested or spec.width
            h:SetShown(visible)
            -- With no rows the whole gutter is clear. Generic headings
            -- align on the trailing cell edge except for the first name.
            local empty = widths and widths == emptyWidths
            local fs = h:GetFontString()
            if fs and size == UI.PAGE_SIZE then
                fs:SetJustifyH(empty and "RIGHT" or spec.align or "RIGHT")
                fs:SetPoint(
                    "RIGHT",
                    h,
                    "RIGHT",
                    h.sorted and rawget(h, "sortInset") and -h.sortInset or headingRight(n, empty),
                    1
                )
            end
            h:SetPoint("TOPRIGHT", header, "TOPRIGHT", -right, 0)
            h:SetWidth(width)
            h.columnWidth = width
            for _, r in ipairs(t.rows) do
                local c = r.cols[n - 1]
                c:SetShown(visible)
                c.ffRight = cellRight(n, right, spec.align)
                c.ffWidth = math.max(1, width - (spec.align == "LEFT" and spec.inset + 6 or 10))
                alignCell(r, c)
                if not rawget(c, "placeInColumn") then
                    c:SetWidth(c.ffWidth)
                end
            end
            right = right + requested
        end
        first:SetPoint("TOPRIGHT", header, "TOPRIGHT", -right, 0)
        x = right
        for _, r in ipairs(t.rows) do
            alignName(r)
        end
    end
    t.empty = text(parent, "GameFontHighlight")
    -- Centre the empty message in the card including the unused scroll
    -- gutter. Account for the leading of the 1.6-em line box.
    local offset = size == UI.PAGE_SIZE and 2 or 0
    local down = size == UI.PAGE_SIZE and 43.75 or 43
    local pad = size and size.iconTip and 40 * 1180 / 1440 - 3 or 14
    local function placeMessage(y)
        t.empty:SetPoint("TOPLEFT", header, "BOTTOMLEFT", pad + offset, -y)
        t.empty:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", (metrics and SCROLL_WIDTH or 0) - pad + offset, -y)
    end
    placeMessage(down)
    t.empty:SetJustifyH("CENTER")
    t.empty:SetFontObject(UI.theme.face("ForeverFlipEmptyList", 12, UI.theme.rgb.dim))
    t.empty:SetSpacing(4)
    -- Strategy tables fill their explanation after laying out the rows.
    -- Recheck wrapping after a filter, font size or language change.
    function t.showEmpty()
        local fs = t.empty
        fs:Show()
        if not t.emptyRule then
            return
        end
        local lines = fs.GetNumLines and tonumber((fs:GetNumLines())) or 1
        local span = tonumber((fs:GetWidth()))
        if span and span > 0 and fs.GetUnboundedStringWidth then
            local width = tonumber((fs:GetUnboundedStringWidth()))
            if width then
                lines = math.max(lines, math.ceil(width / span))
            end
        end
        local _, breaks = (fs:GetText() or ""):gsub("\n", "")
        lines = math.max(lines, breaks + 1)
        if emptyLines ~= lines then
            emptyLines = lines
            -- Wrapped text starts with a full line box instead of a single
            -- centred baseline. Allow for the leading above the first line.
            placeMessage(lines > 1 and down - 5 or down)
            emptyDivider()
        end
        if ruleLimit and ruleOrigin then
            t.emptyRule:SetShown(ruleLimit - ruleOrigin >= (101 + lines * 15.5 * 1.6) * 787 / 960)
        end
    end
    -- Keep the explanation available on hover for the short empty rows.
    function t.emptyHint(message)
        if t.emptyMessage == message then
            return
        end
        t.emptyMessage = message
        t.empty:SetText(L("Nothing here yet."))
        UI.hoverOnly(t.empty)
        UI.tip(t.empty, nil, message, "ANCHOR_TOP")
    end
    UI.common.tableVisibility(t, header)
    return t
end

-- Main frame
function UI.create(deferPage)
    -- Our pages live in the body of Forever Flip's own window (UIWindow.lua).
    local f = CreateFrame("Frame", "ForeverFlipFrame", UI.win.create() and UI.win.body or UIParent)
    UI.frame = f
    local layout, theme = UI.theme.expert, UI.theme
    local body = UI.win.body
    if body then
        f:SetPoint("TOPLEFT", body, "TOPLEFT", layout.inset, -layout.pad)
        f:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -layout.inset, layout.bottom)
    else
        f:SetSize(800, 500)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    UI.theme.refreshEdges()
    f.ffSkip = true
    -- The site's layout: the menu runs down the left from the header to the foot; on the right the
    -- scan bar, the chips of the open group's pages and the page under them.
    local toolbar = CreateFrame("Frame", nil, f)
    toolbar:SetPoint("TOPLEFT", f, "TOPLEFT", layout.inset + layout.sidebar + layout.gap + 1, 0)
    toolbar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -layout.inset, 0)
    toolbar:SetHeight(layout.toolbar - layout.gap)
    UI.toolbar = toolbar
    local bottom = CreateFrame("Frame", nil, f)
    bottom:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", layout.inset, 0)
    bottom:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -layout.inset, 0)
    bottom:SetHeight(1)
    UI.expertFooter = bottom
    UI.expertWallet = text(f, "GameFontHighlightSmall")
    UI.expertWallet:SetPoint("BOTTOMRIGHT", toolbar, "TOPRIGHT", -40, 14)
    -- The chips of the open group's pages, under the scan bar (UI.layoutMenu fills them).
    local chips = CreateFrame("Frame", nil, f)
    chips:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -layout.gap - 1)
    chips:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, -layout.gap - 1)
    chips:SetHeight(layout.chips)
    UI.chipBar = chips
    f:Hide()
    f:SetScript("OnShow", function()
        if UI.openingHouse then
            return
        end
        -- Expert mode is on screen, however it was opened: the simple window leaves.
        if UI.simple then
            UI.simple:Hide()
        end
        F.Engine.changed()
        if not UI.section then
            UI.show(F.db.ui and F.db.ui.section or "deals:all")
        else
            UI.refresh()
        end
    end)

    -- Top bar: scan, sniper and bulk check buttons, status text.
    UI.scanButton = button(toolbar, "Full scan", 194, UI.scanClick)
    UI.scanButton:SetPoint("LEFT", toolbar, "LEFT", 0, 0)
    UI.sniperButton = button(toolbar, "Sniper: ON", 131, function()
        F.Deals.setSniper(not F.db.settings.sniper)
        UI.refresh()
    end)
    UI.sniperButton:SetPoint("LEFT", UI.scanButton, "RIGHT", 10, 0)
    UI.bulkButton = button(toolbar, "Check all", 131, function()
        if F.Deals.stoppingWork() then
            F.Deals.stopAll()
            UI.refresh()
        else
            UI.checkStatuses()
        end
    end)
    UI.bulkButton:SetPoint("LEFT", UI.sniperButton, "RIGHT", 10, 0)
    UI.tip(UI.bulkButton, "Check all", UI.checkAllHint, "ANCHOR_BOTTOM")
    -- The model's toolbar buttons: 44 high, 236 and 160 wide, 12 apart (at 0.82).
    for _, b in ipairs({ UI.scanButton, UI.sniperButton, UI.bulkButton }) do
        b.labelHeight = layout.toolbar - layout.gap
        b:SetHeight(b.labelHeight)
    end
    if theme then
        -- The model keeps the scan button violet while it runs (Stop scan) and fills it from the left
        -- with a light layer as far as the scan has come (UI.paintScan).
        theme.variant(UI.scanButton, "primary", true)
        -- The last 160 px control projects one pixel farther left at this scale.
        theme.toolbarButton(UI.scanButton, 4, 194, 0, "btn-blue")
        theme.toolbarButton(UI.sniperButton, 208, 131, 0, "btn-gray")
        theme.toolbarButton(UI.bulkButton, 352, 132, -1, "btn-gray")
        UI.scanFill = theme.progressFill(UI.scanButton)
    end
    if theme and theme.buttonIcon then
        theme.buttonIcon(UI.scanButton, "search", nil, 1)
        theme.buttonIcon(UI.sniperButton, "crosshair", nil, -0.5)
        theme.buttonIcon(UI.bulkButton, "check", nil, -1)
    end
    -- Which auction house this is (its own prices; a neutral one takes 15%): in the middle of the
    -- footer (UI.placeHouse).
    UI.houseBadge = text(bottom, "GameFontNormalLarge")
    -- A size above the large font, as the concept names the house.
    local badgeFont = UI.theme and UI.theme.face and UI.theme.face("ForeverFlipHouseBadge", 15, { 1, 1, 1 })
    if badgeFont then
        UI.houseBadge:SetFontObject(badgeFont)
    end
    -- The top right corner the status line and the house badge end at (the Messages button was
    -- here; the messages are a chat tab now, Log.lua).
    UI.corner = CreateFrame("Frame", nil, toolbar)
    UI.corner:SetSize(1, 1)
    UI.corner:SetPoint("RIGHT", toolbar, "RIGHT", -2, 0)
    UI.status = text(toolbar, "GameFontNormal")
    UI.placeHouse()
    UI.status:SetWordWrap(false)
    if UI.theme then
        UI.theme.statusBox(UI.status)
    end
    -- The status line is cut to one line: hovering it shows all of it.
    UI.statusHover = CreateFrame("Frame", nil, toolbar)
    UI.statusHover:SetAllPoints(UI.status)
    if UI.statusHover.EnableMouse then
        UI.statusHover:EnableMouse(true)
    end
    UI.statusHover:SetScript("OnEnter", function(self)
        local shown = UI.status:GetText()
        if GameTooltip and shown and shown ~= "" then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(shown, 1, 0.82, 0, 1, true)
            if F.Scan.busy() then
                GameTooltip:AddLine(L("The full scan is being processed. Deals appear when it ends."), 1, 1, 1, true)
            end
            if F.Deals.busy() then
                GameTooltip:AddLine(L("Stop ends all running checks, the scan and the merchant sale."), 1, 1, 1, true)
            end
            UI.tipShow(GameTooltip)
        end
    end)
    UI.statusHover:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    UI.progress = CreateFrame("StatusBar", nil, f)
    UI.progress:SetHeight(3)
    UI.progress:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 4)
    UI.progress:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 4)
    UI.progress:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    UI.progress:SetStatusBarColor(0.322, 0.392, 1)
    if UI.theme then
        UI.theme.progress(UI.progress)
        -- The model has no strip over the window: the scan shows on its button and its card.
        UI.progress:SetAlpha(0)
    end
    UI.progress:SetMinMaxValues(0, 1)
    UI.progress:SetValue(0)

    -- Left: categories and the last scan in short.
    local left = CreateFrame("Frame", nil, f)
    left:SetPoint("TOPLEFT", f, "TOPLEFT", layout.inset, 0)
    left:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", layout.inset, layout.bottom)
    left:SetWidth(layout.sidebar)
    UI.leftPanel = left
    UI.categories = {}
    local navIcon = theme and theme.navIcon
    for i, group in ipairs(UI.GROUPS) do
        local c = category(left, group.label, function()
            UI.show(group.current or group.pages[1][1])
        end)
        c:SetPoint("TOPLEFT", left, "TOPLEFT", NAV_X, NAV_Y - (i - 1) * NAV_STEP)
        if navIcon and UI.NAV_ICONS[group.label] then
            navIcon(c, UI.NAV_ICONS[group.label])
        end
        c.group = group
        UI.categories[i] = c
        c.subs = {}
        UI.menuKids = UI.menuKids or {}
        if #group.pages > 1 then
            for _, entry in ipairs(group.pages) do
                local sub = category(chips, entry[2], function()
                    UI.show(entry[1])
                end, true)
                sub.id = entry[1]
                UI.menuKids[entry[1]] = sub
                if navIcon and UI.NAV_ICONS[entry[1]] then
                    navIcon(sub, UI.NAV_ICONS[entry[1]])
                end
                if theme then
                    theme.chip(sub)
                end
                sub:Hide()
                c.subs[#c.subs + 1] = sub
                -- A page with views of its own (entry.kids) opens them under its entry.
                sub.kids = {}
                for _, kid in ipairs(entry.kids or {}) do
                    local k = category(chips, kid[2], function()
                        UI.show(kid[1])
                    end, true)
                    if navIcon and UI.NAV_ICONS[kid[1]] then
                        navIcon(k, UI.NAV_ICONS[kid[1]])
                    end
                    theme.chip(k)
                    k.id = kid[1]
                    UI.menuKids[kid[1]] = k
                    k:Hide()
                    sub.kids[#sub.kids + 1] = k
                end
            end
        end
    end
    -- The switch to the small window, at the foot of the menu.
    UI.modeButton = button(left, "Simple mode", NAV_WIDTH, function()
        UI.setMode("simple")
    end)
    UI.modeButton:SetPoint("BOTTOMLEFT", left, "BOTTOMLEFT", NAV_X, 8)
    -- The model has it in the header only (UIWindow's mode button): here it stays hidden.
    UI.modeButton:Hide()
    -- The concept's chevron at the right of the button: it leads to the other window.
    local modeArrow = UI.modeButton:CreateTexture(nil, "OVERLAY")
    modeArrow:SetSize(12, 12)
    modeArrow:SetPoint("RIGHT", UI.modeButton, "RIGHT", -10, 0)
    theme.asset(modeArrow, "chevron-right")
    modeArrow:SetVertexColor(theme.rgb.muted[1], theme.rgb.muted[2], theme.rgb.muted[3])
    -- The scan figures sit in a box of their own, as in the concept.
    local summaryBox = theme.box(left, "BACKGROUND", 2, "status")
    summaryBox.m:ClearAllPoints()
    summaryBox.ring:ClearAllPoints()
    summaryBox.m:SetPoint("BOTTOMLEFT", left, "BOTTOMLEFT", 0, 0)
    summaryBox.m:SetPoint("TOPRIGHT", left, "BOTTOMRIGHT", -4, layout.summary + 33)
    summaryBox.ring:SetAllPoints(summaryBox.m)
    UI.summaryBox = summaryBox
    if theme then
        -- The model's scan bar: 3 px under the figures, violet over the hairline, as far as the scan
        -- has come or, between scans, the time left to the next full one (UI.paintScan).
        local track = left:CreateTexture(nil, "ARTWORK")
        track:SetHeight(3)
        track:SetPoint("BOTTOMLEFT", left, "BOTTOMLEFT", 12, 7)
        track:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -12, 7)
        track:SetColorTexture(theme.rgb.line[1], theme.rgb.line[2], theme.rgb.line[3], 1)
        local fill = CreateFrame("Frame", nil, left)
        fill:SetPoint("TOPLEFT", track, "TOPLEFT", 0, 0)
        fill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 0, 0)
        fill:SetWidth(1)
        local function stop(layer, v)
            local t = fill:CreateTexture(nil, "ARTWORK", nil, layer)
            t.ff = true
            t:SetTexture(theme.PATH .. "scan")
            t:SetTexCoord(0, 1, v, v + 0.25)
            t:SetAllPoints()
            return t
        end
        local first, last = stop(0, 0), stop(1, 0.25)
        -- The default gradient includes the panel's two-pixel fringe.
        -- Anchor it to the live fill so the scan and cooldown drive its length.
        local gradient = fill:CreateTexture(nil, "ARTWORK")
        gradient.ff = true
        gradient:SetTexture(theme.PATH .. "scan")
        gradient:SetTexCoord(0, 195 / 256, 8 / 16, 15 / 16)
        gradient:SetPoint("TOPLEFT", fill, "TOPLEFT", -2, 2)
        gradient:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 2, -2)
        local function recolor()
            local custom = theme.customAccent == true
            gradient:SetShown(not custom)
            first:SetShown(custom)
            last:SetShown(custom)
            local a, b = theme.rgb.blue, theme.rgb.word
            first:SetVertexColor(a[1], a[2], a[3])
            last:SetVertexColor(b[1], b[2], b[3])
        end
        recolor()
        UI.scanBar = { track = track, fill = fill, recolor = recolor }
    end
    UI.summary = text(left, "GameFontHighlightSmall")
    UI.summary:ClearAllPoints()
    UI.summary:SetPoint("BOTTOMLEFT", left, "BOTTOMLEFT", 12, 14)
    UI.summary:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -16, 14)
    UI.summary:SetHeight(layout.summary)
    UI.summary:SetSpacing(1)
    if UI.summary.SetJustifyV then
        UI.summary:SetJustifyV("TOP")
    end
    -- With the theme the summary keeps its text but each line is drawn by a string of its own, a
    -- fixed step apart: the face's own line height is so tall that the seven lines of the concept
    -- did not fit above the Simple mode button and the sniper's line was cut off.
    if UI.theme then
        UI.summaryRows, UI.summaryParent = {}, left
        UI.summary:SetAlpha(0)
        local setText = UI.summary.SetText
        UI.summary.SetText = function(self, value)
            setText(self, value)
            UI.paintSummary()
        end
    end

    -- Right: one page per category.
    local right = CreateFrame("Frame", nil, f)
    right:SetPoint("TOPLEFT", chips, "BOTTOMLEFT", 0, -layout.gap)
    right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -layout.inset, layout.bottom)
    UI.right = right
    UI.pages = {}
    for _, id in ipairs({
        "transfer",
        "deals",
        "shop",
        "mybids",
        "bids",
        "sell",
        "auctions",
        "undercuts",
        "stats",
        "analytics",
        "crafting",
        "levelling",
        "journal",
        "advisor",
        "settings",
    }) do
        local page = CreateFrame("Frame", nil, right)
        page:SetPoint("TOPLEFT", right, "TOPLEFT", 3, -3)
        page:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -3, 3)
        page:Hide()
        UI.pages[id] = page
    end
    UI.createTransfer(UI.pages.transfer)
    UI.createDeals(UI.pages.deals)
    UI.createShop(UI.pages.shop)
    UI.createBids(UI.pages.bids)
    UI.createMyBids(UI.pages.mybids)
    UI.createSell(UI.pages.sell)
    UI.createAuctions(UI.pages.auctions)
    UI.createUndercuts(UI.pages.undercuts)
    UI.createStats(UI.pages.stats)
    UI.createAnalytics(UI.pages.analytics)
    UI.createCrafting(UI.pages.crafting)
    UI.createLevelling(UI.pages.levelling)
    UI.createJournal(UI.pages.journal)
    UI.createAdvisor(UI.pages.advisor)
    UI.createSettings(UI.pages.settings)
    if not deferPage then
        UI.show(F.db.ui and F.db.ui.section or "deals:all")
    end
end

-- Six entries on the left, in the order of the work: buy, plan what to buy, craft, sell, look at the
-- results, set up. Deals go from all of them to each way of buying (resale, vendor, bids); the deals
-- of the shopping list sit with the list. A group of several pages opens them under it. The page ids
-- (UI.show) stay the same. Groups remember the page shown last.
UI.GROUPS = {
    {
        label = "Deals",
        pages = {}, -- All, then the bought strategies of F.STRATEGIES (below)
    },
    {
        label = "Shopping list",
        -- Saved intent and the live deals it produces share one view. Keep the old
        -- deals:shop id as a compatibility alias in UI.show, but hide duplicate navigation.
        pages = { { "shop", "My list" }, { "mybids", "My bids" }, { "shop:hidden", "Hidden" } },
    },
    -- The model's menu: Selling holds For sale and Hidden as tabs of their own.
    {
        label = "Selling",
        pages = {
            { "sell:sale", "For sale" },
            { "sell:hidden", "Hidden" },
            { "auctions", "My auctions" },
            { "undercuts", "Undercuts" },
        },
    },
    -- The Advisor: what to do next with the money, the stock and the time (UIAdvisor.lua).
    {
        label = "Advisor",
        pages = {
            { "advisor:plan", "Plan" },
            { "advisor:positions", "Stock review" },
            { "advisor:gather", "Gathering" },
            { "advisor:houses", "Houses" },
            { "advisor:rivals", "Rivals" },
            { "advisor:stock", "Warehouse" },
        },
    },
    {
        label = "Analytics",
        pages = {
            { "analytics", "Overview" },
            { "stats", "By item" },
            {
                "journal",
                "Journal and profit",
                kids = {}, -- All, then every strategy of F.STRATEGIES (below)
            },
        },
    },
    {
        label = "Settings",
        pages = {
            { "settings:presets", "Presets" },
            { "settings", "Deals" },
            { "settings:safety", "Trading" },
            { "settings:display", "Interface" },
            { "settings:tooltips", "Tooltips" },
            { "settings:messages", "Alerts" },
            { "settings:keys", "Keys" },
            { "settings:share", "Sharing" },
            { "settings:data", "Data" },
            { "settings:developer", "Developer" },
        },
    },
}
-- The line icon of each menu group and page, as the concept draws them (Media/Codex-icon-*.tga).
UI.NAV_ICONS = {
    Deals = "tag",
    ["Shopping list"] = "shopping-cart",
    Selling = "coins",
    Analytics = "chart-no-axes-column-increasing",
    Advisor = "lightbulb",
    Settings = "settings",
    ["deals:all"] = "layout-grid",
    -- The Journal's chips carry the icons of the Deals tabs of the same strategy, as the model's.
    ["journal:all"] = "layout-grid",
    ["journal:flip"] = "refresh-cw",
    ["journal:median"] = "layers",
    ["journal:bid"] = "gavel",
    ["journal:vendor"] = "shopping-bag",
    ["journal:transfer"] = "house",
    ["journal:disenchant"] = "sparkles",
    ["journal:craft"] = "hammer",
    ["journal:level"] = "trending-up",
    ["deals:flip"] = "refresh-cw",
    ["deals:median"] = "layers",
    bids = "gavel",
    ["deals:vendor"] = "shopping-bag",
    transfer = "house",
    ["deals:disenchant"] = "sparkles",
    crafting = "hammer",
    levelling = "trending-up",
    shop = "list",
    ["shop:hidden"] = "eye-off",
    mybids = "gavel",
    ["sell:sale"] = "coins",
    ["sell:hidden"] = "eye-off",
    auctions = "clock",
    undercuts = "down",
    ["advisor:plan"] = "route",
    ["settings:display"] = "layout-grid",
    ["settings:tooltips"] = "book",
    settings = "tag",
    ["settings:safety"] = "wallet",
    ["settings:presets"] = "layers",
    ["settings:messages"] = "lightbulb",
    ["settings:keys"] = "target",
    ["settings:share"] = "upload",
    ["settings:data"] = "list",
    ["settings:developer"] = "scan-search",
    ["advisor:positions"] = "target",
    ["advisor:gather"] = "sprout",
    ["advisor:houses"] = "house",
    ["advisor:rivals"] = "swords",
    ["advisor:stock"] = "package",
    analytics = "chart-no-axes-column-increasing",
    stats = "layers",
    journal = "book",
}

-- Deals and Journal list the strategies in the order of F.STRATEGIES: one table, so the two
-- cannot drift apart.
do
    local deals, journal = { { "deals:all", "All" } }, { { "journal:all", "All" } }
    for _, st in ipairs(F.STRATEGIES) do
        if st.page then
            deals[#deals + 1] = { st.page, st.label }
        end
        journal[#journal + 1] = { "journal:" .. st.id, st.label }
    end
    -- As the model: Disenchant, Crafting and Levelling are tabs of Deals (Professions left the menu);
    -- they come from F.STRATEGIES with the others.
    UI.GROUPS[1].pages = deals
    for _, g in ipairs(UI.GROUPS) do
        for _, page in ipairs(g.pages) do
            if page[1] == "journal" then
                page.kids = journal
            end
        end
    end
end

function UI.groupOf(id)
    id = UI.settingTabOf and UI.settingTabOf(id) or id
    for _, group in ipairs(UI.GROUPS) do
        for _, entry in ipairs(group.pages) do
            if entry[1] == id then
                return group
            end
            for _, kid in ipairs(entry.kids or {}) do
                if kid[1] == id then
                    return group
                end
            end
        end
    end
    return UI.GROUPS[1]
end

-- The summary under the menu: the height of a line when the font cannot say (10 px text, 1 px
-- spacing), and the room kept at the bottom for the Simple mode button (22 high, 5 up) and a gap.
-- 17 was the line of the game's old 13 px font: with the 10 px one the summary was cut to four
-- lines and stood in the middle of its room.
UI.SUMMARY_LINE, UI.SUMMARY_BOTTOM = 11, 31
-- The themed summary: 13.5 px between 12 px rows, with a short gap before the sniper line.
UI.SUMMARY_STEP, UI.SUMMARY_TEXT, UI.SUMMARY_GAP = 13.5, 12, 3

-- Scroll the active branch independently of the fixed scan summary. keepOffset: the player scrolled,
-- so the rows stay where the wheel or the arrow put them instead of following the selected page.
function UI.layoutMenu(group, id, keepOffset, refreshing)
    local left, layout = UI.leftPanel, UI.theme.expert
    local changed = UI.menuGroup ~= group
    UI.menuGroup, UI.menuId = group, id
    local list, active = {}, 1
    local function add(row, depth, isActive)
        list[#list + 1] = { row = row, depth = depth }
        if isActive then
            active = #list
        end
        if isActive then
            row.selected:Show()
        else
            row.selected:Hide()
        end
    end
    -- The menu holds the groups; the open group's pages, and the views of the open page, are the
    -- chips above the page (UI.layoutChips).
    local chips = {}
    for _, c in ipairs(UI.categories) do
        add(c, 0, c.group == group)
        c.open = c.group == group
        for _, sub in ipairs(c.subs) do
            if c.group == group then
                local open = sub.id == id
                    or #sub.kids > 0 and id:sub(1, #sub.id + 1) == sub.id .. ":"
                    or UI.settingTabOf and UI.settingTabOf(id) == sub.id
                chips[#chips + 1] = { row = sub, on = open }
                if open then
                    for i, k in ipairs(sub.kids or {}) do
                        chips[#chips + 1] = { row = k, on = k.id == id or (i == 1 and id == sub.id), kid = true }
                    end
                end
            end
        end
    end
    local retained = {}
    for _, chip in ipairs(chips) do
        retained[chip.row] = true
    end
    for _, chip in ipairs(UI.chips or {}) do
        if not retained[chip.row] then
            chip.row:Hide()
        end
    end
    UI.chips = chips
    -- refreshDeals measures the counters with the new results in this same call.
    if not refreshing or UI.section ~= "deals" then
        if UI.dealChipCounts then
            UI.dealChipCounts()
        end
        UI.layoutChips(chips)
    end
    if not refreshing then
        UI.menuBadges()
    end
    local height = left:GetHeight()
    if not height or height <= 0 then
        height = 410
    end
    local room = height - layout.summary - 26 - layout.menuTop
    local count = math.max(1, math.floor(room / layout.menuStep))
    local maxOffset = math.max(0, #list - count)
    local offset = changed and 0 or (UI.menuOffset or 0)
    if not keepOffset then
        if active <= offset then
            offset = active - 1
        end
        if active > offset + count then
            offset = active - count
        end
    end
    offset = math.max(0, math.min(maxOffset, offset))
    UI.menuOffset, UI.menuMaxOffset = offset, maxOffset
    for i, entry in ipairs(list) do
        if i <= offset or i > offset + count then
            entry.row:Hide()
        end
    end
    -- The model's .navsep: a hairline in a 14 px gap between the trading groups and Settings.
    if not UI.navSep and UI.theme then
        UI.navSep = UI.theme.rect(left, "ARTWORK", 0, UI.theme.rgb.line)
        UI.navSep:SetHeight(1)
    end
    if UI.navSep then
        UI.navSep:Hide()
    end
    local extra = 0
    for i = offset + 1, math.min(#list, offset + count) do
        local entry = list[i]
        local row, indent = entry.row, entry.depth * NAV_INDENT
        if UI.navSep and i > offset + 1 and row.group and row.group.label == "Settings" then
            local y = -layout.menuTop - (i - offset - 1) * layout.menuStep - extra
            -- Unlike card dividers, the menu separator lies on the darker window.
            UI.theme.navRule(
                UI.navSep,
                left,
                maxOffset == 0 and i == 6,
                6 - y,
                NAV_X + 3.28,
                NAV_X + NAV_WIDTH - layout.sidebar - 4
            )
            UI.navSep:Show()
            extra = extra + 13
        end
        local x = NAV_X + indent
        local y = -layout.menuTop - (i - offset - 1) * layout.menuStep - extra
        local width = NAV_WIDTH - indent - (maxOffset > 0 and 8 or 0)
        if rawget(row, "navY") ~= y or row.navX ~= x or row.navWidth ~= width then
            row.navX, row.navY, row.navWidth = x, y, width
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", left, "TOPLEFT", x, y)
            row:SetWidth(width)
        end
        if row.open then
            local slot = maxOffset == 0 and i or nil
            UI.theme.navPosition(row, slot, layout.menuTop + (i - offset - 1) * layout.menuStep + extra)
        end
        row:Show()
    end
    UI.menuCount = count
    local function scroll(step)
        local target = math.max(0, math.min(UI.menuMaxOffset or 0, (UI.menuOffset or 0) + step))
        if target == UI.menuOffset then
            return
        end
        UI.menuOffset = target
        UI.layoutMenu(UI.menuGroup, UI.menuId, true)
    end
    if not UI.menuArrows then
        local function arrow(top)
            local b = CreateFrame("Button", nil, left)
            b:SetSize(12, 14)
            if top then
                b:SetPoint("TOPRIGHT", left, "TOPRIGHT", -1, -layout.menuTop)
            else
                b:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -1, layout.summary + 26)
            end
            UI.theme.glyph(b, top and "scroll-up" or "scroll-down", 10)
            b:SetScript("OnClick", function()
                scroll(top and -1 or 1)
            end)
            return b
        end
        UI.menuArrows = { arrow(true), arrow(false) }
        local function wheel(_, delta)
            scroll(-delta * 2)
        end
        left:EnableMouseWheel(true)
        left:SetScript("OnMouseWheel", wheel)
        for _, c in ipairs(UI.categories) do
            c:EnableMouseWheel(true)
            c:SetScript("OnMouseWheel", wheel)
            for _, sub in ipairs(c.subs) do
                sub:EnableMouseWheel(true)
                sub:SetScript("OnMouseWheel", wheel)
                for _, k in ipairs(sub.kids or {}) do
                    k:EnableMouseWheel(true)
                    k:SetScript("OnMouseWheel", wheel)
                end
            end
        end
    end
    UI.menuArrows[1]:SetShown(maxOffset > 0)
    UI.menuArrows[2]:SetShown(maxOffset > 0)
    UI.menuArrows[1]:SetEnabled(offset > 0)
    UI.menuArrows[2]:SetEnabled(offset < maxOffset)
    UI.summaryTop = -height + layout.summary + UI.SUMMARY_BOTTOM
    UI.fitSummary()
end

local function strategyCell(index, columns, room, height)
    local gap = 6
    local all = math.min(108, math.floor(room / (columns + 1)))
    if index == 1 then
        return 0, 0, all, height * 2 + gap
    end
    local column = (index - 2) % columns
    local step = (room - all) / columns
    local left = all + math.floor(column * step + 0.5) + gap
    local right = all + math.floor((column + 1) * step + 0.5)
    return left, index > columns + 1 and height + gap or 0, right - left, height
end

UI.KID_ROW = 38
function UI.layoutChips(chips)
    local bar = UI.chipBar
    if not bar then
        return
    end
    local room = tonumber((bar:GetWidth())) or 0
    if room <= 0 then
        room = 600
    end
    local exact = F.db and F.db.settings.pixelPerfect
    local height = UI.theme and UI.theme.expert.chips or 24
    local barHeight = height
    for _, kid in ipairs({ false, true }) do
        local gap = exact and 4 or UI.theme and UI.theme.metrics.chip.between or 4
        local widths, total, count = {}, 0, 0
        local firstId
        for i, chip in ipairs(chips) do
            if (chip.kid or false) == kid then
                firstId = firstId or chip.row.id
                widths[i] = UI.theme and UI.theme.chipWidth(chip.row, chip.on) or 90
                total = total + widths[i] + (count > 0 and gap or 0)
                count = count + 1
            end
        end
        local trim, columns
        local strategies = kid and "journal:all" or "deals:all"
        if exact and firstId == strategies and count > 3 and (room < count * 120 or total > room) then
            columns = math.ceil((count - 1) / 2)
        elseif exact and count > 0 then
            if total > room + count * 10 then
                gap = 2
                total = total - 2 * (count - 1)
            end
            if total > room + count * 20 then
                for i, width in pairs(widths) do
                    local chip = chips[i]
                    widths[i] = UI.theme.chipWidth(chip.row, chip.on, true)
                    total = total - width + widths[i]
                end
            end
            trim = math.max(0, (total - room) / count)
        end
        local fit = not exact and total > room and room / total or 1
        -- The chip strip shares the toolbar's snapped origin. Keep the
        -- fractional inset of the 303px design column within that strip.
        local x = not exact and not kid and fit == 1 and UI.theme.metrics.chip.start or 0
        local index = 0
        for i, chip in ipairs(chips) do
            if widths[i] then
                local row = chip.row
                local left, width
                local top, cellHeight, adjustment = 0, height, trim
                index = index + 1
                if columns then
                    left, top, width, cellHeight = strategyCell(index, columns, room, height)
                    adjustment = widths[i] - width
                    barHeight = math.max(barHeight, top + cellHeight)
                else
                    local finish = x + widths[i] * fit - (trim or 0)
                    left = exact and math.floor(x + 0.5) or x
                    width = (exact and math.floor(finish + 0.5) or finish) - left
                    x = finish + gap * fit
                end
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", bar, "TOPLEFT", left, -top - (kid and UI.KID_ROW or 0))
                row:SetSize(width, cellHeight)
                if UI.theme and not kid and width > 12 then
                    UI.theme.cardRules(row, row, false, 34)
                end
                row.selected:SetShown(chip.on and true or false)
                local paint = rawget(row, "ffPaint")
                if paint then
                    paint(chip.on and true or false)
                end
                if UI.theme then
                    UI.theme.fitChip(row, width, adjustment)
                end
                row:Show()
            end
        end
    end
    if bar:GetHeight() ~= barHeight then
        bar:SetHeight(barHeight)
    end
    bar:SetShown(#chips > 0)
    UI.chips = chips
end

-- The counts at the right of the menu's groups, as on the site: the deals found, the undercut
-- auctions in red (they ask to be reposted), the shopping list's items.
function UI.menuBadges()
    if not (UI.theme and UI.theme.badge) then
        return
    end
    local counts = {
        Deals = { UI.dealCount and UI.dealCount("all") or #(F.Deals.list or {}) },
        Selling = { F.Trade.undercutList and #F.Trade.undercutList() or 0, true },
        ["Shopping list"] = { UI.shoppingMatches and UI.shoppingMatches() or 0 },
    }
    for _, c in ipairs(UI.categories or {}) do
        local n = counts[c.group.label] or {}
        UI.theme.badge(c, n[1], n[2])
    end
end

-- A long menu (Analytics with its views open) leaves less room: the summary keeps only the lines
-- that fit above the money at the bottom, or none, rather than run out of the window. Asked again
-- at each refresh of the summary: the panel measured while the window was still being laid out
-- was short, and the summary stayed cut to four lines until another page was opened.
function UI.fitSummary()
    local left, top = UI.leftPanel, UI.summaryTop
    local height = left and top and left:GetHeight()
    if type(height) == "number" and height > 0 then
        local fs = UI.summary
        local room = height + top - UI.SUMMARY_BOTTOM
        UI.summaryRoom = room
        local lines
        if UI.summaryRows then
            lines = room >= UI.SUMMARY_TEXT and math.floor((room - UI.SUMMARY_TEXT) / UI.SUMMARY_STEP) + 1 or 0
        else
            local line = fs.GetLineHeight and tonumber((fs:GetLineHeight()))
            line = (line and line > 0) and line + 1 or UI.SUMMARY_LINE
            lines = math.floor(room / line)
        end
        UI.summaryLines = math.max(0, lines)
        if lines >= 1 then
            UI.summary:SetMaxLines(lines)
            UI.summary:Show()
        else
            UI.summary:Hide()
        end
        UI.paintSummary()
    end
end

-- Draws the themed summary's lines, as many as fit (UI.summaryLines), from the summary's text.
function UI.paintSummary()
    local rows = UI.summaryRows
    if not rows then
        return
    end
    local shown = UI.summary:IsShown()
    -- The source text only feeds the rows. A change of its font gives it its alpha back, and it
    -- drew a second copy under the rows, so it is cleared on each paint.
    UI.summary:SetAlpha(0)
    local th = UI.theme
    UI.summaryValues = UI.summaryValues or {}
    local summary = UI.summary:GetText() or ""
    -- The running sniper adds two lines below the scan figures. Expand the card
    -- upward where the menu leaves room and use tighter gaps in a short panel.
    local _, linesAfterFirst = summary:gsub("\n[^\n]+", "")
    local multiline = linesAfterFirst > 6 -- five figures and the sniper's first line
    local layout, parent = th.expert, UI.summaryParent
    local menuEnd = #UI.categories * layout.menuStep + 13
    local SNIPER_STEP = 15
    local available = (parent:GetHeight() or 0) - menuEnd - 10 - (layout.summary + 33)
    local extra = multiline and available >= 2 * SNIPER_STEP and 2 * SNIPER_STEP or 0
    if extra ~= (UI.summaryExtension or 0) then
        UI.summaryExtension = extra
        UI.summary:SetHeight(layout.summary + extra)
        UI.summaryBox.m:SetPoint("TOPRIGHT", parent, "BOTTOMRIGHT", -4, layout.summary + 33 + extra)
    end
    if UI.summaryBox then
        th.cardRules(parent, UI.summaryBox.m, false, extra == 0 and 235 or nil)
    end
    local function pooled(pool, n, fontName, size, colour, justify)
        local fs = pool[n]
        if not fs then
            fs = text(UI.summaryParent, "GameFontHighlightSmall")
            local font = (pool == UI.summaryValues and th.strong or th.face)(fontName, size, colour)
            if font then
                fs:SetFontObject(font)
            end
            fs:SetWordWrap(false)
            fs:SetJustifyH(justify)
            pool[n] = fs
        end
        return fs
    end
    -- The model's scan card (.scan): "SCAN" and the scan's age on one line, the figures two to a row
    -- (a dim name over its figure), the scan bar, then the sniper's line with its dot.
    local room = (UI.summaryRoom or math.huge) + extra
    local width = UI.summary:GetWidth() or 0
    local half = (width > 0 and width or 180) / 2 + 3.5
    local n, figure, sniper = 0, 0, 0
    -- Offsets from the summary, 19 units below the card's top. Keep the fractional
    -- position of the divider below the progress bar until its stroke is sampled.
    local GRID_TOP, GRID_STEP, BAR_TOP, RULE_TOP, SNIPER_TOP = 16.65, 36, 127, 139.63, 148
    if multiline and extra == 0 then
        GRID_TOP, GRID_STEP, BAR_TOP, RULE_TOP, SNIPER_TOP = 10, 31, 104, 111, 118
    end
    -- Use the gap below the divider before dropping the first line in a short panel.
    SNIPER_TOP = math.max(RULE_TOP + 4, math.min(SNIPER_TOP, room - UI.SUMMARY_TEXT))
    local sniperTop
    for line in (summary .. "\n"):gmatch("(.-)\n") do
        n = n + 1
        local fs = pooled(rows, n, "ForeverFlipSummaryLabel", 9.43, th.rgb.dim, "LEFT")
        local valueText = pooled(
            UI.summaryValues,
            n,
            n == 1 and "ForeverFlipSummaryAge" or "ForeverFlipSummaryValue",
            n == 1 and 11.47 or 12,
            th.rgb.white,
            "LEFT"
        )
        fs:ClearAllPoints()
        valueText:ClearAllPoints()
        local label, value = line:match("^(.-):%s+(.+)$")
        local y, visible, hasValue = 0, shown and line ~= "", false
        if n == 1 then
            local caption = th.caption("ForeverFlipSummaryCaption", 9, th.rgb.dim)
            if caption then
                fs:SetFontObject(caption)
            end
            fs:SetText(th.caps(label or line))
            fs:SetPoint("TOPLEFT", UI.summary, "TOPLEFT", -1, 4)
            valueText:SetJustifyH("RIGHT")
            valueText:SetPoint("TOPRIGHT", UI.summary, "TOPRIGHT", 0, 7)
            valueText:SetText(value or "")
            hasValue = value ~= nil
            y = 12
        elseif label and not sniperTop and figure < 5 and line ~= "" then
            figure = figure + 1
            local col, row = (figure - 1) % 2, math.floor((figure - 1) / 2)
            y = GRID_TOP + row * GRID_STEP
            local named = th.text("ForeverFlipSummaryLabel", 9.43, th.rgb.dim)
            if named then
                fs:SetFontObject(named)
            end
            fs:SetText(label)
            fs:SetPoint("TOPLEFT", UI.summary, "TOPLEFT", col * (half + 0.75), -y - 1)
            fs:SetPoint("RIGHT", UI.summary, "LEFT", (col + 1) * half - 4, 0)
            valueText:SetJustifyH("LEFT")
            valueText:SetPoint("TOPLEFT", UI.summary, "TOPLEFT", col * half - 0.75, -(y + 13.5))
            valueText:SetText(value)
            hasValue = true
            y = y + 29
        elseif line == "" then
            visible = false
        else
            if not sniperTop then
                sniperTop = SNIPER_TOP
            end
            sniper = sniper + 1
            y = sniperTop + (sniper - 1) * SNIPER_STEP
            local on = F.db.settings.sniper
            local c = on and th.rgb.soft or th.rgb.muted
            local sniperFont = th.text("ForeverFlipSummarySniper", 10.65, c)
            if sniperFont then
                fs:SetFontObject(sniperFont)
            end
            fs:SetText(line)
            fs:SetTextColor(c[1], c[2], c[3])
            fs:SetPoint("TOPLEFT", UI.summary, "TOPLEFT", 13, -y)
            fs:SetPoint("RIGHT", UI.summary, "RIGHT", 0, 0)
            valueText:SetText("")
            y = y + 12
        end
        if n == 1 or hasValue then
            local d = F.db.settings.pixelPerfect and th.rgb.muted or th.rgb.dim
            fs:SetTextColor(d[1], d[2], d[3])
        end
        visible = visible and y <= room
        fs:SetShown(visible)
        valueText:SetShown(visible and hasValue)
    end
    for i = n + 1, #rows do
        rows[i]:Hide()
        if UI.summaryValues[i] then
            UI.summaryValues[i]:Hide()
        end
    end
    -- One indicator beside the entire block. Inline icons inherit the
    -- font baseline and move the first line relative to the other two.
    if not UI.sniperDot then
        UI.sniperDot = UI.summaryParent:CreateTexture(nil, "ARTWORK")
        UI.sniperDot:SetTexture(th.PATH .. "dot")
        UI.sniperDot:SetSize(7.25, 7.25)
    end
    local dot = UI.sniperDot
    if sniperTop then
        local tint = F.db.settings.sniper and th.rgb.green or th.rgb.dim
        dot:SetVertexColor(tint[1], tint[2], tint[3])
        dot:SetPoint("CENTER", UI.summary, "TOPLEFT", 3.5, -sniperTop - 8)
    end
    dot:SetShown(shown and sniperTop ~= nil and sniperTop + 12 <= room)
    -- The hairline over the sniper's line (.sniperline's border-top).
    if not UI.sniperRule then
        UI.sniperRule = th.rect(UI.summaryParent, "ARTWORK", 0, th.rgb.line)
        UI.sniperRule:SetHeight(1)
    end
    th.panelRule(UI.sniperRule, UI.summary, RULE_TOP, 0, -0.75)
    UI.sniperRule:SetShown(shown and sniper > 0 and RULE_TOP <= room)
    -- The scan bar between the figures and the sniper's line.
    local bar = UI.scanBar
    if bar then
        local top = BAR_TOP
        bar.track:ClearAllPoints()
        bar.track:SetPoint("TOPLEFT", UI.summary, "TOPLEFT", 0, -top)
        bar.track:SetPoint("TOPRIGHT", UI.summary, "TOPRIGHT", 0, -top)
        local on = shown and figure > 0 and top <= room
        bar.track:SetShown(on)
        if not on then
            bar.fill:Hide()
        end
        bar.hidden = not on
    end
end

-- The selected deal leaves the page (ignored, or hidden by the page's filter): a price quote asked
-- for it goes with it, else the Buy button's Confirm would buy an item that is no longer selected.
local function dropSelection()
    F.Deals.vendorApproval = nil
    local op = F.Trade.op
    if op and op.key == UI.selected and (op.state == "quote" or op.state == "quoted") then
        F.Trade.cancel()
    end
    UI.selected = nil
end

local pageGutter = {
    advisor = true,
    analytics = true,
    stats = true,
    journal = true,
    undercuts = true,
}

function UI.show(id)
    local start = F.Log.dev() and F.Log.ms()
    if id == "deals:shop" then
        id = "shop"
    elseif id == "sell" then
        -- Stock review and saved links can open Selling without a view.
        -- Give the menu the same default as the page itself.
        id = "sell:sale"
    elseif id == "advisor" then
        id = "advisor:plan"
    end
    id = UI.settingTabOf(id) or id
    if F.Log.dev() then
        F.Log.trace("show", "%s", tostring(id))
    end
    local page, filter = id:match("^(%a+):?(%a*)$")
    if not page or not UI.pages[page] then
        page, filter, id = "deals", "all", "deals:all"
    end
    if page ~= UI.section and UI.materialRun then
        UI.common.clearMaterialRun()
    end
    if F.Trade.op and ((page == "shop") ~= (UI.section == "shop") or page == "shop" and filter == "hidden") then
        F.Trade.cancel()
    end
    if page == "shop" then
        local hidden = filter == "hidden"
        if UI.shopHidden ~= hidden then
            UI.shopSelected = nil
            UI.shopTable.offset = 0
        end
        UI.shopHidden = hidden
    end
    if UI.measurePage ~= id then
        UI.clearMeasures()
        UI.measurePage = id
    end
    UI.section = page
    if page ~= "deals" then
        if UI.selected and F.Deals.review(UI.selected, UI.filter) then
            dropSelection()
        end
        UI.buyHoverKey = nil
    end
    -- Another page: a key capture still waiting ends (in the game the catcher's OnHide does it too).
    if UI.capturing and id ~= "settings:keys" then
        UI.cancelCapture()
    end
    if page == "settings" then
        UI.setSettingsFrame(filter ~= "" and filter or "general")
    end
    if page == "advisor" then
        UI.advisorView = filter ~= "" and filter or "plan"
    end
    if page == "journal" then
        UI.journalFilter = filter ~= "" and filter or "all"
        if UI.lotTable then
            UI.lotTable.offset = 0
        end
    end
    if page == "sell" then
        -- The view of My items comes with the id; the page itself opens its first view, For sale.
        local view = filter == "hidden" and "hidden" or "sale"
        if view ~= UI.sellView then
            UI.sellView, UI.sellSureCheck = view, nil
            UI.clearSellSelection()
        end
    end
    if page == "deals" then
        local current = UI.filter
        UI.filter = filter ~= "" and filter or "all"
        if current ~= UI.filter and UI.selected and F.Deals.review(UI.selected, current) then
            dropSelection()
        end
        UI.dealPage = 1
        -- A lot that pays both ways answers with the route of the page shown (Deals.get).
        F.Deals.view = UI.filter
        local d = UI.selected and F.Deals.get(UI.selected, "all")
        local hidden = d and UI.filter == "all" and not F.Trade.op and not UI.matchesAll(d, F.Engine.clock())
        local op = F.Trade.op
        if
            op
            and op.key == UI.selected
            and (op.state == "quote" or op.state == "quoted")
            and not F.Trade.matchesQuote(UI.selected)
        then
            F.Trade.cancel()
        end
        if hidden or (d and not F.Deals.route(d, UI.filter)) then
            dropSelection()
        end
    else
        F.Deals.view = nil
    end
    F.db.ui = F.db.ui or {}
    F.db.ui.section = id
    local group = UI.groupOf(id)
    group.current = id
    F.Log.uiTime("prepare", start, page)
    local phase = start and F.Log.ms()
    for key, p in pairs(UI.pages) do
        if key == page then
            if rawget(p, "pageAnchor") ~= UI.right then
                p.pageAnchor = UI.right
                p:ClearAllPoints()
                p:SetPoint("TOPLEFT", UI.right, "TOPLEFT", 0, -1)
                p:SetPoint("BOTTOMRIGHT", UI.right, "BOTTOMRIGHT", pageGutter[key] and -3.28 or 0, 0)
            end
            p:Show()
        elseif p:IsShown() then
            p:Hide()
        end
    end
    F.Log.uiTime("frames", phase, page)
    phase = start and F.Log.ms()
    UI.layoutMenu(group, id, false, UI.frame:IsVisible())
    F.Log.uiTime("menu", phase, page)
    UI.refresh()
    F.Log.uiTime("switch", start, page)
end

-- Bottom bar of a page: explanation text on the left, buttons on the right.
local function footer(page, height, font)
    local bar = CreateFrame("Frame", nil, page)
    bar:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    bar:SetHeight(height)
    -- An engraved rule, as in the concept: a light line with a dark one above it.
    local line = bar:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.36, 0.36, 0.36, 1)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, 0)
    line:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -4, 0)
    local shade = bar:CreateTexture(nil, "ARTWORK")
    shade:SetColorTexture(0.02, 0.02, 0.02, 0.9)
    shade:SetHeight(1)
    shade:SetPoint("BOTTOMLEFT", line, "TOPLEFT", 0, 0)
    shade:SetPoint("BOTTOMRIGHT", line, "TOPRIGHT", 0, 0)
    bar.rules = { line, shade }
    bar.text = text(bar, font or "GameFontHighlight")
    bar.text:SetPoint("TOPLEFT", bar, "TOPLEFT", 8, -6)
    bar.text:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -8, -6)
    bar.text:SetSpacing(2)
    return bar
end

local NO_VENDOR = {
    unit = "%d below minimum profit per unit",
    total = "%d below minimum total profit",
    roi = "%d below minimum return",
    leave = "%d left for other buyers",
    blocked = "%d blocked",
    other = "%d excluded for other reasons",
}
local NO_RESALE = {
    no_gap = "%d without a price gap",
    deposit = "%d fell below your limits when the deposit was updated",
    thin = "%d sell, but too few purchases were recorded",
    collecting = "Collecting sales data for %d",
    not_selling = "%d are not bought often enough at the resale price",
    small = "%d would earn less than your minimum",
    budget = "%d over budget",
    enough_stock = "%d with enough stock",
    blocked = NO_VENDOR.blocked,
    other = NO_VENDOR.other,
}
-- Why the Market reset page is empty: off, no sales measured yet, or what the last scan
-- turned its items down for, the most common first, each with what would change it (the old text
-- named the rules but never which one stopped this house's items).
local NO_MEDIAN = {
    deposit = NO_RESALE.deposit,
    no_median = "%d have no known price yet (a full scan gives one)",
    no_gap = "%d have no lot cheap enough: under the usual price after the auction cut",
    small = "%d would earn less than your minimum (%s and %d%% return, Settings)",
    budget = "%d cost more than the money left for this page (%s; per item %s)",
    not_selling = "%d are not bought at their usual price",
    enough_stock = "%d: you already hold three days of their sales",
    too_much = "%d have more under the price than sells in three days (or over %d lots): no reset",
    sources_disagree = "%d: your scans and the community's disagree on the usual price",
    undercut = "%d are undercut too often to hold the price until they sell",
    blocked = "%d are on your ignore list",
}
function UI.common.rejectionReasons(lines, counts, labels, median)
    local s = F.db.settings
    local order = {}
    for reason, n in pairs(counts or {}) do
        if labels[reason] and n > 0 then
            order[#order + 1] = { reason = reason, n = n }
        end
    end
    table.sort(order, function(x, y)
        return x.n > y.n
    end)
    for i = 1, math.min(5, #order) do
        local r = order[i]
        local line
        if r.reason == "small" then
            line = string.format(
                L(labels.small),
                r.n,
                U.money(F.Market.thresholds(s).minProfit),
                UI.pct(F.Market.thresholds(s).minROI)
            )
        elseif r.reason == "budget" and not median then
            line = string.format(L(labels.budget), r.n, U.money(F.Deals.budget()), U.money(F.Deals.itemBudget()))
        elseif r.reason == "budget" then
            line = string.format(
                L(labels.budget),
                r.n,
                U.money(F.Deals.medianRoom()),
                U.money(math.floor((tonumber(s.medianItemGold) or 0) * 10000))
            )
        elseif r.reason == "too_much" then
            line = string.format(L(labels.too_much), r.n, F.Market.RESET_MAX_LOTS)
        else
            line = string.format(L(labels[r.reason]), r.n)
        end
        lines[#lines + 1] = "- " .. line
    end
    return order[1] ~= nil
end

function UI.noMedianText(stats)
    if F.Deals.medianOff() then
        return L(
            "Market reset is off. Set both Per day and % of gold above zero in Settings → Limits → Market reset."
        )
    end
    local lines = {}
    stats = stats or {}
    if (stats.salesReady or 0) == 0 then
        lines[#lines + 1] = L(
            "No sales measured yet. Two full scans at least 5 minutes apart can reveal sales. Until then, only one unit can qualify for a reset."
        )
    end
    lines[#lines + 1] = L("No market reset right now. Why, for the items of the last scan:")
    if not UI.common.rejectionReasons(lines, stats.medianReasons, NO_MEDIAN, true) then
        lines[#lines + 1] = "- " .. L("no full scan has been read yet")
    end
    lines[#lines + 1] = string.format(L("Left to spend on this page today: %s."), U.money(F.Deals.medianRoom()))
    return table.concat(lines, "\n")
end

local function rejectionLines(lines, counts, labels)
    if not counts then
        return
    end
    local order = {}
    for reason, n in pairs(counts) do
        if labels[reason] and n > 0 then
            order[#order + 1] = reason
        end
    end
    table.sort(order, function(a, b)
        return counts[a] > counts[b] or counts[a] == counts[b] and a < b
    end)
    local first = #lines + 1
    for i = 1, math.min(6, #order) do
        local reason = order[i]
        local line = string.format(L(labels[reason]), counts[reason])
        if i % 2 == 0 then
            lines[#lines] = lines[#lines] .. "     •     " .. line
        else
            lines[#lines + 1] = line
        end
    end
    return order[1] and first
end

local function vendorLines(stats)
    stats = stats or {}
    local header = string.format(
        L("Last full scan   ·   %s below vendor price   ·   %s vendor deals"),
        stats.belowVendor or "—",
        stats.vendorDeals or "—"
    )
    local lines = { UI.paint("white", header) }
    if stats.belowVendor ~= nil and stats.vendorDeals ~= nil then
        lines[#lines + 1] = L("Below vendor price counts every cheaper item. Vendor deals pass all current limits.")
    end
    if not stats.vendorReasons then
        lines[#lines + 1] = L("Run Full scan for a breakdown by strategy.")
    end
    local first = rejectionLines(lines, stats.vendorReasons, NO_VENDOR)
    local t = F.Market.thresholds(F.db.settings)
    lines[#lines + 1] = string.format(
        L("Current minimums   ·   %s per unit   ·   %s total   ·   %s%% return"),
        U.plainMoney(math.max(1, t.vendorMinProfit)),
        U.plainMoney(t.vendorMinDeal),
        string.format("%.14g", t.vendorMinROI * 100)
    )
    return lines, first
end

function UI.noVendorText(stats)
    return table.concat(vendorLines(stats), "\n")
end

local function resaleLines(stats)
    stats = stats or {}
    local header = string.format(
        L("Last full scan   ·   %s with sales data   ·   %s resale deals"),
        stats.salesReady or "—",
        stats.resaleDeals or "—"
    )
    local lines = { UI.paint("white", header) }
    if not stats.resaleReasons then
        lines[#lines + 1] = stats.reasons and next(stats.reasons) and L("Rejections across all strategies")
            or L("Run Full scan for a breakdown by strategy.")
    end
    local first = rejectionLines(lines, stats.resaleReasons or stats.reasons, NO_RESALE)
    if (stats.slowGear or 0) > 0 then
        lines[#lines + 1] =
            string.format(L("%d gear items have too little recent demand for a resale estimate."), stats.slowGear)
    end
    if (stats.salesReady or 0) == 0 and stats.resaleReasons and next(stats.resaleReasons) then
        lines[#lines + 1] = L("No sales have been measured yet. Collect two complete scans to qualify resale deals.")
    end
    local onePair = stats.onePair or 0
    if onePair > 0 and onePair * 2 >= (stats.salesReady or 0) then
        lines[#lines + 1] = string.format(
            L("%d items were measured over one pair of scans. Resale is capped at two units for each."),
            onePair
        )
    end
    local t = F.Market.thresholds(F.db.settings)
    lines[#lines + 1] = string.format(
        L("Current minimums   ·   %s profit   ·   %s%% return"),
        U.plainMoney(t.minProfit),
        string.format("%.14g", t.minROI * 100)
    )
    lines[#lines + 1] = string.format(
        L("Budget   ·   %s per deal   ·   %s per item including stock"),
        U.plainMoney(F.Deals.budget()),
        U.plainMoney(F.Deals.itemBudget())
    )
    return lines, first
end

function UI.noResaleText(stats)
    return table.concat(resaleLines(stats), "\n")
end

function UI.reviewLines(vendor)
    local last = F.Scan.last
    local stats = last and last.scope == F.Engine.scope() and last.stats
    local counts = stats and stats[vendor and "vendorReasons" or "resaleReasons"]
    if not counts or not next(counts) then
        return
    end
    local lines, first = (vendor and vendorLines or resaleLines)(stats)
    if not first then
        return
    end
    local reason = table.remove(lines, first)
    table.insert(
        lines,
        1,
        L("Select an item") .. "  ·  " .. UI.paint("white", L("Last full scan")) .. "  ·  " .. reason
    )
    return lines
end

-- The model's other pages (renderPage), at the window's 0.82: an input row on top, the table, the
-- detail (UI.buildInsight) and a row of buttons at the foot, all 8 apart.
UI.PAGE_GAP, UI.PAGE_ROW, UI.PAGE_BUTTON = 10, 33, 90
UI.PAGE_SIZE = { row = 35.25, head = 31 }
-- The row of the post fields (their names above, 40 + 7 + 10.5 in the model) and the pages that
-- line their buttons up with it (.pbuttons.even), so the chart card sits at one height; a field 70.
UI.PAGE_FOOT, UI.POST_CELL = 47, 57

-- One button of a page's row: 33 high, at least 90 wide (the model's 40 and 110).
local function rowButton(b)
    b.labelHeight = UI.PAGE_ROW
    b:SetHeight(UI.PAGE_ROW)
    -- The label measured again at the row's height; never under the model's 110 (x 0.82).
    if b.fitWidth then
        b.fitWidth()
    end
    local w = tonumber((b:GetWidth())) or tonumber(rawget(b, "width")) or 0
    if w < UI.PAGE_BUTTON then
        b:SetWidth(UI.PAGE_BUTTON)
    end
    b:ClearAllPoints()
end

-- The model's pageButtons(): `left` from the left edge of the page `p`, `right` from its right edge
-- in their order, the last one the primary (filled violet). `mid`, a frame, sits between them.
function UI.buttonRow(p, left, right, mid)
    for i, b in ipairs(left or {}) do
        rowButton(b)
        if i == 1 then
            b:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
        else
            b:SetPoint("LEFT", left[i - 1], "RIGHT", 8, 0)
        end
    end
    right = right or {}
    for i = #right, 1, -1 do
        local b = right[i]
        rowButton(b)
        if i == #right then
            b:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
            if UI.theme and UI.theme.variant then
                UI.theme.variant(b, "primary", true)
            end
        else
            b:SetPoint("RIGHT", right[i + 1], "LEFT", -8, 0)
        end
    end
    if mid then
        mid:ClearAllPoints()
        mid:SetHeight(UI.PAGE_ROW)
        mid:SetPoint("BOTTOMRIGHT", right[1] or p, right[1] and "BOTTOMLEFT" or "BOTTOMRIGHT", right[1] and -10 or 0, 0)
    end
end

-- The model's .addrow: one field across the page, a grey hint in it while it is empty.
function UI.inputRow(p, hintText)
    local e = editbox(p, 200)
    e:ClearAllPoints()
    e:SetPoint("TOPLEFT", p, "TOPLEFT", 6, 0)
    e:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    e:SetHeight(UI.PAGE_ROW)
    e.fitSearch = UI.theme.searchControl(e, "item")
    local ghost = e:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    ghost:SetPoint("LEFT", e, "LEFT", 6, 0)
    ghost:SetText(L(hintText))
    if UI.theme and UI.theme.face then
        ghost:SetFontObject(UI.theme.face("ForeverFlipFieldHint", 12, UI.theme.rgb.dim))
    end
    local function paint()
        -- ElvUI or EllesmereUI styles the field instead of us: there is no ffField then.
        local field = rawget(e, "ffField")
        ghost:SetShown((e:GetText() or "") == "" and not (field and field.typing))
    end
    local function changed()
        paint()
        if e.onEntryChanged then
            e:onEntryChanged()
        end
    end
    if e:GetScript("OnTextChanged") then
        e:HookScript("OnTextChanged", changed)
    else
        e:SetScript("OnTextChanged", changed)
    end
    e.ghost = ghost
    paint()
    return e
end

-- The frame of a page's table: under `top` pixels (the input row), over the buttons and, with
-- `detail`, the insight card.
function UI.pageList(p, top, detail, foot)
    local list = CreateFrame("Frame", nil, p)
    local bottom = (foot or UI.PAGE_ROW) + UI.PAGE_GAP + (detail and (UI.DEAL_DETAIL + UI.PAGE_GAP) or 0)
    list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -(top or 0))
    list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, bottom)
    if UI.theme and UI.theme.panel then
        UI.theme.panel(list, UI.theme.rgb.panel, UI.theme.rgb.line)
    end
    return list
end

-- Locals the page files (UI*.lua, loaded after this file) share.
UI.shared = {}
UI.shared.F = F
UI.shared.U = U
UI.shared.L = L
UI.shared.MESSAGES = MESSAGES
UI.shared.text = text
UI.shared.button = button

-- A Duration button's label: its hours on this client (Trade.DURATION_HOURS), or Auto.
-- The model's cells: "2 h", "8 h", "24 h", "Auto".
function UI.durationLabel(d)
    return d == 0 and "Auto" or string.format(L("%d h"), F.Trade.DURATION_HOURS[d])
end
function UI.setDuration(d)
    if F.db.settings.duration ~= d then
        F.db.settings.duration = d
        F.Scan.onSettings(true)
    end
end
UI.shared.editbox = editbox
UI.shared.hint = UI.tip
UI.shared.icon = icon
UI.shared.nameOf = nameOf
UI.shared.atlas = atlas
UI.shared.table_ = table_
UI.shared.dropSelection = dropSelection
UI.shared.footer = footer

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.describeTexture = describeTexture
UI.common.button = button
UI.common.editbox = editbox
UI.common.nativeCategoryButton = nativeCategoryButton
UI.common.nativeTexture = nativeTexture
