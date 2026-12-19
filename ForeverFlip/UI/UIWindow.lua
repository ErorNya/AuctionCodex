-- Forever Flip's own window, as other auction addons have it: a frame of ours on UIParent that the
-- player drags by its header, the web model's header on top (the emblem and wordmark, the house's
-- tabs Buy, Sell and Auctions, ours, the house, the gold, the mode and close buttons) and the pages
-- under it.
--
-- The game opens its auction house frame itself (the event is routed inside the client, not through
-- UIParent), and hiding that frame closes the auction house. So it stays shown, only out of sight:
-- while our pages are open it is transparent and off screen; while one of
-- another addon's tabs is open through More, it is drawn in our window's body,
-- its own header hidden. Only the widget API is used on it: its alpha, scale, strata and anchors, and
-- :Click() on its tabs.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L

local W = {}
UI.win = W

W.HEAD = 54 -- the header row's height (the model's 66 at 0.82, the scale of the whole window)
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

-- The spot is kept without the shift of simple mode (W.shiftFor), so the window comes back to it.
local function savePlace(win)
    local point, _, relPoint, x, y = win:GetPoint(1)
    if point and x and y and F.db and F.db.settings then
        x = x + (W.simpleShift or 0)
        F.db.settings.windowPos = { point, relPoint or point, math.floor(x + 0.5), math.floor(y + 0.5) }
    end
end

-- Simple mode's window docks at the right of ours (`dock` wide, in our window's units): ours moves
-- left by half of it, so the pair is centred where our window alone was. 0 moves it back.
function W.shiftFor(dock)
    local win = W.frame
    local want = (dock or 0) / 2
    local shift = want - (W.simpleShift or 0)
    if not win or shift == 0 then
        return
    end
    local point, rel, relPoint, x, y = win:GetPoint(1)
    if not point then
        return
    end
    win:ClearAllPoints()
    win:SetPoint(point, rel or UIParent, relPoint or point, (x or 0) - shift, y or 0)
    W.simpleShift = want
end

local function edgeDockEnabled()
    return F.db and F.db.settings and F.db.settings.windowEdgeDock ~= false
end

function W.recoverPosition()
    if not W.frame then
        return
    end
    W.frame:ClearAllPoints()
    W.frame:SetPoint(DEFAULT_SPOT[1], UIParent, DEFAULT_SPOT[2], DEFAULT_SPOT[3], DEFAULT_SPOT[4])
    W.frame:SetClampedToScreen(true)
    savePlace(W.frame)
    W.frame:SetClampedToScreen(not edgeDockEnabled())
end

function W.setEdgeDock(enabled)
    enabled = enabled == true
    if F.db and F.db.settings then
        F.db.settings.windowEdgeDock = enabled
    end
    if W.frame then
        W.frame:SetClampedToScreen(not enabled)
    end
end

-- The game's frame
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
    if shown then
        for widget, state in pairs(W.headerStates or {}) do
            widget:SetAlpha(state.alpha)
            if state.mouse ~= nil and widget.EnableMouse then
                pcall(widget.EnableMouse, widget, state.mouse)
            end
        end
        W.headerStates = nil
        W.headerFrame = nil
        return
    end
    if W.headerFrame and W.headerFrame ~= house then
        houseHeader(W.headerFrame, true)
    end
    W.headerStates = W.headerStates or {}
    local list = houseTabs(house)
    -- More embeds the page below our own title bar. Native controls vary by client.
    for _, key in ipairs({
        "CloseButton",
        "TitleContainer",
        "TitleText",
        "PortraitContainer",
    }) do
        local widget = rawget(house, key)
        if widget then
            list[#list + 1] = widget
        end
    end
    for _, widget in ipairs(list) do
        if type(widget) == "table" and widget.SetAlpha then
            if not W.headerStates[widget] then
                local state = { alpha = widget.GetAlpha and widget:GetAlpha() or 1 }
                if widget.IsMouseEnabled then
                    state.mouse = widget:IsMouseEnabled()
                end
                W.headerStates[widget] = state
            end
            widget:SetAlpha(0)
            if W.headerStates[widget].mouse ~= nil and widget.EnableMouse then
                pcall(widget.EnableMouse, widget, false)
            end
        end
    end
    W.headerFrame = house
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
        if not win:IsShown() and not W.veiled then
            local saved = W.nativeHouse
            if saved and saved.frame == house then
                house:SetAlpha(saved.alpha)
                house:SetScale(saved.scale)
                house:SetFrameStrata(saved.strata)
                house:ClearAllPoints()
                house:SetSize(saved.width, saved.height)
                for _, point in ipairs(saved.points) do
                    house:SetPoint(unpack(point, 1, 5))
                end
                if saved.clamped then
                    house:SetClampedToScreen(true)
                end
                houseHeader(house, true)
                W.nativeHouse = nil
            end
            return
        end
        if not W.nativeHouse or W.nativeHouse.frame ~= house then
            local points = {}
            for i = 1, house.GetNumPoints and house:GetNumPoints() or 0 do
                points[i] = { house:GetPoint(i) }
            end
            local width, height = house:GetWidth(), house:GetHeight()
            W.nativeHouse = {
                frame = house,
                points = points,
                alpha = house.GetAlpha and house:GetAlpha() or 1,
                scale = house:GetScale() or 1,
                clamped = house.IsClampedToScreen and house:IsClampedToScreen(),
                strata = house.GetFrameStrata and house:GetFrameStrata() or "MEDIUM",
                width = width and width > 0 and width or UI.HOUSE_W,
                height = height and height > 0 and height or UI.HOUSE_H,
            }
        end
        house:ClearAllPoints()
        if W.nativeHouse.clamped then
            house:SetClampedToScreen(W.view == "other")
        end
        if W.view ~= "other" then
            -- Auctionator waits for a scale of at least 0.5 before creating its tabs.
            -- Move the whole frame off screen so its invisible children cannot intercept clicks.
            house:SetAlpha(0)
            house:SetFrameStrata(W.nativeHouse.strata)
            house:SetScale(math.max(0.5, W.nativeHouse.scale))
            house:SetPoint("TOPLEFT", UIParent, "TOPRIGHT", W.nativeHouse.width, 0)
            house:SetSize(W.nativeHouse.width, W.nativeHouse.height)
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
    return ok
end

-- Header
local function headerEmblem(icon, projected, tab, merchant)
    if projected then
        -- The fixed expert layout uses the two filtered sizes in make_kit.header_marks.
        local u, size = tab and 984 or 936, tab and 18 or 33
        icon:SetTexture(T().PATH .. "toolbar", nil, nil, "TRILINEAR")
        icon:SetTexCoord(u / 1024, (u + size) / 1024, 336 / 512, (336 + size) / 512)
    else
        local mark = tab and "LogoMini" or merchant and "Logo" or "Codex-emblem"
        icon:SetTexCoord(0, 1, 0, 1)
        icon:SetTexture("Interface\\AddOns\\ForeverFlip\\Media\\" .. mark, nil, nil, "TRILINEAR")
    end
end

-- The native-size glyphs keep three pixels of transparent filter fringe.
-- Origins match tools/icons/header.py. The icon remains on its own button.
local function projectedGlyph(icon, parent, u, v, side, x, y, point)
    T().releaseIcon(icon)
    icon:SetTexture(T().PATH .. "header", nil, nil, "TRILINEAR")
    icon:SetTexCoord(u / 256, (u + side) / 256, v / 128, (v + side) / 128)
    icon:SetVertexColor(1, 1, 1)
    icon:SetSize(side, side)
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", parent, point or "TOPLEFT", x, y)
end

local TAB_GLYPH = {
    buy = { u = 4, left = 246 },
    sell = { u = 36, left = 325 },
    mine = { u = 68, left = 411 },
    codex = { u = 100, left = 525 },
}

local function headerTab(parent, key, label, onClick, merchant, projected, x)
    local th, C = T(), rgb()
    local b = CreateFrame("Button", nil, parent)
    b.key = key
    b:SetHeight(W.HEAD)
    local fs = b:CreateFontString(nil, "OVERLAY")
    local m = th.metrics.header
    local titleFont = merchant and th.strong("ForeverFlipMerchantTab", 11, C.muted)
        or th.tracked("ForeverFlipHeadTab", 9.92, C.muted)
    fs:SetFontObject(titleFont or GameFontHighlight)
    fs:SetText(th.caps(L(label)))
    local icon = b:CreateTexture(nil, "OVERLAY")
    icon.ff = true
    -- Only the auction house's tabs and ours have an icon (the merchant's own tabs have none).
    local size = key == "codex" and m.mark or TAB_ICON[key] and m.icon
    local iw = size and size + m.space or 0
    if not size then
        icon:Hide()
    end
    local glyph = projected and TAB_GLYPH[key]
    local original
    local function paintIcon(on, color)
        if not size then
            return
        end
        -- Translated or resized captions can move the following tabs off
        -- the design grid. Use the tintable sheet at any other origin.
        if
            glyph
            and x
            and math.floor(x + 0.5) == glyph.left
            and not th.customAccent
            and th.textDelta == 0
            and th.filteredArt(b)
        then
            local mark = key == "codex"
            projectedGlyph(
                icon,
                b,
                glyph.u,
                on and 86 or 54,
                mark and 24 or 19,
                glyph.left - x + (mark and 14 or 13),
                mark and -15 or -17
            )
            original = false
            return
        end
        if key ~= "codex" then
            icon:SetVertexColor(color[1], color[2], color[3])
        end
        -- More places its arrow after the label once the tab is built.
        local exact = key ~= "more" and F.db and F.db.settings.pixelPerfect
        local source = exact and "pixel" or key == "codex" and projected and th.filteredArt(b) and "toolbar" or "icon"
        if original == source then
            return
        end
        original = source
        icon:ClearAllPoints()
        local side = exact and (key == "codex" and 18 or 14) or size
        icon:SetSize(side, side)
        if key == "codex" then
            headerEmblem(icon, source == "toolbar", true, merchant)
        else
            th.asset(icon, "icon-" .. TAB_ICON[key])
        end
        if exact and not merchant then
            icon:SetPoint("LEFT", b, "LEFT", 16, 0)
        elseif projected and key == "codex" then
            icon:SetPoint("LEFT", b, "LEFT", math.ceil(m.pad), 0)
        else
            icon:SetPoint("RIGHT", fs, "LEFT", -m.space, (merchant or key == "codex") and 0 or -0.5)
        end
    end
    b.label, b.icon = fs, icon
    -- For the fixed-pitch caption use its design advance, without rounding each
    -- glyph. Let the client measure translated titles in its fallback fonts.
    function b.place(left)
        local exact = not merchant and F.db and F.db.settings.pixelPerfect
        local pad = exact and 16 or m.pad
        local indent = exact and (key == "codex" and 26 or 22) or iw
        fs:SetPoint("LEFT", b, "LEFT", pad + indent, merchant and 1 or exact and 0 or 0.5)
        local words = fs:GetText() or ""
        local measured = tonumber((fs:GetStringWidth())) or 0
        if not merchant and words:match("^[A-Z ]+$") and (not exact or measured <= 0) then
            measured = #words * (exact and 8 or 7.14)
        end
        local width = (measured > 0 and measured or 60) + pad * 2 + indent + (key == "more" and 16 or 0)
        width = exact and math.ceil(width) or width
        b:SetWidth(width)
        if left then
            x = left
            b:SetPoint("TOPLEFT", parent, "TOPLEFT", left, 0)
            if projected and th.filteredArt(b) and not rawget(b, "ffSelection") then
                th.headerSelection(b, left, width)
            end
        end
        return width
    end
    b.place()
    -- The open tab: white text, an accent line along its foot and a faint light over it.
    local glow = th.rect(b, "BACKGROUND", 0, C.white, merchant and 0.04 or 0.02)
    glow:SetAllPoints()
    if not merchant and glow.SetGradient and CreateColor then
        glow:SetColorTexture(1, 1, 1, 1)
        if not pcall(glow.SetGradient, glow, "VERTICAL", CreateColor(1, 1, 1, 0.04), CreateColor(1, 1, 1, 0)) then
            glow:SetColorTexture(1, 1, 1, 0.02)
        end
    end
    local line = th.rect(b, "ARTWORK", 0, C.blue)
    line:SetHeight(2)
    line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    local hover = th.rect(b, "HIGHLIGHT", 0, C.white, 0.05)
    hover:SetAllPoints()
    function b:select(on)
        local wash = rawget(self, "ffSelection")
        local filtered = wash and not th.customAccent and th.filteredArt(b)
        if wash then
            wash:SetShown(on and filtered)
        end
        glow:SetShown(on and not filtered)
        line:SetShown(on and not filtered)
        if on and not filtered then
            line:SetColorTexture(C.blue[1], C.blue[2], C.blue[3], 1)
        end
        local c = on and C.white or C.muted
        fs:SetTextColor(c[1], c[2], c[3])
        paintIcon(on, c)
    end
    b:select(false)
    b:SetScript("OnClick", onClick)
    return b
end

local function squareButton(parent, glyph, tip, onClick, bare)
    local th, C = T(), rgb()
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(34, 34)
    if not bare then
        th.box(b, "BACKGROUND", 0, "chip")
    end
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon.ff = true
    icon:SetSize(16, 16)
    th.asset(icon, glyph)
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

local function tabLabel(tab)
    local fs = tab.GetFontString and tab:GetFontString()
    local name = fs and fs:GetText()
    if type(name) ~= "string" or name == "" then
        name = tab.GetText and tab:GetText()
    end
    return type(name) == "string" and name ~= "" and name ~= "Forever Flip" and name or nil
end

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
        and select(2, pcall(lib.GetButton, lib, "ForeverFlip"))
    local seen = {}
    local function add(tab)
        if type(tab) ~= "table" or seen[tab] or tab == ours or tab == UI.tabButton or not tab.Click then
            return
        end
        if tab.IsShown and not tab:IsShown() then
            return
        end
        local own = tab.GetName and tab:GetName()
        if type(own) == "string" and own:find("^AuctionHouseFrame") then
            return
        end
        local name = tabLabel(tab)
        if name then
            seen[tab] = true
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
    -- Some pages hide or detach their tab on activation. Keep that page reachable
    -- on the way back to Forever Flip, until the tab reappears or the visit ends.
    if W.otherTab and not seen[W.otherTab] then
        local name = tabLabel(W.otherTab) or W.otherTabName
        if name and W.otherTab.Click then
            list[#list + 1] = { name = name, tab = W.otherTab }
        end
    end
    return list
end
W.otherTabs = otherTabs

local function sameTabs(left, right)
    if left == right then
        return true
    end
    if type(left) ~= "table" or type(right) ~= "table" or #left ~= #right then
        return false
    end
    for i, item in ipairs(left) do
        local old = right[i]
        if not old or old.tab ~= item.tab or old.name ~= item.name then
            return false
        end
    end
    return true
end

local function showMoreMenu(list)
    local menu = W.menu
    if not menu then
        -- Own the popup outside both top-level windows. Raising either auction
        -- window must not move the popup or its rows behind the selected page.
        menu = CreateFrame("Frame", nil, UIParent)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetToplevel(true)
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        menu:SetScript("OnEvent", function(self)
            if self:IsShown() and not self:IsMouseOver() and not W.more:IsMouseOver() then
                self:Hide()
            end
        end)
        menu:SetScript("OnShow", function(self)
            -- Without GLOBAL_MOUSE_DOWN on this client the menu still closes from its own buttons.
            pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
        end)
        menu:SetScript("OnHide", function(self)
            self:UnregisterAllEvents()
        end)
        T().box(menu, "BACKGROUND", 0, "panel")
        menu.rows = {}
        menu:Hide()
        W.menu = menu
    end
    local scale = W.frame:GetScale()
    if scale and scale > 0 then
        menu:SetScale(scale)
    end
    for _, row in ipairs(menu.rows) do
        row:Hide()
    end
    local width = 180
    for i, item in ipairs(list) do
        local row = menu.rows[i]
        if not row then
            row = CreateFrame("Button", nil, menu)
            row:SetHeight(26)
            row:EnableMouse(true)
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
    menu:SetPoint("TOPLEFT", W.more, "BOTTOMLEFT", 0, -2)
    menu:Show()
    if menu.Raise then
        menu:Raise()
    end
end

-- Other addons can register tabs after the window or even the menu is already open.
function W.refreshMore(open)
    if not W.more or not W.frame:IsShown() then
        return
    end
    local list = W.otherTabs()
    local changed = not sameTabs(list, W.moreList)
    if changed then
        W.moreList = list
    else
        list = W.moreList or list
    end
    local hasOther = #list > 0
    W.more:SetShown(hasOther)
    if #list == 0 then
        if W.menu then
            W.menu:Hide()
        end
    elseif open or (changed and W.menu and W.menu:IsShown()) then
        -- Rebuild an open menu only when its tab set changed. This preserves the open state and
        -- avoids resetting row anchors and labels during repeated auction-house redraws.
        showMoreMenu(list)
    end
    if W.view == "other" and AuctionHouseFrame then
        houseHeader(AuctionHouseFrame, false)
    end
end

local function buildHeader(win, frameRules)
    local th, C = T(), rgb()
    local head = CreateFrame("Frame", nil, win)
    -- Set this before creating the tabs. Switching strata on a live header
    -- can reset its level below the window artwork when leaving More.
    head:SetFrameStrata("DIALOG")
    if head.SetFixedFrameStrata then
        head:SetFixedFrameStrata(true)
    end
    head:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
    head:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, 0)
    head:SetHeight(W.HEAD)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function()
        if W.menu then
            W.menu:Hide()
        end
        win:StartMoving()
    end)
    head:SetScript("OnDragStop", function()
        win:StopMovingOrSizing()
        savePlace(win)
    end)
    head:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == "RightButton" then
            W.recoverPosition()
        end
    end)
    W.head = head
    if not frameRules then
        -- The fixed expert material already contains this hairline.
        local rule = th.rect(head, "ARTWORK", 0, C.line)
        rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 1, 0)
        rule:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", -1, 0)
    end

    -- The brand: emblem and wordmark.
    local emblem = head:CreateTexture(nil, "OVERLAY")
    emblem.ff = true
    local projectedEmblem
    local mark = head:CreateFontString(nil, "OVERLAY")
    mark:SetPoint("LEFT", head, "LEFT", 59.9, 0.68)
    -- The wordmark is part of the fixed header artwork. Use the scalable
    -- display face for custom palettes.
    local function logoPart(x, width, v)
        local art = head:CreateTexture(nil, "OVERLAY")
        art.ff = true
        art:SetTexture(th.PATH .. "header", nil, nil, "TRILINEAR")
        art:SetTexCoord(132 / 256, (132 + width) / 256, v / 128, (v + 21) / 128)
        art:SetSize(width, 21)
        art:SetPoint("TOPLEFT", head, "TOPLEFT", x, -18)
        return art
    end
    local title = frameRules and logoPart(58, 117, 4)
    local suffix = frameRules and logoPart(175, 57, 36)
    function W.refreshMark()
        local projected = frameRules and th.filteredArt(win) or false
        local side = F.db and F.db.settings.pixelPerfect and 34 or 32.78
        local source = projected or side
        if projectedEmblem ~= source then
            projectedEmblem = source
            if projected then
                projectedGlyph(emblem, head, 4, 4, 39, 16, -8)
            else
                headerEmblem(emblem)
                emblem:ClearAllPoints()
                emblem:SetSize(side, side)
                emblem:SetPoint("LEFT", head, "LEFT", 19, -0.82)
            end
        end
        local art = projected and not th.customAccent and th.textDelta == 0
        if title then
            title:SetShown(art)
            suffix:SetShown(art)
        end
        mark:SetShown(not art)
        if not art then
            mark:SetFont(th.DISPLAY, th.pixelFontHeight(win, 17 + (th.textDelta or 0)), "")
            if not (mark.GetFont and mark:GetFont()) then
                mark:SetFontObject(GameFontHighlightLarge)
            end
            mark:SetText(th.wordmark())
        end
    end
    W.refreshMark()
    local tagline = head:CreateFontString(nil, "OVERLAY")
    tagline:SetFontObject(th.mono("ForeverFlipTagline", 9, C.muted) or GameFontDisableSmall)
    tagline:Hide()
    tagline:SetPoint("TOPLEFT", mark, "BOTTOMLEFT", 0, -5)
    W.mark, W.tagline = mark, tagline

    -- The house's tabs and ours.
    W.tabs = {}
    local tabs = {}
    for _, t in ipairs({
        { "buy", "Buy" },
        { "sell", "Sell" },
        { "mine", "Auctions" },
        { "codex", "Forever Flip" },
    }) do
        local key = t[1]
        local b = headerTab(head, key, t[2], function()
            W.show(key)
        end, false, frameRules)
        tabs[#tabs + 1] = b
        W.tabs[key] = b
    end
    local more = headerTab(head, "more", "More", function()
        if W.menu and W.menu:IsShown() then
            W.menu:Hide()
        else
            W.refreshMore(true)
        end
    end)
    -- Keep the dropdown arrow after the caption, with an ellipsis in the icon slot.
    more.icon:ClearAllPoints()
    more.icon:SetPoint("LEFT", more.label, "RIGHT", 6, 0)
    more.icon:SetSize(10, 10)
    for i = 0, 2 do
        local dot = th.rect(more, "ARTWORK", 0, C.muted)
        dot:SetSize(3, 3)
        dot:SetPoint("RIGHT", more.label, "LEFT", -8 - i * 4, 0)
    end
    W.more = more

    -- The right side, from the edge in: close, mode, the gold, the house.
    local close = squareButton(head, "control-close", nil, function()
        F.AH.close()
    end, true)
    close:SetSize(28, 28)
    close:SetPoint("RIGHT", head, "RIGHT", -12, 0)
    -- The split-pane glyph switches to Simple mode.
    local mode = squareButton(
        head,
        "control-min",
        "Simple mode: the small window with the three everyday jobs, beside the auction house",
        function()
            UI.setMode("simple")
        end,
        frameRules
    )
    mode:SetSize(28, 28)
    mode:SetPoint("RIGHT", close, "LEFT", -18, 0)
    local modeBorder
    if frameRules then
        local edge = mode:CreateTexture(nil, "BACKGROUND")
        modeBorder = edge
        th.border(mode, C.line)
        edge.ff = true
        edge:SetTexture(th.PATH .. "toolbar")
        edge:SetTexCoord(2 / 1024, 34 / 1024, 432 / 512, 465 / 512)
        edge:SetSize(32, 33)
        edge:SetPoint("CENTER", mode, "CENTER", 0, -0.5)
        local hover = th.box(mode, "HIGHLIGHT", 0, "chip")
        hover.hasFill = false
        hover:outline(C.blue)
    end
    W.close, W.mode = close, mode

    local purse = CreateFrame("Frame", nil, head)
    purse:SetSize(95, 36)
    purse:SetPoint("RIGHT", mode, "LEFT", -18, 0)
    local label = purse:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(th.caption("ForeverFlipPurseLabel", 8.3, C.dim) or GameFontDisableSmall)
    label:SetText(th.caps(L("Gold")))
    label:SetPoint("TOPRIGHT", purse, "TOPRIGHT", -1, -1)
    local money = purse:CreateFontString(nil, "OVERLAY")
    money:SetFontObject(th.face("ForeverFlipPurse", 14, C.white) or GameFontHighlightLarge)
    money:SetPoint("BOTTOMRIGHT", purse, "BOTTOMRIGHT", 0, 2.5)
    money:SetJustifyH("RIGHT")
    local balance
    local function update()
        local value = U.wallet(GetMoney and GetMoney() or 0)
        if value == balance then
            return
        end
        balance = value
        money:SetText(value)
        -- Allow an extra tabular advance per digit beyond the usual six.
        -- Measuring the formatted string can include the inline icon tags.
        local digits = value:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("%D", "")
        purse:SetWidth(95 + math.max(0, #digits - 6) * 8)
    end
    W.refreshPurse = update
    purse:SetScript("OnShow", update)
    purse:SetScript("OnEvent", function()
        if win:IsShown() then
            update()
        end
    end)
    if purse.RegisterEvent then
        purse:RegisterEvent("PLAYER_MONEY")
    end
    update()
    W.purse, W.money = purse, money
    local line = th.rect(head, "ARTWORK", 0, C.line)
    line:SetHeight(34)
    line:SetPoint("RIGHT", purse, "LEFT", -16, 0)
    function W.refreshHeaderScale()
        line:SetWidth(1 / (th.pixelRatio(head) or 1))
        local exact = F.db and F.db.settings.pixelPerfect or false
        local x = exact and 246 or th.metrics.header.start
        for _, b in ipairs(tabs) do
            x = x + b.place(x) + (exact and 3 or th.metrics.header.gap)
            b:select(b.key == W.view)
        end
        more.place(x)
        if modeBorder then
            modeBorder:SetShown(not exact)
            for _, edge in ipairs(mode.ffEdge) do
                edge:SetShown(exact)
            end
        end
        if frameRules and th.filteredArt(win) then
            projectedGlyph(mode.icon, mode, 68, 4, 19, -10, 9, "CENTER")
            projectedGlyph(close.icon, close, 100, 4, 21, -11, 10, "CENTER")
        else
            local side = exact and 16 or 13
            mode.icon:SetSize(side, side)
            close.icon:SetSize(16, 16)
            th.asset(mode.icon, "icon-split")
            th.asset(close.icon, "control-close")
            local c = C.muted
            mode.icon:SetVertexColor(c[1], c[2], c[3])
            close.icon:SetVertexColor(c[1], c[2], c[3])
            close.icon:ClearAllPoints()
            mode.icon:ClearAllPoints()
            close.icon:SetPoint("CENTER", close, "CENTER", 0, exact and 0 or -1)
            mode.icon:SetPoint("CENTER", mode, "CENTER", 0, exact and 0 or -1)
        end
    end
    W.refreshHeaderScale()

    -- The house as the model's .faction: the side in white mono capitals after a round dot in its
    -- colour, the cut in small grey under it, both at the right.
    local faction = head:CreateFontString(nil, "OVERLAY")
    faction:SetFontObject(th.caption("ForeverFlipFaction", 10, C.white) or GameFontHighlight)
    faction:SetPoint("BOTTOMRIGHT", line, "LEFT", -19, 2)
    faction:SetJustifyH("RIGHT")
    local cut = head:CreateFontString(nil, "OVERLAY")
    cut:SetFontObject(th.text("ForeverFlipFactionCut", 9.83, C.dim) or GameFontDisableSmall)
    cut:SetPoint("TOPRIGHT", line, "LEFT", -18, -2)
    cut:SetJustifyH("RIGHT")
    local dot = head:CreateTexture(nil, "OVERLAY")
    dot.ff = true
    dot:SetTexture(th.PATH .. "toolbar")
    dot:SetTexCoord(48 / 1024, 74 / 1024, 432 / 512, 458 / 512)
    dot:SetSize(26, 26)
    dot:SetPoint("CENTER", faction, "LEFT", -8, 0)
    W.faction, W.factionDot, W.factionCut = faction, dot, cut
end

function W.refreshHouse()
    if not W.faction then
        return
    end
    if W.refreshPurse then
        W.refreshPurse()
    end
    local _, color = UI.houseName()
    local name, cut = UI.houseShort()
    W.faction:SetText(T().caps(name))
    W.factionCut:SetText(string.format(L("%d%% cut"), cut))
    local r, g, b = tonumber(color:sub(1, 2), 16), tonumber(color:sub(3, 4), 16), tonumber(color:sub(5, 6), 16)
    W.factionDot:SetVertexColor(r / 255, g / 255, b / 255, 1)
end

-- The window
function W.size()
    return UI.WINDOW_W, UI.WINDOW_H
end

-- Scale our windows from the size players already have. Never multiply
-- the current frame scale: docking or reopening must not compound it.
function UI.uiScalePercent()
    local settings = F.db and F.db.settings
    local percent = settings and tonumber(settings.uiScalePercent)
    if not percent or percent ~= percent then
        return 100
    end
    return math.max(70, math.min(130, math.floor(percent + 0.5)))
end

local function room()
    local pw = UIParent and tonumber((UIParent:GetWidth())) or 0
    local ph = UIParent and tonumber((UIParent:GetHeight())) or 0
    if pw > 24 and ph > 52 then
        return pw, ph
    end
end

local function scaleBounds(w, h, dock)
    local pw, ph = room()
    if not pw then
        return 1, 130, 1.3
    end
    -- Preserve the original bag allowance at 100%. Larger sizes may
    -- use the remaining space, keeping the dock and close button in reach.
    local base = math.min(1440 / w, (pw - 24) / (w + math.max(346, dock)), (ph - 52) / (h + 20))
    local fit = math.min((pw - 16) / (w + dock), (ph - 16) / h)
    return base, math.min(130, 5 * math.floor(fit * 20 / base)), fit
end

function UI.uiScaleLimit()
    local w, h = W.size()
    local dock = UI.simple and UI.simple:IsShown() and UI.simple.dockWidth or 0
    local _, limit = scaleBounds(w, h, dock)
    return limit
end

-- A manual percentage is relative to the old auto-fit, whereas one
-- physical pixel is relative to UIParent. Never derive it from a window
-- that has already been scaled, or apply the manual 5% steps to it.
local function displayScale(manual, fit)
    if F.db and F.db.settings.pixelPerfect then
        local ratio = T().pixelRatio(UIParent)
        if ratio then
            local exact = 1 / ratio
            return math.min(exact, fit), exact > fit and "Fitted to screen" or "One pixel per screen pixel"
        end
        return manual, "Screen size unavailable"
    end
    return manual
end

local function windowScale(w, h, dock)
    local base, limit, fit = scaleBounds(w, h, dock)
    local scale, mode = displayScale(base * (math.min(UI.uiScalePercent(), limit) / 100), fit)
    return scale, mode, scale / base * 100
end

function UI.displayScalePercent()
    local w, h = W.size()
    local dock = UI.simple and UI.simple:IsShown() and UI.simple.dockWidth or 0
    local scale, mode, percent = windowScale(w, h, dock)
    local ratio = T().pixelRatio(UIParent)
    return mode and percent or math.min(UI.uiScalePercent(), UI.uiScaleLimit()), mode, ratio and scale * ratio
end

-- These windows are direct children of UIParent. The native merchant,
-- game tooltips and containers must keep their own scales.
local windows = {}
function UI.scaleWindow(frame, width, height)
    local function fit(_, event)
        local pw, ph = room()
        local limit = pw and math.min((pw - 16) / width, (ph - 16) / height) or 1.3
        local factor = displayScale(math.min(UI.uiScalePercent() / 100, limit), limit)
        frame:SetScale(factor)
        if UI.merchantWin and UI.merchantWin.frame == frame then
            T().refreshFonts()
        end
        local repaint = rawget(frame, "ffScaleChanged")
        if repaint then
            repaint()
        end
        if event and frame:IsShown() then
            T().refreshEdges()
        end
    end
    windows[frame] = fit
    if frame.SetRoundLayoutToNearestPixel then
        frame:SetRoundLayoutToNearestPixel(true)
    end
    frame:SetClampedToScreen(true)
    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    if frame:GetScript("OnEvent") then
        frame:HookScript("OnEvent", fit)
    else
        frame:SetScript("OnEvent", fit)
    end
    fit()
end

local function fitWindow(win, event)
    local w, h = W.size()
    local simple = UI.simple and UI.simple:IsShown() and UI.simple
    local dock = simple and simple.dockWidth or 0
    local scale = windowScale(w, h, dock)
    win:SetSize(w, h)
    if win.SetRoundLayoutToNearestPixel then
        win:SetRoundLayoutToNearestPixel(true)
    end
    win:SetScale(scale)
    if win.SetClampRectInsets then
        win:SetClampRectInsets(0, dock, 0, 0)
    end
    -- Both windows are children of UIParent and share the same scale.
    if simple then
        if simple.SetRoundLayoutToNearestPixel then
            simple:SetRoundLayoutToNearestPixel(true)
        end
        simple:SetScale(scale)
        if simple.refreshScaleMark then
            simple.refreshScaleMark()
        end
    end
    T().refreshFonts()
    if W.refreshMark then
        W.refreshMark()
    end
    if event then
        if UI.syncUIScale then
            UI.syncUIScale()
        end
        T().refreshEdges()
        if UI.menuGroup and UI.menuId then
            UI.layoutMenu(UI.menuGroup, UI.menuId, true)
        elseif UI.chips then
            UI.layoutChips(UI.chips)
        end
        if W.refreshHeaderScale then
            W.refreshHeaderScale()
        end
    end
end

function UI.applyUIScale()
    for _, fit in pairs(windows) do
        fit()
    end
    if W.frame then
        fitWindow(W.frame, true)
    else
        T().refreshEdges()
    end
end

function UI.setPixelPerfect(enabled)
    F.db.settings.pixelPerfect = enabled == true
    UI.applyUIScale()
end

function UI.setUIScale(percent)
    percent = tonumber(percent)
    if not percent or percent ~= percent then
        return
    end
    F.db.settings.pixelPerfect = false
    F.db.settings.uiScalePercent = math.max(70, math.min(UI.uiScaleLimit(), math.floor(percent + 0.5)))
    UI.applyUIScale()
end

function W.fitSimple()
    if W.frame and W.frame:IsShown() then
        fitWindow(W.frame, true)
    end
end

function W.create()
    if W.frame then
        return W.frame
    end
    T().applyPreferences()
    local win = CreateFrame("Frame", "ForeverFlipWindow", UIParent)
    W.frame = win
    win:RegisterEvent("UI_SCALE_CHANGED")
    win:RegisterEvent("DISPLAY_SIZE_CHANGED")
    win:SetScript("OnEvent", fitWindow)
    win:SetFrameStrata("MEDIUM")
    if win.SetToplevel then
        win:SetToplevel(true)
    end
    win:SetMovable(true)
    if win.SetRoundLayoutToNearestPixel then
        win:SetRoundLayoutToNearestPixel(true)
    end
    win:SetClampedToScreen(not edgeDockEnabled())
    win:EnableMouse(true)
    fitWindow(win)
    local s = spot()
    win:SetPoint(s[1], UIParent, s[2], s[3], s[4])
    win.expertLayout = true
    local surface = T().box(win, "BACKGROUND", -8, "window")
    local body = CreateFrame("Frame", nil, win)
    body:SetPoint("TOPLEFT", win, "TOPLEFT", 0, -W.HEAD)
    body:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0)
    W.body = body
    buildHeader(win, surface.frameRules)
    win:Hide()
    win:SetScript("OnHide", function()
        if W.menu then
            W.menu:Hide()
        end
    end)
    return win
end

-- Tab handlers can restore title controls even without raising the native frame.
local function restoreOtherHeader()
    if W.view == "other" and AuctionHouseFrame then
        if AuctionHouseFrame:GetFrameStrata() ~= "HIGH" then
            W.placeHouse()
        else
            houseHeader(AuctionHouseFrame, false)
        end
    end
end

-- Which page the window shows: "codex" (ours), "buy", "sell", "mine" (the game's), or "other" with
-- another addon's tab to click.
W.view = "codex"
function W.show(view, tab, opening)
    W.veiled = nil
    local win = W.create()
    local target = view or W.view or "codex"
    if target == "other" and type(tab) == "table" and tab.Click then
        W.otherTabName = tabLabel(tab) or (tab == W.otherTab and W.otherTabName)
        W.otherTab = tab
    elseif W.otherTab and (not W.otherTab.IsShown or W.otherTab:IsShown()) then
        W.otherTab, W.otherTabName = nil, nil
    end
    W.view = target
    if W.view ~= "codex" and UI.materialRun then
        UI.common.clearMaterialRun()
    end
    if W.view ~= "codex" and F.Trade.op and (F.Trade.op.state == "quote" or F.Trade.op.state == "quoted") then
        F.Trade.cancel()
    end
    fitWindow(win)
    -- Showing a parent can fire OnShow on its children. Hide the previous
    -- expert page before bringing Buy or Simple mode back on screen.
    if UI.frame and W.view ~= "codex" then
        UI.frame:Hide()
    end
    UI.openingHouse = opening
    win:Show()
    if UI.frame and W.view == "codex" then
        UI.frame:Show()
    end
    UI.openingHouse = nil
    for key, b in pairs(W.tabs) do
        b:select(key == W.view)
    end
    W.more:select(W.view == "other")
    if W.menu then
        W.menu:Hide()
    end
    W.refreshMore()
    if UI.housePage then
        UI.housePage(W.view)
    end
    if UI.houseBags then
        UI.houseBags()
    end
    -- Addons measure their page and position attached windows in their click handlers.
    W.placeHouse()
    if W.view == "other" and type(tab) == "table" and tab.Click then
        -- Another addon's tab runs that addon's code on click: its error must not stop our switch.
        pcall(tab.Click, tab)
        restoreOtherHeader()
    end
    if not opening or not UI.frame then
        W.refreshHouse()
    end
    W.raiseHeader()
    -- Some addons raise their page a moment after its tab is clicked; check once more on the next frame.
    if W.view == "other" and C_Timer and C_Timer.After and not W.deferredPlace then
        -- Several tab handlers can call W.show in one frame. One deferred pass is enough and
        -- reads the latest view, while avoiding a burst of place/raise work.
        W.deferredPlace = true
        C_Timer.After(0, function()
            W.deferredPlace = nil
            if W.frame and W.frame:IsShown() then
                restoreOtherHeader()
                W.raiseHeader()
            end
        end)
    end
end

-- The header stays over everything in the window, an embedded addon page included (More): its own
-- strata, a frame level no page of another addon reaches, shown at full alpha. Leaving More once left
-- it under the window's artwork, the whole header blank.
W.HEADER_LEVEL = 5000
function W.raiseHeader()
    local head = W.head
    if not head then
        return
    end
    head:SetFrameStrata("DIALOG")
    if head.SetFrameLevel and (head.GetFrameLevel and head:GetFrameLevel() or 0) < W.HEADER_LEVEL then
        head:SetFrameLevel(W.HEADER_LEVEL)
    end
    head:SetAlpha(1)
    head:Show()
end

-- The first setup (UI.showWelcome) hides the window until it is done: the window is laid out and
-- the game's frame kept off screen as when it shows, but only the setup is on screen.
function W.veil()
    local win = W.frame
    if win and win:IsShown() then
        W.veiled = true
        win:Hide()
    end
end

function W.hide()
    W.veiled = nil
    if W.menu then
        W.menu:Hide()
    end
    if W.view == "standard" then
        W.view = "codex"
    end
    W.otherTab = nil
    W.otherTabName = nil
    W.moreList = nil
    if UI.housePage then
        UI.housePage(nil)
    end
    if W.frame then
        W.frame:Hide()
    end
    return W.placeHouse()
end

local function addonTabShown()
    if UI.tabPage and UI.tabPage:IsShown() then
        return true
    end
    local state = UI.tabLib and UI.tabLib.internalState
    if not state or type(state.Tabs) ~= "table" then
        return false
    end
    for _, tab in ipairs(state.Tabs) do
        local page = rawget(tab, "frameRef")
        if page and page:IsShown() then
            return true
        end
    end
    return false
end

function UI.canShowStandardAuction()
    if
        W.view ~= "codex"
        or not W.frame
        or not W.frame:IsShown()
        or not F.AH.isOpen()
        or (W.nativeHouse and W.nativeHouse.frame ~= AuctionHouseFrame)
        or (InCombatLockdown and InCombatLockdown())
        or (F.Trade.op and F.Trade.op.state == "awaiting")
        or F.Trade.postingNow()
    then
        return false
    end
    if addonTabShown() then
        local buy = houseTab(AuctionHouseFrame, "buy")
        return type(buy) == "table" and type(buy.Click) == "function" and (not buy.IsEnabled or buy:IsEnabled())
    end
    return true
end

function UI.showStandardAuction()
    if not UI.canShowStandardAuction() then
        return false
    end
    local buy = addonTabShown() and houseTab(AuctionHouseFrame, "buy")
    F.Trade.cancel()
    UI.frame:Hide()
    if not W.hide() or (buy and (not pcall(buy.Click, buy) or addonTabShown())) then
        W.show("codex")
        return false
    end
    if F.Trade.pendingPost then
        F.Trade.dismissPostWarning()
    end
    if UI.welcomeFrame then
        UI.welcomeFrame:Hide()
    end
    W.view = "standard"
    return true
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
    -- An embedded page that moves the game's frame up a strata would cover the header and More.
    if hooksecurefunc and type(house.SetFrameStrata) == "function" then
        pcall(hooksecurefunc, house, "SetFrameStrata", function(_, strata)
            if W.view == "other" and strata ~= "HIGH" and not W.placing and W.frame and W.frame:IsShown() then
                W.placeHouse()
                W.raiseHeader()
            end
        end)
    end
end
