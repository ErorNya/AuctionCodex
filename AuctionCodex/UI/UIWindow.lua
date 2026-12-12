-- Auction Codex's own window, as other auction addons have it: a frame of ours on UIParent that the
-- player drags by its header, the web model's header on top (the emblem and wordmark, the house's
-- tabs Buy, Sell and Auctions, ours, the house, the gold, the mode and close buttons) and the pages
-- under it.
--
-- The game opens its auction house frame itself (the event is routed inside the client, not through
-- UIParent), and hiding that frame closes the auction house. So it stays shown, only out of sight:
-- while our pages are open it is see-through and shrunk to a point under our window; while one of
-- the game's tabs is open (Buy, Sell, Auctions or another addon's) it is drawn in our window's body,
-- its own header hidden. Only the widget API is used on it: its alpha, scale, strata and anchors, and
-- :Click() on its tabs.
local UI = AuctionCodex.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L

local W = {}
UI.win = W

W.HEAD = 54 -- the header row's height (the model's 66 at 0.82, the scale of the whole window)
local TAB_PAD = 18 -- the model's 20 at 0.903
-- The line icon before each header tab's name (the model's 14 px svg, 7 before the caption); the
-- addon's own tab has the emblem.
local TAB_ICON = { buy = "shopping-cart", sell = "tag", mine = "gavel", more = "chevron-down" }
local DEFAULT_SPOT = { "TOPLEFT", "TOPLEFT", 40, -90 }

local function T()
    return UI.theme
end

local function rgb()
    return T().rgb
end

-- Where the player left the window, saved in the settings.
local function spot()
    local s = F.db and F.db.settings and F.db.settings.windowPos
    if type(s) ~= "table" or type(s[3]) ~= "number" or type(s[4]) ~= "number" then
        return DEFAULT_SPOT
    end
    return s
end

local function savePlace(win)
    local point, _, relPoint, x, y = win:GetPoint(1)
    if point and x and y and F.db and F.db.settings then
        F.db.settings.windowPos = { point, relPoint or point, math.floor(x + 0.5), math.floor(y + 0.5) }
    end
end

-- The game's frame -----------------------------------------------------------------------------------
-- Our theme's pieces on it (the window surface, emblem, wordmark, lines, gold) and its own header
-- widgets (tabs, close button) are hidden while it is drawn inside our window.
local function houseTabs(house)
    local list = {}
    for _, tab in ipairs(type(house.Tabs) == "table" and house.Tabs or {}) do
        list[#list + 1] = tab
    end
    local lib = UI.tabLib
    local state = type(lib) == "table" and lib.internalState
    for _, tab in ipairs(type(state) == "table" and type(state.Tabs) == "table" and state.Tabs or {}) do
        list[#list + 1] = tab
    end
    if type(UI.tab) == "table" and UI.tab.GetObjectType and UI.tab ~= lib then
        list[#list + 1] = UI.tab
    end
    return list
end

local function houseHeader(house, shown)
    if house.GetRegions then
        for _, r in ipairs({ house:GetRegions() }) do
            if type(r) == "table" and (rawget(r, "codex") or r == rawget(house, "codexMark")) and r.SetShown then
                r:SetShown(shown)
            end
        end
    end
    local money = rawget(house, "codexMoney")
    if type(money) == "table" and money.SetShown then
        money:SetShown(shown)
    end
    local alpha = shown and 1 or 0
    local close = rawget(house, "CloseButton")
    local list = houseTabs(house)
    list[#list + 1] = close
    for _, w in ipairs(list) do
        if type(w) == "table" and w.SetAlpha then
            w:SetAlpha(alpha)
            if w.EnableMouse then
                pcall(w.EnableMouse, w, shown)
            end
        end
    end
end

-- The game's tab that shows `key` (buy, sell, mine), or another addon's tab by its index in More.
local HOUSE_TAB = { buy = "BuyTab", sell = "SellTab", mine = "AuctionsTab" }
local HOUSE_INDEX = { buy = 1, sell = 2, mine = 3 }
local function houseTab(house, key)
    local tab = rawget(house, HOUSE_TAB[key] or "")
    if type(tab) == "table" then
        return tab
    end
    return type(house.Tabs) == "table" and house.Tabs[HOUSE_INDEX[key] or 0] or nil
end

function W.placeHouse()
    local house, win = AuctionHouseFrame, W.frame
    if type(house) ~= "table" or not win or W.placing then
        return
    end
    W.placing = true
    local ok, err = pcall(function()
        if not win:IsShown() then
            if rawget(house, "codexHidden") then
                house.codexHidden = nil
                house:SetAlpha(1)
                house:SetScale(W.houseScale or 1)
                house:SetFrameStrata(W.houseStrata or "MEDIUM")
                house:ClearAllPoints()
                house:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
                house:SetSize(UI.HOUSE_W, UI.HOUSE_H)
                houseHeader(house, true)
            end
            return
        end
        if not rawget(house, "codexHidden") then
            W.houseScale = tonumber((house:GetScale())) or 1
            W.houseStrata = house.GetFrameStrata and house:GetFrameStrata() or "MEDIUM"
            house.codexHidden = true
        end
        house:ClearAllPoints()
        if W.view == "codex" then
            -- Out of sight: no click can land on it, and our window is all the player sees.
            house:SetAlpha(0)
            house:SetFrameStrata(W.houseStrata or "MEDIUM")
            house:SetScale(0.001)
            house:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
            house:SetSize(UI.HOUSE_W, UI.HOUSE_H)
        else
            -- In our body, over our window (a higher strata), its own header hidden.
            local body = W.body
            house:SetScale(1)
            house:SetAlpha(1)
            house:SetFrameStrata("HIGH")
            house:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
            house:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
            houseHeader(house, false)
        end
    end)
    W.placing = nil
    if not ok then
        F.Engine.report("AH window: " .. tostring(err))
    end
end

-- Header ---------------------------------------------------------------------------------------------
local function headerTab(parent, key, label, onClick)
    local th, C = T(), rgb()
    local b = CreateFrame("Button", nil, parent)
    b.key = key
    b:SetHeight(W.HEAD)
    local fs = b:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(th.mono("CodexHeadTab", 12, C.muted) or GameFontHighlight)
    fs:SetText(string.upper(L(label)))
    local icon = b:CreateTexture(nil, "OVERLAY")
    icon.codex = true
    -- Only the auction house's tabs and ours have an icon (the merchant's own tabs have none).
    local iw = 0
    if key == "codex" then
        icon:SetTexture("Interface\\AddOns\\AuctionCodex\\Media\\Logo")
        icon:SetSize(18, 18)
        iw = 18 + 7
    elseif TAB_ICON[key] then
        th.asset(icon, "icon-" .. TAB_ICON[key])
        icon:SetSize(13, 13)
        iw = 13 + 7
    else
        icon:Hide()
    end
    fs:SetPoint("LEFT", b, "LEFT", TAB_PAD + iw, 0)
    icon:SetPoint("RIGHT", fs, "LEFT", -7, 0)
    b.label, b.icon = fs, icon
    b:SetWidth(math.ceil(tonumber((fs:GetStringWidth())) or 60) + TAB_PAD * 2 + iw)
    -- The open tab: white text, an accent line along its foot and a faint light over it.
    local glow = th.rect(b, "BACKGROUND", 0, C.white, 0.04)
    glow:SetAllPoints()
    local line = th.rect(b, "ARTWORK", 0, C.blue)
    line:SetHeight(2)
    line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    local hover = th.rect(b, "HIGHLIGHT", 0, C.white, 0.05)
    hover:SetAllPoints()
    function b:select(on)
        glow:SetShown(on)
        line:SetShown(on)
        local c = on and C.white or C.muted
        fs:SetTextColor(c[1], c[2], c[3])
        if key ~= "codex" and TAB_ICON[key] then
            icon:SetVertexColor(c[1], c[2], c[3])
        end
    end
    b:select(false)
    b:SetScript("OnClick", onClick)
    return b
end

local function squareButton(parent, glyph, tip, onClick)
    local th, C = T(), rgb()
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(34, 34)
    th.box(b, "BACKGROUND", 0, "chip")
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon.codex = true
    th.asset(icon, glyph)
    icon:SetSize(16, 16)
    icon:SetPoint("CENTER")
    icon:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
    b.icon = icon
    local hover = th.rect(b, "HIGHLIGHT", 0, C.white, 0.06)
    hover:SetAllPoints()
    b:SetScript("OnClick", onClick)
    if tip then
        UI.tip(b, nil, tip, "ANCHOR_BOTTOM")
    end
    return b
end

-- The merchant window (UIMerchant) has the same header pieces.
W.headerTab, W.squareButton = headerTab, squareButton

-- Other addons' tabs on the game's frame, behind More: the tabs of LibAHTab (Auctionator, TSM and
-- the like use it) but ours, and a tab another addon put in the frame's own list. The game's own
-- tabs (named AuctionHouseFrame...) never are: More shows only when such an addon is running.
local function otherTabs()
    local house, list = AuctionHouseFrame, {}
    if type(house) ~= "table" then
        return list
    end
    local lib = UI.tabLib
    local ours = type(lib) == "table"
        and type(lib.GetButton) == "function"
        and select(2, pcall(lib.GetButton, lib, "AuctionCodex"))
    local seen = {}
    local function add(tab)
        if type(tab) ~= "table" or seen[tab] or tab == ours or tab == UI.tabButton or not tab.Click then
            return
        end
        seen[tab] = true
        local own = tab.GetName and tab:GetName()
        if type(own) == "string" and own:find("^AuctionHouseFrame") then
            return
        end
        local fs = tab.GetFontString and tab:GetFontString()
        local name = fs and fs:GetText()
        if type(name) ~= "string" or name == "" then
            name = tab.GetText and tab:GetText()
        end
        if type(name) == "string" and name ~= "" and name ~= "Auction Codex" then
            list[#list + 1] = { name = name, tab = tab }
        end
    end
    local state = type(lib) == "table" and lib.internalState
    for _, tab in ipairs(type(state) == "table" and type(state.Tabs) == "table" and state.Tabs or {}) do
        add(tab)
    end
    local mine = {}
    for _, key in pairs(HOUSE_TAB) do
        mine[houseTab(house, key) or false] = true
    end
    for _, tab in ipairs(type(house.Tabs) == "table" and house.Tabs or {}) do
        if not mine[tab] then
            add(tab)
        end
    end
    return list
end
W.otherTabs = otherTabs

local function moreMenu(anchor)
    local menu = W.menu
    if not menu then
        menu = CreateFrame("Frame", nil, W.frame)
        menu:SetFrameStrata("DIALOG")
        T().box(menu, "BACKGROUND", 0, "panel")
        menu.rows = {}
        W.menu = menu
    end
    if menu:IsShown() then
        menu:Hide()
        return
    end
    local list = otherTabs()
    for _, row in ipairs(menu.rows) do
        row:Hide()
    end
    local width = 180
    for i, item in ipairs(list) do
        local row = menu.rows[i]
        if not row then
            row = CreateFrame("Button", nil, menu)
            row:SetHeight(26)
            local fs = row:CreateFontString(nil, "OVERLAY")
            fs:SetFontObject(T().bodyFont() or GameFontHighlight)
            fs:SetPoint("LEFT", row, "LEFT", 12, 0)
            fs:SetJustifyH("LEFT")
            row.label = fs
            local hover = T().rect(row, "HIGHLIGHT", 0, rgb().white, 0.06)
            hover:SetAllPoints()
            menu.rows[i] = row
        end
        row.label:SetText(item.name)
        width = math.max(width, math.ceil(tonumber((row.label:GetStringWidth())) or 0) + 30)
        row:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, -4 - (i - 1) * 26)
        row:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -4, -4 - (i - 1) * 26)
        row:SetScript("OnClick", function()
            menu:Hide()
            W.show("other", item.tab)
        end)
        row:Show()
    end
    menu:SetSize(width, 8 + #list * 26)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    menu:Show()
end

local function buildHeader(win)
    local th, C = T(), rgb()
    local head = CreateFrame("Frame", nil, win)
    head:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
    head:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, 0)
    head:SetHeight(W.HEAD)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function()
        win:StartMoving()
    end)
    head:SetScript("OnDragStop", function()
        win:StopMovingOrSizing()
        savePlace(win)
    end)
    W.head = head
    local rule = th.rect(head, "ARTWORK", 0, C.line)
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 1, 0)
    rule:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", -1, 0)

    -- The brand: emblem, wordmark and the tagline under it.
    local emblem = head:CreateTexture(nil, "OVERLAY")
    emblem.codex = true
    emblem:SetTexture("Interface\\AddOns\\AuctionCodex\\Media\\Logo")
    emblem:SetSize(34, 34)
    emblem:SetPoint("LEFT", head, "LEFT", 18, 0)
    local mark = head:CreateFontString(nil, "OVERLAY")
    mark:SetFont(th.INTER_BOLD, 19, "")
    if not (mark.GetFont and mark:GetFont()) then
        mark:SetFontObject(GameFontHighlightLarge)
    end
    mark:SetText(th.wordmark())
    mark:SetPoint("TOPLEFT", emblem, "TOPRIGHT", 10, -3)
    local tagline = head:CreateFontString(nil, "OVERLAY")
    tagline:SetFontObject(th.mono("CodexTagline", 9, C.muted) or GameFontDisableSmall)
    tagline:SetText(L("THE CODE OF VALUE"))
    tagline:SetPoint("TOPLEFT", mark, "BOTTOMLEFT", 0, -5)
    W.mark, W.tagline = mark, tagline

    -- The house's tabs and ours.
    W.tabs = {}
    local x = 246 -- the model's tabs from 272 at 0.903, 4 apart
    for _, t in ipairs({
        { "buy", "Buy" },
        { "sell", "Sell" },
        { "mine", "Auctions" },
        { "codex", "Auction Codex" },
    }) do
        local key = t[1]
        local b = headerTab(head, key, t[2], function()
            W.show(key)
        end)
        b:SetPoint("TOPLEFT", head, "TOPLEFT", x, 0)
        x = x + (tonumber((b:GetWidth())) or 80) + 4
        W.tabs[key] = b
    end
    local more = headerTab(head, "more", "More", function(self)
        moreMenu(self)
    end)
    more:SetPoint("TOPLEFT", head, "TOPLEFT", x, 0)
    W.more = more

    -- The right side, from the edge in: close, mode, the gold, the house.
    local close = squareButton(head, "control-close", nil, function()
        F.AH.close()
    end)
    close:SetPoint("RIGHT", head, "RIGHT", -12, 0)
    -- The model's mode button: a window with a pane at its right (the small window beside ours),
    -- drawn with lines, as the atlas has no such icon.
    local mode = squareButton(
        head,
        "control-min",
        "Simple mode: the small window with the three everyday jobs, beside the auction house",
        function()
            UI.setMode("simple")
        end
    )
    mode:SetPoint("RIGHT", close, "LEFT", -8, 0)
    mode.icon:Hide()
    local function line(w, h, x, y)
        local t = th.rect(mode, "ARTWORK", 0, C.muted)
        t.codex = true
        t:SetSize(w, h)
        t:SetPoint("TOPLEFT", mode, "CENTER", x, y)
        return t
    end
    line(14, 2, -7, 6)
    line(14, 2, -7, -5)
    line(2, 13, -7, 6)
    line(2, 13, 5, 6)
    line(2, 13, 1, 6)
    W.close, W.mode = close, mode

    local purse = CreateFrame("Frame", nil, head)
    purse:SetSize(150, 36)
    purse:SetPoint("RIGHT", mode, "LEFT", -18, 0)
    local label = purse:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(th.mono("CodexPurseLabel", 9, C.dim) or GameFontDisableSmall)
    label:SetText(string.upper(L("Gold")))
    label:SetPoint("TOPRIGHT", purse, "TOPRIGHT", 0, -2)
    local money = purse:CreateFontString(nil, "OVERLAY")
    money:SetFontObject(th.face("CodexPurse", 15, C.white) or GameFontHighlightLarge)
    money:SetPoint("BOTTOMRIGHT", purse, "BOTTOMRIGHT", 0, 2)
    money:SetJustifyH("RIGHT")
    local function update()
        money:SetText(U.wallet(GetMoney and GetMoney() or 0))
    end
    purse:SetScript("OnShow", update)
    purse:SetScript("OnEvent", update)
    if purse.RegisterEvent then
        purse:RegisterEvent("PLAYER_MONEY")
    end
    update()
    W.purse, W.money = purse, money
    local line = th.rect(head, "ARTWORK", 0, C.line)
    line:SetSize(1, 34)
    line:SetPoint("RIGHT", purse, "LEFT", -16, 0)

    -- The house: its name with a dot in its colour, the cut under it.
    local faction = head:CreateFontString(nil, "OVERLAY")
    faction:SetFontObject(th.mono("CodexFaction", 12, C.white) or GameFontHighlight)
    faction:SetPoint("RIGHT", line, "LEFT", -16, 0)
    faction:SetJustifyH("RIGHT")
    local dot = th.rect(head, "OVERLAY", 0, C.white)
    dot:SetSize(7, 7)
    dot:SetPoint("RIGHT", faction, "LEFT", -7, 0)
    W.faction, W.factionDot = faction, dot
end

function W.refreshHouse()
    if not W.faction then
        return
    end
    local name, color = UI.houseName()
    W.faction:SetText(string.upper(name))
    local r, g, b = tonumber(color:sub(1, 2), 16), tonumber(color:sub(3, 4), 16), tonumber(color:sub(5, 6), 16)
    W.faction:SetTextColor(r / 255, g / 255, b / 255)
    W.factionDot:SetColorTexture(r / 255, g / 255, b / 255, 1)
end

-- The window -----------------------------------------------------------------------------------------
function W.size()
    local w, h = UI.WINDOW_W, UI.WINDOW_H
    local pw = UIParent and tonumber((UIParent:GetWidth())) or 0
    local ph = UIParent and tonumber((UIParent:GetHeight())) or 0
    if pw > 0 then
        w = math.min(w, pw - 40)
    end
    if ph > 0 then
        h = math.min(h, ph - 60)
    end
    return math.max(UI.HOUSE_W, math.floor(w)), math.max(UI.HOUSE_H + W.HEAD, math.floor(h))
end

function W.create()
    if W.frame then
        return W.frame
    end
    local win = CreateFrame("Frame", "AuctionCodexWindow", UIParent)
    W.frame = win
    win:SetFrameStrata("MEDIUM")
    if win.SetToplevel then
        win:SetToplevel(true)
    end
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetSize(W.size())
    local s = spot()
    win:SetPoint(s[1], UIParent, s[2], s[3], s[4])
    T().box(win, "BACKGROUND", -8, "window")
    local body = CreateFrame("Frame", nil, win)
    body:SetPoint("TOPLEFT", win, "TOPLEFT", 0, -W.HEAD)
    body:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0)
    W.body = body
    buildHeader(win)
    win:Hide()
    win:SetScript("OnHide", function()
        if W.menu then
            W.menu:Hide()
        end
    end)
    return win
end

-- Which page the window shows: "codex" (ours), "buy", "sell", "mine" (the game's), or "other" with
-- another addon's tab to click.
W.view = "codex"
function W.show(view, tab)
    local win = W.create()
    local house = AuctionHouseFrame
    W.view = view or W.view or "codex"
    win:SetSize(W.size())
    win:Show()
    for key, b in pairs(W.tabs) do
        b:select(key == W.view)
    end
    W.more:select(W.view == "other")
    W.more:SetShown(#otherTabs() > 0)
    if W.view == "codex" then
        if UI.frame then
            UI.frame:Show()
        end
    else
        if UI.frame then
            UI.frame:Hide()
        end
        local target = tab or (type(house) == "table" and houseTab(house, W.view))
        if type(target) == "table" and target.Click then
            pcall(target.Click, target)
        end
    end
    W.placeHouse()
    W.refreshHouse()
end

function W.hide()
    if W.frame then
        W.frame:Hide()
    end
    W.placeHouse()
end

-- The panel manager anchors the game's frame again each time a panel opens or closes, and the game
-- shows it again on each open: our place is set after it each time.
local hooked
function W.hook()
    local house = AuctionHouseFrame
    if hooked or type(house) ~= "table" then
        return
    end
    hooked = true
    if hooksecurefunc and type(_G.UpdateUIPanelPositions) == "function" then
        pcall(hooksecurefunc, "UpdateUIPanelPositions", function()
            if house:IsShown() then
                W.placeHouse()
            end
        end)
    end
    if house.HookScript then
        house:HookScript("OnShow", W.placeHouse)
    end
end
