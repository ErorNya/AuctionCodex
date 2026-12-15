local UI = AuctionCodex.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local text = S.text
local button = S.button
local editbox = S.editbox
local hint = S.hint

UI.SET_HEAD, UI.SET_ROW = 30, 38
local sectionIcons = {
    ["What the lists show"] = "tag",
    ["Strategies in All"] = "layers",
    Scanning = "refresh-cw",
    ["Checks and buying"] = "shopping-cart",
    ["Game shortcuts"] = "target",
    Messages = "lightbulb",
    Sharing = "wallet",
    ["Ignored items and saved data"] = "layers",
    Appearance = "layout-grid",
    Opening = "house",
    ["In the game"] = "settings",
    ["Key bindings"] = "target",
    ["Item tooltips"] = "list",
    ["Prices and advice"] = "coins",
    ["Market and stock"] = "chart-no-axes-column-increasing",
    ["Minimum profit"] = "tag",
    ["Money and prices"] = "coins",
    Limits = "target",
    ["Market reset"] = "refresh-cw",
    Posting = "upload",
    ["Background work"] = "scan-search",
}

-- The first row shares the header's lower border. Following rows include
-- their own top border. Convert the design dimensions only once per row.
local scaleY = 787 / 960
local row, note, wrapped, selector = 46, 55.4375, 72.3125, 54.546875
-- Leave two standard rows for the three precise threshold editors and bottom edge.
local editor = (row * 2 - 1) / 3
local cardGap = 12 * scaleY
local cardRows = {
    ["What the lists show"] = { wrapped - 1, wrapped, note, note },
    ["Strategies in All"] = { row, row, row, row, row, editor, editor, editor },
    Scanning = { row, note, wrapped },
    ["Checks and buying"] = { note - 1, note, wrapped },
    Messages = { row, note, row },
    Sharing = { row, row },
    ["Ignored items and saved data"] = { row, note, note },
    Appearance = { note - 1, note, selector, row, note },
    Opening = { selector - 1, selector },
    ["Item tooltips"] = { row, note },
    ["Prices and advice"] = { row, row, row, row },
    ["Market and stock"] = { row, row, row, row, row },
    ["Key bindings"] = { row, row, row, row, row },
}
-- First switch in each card on the sheet made by setting_switches.
local switchSlot = {
    ["What the lists show"] = 0,
    ["Strategies in All"] = 1,
    Scanning = 6,
    ["Checks and buying"] = 9,
    Appearance = 10,
    Messages = 11,
    Sharing = 14,
    ["Item tooltips"] = 16,
    ["Prices and advice"] = 18,
    ["Market and stock"] = 22,
}
local railSlot = { minProfit = 0, allMinSure = 1, allMaxGold = 2, spendShare = 3, itemShare = 4 }

-- Straight border stretches in make_kit.table_rules. The columns begin
-- 183 design pixels below the top of the window. Round only after adding
-- the full stack of fractional row heights, including the header.
local upperEdge = { [337] = 1, [446] = 3, [491] = 5, [383] = 10, [410] = 12, [466] = 14, [528] = 16 }
local lowerEdge = {
    [324] = 0,
    [433] = 2,
    [478] = 4,
    [561] = 6,
    [595] = 7,
    [853] = 8,
    [370] = 9,
    [397] = 11,
    [453] = 13,
    [515] = 15,
    [632] = 17,
    [663] = 18,
    [798] = 19,
}

local function settingBorders(c, rules)
    local native = UI.theme.nativePixels(c)
    UI.theme.cardRules(c, native and c or nil)
    local pair = rawget(c, "codexRules")
    for _, rule in ipairs(rules) do
        UI.theme.panelRule(rule, c, rule.depth, 1, -1)
        if pair and pair.origin then
            -- Flat rows have 960 distinct phases at the 787/960 scale.
            -- The last band of table_rules holds one column per phase.
            local at = math.floor((pair.origin + rule.depth) / scaleY + 0.5)
            local phase = (at * 787 + 480) % 960
            local u, v = 768 + phase % 256, 97 + math.floor(phase / 256) * 8
            rule:SetTexCoord(u / 1024, (u + 1) / 1024, v / 256, (v + 5) / 256)
        end
    end
    if not pair or not pair.origin or not pair.left or math.abs(pair.width - 450) > 0.5 then
        return
    end
    local top = 183 * scaleY - c.designTop
    if math.abs(pair.origin - top) > 0.5 then
        return
    end
    local function edge(rule, depth, slots)
        local at = math.floor(depth / scaleY + 0.50001)
        local slot = slots[at]
        if not slot or math.abs(pair.left - (slot < 9 and 248 or 708)) > 0.5 then
            return
        end
        local u = (slot < 16 and 512 or 0) + 8
        local v = (slot < 16 and 128 + slot * 8 or 224 + (slot - 16) * 8) + 1
        rule:SetTexture(UI.theme.PATH .. "rules")
        rule:SetTexCoord(u / 1024, (u + 434) / 1024, v / 256, (v + 5) / 256)
        rule:SetHeight(5)
        rule:ClearAllPoints()
        local offset = pair.origin - math.floor(at * scaleY + 0.5) + 2
        rule:SetPoint("TOPLEFT", c, "TOPLEFT", 8, offset)
        rule:SetPoint("TOPRIGHT", c, "TOPRIGHT", -8, offset)
    end
    edge(pair[1], top, upperEdge)
    -- The compact editor stack uses all available height above the Save
    -- bar. Its one-pixel stroke sits on the boundary of the frame.
    edge(pair[2], top + c.contentHeight - (c.compact and 0 or scaleY), lowerEdge)
end

-- Secondary actions open another settings section or change a preset.
-- Leave their full button, hover outline and keyboard behaviour in place.
local function settingLink(parent, label, width, onClick)
    local b = button(parent, label, width, onClick)
    local plate = rawget(b, "codexSlice")
    if plate then
        plate:show(false)
        local line = UI.theme.rect(b, "ARTWORK", 0, UI.theme.rgb.soft, 0.55)
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 9, 3)
        line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -9, 3)
    end
    return b
end

local function cardHeading(c, title, mid)
    local t = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if UI.theme.tracked then
        t:SetFontObject(UI.theme.tracked("CodexCardHead", 9.25, UI.theme.rgb.word) or "GameFontNormalSmall")
    end
    local symbol = sectionIcons[title]
    if symbol then
        local icon = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        icon:SetPoint("LEFT", c, "TOPLEFT", 14, mid - 1.5)
        icon:SetText(UI.theme.iconText(symbol, 13, UI.theme.rgb.word))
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
    local c = CreateFrame("Frame", nil, p)
    local half = UI.PAGE_GAP / 2
    if side == 1 then
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
        c:SetPoint("RIGHT", p, "CENTER", -half, 0)
    else
        c:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, y)
        c:SetPoint("LEFT", p, "CENTER", half, 0)
    end
    local heights = cardRows[title]
    c.nextSwitch, c.switchColumn, c.designTop = switchSlot[title], side, y
    local head = heights and 40 * scaleY or UI.SET_HEAD
    local offset, height = head, head
    for i = 1, rows do
        height = height + (heights and heights[i] * scaleY or step)
    end
    c.contentHeight = height + (heights and scaleY or 0)
    c:SetHeight(c.contentHeight)
    UI.theme.panel(c, UI.theme.rgb.panel, UI.theme.rgb.line)
    -- Scroll children acquire their final anchors after all the cards
    -- have been built. Snap their rules together at that point.
    local rules = {}
    if heights then
        local cards = rawget(p, "settingsCards") or {}
        p.settingsCards = cards
        cards[#cards + 1] = c
        function c.drawRules()
            settingBorders(c, rules)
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
        note:SetFontObject(UI.theme.text("CodexCardNote", 10, UI.theme.rgb.dim))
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
        local rowHeight = heights and heights[c.count + 1] * scaleY or step
        local top = -offset - (heights and c.count > 0 and scaleY / 2 or 0)
        local line = c:CreateTexture(nil, "ARTWORK")
        if heights then
            -- Snap in page coordinates first. Its window anchor is itself
            -- rounded, which can pull a half-pixel separator up one row.
            local depth = math.floor((offset - y) / scaleY + 0.5) * scaleY + y
            line.depth = depth - (c.count == 0 and scaleY or 0)
            rules[#rules + 1] = line
        else
            UI.theme.panelRule(line, c, offset, 1, -1)
        end
        offset = offset + rowHeight
        c.count = c.count + 1
        local mid = top - rowHeight / 2
        if not label then
            return mid
        end
        local name = text(c, "GameFontHighlight")
        name:SetFontObject(UI.theme.statusFont("CodexSettingLabel", 12, UI.theme.rgb.white))
        name:SetPoint("TOPLEFT", c, "TOPLEFT", 16.3, mid + (wrap and 22.2 or about and 15.2 or 8.2))
        name:SetPoint("RIGHT", c, "RIGHT", -110, 0)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        name:SetText(L(label))
        local a
        if about then
            a = text(c, "GameFontHighlightSmall")
            a:SetFontObject(UI.theme.text("CodexSettingDescription", 10, UI.theme.rgb.white))
            a:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, wrap and -1 or -2)
            a:SetPoint("RIGHT", c, "RIGHT", -110, 0)
            a:SetJustifyH("LEFT")
            a:SetWordWrap(wrap or false)
            if wrap then
                a:SetHeight(27)
                a:SetJustifyV("TOP")
                a:SetSpacing(2)
            end
            a:SetText(UI.theme.code.dim .. L(about) .. "|r")
        end
        return mid, name, a
    end
    return c
end
UI.settingsCard = card

-- A setting's box at the right end of a card row.
local fieldNotes = {
    minProfit = "Deals below it are not listed (silver)",
    allMinSure = "Hide resales below this chance in All",
    allMaxGold = "Gold limit in All (0 for unlimited)",
    vendorMinProfit = "Per unit",
    sellMinReturn = "Includes lost deposits",
    itemShare = "Includes current stock",
    alertMinProfit = "Minimum profit for an alert",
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
        for _, card in ipairs(rawget(page, "settingsCards") or {}) do
            card.drawRules()
        end
    end
end

local function cardBox(c, f)
    local note = fieldNotes[f[1]] or f[5]
    local description = not rawget(c, "compact") and note
    local wrap = description and (f[1] == "minProfit" or f[1] == "allMinSure")
    local mid, caption, about = c.row(f[2], description, wrap)
    local e = editbox(c, 62)
    -- Keep precise keyboard entry. Only show the input surround while editing.
    local field = rawget(e, "codexField")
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
    local width = 180
    local track = CreateFrame("Button", nil, c)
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
    handle.codex = true
    handle:SetTexture("Interface\\AddOns\\AuctionCodex\\Media\\Codex-dot", nil, nil, "TRILINEAR")
    handle:SetSize(13, 13)
    local radius = 6
    local paintedAccent
    local function paint()
        paintedAccent = F.db.settings.accent or "violet"
        local useSheet = slot and UI.theme.nativePixels(track)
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
    local box = CreateFrame("CheckButton", nil, c, "UICheckButtonTemplate")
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
                t.codex = true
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
        box.codexSwitch = art
    end
    UI.skin("check", box)
    local art = rawget(box, "codexSwitch")
    if art and art.set then
        settingPaint[art.set] = true
    end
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

-- The pages in menu order (UI.GROUPS has the same ids as settings:<id>).
UI.SETTING_PAGES = { "general", "auto", "display", "keys", "share", "messages", "data" }

-- The model's three tabs, each its pages' sections one under another in a scrolling frame, with
-- the height each section needs (nil: the page's whole height, for a section whose buttons sit at
-- its foot).
UI.SETTING_TABS = {
    { id = "settings:display", pages = { "display", "messages", "share", "keys" } },
    { id = "settings", pages = { "general", "auto" } },
    { id = "settings:data", pages = { "data" } },
}
UI.SETTING_HEIGHT = { general = nil, auto = 326, display = 620, messages = 290, share = 330, keys = 580, data = 621 }
UI.SETTING_GAP = 12

-- The tab (its menu id) that holds a settings page id ("settings:keys" -> "settings:display").
function UI.settingTabOf(id)
    if type(id) ~= "string" or id:sub(1, 8) ~= "settings" then
        return nil
    end
    local page = id:match("^settings:(%a+)$") or "general"
    for _, tab in ipairs(UI.SETTING_TABS) do
        for _, name in ipairs(tab.pages) do
            if name == page then
                return tab.id
            end
        end
    end
end

function UI.createSettings(p)
    UI.settingFrames = {}
    UI.settingScrolls = {}
    UI.settingSection = {}
    -- Include the filtered fringe of the top and left card strokes in
    -- the clip. Inset the child content by the same amount so the logical
    -- viewport, scroll range and every control position stay unchanged.
    local bleed = 3
    for _, tab in ipairs(UI.SETTING_TABS) do
        local scroll = CreateFrame("ScrollFrame", nil, p)
        scroll:SetPoint("TOPLEFT", p, "TOPLEFT", -bleed, bleed)
        scroll:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(600, 600)
        if scroll.SetScrollChild then
            scroll:SetScrollChild(child)
        end
        scroll.child, scroll.tab = child, tab
        -- The model's thin scroll bar at the right edge, shown when the sections are taller.
        local thumb = UI.theme and UI.theme.rect(scroll, "OVERLAY", 0, UI.theme.rgb.hair)
        if thumb then
            thumb:SetWidth(3)
            thumb:Hide()
        end
        scroll.thumb = thumb
        local function layout()
            -- Before the window has its size (or where the client cannot tell) the page's usual size.
            -- Both sides of the viewport are pinned to the page. Measure the
            -- common parent so the cards retain the same right edge as the tabs.
            local w = UI.right and tonumber((UI.right:GetWidth())) or (tonumber((scroll:GetWidth())) or 0) - bleed
            local h = (tonumber((scroll:GetHeight())) or 0) - bleed
            if w <= 0 then
                w = 913
            end
            if h <= 0 then
                h = 560
            end
            -- Reserve the narrow scroll gutter even when the page currently fits.
            w = math.max(1, w - 3.28)
            local y = 0
            for _, name in ipairs(tab.pages) do
                local frame = UI.settingFrames[name]
                local fh = UI.SETTING_HEIGHT[name] or math.max(h, UI.generalMinHeight or 0)
                frame:ClearAllPoints()
                -- Bindings share the first two-column section with Appearance.
                local top = name == "keys" and 0 or y
                frame:SetPoint("TOPLEFT", child, "TOPLEFT", bleed, -top - bleed)
                frame:SetSize(w, fh)
                UI.settingSection[name] = top
                y = math.max(y, top + fh + UI.SETTING_GAP)
            end
            y = y - UI.SETTING_GAP
            child:SetSize(w + bleed, math.max(h, y) + bleed)
            if p:IsShown() and scroll:IsShown() and (rawget(scroll, "codexOffset") or 0) == 0 then
                for _, name in ipairs(tab.pages) do
                    for _, c in ipairs(rawget(UI.settingFrames[name], "settingsCards") or {}) do
                        c.drawRules()
                    end
                end
            end
            scroll.codexRange = math.max(0, y - h)
            if thumb then
                thumb:SetShown(scroll.codexRange > 0)
                if scroll.codexRange > 0 then
                    local size = math.max(24, h * h / y)
                    local at = (rawget(scroll, "codexOffset") or 0) / scroll.codexRange * (h - size)
                    thumb:ClearAllPoints()
                    thumb:SetHeight(size)
                    thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 0, -at - bleed)
                end
            end
        end
        function scroll.to(offset)
            scroll.codexOffset = math.max(0, math.min(rawget(scroll, "codexRange") or 0, offset or 0))
            if scroll.SetVerticalScroll then
                scroll:SetVerticalScroll(scroll.codexOffset)
            end
            layout()
        end
        scroll.layout = layout
        if scroll.EnableMouseWheel then
            scroll:EnableMouseWheel(true)
        end
        scroll:SetScript("OnMouseWheel", function(_, delta)
            scroll.to((rawget(scroll, "codexOffset") or 0) - delta * 60)
        end)
        scroll:SetScript("OnSizeChanged", layout)
        UI.settingScrolls[tab.id] = scroll
        for _, name in ipairs(tab.pages) do
            local frame = CreateFrame("Frame", nil, child)
            frame:SetPoint("TOPLEFT", child, "TOPLEFT", 0, 0)
            frame:SetSize(600, UI.SETTING_HEIGHT[name] or 600)
            UI.settingFrames[name] = frame
        end
    end
    UI.createGeneralSettings(UI.settingFrames.general)
    UI.createAutoSettings(UI.settingFrames.auto)
    UI.createDisplaySettings(UI.settingFrames.display)
    UI.createKeySettings(UI.settingFrames.keys)
    UI.createShareSettings(UI.settingFrames.share)
    UI.createMessageSettings(UI.settingFrames.messages)
    UI.createDataSettings(UI.settingFrames.data)
    -- UI.show pins the active page to its content area after tab selection.
    -- Recompute the viewport and separators once their final origin is known.
    p:SetScript("OnShow", function()
        for _, scroll in pairs(UI.settingScrolls) do
            if scroll:IsShown() then
                scroll.layout()
            end
        end
    end)
    for _, scroll in pairs(UI.settingScrolls) do
        scroll.layout()
    end
    UI.setSettingsFrame("general")
end

-- Messages: Auction Codex's chat tab (Log.lua), which categories also go to the general chat, and
-- the error sound.
function UI.createMessageSettings(p)
    -- Left: the chat tab and what also goes to the general chat; right: the sound and the trace.
    local tab = card(p, "Chat tab", 1, 0, 1)
    local mid, _, state = tab.row("Auction Codex tab", "")
    UI.logTabButton = button(tab, "Show the Auction Codex tab", 190, function()
        F.Log.show()
        UI.refreshMessages()
    end)
    UI.logTabButton:SetPoint("RIGHT", tab, "TOPRIGHT", -12, mid)
    hint(
        UI.logTabButton,
        "Chat tab",
        "Errors, deals, sales and scan notes go to the Auction Codex tab of your chat. It is made once; if you close it, make it again here or with /acx log."
    )
    UI.logTabState = state
    state:SetPoint("RIGHT", UI.logTabButton, "LEFT", -8, 0)

    local y = -(UI.SET_HEAD + UI.SET_ROW) - UI.PAGE_GAP
    local echo = card(p, "Also in the general chat", 1, y, #F.Log.ECHOED)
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
    local sound = card(p, "Sound", 2, 0, 1)
    UI.logSoundBox = cardCheck(sound, "Sound for errors", nil, F.Log.soundOn(), function(self)
        F.db.settings.logSound = self:GetChecked() and true or false
    end)
    -- Developer: the saved trace (Log.trace, /acx trace) and DEV mode, which adds every action.
    local dev = card(p, "Developer", 2, -(UI.SET_HEAD + UI.SET_ROW) - UI.PAGE_GAP, 3)
    UI.traceBox = cardCheck(
        dev,
        "Trace searches, checks and slow moments",
        "Saves what each search and Check all waited for and every moment the game waited for Auction Codex. /acx trace shows it; the whole trace is in the saved file.",
        F.Log.tracing(),
        function(self)
            if self:GetChecked() then
                F.db.settings.trace = nil
            else
                F.db.settings.trace = false
            end
            UI.refreshMessages()
        end
    )
    UI.devBox = cardCheck(
        dev,
        "DEV: trace every action",
        "Also saves every game event, click, opened page and the time of each part of a frame. For finding a freeze; the trace keeps the last 2000 lines.",
        F.Log.dev(),
        function(self)
            F.db.settings.dev = self:GetChecked() and true or nil
            if F.db.settings.dev then
                F.db.settings.trace = nil
            end
            UI.refreshMessages()
        end
    )
    local traceMid = dev.row("Trace")
    UI.traceShowButton = button(dev, "Show trace", 110, function()
        for _, line in ipairs(F.Log.traceCommand("")) do
            F.Log.add("info", line, { chat = true, raw = true })
        end
    end)
    UI.traceClearButton = button(dev, "Clear trace", 110, function()
        F.Log.clearTrace()
        UI.refreshMessages()
    end)
    UI.traceClearButton:SetPoint("RIGHT", dev, "TOPRIGHT", -12, traceMid)
    UI.traceShowButton:SetPoint("RIGHT", UI.traceClearButton, "LEFT", -4, 0)
    p:SetScript("OnShow", UI.refreshMessages)
end

-- The clean start (Settings > Data, /acx reset): asked first, then everything but the settings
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
    StaticPopupDialogs.AUCTIONCODEX_RESET = {
        text = L(
            "Reset all Auction Codex data?\n\nPrices, sales history, journals, positions and the shopping list of every character are forgotten for good. Settings stay. The interface reloads now."
        ),
        button1 = L("Reset"),
        button2 = L("Cancel"),
        OnAccept = reset,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    UI.popup("AUCTIONCODEX_RESET", true)
end

function UI.refreshMessages()
    if not UI.logEchoBoxes then
        return
    end
    for category, box in pairs(UI.logEchoBoxes) do
        box:SetChecked(F.Log.echoes(category))
    end
    UI.logSoundBox:SetChecked(F.Log.soundOn())
    UI.traceBox:SetChecked(F.Log.tracing())
    UI.devBox:SetChecked(F.Log.dev())
    UI.logTabState:SetText(
        F.Log.chatFrame() and L("The tab is open.") or UI.C.dim .. L("There is no Auction Codex tab now.") .. "|r"
    )
end

-- Limits (once the Safety page, now a section of General): the vendor price margin, the spending
-- limit and the lots left for others, in two columns from `top`. What Auction Codex learned is on the
-- Data page (UI.refreshSafety). The page's Save saves these boxes too (UI.saveSafety).
-- { setting, short label, column, row, full explanation (tooltip) }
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

function UI.createSafetySettings(c)
    UI.safetyBoxes = {}
    for i, f in ipairs(LIMIT_FIELDS) do
        UI.safetyBoxes[i] = cardBox(c, f)
    end
    UI.loadSafety()
end

-- Saves the Limits boxes; true when one of them held no number (it keeps its saved value).
function UI.saveSafety()
    local bad = false
    for _, e in ipairs(UI.safetyBoxes or {}) do
        local key = e.field[1]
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
    end
    UI.loadSafety()
    return bad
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
        UI.saveButton:SetEnabled(UI.settingsChanged())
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
            L("The auction house throttle was stuck %d times; Auction Codex went on after 5 seconds."),
            F.AH.forced
        )
    end
    UI.safetyText:SetText(table.concat(lines, "\n"))
end

-- The client did not hand over any saved data. On a first install that is normal; otherwise the
-- file was not read, and playing on would overwrite it at logout. The player decides.
function UI.noSavedData()
    if not StaticPopupDialogs or not StaticPopup_Show then
        F.Log.add(
            "info",
            L("No saved data was loaded. If you used Auction Codex before, type /reload now."),
            { chat = true }
        )
        return
    end
    StaticPopupDialogs.AUCTIONCODEX_NO_DATA = {
        text = L(
            "Auction Codex found no saved data.\n\nFirst time? Press Continue.\n\nUsed it before? The game did not read the file: press Reload. Playing on would replace your history at logout."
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
    UI.popup("AUCTIONCODEX_NO_DATA")
end

-- Which Settings page shows (UI.SETTING_PAGES); UI.show calls it for settings:<page>.
function UI.setSettingsFrame(id)
    if not UI.settingFrames or not UI.settingFrames[id] then
        id = "general"
    end
    UI.settingsTab = id
    -- The tab holding the page shows, scrolled to its section; the other tabs hide.
    local tabId = UI.settingTabOf(id == "general" and "settings" or "settings:" .. id)
    for key, scroll in pairs(UI.settingScrolls or {}) do
        scroll:SetShown(key == tabId)
    end
    local shown = {}
    for _, tab in ipairs(UI.SETTING_TABS) do
        for _, name in ipairs(tab.pages) do
            shown[name] = tab.id == tabId
        end
    end
    -- Hidden first, so each section of the tab is shown anew and fills its boxes (their OnShow).
    for _, frame in pairs(UI.settingFrames or {}) do
        frame:Hide()
    end
    for key, frame in pairs(UI.settingFrames or {}) do
        if shown[key] then
            frame:Show()
        end
    end
    local scroll = UI.settingScrolls and UI.settingScrolls[tabId]
    if scroll then
        scroll.layout()
        scroll.to(UI.settingSection[id] or 0)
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

function UI.createKeySettings(p)
    -- These are the shortcuts handled by UI.dealKey while Deals has
    -- keyboard focus. Account/character bindings remain independently editable.
    local shortcuts = card(p, "Key bindings", 2, -283.2, 5)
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
        cap.codex = true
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
        label:SetFontObject(UI.theme.mono("CodexLocalKey", 10.5, UI.theme.rgb.white))
        label:SetPoint("CENTER", key, "CENTER", 0, 1)
        label:SetText(spec[2])
    end
    local keys = card(p, "Game shortcuts", 2, -283.2, #UI.BINDINGS)
    local function showBindings(editing)
        shortcuts:SetShown(not editing)
        keys:SetShown(editing)
        UI.editKeys:SetText(L(editing and "Key bindings" or "Game shortcuts"))
    end
    UI.editKeys = settingLink(p, "Game shortcuts", 154, function()
        UI.cancelCapture()
        showBindings(not keys:IsShown())
    end)
    UI.editKeys:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -515)
    p:SetScript("OnShow", function()
        showBindings(UI.settingsTab == "keys")
    end)
    showBindings(false)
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
        local key = button(keys, "", 86, function()
            UI.captureKey(b[1])
        end)
        key.labelHeight = 21
        key:SetHeight(21)
        key:SetPoint("RIGHT", keys, "TOPRIGHT", -16, mid)
        UI.theme.variant(key, "key", true)
        if key.RegisterForClicks then
            key:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        end
        key:SetScript("OnClick", function(_, mouse)
            if mouse == "RightButton" then
                UI.setBinding(b[1], nil)
            else
                UI.captureKey(b[1])
            end
        end)
        key.command = b[1]
        UI.keyButtons[i] = key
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
    local auto = card(p, "Automatic", 1, 0, 2)
    -- Short labels; the whole sentence is the grey line and the tooltip.
    local function toggle(_, setting, label, body)
        return cardCheck(auto, label, body, F.db.settings[setting], function(self)
            F.db.settings[setting] = self:GetChecked() and true or false
        end, body)
    end
    toggle(1, "shareAuto", "Send my scans to the guild", "Send my full scans to the guild after each scan")
    local channel = toggle(
        3,
        "shareChannel",
        "Share with the whole realm",
        "Share full scans with every Auction Codex user of the realm"
    )
    channel:HookScript("OnClick", function(self)
        if self:GetChecked() then
            F.Share.join()
        else
            F.Share.leave()
        end
    end)

    local sendCard = card(p, "Send my price history", 2, 0, 4)
    local send = sendCard.title
    -- What is sent, in the heading's tooltip instead of a paragraph on the page.
    local about = CreateFrame("Frame", nil, sendCard)
    about:SetAllPoints(send)
    hint(
        about,
        "Send my price history",
        "What is shared is your price history of the last 7 days (every full scan of those days, by day: cheapest and usual price, units listed and seen sold) and the prices of your last scan. Received history fills the other player's days and sales data and gives a fresh usual price when theirs is older. It never creates deals by itself, and the other player needs Auction Codex too."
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
        local snap = F.Share.snapshot()
        if not snap then
            F.Engine.notify("no_scan")
            return
        end
        UI.showText(
            L("Last full scan as text: press Ctrl+A, then Ctrl+C, and send it to a friend."),
            F.Share.encode(snap)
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

    local statusTop = -(UI.SET_HEAD + 4 * UI.SET_ROW) - UI.PAGE_GAP
    local status = card(p, "Status", 1, statusTop, 0)
    status:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    status:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
    UI.shareStatusPage = status
    UI.shareLines = {}
end

-- The status as a table of two columns: gold labels in one column, the facts beside them, one fact
-- a line, so no line runs over into the next (one string with the label in front wrapped
-- "Full scans waiting for the helper" under the label). A faint band marks every second group.
local SHARE_TOP, SHARE_LINE, SHARE_LABEL = -40, 20, 150
local function shareLine(n)
    local row = UI.shareLines[n]
    if row then
        return row
    end
    local p = UI.shareStatusPage
    local y = SHARE_TOP - (n - 1) * SHARE_LINE
    row = {}
    row.band = p:CreateTexture(nil, "BORDER")
    row.band:SetColorTexture(1, 1, 1, 0.04)
    row.band:SetPoint("TOPLEFT", p, "TOPLEFT", 1, y + 3)
    row.band:SetPoint("TOPRIGHT", p, "TOPRIGHT", -1, y + 3)
    row.band:SetHeight(SHARE_LINE)
    row.label = text(p, "GameFontNormal")
    row.label:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y)
    row.label:SetWidth(SHARE_LABEL - 8)
    row.label:SetWordWrap(false)
    row.value = text(p, "GameFontHighlight")
    row.value:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + SHARE_LABEL, y)
    row.value:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, y)
    row.value:SetWordWrap(false)
    UI.shareLines[n] = row
    return row
end

local function grey(s)
    return UI.C.dim .. s .. "|r"
end

-- groups: { { label, { value, ... } }, ... }. UI.shareStatus keeps the same as plain text.
local function showShare(groups)
    local n, plain = 0, {}
    for g, group in ipairs(groups) do
        for i, value in ipairs(group[2]) do
            n = n + 1
            local row = shareLine(n)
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
        local facts = { house }
        -- How many players' scans the community price rests on: each one more makes it better.
        if here and here.sharers and here.sharers > 0 then
            facts[#facts + 1] = string.format(L("%d players share scans of this house"), here.sharers)
            if not F.db.settings.rawScans then
                facts[#facts + 1] = grey(L("Add yours: turn on Keep my full scans for the Auction Codex Sync helper"))
            end
        end
        groups[#groups + 1] = { "This house", facts }
    else
        groups[#groups + 1] = { "Community", { grey(L("none: run the Auction Codex Sync helper to get it")) } }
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

function UI.createGeneralSettings(p)
    -- { setting, short label, kind, column, full explanation (tooltip) }
    local fields = {
        { "vendorMinProfit", "Vendor deal", "money", 1, "Minimum profit of a vendor deal, per unit" },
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
        { "alertMinProfit", "Sound notice from", "money", 1, "Smallest profit with a sound notice" },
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
            "The lowest a post may go, % of the item's usual price: a cheaper market is not followed below it. 0 = off; the break-even of your stock and a rule's minimum still apply.",
        },
        {
            "maxPricePercent",
            "Ignore sellers above, %",
            "percent+",
            2,
            "When the cheapest seller asks more than this % of the usual price, post at the usual price instead of just under them. 0 = always follow the cheapest seller.",
        },
        -- The Market reset's own limits: sections 3 and 4, under Limits.
        { "medianItemGold", "Per item, g", "gold", 3, "Gold one item may take in this strategy" },
        { "medianDayGold", "Per day, g", "gold", 3, "Gold this strategy may spend in a day (0 turns it off)" },
        {
            "medianShare",
            "% of gold",
            "percent",
            4,
            "Share of the money on hand this strategy may use, % (0 turns it off)",
        },
    }
    -- Group the real thresholds by the decision they affect. Preserve
    -- the draft array order used by Save, presets and the keyboard.
    local function below(c)
        return c.y - c.contentHeight - cardGap
    end
    local function make(title, side, y, rows, step)
        local c = card(p, title, side, y, rows, step)
        c.y = y
        return c
    end
    local profit = make("What the lists show", 1, 0, 4)
    local strategies = make("Strategies in All", 1, below(profit), 8)
    strategies.compact = true
    local limits = make("Limits", 1, below(profit), #LIMIT_FIELDS, 37)
    local reset = make("Market reset", 1, below(limits), 3, 37)
    local scan = make("Scanning", 2, 0, 3)
    local checks = make("Checks and buying", 2, below(scan), 3)
    local posting = make("Posting", 2, below(checks), 5, 27)
    posting.compact = true
    UI.generalMinHeight = math.max(-below(reset), -below(posting), -below(strategies)) + 34
    -- Keep both groups within the same scroll viewport and the same Save
    -- transaction. Toggling the groups must not reload an edited value.
    function UI.generalAdvanced(on)
        limits:SetShown(on)
        reset:SetShown(on)
        posting:SetShown(on)
        strategies:SetShown(not on)
        UI.advancedSettings:SetText(L(on and "Strategies and profit" or "Limits and posting"))
    end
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
    add(profit, { "minProfit" })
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
    add(strategies, { "minROI", "vendorMinProfit", "alertMinProfit" })
    add(checks, { "spendShare", "itemShare" })
    add(posting, { "sellMinReturn", "undercutPercent", "minPricePercent", "maxPricePercent" })
    add(reset, { "medianItemGold", "medianDayGold", "medianShare" })
    UI.generalBoxes = {}
    for _, list in ipairs({ UI.settingBoxes, UI.allFilters }) do
        for _, e in ipairs(list) do
            UI.generalBoxes[#UI.generalBoxes + 1] = e
        end
    end
    UI.createSafetySettings(limits)
    -- The duration of new posts, the same setting as the Duration buttons of the Selling page.
    local mid, duration = posting.row("Auction duration, h")
    duration:SetPoint("RIGHT", posting, "RIGHT", -192, 0)
    UI.settingDurations = {}
    for i, duration in ipairs({ 1, 2, 3, 0 }) do
        local b = button(posting, UI.durationLabel(duration), i == 4 and 50 or 34, function()
            F.db.settings.duration = duration
            F.Engine.changed()
            UI.refreshGeneralSettings()
            UI.refresh()
        end)
        b.value = duration
        hint(
            b,
            "Auction duration, h",
            "How long new posts stay up. Auto picks it from the item's sales. The Selling page has the same buttons."
        )
        UI.settingDurations[i] = b
    end
    -- Laid out from the right edge of the card, like the boxes.
    UI.settingDurations[4]:SetPoint("RIGHT", posting, "TOPRIGHT", -12, mid)
    for i = 3, 1, -1 do
        UI.settingDurations[i]:SetPoint("RIGHT", UI.settingDurations[i + 1], "LEFT", -4, 0)
    end
    p:SetScript("OnShow", UI.refreshGeneralSettings)

    -- Bottom: Save and the presets.
    local bar = CreateFrame("Frame", nil, p)
    bar:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
    bar:SetHeight(34)
    local line = bar:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(UI.theme.rgb.blue[1], UI.theme.rgb.blue[2], UI.theme.rgb.blue[3], 0.25)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, 0)
    line:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -4, 0)
    UI.saveButton = button(bar, "Save", 90, function()
        local bad = false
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
                F.db.settings[key] = v
            else
                bad = true
            end
        end
        bad = UI.saveSafety() or bad
        UI.loadSettings()
        F.Engine.notify(bad and "not_number" or "saved")
    end)
    UI.saveButton:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 6)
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
    -- The Safety page's own Save, from before the pages were one.
    UI.safetySave = UI.saveButton
    local last = UI.saveButton
    for i, name in ipairs({ "careful", "balanced", "aggressive" }) do
        local b = settingLink(bar, UI.PRESET_LABELS[name], 86, function()
            UI.applyPreset(name)
        end)
        b:SetPoint("LEFT", last, "RIGHT", i == 1 and 14 or 4, 0)
        hint(b, "Presets:", "Set the money and profit thresholds in one click.")
        last = b
        UI["preset_" .. name] = b
    end
    UI.advancedSettings = settingLink(bar, "Limits and posting", 170, function()
        UI.generalAdvanced(not limits:IsShown())
    end)
    UI.generalAdvanced(false)
    UI.advancedSettings:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -8, 6)
    UI.loadSettings()
end

-- Presets set the money and profit thresholds in one click.
UI.PRESET_LABELS = { careful = "Careful", balanced = "Balanced", aggressive = "Aggressive" }
-- The values live in Data (D.PRESETS): a new profile starts on Careful (T27).
UI.PRESETS = F.Data.PRESETS
function UI.applyPreset(name)
    for key, value in pairs(UI.PRESETS[name] or {}) do
        F.db.settings[key] = value
    end
    UI.loadSettings()
    F.Engine.notify("saved")
end

function UI.loadSettings()
    for _, e in ipairs(UI.generalBoxes) do
        local key, kind = e.field[1], e.field[3]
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
    UI.loadSafety()
end

-- General shown again: the boxes nobody is typing in show the saved values, and the duration
-- buttons the current one.
function UI.refreshGeneralSettings()
    for key, b in pairs(UI.strategySwitches or {}) do
        b:SetChecked(F.db.settings[key] ~= false)
    end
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

-- Automation: what Auction Codex does by itself while the auction house is open, and the notices.
-- { setting, label, explanation }, or { heading }; the sniper goes through Deals.setSniper.
local AUTO_OPTIONS = {
    { "Background work" },
    {
        "learnBrowsing",
        "Learn from my searches",
        "Learn prices and deals from my own searches in the Buy tab",
    },
    { "Selling" },
    {
        "belowMin",
        "Keep items below their floor",
        "Keep items in the bags when the market is below their floor",
    },
    { "Notices" },
    { "soundSold", "Sound for a sale", "A coin sound when the game says one of your auctions sold" },
    {
        "soundOutbid",
        "Sound when outbid",
        "An alarm when someone outbids you; the bid can be answered on the shopping list (My bids)",
    },
}

-- Display: what Auction Codex adds to the game's own windows and how its lists look.
local DISPLAY_OPTIONS = {
    { "Messages" },
    {
        "tellAuctions",
        "Chat lines about my auctions",
        "A chat line when an auction of yours is undercut, and when a cancelled one is back in your bags",
    },
    {
        "alerts",
        "Sound for a buyable deal",
        "Sound and screen notice when a deal can be bought",
        "A sound and a screen notice",
    },
    { "soundSold", "Sound for a sale", "A coin sound when the game says one of your auctions sold" },
    { "Sharing" },
    {
        "rawScans",
        "Keep scans for Auction Codex Sync",
        "Keep my full scans for the Auction Codex Sync helper (community data)",
    },
    { "shareReceive", "Accept scans from guild and group", "Accept full scans shared by guild and group members" },
}

local GAME_OPTIONS = {
    { "In the game" },
    { "tooltipPrices", "Prices in item tooltips", "Price history from the scans in item tooltips" },
    { "highlight", "Mark deals in the Buy tab", "Mark deals in the game's Buy tab" },
    {
        "minimapButton",
        "Minimap button",
        "A button on the minimap; where the game has an add-on list by the minimap, Auction Codex is in it either way",
        "Show Auction Codex on the minimap",
    },
    { "Lists" },
    {
        "hideUnlearned",
        "Learned recipes only",
        "Crafting lists only the recipes this character has learned. The Crafting page has the same switch.",
        "Only recipes known by this character",
    },
}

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
        if setting == "minimapButton" and UI.updateMinimap then
            UI.updateMinimap()
        end
        if setting == "sniperNoGear" and on then
            F.Sniper.dropSkipped()
        end
    end
end

-- Builds a page of options from the top; returns the y under the last row.
local function optionPage(p, list, top, side, host)
    local y, c = top or 0, nil
    if not host then
        p.optionBoxes = {}
    end
    for n, o in ipairs(list) do
        if not o[2] then
            local rows = 0
            for k = n + 1, #list do
                if not list[k][2] then
                    break
                end
                rows = rows + 1
            end
            if c then
                y = y - cardGap
            end
            local step = list == GAME_OPTIONS and 44 or UI.SET_ROW
            c = card(host or p, o[1], side or 1, y, rows, step)
            if not side then
                c:SetPoint("RIGHT", p, "RIGHT", 0, 0)
            end
            y = y - c.contentHeight
        else
            local description = o[4] or (list ~= DISPLAY_OPTIONS and o[3] or nil)
            local mid, name = c.row(o[2], description)
            local box = settingSwitch(c, mid, UI.optionChecked(o[1]))
            box:SetScript("OnClick", function(self, ...)
                return F.Log.action("check " .. tostring(o[2]) .. " " .. tostring(self:GetChecked()), function(b)
                    UI.optionSet(o[1], b:GetChecked() and true or false)
                    -- The sale sound has a shortcut under Messages.
                    if o[1] == "soundSold" then
                        for _, other in ipairs({ UI.settingFrames.auto, UI.settingFrames.display }) do
                            for _, control in ipairs(other.optionBoxes) do
                                if control.setting == o[1] then
                                    control:SetChecked(UI.optionChecked(o[1]))
                                end
                            end
                        end
                    end
                    UI.refresh()
                end, self, ...)
            end)
            box.label = name
            box.setting = o[1]
            hint(box, o[2], o[3])
            p.optionBoxes[#p.optionBoxes + 1] = box
        end
    end
    p:SetScript("OnShow", function(self)
        for _, b in ipairs(self.optionBoxes) do
            b:SetChecked(UI.optionChecked(b.setting))
        end
    end)
    return y - UI.PAGE_GAP
end

function UI.createAutoSettings(p)
    local y = optionPage(p, AUTO_OPTIONS)
    -- Thresholds are saved together, unlike the switches above.
    local note = text(p, "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y)
    note:SetPoint("RIGHT", p, "RIGHT", -14, 0)
    note:SetJustifyH("LEFT")
    note:SetText(
        UI.C.dim
            .. L("The smallest profit that sounds a notice is Sound notice from, under Minimum profit on this page.")
            .. "|r"
    )
end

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
    t.codex = true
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

-- The percentage controls all Codex windows. The separate windowScale
-- preference below changes the density of the auction lists only.
local function scaleControl(c)
    local y, caption, info = c.row("UI scale", "")
    local function step(delta)
        local current, mode = UI.displayScalePercent()
        if mode then
            -- Leave automatic mode on the next manual step in the chosen direction.
            local round = delta > 0 and math.floor or math.ceil
            current = round(current / 5 + (delta > 0 and 0.00001 or -0.00001)) * 5
        end
        UI.setUIScale(current + delta)
    end
    local auto = button(c, "Pixel Perfect", 108, function()
        UI.setPixelPerfect(not F.db.settings.pixelPerfect)
    end)
    local down = button(c, "−", 34, function()
        step(-5)
    end)
    local reset = button(c, "100%", 66, function()
        UI.setUIScale(100)
    end)
    local up = button(c, "+", 34, function()
        step(5)
    end)
    up:SetPoint("RIGHT", c, "TOPRIGHT", -16, y)
    reset:SetPoint("RIGHT", up, "LEFT", -4, 0)
    down:SetPoint("RIGHT", reset, "LEFT", -4, 0)
    auto:SetPoint("RIGHT", down, "LEFT", -6, 0)
    for _, b in ipairs({ auto, down, reset, up }) do
        b:SetHeight(28)
    end
    caption:SetPoint("RIGHT", auto, "LEFT", -8, 0)
    info:SetPoint("RIGHT", auto, "LEFT", -8, 0)
    hint(
        auto,
        "Pixel Perfect",
        "Match one UI pixel to one screen pixel when there is room. Click again to restore your previous scale."
    )
    hint(down, "UI scale", "Make Auction Codex windows smaller.")
    hint(reset, "UI scale", "Reset all Auction Codex windows to 100%.")
    hint(up, "UI scale", "Make Auction Codex windows larger.")
    UI.scaleAuto, UI.scaleDown, UI.scaleReset, UI.scaleUp = auto, down, reset, up
    function UI.syncUIScale()
        local limit = UI.uiScaleLimit()
        local current, mode = UI.displayScalePercent()
        UI.theme.variant(auto, mode and "primary" or "normal", true)
        reset:SetText(string.format(mode and "%.1f%%" or "%d%%", current))
        down:SetEnabled(current > 70.001)
        up:SetEnabled(current < limit - 0.001)
        local help = L(mode or (current == limit and limit < 130 and "Maximum size for this screen" or "Reset to 100%"))
        info:SetText(UI.C.dim .. help .. "|r")
    end
end

function UI.createDisplaySettings(p)
    local step = 44
    local appearance = card(p, "Appearance", 1, 0, 5, step)
    local choices = {}
    local function sync()
        for _, fn in ipairs(choices) do
            fn()
        end
    end
    local function choose(label, key, values, width, preview, fallback)
        local y, caption, desc = appearance.row(label, preview and "" or nil)
        local rgb = UI.theme.rgb
        local color = key == "accent"
        local gap = (color and 6 or 2) * choiceScale
        local used, buttons, titles = (#values - 1) * gap, {}, {}
        local translated = not color and F.Locale.current ~= "en"
        local group
        if not color then
            group = CreateFrame("Frame", nil, appearance)
            group:SetPoint("RIGHT", appearance, "TOPRIGHT", -15, y)
            UI.theme.panel(group, rgb.ink, rgb.line)
            group:SetFrameLevel(tonumber((appearance:GetFrameLevel())) or 1)
        end
        -- Size translated segments by their own text before centring the group.
        -- The active language may come from the client rather than the profile.
        for i, pair in ipairs(values) do
            local b = CreateFrame("Button", nil, appearance)
            buttons[i] = b
            pair[3] = pair[3] and pair[3] * choiceScale or width
            if not color then
                local title = text(b, "GameFontHighlightSmall")
                title:SetFontObject(UI.theme.face("CodexPreference", 10, rgb.white))
                title:SetPoint("CENTER", b, "CENTER", 0, 0)
                title:SetWordWrap(false)
                title:SetJustifyH("CENTER")
                title:SetText(L(pair[1]))
                if translated and title.GetUnboundedStringWidth then
                    local need = title:GetUnboundedStringWidth()
                    if need and need > 0 then
                        pair[3] = math.max(44, math.ceil(need) + 14)
                    end
                end
                title:SetWidth(pair[3] - 4)
                titles[i] = title
            end
            used = used + pair[3]
        end
        local paint
        if group then
            group:SetSize(used + 7, 29)
        end
        if color or (not translated and choiceSlot[key]) then
            paint = choiceArt(appearance, key, y, used)
        end
        caption:SetPoint("RIGHT", appearance, "RIGHT", -used - 20, 0)
        if desc then
            desc:SetPoint("RIGHT", appearance, "RIGHT", -used - 20, 0)
            choices[#choices + 1] = function()
                desc:SetText(
                    UI.C.dim .. L("Example") .. ": " .. U.noteMoney(1052340) .. " · " .. U.noteMoney(2600) .. "|r"
                )
            end
        end
        local remaining, swatches = used, {}
        for i, pair in ipairs(values) do
            local span = pair[3]
            remaining = remaining - span
            local b = buttons[i]
            b:SetSize(span, color and span or 22)
            b:SetPoint("RIGHT", appearance, "TOPRIGHT", -(color and 19 or 23) * choiceScale - remaining, y)
            remaining = remaining - gap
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
                UI.theme.applyPreferences()
                if color then
                    UI.refreshSettingPixels()
                end
                F.Engine.emit("inventoryChanged")
                sync()
                UI.refresh()
            end)
        end
        local function redraw()
            local value = F.db.settings[key]
            if value == nil then
                value = fallback or values[1][2]
            end
            local live = not paint or not UI.theme.nativePixels(buttons[1])
            if group then
                group:SetShown(live)
            end
            local selected = 1
            for i, pair in ipairs(values) do
                local active = value == pair[2]
                if active then
                    selected = i
                end
                if color then
                    swatches[i](live, active)
                else
                    local b = buttons[i]
                    b.codexBg:SetShown(live and active)
                    for _, edge in ipairs(b.codexEdge) do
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
    choose(
        "Text size",
        "textSize",
        { { "Small", "small", 51 }, { "Normal", "normal", 63 }, { "Large", "large", 52 } },
        nil,
        nil,
        "normal"
    )
    local compact = cardCheck(appearance, "Compact rows", nil, false, function(box)
        F.db.settings.compactRows = box:GetChecked() and true or false
        UI.refresh()
    end)
    choices[#choices + 1] = function()
        compact:SetChecked(F.db.settings.compactRows or false)
    end
    scaleControl(appearance)
    choices[#choices + 1] = UI.syncUIScale
    appearance = card(p, "Opening", 1, -appearance.contentHeight - cardGap, 2, step)
    -- The auction house tab and the page inside Codex are independent.
    choose(
        "Open the auction house on",
        "startTab",
        { { "Buy", "buy", 41 }, { "Auction Codex", "codex", 104 } },
        nil,
        nil,
        "codex"
    )
    choose("Start in", "openSimple", { { "Expert mode", false, 92 }, { "Simple mode", true, 96 } })
    sync()
    UI.syncAppearance = sync
    optionPage(p, DISPLAY_OPTIONS, 0, 2)
    -- Native controls share the left column below Opening. Expanding them
    -- moves the following sections down, preserving their scroll targets.
    local toggleY = appearance.designTop - appearance.contentHeight - 12
    local moreY, moreHeight = toggleY - 38, 538
    local more = CreateFrame("Frame", nil, p)
    more:SetPoint("TOPLEFT", p, "TOPLEFT", 0, moreY)
    more:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, moreY)
    more:SetHeight(moreHeight)
    more:Hide()
    local toggle = settingLink(p, "Window, language and game options", 250, function()
        local expanded = not more:IsShown()
        more:SetShown(expanded)
        UI.SETTING_HEIGHT.display = expanded and moreHeight - moreY or 620
        local scroll = UI.settingScrolls["settings:display"]
        scroll.layout()
        scroll.to(rawget(scroll, "codexOffset") or 0)
    end)
    toggle:SetPoint("TOPLEFT", p, "TOPLEFT", 0, toggleY)
    UI.moreDisplay = toggle
    UI.gameOptions = more
    optionPage(p, GAME_OPTIONS, -154, 1, more)
    local how = card(more, "How to set a key", 1, -418, 0)
    how:SetHeight(UI.SET_HEAD + 76)
    UI.keyText = text(how, "GameFontHighlightSmall")
    UI.keyText:SetPoint("TOPLEFT", how, "TOPLEFT", 14, -UI.SET_HEAD - 10)
    UI.keyText:SetPoint("TOPRIGHT", how, "TOPRIGHT", -14, -UI.SET_HEAD - 10)
    UI.keyText:SetJustifyH("LEFT")
    UI.keyText:SetSpacing(4)
    UI.keyText:SetText(
        L(
            "Click a button, then press the key (with Shift, Ctrl or Alt if you like). Right-click clears a key; Escape cancels. The same keys are in the game's Key Bindings window under AddOns."
        )
    )
    local y = 0
    -- Window size and language: one card, the buttons at the right end of each row.
    local look = card(more, "Window and language", 1, y, 3)
    appearance = look
    choose(
        "Opening tab",
        "openPage",
        { { "Last", nil }, { "Deals", "deals:all" }, { "Shopping list", "shop" }, { "Selling", "sell:sale" } },
        76
    )
    sync()
    local sizeMid, _, sizeHelp = look.row("Window size", "Auction content only. Smaller fits more rows.")
    local langMid, _, langHelp = look.row("Language", "Reloads the UI, keeps the game language")
    for _, help in ipairs({ sizeHelp, langHelp }) do
        help:SetPoint("RIGHT", look, "RIGHT", -210, 0)
    end
    UI.scaleButtons = {}
    local function syncScale()
        local now = UI.windowScale()
        for _, b in ipairs(UI.scaleButtons) do
            b:SetEnabled(math.abs(b.scale - now) > 0.001)
        end
    end
    for i, scale in ipairs(UI.SCALES) do
        local b = button(look, string.format("%d%%", math.floor(scale * 100 + 0.5)), 60, function(self)
            F.db.settings.windowScale = self.scale
            UI.applyScale()
            syncScale()
            UI.refresh()
        end)
        b.scale = scale
        b:SetPoint("RIGHT", look, "TOPRIGHT", -12 - (#UI.SCALES - i) * 64, sizeMid)
        hint(b, "Window size", "Resize the content inside the auction window. The window itself stays the same size.")
        UI.scaleButtons[i] = b
    end
    syncScale()
    local was = p:GetScript("OnShow")
    p:SetScript("OnShow", function(self)
        if was then
            was(self)
        end
        syncScale()
        sync()
    end)
    local en = button(look, "English", 90, function()
        F.db.settings.language = "en"
        F.Engine.notify("reload")
    end)
    local uk = button(look, "Українська", 90, function()
        F.db.settings.language = "uk"
        F.Engine.notify("reload")
    end)
    uk:SetPoint("RIGHT", look, "TOPRIGHT", -12, langMid)
    en:SetPoint("RIGHT", uk, "LEFT", -4, 0)
    for _, b in ipairs({ en, uk }) do
        hint(
            b,
            "Language (applies after /reload)",
            "Auction Codex's own language. The interface reloads to apply it; the game's language does not change."
        )
    end
end

-- Data: what Auction Codex learned, and the two clean starts (the settings, or everything else).
function UI.createDataSettings(p)
    local options = card(p, "Item tooltips", 1, 0, 2, 43)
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
    option("tooltipPrices", "Auction Codex lines in item tooltips", true)
    option("tooltipShift", "Only while holding Shift", false)
    local adviceY = -options.contentHeight - cardGap
    options = card(p, "Prices and advice", 1, adviceY, 4)
    option("tooltipHeading", "Header line with the faction", true)
    option("tooltipSelling", "Selling: vendor, lowest, median, sales reach", true)
    option("tooltipTimes", "Best and worst time to buy", true)
    option("tooltipRecommendation", "Recommendation", true)
    options = card(p, "Market and stock", 2, 0, 5)
    option("tooltipDemand", "Demand: sales a day, recent sales, Sure", true)
    option("tooltipReferences", "References: community, 14-day median, trend", true)
    option("tooltipChart", "Price history line", true)
    option("tooltipStock", "Yours: what you hold, sold and have on sale", true)
    option("tooltipWarnings", "Warnings: flooded, many sellers, price fell", true)
    local learned = card(p, "What Auction Codex learned", 1, -362, 0)
    learned:Hide()
    UI.learnedButton = settingLink(p, "What Auction Codex learned", 218, function()
        learned:SetShown(not learned:IsShown())
    end)
    UI.learnedButton:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -320)
    learned:SetHeight(UI.SET_HEAD + 228)
    UI.safetyText = text(learned, "GameFontHighlightSmall")
    UI.safetyText:SetPoint("TOPLEFT", learned, "TOPLEFT", 14, -UI.SET_HEAD - 10)
    UI.safetyText:SetPoint("RIGHT", learned, "RIGHT", -14, 0)
    UI.safetyText:SetHeight(210)
    UI.safetyText:SetJustifyH("LEFT")
    UI.safetyText:SetJustifyV("TOP")
    UI.safetyText:SetSpacing(3)

    -- The two clean starts: one card, a row each, the button at the row's right end.
    local resets = card(p, "Ignored items and saved data", 2, -options.contentHeight - cardGap, 3)
    local ignoredMid, ignoredLabel = resets.row("")
    local ignored = CreateFrame("Button", nil, resets)
    ignored:SetPoint("LEFT", resets, "TOPLEFT", 1, ignoredMid)
    ignored:SetPoint("RIGHT", resets, "TOPRIGHT", -182, ignoredMid)
    ignored:SetHeight(37)
    ignored:SetScript("OnClick", function()
        UI.show("shop:hidden")
    end)
    hint(ignored, "Hidden", "Show ignored items")
    UI.ignoredSettings = ignored
    UI.ignoredSellers = button(resets, "Ignored sellers", 156, function()
        UI.showSellers()
    end)
    UI.ignoredSellers:SetPoint("RIGHT", resets, "TOPRIGHT", -12, ignoredMid)
    UI.ignoredSellers:SetHeight(28)
    local function section(title, about, label, onClick)
        local note = title == "All settings" and "Restore the Careful preset" or "Delete prices, sales and journal"
        local mid, name, line = resets.row(title, note)
        name:SetPoint("RIGHT", resets, "RIGHT", -184, 0)
        line:SetPoint("RIGHT", resets, "RIGHT", -184, 0)
        local b = button(resets, label, 119, onClick)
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
        for key, box in pairs(switches) do
            local value = F.db.settings[key]
            if value == nil then
                value = box.defaultValue
            end
            box:SetChecked(value)
        end
        UI.refreshSafety()
    end)
end

-- Settings back to a new profile's (Data.resetSettings), asked first.
function UI.resetSettings()
    if F.db.settings.sniper then
        F.Deals.setSniper(false)
    end
    F.Data.resetSettings(F.db)
    UI.theme.applyPreferences()
    UI.applyUIScale()
    if UI.syncAppearance then
        UI.syncAppearance()
    end
    UI.applyScale()
    UI.loadSettings()
    UI.refreshGeneralSettings()
    F.Engine.notify("saved")
    UI.refresh()
end

function UI.confirmResetSettings()
    if not StaticPopupDialogs or not StaticPopup_Show then
        return
    end
    StaticPopupDialogs.AUCTIONCODEX_RESET_SETTINGS = {
        text = L(
            "Put every Auction Codex setting back as on a new profile?\n\nThresholds, limits and options return to the Careful preset. Your data, language and key bindings stay."
        ),
        button1 = L("Reset"),
        button2 = L("Cancel"),
        OnAccept = UI.resetSettings,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    UI.popup("AUCTIONCODEX_RESET_SETTINGS", true)
end
