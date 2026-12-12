-- Auction Codex's simple mode: a small window beside the auction house with the three everyday
-- jobs (buy, sell, my auctions) and one big button for each, and the welcome page of the first
-- opening. Expert mode is the Auction Codex tab. The buttons do what the tab's buttons do (F.Trade,
-- F.Deals); nothing is bought, posted or cancelled without a click. Its look is the game's own, as
-- the tab's: the portrait window, red buttons, the auction house's list art.
local UI = AuctionCodex.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local MESSAGES = S.MESSAGES
local icon = S.icon
local nameOf = S.nameOf
local button = S.button
local inset = S.inset
local text = S.text

-- As tall as the auction house (800 x 538), so the two stand as one pair of windows.
-- Reserve a dedicated status line below the scrollable list.
-- The model's .swin (its CSS sizes): 16 in at the sides; the header to 56, the tabs 37 high with 10
-- under them, Full scan and Check all 36 high with 10 under them, rows of 38, the status line 34
-- high and the big button 50 high, 16 over the foot.
local WIDTH, HEIGHT, ROWS, ROW = 400, 538, 7, 38
local PAD, TABS_TOP, TOOLS_TOP = 16, 56, 103
local LIST_TOP = 149
-- The theme's face for one of the game's fonts, so no text in this window keeps the game's own.
local function face(name)
    return UI.theme and UI.theme.fontName(name) or name
end
local LOGO = "Interface\\AddOns\\AuctionCodex\\Media\\Logo"

-- A button of the game's, that redraws the window after its click.
local function action(parent, caption, width, onClick)
    return button(parent, caption, width, function(self)
        onClick(self)
        UI.refresh()
    end)
end

-- A movable window with the frame the auction house itself has: portrait, title, close button.
local function window(name, width, height, title)
    local w = CreateFrame("Frame", name, UIParent, "PortraitFrameTemplate")
    w:SetSize(width, height)
    w:SetFrameStrata("HIGH")
    w:SetClampedToScreen(true)
    w:EnableMouse(true)
    w:SetMovable(true)
    w:RegisterForDrag("LeftButton")
    local portrait = rawget(w, "PortraitContainer")
    if portrait and portrait.portrait then
        portrait.portrait:SetTexture(LOGO)
    end
    local bar = rawget(w, "TitleContainer")
    local caption = bar and bar.TitleText
    if not caption then
        caption = text(w, "GameFontNormal")
        caption:SetPoint("TOP", w, "TOP", 0, -5)
    end
    caption:SetText(title)
    if UI.theme and not bar then
        caption:Hide() -- the wordmark is the title
    end
    -- Our own handler: the template's goes through the game's panel manager.
    local close = rawget(w, "CloseButton")
    if not close then
        close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
        close:SetSize(24, 24)
        close:SetPoint("TOPRIGHT", w, "TOPRIGHT", -4, -4)
    end
    w.close = close
    close:SetScript("OnClick", function()
        w:Hide()
    end)
    w:SetScript("OnDragStart", w.StartMoving)
    w:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetLeft(), self:GetTop()
        if x and y and self.remember then
            F.db.settings[self.remember] = { x = x, y = y }
        end
    end)
    UI.skin("window", w)
    UI.padWindow(w)
    return w
end

-- The auction house's height and scale, whatever the player or another add-on made them.
local function matchHouse(w)
    local house = AuctionHouseFrame
    if not house then
        return
    end
    local _, height = house:GetSize()
    if U.finite(height) and height >= HEIGHT then
        w:SetHeight(height)
    end
    local own = house.GetEffectiveScale and house:GetEffectiveScale()
    local root = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
    if U.finite(own) and U.finite(root) and own > 0 and root > 0 then
        w:SetScale(own / root)
    end
end

local function place(w)
    matchHouse(w)
    local at = F.db.settings[w.remember]
    w:ClearAllPoints()
    local win = UI.win and UI.win.frame
    if type(at) == "table" then
        w:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at.x, at.y)
    elseif win and win:IsShown() then
        w:SetPoint("TOPLEFT", win, "TOPRIGHT", 8, 0)
    elseif AuctionHouseFrame then
        w:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 8, 0)
    else
        w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

-- Modes -------------------------------------------------------------------------------------------
function UI.simpleMode()
    return F.db.settings.mode ~= "expert"
end

-- As the model: Simple mode keeps our window on its Buy tab (the game's Buy page inside it, never
-- the game's own window) and opens the small window beside it; Expert mode closes the small one
-- and goes back to Auction Codex's page.
function UI.setMode(mode)
    F.db.settings.mode = mode == "expert" and "expert" or "simple"
    if UI.simpleMode() then
        -- Away from the auction house the choice is only kept: the window comes with the house.
        if F.AH.isOpen() then
            UI.win.show("buy")
            UI.showSimple()
        end
        return
    end
    if UI.simple then
        UI.simple:Hide()
    end
    if F.AH.isOpen() then
        UI.win.show("codex")
    end
end

-- Welcome -----------------------------------------------------------------------------------------
local STEPS = {
    { "guide-scan", "1. Scan", "Auction Codex reads the whole auction house, once in 15 minutes." },
    { "guide-coins", "2. Buy", "It lists lots cheaper than what they sell for. You check and buy." },
    { "guide-bag", "3. Sell", "It prices your items and posts them, one click each." },
}

function UI.showWelcome()
    local w = UI.welcomeFrame
    if not w then
        w = window("AuctionCodexWelcome", 460, 420, L("Welcome to Auction Codex"))
        w:SetFrameStrata("DIALOG")
        w:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        local page = inset(w, "auctionhouse-background-index")
        page:SetPoint("TOPLEFT", w, "TOPLEFT", 6, -64)
        page:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -6, 40)
        for i, step in ipairs(STEPS) do
            local y = -16 - (i - 1) * 60
            local picture = page:CreateTexture(nil, "ARTWORK")
            UI.theme.asset(picture, step[1])
            picture:SetSize(36, 36)
            picture:SetPoint("TOPLEFT", page, "TOPLEFT", 16, y)
            local head = text(page, "GameFontNormalLarge")
            head:SetPoint("TOPLEFT", page, "TOPLEFT", 64, y)
            head:SetText(L(step[2]))
            local body = page:CreateFontString(nil, "OVERLAY", face("GameFontHighlightSmall"))
            body:SetJustifyH("LEFT")
            body:SetPoint("TOPLEFT", page, "TOPLEFT", 64, y - 20)
            body:SetPoint("RIGHT", page, "RIGHT", -14, 0)
            body:SetText(L(step[3]))
        end
        local promise = page:CreateFontString(nil, "OVERLAY", face("GameFontDisableSmall"))
        promise:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -206)
        promise:SetPoint("RIGHT", page, "RIGHT", -16, 0)
        promise:SetJustifyH("LEFT")
        promise:SetText(
            L(
                "Nothing is bought, posted or cancelled without your click. Sales speed is learned from your own scans, so it fills in over the first days."
            )
        )
        local ask = text(page, "GameFontNormal")
        ask:SetPoint("BOTTOM", page, "BOTTOM", 0, 14)
        ask:SetText(L("How do you want to work? You can switch at any time."))
        w.simpleChoice = action(w, "Simple mode", 180, function()
            w:Hide()
            UI.setMode("simple")
        end)
        w.simpleChoice:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 8, 9)
        w.expertChoice = action(w, "Expert mode", 180, function()
            w:Hide()
            UI.setMode("expert")
        end)
        w.expertChoice:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -8, 9)
        UI.welcomeFrame = w
    end
    w:Show()
end

-- The auction house opened (UI.attach): the welcome the first time, else the window of the mode.
function UI.auctionHouseShown()
    -- The game's own window in the Auction Codex look, each time it opens (frames made since).
    if UI.theme then
        pcall(UI.theme.house)
    end
    -- The auction house always opens on Auction Codex's own window (the maintainer's choice, as the
    -- model does); the simple window is a choice for the visit, made with the header's button.
    if F.db.introSeen then
        F.db.settings.mode = "expert"
        if UI.simple then
            UI.simple:Hide()
        end
        UI.win.show("codex")
        return
    end
    F.db.introSeen = true
    UI.showWelcome()
end

function UI.auctionHouseClosed()
    UI.win.hide()
    if UI.simple then
        UI.simple:Hide()
    end
    if UI.welcomeFrame then
        UI.welcomeFrame:Hide()
    end
end

-- The simple window --------------------------------------------------------------------------------
local state = { tab = "buy", offset = 0 }
UI.simpleState = state

local function dealRows()
    local out = {}
    for _, d in ipairs(F.Deals.list) do
        -- As the model's row: the name and how many, what the deal costs, its state under it.
        out[#out + 1] = {
            key = d.key,
            link = d.link,
            qty = d.qty or 1,
            detail = UI.dealStateText and UI.dealStateText(d)
                or string.format(L("Buy %d for %s"), d.qty or 1, U.money(d.cost or 0)),
            value = U.money(d.cost or 0),
            good = true,
        }
    end
    return out
end

local function sellRows(list)
    local out, counts = {}, F.Trade.bagCounts()
    for _, item in ipairs(list) do
        -- What a click posts at; without a fresh price the Sell page's estimate, marked "~".
        local price = F.Trade.clickPrice(item)
        local quote = not price and F.Trade.quote(item.key, item.id)
        local guess = quote and U.finite(quote.post) and quote.post > 0 and "~ " .. U.money(quote.post)
        out[#out + 1] = {
            key = item.key,
            link = item.link,
            detail = string.format(L("%d in your bags"), counts[item.key] or 0),
            value = price and U.money(price) or guess or L("price not checked"),
            good = price ~= nil,
        }
    end
    return out
end

local STATUS = { sold = "sold", undercut = "undercut", cheapest = "cheapest", alone = "only yours" }

local function auctionRows()
    local out = {}
    for _, a in ipairs(F.Trade.owned or {}) do
        local status = F.Trade.ownedStatus(a)
        out[#out + 1] = {
            key = a.key or ("i:" .. a.id),
            link = a.link,
            detail = string.format(L("%d at %s each"), a.qty, U.money(a.price or 0)),
            value = (status == "undercut" and UI.C.bad or UI.C.good) .. L(STATUS[status] or "not checked") .. "|r",
            good = status ~= "undercut",
        }
    end
    return out
end

local TABS = {
    { id = "buy", label = "Buy", amount = "Profit", rows = dealRows, empty = "No deals yet. Scan the auction house." },
    { id = "sell", label = "Sell", amount = "Price each", rows = sellRows, empty = "Nothing in your bags to post." },
    { id = "auctions", label = "My auctions", amount = "Status", rows = auctionRows, empty = "You have no auctions." },
}

local function tabOf(id)
    for _, t in ipairs(TABS) do
        if t.id == id then
            return t
        end
    end
    return TABS[1]
end

-- What the services see while this window is the one in use (Engine.screen).
function UI.simpleScreen(screen)
    local w = UI.simple
    if not (w and w:IsShown()) then
        return false
    end
    screen.frame, screen.shown, screen.simple = true, true, true
    screen.section = state.tab == "buy" and "deals" or state.tab == "sell" and "sell" or "auctions"
    screen.filter, screen.selected, screen.selectedAt = "all", state.selected, state.selectedAt
    screen.buyHoverKey, screen.vendorOrder, screen.order = state.hover, nil, nil
    screen.pointer = w.IsMouseOver and w:IsMouseOver() and true or false
    return true
end

local function select_(key)
    local op = F.Trade.op
    if op and op.key ~= key and (op.state == "quote" or op.state == "quoted") then
        F.Trade.cancel() -- Confirm must never buy an item other than the selected one
    end
    state.selected, state.selectedAt = key, F.Engine.clock()
    if state.tab == "buy" and key then
        F.Trade.prepareBuy(key)
    end
end

-- A deal picked for the player (the buy keys) is highlighted here too.
F.Engine.listen("select", function(key)
    local w = UI.simple
    if w and w:IsShown() and state.tab == "buy" then
        state.selected, state.selectedAt = key, F.Engine.clock()
    end
end)

local function say(why)
    if why then
        F.Engine.notify(why)
    end
end

local function primary()
    if state.tab == "buy" then
        if state.selected then
            UI.buyDeal(state.selected)
        end
    elseif state.tab == "sell" then
        local _, why = F.Trade.postAll(true)
        say(why)
    else
        local _, why = F.Trade.cancelNextUndercut()
        say(why)
    end
end

-- Check all, as on the tab: every entry of the open list is searched again, one after another; Stop
-- while that (or anything else queued) runs.
local function secondary()
    if F.Deals.stoppingWork() then
        F.Deals.stopAll()
        UI.refresh()
        return
    end
    local keys = {}
    if state.tab == "auctions" then
        keys = F.Trade.ownedKeys()
    else
        for _, e in ipairs(state.tab == "sell" and F.Trade.toPostAll(true) or F.Deals.list) do
            keys[#keys + 1] = e.key
        end
    end
    if #keys > 0 then
        F.Engine.message = nil
        local scope = state.tab == "buy" and "deals:all" or state.tab
        F.Deals.startBatch(scope, keys, state.tab == "buy")
        F.Engine.changed()
        UI.refresh()
    end
end

-- Tabs share the merchant tab's normal and selected plates.
-- A segment of the model's .seg: the open one on the panel grey in a grey edge, white; the others
-- bare and muted.
local function paintTab(b, on)
    local th = UI.theme
    if not (th and rawget(b, "segFill")) then
        if th then
            th.tab(b, on)
        end
        return
    end
    b.segFill:SetShown(on)
    for _, e in ipairs(b.segEdges) do
        e:SetShown(on)
    end
    local c = on and th.rgb.white or th.rgb.muted
    b.label:SetTextColor(c[1], c[2], c[3])
end

local function tabButton(parent, width, caption, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 31)
    local label = text(b, "GameFontNormal")
    label:SetPoint("CENTER", b, "CENTER", 0, 0)
    label:SetText(caption)
    b.label = label
    if UI.theme then
        local th = UI.theme
        label:SetFontObject(th.face("CodexSegment", 13, th.rgb.muted))
        b.segFill = th.rect(b, "BACKGROUND", 1, th.rgb.panel2)
        b.segFill:SetAllPoints(b)
        b.segEdges = {}
        for _, side in ipairs({
            { "TOPLEFT", "TOPRIGHT", true },
            { "BOTTOMLEFT", "BOTTOMRIGHT", true },
            { "TOPLEFT", "BOTTOMLEFT" },
            { "TOPRIGHT", "BOTTOMRIGHT" },
        }) do
            local e = th.rect(b, "BORDER", 0, th.rgb.hair)
            if side[3] then
                e:SetHeight(1)
            else
                e:SetWidth(1)
            end
            e:SetPoint(side[1], b, side[1], 0, 0)
            e:SetPoint(side[2], b, side[2], 0, 0)
            b.segEdges[#b.segEdges + 1] = e
        end
        local hover = th.rect(b, "HIGHLIGHT", 0, th.rgb.white, 0.03)
        hover:SetAllPoints(b)
    else
        UI.theme.tab(b, false)
    end
    b:SetScript("OnClick", function()
        F.Engine.input()
        onClick()
        UI.refresh()
    end)
    return b
end

-- Shift-click, as on the game's own items: into the chat line while one is typed, else the item's
-- name goes into the auction house's search box and the Buy tab searches for it.
local function lookUp(key, link)
    local item = U.parseKey(key)
    local itemLink = link or (item and select(2, U.itemInfo(item.id)))
    if F.Compat.typingChat() then
        if itemLink then
            F.Compat.insertLink(itemLink)
        end
        return
    end
    local name = U.linkName(itemLink) or (item and U.itemInfo(item.id))
    if not name or not F.AH.isOpen() then
        return
    end
    UI.win.show("buy") -- the game's Buy page inside our window
    local bar = AuctionHouseFrame and rawget(AuctionHouseFrame, "SearchBar")
    local box = bar and rawget(bar, "SearchBox")
    if box then
        box:SetText(name)
    end
    F.AH.playerBrowse(name)
end

local function createRow(page, i)
    local r = CreateFrame("Button", nil, page)
    r:SetSize(WIDTH - PAD * 2 - 14, ROW) -- room on the right for the scrollbar
    r:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -LIST_TOP - (i - 1) * ROW)
    -- The model's .srow: no stripes; a faint light on hover; the selected row on the accent's soft
    -- fill with a 3 px accent bar at its left.
    local th = UI.theme
    local hover = th.rect(r, "HIGHLIGHT", 0, th.rgb.white, 0.04)
    hover:SetAllPoints(r)
    local mark = CreateFrame("Frame", nil, r)
    mark:SetAllPoints(r)
    local fill = th.rect(mark, "BACKGROUND", 0, th.rgb.accentSoft)
    fill:SetAllPoints(mark)
    local bar = th.rect(mark, "ARTWORK", 0, th.rgb.blue)
    bar:SetWidth(3)
    bar:SetPoint("TOPLEFT", mark, "TOPLEFT", 0, 0)
    bar:SetPoint("BOTTOMLEFT", mark, "BOTTOMLEFT", 0, 0)
    r.mark = mark
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(28, 28)
    r.icon:SetPoint("LEFT", r, "LEFT", 8, 0)
    th.itemRim(r, r.icon)
    -- At the right the figure (13.5 px) over a small line (11.5 px): the deal's state, the count.
    r.value = text(r, "GameFontHighlight")
    r.value:SetFontObject(th.face("CodexSimpleValue", 13, th.rgb.white))
    r.value:SetPoint("TOPRIGHT", r, "TOPRIGHT", -8, -4)
    r.value:SetJustifyH("RIGHT")
    r.detail = text(r, "GameFontDisableSmall")
    r.detail:SetFontObject(th.face("CodexSimpleDetail", 11, th.rgb.soft))
    r.detail:SetPoint("TOPRIGHT", r.value, "BOTTOMRIGHT", 0, -1)
    r.detail:SetJustifyH("RIGHT")
    r.detail:SetWordWrap(false)
    r.name = text(r, "GameFontHighlight")
    r.name:SetFontObject(th.face("CodexSimpleName", 14, th.rgb.white))
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
    r.name:SetPoint("RIGHT", r, "RIGHT", -100, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r:SetScript("OnClick", function(self)
        F.Engine.input()
        if self.key and IsModifiedClick and IsModifiedClick("CHATLINK") then
            lookUp(self.key, self.link)
            return
        end
        select_(self.key)
        UI.refresh()
    end)
    r:SetScript("OnEnter", function(self)
        if self.key then
            UI.showTooltip(self, self.key, self.link)
        end
    end)
    r:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    return r
end

local function progressBar(w)
    local back = CreateFrame("Frame", nil, w)
    back:SetPoint("TOPLEFT", w, "TOPLEFT", 8, -92)
    back:SetPoint("TOPRIGHT", w, "TOPRIGHT", -8, -92)
    back:SetHeight(20)
    local bar = CreateFrame("StatusBar", nil, back)
    bar:SetPoint("TOPLEFT", back, "TOPLEFT", 2, -2)
    bar:SetPoint("BOTTOMRIGHT", back, "BOTTOMRIGHT", -2, 2)
    UI.theme.editor(back)
    UI.theme.progress(bar)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar.text = bar:CreateFontString(nil, "OVERLAY", face("GameFontHighlightSmall"))
    bar.text:SetPoint("LEFT", bar, "LEFT", 6, 0)
    bar.text:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
    bar.text:SetWordWrap(false)
    bar.back = back
    return bar
end

-- Prices are read as soon as the Sell tab shows its items, so the first press already posts.
local function readSellPrices(list)
    if not list or not F.AH.isOpen() then
        state.asked = nil
        return
    end
    state.asked = state.asked or {}
    local now, due = F.Engine.clock(), {}
    for _, item in ipairs(list) do
        if now - (state.asked[item.key] or -1000) > 300 then
            state.asked[item.key] = now
            due[#due + 1] = item
        end
    end
    if #due > 0 then
        F.Trade.readPrices(due)
    end
end

-- The game takes one post for each press of a button or key, never several. A notch of the wheel
-- over the button counts as a press, so while the mouse is there rolling posts item after item. The
-- binding is a temporary one of our own frame: nothing in the player's key bindings changes.
local function wheelPost(w)
    local press = CreateFrame("Button", "AuctionCodexWheelPost", w)
    press:RegisterForClicks("AnyDown")
    press:SetScript("OnClick", function()
        w.main:Click()
    end)
    local function fighting()
        return InCombatLockdown and InCombatLockdown()
    end
    function w.holdWheel()
        if state.tab ~= "sell" or fighting() or not SetOverrideBindingClick then
            return
        end
        w:EnableMouseWheel(false) -- or the window would take the wheel to scroll its list
        for _, key in ipairs({ "MOUSEWHEELUP", "MOUSEWHEELDOWN" }) do
            SetOverrideBindingClick(press, true, key, "AuctionCodexWheelPost", "LeftButton")
        end
        if GameTooltip then
            GameTooltip:SetOwner(w.main, "ANCHOR_TOP")
            GameTooltip:SetText(L("Roll the mouse wheel here: one item is posted per notch."), 1, 1, 1, 1, true)
            UI.tipShow(GameTooltip)
        end
    end
    function w.releaseWheel()
        w:EnableMouseWheel(true)
        if ClearOverrideBindings and not fighting() then
            ClearOverrideBindings(press)
        end
        if GameTooltip then
            GameTooltip:Hide()
        end
    end
    -- Bindings cannot be cleared once combat locks them: this event comes just before.
    press:SetScript("OnEvent", function()
        w.releaseWheel()
    end)
    press:RegisterEvent("PLAYER_REGEN_DISABLED")
    w.wheelPress = press
end

local function createSimple()
    local w = window("AuctionCodexSimple", WIDTH, HEIGHT, "Auction Codex")
    w.remember = "simpleAt"
    local page = CreateFrame("Frame", nil, w)
    page:SetAllPoints(w)
    local th = UI.theme
    -- The model's header: the emblem 34, the wordmark at 16 px beside it, no rule under it.
    if rawget(w, "codexEmblem") then
        w.codexEmblem:ClearAllPoints()
        w.codexEmblem:SetSize(34, 34)
        w.codexEmblem:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -12)
    end
    if rawget(w, "codexRule") then
        w.codexRule:Hide()
    end
    if rawget(w, "codexHeaderLow") then
        w.codexHeaderLow:Hide()
    end
    if rawget(w, "codexMark") then
        local mark = w.codexMark
        mark:SetFont(th.INTER_BOLD, 16, "")
        mark:ClearAllPoints()
        mark:SetSize(220, 20)
        if mark.SetJustifyV then
            mark:SetJustifyV("MIDDLE")
        end
        mark:SetPoint("LEFT", w.codexEmblem, "RIGHT", 10, 0)
    end
    -- The tabs: one dark bar (.seg) with the three segments in it.
    local seg = CreateFrame("Frame", nil, page)
    seg:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -TABS_TOP)
    seg:SetSize(WIDTH - PAD * 2, 37)
    th.box(seg, "BACKGROUND", 0, "editor")
    w.tabs = {}
    local third = (WIDTH - PAD * 2 - 6 - 4) / #TABS
    for i, t in ipairs(TABS) do
        local b = tabButton(seg, third, L(t.label), function()
            state.tab, state.offset = t.id, 0
            F.Engine.message = nil -- the last tab's news
            select_(nil)
        end)
        b:SetPoint("TOPLEFT", seg, "TOPLEFT", 3 + (i - 1) * (third + 2), -3)
        w.tabs[t.id] = b
    end
    -- Full scan and Check all, the plain button with their icons, 8 apart.
    local half = (WIDTH - PAD * 2 - 8) / 2
    w.scan = action(page, "Full scan", half, function()
        UI.scanClick()
    end)
    w.scan:SetHeight(36)
    w.scan:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -TOOLS_TOP)
    w.second = action(page, "Check all", half, secondary)
    w.second:SetHeight(36)
    w.second:SetPoint("TOPRIGHT", w, "TOPRIGHT", -PAD, -TOOLS_TOP)
    for _, b in ipairs({ w.scan, w.second }) do
        b.labelHeight = 36
        th.variant(b, "plain", true)
    end
    th.buttonIcon(w.scan, "search")
    th.buttonIcon(w.second, "check")
    -- The status line over the big button (.sstatus): 12.5 px, muted, two lines at most.
    w.say = text(w, "GameFontHighlightSmall")
    w.say:SetFontObject(th.face("CodexSimpleStatus", 12, th.rgb.muted))
    w.say:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", PAD + 2, PAD + 50)
    w.say:SetPoint("RIGHT", w, "RIGHT", -PAD - 2, 0)
    w.say:SetHeight(34)
    w.say:SetJustifyH("LEFT")
    w.say:SetWordWrap(true)
    w.sub = text(w, "GameFontHighlightSmall")
    w.sub:Hide() -- the house is in our window's header
    -- The scan's progress is read from this bar (its text and value) but the model draws none.
    w.progress = progressBar(w)
    w.progress.back:ClearAllPoints()
    w.progress.back:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 8, 54)
    w.progress.back:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -8, 54)
    w.progress.back:SetAlpha(0)
    local header = CreateFrame("Frame", nil, page)
    header:SetSize(WIDTH - PAD * 2 - 14, 1)
    header:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -LIST_TOP + 1)
    -- The model has no column names over the list: they stay out of sight.
    w.column = text(header, "GameFontNormalSmall")
    w.column:SetPoint("LEFT", header, "LEFT", 6, 0)
    w.column:SetAlpha(0)
    w.amount = text(header, "GameFontNormalSmall")
    w.amount:SetPoint("RIGHT", header, "RIGHT", -8, 0)
    w.amount:SetAlpha(0)
    local function wheel(_, delta)
        state.offset = math.max(0, state.offset - delta)
        UI.refresh()
    end
    w.bar = UI.scrollBar(page, header, ROWS * ROW, function(offset)
        state.offset = offset
        UI.refresh()
    end, wheel)
    w.rows = {}
    for i = 1, ROWS do
        w.rows[i] = createRow(page, i)
    end
    w:EnableMouseWheel(true)
    w:SetScript("OnMouseWheel", wheel)
    w.empty = page:CreateFontString(nil, "OVERLAY", face("GameFontDisableLarge"))
    w.empty:SetPoint("TOPLEFT", w, "TOPLEFT", PAD + 14, -LIST_TOP - 90)
    w.empty:SetPoint("RIGHT", w, "RIGHT", -PAD - 14, 0)
    -- The engine's news goes in the status line (UI.status says it); this one stays empty.
    w.message = page:CreateFontString(nil, "OVERLAY", face("GameFontNormalSmall"))
    w.message:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 10, 8)
    w.message:SetPoint("RIGHT", page, "RIGHT", -10, 0)
    w.message:SetJustifyH("CENTER")
    w.message:SetAlpha(0)

    -- Expert mode is the header's button beside the close button, as in the model.
    w.expert = action(w, "Expert mode", 34, function()
        UI.setMode("expert")
    end)
    w.expert:SetSize(34, 34)
    w.expert:SetText("")
    w.expert:SetPoint("TOPRIGHT", w, "TOPRIGHT", -PAD - 34 - 10, -12)
    -- The close button as the model's: a 34 px square with the cross.
    if w.close then
        w.close:ClearAllPoints()
        w.close:SetSize(34, 34)
        w.close:SetPoint("TOPRIGHT", w, "TOPRIGHT", -PAD, -12)
        th.box(w.close, "BACKGROUND", 0, "chip")
    end
    UI.tip(w.expert, nil, "Expert mode: the full Auction Codex tab", "ANCHOR_BOTTOM")
    if UI.theme and UI.theme.glyph then
        UI.theme.glyph(w.expert, "layout-grid", 15)
    end
    -- The big button across the whole width.
    w.main = action(w, "Buy", WIDTH - PAD * 2, primary)
    w.main:SetHeight(50)
    w.main.labelHeight = 50
    w.main.codexSize = 15 -- the model's 17 px caption
    th.variant(w.main, "primary", true)
    w.main:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", PAD, PAD)
    w.main:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -PAD, PAD)
    wheelPost(w)
    -- The button is greyed while a post is on its way: the wheel must still be held and released.
    if w.main.SetMotionScriptsWhileDisabled then
        w.main:SetMotionScriptsWhileDisabled(true)
    end
    w.main:SetScript("OnEnter", function()
        w.holdWheel()
        if state.tab == "buy" and state.selected then
            state.hover = state.selected
            F.Trade.prepareBuy(state.selected)
        end
    end)
    w.main:SetScript("OnLeave", function()
        w.releaseWheel()
        state.hover = nil
    end)
    w:SetScript("OnHide", function()
        w.releaseWheel()
        state.hover, state.asked = nil, nil
        select_(nil)
    end)
    UI.simple = w
    return w
end

function UI.showSimple()
    local w = UI.simple or createSimple()
    place(w)
    w:Show()
    UI.refresh()
end

local function advice(rows)
    local last = F.Scan.last
    if F.Scan.busy() then
        return L("Scanning the auction house...")
    elseif not last then
        return L("Start with a full scan.")
    elseif rows == 0 then
        return L("Nothing to do here right now.")
    elseif state.tab == "buy" then
        return state.selected and L("Press Buy when it is ready.") or L("Pick a deal below.")
    elseif state.tab == "sell" then
        return L("One item per click or wheel notch.")
    end
    return L("Each click cancels one undercut auction.")
end

local function refreshProgress(w)
    local line, share = UI.runningWork()
    local running = line ~= nil
    if not line then
        local cooldown = math.floor(F.Scan.cooldown())
        local last = F.Scan.last
        line = last and string.format(L("Last full scan: %s"), UI.age(last.at)) or L("No full scan yet.")
        if cooldown > 0 then
            share = math.max(0, 1 - cooldown / F.Scan.window())
            line = line
                .. "  •  "
                .. string.format(L("Full scan in %d:%02d"), math.floor(cooldown / 60), cooldown % 60)
        end
    end
    if running then
        w.progress:SetStatusBarColor(0.8, 0.6, 0.05)
    else
        w.progress:SetStatusBarColor(0.15, 0.3, 0.45)
    end
    w.progress:SetValue(share or 0)
    w.progress.text:SetText(line)
end

function UI.refreshSimple()
    local w = UI.simple
    if not (w and w:IsShown()) then
        return
    end
    -- The Sell tab's items, read from the bags once for the whole refresh.
    local list = state.tab == "sell" and F.Trade.toPostAll(true) or nil
    readSellPrices(list)
    local tab = tabOf(state.tab)
    local rows = tab.rows(list)
    state.offset = math.max(0, math.min(state.offset, #rows - ROWS))
    local found = false
    for _, e in ipairs(rows) do
        found = found or e.key == state.selected
    end
    if state.selected and not found then
        select_(nil)
    end
    -- The model's status line: the window's own line (UI.status), else what to do now.
    local status = UI.status and UI.status:GetText()
    w.say:SetText(status and status ~= "" and status or advice(#rows))
    w.sub:SetText(UI.houseName())
    refreshProgress(w)
    w.scan:SetText(F.Scan.busy() and L("Stop scan") or F.Scan.cooldown() > 0 and L("Quick scan") or L("Full scan"))
    w.scan:SetEnabled(UI.scanReady())
    for _, t in ipairs(TABS) do
        paintTab(w.tabs[t.id], t.id == state.tab)
    end
    for i, r in ipairs(w.rows) do
        local e = rows[i + state.offset]
        if e then
            local item = U.parseKey(e.key)
            r.key, r.link = e.key, e.link
            r.icon:SetTexture(icon(item.id))
            local name = nameOf(e.key, e.link):gsub("|h%[(.-)%]|h", "|h%1|h")
            r.name:SetText(name .. (e.qty and UI.C.dim .. " ×" .. e.qty .. "|r" or ""))
            r.detail:SetText(e.detail)
            r.value:SetText(e.value)
            r.mark:SetShown(e.key == state.selected)
            r:Show()
        else
            r.key, r.link = nil, nil
            r:Hide()
        end
    end
    w.bar.update(state.offset, #rows, ROWS)
    w.column:SetText(
        #rows > ROWS
                and string.format(
                    "%s " .. UI.C.dim .. "(%d-%d / %d)|r",
                    L("Item"),
                    state.offset + 1,
                    state.offset + ROWS,
                    #rows
                )
            or L("Item")
    )
    w.amount:SetText(L(tab.amount))
    w.empty:SetText(L(tab.empty))
    w.empty:SetShown(#rows == 0)
    local message = F.Engine.message
    if message and F.Engine.clock() - (F.Engine.messageAt or 0) < 20 then
        w.message:SetText(L(MESSAGES[message] or message))
    else
        w.message:SetText("")
    end

    local stop = F.Deals.stoppingWork()
    w.second:SetText(L(stop and "Stop" or "Check all"))
    w.second:SetEnabled(
        stop and true or #rows > 0 and F.AH.isOpen() and not F.Trade.busy() and not F.Scan.blocking() and true or false
    )
    if state.tab == "buy" then
        local caption, ready = UI.buyState(state.selected and F.Deals.get(state.selected))
        w.main:SetText(caption)
        w.main:SetEnabled(ready)
    elseif state.tab == "sell" then
        w.main:SetText(
            F.Trade.postReady(list) and string.format(L("Post next (%d)"), #list) or L("Check prices, then post")
        )
        w.main:SetEnabled(#list > 0 and not F.Trade.posting and F.Trade.wayReady())
    else
        local n = #F.Trade.undercutList()
        w.main:SetText(string.format(L("Cancel undercut (%d)"), n))
        w.main:SetEnabled(n > 0)
    end
end
