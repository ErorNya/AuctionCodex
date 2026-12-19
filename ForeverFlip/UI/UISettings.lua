local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local text = S.text
local button = S.button
local editbox = S.editbox
local hint = S.hint

UI.SET_HEAD, UI.SET_ROW = 36, 48
local PAGE, GAP, BAR = 623, 10, 47
local sectionIcons = {
    ["Trade alerts"] = "lightbulb",
    ["Vendor safeguards"] = "shopping-bag",
    ["Purchase limits"] = "wallet",
    ["Sale prices"] = "coins",
    ["Posting options"] = "upload",
    ["Trading profile"] = "layers",
    ["All filters"] = "filter",
    ["Resale limits"] = "coins",
    ["Vendor limits"] = "coins",
    ["Spending limits"] = "wallet",
    ["Chat tab"] = "lightbulb",
    ["Also in the general chat"] = "list",
    ["Sound"] = "lightbulb",
    ["Auction notices"] = "tag",
    ["How to set a key"] = "target",
    ["What Forever Flip learned"] = "layers",
    ["Automatic"] = "refresh-cw",
    ["Send my price history"] = "upload",
    ["Status"] = "list",
    ["UI scale"] = "layout-grid",
    ["Strategies in All"] = "layers",
    Scanning = "refresh-cw",
    ["Checks and buying"] = "shopping-cart",
    ["Game shortcuts"] = "target",
    ["Ignored items and saved data"] = "layers",
    Appearance = "layout-grid",
    Opening = "house",
    ["In the game"] = "settings",
    ["Key bindings"] = "target",
    ["Item tooltips"] = "list",
    ["Character tooltip mode"] = "book",
    ["Prices and advice"] = "coins",
    ["Market and stock"] = "chart-no-axes-column-increasing",
    ["Market reset"] = "refresh-cw",
    ["Background work"] = "scan-search",
    Developer = "settings",
    ["Full scan timing"] = "clock",
    ["Your last scan"] = "scan-search",
    ["Rejected offers"] = "filter",
}

local scaleY = 787 / 960
local switchSlot = {
    ["All filters"] = 0,
    ["Strategies in All"] = 1,
    Scanning = 6,
    ["Checks and buying"] = 9,
    Appearance = 10,
    Automatic = 14,
    ["Item tooltips"] = 16,
    ["Prices and advice"] = 18,
    ["Market and stock"] = 22,
}
local railSlot = { minProfit = 0, allMinSure = 1, allMaxGold = 2, spendShare = 3, itemShare = 4 }

function UI.dealSettingsLinks(view, vendor, shown)
    if shown and not view.profitSettings then
        local label = vendor and "Vendor limits" or "Resale settings"
        view.profitSettings = button(view.frame, label, 150, function()
            UI.show("settings:presets")
        end)
    end
    if shown then
        local empty = view.empty
        local _, breaks = (empty:GetText() or ""):gsub("\n", "")
        local measured = empty.GetStringHeight and tonumber((empty:GetStringHeight()))
        local offset = -math.max(measured or 0, (breaks + 1) * 17) - 10
        if view.settingsOffset ~= offset then
            view.settingsOffset = offset
            view.profitSettings:ClearAllPoints()
            view.profitSettings:SetPoint("TOP", empty, "TOP", 0, offset)
        end
        if view.emptyRule then
            view.emptyRule:Hide()
        end
    end
    view.profitSettings:SetShown(shown)
end

local function snap(region)
    if region.SetRoundLayoutToNearestPixel then
        region:SetRoundLayoutToNearestPixel(true)
    end
    return region
end

local function cardHeading(c, title, mid)
    local t = snap(c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"))
    if UI.theme.tracked then
        t:SetFontObject(UI.theme.tracked("ForeverFlipCardHead", 9.25, UI.theme.rgb.word) or "GameFontNormalSmall")
    end
    local symbol = sectionIcons[title]
    if symbol then
        local icon = c:CreateTexture(nil, "OVERLAY")
        icon.ff = true
        UI.theme.asset(icon, "icon-" .. symbol, 14, 16)
        icon:SetPoint("LEFT", c, "TOPLEFT", 13, mid - 1)
        local ink = UI.theme.rgb.word
        icon:SetVertexColor(ink[1], ink[2], ink[3])
        c.headingIcon = icon
    end
    t:SetPoint("LEFT", c, "TOPLEFT", symbol and 36 or 16, mid - 1)
    local heading = ({
        ["Item tooltips"] = "Item tooltip",
        ["Prices and advice"] = "Tooltip: prices and advice",
        ["Market and stock"] = "Tooltip: market and yours",
    })[title] or title
    t:SetText(UI.theme.caps(L(heading)))
    return t
end

local function card(p, title, side, y, rows, step)
    step = step or UI.SET_ROW
    local c = snap(CreateFrame("Frame", nil, p))
    local half = UI.PAGE_GAP / 2
    if side == 1 then
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
        c:SetPoint("RIGHT", p, "CENTER", -half, 0)
    else
        c:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, y)
        c:SetPoint("LEFT", p, "CENTER", half, 0)
    end
    c.nextSwitch, c.switchColumn, c.designTop = switchSlot[title], side, y
    local head, offset = UI.SET_HEAD, UI.SET_HEAD
    function c.setBodyHeight(height)
        local size = head + math.min(height, PAGE + y - head)
        if c.contentHeight ~= size then
            c.contentHeight = size
            c:SetHeight(size)
        end
    end
    c.setBodyHeight(rows * step)
    UI.theme.panel(c, UI.theme.rgb.panel, UI.theme.rgb.line)
    local cards = rawget(p, "settingsCards") or {}
    p.settingsCards = cards
    cards[#cards + 1] = c
    local rules = {}
    function c.drawRules()
        UI.theme.cardRules(c, c)
        local icon = rawget(c, "headingIcon")
        if icon then
            local ink = UI.theme.rgb.word
            icon:SetVertexColor(ink[1], ink[2], ink[3])
        end
        for _, line in ipairs(rules) do
            UI.theme.panelRule(line, c, line.depth, 12, -12)
        end
    end
    local t = cardHeading(c, title, -head / 2)
    c.title = t
    local subtitle = ({
        ["Strategies in All"] = "each still has its own tab",
        ["Key bindings"] = "the Deals page",
        ["Checks and buying"] = "nothing is bought, posted or cancelled without your click",
        Sharing = "prices of the house only, never your name or your gold",
    })[title]
    if subtitle then
        local note = text(c, "GameFontHighlightSmall")
        note:SetFontObject(UI.theme.text("ForeverFlipCardNote", 10, UI.theme.rgb.dim))
        note:SetPoint("RIGHT", c, "TOPRIGHT", -15, -head / 2 - 1.5)
        note:SetText(L(subtitle))
        note:SetWordWrap(false)
        note:SetPoint("LEFT", t, "RIGHT", 6, 0)
        note:SetJustifyH("RIGHT")
    end
    c.count = 0
    -- The next row: its label and grey line, a hairline above it; returns the row's vertical
    -- middle (from the card's top) for the control or a subheading.
    function c.row(label, about, wrap)
        local top, rowHeight = -offset, step
        local line = c:CreateTexture(nil, "ARTWORK")
        line.depth = offset
        rules[#rules + 1] = line
        UI.theme.panelRule(line, c, line.depth, 12, -12)
        offset = offset + rowHeight
        c.count = c.count + 1
        local mid = top - rowHeight / 2
        if not label then
            return mid
        end
        local name = snap(text(c, "GameFontHighlight"))
        name:SetFontObject(UI.theme.text("ForeverFlipSettingLabel", 12, UI.theme.rgb.white))
        name:SetPoint("TOPLEFT", c, "TOPLEFT", 16, mid + (wrap and 23 or about and 15 or 7))
        name:SetPoint("RIGHT", c, "RIGHT", -110, 0)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        name:SetText(L(label))
        local a
        if about then
            a = snap(text(c, "GameFontHighlightSmall"))
            a:SetFontObject(UI.theme.text("ForeverFlipSettingDescription", 10, UI.theme.rgb.white))
            a:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, wrap and -1 or -2)
            a:SetPoint("RIGHT", c, "RIGHT", -110, 0)
            a:SetJustifyH("LEFT")
            a:SetWordWrap(wrap or false)
            if wrap then
                a:SetHeight(30)
                a:SetJustifyV("TOP")
                a:SetSpacing(1)
            end
            a:SetText(UI.theme.code.muted .. L(about) .. "|r")
        end
        return mid, name, a
    end
    return c
end
local function block(p, title, side, rows, step)
    local ends = rawget(p, "columnEnds") or { 0, 0 }
    p.columnEnds = ends
    local top = side == 0 and math.max(ends[1], ends[2]) or ends[side]
    if top > 0 then
        top = top + GAP
    end
    local c = card(p, title, side == 0 and 1 or side, -top, rows, step)
    if side == 0 then
        c:SetPoint("RIGHT", p, "RIGHT", 0, 0)
        ends[1], ends[2] = top + c.contentHeight, top + c.contentHeight
    else
        ends[side] = top + c.contentHeight
    end
    return c
end

-- A setting's box at the right end of a card row.
local fieldNotes = {
    minProfit = "Profit after fees",
    minROI = "Profit relative to cost",
    vendorMinDeal = "All units combined",
    vendorMinROI = "Profit relative to cost",
    alertMinProfit = "Applies to the banner and chat",
    spendShare = "Share of your available gold",
    allMinSure = "Hide resales below this chance in All",
    allMaxGold = "Gold limit in All (0 for unlimited)",
    vendorMinProfit = "Per unit",
    sellMinReturn = "Includes lost deposits",
    itemShare = "Includes current stock",
    undercutPercent = "0 = one price step",
    minPricePercent = "Share of usual price",
    maxPricePercent = "Share of usual price",
    medianItemGold = "Limit per item",
    medianDayGold = "Daily limit (0 = off)",
    medianShare = "Share of wallet (0 = off)",
    spendLimit = "Maximum spend per visit",
}
-- Only the two view filters use compact values. A typed number still
-- works with or without the unit. Invalid input must never remove a limit.
local function filterValue(key, value)
    if key == "allMinSure" then
        return value .. "%"
    end
    if key == "allMaxGold" then
        return tonumber(value) == 0 and L("no limit") or value .. "g"
    end
    return value
end

local function numericText(key, value)
    if key == "allMaxGold" then
        if value == L("no limit") then
            return "0"
        end
        return (value:gsub("[gG]%s*$", ""))
    end
    return value
end

-- The three list filters have coarse slider steps. The editable value and
-- saved threshold retain their full precision, including a single copper.
local profitMax = 500 * 100
local filterSteps = { minProfit = 5 * 100, allMinSure = 5, allMaxGold = 5 }
local function moneyDraft(key, copper)
    if key == "minProfit" and U.finite(copper) and copper >= 0 and copper <= profitMax then
        return string.format("%g", copper / 100) .. "s"
    end
    return U.plainMoney(copper)
end

-- The widgets own these paint callbacks. Redraw even hidden pages when
-- their physical scale changes, leaving unsaved thresholds and checks alone.
local settingPaint = setmetatable({}, { __mode = "k" })
function UI.refreshSettingPixels()
    for paint in pairs(settingPaint) do
        paint()
    end
    for _, page in pairs(UI.settingFrames or {}) do
        for _, section in ipairs(rawget(page, "settingsCards") or {}) do
            section.drawRules()
        end
    end
end

local function cardBox(c, f)
    local note = fieldNotes[f[1]] or f[5]
    local description = not rawget(c, "compact") and note
    local wrap = description and f[1] == "allMinSure"
    local mid, caption, about = c.row(f[2], description, wrap)
    local e = snap(editbox(c, 80))
    -- Keep precise keyboard entry. Only show the input surround while editing.
    local field = rawget(e, "ffField")
    if field and e.HookScript then
        local function outline(visible)
            field.m:SetShown(visible)
            field.ring:SetShown(visible)
        end
        outline(false)
        e:HookScript("OnEditFocusGained", function()
            outline(true)
        end)
        e:HookScript("OnEditFocusLost", function()
            outline(false)
        end)
    end
    e:SetPoint("RIGHT", c, "TOPRIGHT", -14, mid)
    e:SetJustifyH("RIGHT")
    e.field = f
    hint(e, f[2], f[5])
    local kind = f[3]
    local maximum = f[1] == "minProfit" and profitMax
        or ({ confidence = 90, percent = 100, ["percent+"] = 1000, money = 10000, gold = 500 })[kind]
    if not maximum then
        e:SetScript("OnTextChanged", UI.updateSave)
        return e
    end
    -- The track and precise text entry edit one draft. Only Save commits the change.
    local width = 128
    local track = snap(CreateFrame("Button", nil, c))
    track:SetSize(width, 24)
    track:SetPoint("RIGHT", e, "LEFT", -12, 0)
    caption:SetPoint("RIGHT", track, "LEFT", -10, 0)
    if about then
        about:SetPoint("RIGHT", track, "LEFT", wrap and -20 or -10, 0)
    end
    local accent, valueColor = UI.theme.rgb.blue, UI.theme.rgb.word
    local rail = UI.theme.rect(track, "BACKGROUND", 0, UI.theme.rgb.dim)
    local fill = UI.theme.rect(track, "ARTWORK", 0, UI.theme.rgb.blue)
    local slot = railSlot[f[1]]
    local function filtered(t, x)
        local v = (11 + slot) * 32 + 9
        t:SetTexture(UI.theme.PATH .. "switch")
        t:SetTexCoord(x / 512, (x + 8) / 512, v / 512, (v + 14) / 512)
        t:SetHeight(14)
    end
    local offset = 0
    if slot then
        local center = 183 * scaleY - c.designTop - mid
        local y = math.floor(center / scaleY + 0.5) * scaleY
        offset = center - math.floor(y + 0.5)
    end
    rail:SetWidth(width)
    local groove = UI.theme.rect(track, "BORDER", 0, { 0.22, 0.22, 0.22 })
    fill:SetPoint("LEFT", rail, "LEFT", 0, 0)
    local handle = track:CreateTexture(nil, "OVERLAY")
    handle.ff = true
    handle:SetTexture("Interface\\AddOns\\ForeverFlip\\Media\\Codex-dot", nil, nil, "TRILINEAR")
    handle:SetSize(13, 13)
    local radius = 6
    local paintedAccent
    local function paint()
        paintedAccent = F.db.settings.accent or "violet"
        local useSheet = slot and UI.theme.filteredArt(track)
        rail:ClearAllPoints()
        rail:SetPoint("LEFT", track, "LEFT", 0, useSheet and offset or 0)
        groove:SetShown(not useSheet)
        if useSheet then
            filtered(rail, 134)
        else
            local dim = UI.theme.rgb.dim
            rail:SetColorTexture(dim[1], dim[2], dim[3], 1)
            local pixel = 1 / (UI.theme.pixelRatio(track) or 1)
            rail:SetHeight(5 + 2 * pixel)
            groove:ClearAllPoints()
            groove:SetPoint("TOPLEFT", rail, "TOPLEFT", pixel, -pixel)
            groove:SetPoint("BOTTOMRIGHT", rail, "BOTTOMRIGHT", -pixel, pixel)
        end
        if useSheet and not UI.theme.customAccent then
            filtered(fill, 242)
        else
            fill:SetColorTexture(accent[1], accent[2], accent[3], 1)
            fill:SetHeight(5)
        end
        handle:SetVertexColor(accent[1], accent[2], accent[3])
        e:SetTextColor(valueColor[1], valueColor[2], valueColor[3])
    end
    settingPaint[paint] = true
    local function sync()
        if paintedAccent ~= (F.db.settings.accent or "violet") then
            paint()
        end
        local input = numericText(f[1], e:GetText() or "")
        local value = kind == "money" and U.parseMoney(input) or tonumber((input:gsub(",", "."):gsub("%%", "")))
        local x = radius + (width - 2 * radius) * U.clamp((value or 0) / maximum, 0, 1)
        fill:SetShown(x > radius)
        fill:SetWidth(math.max(1, x))
        handle:ClearAllPoints()
        handle:SetPoint("CENTER", rail, "LEFT", x, 0)
        UI.updateSave()
    end
    local function adjust()
        local cursor = GetCursorPosition()
        local x = cursor / (track:GetEffectiveScale() or 1) - track:GetLeft()
        local step = filterSteps[f[1]] or 1
        local v = step * math.floor(maximum / step * U.clamp((x - radius) / (width - 2 * radius), 0, 1) + 0.5)
        local shown = kind == "money" and moneyDraft(f[1], v) or filterValue(f[1], tostring(v))
        if e:GetText() ~= shown then
            e:SetText(shown)
        end
    end
    local function release()
        track:SetScript("OnUpdate", nil)
    end
    track:SetScript("OnMouseDown", function(_, key)
        if key == "LeftButton" then
            adjust()
            track:SetScript("OnUpdate", adjust)
        end
    end)
    track:SetScript("OnMouseUp", release)
    track:SetScript("OnHide", release)
    if (f[1] == "allMaxGold" or f[1] == "allMinSure") and e.HookScript then
        e:HookScript("OnEditFocusGained", function(self)
            self:HighlightText()
        end)
    end
    e:SetScript("OnTextChanged", sync)
    sync()
    return e
end

-- The native check still owns the hit area, state, clicks and tooltip.
-- Snap the artwork to the card's design row before any scrolling.
local function settingSwitch(c, mid, checked)
    local box = snap(CreateFrame("CheckButton", nil, c, "UICheckButtonTemplate"))
    box:SetSize(40, 20)
    box:SetPoint("RIGHT", c, "TOPRIGHT", -13.6, mid)
    local slot = rawget(c, "nextSwitch")
    if slot then
        c.nextSwitch = slot + 1
        local center = 183 * scaleY - c.designTop - mid
        local top = (math.floor(center / scaleY + 0.5) - 12) * scaleY
        local u, v = math.floor(slot / 16) * 128 + 10, slot % 16 * 32 + 3
        local art = {}
        function art:paint(on, filtered)
            if not self.texture then
                local t = box:CreateTexture(nil, "ARTWORK")
                t.ff = true
                t:SetTexture(UI.theme.PATH .. "switch")
                t:SetSize(44, 26)
                t:SetPoint(
                    "CENTER",
                    box,
                    "CENTER",
                    c.switchColumn == 1 and 0.5 or 0,
                    center - math.floor(top + 0.5) - 10
                )
                self.texture = t
            end
            local x = u + (on and 64 or 0)
            self.texture:SetTexCoord(x / 512, (x + 44) / 512, v / 512, (v + 26) / 512)
            self.texture:SetShown(filtered)
        end
        box.ffSwitch = art
    end
    UI.skin("check", box)
    box:SetChecked(checked)
    return box
end

-- A switch at the right end of a card row; `body` is its tooltip, `about` the grey line.
local function cardCheck(c, label, body, checked, onClick, about)
    local mid, name, note = c.row(label, about)
    local box = settingSwitch(c, mid, checked)
    box:SetScript("OnClick", function(self, ...)
        return F.Log.action("check " .. tostring(label) .. " " .. tostring(self:GetChecked()), onClick, self, ...)
    end)
    box.label = name
    name:SetPoint("RIGHT", box, "LEFT", -10, 0)
    if note then
        note:SetPoint("RIGHT", box, "LEFT", -10, 0)
    end
    if body then
        hint(box, label, body)
    end
    return box
end

-- A number as typed in a settings box, a decimal comma ("12,5") and a percent sign ("15%") allowed.
-- Nil for anything else, a negative or an endless number: that box keeps its value, and Save says so.
local function typedNumber(s)
    local plain = tostring(s or ""):gsub(",", "."):gsub("%%", "")
    local v = tonumber(plain)
    if U.finite(v) and v >= 0 then
        return v
    end
end

UI.SETTING_PAGES = {}
for i, page in ipairs(UI.groupOf("settings").pages) do
    UI.SETTING_PAGES[i] = page[1] == "settings" and "general" or page[1]:sub(10)
end

function UI.settingTabOf(id)
    if id == "settings" or id == "settings:auto" or id == "settings:general" then
        return "settings"
    end
    if type(id) == "string" and id:sub(1, 9) == "settings:" then
        for _, name in ipairs(UI.SETTING_PAGES) do
            if name == id:sub(10) then
                return id
            end
        end
        return "settings"
    end
end

function UI.createSettings(p)
    UI.settingFrames = {}
    for _, name in ipairs(UI.SETTING_PAGES) do
        local frame = CreateFrame("Frame", nil, p)
        frame:SetAllPoints(p)
        frame:Hide()
        frame.optionBoxes = {}
        UI.settingFrames[name] = frame
    end
    local pages = UI.settingFrames
    UI.createMessageSettings(pages.messages)
    UI.createGeneralSettings(pages.general, pages.safety, pages.presets, p)
    UI.createTooltipSettings(pages.tooltips)
    UI.createDisplaySettings(pages.display)
    UI.createKeySettings(pages.keys)
    UI.createShareSettings(pages.share)
    UI.createDeveloperSettings(pages.developer)
    UI.createDataSettings(pages.data)
    UI.setSettingsFrame("general")
end

UI.PRESET_ORDER = { "careful", "balanced", "aggressive", "hardcore", "vendorHunter" }
UI.PRESET_LABELS = {
    careful = "Careful",
    balanced = "Balanced",
    aggressive = "Aggressive",
    hardcore = "Hardcore",
    vendorHunter = "Vendor hunter",
}
UI.PRESETS = F.Data.PRESETS

function UI.currentPreset()
    for _, name in ipairs(UI.PRESET_ORDER) do
        local match = true
        for key, value in pairs(UI.PRESETS[name]) do
            if F.db.settings[key] ~= value then
                match = false
                break
            end
        end
        if match then
            return name
        end
    end
end

local profiles = {
    careful = { "target", "Higher margins" },
    balanced = { "chart-no-axes-column-increasing", "Moderate limits" },
    aggressive = { "trending-up", "More opportunities" },
    hardcore = { "wallet", "Keep more gold" },
    vendorHunter = { "shopping-bag", "Small vendor profits" },
}

local function presetStrip(p)
    local strip = block(p, "Trading profile", 0, 0)
    strip.setBodyHeight(104)
    p.columnEnds = { strip.contentHeight, strip.contentHeight }
    local rgb = UI.theme.rgb
    local status = text(strip, "GameFontHighlightSmall")
    status:SetFontObject(UI.theme.strong("ForeverFlipProfileStatus", 12, rgb.word))
    status:SetPoint("RIGHT", strip, "TOPRIGHT", -15, -UI.SET_HEAD / 2)
    UI.presetButtons = {}
    local function layout(_, width)
        local span = (width and width > 0 and width or 910) - 18
        for i, name in ipairs(UI.PRESET_ORDER) do
            local x = math.floor((i - 1) * span / #UI.PRESET_ORDER)
            local b = UI.presetButtons[name]
            b:SetPoint("TOPLEFT", strip, "TOPLEFT", 12 + x, -UI.SET_HEAD)
            b:SetWidth(math.max(1, math.floor(i * span / #UI.PRESET_ORDER) - x - 6))
        end
    end
    for _, name in ipairs(UI.PRESET_ORDER) do
        local b = CreateFrame("Button", nil, strip)
        UI.presetButtons[name] = b
        b:SetHeight(91)
        UI.theme.panel(b, rgb.ink, rgb.line)
        local hover = UI.theme.rect(b, "HIGHLIGHT", 0, rgb.white, 0.06)
        hover:SetAllPoints(b)
        local tint = UI.theme.rect(b, "ARTWORK", 0, rgb.blue, 0.13)
        tint:SetAllPoints(b)
        local edge = UI.theme.rect(b, "ARTWORK", 1, rgb.blue)
        edge:SetPoint("BOTTOMLEFT", 1, 1)
        edge:SetPoint("BOTTOMRIGHT", -1, 1)
        edge:SetHeight(2)
        local icon = b:CreateTexture(nil, "OVERLAY")
        UI.theme.asset(icon, "icon-" .. profiles[name][1], 16, 16)
        icon:SetPoint("TOPLEFT", 11, -12)
        local function line(x, y, font, value)
            local label = text(b, "GameFontHighlightSmall")
            label:SetFontObject(font)
            label:SetPoint("TOPLEFT", b, "TOPLEFT", x, -y)
            label:SetPoint("RIGHT", b, "RIGHT", -6, 0)
            label:SetWordWrap(false)
            label:SetJustifyH("LEFT")
            label:SetText(value)
            return label
        end
        local spec, title = UI.PRESETS[name], L(UI.PRESET_LABELS[name])
        local label = line(33, 13, UI.theme.strong("ForeverFlipProfileName", 12, rgb.white), title)
        line(12, 36, UI.theme.text("ForeverFlipProfileDetail", 11, rgb.muted), L(profiles[name][2]))
        local summary = string.format(L("%d%% ROI · %d%% per deal"), spec.minROI * 100, spec.spendShare * 100)
        line(12, 63, UI.theme.text("ForeverFlipProfileNumbers", 11, rgb.soft), summary)
        function b.select(on)
            tint:SetShown(on)
            edge:SetShown(on)
            local c = on and rgb.word or rgb.white
            icon:SetVertexColor(c[1], c[2], c[3])
            label:SetTextColor(c[1], c[2], c[3])
        end
        b:SetScript("OnClick", function()
            F.Engine.input()
            UI.applyPreset(name)
        end)
        hint(
            b,
            UI.PRESET_LABELS[name],
            "Apply the profile and hide deals below its limits. You can show them under Settings → Deals."
        )
    end
    function UI.refreshPreset()
        local active = UI.currentPreset()
        local name = active and UI.PRESET_LABELS[active] or "Custom"
        status:SetText(string.format(L("Active · %s"), L(name)))
        for key, b in pairs(UI.presetButtons) do
            b.select(active == key)
        end
    end
    strip:SetScript("OnSizeChanged", layout)
    layout(strip, strip:GetWidth())
end

-- Messages: Forever Flip's chat tab (Log.lua), which categories also go to the general chat, and
-- the error sound.
local function choice(p, c, key, label, about, hintText)
    local box = cardCheck(c, label, hintText or about, UI.optionChecked(key), function(b)
        UI.optionSet(key, b:GetChecked() and true or false)
        UI.refresh()
    end, about)
    box.setting = key
    p.optionBoxes[#p.optionBoxes + 1] = box
    return box
end

local function syncChecks(frame)
    for _, box in ipairs(frame.optionBoxes) do
        box:SetChecked(UI.optionChecked(box.setting))
    end
end

local noticeAnchors = { TOP = { 0, -12 }, BOTTOM = { 0, 12 }, LEFT = { 12, 0 }, RIGHT = { -12, 0 } }

function UI.showDealNotice(name, profit, key)
    local s, frame = F.db.settings, UI.dealNotice
    if not s.alerts then
        return
    end
    if not frame then
        frame = CreateFrame("Frame", nil, UIParent)
        UI.dealNotice = frame
        frame:SetFrameStrata("DIALOG")
        frame:SetSize(388, 36)
        -- A click opens the deal (UI.openNoticeDeal); pointing at it holds it on screen.
        frame:EnableMouse(true)
        UI.theme.panel(frame)
        local hover = UI.theme.rect(frame, "HIGHLIGHT", 0, UI.theme.rgb.white, 0.06)
        hover:SetAllPoints(frame)
        frame:SetScript("OnMouseUp", function(self, mouse)
            if mouse == "RightButton" then
                self:Hide()
                return
            end
            F.Engine.input()
            if self.key and UI.openNoticeDeal and UI.openNoticeDeal(self.key) then
                self:Hide()
            end
        end)
        frame:SetScript("OnEnter", function(self)
            self.noticeHeld = true
            self:SetAlpha(1)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(L("Click to open this deal. Right-click to close."), 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        frame:SetScript("OnLeave", function(self)
            self.noticeHeld = nil
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        local mark = UI.theme.rect(frame, "ARTWORK", 1, UI.theme.rgb.green)
        mark:SetPoint("TOPLEFT", 1, -1)
        mark:SetPoint("BOTTOMLEFT", 1, 1)
        mark:SetWidth(3)
        frame.gain = text(frame, "GameFontHighlight")
        frame.gain:SetPoint("RIGHT", -13, 0)
        frame.caption = text(frame, "GameFontHighlight")
        frame.caption:SetPoint("LEFT", 14, 0)
        frame.caption:SetPoint("RIGHT", frame.gain, "LEFT", -12, 0)
        frame.caption:SetWordWrap(false)
        frame:SetScript("OnUpdate", function(self, dt)
            if rawget(self, "noticeHeld") then
                return
            end
            self.remaining = self.remaining - dt
            if self.remaining <= 0 or not F.db.settings.alerts then
                self:Hide()
            elseif self.remaining < 0.35 then
                self:SetAlpha(self.remaining / 0.35)
            end
        end)
    end
    local point = noticeAnchors[s.alertPosition] and s.alertPosition or "BOTTOM"
    local offset = noticeAnchors[point]
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, point, offset[1], offset[2])
    frame.key = key
    frame.caption:SetText(name)
    frame.gain:SetText(UI.C.good .. "+" .. U.exactMoney(profit) .. "|r")
    frame.remaining = U.clamp(tonumber(s.alertDuration) or 4, 2, 8)
    frame:SetAlpha(1)
    frame:Show()
end

F.Engine.listen("dealNotice", UI.showDealNotice)

local function noticeOptions(section, label, key, values, controls)
    local mid, caption = section.row(label)
    local nextButton
    for i = #values, 1, -1 do
        local pair = values[i]
        local b = button(section, pair[1], pair[3] or 56, function()
            F.db.settings[key] = pair[2]
            UI.refreshMessages()
            UI.showDealNotice(L("New deal"), 10525)
        end)
        if nextButton then
            b:SetPoint("RIGHT", nextButton, "LEFT", -4, 0)
        else
            b:SetPoint("RIGHT", section, "TOPRIGHT", -12, mid)
        end
        b:SetHeight(26)
        controls[b] = { key, pair[2] }
        nextButton = b
    end
    caption:SetPoint("RIGHT", nextButton, "LEFT", -8, 0)
end

local function pageLink(c, label, page, action)
    local y, name = c.row(label)
    local b = button(c, action, 142, function()
        UI.show(page)
    end)
    b:SetHeight(29)
    b:SetPoint("RIGHT", c, "TOPRIGHT", -14, y)
    name:SetPoint("RIGHT", b, "LEFT", -10, 0)
    return b
end

function UI.createMessageSettings(p)
    local tab = block(p, "Chat tab", 1, 2)
    local mid, title, state = tab.row("Forever Flip tab", "")
    UI.logTabButton = button(tab, "Show the Forever Flip tab", 190, function()
        F.Log.show()
        UI.refreshMessages()
    end)
    UI.logTabButton:SetPoint("RIGHT", tab, "TOPRIGHT", -12, mid)
    hint(
        UI.logTabButton,
        "Chat tab",
        "Errors, deals, sales and scan notes go to the Forever Flip tab of your chat. It is made once; if you close it, make it again here or with /ff log."
    )
    title:SetPoint("RIGHT", UI.logTabButton, "LEFT", -8, 0)
    UI.logTabState = state
    state:SetPoint("RIGHT", UI.logTabButton, "LEFT", -8, 0)

    choice(p, tab, "tellAuctions", "Chat lines about my auctions", "Undercuts and returned auctions")
    local echo = block(p, "Also in the general chat", 1, #F.Log.ECHOED)
    UI.logEchoBoxes = {}
    for _, category in ipairs(F.Log.ECHOED) do
        UI.logEchoBoxes[category] = cardCheck(
            echo,
            "|cff" .. F.Log.COLORS[category] .. L(F.Log.LABELS[category]) .. "|r",
            nil,
            F.Log.echoes(category),
            function(self)
                F.Log.setEcho(category, self:GetChecked())
            end
        )
    end
    local notices = block(p, "Auction notices", 2, 5)
    choice(p, notices, "alerts", "Deal banner", "Off sends deals only to Forever Flip chat")
    UI.noticeSound = choice(p, notices, "alertSound", "Sound and taskbar flash", "When a deal appears")
    UI.noticeButtons = {}
    noticeOptions(notices, "Position", "alertPosition", {
        { L("Left side"), "LEFT", 76 },
        { L("Top"), "TOP", 61 },
        { L("Bottom"), "BOTTOM", 72 },
        { L("Right side"), "RIGHT", 81 },
    }, UI.noticeButtons)
    noticeOptions(notices, "Duration", "alertDuration", {
        { L("2 s"), 2 },
        { L("4 s"), 4 },
        { L("8 s"), 8 },
    }, UI.noticeButtons)
    UI.alertPresets = pageLink(notices, "Minimum profit for an alert", "settings:presets", "Presets")
    local sound = block(p, "Sound", 2, 3)
    choice(p, sound, "soundSold", "Sound for a sale", "A coin sound when the game says one of your auctions sold")
    choice(p, sound, "soundOutbid", "Sound when outbid", "Review the auction in My bids.")
    UI.logSoundBox = cardCheck(sound, "Sound for errors", nil, F.Log.soundOn(), function(self)
        F.db.settings.logSound = self:GetChecked() and true or false
    end)
    p:SetScript("OnShow", UI.refreshMessages)
end

local function metric(c, label, key)
    local mid = c.row(label)
    local value = text(c, "GameFontHighlight")
    value:SetFontObject(UI.theme.statusFont("ForeverFlipMetric", 13, UI.theme.rgb.word))
    value:SetPoint("RIGHT", c, "TOPRIGHT", -16, mid)
    UI.scanMetrics[key] = value
end

local function diagnosticButton(c, mid, label, action, right)
    local b = button(c, label, 185, action)
    b:SetHeight(29)
    if right then
        b:SetPoint("RIGHT", c, "TOPRIGHT", -13, mid)
        b:SetPoint("LEFT", c, "TOP", 4, mid)
    else
        b:SetPoint("LEFT", c, "TOPLEFT", 13, mid)
        b:SetPoint("RIGHT", c, "TOP", -4, mid)
    end
    return b
end

function UI.createDeveloperSettings(p)
    local dev = block(p, "Developer", 1, 5)
    UI.traceBox = cardCheck(
        dev,
        "Trace searches, checks and slow moments",
        "Saves what each search and Check all waited for and every moment the game waited for Forever Flip. /ff trace shows it; the whole trace is in the saved file.",
        F.Log.tracing(),
        function(self)
            F.Log.setTracing(self:GetChecked())
            UI.refreshMessages()
        end,
        "Search timings and slow frames"
    )
    UI.devBox = cardCheck(
        dev,
        "DEV: trace every action",
        "Also saves every game event, click, opened page and the time of each part of a frame. For finding a freeze; the trace keeps the last 2000 lines.",
        F.Log.dev(),
        function(self)
            F.Log.setDev(self:GetChecked())
            UI.refreshMessages()
        end,
        "Adds clicks and events. Turn off after testing."
    )
    local function report(title, command)
        return function()
            UI.showText(L(title), table.concat(F.Log.traceCommand(command), "\n"))
        end
    end
    local mid = dev.row()
    UI.traceShowButton = diagnosticButton(dev, mid, "Show trace", report("Trace", "100"))
    UI.traceClearButton = diagnosticButton(dev, mid, "Clear trace", function()
        F.Log.clearTrace()
    end, true)
    mid = dev.row()
    UI.timingButton = diagnosticButton(dev, mid, "Timings", report("Timings", "stats"))
    UI.slowButton = diagnosticButton(dev, mid, "Slow searches", report("Slow searches", "slow"), true)
    mid = dev.row()
    diagnosticButton(dev, mid, "Bug report...", UI.showReport)
    diagnosticButton(dev, mid, "Deals", function()
        UI.show("settings")
    end, true)

    UI.scanMetrics = {}
    local timing = block(p, "Full scan timing", 1, 5, 40)
    metric(timing, "Queued before sending", "queue")
    metric(timing, "Waiting for the complete list", "answer")
    metric(timing, "Reading and loading item data", "read")
    metric(timing, "Evaluating deals", "evaluate")
    metric(timing, "Unread auctions", "skipped")

    local scan = block(p, "Your last scan", 2, 6, 40)
    metric(scan, "Items with sales data", "salesReady")
    metric(scan, "Items below vendor price", "belowVendor")
    metric(scan, "Vendor deals", "vendorDeals")
    metric(scan, "Resale", "resaleDeals")
    metric(scan, "Market reset", "resetDeals")
    metric(scan, "Resets with zero or unknown sales", "resetNoSales")

    local rejected = block(p, "Rejected offers", 2, 7, 40)
    metric(rejected, "Vendor · profit per unit too low", "unit")
    metric(rejected, "Vendor · lots left for others", "leave")
    metric(rejected, "Vendor · total profit too low", "total")
    metric(rejected, "Vendor · return too low", "roi")
    metric(rejected, "Resale · no price gap", "no_gap")
    metric(rejected, "Resale · insufficient sales", "sales")
    metric(rejected, "Resale and reset · deposit increased", "depositDrops")
    p:SetScript("OnShow", function()
        UI.refreshMessages()
        UI.refreshDeveloper()
    end)
end

function UI.refreshDeveloper()
    local last = F.Scan.last
    local stats = last and last.stats or {}
    local reasons = stats.resaleReasons
    local vendor = stats.vendorReasons
    local timing = stats.timing
    for key, label in pairs(UI.scanMetrics) do
        local value = stats[key]
        if timing and timing[key] then
            value = string.format(L("%d s"), timing[key])
        elseif key == "skipped" then
            value = last and last.skipped
        elseif key == "sales" and reasons then
            value = (reasons.collecting or 0) + (reasons.not_selling or 0) + (reasons.thin or 0)
        elseif key == "no_gap" and reasons then
            value = reasons.no_gap or 0
        elseif vendor and (key == "unit" or key == "leave" or key == "total" or key == "roi") then
            value = vendor[key] or 0
        end
        label:SetText(value and tostring(value) or "—")
    end
end

-- The clean start (Settings > Data, /ff reset): asked first, then everything but the settings
-- is left out of the file at the reload (Core, PLAYER_LOGOUT).
function UI.confirmReset()
    local function reset()
        F.resetPending = true
        if ReloadUI then
            ReloadUI()
        end
    end
    if not StaticPopupDialogs or not StaticPopup_Show then
        return
    end
    StaticPopupDialogs.FOREVERFLIP_RESET = {
        text = L(
            "Reset all Forever Flip data?\n\nPrices, sales history, journals, positions and the shopping list of every character are forgotten for good. Settings stay. The interface reloads now."
        ),
        button1 = L("Reset"),
        button2 = L("Cancel"),
        OnAccept = reset,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    UI.popup("FOREVERFLIP_RESET", true)
end

function UI.refreshMessages()
    if not UI.logEchoBoxes then
        return
    end
    for category, box in pairs(UI.logEchoBoxes) do
        box:SetChecked(F.Log.echoes(category))
    end
    syncChecks(UI.settingFrames.messages)
    local settings = F.db.settings
    for b, option in pairs(UI.noticeButtons) do
        UI.theme.variant(b, settings[option[1]] == option[2] and "cell-on" or "cell", true)
        b:SetEnabled(settings.alerts)
    end
    UI.noticeSound:SetEnabled(settings.alerts)
    if UI.dealNotice and not settings.alerts then
        UI.dealNotice:Hide()
    end
    UI.logSoundBox:SetChecked(F.Log.soundOn())
    UI.traceBox:SetChecked(F.Log.tracing())
    UI.devBox:SetChecked(F.Log.dev())
    UI.logTabState:SetText(
        F.Log.chatFrame() and L("The tab is open.") or UI.C.dim .. L("There is no Forever Flip tab now.") .. "|r"
    )
end

local LIMIT_FIELDS = {
    { "vendorMargin", "Vendor price margin, %", 1, 0, "Vendor prices of deals count less by this safety margin, %" },
    {
        "spendLimit",
        "Gold per visit (0 = no limit)",
        2,
        0,
        "Gold one auction house visit may spend on deals (0 = no limit)",
    },
    { "leaveLots", "Units left for others", 1, 1, "Cheap units of a vendor deal left for other buyers" },
}

function UI.createSafetySettings(vendor, spending)
    UI.safetyBoxes = {}
    for i, f in ipairs(LIMIT_FIELDS) do
        UI.safetyBoxes[i] = cardBox(f[1] == "spendLimit" and spending or vendor, f)
    end
    UI.loadSafety()
end

-- Saves the Limits boxes; true when one of them held no number (it keeps its saved value).
function UI.saveSafety()
    local bad, changed = false, false
    for _, e in ipairs(UI.safetyBoxes or {}) do
        local key = e.field[1]
        local previous = F.db.settings[key] or 0
        local v = typedNumber(e:GetText())
        if not v then
            bad = true
        elseif key == "spendLimit" then
            -- Gold with its fraction (0.5 is 50 silver), kept to the copper: a limit floored to
            -- 0 would mean no limit at all.
            F.db.settings[key] = v > 0 and math.max(1, math.floor(v * 10000 + 0.5)) / 10000 or 0
        elseif key == "vendorMargin" then
            F.db.settings[key] = U.clamp(math.floor(v), 0, 90)
        else
            F.db.settings[key] = math.floor(v)
        end
        changed = changed or (F.db.settings[key] or 0) ~= previous
    end
    UI.loadSafety()
    return bad, changed
end

function UI.loadSafety()
    for _, e in ipairs(UI.safetyBoxes or {}) do
        e:SetText(tostring(F.db.settings[e.field[1]] or 0))
        e.saved = e:GetText()
    end
    UI.updateSave()
end

-- True when a box of the page holds other text than was loaded into it: only then has Save
-- something to do (the check boxes and presets are saved at once).
function UI.settingsChanged()
    for _, list in ipairs({ UI.generalBoxes or {}, UI.safetyBoxes or {} }) do
        for _, e in ipairs(list) do
            if e.saved ~= nil and e:GetText() ~= e.saved then
                return true
            end
        end
    end
    return false
end

function UI.updateSave()
    if UI.saveButton then
        local changed = UI.settingsChanged()
        UI.saveButton:SetEnabled(changed)
        if UI.draftLabel then
            UI.draftLabel:SetText(
                changed and UI.C.warn .. L("Unsaved values") .. "|r"
                    or L(
                        UI.settingsTab == "presets" and "Presets apply immediately. Save manual changes."
                            or "Switches apply immediately"
                    )
            )
        end
    end
end

-- What the saved file holds (Settings, Data): the items with prices on this house and on all, the
-- journal and the stock of this character, the last full scan, and what the last logout left out.
function UI.dataSummary()
    local lines = {}
    local here, houses, all = 0, 0, 0
    local scope = F.Engine.scope()
    for id, m in pairs(F.db.markets or {}) do
        if type(m) == "table" and type(m.history) == "table" then
            houses = houses + 1
            local n = 0
            for _ in pairs(m.history) do
                n = n + 1
            end
            all = all + n
            if id == scope then
                here = n
            end
        end
    end
    local c = F.Engine.char()
    local held = 0
    for _ in pairs(c.positions or {}) do
        held = held + 1
    end
    lines[#lines + 1] = string.format(
        L("Saved: prices of %d items on this auction house (%d on %d houses); journal %d entries, %d items in stock."),
        here,
        all,
        houses,
        #(c.journal or {}),
        held
    )
    local last = tonumber(F.db.lastScan)
    lines[#lines + 1] = last and last > 0 and string.format(L("Last full scan: %s."), UI.age(last))
        or L("No full scan yet: prices come with the first one.")
    local dropped = F.db.fitDropped
    if type(dropped) == "table" and (tonumber(dropped.items) or 0) > 0 then
        lines[#lines + 1] = string.format(
            L("At the last logout %d items seen longest ago were left out, so the saved file stays loadable."),
            dropped.items
        )
    end
    return lines
end

function UI.refreshSafety()
    if not UI.safetyText then
        return
    end
    local lines = UI.dataSummary()
    local seen = 0
    for _ in pairs(F.db.vendorSeen or {}) do
        seen = seen + 1
    end
    local differ = F.Merchant.differences()
    lines[#lines + 1] = string.format(
        L("Vendor prices confirmed at merchants: %d; different from the game's item data: %d."),
        seen,
        #differ
    )
    for i = 1, math.min(2, #differ) do
        local d = differ[i]
        local name = U.itemInfo(d.id) or ("item " .. d.id)
        lines[#lines + 1] = string.format("  %s: %s (%s %s)", name, U.money(d.seen), L("game says"), U.money(d.client))
    end
    lines[#lines + 1] = L("Sell an item to any merchant once and its real price is used from then on.")
    local bands, learned = 0, 0
    for _, b in pairs(F.db.deSeen or {}) do
        bands = bands + 1
        if (b.n or 0) >= F.Disenchant.LEARN then
            learned = learned + 1
        end
    end
    lines[#lines + 1] = string.format(
        L("Own disenchants: %d item bands seen, %d used instead of the table (from %d disenchants each)."),
        bands,
        learned,
        F.Disenchant.LEARN
    )
    local limit = tonumber(F.db.settings.spendLimit) or 0
    if limit > 0 then
        lines[#lines + 1] = string.format(
            L("Spent on deals this visit: %s of %s."),
            U.money(F.Engine.spent or 0),
            U.money(limit * 10000)
        )
    end
    if (F.AH.forced or 0) > 0 then
        lines[#lines + 1] = string.format(
            L("The auction house throttle was stuck %d times; Forever Flip went on after 5 seconds."),
            F.AH.forced
        )
    end
    UI.safetyText:SetText(table.concat(lines, "\n"))
    UI.safetyText:SetHeight(0)
    local height = tonumber((UI.safetyText:GetStringHeight())) or 0
    UI.learnedCard.setBodyHeight((height > 0 and math.ceil(height) or (#lines + 3) * 17) + 22)
    UI.safetyText:SetHeight(UI.learnedCard.contentHeight - UI.SET_HEAD - 20)
    UI.tip(UI.safetyText, "What Forever Flip learned", table.concat(lines, "\n"), "ANCHOR_TOP")
end

-- The client did not hand over any saved data. On a first install that is normal; otherwise the
-- file was not read, and playing on would overwrite it at logout. The player decides.
function UI.noSavedData()
    if not StaticPopupDialogs or not StaticPopup_Show then
        F.Log.add(
            "info",
            L("No saved data was loaded. If you used Forever Flip before, type /reload now."),
            { chat = true }
        )
        return
    end
    StaticPopupDialogs.FOREVERFLIP_NO_DATA = {
        text = L(
            "Forever Flip found no saved data.\n\nFirst time? Press Continue.\n\nUsed it before? The game did not read the file: press Reload. Playing on would replace your history at logout."
        ),
        button1 = L("Reload"),
        button2 = L("Continue"),
        OnAccept = function()
            if ReloadUI then
                ReloadUI()
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = false,
    }
    UI.popup("FOREVERFLIP_NO_DATA")
end

-- Which Settings page shows (UI.SETTING_PAGES); UI.show calls it for settings:<page>.
function UI.setSettingsFrame(id)
    local frames = UI.settingFrames
    if not frames[id] then
        id = "general"
    end
    UI.settingsTab = id
    for name, frame in pairs(frames) do
        if name ~= id then
            frame:Hide()
        end
    end
    frames[id]:Show()
    local edits = id == "general" or id == "safety" or id == "presets"
    local bar = UI.settingsBar
    if edits then
        local ends = frames[id].columnEnds
        local y = -math.max(ends[1], ends[2]) - GAP
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", frames[id], "TOPLEFT", 0, y)
        bar:SetPoint("TOPRIGHT", frames[id], "TOPRIGHT", 0, y)
        UI.refreshGeneralSettings()
    end
    UI.presetTrading:SetShown(id == "presets")
    bar:SetShown(edits)
    local active = frames[id]
    for _, c in ipairs(rawget(active, "settingsCards") or {}) do
        c.drawRules()
    end
end

-- Key bindings: click a button, press the key. Right-click clears; Escape cancels.
UI.BINDINGS = {
    { "FOREVERFLIP_BUY", "Buy or confirm the selected deal" },
    { "FOREVERFLIP_BUY_NEXT", "Buy the next best deal (check, buy, confirm)" },
    { "FOREVERFLIP_POST", "Post next bought (then Post all)" },
    { "FOREVERFLIP_CANCEL", "Cancel the next undercut auction" },
    { "FOREVERFLIP_SCAN", "Full scan" },
}
local MODIFIER_KEYS = {
    LSHIFT = true,
    RSHIFT = true,
    LCTRL = true,
    RCTRL = true,
    LALT = true,
    RALT = true,
    UNKNOWN = true,
}

function UI.bindingKey(command)
    return GetBindingKey and GetBindingKey(command) or nil
end

-- Binds `key` to `command` in the character's (or account's) binding set; nil key clears it.
function UI.setBinding(command, key)
    if InCombatLockdown and InCombatLockdown() then
        F.Engine.notify("combat")
        return false
    end
    local old = UI.bindingKey(command)
    while old do
        SetBinding(old)
        local again = UI.bindingKey(command)
        if again == old then
            break
        end
        old = again
    end
    if key then
        SetBinding(key, command)
    end
    if SaveBindings and GetCurrentBindingSet then
        SaveBindings(GetCurrentBindingSet())
    end
    F.Engine.changed()
    return true
end

-- A key press as the game names it in bindings: "CTRL-SHIFT-B".
function UI.keyName(key)
    local prefix = ""
    if IsAltKeyDown and IsAltKeyDown() then
        prefix = prefix .. "ALT-"
    end
    if IsControlKeyDown and IsControlKeyDown() then
        prefix = prefix .. "CTRL-"
    end
    if IsShiftKeyDown and IsShiftKeyDown() then
        prefix = prefix .. "SHIFT-"
    end
    return prefix .. key
end

-- The capture ends without a key: the key page was left, or the auction house closed with it.
function UI.cancelCapture()
    UI.capturing = nil
    if UI.keyCatcher then
        UI.keyCatcher:Hide()
    end
end

function UI.captureKey(command)
    UI.capturing = command
    local c = UI.keyCatcher
    if not c then
        -- A child of the key page that still covers the whole screen: when the page goes (another
        -- page, the game's own tab, the auction house closed) the catcher goes with it, and the next
        -- key the player presses walks or casts again instead of being bound and saved.
        c = CreateFrame("Frame", nil, UI.settingFrames.keys)
        c:SetAllPoints(UIParent)
        c:SetFrameStrata("TOOLTIP")
        if c.EnableKeyboard then
            c:EnableKeyboard(true)
        end
        if c.SetPropagateKeyboardInput then
            c:SetPropagateKeyboardInput(false)
        end
        c:SetScript("OnKeyDown", function(_, key)
            UI.onCapturedKey(key)
        end)
        -- The game runs OnHide when a parent hides too. The catcher then hides by its own flag as
        -- well, or it would come back with the page and swallow a key with nothing waiting for it.
        c:SetScript("OnHide", UI.cancelCapture)
        UI.keyCatcher = c
    end
    c:Show()
    UI.refresh()
end

function UI.onCapturedKey(key)
    local command = UI.capturing
    if not command or MODIFIER_KEYS[key] then
        return
    end
    UI.capturing = nil
    if UI.keyCatcher then
        UI.keyCatcher:Hide()
    end
    if key ~= "ESCAPE" then
        UI.setBinding(command, UI.keyName(key))
    end
    UI.refresh()
end

function UI.common.bindKeyButton(key, command, index)
    if key.RegisterForClicks then
        key:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    key:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            UI.setBinding(command, nil)
        else
            UI.captureKey(command)
        end
    end)
    key.command = command
    UI.keyButtons[index] = key
end

function UI.createKeySettings(p)
    -- These are the shortcuts handled by UI.dealKey while Deals has
    -- keyboard focus. Account/character bindings remain independently editable.
    local shortcuts = block(p, "Key bindings", 1, 5)
    for i, spec in ipairs({
        { "Buy / Confirm", "Enter" },
        { "Next deal", "Down" },
        { "Previous deal", "Up" },
        { "Ignore item", "Delete" },
        { "Cancel", "Escape" },
    }) do
        local y = shortcuts.row(spec[1])
        local key = CreateFrame("Frame", nil, shortcuts)
        key:SetSize(74, 21)
        key:SetPoint("RIGHT", shortcuts, "TOPRIGHT", -16, y)
        local surface = UI.theme.box(key, "BACKGROUND", 0, "keycap")
        local cap = key:CreateTexture(nil, "BACKGROUND")
        cap.ff = true
        cap:SetTexture(UI.theme.PATH .. "switch")
        local v = (10 + i) * 32 + 1
        cap:SetTexCoord(151 / 512, 233 / 512, v / 512, (v + 29) / 512)
        local center = 183 * scaleY - shortcuts.designTop - y
        local top = math.floor(center / scaleY - 12) * scaleY
        cap:SetSize(82, 29)
        cap:SetPoint("CENTER", key, "CENTER", 1, center - math.floor(top + 0.5) - 10.5)
        surface.art, surface.artStyle = cap, "keycap"
        surface.artWidth, surface.artHeight = 74, 21
        surface:show(true)
        if key.HookScript then
            key:HookScript("OnSizeChanged", function()
                surface:show(surface.on)
            end)
        end
        local label = text(key, "GameFontHighlightSmall")
        label:SetFontObject(UI.theme.mono("ForeverFlipLocalKey", 10.5, UI.theme.rgb.white))
        label:SetPoint("CENTER", key, "CENTER", 0, 1)
        label:SetText(spec[2])
    end
    local keys = block(p, "Game shortcuts", 2, #UI.BINDINGS)
    local how = block(p, "How to set a key", 0, 0)
    UI.keyText = text(how, "GameFontHighlightSmall")
    UI.keyText:SetPoint("TOPLEFT", how, "TOPLEFT", 16, -UI.SET_HEAD - 12)
    UI.keyText:SetPoint("TOPRIGHT", how, "TOPRIGHT", -16, -UI.SET_HEAD - 12)
    UI.keyText:SetJustifyH("LEFT")
    UI.keyText:SetSpacing(5)
    UI.keyText:SetFontObject(UI.theme.text("ForeverFlipKeyHint", 12, UI.theme.rgb.muted))
    UI.keyText:SetText(
        L(
            "Click a button, then press the key (with Shift, Ctrl or Alt if you like). Right-click clears a key; Escape cancels. The same keys are in the game's Key Bindings window under AddOns."
        )
    )
    local function fitHint()
        local h = tonumber((UI.keyText:GetStringHeight())) or 0
        how.setBodyHeight((h > 0 and math.ceil(h) or 36) + 24)
    end
    fitHint()
    p:SetScript("OnShow", function()
        fitHint()
        UI.refreshKeys()
    end)
    UI.keyButtons = {}
    for i, b in ipairs(UI.BINDINGS) do
        local mid, caption = keys.row(b[2])
        caption:SetPoint("RIGHT", keys, "RIGHT", -146, 0)
        -- Keep the check, buy and confirmation steps readable in translation.
        local need = caption.GetUnboundedStringWidth and caption:GetUnboundedStringWidth()
        if need and need > 280 then
            caption:SetPoint("TOPLEFT", keys, "TOPLEFT", 16, mid + 15)
            caption:SetHeight(31)
            caption:SetWordWrap(true)
        end
        local key = button(keys, "", 124, function()
            UI.captureKey(b[1])
        end)
        key.labelHeight = 29
        key:SetHeight(29)
        key:SetPoint("RIGHT", keys, "TOPRIGHT", -16, mid)
        UI.theme.variant(key, "key", true)
        UI.common.bindKeyButton(key, b[1], i)
    end
end

function UI.refreshKeys()
    for _, b in ipairs(UI.keyButtons or {}) do
        if UI.capturing == b.command then
            b:SetText(UI.C.gold .. L("Press a key...") .. "|r")
        else
            b:SetText(UI.bindingKey(b.command) or L("Not bound"))
        end
    end
end

-- Sharing full scans with other players.
function UI.createShareSettings(p)
    local auto = block(p, "Automatic", 1, 4)
    choice(
        p,
        auto,
        "rawScans",
        "Keep scans for Forever Flip Sync",
        "Keep full scans for Forever Flip Sync (community data)"
    )
    choice(
        p,
        auto,
        "shareReceive",
        "Accept scans from guild and group",
        nil,
        "Accept full scans shared by guild and group members"
    )
    choice(p, auto, "shareAuto", "Send my scans to the guild", "Send my full scans to the guild after each scan")
    local channel = choice(
        p,
        auto,
        "shareChannel",
        "Share with the whole realm",
        "Share full scans with every Forever Flip user of the realm"
    )
    channel:HookScript("OnClick", function(self)
        if self:GetChecked() then
            F.Share.join()
        else
            F.Share.leave()
        end
    end)

    local sendCard = block(p, "Send my price history", 2, 4)
    local send = sendCard.title
    -- What is sent, in the heading's tooltip instead of a paragraph on the page.
    local about = CreateFrame("Frame", nil, sendCard)
    about:SetAllPoints(send)
    hint(
        about,
        "Send my price history",
        "What is shared is your price history of the last 7 days (every full scan of those days, by day: cheapest and usual price, units listed and seen sold) and the prices of your last scan. Received history fills the other player's days and sales data and gives a fresh usual price when theirs is older. It never creates deals by itself, and the other player needs Forever Flip too."
    )
    local toMid = sendCard.row("Send to:")
    UI.shareGroup = button(sendCard, "Group", 90, function()
        local _, why = F.Share.send((IsInRaid and IsInRaid()) and "RAID" or "PARTY")
        F.Engine.notify(why)
    end)
    UI.shareGroup:SetPoint("RIGHT", sendCard, "TOPRIGHT", -12, toMid)
    UI.shareGuild = button(sendCard, "Guild", 90, function()
        local _, why = F.Share.send("GUILD")
        F.Engine.notify(why)
    end)
    UI.shareGuild:SetPoint("RIGHT", UI.shareGroup, "LEFT", -4, 0)
    local whisperMid = sendCard.row("Player:")
    UI.shareWhisper = button(sendCard, "Send", 80, function()
        local _, why = F.Share.send("WHISPER", UI.shareName:GetText())
        F.Engine.notify(why)
    end)
    UI.shareWhisper:SetPoint("RIGHT", sendCard, "TOPRIGHT", -12, whisperMid)
    UI.shareName = editbox(sendCard, 120)
    UI.shareName:SetPoint("RIGHT", UI.shareWhisper, "LEFT", -8, 0)
    local exportMid = sendCard.row("Export as text")
    local importMid = sendCard.row("Import text")
    UI.shareExport = button(sendCard, "Export as text", 140, function()
        local snapshot = F.Share.snapshot()
        if not snapshot then
            F.Engine.notify("no_scan")
            return
        end
        UI.showText(
            L("Last full scan as text: press Ctrl+A, then Ctrl+C, and send it to a friend."),
            F.Share.encode(snapshot)
        )
    end)
    UI.shareExport:SetPoint("RIGHT", sendCard, "TOPRIGHT", -12, exportMid)
    UI.shareImport = button(sendCard, "Import text", 140, function()
        UI.showText(L("Paste a shared scan (Ctrl+V), then press Import."), "", function(textValue)
            local merged, why = F.Share.import(textValue)
            F.Engine.notify(merged and "share_received" or why)
            return merged ~= nil
        end)
    end)
    UI.shareImport:SetPoint("RIGHT", sendCard, "TOPRIGHT", -12, importMid)

    local status = block(p, "Status", 0, 0)
    p:SetScript("OnShow", function()
        syncChecks(p)
        UI.refreshShare()
    end)
    UI.shareStatusPage = status
    UI.shareLines = {}
end

-- The status as a table of two columns: gold labels in one column, the facts beside them, one fact
-- a line, so no line runs over into the next (one string with the label in front wrapped
-- "Full scans waiting for the helper" under the label). A faint band marks every second group.
local function shareLine(n, height)
    local p, width = UI.shareStatusPage, 184
    local row = UI.shareLines[n]
    if not row then
        row = {}
        row.band = p:CreateTexture(nil, "BORDER")
        row.band:SetColorTexture(1, 1, 1, 0.035)
        row.label = text(p, "GameFontNormal")
        row.label:SetWidth(width - 8)
        row.label:SetWordWrap(false)
        row.label:SetFontObject(UI.theme.statusFont("ForeverFlipShareLabel", 12, UI.theme.rgb.word))
        row.value = text(p, "GameFontHighlight")
        row.value:SetWordWrap(false)
        row.value:SetFontObject(UI.theme.text("ForeverFlipShareValue", 12, UI.theme.rgb.white))
        UI.shareLines[n] = row
    end
    if row.height ~= height then
        local y = -UI.SET_HEAD - (n - 1) * height
        row.height = height
        row.band:ClearAllPoints()
        row.band:SetPoint("TOPLEFT", p, "TOPLEFT", 1, y)
        row.band:SetPoint("TOPRIGHT", p, "TOPRIGHT", -1, y)
        row.band:SetHeight(height)
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", p, "TOPLEFT", 16, y - height / 2)
        row.value:ClearAllPoints()
        row.value:SetPoint("LEFT", p, "TOPLEFT", 16 + width, y - height / 2)
        row.value:SetPoint("RIGHT", p, "TOPRIGHT", -16, y - height / 2)
    end
    return row
end

local function grey(s)
    return UI.C.dim .. s .. "|r"
end

-- groups: { { label, { value, ... } }, ... }. UI.shareStatus keeps the same as plain text.
local function showShare(groups)
    local total = 0
    for _, group in ipairs(groups) do
        total = total + #group[2]
    end
    local status = UI.shareStatusPage
    local height = math.min(30, math.floor((PAGE + status.designTop - UI.SET_HEAD - 2) / math.max(1, total)))
    status.setBodyHeight(height * total + 2)
    local n, plain = 0, {}
    for g, group in ipairs(groups) do
        for i, value in ipairs(group[2]) do
            n = n + 1
            local row = shareLine(n, height)
            row.label:SetText(i == 1 and L(group[1]) or "")
            row.value:SetText(value)
            row.band:SetShown(g % 2 == 1)
            row.label:Show()
            row.value:Show()
            plain[#plain + 1] = (i == 1 and L(group[1]) or "") .. "  " .. value
        end
    end
    for i = n + 1, #UI.shareLines do
        local row = UI.shareLines[i]
        row.band:Hide()
        row.label:Hide()
        row.value:Hide()
    end
    UI.shareStatus = table.concat(plain, "\n")
end

function UI.refreshShare()
    local groups = {}
    local update = F.Raw.updateText()
    if update then
        groups[#groups + 1] = { "Update", { update } }
    end
    local s = F.Share.sending
    if #F.Share.outbox > 0 and s then
        groups[#groups + 1] =
            { "Sending", { string.format(L("%d items, %d messages left"), s.items, #F.Share.outbox) } }
    end
    local community = F.Raw.community
    local official = F.Raw.official(F.Engine.scope())
    if official then
        groups[#groups + 1] =
            { "Blizzard", { string.format(L("Auction data of this house from %s"), UI.age(official)) } }
    elseif community and community.generated then
        -- Downloaded (by the helper, read at /reload) and published (by the data repository) are two
        -- different moments; each is shown with its own time.
        local here = community.scopes and community.scopes[F.Engine.scope()]
        local facts =
            { string.format(L("%d scans, downloaded by the helper %s"), community.scans, UI.age(community.generated)) }
        if here and here.publishedAt then
            facts[#facts + 1] = string.format(L("published %s"), UI.age(here.publishedAt))
        end
        groups[#groups + 1] = { "Community", facts }
        local house
        if here and here.reason then
            house = grey(string.format(L("No community price yet: %s."), here.reason))
        elseif not here or here.scans == 0 then
            house = grey(L("No community price yet: no scan of this auction house is published."))
        elseif here.own >= here.scans then
            house = grey(L("No community price yet: only your own scans are published, and you have them."))
        else
            house = string.format(
                L("%d scans by others, %d new, the newest %s"),
                here.scans - here.own,
                here.merged,
                UI.age(here.newest)
            )
        end
        local houseFacts = { house }
        -- How many players' scans the community price rests on: each one more makes it better.
        if here and here.sharers and here.sharers > 0 then
            houseFacts[#houseFacts + 1] = string.format(L("%d players share scans of this house"), here.sharers)
            if not F.db.settings.rawScans then
                houseFacts[#houseFacts + 1] = grey(L("Add yours: turn on Keep scans for Forever Flip Sync"))
            end
        end
        groups[#groups + 1] = { "This house", houseFacts }
    else
        groups[#groups + 1] = { "Community", { grey(L("none: run the Forever Flip Sync helper to get it")) } }
    end
    -- What the helper did with the player's own scans (it lists the ones it shared, read at /reload).
    local shared, newest = F.Raw.sharedSummary()
    local own = {}
    if shared > 0 then
        own[#own + 1] =
            string.format(L("Shared by the helper: %d of your scans, the newest %s"), shared, UI.age(newest))
    end
    if F.db.settings.rawScans then
        local saved = F.Raw.saved()
        own[#own + 1] = #saved > 0 and string.format(L("Full scans waiting for the helper: %d"), #saved)
            or L("all are shared")
    end
    if #own > 0 then
        groups[#groups + 1] = { "My scans", own }
    end
    if #F.Share.received > 0 then
        local got = {}
        for i = 1, math.min(3, #F.Share.received) do
            local r = F.Share.received[i]
            got[#got + 1] = string.format(L("%s (%d items, %s)"), r.from, r.items, UI.age(r.at))
        end
        groups[#groups + 1] = { "Received", got }
    else
        groups[#groups + 1] = { "Received", { grey(L("nothing yet")) } }
    end
    showShare(groups)
    local busy = #F.Share.outbox > 0
    UI.shareGuild:SetEnabled(not busy and F.Scan.last ~= nil)
    UI.shareGroup:SetEnabled(not busy and F.Scan.last ~= nil)
    UI.shareWhisper:SetEnabled(not busy and F.Scan.last ~= nil)
    UI.shareExport:SetEnabled(F.Scan.last ~= nil)
end

function UI.createGeneralSettings(p, safety, presets, parent)
    -- Numeric order also identifies the edit boxes in the shared settings API.
    local fields = {
        { "vendorMinProfit", "Profit per unit", "money", 1, "Minimum profit of a vendor deal, per unit" },
        { "minProfit", "Minimum profit", "money", 1, "Minimum profit of a resale" },
        { "minROI", "Resale return, %", "percent", 1, "Minimum resale return, %" },
        {
            "sellMinReturn",
            "Selling, % over cost",
            "percent",
            1,
            "Least a sale of your stock brings over its real cost (price paid plus deposits lost on reposts), %: posts never go below it",
        },
        { "spendShare", "One deal, % of money", "percent", 2, "Share of your available gold" },
        { "itemShare", "One item, % of money", "percent", 2, "Money one item may hold (stock and new resale), %" },
        { "alertMinProfit", "Minimum profit for an alert", "money", 1, "Applies to the banner and chat" },
        {
            "undercutPercent",
            "Undercut, %",
            "percent",
            2,
            "How far below the cheapest other seller your posts go, %. 0 = one price step below them. Used when you post and when Undercuts reposts.",
        },
        {
            "minPricePercent",
            "Never post below, %",
            "percent",
            2,
            "Minimum posting price as a percentage of the usual price. 0 = only the break-even price of your stock limits it.",
        },
        {
            "maxPricePercent",
            "Ignore sellers above, %",
            "percent+",
            2,
            "When the cheapest seller asks more than this % of the usual price, post at the usual price instead of just under them. 0 = always follow the cheapest seller.",
        },
        { "medianItemGold", "Per item, g", "gold", 3, "Gold one item may take in this strategy" },
        { "medianDayGold", "Per day, g", "gold", 3, "Gold this strategy may spend in a day (0 turns it off)" },
        {
            "medianShare",
            "% of gold",
            "percent",
            4,
            "Share of the money on hand this strategy may use, % (0 turns it off)",
        },
        { "vendorMinDeal", "Total profit per deal", "money", 1, "Minimum total profit across the entire vendor deal" },
        { "vendorMinROI", "Minimum return, %", "percent", 1, "Minimum return on the entire vendor deal" },
    }
    local scan = block(p, "Scanning", 1, 4)
    local checks = block(p, "Checks and buying", 1, 5)
    local strategies = block(p, "Strategies in All", 2, 5)
    local profit = block(p, "All filters", 2, 3, 60)
    presetStrip(presets)
    local resale = block(presets, "Resale limits", 1, 2, 60)
    local spending = block(presets, "Spending limits", 1, 2, 60)
    local limits = block(presets, "Vendor limits", 2, 3, 60)
    local alerts = block(presets, "Trade alerts", 2, 1, 60)
    local purchase = block(safety, "Purchase limits", 1, 1)
    local vendor = block(safety, "Vendor safeguards", 1, 2)
    local reset = block(safety, "Market reset", 1, 3)
    local prices = block(safety, "Sale prices", 2, 4)
    local posting = block(safety, "Posting options", 2, 3)
    vendor.compact = true
    UI.scanOptions = {}
    local function option(c, key, label, help, description)
        local check = cardCheck(c, label, help, UI.optionChecked(key), function(box)
            UI.optionSet(key, box:GetChecked() and true or false)
            UI.refresh()
        end, description)
        check.setting = key
        UI.scanOptions[#UI.scanOptions + 1] = check
        return check
    end
    option(
        scan,
        "autoScan",
        "Repeat full scans while the auction house is open",
        "Waits for the scan cooldown and any pending searches or trades."
    )
    option(
        scan,
        "sniperNoGear",
        "The sniper and the quick scan skip weapons and armor",
        "The sniper and the quick scan skip weapons and armor, except those on the shopping list",
        "Except those on the shopping list"
    )
    UI.sniperBox = option(
        scan,
        "sniper",
        "Sniper between scans",
        "Sniper: between scans, re-read the items most often near a deal",
        "Recheck items close to a deal"
    )
    option(
        checks,
        "autoVerify",
        "Check deals automatically",
        "Check found deals on the auction house automatically (one search per second)",
        "One search per second"
    )
    option(
        scan,
        "learnBrowsing",
        "Learn from my searches",
        "Learn prices and deals from my own searches in the Buy tab",
        "Remember prices from the Buy tab"
    )
    option(
        checks,
        "reviewLeads",
        "Show leads for review",
        "Separate rows in Resale and To vendor. Check the price before a deal can qualify. Review rows cannot be bought.",
        "Show unconfirmed resale and vendor opportunities"
    )
    option(
        checks,
        "profileLimits",
        "Only deals within profile limits",
        "Selecting a profile hides offers below its profit and return limits. Turn this off to review them.",
        "Filter the lists and counts together"
    )
    pageLink(checks, "Profit and budget", "settings:presets", "Presets")
    pageLink(checks, "Posting and safeguards", "settings:safety", "Trading")
    choice(
        safety,
        posting,
        "belowMin",
        "Keep items below their floor",
        nil,
        "Keep items in the bags when the market is below their floor"
    )
    -- Was "Learning prices" on the Advisor's Plan, where its name did not say what it changes.
    choice(
        safety,
        posting,
        "adaptivePrice",
        "Post higher when nearly all sold",
        nil,
        "When 9 of 10 of at least 5 posts of an item sold, post the next up to 10% above the cheapest other seller, never above the usual price"
    )
    UI.settingBoxes = {}
    local byKey = {}
    for i, f in ipairs(fields) do
        byKey[f[1]] = i
    end
    local function add(c, keys)
        for _, key in ipairs(keys) do
            local index = byKey[key]
            UI.settingBoxes[index] = cardBox(c, fields[index])
        end
    end
    add(resale, { "minProfit", "minROI" })
    -- Display preferences for All are separate from engine thresholds.
    -- They have no effect on a scan or on the dedicated strategy pages.
    UI.allFilters = {
        cardBox(profit, { "allMinSure", "Minimum Sure", "confidence", 1, "Hide less certain resales in All" }),
        cardBox(profit, { "allMaxGold", "Maximum deal cost", "gold", 1, "Gold in All (0 = no limit)" }),
    }
    option(
        profit,
        "allHideWeak",
        "Hide resales with limited data",
        "In All, hide resales with fewer than two measured sales intervals.",
        "Requires two sales intervals in All"
    )
    UI.strategySwitches = {}
    local function strategy(key, label)
        local box = cardCheck(strategies, label, nil, F.db.settings[key] ~= false, function(b)
            F.db.settings[key] = b:GetChecked() and true or false
            UI.refresh()
        end)
        UI.strategySwitches[key] = box
    end
    -- Only these routes produce rows in Deals. Bids, transfers and recipes
    -- run on separate pages with separate purchase and planning actions.
    strategy("allFlip", "Resale")
    strategy("allMedian", "Market reset")
    strategy("allVendor", "To vendor")
    strategy("allDisenchant", "Disenchant")
    strategy("allShop", "Shopping list")
    add(alerts, { "alertMinProfit" })
    add(limits, { "vendorMinProfit", "vendorMinDeal", "vendorMinROI" })
    add(spending, { "spendShare", "itemShare" })
    add(prices, { "sellMinReturn", "undercutPercent", "minPricePercent", "maxPricePercent" })
    add(reset, { "medianItemGold", "medianDayGold", "medianShare" })
    UI.generalBoxes = {}
    for _, list in ipairs({ UI.settingBoxes, UI.allFilters }) do
        for _, e in ipairs(list) do
            UI.generalBoxes[#UI.generalBoxes + 1] = e
        end
    end
    UI.createSafetySettings(vendor, purchase)
    -- The duration of new posts, the same setting as the Duration buttons of the Selling page.
    local mid, duration = posting.row("Auction duration, h")
    duration:SetPoint("RIGHT", posting, "RIGHT", -237, 0)
    UI.settingDurations = {}
    for i, period in ipairs({ 1, 2, 3, 0 }) do
        local b = button(posting, UI.durationLabel(period), i == 4 and 56 or 46, function()
            UI.setDuration(period)
            UI.refreshGeneralSettings()
            UI.refresh()
        end)
        b.value = period
        if period == 0 then
            b:SetMotionScriptsWhileDisabled(true)
            UI.autoDurationTip(b)
        else
            hint(
                b,
                "Auction duration, h",
                "How long new posts stay up. Auto picks it from the item's sales. The Selling page has the same buttons."
            )
        end
        UI.settingDurations[i] = b
    end
    -- Laid out from the right edge of the card, like the boxes.
    UI.settingDurations[4]:SetPoint("RIGHT", posting, "TOPRIGHT", -12, mid)
    for i = 3, 1, -1 do
        UI.settingDurations[i]:SetPoint("RIGHT", UI.settingDurations[i + 1], "LEFT", -4, 0)
    end
    local bar = CreateFrame("Frame", nil, parent)
    UI.settingsBar = bar
    bar:SetHeight(BAR)
    UI.theme.panel(bar, UI.theme.rgb.panel, UI.theme.rgb.line)
    UI.saveButton = button(bar, "Save", 90, UI.saveSettings)
    UI.saveButton:SetSize(128, 33)
    UI.saveButton:SetPoint("RIGHT", bar, "RIGHT", -7, 0)
    UI.theme.variant(UI.saveButton, "primary", true)
    -- Off while no box was changed; the hover says why, so it works on the disabled button too.
    UI.saveButton:SetMotionScriptsWhileDisabled(true)
    UI.saveButton:SetScript("OnEnter", function(self)
        if GameTooltip then
            local changed = self:IsEnabled()
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L(changed and "Save" or "Nothing to save"), 1, 0.82, 0, 1, true)
            GameTooltip:AddLine(
                L(
                    changed and "Saves the boxes you changed."
                        or "No box was changed. Check boxes and presets are saved at once."
                ),
                1,
                1,
                1,
                true
            )
            UI.tipShow(GameTooltip)
        end
    end)
    UI.saveButton:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    UI.presetTrading = button(bar, "Trading", 125, function()
        -- The profile strip is on Presets.  This shortcut opens the detailed
        -- trading safeguards and limits that sit beside the profiles.
        UI.show("settings:safety")
    end)
    UI.presetTrading:SetPoint("RIGHT", UI.saveButton, "LEFT", -8, 0)
    UI.presetTrading:SetHeight(33)
    UI.draftLabel = text(bar, "GameFontHighlightSmall")
    UI.draftLabel:SetFontObject(UI.theme.text("ForeverFlipSettingDraft", 11, UI.theme.rgb.muted))
    UI.draftLabel:SetPoint("LEFT", bar, "LEFT", 15, 0)
    UI.draftLabel:SetPoint("RIGHT", UI.presetTrading, "LEFT", -14, 0)
    UI.draftLabel:SetJustifyH("LEFT")
    UI.draftLabel:SetWordWrap(false)
    UI.loadSettings()
end

function UI.saveSettings()
    local bad, reprice, vendor = false, false, false
    for _, e in ipairs(UI.generalBoxes) do
        local key, kind = e.field[1], e.field[3]
        local v
        if kind == "money" then
            v = U.parseMoney(e:GetText())
        else
            v = typedNumber(numericText(key, e:GetText()))
        end
        if v and v >= 0 then
            if kind == "confidence" then
                v = U.clamp(v / 100, 0, 0.9)
            elseif kind == "percent" then
                v = U.clamp(v / 100, 0, 1)
            elseif kind == "percent+" then
                v = U.clamp(v / 100, 0, 10)
            end
            if
                key ~= "alertMinProfit"
                and key ~= "allMinSure"
                and key ~= "allMaxGold"
                and e.saved ~= e:GetText()
                and v ~= F.db.settings[key]
            then
                reprice = true
                vendor = vendor or key:match("^vendor") ~= nil
            end
            if e.saved ~= e:GetText() then
                F.db.settings[key] = v
            end
        else
            bad = true
        end
    end
    local invalid, limitsChanged = UI.saveSafety()
    bad = invalid or bad
    if reprice or limitsChanged then
        F.Scan.onSettings(not (vendor or limitsChanged))
    end
    UI.loadSettings()
    F.Engine.notify(bad and "not_number" or "saved")
end

function UI.applyPreset(name)
    local preset = UI.PRESETS[name]
    if not preset then
        return
    end
    local changed, vendor = false, false
    for key, value in pairs(preset) do
        if F.db.settings[key] ~= value then
            F.db.settings[key] = value
            changed = changed or key ~= "alertMinProfit"
            vendor = vendor or key:match("^vendor") ~= nil
        end
    end
    local strict = F.db.settings.profileLimits
    F.db.settings.profileLimits = true
    if changed or not strict then
        -- Re-evaluate the current scan immediately.  Switching a Trading
        -- profile changes which already-seen deals are safe, so the table
        -- should change without making the player scan the house again.
        F.Scan.onSettings(not vendor, true)
    end
    UI.loadSettings(preset)
    F.Engine.notify("saved")
    UI.refresh()
end

function UI.loadSettings(only)
    for _, e in ipairs(UI.generalBoxes) do
        local key, kind = e.field[1], e.field[3]
        if not only or only[key] ~= nil then
            local v = F.db.settings[key] or 0
            if kind == "money" then
                e:SetText(moneyDraft(key, v))
            elseif kind == "gold" then
                -- %g drops digits after the sixth, including copper above 99 gold.
                e:SetText(filterValue(key, string.format("%.14g", tonumber(v) or 0)))
            else
                -- The percent as saved (2.5, not 3): Save reads every box again, so a rounded one would
                -- change a setting the player did not touch.
                e:SetText(filterValue(key, string.format("%.14g", v * 100)))
            end
            e.saved = e:GetText()
        end
    end
    if only then
        UI.updateSave()
    else
        UI.loadSafety()
    end
    if UI.refreshPreset then
        UI.refreshPreset()
    end
end

-- General shown again: the boxes nobody is typing in show the saved values, and the duration
-- buttons the current one.
function UI.refreshGeneralSettings()
    for key, b in pairs(UI.strategySwitches or {}) do
        b:SetChecked(F.db.settings[key] ~= false)
    end
    syncChecks(UI.settingFrames.safety)
    for _, b in ipairs(UI.scanOptions or {}) do
        b:SetChecked(UI.optionChecked(b.setting))
    end
    for _, b in ipairs(UI.settingDurations or {}) do
        b:SetText(L(UI.durationLabel(b.value)))
        b:SetEnabled(F.db.settings.duration ~= b.value)
    end
    local typed = {}
    for _, list in ipairs({ UI.generalBoxes or {}, UI.safetyBoxes or {} }) do
        for _, e in ipairs(list) do
            if e.saved ~= nil and e:GetText() ~= e.saved then
                typed[e] = e:GetText()
            end
        end
    end
    UI.loadSettings()
    for e, value in pairs(typed) do
        e:SetText(value)
    end
    UI.updateSave()
end

function UI.optionChecked(setting)
    if setting == "belowMin" then
        return F.db.settings.belowMin == "hold"
    end
    if setting == "minimapButton" then
        return UI.minimapWanted and UI.minimapWanted() or false
    end
    return F.db.settings[setting] and true or false
end

function UI.optionSet(setting, on)
    if setting == "sniper" then
        F.Deals.setSniper(on)
    elseif setting == "belowMin" then
        F.db.settings.belowMin = on and "hold" or "min"
    else
        F.db.settings[setting] = on
        if setting == "windowEdgeDock" and UI.win and UI.win.setEdgeDock then
            UI.win.setEdgeDock(on)
        end
        if setting == "minimapButton" and UI.updateMinimap then
            UI.updateMinimap()
        end
        if setting == "sniperNoGear" and on then
            F.Sniper.dropSkipped()
        end
    end
end

-- Builds a page of options from the top; returns the y under the last row.
-- The right half of Codex-switch has a row for each choice in
-- setting_selectors. Only the empty track and selection are drawn here.
local choiceSlot = { moneyStyle = 0, textSize = 3, startTab = 6, openSimple = 8 }
local choiceScale = 1180 / 1440
local function choiceArt(c, key, mid, used)
    local slot = choiceSlot[key]
    local width, height = 128, 30
    if slot then
        local right = (852 - 19) * choiceScale
        width = math.floor(right + 0.5) - math.floor(right - used - 8 * choiceScale + 0.5) + 8
        height = 38
    end
    local t = c:CreateTexture(nil, "ARTWORK")
    t.ff = true
    t:SetTexture(UI.theme.PATH .. "switch")
    t:SetSize(width, height)
    local center = 183 * scaleY - c.designTop - mid
    t:SetPoint("RIGHT", c, "TOPRIGHT", -11, mid + center - math.floor(center + 0.5))
    return function(index)
        t:SetShown(index ~= nil)
        if not index then
            return
        end
        local i = index - 1
        local u = slot and 260 or 256 + i % 2 * 128
        local v = slot and 97 + (slot + i) * 41 or 1 + math.floor(i / 2) * 32
        t:SetTexCoord(u / 512, (u + width) / 512, v / 512, (v + height) / 512)
    end
end

-- Match the atlas swatch's one-pixel shadow and two-pixel selection
-- with solid layers. The button and its highlight keep the same hit area.
local function liveSwatch(b, name)
    local outer = UI.theme.rect(b, "BACKGROUND", -2, UI.theme.rgb.hair)
    local ring = UI.theme.rect(b, "BACKGROUND", -1, { 1, 1, 1 })
    local fill = UI.theme.rect(b, "BACKGROUND", 0, UI.theme.swatch(name))
    ring:SetAllPoints(b)
    local function inset(t, d)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", b, "TOPLEFT", d, -d)
        t:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -d, d)
    end
    return function(show, active)
        outer:SetShown(show)
        ring:SetShown(show and active)
        fill:SetShown(show)
        if show then
            local pixel = 1 / (UI.theme.pixelRatio(b) or 1)
            inset(outer, -pixel)
            inset(fill, active and 2 * pixel or 0)
        end
    end
end

local function scaleControl(c)
    local modeY, title = c.row("Scale mode")
    local y, caption, info = c.row("Window scale", "")
    local manual = button(c, "Manual", 93, function()
        UI.setPixelPerfect(false)
    end)
    local auto = button(c, "Pixel Perfect", 127, function()
        UI.setPixelPerfect(true)
    end)
    local down = button(c, "−", 40, function()
        UI.setUIScale(math.min(UI.uiScalePercent(), UI.uiScaleLimit()) - 5)
    end)
    local reset = button(c, "100%", 78, function()
        UI.setUIScale(100)
    end)
    local up = button(c, "+", 40, function()
        UI.setUIScale(math.min(UI.uiScalePercent(), UI.uiScaleLimit()) + 5)
    end)
    auto:SetPoint("RIGHT", c, "TOPRIGHT", -16, modeY)
    manual:SetPoint("RIGHT", auto, "LEFT", -5, 0)
    title:SetPoint("RIGHT", manual, "LEFT", -8, 0)
    up:SetPoint("RIGHT", c, "TOPRIGHT", -16, y)
    reset:SetPoint("RIGHT", up, "LEFT", -4, 0)
    down:SetPoint("RIGHT", reset, "LEFT", -4, 0)
    for _, b in ipairs({ manual, auto, down, reset, up }) do
        b:SetHeight(31)
    end
    caption:SetPoint("RIGHT", down, "LEFT", -8, 0)
    info:SetPoint("RIGHT", down, "LEFT", -8, 0)
    local resolution = text(c, "GameFontHighlightSmall")
    resolution:SetPoint("RIGHT", c, "TOPRIGHT", -16, -UI.SET_HEAD / 2)
    resolution:SetFontObject(UI.theme.mono("ForeverFlipSettingResolution", 12, UI.theme.rgb.word))
    UI.hoverOnly(resolution)
    UI.tip(resolution, nil, "Window on screen")
    hint(manual, "Manual", "Use the last manual scale for all Forever Flip windows.")
    hint(
        auto,
        "Pixel Perfect",
        "Match each interface pixel to a physical pixel. The window shrinks only when it cannot fit on screen."
    )
    hint(down, "UI scale", "Make Forever Flip windows smaller.")
    hint(reset, "UI scale", "Reset all Forever Flip windows to 100%.")
    hint(up, "UI scale", "Make Forever Flip windows larger.")
    UI.scaleManual, UI.scaleAuto, UI.scaleDown, UI.scaleReset, UI.scaleUp = manual, auto, down, reset, up
    UI.scaleResolution = resolution
    function UI.syncUIScale()
        local limit = UI.uiScaleLimit()
        local current, mode, ratio = UI.displayScalePercent()
        UI.theme.variant(auto, mode and "cell-on" or "cell", true)
        UI.theme.variant(manual, mode and "cell" or "cell-on", true)
        reset:SetText(
            mode and (mode == "One pixel per screen pixel" and "1:1" or L("Auto")) or string.format("%d%%", current)
        )
        reset:SetEnabled(not mode)
        down:SetEnabled(not mode and current > 70)
        up:SetEnabled(not mode and current < limit)
        local help = mode or (current == limit and limit < 130 and "Maximum size for this screen" or "Reset to 100%")
        info:SetText(UI.C.dim .. L(help) .. "|r")
        local w, h = UI.win.size()
        resolution:SetText(
            ratio and string.format("%d × %d px", math.floor(w * ratio + 0.5), math.floor(h * ratio + 0.5)) or "—"
        )
    end
end

function UI.createDisplaySettings(p)
    local appearance = block(p, "Appearance", 1, 4)
    local choices = {}
    local function sync()
        for _, fn in ipairs(choices) do
            fn()
        end
    end
    local function choose(label, key, values, width, preview, fallback, note)
        local panel = appearance
        local y, caption, desc = panel.row(label, preview and "" or note)
        local rgb = UI.theme.rgb
        local color = key == "accent"
        local gap = (color and 6 or 2) * choiceScale
        local used, buttons, titles = (#values - 1) * gap, {}, {}
        local translated = not color and F.Locale.current ~= "en"
        local group
        if not color then
            group = snap(CreateFrame("Frame", nil, appearance))
            group:SetPoint("RIGHT", appearance, "TOPRIGHT", -15, y)
            UI.theme.panel(group, rgb.ink, rgb.line)
            group:SetFrameLevel(tonumber((appearance:GetFrameLevel())) or 1)
        end
        for i, pair in ipairs(values) do
            local b = snap(CreateFrame("Button", nil, appearance))
            buttons[i] = b
            pair[3] = pair[3] and pair[3] * choiceScale or width
            if not color then
                local title = snap(text(b, "GameFontHighlightSmall"))
                title:SetFontObject(UI.theme.face("ForeverFlipPreference", 10, rgb.white))
                title:SetPoint("CENTER", b, "CENTER", 0, 0)
                title:SetWordWrap(false)
                title:SetJustifyH("CENTER")
                title:SetText(L(pair[1]))
                titles[i] = title
            end
            used = used + pair[3]
        end
        local paint
        if color or (not translated and choiceSlot[key]) then
            paint = choiceArt(appearance, key, y, used)
        end
        if group then
            caption:SetPoint("RIGHT", group, "LEFT", -8, 0)
            if desc then
                desc:SetPoint("RIGHT", group, "LEFT", -8, 0)
            end
        else
            caption:SetPoint("RIGHT", appearance, "RIGHT", -used - 20, 0)
        end
        local swatches = {}
        for i, pair in ipairs(values) do
            local b = buttons[i]
            if color then
                swatches[i] = liveSwatch(b, pair[2])
                UI.tip(b, nil, pair[1])
            else
                UI.theme.surface(b, rgb.panel2, rgb.hair)
            end
            local glow = UI.theme.rect(b, "HIGHLIGHT", 0, rgb.white, 0.06)
            glow:SetAllPoints()
            b:SetScript("OnClick", function()
                if F.db.settings[key] == pair[2] then
                    return
                end
                F.db.settings[key] = pair[2]
                if key == "moneyStyle" then
                    UI.tipCache = nil
                    UI.theme.refreshUnits()
                elseif color or key == "textSize" then
                    UI.theme.applyPreferences()
                end
                if color then
                    UI.refreshSettingPixels()
                end
                F.Engine.emit("inventoryChanged")
                sync()
                UI.refresh()
            end)
        end
        local function fitChoices(live)
            local exact = F.db.settings.pixelPerfect
            local space = exact and (color and 5 or 2) or gap
            local inset = exact and (color and 16 or 19) or (color and 19 or 23) * choiceScale
            local padding = exact and translated and #values >= 4 and 14 or 18
            local total = (#values - 1) * space
            for i, pair in ipairs(values) do
                local title, b = titles[i], buttons[i]
                local titleWidth = live and title and title.GetUnboundedStringWidth and title:GetUnboundedStringWidth()
                local span = titleWidth and titleWidth > 0 and math.max(44, math.ceil(titleWidth) + padding) or pair[3]
                if exact then
                    span = math.floor(span + 0.5)
                end
                b:SetSize(span, color and span or 22)
                if buttons[i + 1] then
                    b:SetPoint("RIGHT", buttons[i + 1], "LEFT", -space, 0)
                else
                    b:SetPoint("RIGHT", panel, "TOPRIGHT", -inset, y)
                end
                if title then
                    title:SetWidth(span - 4)
                end
                total = total + span
            end
            if group then
                group:SetSize(math.ceil(total) + (exact and 8 or 7), exact and 30 or 29)
            end
        end
        local function redraw()
            local disabled = (key == "startTab" and F.db.settings.openSimple)
                or (key == "openPage" and (F.db.settings.openSimple or F.db.settings.startTab == "buy"))
            local value = F.db.settings[key]
            if value == nil then
                value = fallback or values[1][2]
            end
            local live = not paint or not UI.theme.filteredArt(buttons[1])
            if preview then
                local money = F.db.settings.pixelPerfect and U.money or U.noteMoney
                desc:SetText(UI.C.dim .. L("Example") .. ": " .. money(1052340) .. " · " .. money(2600) .. "|r")
            end
            fitChoices(live)
            if group then
                group:SetShown(live)
            end
            local selected = 1
            for i, pair in ipairs(values) do
                local active = value == pair[2]
                buttons[i]:SetEnabled(not disabled)
                buttons[i]:SetAlpha(disabled and 0.45 or 1)
                if active then
                    selected = i
                end
                if color then
                    swatches[i](live, active)
                else
                    local b = buttons[i]
                    b.ffBg:SetShown(live and active)
                    for _, edge in ipairs(b.ffEdge) do
                        edge:SetShown(live and active)
                    end
                    local fg = active and rgb.white or rgb.muted
                    titles[i]:SetTextColor(fg[1], fg[2], fg[3])
                end
            end
            if paint then
                paint(not live and selected or nil)
            end
        end
        choices[#choices + 1] = redraw
        settingPaint[redraw] = true
    end
    local accents = {
        { "Violet", "violet" },
        { "Emerald", "emerald" },
        { "Amber", "amber" },
        { "Cyan", "cyan" },
        { "Rose", "rose" },
    }
    choose("Accent colour", "accent", accents, 24 * choiceScale)
    choose(
        "Money",
        "moneyStyle",
        { { "Coins", "coins", 52 }, { "Letters", "letters", 58 }, { "Short", "short", 51 } },
        nil,
        true
    )
    local compact = cardCheck(
        appearance,
        "Compact rows",
        "Reduces the height of standard table rows by 5 and shrinks their item icons. More items fit when space allows. Text size and window scale stay the same.",
        false,
        function(box)
            F.db.settings.compactRows = box:GetChecked() and true or false
            UI.refresh()
        end,
        "Smaller icons and less space between items"
    )
    UI.compactRowsBox = compact
    choices[#choices + 1] = function()
        compact:SetChecked(F.db.settings.compactRows or false)
    end
    local look = appearance
    local langMid, lang, langHelp = look.row("Language", "Applies after /reload")
    lang:SetPoint("RIGHT", look, "RIGHT", -210, 0)
    langHelp:SetPoint("RIGHT", look, "RIGHT", -210, 0)
    appearance = block(p, "UI scale", 1, 3)
    scaleControl(appearance)
    choose(
        "Text size",
        "textSize",
        { { "Small", "small", 51 }, { "Normal", "normal", 63 }, { "Large", "large", 52 } },
        nil,
        nil,
        "normal"
    )
    choices[#choices + 1] = UI.syncUIScale
    appearance = block(p, "Opening", 2, 4)
    choose("Start in", "openSimple", { { "Expert mode", false, 92 }, { "Simple mode", true, 96 } })
    choose(
        "Expert starting tab",
        "startTab",
        { { "Buy", "buy", 41 }, { "Forever Flip", "codex", 104 } },
        nil,
        nil,
        "codex"
    )
    choose(
        "Start page",
        "openPage",
        { { "Last", nil }, { "Deals", "deals:all" }, { "Shopping list", "shop" }, { "Selling", "sell:sale" } },
        70,
        nil,
        nil,
        "In Expert mode"
    )
    local mid, label, note = appearance.row("Auction house", "For this visit only")
    local standard = button(appearance, "Open standard auction", 200, UI.showStandardAuction)
    standard:SetPoint("RIGHT", appearance, "TOPRIGHT", -15, mid)
    standard:SetHeight(30)
    label:SetPoint("RIGHT", standard, "LEFT", -8, 0)
    note:SetPoint("RIGHT", standard, "LEFT", -8, 0)
    standard:SetMotionScriptsWhileDisabled(true)
    hint(standard, "Open standard auction", "Use the game's auction window. Select its Forever Flip tab to return.")
    UI.standardAuctionButton = standard
    choices[#choices + 1] = function()
        standard:SetEnabled(UI.canShowStandardAuction())
    end
    local game = block(p, "In the game", 2, 4)
    choice(p, game, "highlight", "Mark deals in the Buy tab", nil, "Mark deals in the game's Buy tab")
    choice(p, game, "minimapButton", "Minimap button", "Show Forever Flip on the minimap")
    choice(
        p,
        game,
        "windowEdgeDock",
        "Allow window behind screen edge",
        nil,
        "Let the window tuck partly offscreen like TSM. Right-click its header to restore it."
    )
    local styleY, style, applies = game.row("Interface", "Applies after /reload")
    choices[#choices + 1] = F.interfaceOptions(game, button)
    UI.classicButton:SetPoint("RIGHT", game, "TOPRIGHT", -15, styleY)
    style:SetPoint("RIGHT", UI.modernButton, "LEFT", -8, 0)
    applies:SetPoint("RIGHT", UI.modernButton, "LEFT", -8, 0)
    local en = button(look, "English", 90, function()
        F.db.settings.language = "en"
        sync()
        F.Engine.notify("reload")
    end)
    local uk = button(look, "Українська", 90, function()
        F.db.settings.language = "uk"
        sync()
        F.Engine.notify("reload")
    end)
    uk:SetPoint("RIGHT", look, "TOPRIGHT", -12, langMid)
    en:SetPoint("RIGHT", uk, "LEFT", -4, 0)
    choices[#choices + 1] = function()
        local language = F.db.settings.language or F.Locale.current
        UI.theme.variant(en, language == "uk" and "cell" or "cell-on", true)
        UI.theme.variant(uk, language == "uk" and "cell-on" or "cell", true)
        syncChecks(p)
    end
    sync()
    UI.syncAppearance = sync
    p:SetScript("OnShow", sync)
    for _, b in ipairs({ en, uk }) do
        hint(
            b,
            "Language (applies after /reload)",
            "Forever Flip's own language. The interface reloads to apply it; the game's language does not change."
        )
    end
end

function UI.createTooltipSettings(p)
    local options = block(p, "Item tooltips", 1, 3, 42)
    local switches = {}
    local function option(key, caption, default)
        switches[key] = cardCheck(options, caption, nil, false, function(box)
            local on = box:GetChecked() and true or false
            F.db.settings[key] = on
            UI.tipCache = nil
            UI.refresh()
        end)
        switches[key].defaultValue = default
    end
    option("tooltipPrices", "Forever Flip lines in item tooltips", true)
    option("tooltipShift", "Only while holding Shift", false)
    local modes = block(p, "Character tooltip mode", 2, 1, 42)
    local modeMid = modes.row()
    local modeValues =
        { { "inherit", "Game" }, { "always", "Always" }, { "shift", "Shift" }, { "alt", "Alt" }, { "hide", "Hide" } }
    local modeButtons = {}
    local function refreshMode()
        local current = F.Tooltip and F.Tooltip.characterMode and F.Tooltip.characterMode() or "inherit"
        for value, b in pairs(modeButtons) do
            b:SetEnabled(value ~= current)
        end
    end
    local previous
    for _, pair in ipairs(modeValues) do
        local b = button(modes, pair[2], 78, function()
            if F.Tooltip and F.Tooltip.setCharacterMode then
                F.Tooltip.setCharacterMode(pair[1])
            end
            refreshMode()
        end)
        if previous then
            b:SetPoint("LEFT", previous, "RIGHT", 4, 0)
        else
            b:SetPoint("LEFT", modes, "TOPLEFT", 12, modeMid)
        end
        modeButtons[pair[1]] = b
        previous = b
    end
    UI.tooltipModeButtons = modeButtons
    local compact = cardCheck(
        options,
        "Compact tooltip",
        "Show only the key price, profit and risk lines.",
        F.db.settings.tooltipCompact == true,
        function(box)
            F.db.settings.tooltipCompact = box:GetChecked() and true or false
            UI.tipCache = nil
            UI.refresh()
        end
    )
    hint(compact, "Compact tooltip", "Show only the key price, profit and risk lines.")
    UI.tooltipCompactBox = compact
    options = block(p, "Prices and advice", 1, 4, 42)
    option("tooltipHeading", "Header line with the faction", true)
    option("tooltipSelling", "Selling: vendor, lowest, median, sales reach", true)
    option("tooltipTimes", "Best and worst time to buy", true)
    option("tooltipRecommendation", "Recommendation", true)
    options = block(p, "Market and stock", 2, 5, 42)
    option("tooltipDemand", "Demand: sales a day, recent sales, Sure", true)
    option("tooltipReferences", "References: community, 14-day median, trend", true)
    option("tooltipChart", "Price history line", true)
    option("tooltipStock", "Yours: what you hold, sold and have on sale", true)
    option("tooltipWarnings", "Warnings: flooded, many sellers, price fell", true)
    local function refreshOptions()
        for key, box in pairs(switches) do
            local value = F.db.settings[key]
            if value == nil then
                value = box.defaultValue
            end
            box:SetChecked(value)
        end
        refreshMode()
        compact:SetChecked(F.db.settings.tooltipCompact == true)
    end
    p:SetScript("OnShow", refreshOptions)
    refreshOptions()
end

-- Data: what Forever Flip learned, and the two clean starts (the settings, or everything else).
function UI.createDataSettings(p)
    local learned = block(p, "What Forever Flip learned", 1, 0)
    UI.safetyText = text(learned, "GameFontHighlightSmall")
    UI.safetyText:SetPoint("TOPLEFT", learned, "TOPLEFT", 14, -UI.SET_HEAD - 10)
    UI.safetyText:SetPoint("RIGHT", learned, "RIGHT", -14, 0)
    UI.learnedCard = learned
    UI.safetyText:SetWordWrap(true)
    UI.safetyText:SetFontObject(UI.theme.text("ForeverFlipLearned", 11.5, UI.theme.rgb.soft))
    UI.hoverOnly(UI.safetyText)
    UI.safetyText:SetJustifyH("LEFT")
    UI.safetyText:SetJustifyV("TOP")
    UI.safetyText:SetSpacing(3)

    -- The two clean starts: one card, a row each, the button at the row's right end.
    local resets = block(p, "Ignored items and saved data", 2, 4)
    local itemMid, ignoredLabel = resets.row("")
    local ignored = button(resets, "Ignored items", 156, function()
        UI.show("shop:hidden")
    end)
    ignored:SetPoint("RIGHT", resets, "TOPRIGHT", -12, itemMid)
    ignoredLabel:SetPoint("RIGHT", ignored, "LEFT", -8, 0)
    hint(ignored, "Hidden", "Show ignored items")
    local ignoredMid, sellerLabel = resets.row("Seller exclusions")
    UI.ignoredSettings = ignored
    UI.ignoredSellers = button(resets, "Ignored sellers", 156, function()
        UI.showSellers()
    end)
    UI.ignoredSellers:SetPoint("RIGHT", resets, "TOPRIGHT", -12, ignoredMid)
    sellerLabel:SetPoint("RIGHT", UI.ignoredSellers, "LEFT", -8, 0)
    UI.ignoredSellers:SetHeight(28)
    local function section(title, about, label, onClick)
        local note = title == "All settings" and "Restore the Careful preset" or "Delete prices, sales and journal"
        local mid, name, line = resets.row(title, note)
        name:SetPoint("RIGHT", resets, "RIGHT", -184, 0)
        line:SetPoint("RIGHT", resets, "RIGHT", -184, 0)
        local b = button(resets, label, 156, onClick)
        b.labelHeight = 28
        b:SetHeight(28)
        b:SetPoint("RIGHT", resets, "TOPRIGHT", -12, mid)
        hint(b, title, about)
        return b
    end
    UI.resetDataButton = section(
        "Saved data",
        "Forgets every price, sale, journal and position and starts learning the market anew. Your settings stay. The interface reloads.",
        "Reset all data...",
        UI.confirmReset
    )
    UI.resetSettingsButton = section(
        "All settings",
        "Puts every setting back as on a new profile (the Careful preset, nothing running by itself). Prices, sales and journals stay; so do the language and the key bindings.",
        "Reset settings...",
        UI.confirmResetSettings
    )
    p:SetScript("OnShow", function()
        local n = #F.Shopping.blockedKeys()
        ignoredLabel:SetText(
            n == 0 and UI.theme.code.dim .. L("No ignored items.") .. "|r" or string.format(L("Ignored items: %d"), n)
        )
        UI.refreshSafety()
    end)
end

-- Settings back to a new profile's (Data.resetSettings), asked first.
function UI.resetSettings()
    if F.db.settings.sniper then
        F.Deals.setSniper(false)
    end
    F.Data.resetSettings(F.db)
    F.Scan.onSettings()
    UI.theme.applyPreferences()
    UI.applyUIScale()
    if UI.syncAppearance then
        UI.syncAppearance()
    end
    UI.loadSettings()
    UI.refreshGeneralSettings()
    F.Engine.notify("saved")
    UI.refresh()
end

function UI.confirmResetSettings()
    if not StaticPopupDialogs or not StaticPopup_Show then
        return
    end
    StaticPopupDialogs.FOREVERFLIP_RESET_SETTINGS = {
        text = L(
            "Put every Forever Flip setting back as on a new profile?\n\nThresholds, limits and options return to the Careful preset. Your data, language and key bindings stay."
        ),
        button1 = L("Reset"),
        button2 = L("Cancel"),
        OnAccept = UI.resetSettings,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    UI.popup("FOREVERFLIP_RESET_SETTINGS", true)
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.typedNumber = typedNumber
