-- Forever Flip's simple mode: a small window beside the auction house with the three everyday
-- jobs (buy, sell, my auctions) and one big button for each, and the welcome page of the first
-- opening. Expert mode is the Forever Flip tab. The buttons do what the tab's buttons do (F.Trade,
-- F.Deals). Both modes share typography, item rims and header controls.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local MESSAGES = S.MESSAGES
local icon = S.icon
local nameOf = S.nameOf
local button = S.button
local editbox = S.editbox
local text = S.text

-- The small window sits beside our auction window.
-- Reserve a dedicated status line below the scrollable list.
-- The model's .swin (its CSS sizes): 16 in at the sides; the header to 56, the tabs 37 high with 10
-- under them, Full scan and Check all 36 high with 10 under them, rows of 38, the status line 34
-- high and the big button 50 high, 16 over the foot.
-- 599 high: nine rows of 38 under the tools, as the model's window fits (538, the old auction house's
-- height, left seven and an empty band above the status line).
local WIDTH, HEIGHT, ROWS, ROW = 400, 599, 9, 38.5
local HOUSE_GAP = 8
-- Rows made: the window takes the auction house's height, so the list shows as many as fit.
local MAX_ROWS = 20
local PAD, TABS_TOP, TOOLS_TOP = 15, 58, 107
local LIST_TOP = 153
-- The Sell tab's post bar (the model's .postbar.compact): Sale over Price and Quantity (3 : 1) over
-- Duration, cells 32 high with their 9 px caption 5 over them, 8 apart; it sits over the status line.
local CELL_H, CAPTION, POST_GAP = 32, 14, 8
local POST_H = 3 * (CELL_H + CAPTION) + 2 * POST_GAP
-- The theme's face for one of the game's fonts, so no text in this window keeps the game's own.
local function face(name)
    return UI.theme and UI.theme.fontName(name) or name
end
local LOGO = "Interface\\AddOns\\ForeverFlip\\Media\\Logo"

-- A button of the game's, that redraws the window after its click.
local function action(parent, caption, width, onClick)
    return button(parent, caption, width, function(self)
        onClick(self)
        UI.refresh()
    end)
end

-- A movable window with the frame the auction house itself has: portrait, title, close button.
local function window(name, width, height, title)
    local template = name == "ForeverFlipSimple" and "PortraitFrameTemplate" or nil
    local w = CreateFrame("Frame", name, UIParent, template)
    w:SetSize(width, height)
    w.simpleLayout = name == "ForeverFlipSimple"
    -- Over the auction house frame (HIGH, in our window), whose search bar covered its header.
    w:SetFrameStrata(name == "ForeverFlipSimple" and "DIALOG" or "HIGH")
    w:SetClampedToScreen(true)
    w:EnableMouse(true)
    w:SetMovable(true)
    w:RegisterForDrag("LeftButton")
    local portrait = rawget(w, "PortraitContainer")
    if portrait and portrait.portrait then
        portrait.portrait:SetTexture(LOGO, nil, nil, "TRILINEAR")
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

local function place(w)
    local at = F.db.settings[w.remember]
    w:ClearAllPoints()
    local win = UI.win and UI.win.frame
    w.dockWidth = 0
    if type(at) == "table" then
        w:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at.x, at.y)
    elseif win and win:IsShown() then
        w.dockWidth = WIDTH + HOUSE_GAP
        w:SetPoint("TOPLEFT", win, "TOPRIGHT", HOUSE_GAP, 0)
    elseif AuctionHouseFrame then
        w:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", HOUSE_GAP, 0)
    else
        w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

-- Modes
function UI.simpleMode()
    return F.db.settings.mode ~= "expert"
end

-- As the model: Simple mode keeps our window on its Buy tab (the game's Buy page inside it, never
-- the game's own window) and opens the small window beside it; Expert mode closes the small one
-- and goes back to Forever Flip's page.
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
        UI.win.shiftFor(0)
    end
    if F.AH.isOpen() then
        UI.win.show("codex")
    end
end

-- The welcome window: the first opening walks through a short setup, and after an update it opens
-- on what is new. Five steps on a rail at the left: Welcome (the release notes), Look (interface,
-- workspace, window size), Trading (the five presets), Limits (spending) and Helpers (sniper, deal
-- banner, tooltip prices, automatic scan). A choice of preset, limit or helper applies at once; the
-- workspace on Finish, and the interface after a reload, as Settings does. Nothing here buys or posts.
local WELCOME_W, WELCOME_H, RAIL_W = 760, 548, 186
local WELCOME_STEPS = {
    { "sparkles", "Welcome" },
    { "layout-grid", "Look" },
    { "target", "Trading" },
    { "wallet", "Limits" },
    { "settings", "Helpers" },
}
local PRESET_NOTES = {
    careful = { "target", "Higher margins" },
    balanced = { "chart-no-axes-column-increasing", "Moderate limits" },
    aggressive = { "trending-up", "More opportunities" },
    hardcore = { "wallet", "Keep more gold" },
    vendorHunter = { "shopping-bag", "Small vendor profits" },
}
-- Who each preset is for, the first line of its tooltip on the Trading step.
local PRESET_WHO = {
    careful = "For a start: only clear deals with a high margin, so fewer of them and little at risk.",
    balanced = "The usual choice: a fair margin, and most of your gold may go into deals.",
    aggressive = "More deals with thinner margins, and nearly all your gold may go out at once.",
    hardcore = "For a hardcore realm, where a death loses the gold you carry: clear deals, less gold out at once.",
    vendorHunter = "Small, safe profits: items a merchant pays more for than they cost on the auction house.",
}

-- A preset's eight thresholds in plain words, for a player who has never seen them.
local function presetTip(name)
    local p = UI.PRESETS[name]
    local pct = function(v)
        return math.floor(v * 100 + 0.5)
    end
    return L(PRESET_WHO[name] or "")
        .. "\n\n"
        .. string.format(
            L("Resale: a deal needs at least %s profit and %d%% ROI."),
            U.money(p.minProfit),
            pct(p.minROI)
        )
        .. "\n"
        .. string.format(
            L("To vendor: at least %s profit an item and %s a deal, %d%% ROI."),
            U.money(p.vendorMinProfit),
            U.money(p.vendorMinDeal),
            pct(p.vendorMinROI)
        )
        .. "\n"
        .. string.format(
            L("One deal may use %d%% of your gold; one item may hold %d%% of it."),
            pct(p.spendShare),
            pct(p.itemShare)
        )
        .. "\n"
        .. string.format(L("Deal banner from %s profit."), U.money(p.alertMinProfit))
        .. "\n\n"
        .. L(
            "ROI (return on investment): the profit as a share of what you pay. 20% ROI is 2g profit on a 10g purchase."
        )
end

local SHARES = { 0.25, 0.4, 0.65, 0.8, 0.95 }
local SCALES = { 80, 90, 100, 110 }
local HELPERS = {
    { "sniper", "Sniper", "Looks for cheap new listings between full scans." },
    { "alerts", "Deal banner", "A banner for each new deal. Click it to open the deal." },
    { "alertSound", "Deal sound", "A sound and a taskbar flash when a deal appears." },
    { "tooltipPrices", "Prices in tooltips", "Price history and sales lines in item tooltips." },
    { "autoScan", "Automatic full scan", "A full scan every 15 minutes while the auction house is open." },
}

-- A selectable card: a panel with an icon, a title and up to two lines under it. A choice is marked
-- by a tint and a bar down its left edge; a helper (`toggle`) has an on/off switch at the right, so
-- neither runs under the text as the old bottom bar did.
local function welcomeCard(parent, th, iconName, title, detail, width, height, onClick, toggle)
    local c = th.rgb
    local card = CreateFrame("Button", nil, parent)
    card:SetSize(width, height)
    th.panel(card, c.ink, c.line)
    local hover = th.rect(card, "HIGHLIGHT", 0, c.white, 0.04)
    hover:SetAllPoints(card)
    local tint = th.rect(card, "ARTWORK", 0, c.blue, 0.12)
    tint:SetAllPoints(card)
    local edge = th.rect(card, "ARTWORK", 1, c.blue)
    edge:SetPoint("TOPLEFT", 1, -1)
    edge:SetPoint("BOTTOMLEFT", 1, 1)
    edge:SetWidth(3)
    local right = -12
    local track, knob
    if toggle then
        track = th.rect(card, "ARTWORK", 2, c.panel2)
        track:SetSize(34, 18)
        track:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12, -12)
        knob = th.rect(card, "OVERLAY", 3, c.muted)
        knob:SetSize(12, 12)
        right = -56
    end
    local picture = card:CreateTexture(nil, "OVERLAY")
    th.asset(picture, "icon-" .. iconName, 16, 16)
    picture:SetSize(16, 16)
    picture:SetPoint("TOPLEFT", 14, -13)
    local name = card:CreateFontString(nil, "OVERLAY")
    name:SetFontObject(th.strong("ForeverFlipWelcomeCardName", 13, c.white))
    name:SetPoint("TOPLEFT", 38, -13)
    name:SetPoint("RIGHT", card, "RIGHT", right, 0)
    name:SetHeight(16)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    name:SetText(L(title))
    local line = card:CreateFontString(nil, "OVERLAY")
    line:SetFontObject(th.text("ForeverFlipWelcomeCardLine", 11, c.muted))
    line:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -38)
    line:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -14, 8)
    line:SetJustifyH("LEFT")
    line:SetJustifyV("TOP")
    line:SetText(L(detail))
    card.line = line
    function card.select(on)
        tint:SetShown(on and not toggle)
        edge:SetShown(on and not toggle)
        local color = on and c.word or c.white
        picture:SetVertexColor(color[1], color[2], color[3])
        name:SetTextColor(color[1], color[2], color[3])
        if toggle then
            local t = on and c.blue or c.panel2
            track:SetColorTexture(t[1], t[2], t[3], 1)
            local k = on and c.white or c.muted
            knob:SetColorTexture(k[1], k[2], k[3], 1)
            knob:ClearAllPoints()
            knob:SetPoint(on and "RIGHT" or "LEFT", track, on and "RIGHT" or "LEFT", on and -3 or 3, 0)
        end
    end
    card:SetScript("OnClick", function(self)
        F.Engine.input()
        onClick(self)
    end)
    card.select(false)
    return card
end

-- A row of small toggle buttons (window size, share per deal): the chosen one shows as on.
local function chips(parent, th, values, label, width, onPick)
    local row = {}
    for i, value in ipairs(values) do
        local b = button(parent, label(value), width, function()
            onPick(value)
        end)
        b:SetHeight(28)
        if i > 1 then
            b:SetPoint("LEFT", row[i - 1], "RIGHT", 6, 0)
        end
        b.value = value
        row[i] = b
    end
    function row.select(current)
        for _, b in ipairs(row) do
            th.variant(b, b.value == current and "cell-on" or "cell", true)
        end
    end
    return row
end

local function welcomeText(parent, font, value, justify)
    local f = parent:CreateFontString(nil, "OVERLAY")
    f:SetFontObject(font)
    f:SetJustifyH(justify or "LEFT")
    f:SetJustifyV("TOP")
    f:SetText(value and L(value) or "")
    return f
end

local function saveVisit(self)
    local gold = tonumber(self:GetText())
    F.db.settings.spendLimit = gold and math.max(0, math.floor(gold)) or 0
    self:SetText(tostring(F.db.settings.spendLimit))
end

local function welcomeNotes(w, page, span, section, body)
    local th = UI.theme
    local c = th.rgb
    local hello =
        page(1, "Welcome to Forever Flip", "A few choices and you are ready. Every trade still needs your click.")
    w.hello = hello
    local notes = CreateFrame("Frame", nil, hello)
    notes:SetPoint("TOPLEFT", hello, "TOPLEFT", 0, -62)
    notes:SetPoint("BOTTOMRIGHT", hello, "BOTTOMRIGHT", 0, 0)
    th.panel(notes, c.ink, c.line)
    w.notes = notes
    w.noteLines = {}
    function w.fillNotes(mode)
        for _, line in ipairs(w.noteLines) do
            line:Hide()
        end
        local index = 0
        local function add(font, value, indent, gap)
            index = index + 1
            local line = w.noteLines[index]
            if not line then
                line = notes:CreateFontString(nil, "OVERLAY")
                line:SetJustifyH("LEFT")
                line:SetJustifyV("TOP")
                w.noteLines[index] = line
            end
            line:SetFontObject(font)
            line:ClearAllPoints()
            if index == 1 then
                line:SetPoint("TOPLEFT", notes, "TOPLEFT", 16 + indent, -14)
            else
                line:SetPoint(
                    "TOPLEFT",
                    w.noteLines[index - 1],
                    "BOTTOMLEFT",
                    indent - (w.noteLines[index - 1].indent or 0),
                    -gap
                )
            end
            line.indent = indent
            line:SetWidth(span - 32 - indent)
            line:SetText(value)
            line:Show()
        end
        local entries = F.changesSince and F.changesSince(mode == "update" and F.db.seenVersion or nil, 2) or {}
        for n, entry in ipairs(entries) do
            add(section, string.format(L("What's new in %s"), entry.version), 0, n > 1 and 14 or 0)
            for _, item in ipairs(entry.lines) do
                add(body, "•  " .. L(item), 0, 7)
            end
        end
        if #entries == 0 then
            add(body, L("No release notes for this version."), 0, 0)
        end
    end
end

local function welcomeLook(w, page, half, section)
    local th = UI.theme
    local look = page(2, "How Forever Flip looks", "Pick the interface and the workspace you start in.")
    local styleHead = welcomeText(look, section, "Interface")
    styleHead:SetPoint("TOPLEFT", look, "TOPLEFT", 0, -62)
    w.modernCard = welcomeCard(
        look,
        th,
        "sparkles",
        "Modern",
        "The dark Forever Flip window with charts and tiles.",
        half,
        80,
        function()
            w.choice.classic = false
            w.refreshPage()
        end
    )
    w.modernCard:SetPoint("TOPLEFT", styleHead, "BOTTOMLEFT", 0, -8)
    w.classicCard = welcomeCard(
        look,
        th,
        "book",
        "Classic 3.5",
        "The game's own frames and colours. Applies after a reload.",
        half,
        80,
        function()
            w.choice.classic = true
            w.refreshPage()
        end
    )
    w.classicCard:SetPoint("LEFT", w.modernCard, "RIGHT", 12, 0)
    local modeHead = welcomeText(look, section, "Workspace")
    modeHead:SetPoint("TOPLEFT", w.modernCard, "BOTTOMLEFT", 0, -18)
    w.simpleCard = welcomeCard(
        look,
        th,
        "list",
        "Simple mode",
        "A compact list beside Buy for quick purchases and sales.",
        half,
        80,
        function()
            w.choice.mode = "simple"
            w.refreshPage()
        end
    )
    w.simpleCard:SetPoint("TOPLEFT", modeHead, "BOTTOMLEFT", 0, -8)
    w.expertCard = welcomeCard(
        look,
        th,
        "expert",
        "Expert mode",
        "All strategies, price charts and detailed trading controls.",
        half,
        80,
        function()
            w.choice.mode = "expert"
            w.refreshPage()
        end
    )
    w.expertCard:SetPoint("LEFT", w.simpleCard, "RIGHT", 12, 0)
    local sizeHead = welcomeText(look, section, "Window size")
    sizeHead:SetPoint("TOPLEFT", w.simpleCard, "BOTTOMLEFT", 0, -18)
    w.scaleChips = chips(
        look,
        th,
        SCALES,
        function(v)
            return v .. "%"
        end,
        64,
        function(v)
            UI.setUIScale(v)
            w.refreshPage()
        end
    )
    w.scaleChips[1]:SetPoint("TOPLEFT", sizeHead, "BOTTOMLEFT", 0, -8)
    -- Pixel Perfect, as in Settings -> Interface: the size that draws every line on whole pixels.
    w.pixel = button(look, "Pixel Perfect", 127, function()
        UI.setPixelPerfect(true)
        w.refreshPage()
    end)
    w.pixel:SetHeight(28)
    w.pixel:SetPoint("LEFT", w.scaleChips[#w.scaleChips], "RIGHT", 12, 0)
end

local function welcomeTrading(w, page, span, sub)
    local th = UI.theme
    local trade =
        page(3, "Your trading profile", "Sets the eight deal thresholds. You can fine-tune them in Settings later.")
    w.presetCards = {}
    local third = math.floor((span - 24) / 3)
    for i, name in ipairs(UI.PRESET_ORDER or {}) do
        local spec, note = UI.PRESETS[name], PRESET_NOTES[name] or { "target", "" }
        local detail = L(note[2])
            .. "\n"
            .. string.format(L("%d%% ROI · %d%% per deal"), spec.minROI * 100, spec.spendShare * 100)
        local card = welcomeCard(trade, th, note[1], UI.PRESET_LABELS[name], detail, third, 90, function()
            UI.applyPreset(name)
            w.refreshPage()
        end)
        card.line:SetText(detail)
        UI.tip(card, UI.PRESET_LABELS[name], presetTip(name), "ANCHOR_RIGHT")
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        card:SetPoint("TOPLEFT", trade, "TOPLEFT", col * (third + 12), -62 - row * 102)
        card.preset = name
        w.presetCards[#w.presetCards + 1] = card
    end
    -- What the two numbers on each card mean, for a first visit.
    local roi = welcomeText(trade, sub, nil)
    roi:SetPoint("TOPLEFT", trade, "TOPLEFT", 0, -62 - 2 * 102 - 4)
    roi:SetPoint("RIGHT", trade, "RIGHT", 0, 0)
    roi:SetText(
        L("ROI is the profit as a share of what you pay: 20% ROI is 2g profit on a 10g purchase.")
            .. "\n"
            .. L("Per deal: the most of your gold one purchase may use. Point at a profile for all its numbers.")
    )
end

local function welcomeLimits(w, page, section, sub)
    local th = UI.theme
    local limits = page(4, "Spending limits", "Forever Flip never buys above these, whatever the deal.")
    local visitHead = welcomeText(limits, section, "Gold one auction house visit may spend")
    visitHead:SetPoint("TOPLEFT", limits, "TOPLEFT", 0, -62)
    w.visit = editbox(limits, 120)
    w.visit:SetPoint("TOPLEFT", visitHead, "BOTTOMLEFT", 4, -10)
    w.visit:SetNumeric(true)
    w.visit:SetScript("OnEditFocusLost", saveVisit)
    w.visit:SetScript("OnTextChanged", function(self, typed)
        local gold = typed and tonumber(self:GetText())
        if gold then
            F.db.settings.spendLimit = math.max(0, math.floor(gold))
        end
    end)
    w.visit:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    local visitNote = welcomeText(limits, sub, "Gold. 0 means no limit.")
    visitNote:SetPoint("LEFT", w.visit, "RIGHT", 12, 0)
    local shareHead = welcomeText(limits, section, "Share of your gold one deal may use")
    shareHead:SetPoint("TOPLEFT", w.visit, "BOTTOMLEFT", -4, -22)
    w.shareChips = chips(
        limits,
        th,
        SHARES,
        function(v)
            return math.floor(v * 100 + 0.5) .. "%"
        end,
        64,
        function(v)
            F.db.settings.spendShare = v
            if F.Scan.onSettings then
                F.Scan.onSettings(true)
            end
            w.refreshPage()
        end
    )
    w.shareChips[1]:SetPoint("TOPLEFT", shareHead, "BOTTOMLEFT", 0, -8)
    local limitNote = welcomeText(limits, sub, "A smaller share keeps more gold in your bags for the next deal.")
    limitNote:SetPoint("TOPLEFT", w.shareChips[1], "BOTTOMLEFT", 0, -14)
    limitNote:SetPoint("RIGHT", limits, "RIGHT", 0, 0)
end

local function welcomeHelpers(w, page, half)
    local th = UI.theme
    local helpers = page(5, "Helpers", "Turn on what should work for you. Each one can be changed in Settings.")
    w.helperCards = {}
    for i, h in ipairs(HELPERS) do
        local card = welcomeCard(
            helpers,
            th,
            i == 1 and "crosshair" or i == 4 and "search" or i == 5 and "refresh-cw" or "sparkles",
            h[2],
            h[3],
            half,
            76,
            function()
                UI.optionSet(h[1], not UI.optionChecked(h[1]))
                w.refreshPage()
            end,
            true
        )
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        card:SetPoint("TOPLEFT", helpers, "TOPLEFT", col * (half + 12), -62 - row * 88)
        card.setting = h[1]
        w.helperCards[i] = card
    end
end

local function welcomeNavigation(w)
    local th = UI.theme
    local c = th.rgb
    local foot = th.rect(w, "ARTWORK", 0, c.line)
    foot:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 16, 58)
    foot:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -16, 58)
    foot:SetHeight(1)
    w.skip = button(w, "Skip setup", 120, function()
        w.finish()
    end)
    w.skip:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 16, 16)
    w.nextButton = button(w, "Next", 140, function()
        if w.step >= #WELCOME_STEPS then
            w.finish()
        else
            w.go(w.step + 1)
        end
    end)
    w.nextButton:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -16, 16)
    th.variant(w.nextButton, "primary", true)
    w.back = button(w, "Back", 100, function()
        w.go(w.step - 1)
    end)
    w.back:SetPoint("RIGHT", w.nextButton, "LEFT", -8, 0)
    w.dots = welcomeText(w, th.text("ForeverFlipWelcomeDots", 11, c.dim), nil, "RIGHT")
    w.dots:SetSize(110, 20)
    w.dots:SetPoint("RIGHT", w.back, "LEFT", -16, 0)
    w.dots:SetJustifyV("MIDDLE")

    function w.refreshPage()
        local s = F.db.settings
        for i, b in ipairs(w.stepButtons) do
            b.select(i == w.step)
        end
        for i, p in ipairs(w.pages) do
            p:SetShown(i == w.step)
        end
        local classic = w.choice.classic
        if classic == nil then
            classic = s.classicUI == true
        end
        w.modernCard.select(not classic)
        w.classicCard.select(classic)
        local mode = w.choice.mode or (s.openSimple and "simple" or "expert")
        w.simpleCard.select(mode == "simple")
        w.expertCard.select(mode == "expert")
        local scale = UI.uiScalePercent and UI.uiScalePercent() or 100
        local exact = s.pixelPerfect == true
        w.scaleChips.select(not exact and scale or nil)
        th.variant(w.pixel, exact and "cell-on" or "cell", true)
        local active = UI.currentPreset and UI.currentPreset()
        for _, card in ipairs(w.presetCards) do
            card.select(card.preset == active)
        end
        if not w.visit:HasFocus() then
            w.visit:SetText(tostring(tonumber(s.spendLimit) or 0))
        end
        w.shareChips.select(s.spendShare)
        for _, card in ipairs(w.helperCards) do
            card.select(UI.optionChecked(card.setting))
        end
        w.back:SetEnabled(w.step > 1)
        w.nextButton:SetText(L(w.step >= #WELCOME_STEPS and "Finish" or "Next"))
        w.dots:SetText(string.format(L("Step %d of %d"), w.step, #WELCOME_STEPS))
    end
    function w.go(i)
        w.step = math.max(1, math.min(#WELCOME_STEPS, i))
        w.refreshPage()
    end
    -- Finish (or Skip): the workspace chosen opens now, a new interface after the reload question.
    function w.finish()
        local s = F.db.settings
        if w.visit:HasFocus() then
            w.visit:ClearFocus()
        end
        saveVisit(w.visit)
        F.db.introSeen, F.db.seenVersion = true, F.version
        local mode = w.choice.mode
        if mode then
            s.openSimple = mode == "simple"
            s.startTab = "codex"
        end
        local first = UI.win and UI.win.veiled
        w:Hide()
        w.release() -- the first setup's window opens in the chosen workspace
        if mode and not first then
            UI.setMode(mode)
        end
        local classic = w.choice.classic
        if classic ~= nil and classic ~= (s.classicUI == true) then
            s.classicUI = classic or nil
            UI.common.askReload()
        end
        UI.refresh()
    end
    -- The two workspace cards stand for the old page's two choices (simpleChoice, expertChoice).
    w.simpleChoice, w.expertChoice = w.simpleCard, w.expertCard
    -- The end of the first setup, by Finish, Skip or the close button: the auction window it kept
    -- hidden opens as a later visit would. The auction house closing first (UI.auctionHouseClosed
    -- lifts the veil before this) leaves the setup to come again.
    function w.release()
        F.db.seenVersion = F.version
        if UI.win and UI.win.veiled then
            UI.win.veiled = nil
            F.db.introSeen = true
            if F.AH.isOpen() then
                UI.auctionHouseShown()
            end
        end
    end
    w:HookScript("OnHide", w.release)
    w.close:SetScript("OnClick", function()
        w:Hide()
        w.release()
    end)
end

local function buildWelcome()
    local th = UI.theme
    local c = th.rgb
    local w = window("ForeverFlipWelcome", WELCOME_W, WELCOME_H, U.name)
    UI.scaleWindow(w, WELCOME_W, WELCOME_H)
    -- The header's violet line from the rail's edge across, not from the middle of the header (252
    -- is where the main window's wordmark ends).
    local headerPlace = rawget(w, "ffHeaderPlace")
    if headerPlace then
        headerPlace(-44, 16, 16)
    end
    w:SetFrameStrata("DIALOG")
    w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    w.choice = {}
    local title = th.strong("ForeverFlipWelcomeHeading", 18, c.white)
    local sub = th.text("ForeverFlipWelcomeSub", 12, c.muted)
    local body = th.text("ForeverFlipWelcomeBody", 12, c.soft)
    local section = th.strong("ForeverFlipWelcomeSection", 12, c.word)

    -- The rail: the steps, the current one marked.
    local rail = CreateFrame("Frame", nil, w)
    rail:SetPoint("TOPLEFT", w, "TOPLEFT", 16, -60)
    rail:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 16, 66)
    rail:SetWidth(RAIL_W)
    th.panel(rail, c.plate, c.line)
    local version = welcomeText(rail, th.text("ForeverFlipWelcomeVersion", 11, c.dim), nil, "LEFT")
    version:SetPoint("BOTTOMLEFT", rail, "BOTTOMLEFT", 14, 12)
    version:SetText(U.name .. " " .. tostring(F.version))
    w.stepButtons = {}
    for i, step in ipairs(WELCOME_STEPS) do
        local b = CreateFrame("Button", nil, rail)
        b:SetSize(RAIL_W - 12, 38)
        b:SetPoint("TOPLEFT", rail, "TOPLEFT", 6, -8 - (i - 1) * 42)
        local hover = th.rect(b, "HIGHLIGHT", 0, c.white, 0.05)
        hover:SetAllPoints(b)
        local on = th.rect(b, "ARTWORK", 0, c.blue, 0.16)
        on:SetAllPoints(b)
        local bar = th.rect(b, "ARTWORK", 1, c.blue)
        bar:SetPoint("TOPLEFT", 0, 0)
        bar:SetPoint("BOTTOMLEFT", 0, 0)
        bar:SetWidth(3)
        local number = welcomeText(b, th.text("ForeverFlipWelcomeStepNo", 11, c.dim), nil, "CENTER")
        number:SetPoint("LEFT", b, "LEFT", 12, 0)
        number:SetSize(16, 16)
        number:SetJustifyV("MIDDLE")
        number:SetText(tostring(i))
        local picture = b:CreateTexture(nil, "OVERLAY")
        th.asset(picture, "icon-" .. step[1], 16, 16)
        picture:SetSize(16, 16)
        picture:SetPoint("LEFT", b, "LEFT", 34, 0)
        local name = welcomeText(b, th.strong("ForeverFlipWelcomeStep", 13, c.white), step[2])
        name:SetPoint("LEFT", b, "LEFT", 58, 0)
        name:SetJustifyV("MIDDLE")
        function b.select(active)
            on:SetShown(active)
            bar:SetShown(active)
            local color = active and c.word or c.muted
            picture:SetVertexColor(color[1], color[2], color[3])
            name:SetTextColor(
                active and c.white[1] or c.muted[1],
                active and c.white[2] or c.muted[2],
                active and c.white[3] or c.muted[3]
            )
        end
        b:SetScript("OnClick", function()
            F.Engine.input()
            w.go(i)
        end)
        w.stepButtons[i] = b
    end

    -- The pages, each filling the area right of the rail.
    w.pages = {}
    local function page(i, heading, lead)
        local p = CreateFrame("Frame", nil, w)
        p:SetPoint("TOPLEFT", rail, "TOPRIGHT", 22, 0)
        p:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -22, 66)
        p.heading = welcomeText(p, title, heading)
        p.heading:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -2)
        p.heading:SetPoint("RIGHT", p, "RIGHT", 0, 0)
        p.lead = welcomeText(p, sub, lead)
        p.lead:SetPoint("TOPLEFT", p.heading, "BOTTOMLEFT", 0, -6)
        p.lead:SetPoint("RIGHT", p, "RIGHT", 0, 0)
        p:Hide()
        w.pages[i] = p
        return p
    end
    local span = WELCOME_W - RAIL_W - 16 - 44

    local half = math.floor((span - 12) / 2)
    welcomeNotes(w, page, span, section, body)
    welcomeLook(w, page, half, section)
    welcomeTrading(w, page, span, sub)
    welcomeLimits(w, page, section, sub)
    welcomeHelpers(w, page, half)
    welcomeNavigation(w)
    return w
end

-- `mode`: "update" opens on what is new since the version last seen; otherwise the setup from its
-- first step (the first opening, the launcher's Welcome window button).
function UI.showWelcome(mode)
    local w = UI.welcomeFrame
    if not w then
        w = buildWelcome()
        UI.welcomeFrame = w
    end
    w.choice = {}
    local update = mode == "update"
    w.hello.heading:SetText(
        update and string.format(L("Forever Flip is updated to %s"), tostring(F.version))
            or L("Welcome to Forever Flip")
    )
    w.hello.lead:SetText(
        update and L("Here is what changed. Next walks through the setup again, if you like.")
            or L("A few choices and you are ready. Every trade still needs your click.")
    )
    w.skip:SetText(L(update and "Close" or "Skip setup"))
    w.fillNotes(mode)
    w.go(1)
    w:Show()
end

-- Opening the auction house drew the window three times over a few frames: the page it was left
-- on, then the start page, then the page filled once the sizes were known. It now opens see-through
-- and shows itself two frames later, laid out and filled, in one go.
local function unveil(win)
    if not (win and C_Timer and C_Timer.After) then
        return
    end
    win:SetAlpha(0)
    C_Timer.After(0, function()
        C_Timer.After(0, function()
            if win:IsShown() and UI.refresh then
                UI.refresh()
            end
            win:SetAlpha(1)
        end)
    end)
end

-- After an update the welcome opens once on what is new (F.db.seenVersion, set when it closes).
local function newsAfterUpdate()
    if F.db.introSeen and F.db.seenVersion ~= F.version then
        UI.showWelcome("update")
    end
end

function UI.auctionHouseShown()
    local first = not F.db.introSeen
    local s = F.db.settings
    if UI.win and UI.win.create and (first or not s.openSimple) then
        unveil(UI.win.create())
    end
    if not first and s.openSimple then
        UI.setMode("simple")
        newsAfterUpdate()
        return
    end
    s.mode = "expert"
    if UI.simple then
        UI.simple:Hide()
        UI.win.shiftFor(0)
    end
    if not first and s.startTab == "buy" then
        UI.win.show("buy")
        newsAfterUpdate()
        return
    end
    UI.win.show("codex")
    if s.openPage and UI.frame then
        UI.show(s.openPage)
    end
    if first then
        -- Until the first setup is done only the setup shows (UI.win.veil); its end opens the window.
        UI.showWelcome()
        UI.win.veil()
    else
        newsAfterUpdate()
    end
end

function UI.auctionHouseClosed()
    UI.awaitingHouse = nil
    UI.win.hide()
    if UI.simple then
        UI.simple:Hide()
        UI.win.shiftFor(0)
    end
    if UI.welcomeFrame then
        UI.welcomeFrame:Hide()
    end
end

-- The simple window
local state = { tab = "buy", offset = 0 }
UI.simpleState = state

local function dealRow(d)
    local profit = U.finite(d.profit) and d.profit or nil
    local detail = UI.dealStateText and UI.dealStateText(d)
        or string.format(L("Buy %d for %s"), d.qty or 1, U.largeMoney(d.cost or 0))
    if detail == UI.C.white .. L("from scan") .. "|r" then
        detail = L("from scan")
    end
    local value = profit and ((profit < 0 and "-" or "") .. U.largeMoney(math.abs(profit))) or U.largeMoney(d.cost or 0)
    return d.qty or 1, detail, value, profit == nil or profit >= 0
end

local function sellRow(item, counts)
    local count = counts[item.key] or 0
    local price = F.Trade.clickPrice(item)
    local quote = not price and F.Trade.quote(item.key, item.id)
    local guess = quote and U.finite(quote.post) and quote.post > 0 and "~ " .. U.largeMoney(quote.post)
    local vendor = F.Trade.sellWay(item.key, item.id, count) == "vendor"
    local detail = vendor and (UI.C.warn .. L("Vendor") .. "|r") or (UI.C.good .. L("AH") .. "|r")
    return count, detail, price and U.largeMoney(price) or guess or L("price not checked")
end

local STATUS = { sold = "sold", undercut = "undercut", cheapest = "cheapest", alone = "only yours" }

local function auctionRow(a)
    local status = F.Trade.ownedStatus(a)
    local detail = (status == "undercut" and UI.C.bad or UI.C.good) .. L(STATUS[status] or "not checked") .. "|r"
    return a.qty, detail, U.largeMoney(a.price or 0)
end

local TABS = {
    { id = "buy", label = "Buy", amount = "Profit", format = dealRow, empty = "No deals yet. Scan the auction house." },
    { id = "sell", label = "Sell", amount = "Price each", empty = "Nothing in your bags to post." },
    { id = "auctions", label = "My auctions", amount = "Status", format = auctionRow, empty = "You have no auctions." },
}

-- What the services see while this window is the one in use (Engine.screen).
function UI.simpleScreen(screen)
    local current = UI.simpleState
    local w = UI.simple
    if not (w and w:IsShown()) then
        return false
    end
    screen.frame, screen.shown, screen.simple = true, true, true
    screen.section = current.tab == "buy" and "deals" or current.tab == "sell" and "sell" or "auctions"
    screen.filter, screen.selected, screen.selectedAt = "all", current.selected, current.selectedAt
    screen.buyHoverKey, screen.vendorOrder, screen.order = current.hover, nil, nil
    screen.pointer = w.IsMouseOver and w:IsMouseOver() and true or false
    return true
end

function UI.common.simpleControls(tabs, selection)
    local function tabOf(id)
        for _, t in ipairs(tabs) do
            if t.id == id then
                return t
            end
        end
        return tabs[1]
    end

    local function select_(key)
        local op = F.Trade.op
        if op and (op.state == "quote" or op.state == "quoted") and not F.Trade.matchesQuote(key, "all") then
            F.Trade.cancel() -- Confirm must never buy an item other than the selected one
        end
        selection.selected, selection.selectedAt = key, F.Engine.clock()
        if selection.tab == "buy" and key then
            F.Trade.checkSelection(key)
        end
    end

    -- A deal picked for the player (the buy keys) is highlighted here too.
    F.Engine.listen("select", function(key)
        local w = UI.simple
        if w and w:IsShown() and selection.tab == "buy" then
            selection.selected, selection.selectedAt = key, F.Engine.clock()
        end
    end)

    local function readSellPrices(list)
        if not list or not F.AH.isOpen() then
            selection.asked = nil
            return
        end
        selection.asked = selection.asked or {}
        local now, due = F.Engine.clock(), {}
        for _, item in ipairs(list) do
            if now - (selection.asked[item.key] or -1000) > 300 then
                selection.asked[item.key] = now
                due[#due + 1] = item
            end
        end
        if #due > 0 then
            F.Trade.readPrices(due)
        end
    end
    return tabOf, select_, readSellPrices
end

local tabOf, select_, readSellPrices = UI.common.simpleControls(TABS, state)

local function say(why)
    if why then
        F.Engine.notify(why)
    end
end

-- The item Post acts on: the selected one, else the next of the list (the model's .next row).
local function sellTarget(list)
    list = list or F.Trade.toPostAll(true)
    for _, item in ipairs(list) do
        if item.key == state.selected then
            return item, true
        end
    end
    return list[1], false
end

-- What the post bar's boxes hold: the price typed in the coin boxes and the quantity, or nil.
local function typed(w)
    local post = w and w.post
    if not post then
        return nil, nil
    end
    local g, any = {}, false
    for i, box in ipairs(post.coins) do
        g[i] = tonumber(box:GetText())
        any = any or g[i] ~= nil
    end
    local price = any and ((g[1] or 0) * 10000 + (g[2] or 0) * 100 + (g[3] or 0)) or nil
    return price and price > 0 and price or nil, tonumber(post.qty:GetText())
end

local function clearTyped(w)
    if w and w.post then
        for _, box in ipairs(w.post.coins) do
            box:SetText("")
        end
        w.post.qty:SetText("")
    end
end

-- The auction Cancel auction acts on: the selected one, else the first that is undercut.
local function cancelTarget()
    for _, a in ipairs(F.Trade.owned or {}) do
        if not a.sold and (a.key or ("i:" .. a.id)) == state.selected then
            return a
        end
    end
end

local function primary()
    if state.tab == "buy" then
        if state.selected then
            UI.buyDeal(state.selected, "all")
        end
    elseif state.tab == "sell" then
        local w = UI.simple
        local price, qty = typed(w)
        local item, chosen = sellTarget()
        if item and (chosen or price or qty) then
            -- A chosen item or a typed price or quantity: this one item, as the player set it.
            price = price or F.Trade.clickPrice(item)
            if not price then
                say("price_unknown")
                return
            end
            local ok, why = F.Trade.post(item, qty, price, F.Trade.durationFor(item.key, qty, price))
            say(why)
            if ok then
                clearTyped(w)
                select_(nil)
            end
            return
        end
        local _, why = F.Trade.postAll(true)
        say(why)
    else
        local a = cancelTarget()
        if a then
            F.Trade.cancelAuction(a)
            select_(nil)
            return
        end
        local _, why = F.Trade.cancelNextUndercut()
        say(why)
    end
end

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
        local visible = state.tab == "auctions" and F.Trade.owned or state.visible
        local rank = {}
        for i, e in ipairs(visible or {}) do
            if e.key and not e.sold and not rank[e.key] then
                rank[e.key] = i
            end
        end
        UI.checkBatch(scope, U.inOrder(keys, rank), state.tab == "buy")
        F.Engine.changed()
        UI.refresh()
    end
end

-- The two texels on each side carry the filtered edge of each surface.
-- Keep the hit areas and FontStrings separate from the compact control art.
local function controlCrop(art, width, height, u, v)
    art:SetTexCoord((u + 2) / 512, (u + width + 6) / 512, (v + 2) / 256, (v + height + 6) / 256)
end

local function controlArt(owner, left, top, width, height, u, v)
    local art = owner:CreateTexture(nil, "BACKGROUND", nil, -6)
    art.ff = true
    art:SetTexture(UI.theme.PATH .. "simple-controls")
    controlCrop(art, width, height, u, v)
    art:SetPoint("TOPLEFT", owner, "TOPLEFT", left - 2, 2 - top)
    art:SetSize(width + 4, height + 4)
    return art
end

local function controlButton(b, width, height, u, v, style, top)
    local slice = rawget(b, "ffSlice")
    if not slice then
        return
    end
    -- Let the theme fall back to its scalable surface for translated
    -- captions, different palettes and the scan buttons' disabled state.
    slice.art = controlArt(b, 0, top or 0, width, height, u, v)
    slice.artStyle, slice.artWidth, slice.artHeight = style, width, height + (top or 0)
    if b.HookScript then
        b:HookScript("OnSizeChanged", function()
            slice:show(slice.on)
        end)
    end
    slice:show(slice.on)
end

local function primaryArt(b)
    local slice = rawget(b, "ffSlice")
    if not slice or not slice.art then
        return
    end
    local enabled = b:IsEnabled()
    local style = enabled and "btn-blue" or "btn-blue-off"
    if slice.artStyle == style then
        return
    end
    controlCrop(slice.art, slice.artWidth, slice.artHeight, 0, enabled and 196 or 136)
    slice.artStyle = style
    slice:show(slice.on)
end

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
    local c = (on or rawget(b, "hovered")) and th.rgb.white or th.rgb.muted
    b.label:SetTextColor(c[1], c[2], c[3])
end

local function tabButton(parent, width, index, caption, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 30)
    local label = text(b, "GameFontNormal")
    label:SetPoint("CENTER", b, "CENTER", 0, 0)
    label:SetText(caption)
    b.label = label
    if UI.theme then
        local th = UI.theme
        label:SetFontObject(th.text("ForeverFlipSegment", 13, th.rgb.muted))
        -- The middle third rounds inwards at both edges.
        local left = index == 1 and 0 or index == 2 and 2 / 3 or -2 / 3
        b.segFill = controlArt(b, left, 0, index == 2 and 118 or 120, 30, (index - 1) * 128, 48)
        b:SetScript("OnEnter", function(self)
            self.hovered = true
            paintTab(self, self.segFill:IsShown())
        end)
        b:SetScript("OnLeave", function(self)
            self.hovered = false
            paintTab(self, self.segFill:IsShown())
        end)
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
    UI.win.show("buy")
    local bar = AuctionHouseFrame and rawget(AuctionHouseFrame, "SearchBar")
    local box = bar and rawget(bar, "SearchBox")
    if box then
        box:SetText(name)
    end
    -- The visible Buy page owns the query and its replies. Keep the native
    -- search available on clients without the addon's full browse API.
    if not UI.searchHouseItem or not UI.searchHouseItem(name) then
        F.AH.playerBrowse(name)
    end
end

local function createRow(page, i)
    local r = CreateFrame("Button", nil, page)
    r:SetSize(WIDTH - PAD * 2, ROW) -- the scrollbar sits in the right margin
    r:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -LIST_TOP - (i - 1) * ROW)
    -- The model's .srow: no stripes; a faint light on hover; the selected row on the accent's soft
    -- fill with a 3 px accent bar at its left.
    local th = UI.theme
    local hover = th.rect(r, "HIGHLIGHT", 0, th.rgb.white, 0.04)
    hover:SetAllPoints(r)
    -- Drawn on the row itself: a child frame's fill lay over the row's name and figures and hid them.
    local fill = th.rect(r, "BACKGROUND", 1, th.rgb.accentSoft)
    fill:SetAllPoints(r)
    local bar = th.rect(r, "ARTWORK", -1, th.rgb.blue)
    bar:SetWidth(3)
    bar:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
    bar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
    fill:Hide()
    bar:Hide()
    r.mark = {
        SetShown = function(_, on)
            fill:SetShown(on)
            bar:SetShown(on)
        end,
        IsShown = function()
            return fill:IsShown()
        end,
    }
    -- The row Post next takes while nothing is selected (.srow.next): a 3 px grey bar at its left.
    r.nextMark = th.rect(r, "ARTWORK", 0, th.rgb.hair)
    r.nextMark:SetWidth(3)
    r.nextMark:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
    r.nextMark:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
    r.nextMark:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    -- 28 units including the item rim, with a ten-unit gap to the name.
    r.icon:SetSize(26, 26)
    r.icon:SetPoint("LEFT", r, "LEFT", 10, 0)
    th.itemRim(r, r.icon)
    -- At the right the figure (13.5 px) over a small line (11.5 px): the deal's state, the count.
    r.value = text(r, "GameFontHighlight")
    r.value:SetFontObject(th.figures("ForeverFlipSimpleValue", 14))
    r.value:SetPoint("TOPRIGHT", r, "TOPRIGHT", -8, -3.25)
    r.value:SetJustifyH("RIGHT")
    r.detail = text(r, "GameFontDisableSmall")
    r.detail:SetFontObject(th.figures("ForeverFlipSimpleDetail", 11))
    r.detail:SetTextColor(th.rgb.soft[1], th.rgb.soft[2], th.rgb.soft[3])
    r.detail:SetPoint("TOPRIGHT", r.value, "BOTTOMRIGHT", 0, -1.75)
    r.detail:SetJustifyH("RIGHT")
    r.detail:SetWordWrap(false)
    r.name = text(r, "GameFontHighlight")
    r.name:SetFontObject(th.face("ForeverFlipSimpleName", 13, th.rgb.white))
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 12, 0.5)
    r.name:SetPoint("RIGHT", r, "RIGHT", -100, 0.5)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", function(self, mouse)
        F.Engine.input()
        if F.historyClick(self, mouse) then
            return
        end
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

-- The game takes one post for each press of a button or key, never several. A notch of the wheel
-- over the button counts as a press, so while the mouse is there rolling posts item after item. The
-- binding is a temporary one of our own frame: nothing in the player's key bindings changes.
local function wheelPost(w)
    local press = CreateFrame("Button", "ForeverFlipWheelPost", w)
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
            SetOverrideBindingClick(press, true, key, "ForeverFlipWheelPost", "LeftButton")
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

local function createPostBar(w)
    local th = UI.theme
    local bar = CreateFrame("Frame", nil, w)
    local width = WIDTH - PAD * 2
    bar:SetSize(width, POST_H)
    bar:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", PAD, PAD + 50 + 34 + 6)
    local function caption(anchor, label, x)
        local t = text(bar, "GameFontDisableSmall")
        t:SetFontObject(th.face("ForeverFlipFieldCaps", 9, th.rgb.dim))
        t:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", x or 0, 5)
        t:SetText(th.caps(L(label)))
        return t
    end
    local function cell(label, cellWidth, onClick)
        local b = button(bar, label, cellWidth, function()
            F.Engine.input()
            onClick()
            F.Engine.changed()
            UI.refresh()
        end)
        b:SetHeight(CELL_H)
        b.labelHeight = CELL_H
        return b
    end
    local row = CELL_H + CAPTION + POST_GAP
    -- Sale: Quick and Patient across the width.
    bar.modes = {}
    local half = (width - 4) / 2
    for i, mode in ipairs({ { "quick", "Quick" }, { "patient", "Patient" } }) do
        local b = cell(mode[2], half, function()
            F.db.settings.saleMode = mode[1]
        end)
        b.mode = mode[1]
        b:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", (i - 1) * (half + 4), 2 * row)
        bar.modes[i] = b
    end
    caption(bar.modes[1], "Sale")
    UI.tip(bar.modes[1], "Quick", "Quick sale: at the Sells at price. It goes soon.", "ANCHOR_TOP")
    UI.tip(bar.modes[2], "Patient", "Patient sale: at the price sales usually reach. It takes longer.", "ANCHOR_TOP")
    -- Price per unit in gold, silver and copper, then Quantity: what is typed posts the item; the
    -- grey hints say what Post would post without it.
    local priceWidth = (width - POST_GAP) * 3 / 4
    local coinWidth = (priceWidth - 8) / 3
    local function ghosted(box)
        local ghost = box:CreateFontString(nil, "OVERLAY")
        ghost:SetFontObject(th.face("ForeverFlipCoinHint", 12, th.rgb.dim))
        ghost:SetJustifyH("RIGHT")
        box.ghost = ghost
        box:HookScript("OnTextChanged", function(self)
            ghost:SetShown((self:GetText() or "") == "")
        end)
        return ghost
    end
    bar.coins = {}
    for i = 1, 3 do
        -- The skin's field reaches 6 px left and 2 right of an edit box (T.editbox): the boxes are
        -- set in by that much so the fields line up with the cells above and below.
        local box = editbox(bar, coinWidth - 8)
        box:SetHeight(CELL_H)
        box:ClearAllPoints()
        box:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 6 + (i - 1) * (coinWidth + 4), row)
        if box.SetNumeric then
            box:SetNumeric(true)
        end
        if box.SetMaxLetters then
            box:SetMaxLetters(i == 1 and 7 or 2)
        end
        if box.SetJustifyH then
            box:SetJustifyH("RIGHT")
        end
        if box.SetTextInsets then
            box:SetTextInsets(4, 20, 0, 0)
        end
        UI.theme.postUnit(box, i, 5)
        ghosted(box):SetPoint("RIGHT", box, "RIGHT", -20, 0)
        bar.coins[i] = box
    end
    caption(bar.coins[1], "Price per unit", -6)
    bar.qty = editbox(bar, width - priceWidth - POST_GAP - 8)
    bar.qty:SetHeight(CELL_H)
    bar.qty:ClearAllPoints()
    bar.qty:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -2, row)
    if bar.qty.SetNumeric then
        bar.qty:SetNumeric(true)
    end
    if bar.qty.SetMaxLetters then
        bar.qty:SetMaxLetters(4)
    end
    if bar.qty.SetJustifyH then
        bar.qty:SetJustifyH("RIGHT")
    end
    ghosted(bar.qty):SetPoint("RIGHT", bar.qty, "RIGHT", -6, 0)
    caption(bar.qty, "Quantity", -6)
    -- Duration: 2 h, 8 h, 24 h and Auto, as the settings' choice.
    bar.durations = {}
    local quarter = (width - 12) / 4
    for i, value in ipairs({ 1, 2, 3, 0 }) do
        local b = cell(UI.durationLabel(value), quarter, function()
            UI.setDuration(value)
        end)
        b.value = value
        b:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", (i - 1) * (quarter + 4), 0)
        bar.durations[i] = b
    end
    UI.autoDurationTip(bar.durations[4], function()
        local price, qty = typed(w)
        local item, selected = sellTarget()
        if item and (selected or price or qty) then
            return item, qty, price or F.Trade.clickPrice(item)
        end
        for _, candidate in ipairs(U.inOrder(F.Trade.toPostAll(true), UI.order("sell"))) do
            if not F.Trade.held[candidate.key] then
                local unit = F.Trade.clickPrice(candidate)
                local count = math.min(F.AH.postCount(candidate), F.Trade.bagCount(candidate.key))
                if unit and count >= 1 then
                    return candidate, count, unit
                end
            end
        end
    end)
    caption(bar.durations[1], "Duration")
    bar:Hide()
    return bar
end

-- The post bar's cells and hints for the item Post acts on.
local function refreshPostBar(w, list)
    local bar = w.post
    if not bar then
        return
    end
    bar:SetShown(state.tab == "sell")
    if state.tab ~= "sell" then
        return
    end
    local th = UI.theme
    for _, b in ipairs(bar.modes) do
        th.variant(b, UI.saleMode() == b.mode and "cell-on" or "cell", true)
    end
    local chosen = tonumber(F.db.settings.duration) or 0
    for _, b in ipairs(bar.durations) do
        b:SetText(L(UI.durationLabel(b.value)))
        th.variant(b, chosen == b.value and "cell-on" or "cell", true)
    end
    local item = sellTarget(list)
    -- Another item: what was typed for the last one goes, as the model's bar forgets it.
    local key = item and item.key
    if bar.typedFor ~= key then
        bar.typedFor = key
        for _, box in ipairs(bar.coins) do
            box:SetText("")
        end
        bar.qty:SetText("")
    end
    local price = item and F.Trade.clickPrice(item)
    local copper = U.finite(price) and price > 0 and price or 0
    local parts = { math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100 }
    for i, box in ipairs(bar.coins) do
        box.ghost:SetText(copper > 0 and (i == 1 and tostring(parts[1]) or string.format("%02d", parts[i])) or "0")
        box.ghost:SetShown((box:GetText() or "") == "")
    end
    local stack = item and F.Trade.bagCount(item.key) or 0
    bar.qty.ghost:SetText(stack > 0 and tostring(stack) or "")
    bar.qty.ghost:SetShown((bar.qty:GetText() or "") == "")
end

local function createSimple()
    local w = window("ForeverFlipSimple", WIDTH, HEIGHT, "Forever Flip")
    w.remember = "simpleAt"
    -- Gone (expert mode, the house closed, its close button): our window moves back.
    w:HookScript("OnHide", function()
        UI.win.shiftFor(0)
    end)
    local page = CreateFrame("Frame", nil, w)
    page:SetAllPoints(w)
    local th = UI.theme
    -- The model's header: the emblem 34, the wordmark at 16 px beside it, no rule under it.
    if rawget(w, "ffEmblem") then
        w.ffEmblem:ClearAllPoints()
        w.ffEmblem:SetTexture(th.PATH .. "simple-controls", nil, nil, "TRILINEAR")
        w.ffEmblem:SetTexCoord(436 / 512, 471 / 512, 4 / 256, 38 / 256)
        w.ffEmblem:SetSize(35, 34)
        w.ffEmblem:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -13)
    end
    if rawget(w, "ffRule") then
        w.ffRule:Hide()
    end
    if rawget(w, "ffHeaderLow") then
        w.ffHeaderLow:Hide()
    end
    if rawget(w, "ffMark") then
        local mark = w.ffMark
        function w.refreshScaleMark()
            mark:SetFont(th.DISPLAY, th.pixelFontHeight(w, 15.5), "")
        end
        w.refreshScaleMark()
        mark:ClearAllPoints()
        mark:SetSize(220, 20)
        if mark.SetJustifyV then
            mark:SetJustifyV("MIDDLE")
        end
        mark:SetPoint("LEFT", w.ffEmblem, "RIGHT", 9, 1)
    end
    -- The tabs: one dark bar (.seg) with the three segments in it.
    local seg = CreateFrame("Frame", nil, page)
    seg:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -TABS_TOP)
    seg:SetSize(WIDTH - PAD * 2, 38)
    controlArt(seg, 0, 0, WIDTH - PAD * 2, 38, 0, 0)
    w.tabs = {}
    local third = (WIDTH - PAD * 2 - 8 - 4) / #TABS
    for i, t in ipairs(TABS) do
        local b = tabButton(seg, third, i, L(t.label), function()
            state.tab, state.offset = t.id, 0
            F.Engine.message = nil -- the last tab's news
            select_(nil)
        end)
        b:SetPoint("TOPLEFT", seg, "TOPLEFT", 4 + (i - 1) * (third + 2), -4)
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
    UI.tip(w.second, "Check all", UI.checkAllHint, "ANCHOR_TOP")
    w.second:SetHeight(36)
    w.second:SetPoint("TOPRIGHT", w, "TOPRIGHT", -PAD, -TOOLS_TOP)
    for _, b in ipairs({ w.scan, w.second }) do
        b.labelHeight = 36
        b.ffSize = 13
        th.variant(b, "plain", true)
    end
    th.buttonIcon(w.scan, "search"):SetSize(15, 15)
    th.buttonIcon(w.second, "check"):SetSize(15, 15)
    controlButton(w.scan, half, 37, 0, 88, "btn-gray", -1)
    controlButton(w.second, half, 37, 192, 88, "btn-gray", -1)
    -- The status line over the big button (.sstatus): 12.5 px, muted, two lines at most.
    w.say = text(w, "GameFontHighlightSmall")
    w.say:SetFontObject(th.text("ForeverFlipSimpleStatus", 12, th.rgb.muted))
    w.say:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", PAD + 2, PAD + 52)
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
    header:SetSize(WIDTH - PAD * 2, 1)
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
    w.bar.autoHide = true
    -- Overlay the scrollbar on pointer activity. The arrows, wheel and
    -- thumb keep their usual hit areas, including while dragging.
    local dragging = false
    local function reveal()
        w.bar:SetAlpha(0.85)
    end
    local function rest()
        if not dragging then
            w.bar:SetAlpha(0)
        end
    end
    local function after(widget, event, handler)
        local original = widget:GetScript(event)
        widget:SetScript(event, function(self, ...)
            if original then
                original(self, ...)
            end
            handler(self)
        end)
    end
    local function watch(widget)
        after(widget, "OnEnter", reveal)
        after(widget, "OnLeave", rest)
    end
    w.rows = {}
    for i = 1, MAX_ROWS do
        w.rows[i] = createRow(page, i)
        watch(w.rows[i])
    end
    for _, control in ipairs({ w.bar.track, w.bar.thumb, w.bar.back, w.bar.forward }) do
        watch(control)
    end
    after(w.bar.thumb, "OnMouseDown", function()
        dragging = true
        reveal()
    end)
    after(w.bar.thumb, "OnMouseUp", function(self)
        dragging = false
        if not self:IsMouseOver() then
            rest()
        end
    end)
    after(w.bar, "OnHide", function()
        dragging = false
        rest()
    end)
    rest()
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
    w.expert = UI.win.squareButton(w, "icon-expert", "Expert mode: the full Forever Flip tab", function()
        F.Engine.input()
        UI.setMode("expert")
        UI.refresh()
    end, true)
    w.expert:SetSize(35, 35)
    w.expert.icon:SetSize(17, 17)
    w.expert:SetPoint("TOPRIGHT", w, "TOPRIGHT", -PAD - 35 - 10, -13)
    controlArt(w.expert, 0, 0, 35, 35, 384, 0)
    -- The close button as the model's: a 34 px square with the cross.
    if w.close then
        w.close:ClearAllPoints()
        w.close:SetSize(34, 34)
        w.close:SetPoint("TOPRIGHT", w, "TOPRIGHT", -PAD, -13)
    end
    -- The big button across the whole width.
    w.main = action(w, "Buy", WIDTH - PAD * 2, primary)
    w.main:SetHeight(51)
    w.main.labelHeight = 50
    w.main.ffSize = 15 -- the model's 17 px caption
    th.variant(w.main, "primary", true)
    w.main:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", PAD, PAD)
    w.main:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -PAD, PAD)
    controlButton(w.main, WIDTH - PAD * 2, 51, 0, 196, "btn-blue")
    wheelPost(w)
    -- The button is greyed while a post is on its way: the wheel must still be held and released.
    if w.main.SetMotionScriptsWhileDisabled then
        w.main:SetMotionScriptsWhileDisabled(true)
    end
    w.main:SetScript("OnEnter", function()
        w.holdWheel()
        if state.tab == "buy" and state.selected then
            state.hover = state.selected
            F.Trade.prepareBuy(state.selected, "all")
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
        UI.win.fitSimple()
    end)
    w.post = createPostBar(w)
    UI.simple = w
    return w
end

function UI.showSimple()
    local w = UI.simple or createSimple()
    place(w)
    UI.win.shiftFor(w.dockWidth)
    w:Show()
    UI.win.fitSimple()
    if UI.houseBags and UI.win and UI.win.frame:IsShown() then
        UI.houseBags()
    end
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
    if state.selected then
        return L("Cancel auction takes the selected one off the auction house.")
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
    -- Check prices and selection against the whole list. Only format visible rows.
    local list = state.tab == "sell" and F.Trade.toPostAll(true) or nil
    readSellPrices(list)
    local tab = tabOf(state.tab)
    local rows = list or (tab.id == "buy" and F.Deals.list) or F.Trade.owned or {}
    local batch = F.Deals.batch
    if
        batch
        and batch.active
        and batch.keySet
        and batch.scope == (tab.id == "buy" and "deals:all" or tab.id)
        and tab.id ~= "auctions"
    then
        rows = UI.batchRows(rows, batch.keySet)
        if list then
            list = rows
        end
    end
    state.visible = rows
    local counts = list and F.Trade.bagCounts()
    -- As many rows as the list has room for, from under the tools down to the status line.
    local height = tonumber((w:GetHeight())) or HEIGHT
    local bar = state.tab == "sell" and POST_H + 6 or 0
    local fit = math.floor((height - LIST_TOP - PAD - 50 - 34 - 8 - bar) / ROW)
    local visibleRows = math.max(state.tab == "sell" and 3 or ROWS, math.min(MAX_ROWS, fit))
    if w.shownRows ~= visibleRows then
        w.shownRows = visibleRows
        w.bar.resize(visibleRows * ROW)
    end
    state.offset = math.max(0, math.min(state.offset, #rows - visibleRows))
    if state.selected then
        local found = false
        for _, e in ipairs(rows) do
            if (e.key or ("i:" .. e.id)) == state.selected then
                found = true
                break
            end
        end
        if not found then
            select_(nil)
        end
    end
    -- The model's status line: the window's own line (UI.status), else what to do now.
    local status = UI.status and UI.status:GetText()
    w.say:SetText(status and status ~= "" and status or advice(#rows))
    w.sub:SetText(UI.houseName())
    refreshProgress(w)
    -- The expert toolbar's caption (UI.scanCaption): "Quick scan (full 5:19)" only when a quick scan
    -- can run, else "Full scan in 5:19"; the model's two windows say the same.
    w.scan:SetText(UI.scanCaption and UI.scanCaption() or L("Full scan"))
    w.scan:SetEnabled(UI.scanReady())
    for _, t in ipairs(TABS) do
        paintTab(w.tabs[t.id], t.id == state.tab)
    end
    local target, chosen = nil, false
    if state.tab == "sell" then
        target, chosen = sellTarget(list)
    end
    local next_ = target and not chosen and target.key or nil
    for i, r in ipairs(w.rows) do
        local e = i <= visibleRows and rows[i + state.offset]
        if e then
            local key = e.key or ("i:" .. e.id)
            local item = U.parseKey(key)
            if state.tab == "buy" then
                UI.bindDeal(r, e, nil, nil, UI.dealSure(e, F.Engine.clock()))
            else
                UI.bindRowItem(r, key, e.link)
            end
            r.icon:SetTexture(icon(item.id))
            local name = nameOf(key, e.link):gsub("|h%[(.-)%]|h", "|h%1|h")
            local qty, detail, value, good
            if list then
                qty, detail, value, good = sellRow(e, counts)
            else
                qty, detail, value, good = tab.format(e)
            end
            local quantity = qty and (" ×" .. qty) or ""
            r.name:SetText(UI.listName(name) .. (quantity ~= "" and ("|cff76c74d" .. quantity .. "|r") or ""))
            r.detail:SetText(detail)
            if good then
                -- Let the coin texture provide spacing on every game font.
                value = value:gsub("(|t )(%d+)", "%1|cff5b953d%2|r")
                r.value:SetTextColor(118 / 255, 199 / 255, 77 / 255)
            else
                local color = UI.theme.rgb.white
                r.value:SetTextColor(color[1], color[2], color[3])
            end
            r.value:SetText(value)
            r.mark:SetShown(key == state.selected)
            r.nextMark:SetShown(next_ ~= nil and key == next_)
            r:Show()
        else
            UI.bindRowItem(r)
            r.nextMark:Hide()
            r:Hide()
        end
    end
    refreshPostBar(w, list)
    w.bar.update(state.offset, #rows, visibleRows)
    w.column:SetText(
        #rows > visibleRows
                and string.format(
                    "%s " .. UI.C.dim .. "(%d-%d / %d)|r",
                    L("Item"),
                    state.offset + 1,
                    state.offset + visibleRows,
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
        local deal = state.selected and F.Deals.get(state.selected, "all")
        local caption, ready = UI.buyState(deal)
        local each, total, previous, war = UI.purchaseSummary(deal, F.Trade.op)
        if each and (ready or previous) then
            w.say:SetText(
                each
                    .. "  ·  "
                    .. total
                    .. (previous and "  ·  " .. previous or "")
                    .. (war and "\n" .. UI.C.warn .. war .. "|r" or "")
            )
        end
        w.main:SetText(caption)
        w.main:SetEnabled(ready)
    elseif state.tab == "sell" then
        -- As the model's button: Post for the chosen item, Post next for the next one.
        local price, qty = typed(w)
        w.main:SetText(
            (chosen or price or qty) and L("Post")
                or F.Trade.postReady(list) and L("Post next")
                or L("Check prices, then post")
        )
        w.main:SetEnabled(#list > 0 and not F.Trade.posting and F.Trade.wayShown())
    else
        w.main:SetText(L("Cancel auction"))
        w.main:SetEnabled(cancelTarget() ~= nil or #F.Trade.undercutList() > 0)
    end
    primaryArt(w.main)
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.refreshProgress = refreshProgress
