-- Auction house tabs share the addon's search queue, confirmation state and posting rules.
local UI = AuctionCodex.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L
local A, D, T = F.AH, F.Deals, F.Trade
local pages = {}
local theme, colors = UI.theme, UI.theme.rgb
local function at(w, x, y)
    w:SetPoint("TOPLEFT", x, -y)
    return w
end
local function panel(parent, x, y, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    at(f, x, y)
    theme.panel(f, colors.panel, colors.line)
    return f
end
local function label(p, x, y, w, s)
    local f = at(S.text(p, "GameFontHighlight"), x, y)
    f:SetSize(w, 22)
    f:SetFontObject(theme.tableFont())
    f:SetText(s or "")
    return f
end
local function textWidth(fs)
    return fs:GetStringWidth() or #fs:GetText() * 7
end
local function button(p, x, y, w, title, fn)
    local b = at(S.button(p, title, w, fn), x, y)
    b:SetHeight(31)
    return b
end
-- Keep a shared right edge for the translated actions and reserve room for the icon.
local function refreshButton(parent, fn)
    local b = button(parent, 0, 15, 84, "Refresh", fn)
    theme.buttonIcon(b, "refresh-cw"):SetSize(13, 13)
    b:SetSize(math.max(84, math.ceil(UI.labelWidth(b)) + 42), 30)
    b:ClearAllPoints()
    b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -19, -15)
    return b
end
local function rule(parent, x, y, w)
    at(theme.rect(parent, "BORDER", 0, colors.line), x, y):SetSize(w, 1)
end
local function field(p, x, y, w, value)
    local e = at(S.editbox(p, w), x, y)
    e:SetHeight(31)
    e:SetText(value or "")
    return e
end
local function page()
    local p = CreateFrame("Frame", nil, UI.win.body)
    p:SetAllPoints()
    return { frame = p, offset = 0 }
end
local function name(v)
    return U.linkName(v.link) or v.name or U.itemInfo(v.id) or tostring(v.id)
end
local function money(v)
    return v and U.money(v) or "-"
end
local function list(p, x, w, cols, click)
    local browse = cols[1][1] == "Price"
    local owned = cols[1][1] == "Item"
    local rowHeight, top = 30.32, browse and 32.8 or 35.2
    local height, inset = browse and 581 or owned and 622 or 656, 55.5
    local t = panel(p.frame, x, inset, w, height)
    p.listFrame = t
    local rows, headings = {}, {}
    -- The Buy and Sell headings end just before their first row hit target.
    local headHeight = owned and top or top - 1
    local header = at(CreateFrame("Frame", nil, t), 4, 0)
    header:SetSize(w - 8, headHeight)
    at(theme.rect(header, "BACKGROUND", 0, colors.head), -3, 1):SetSize(w - 2, headHeight - 1)
    local origin = UI.win.HEAD + inset + headHeight
    local line = theme.rect(header, "BORDER", 0, colors.line)
    local firstEdge = theme.tableRule(line, header, origin, 0, 0, 0)
    local emptyRule
    -- Draw on the heading layer, below the row buttons. Only the artwork
    -- uses the design bounds, so the existing click and scroll areas stay put.
    if browse then
        theme.houseRules(header, t, 299, 133, 1417, 841, true)
    elseif owned then
        theme.houseRules(header, t, 299, 134, 1417, 893, true)
    else
        theme.houseRules(header, t, 437, 133, 1417, 933, true)
        -- Empty auction cell with 4 px table padding and a 70 px inset
        -- either side of one 1.7-em line, plus its collapsed border.
        emptyRule = theme.rect(header, "BORDER", 0, colors.line)
        theme.tableRule(emptyRule, header, origin, (149 + 15 * 1.7) * 787 / 960, 3, 0)
    end
    local function align(c)
        return (c[1] == "Name" or c[1] == "Item" or c[1] == "Seller" or c[1] == "Time left") and "LEFT" or "RIGHT"
    end
    for i, c in ipairs(cols) do
        local h = at(CreateFrame("Button", nil, t), c[2], 0)
        h:SetSize(c[3], top)
        local time = c[1] == "Time left"
        local title = label(h, 12, top / 2 - 11.5, c[3] - 24)
        title:SetFontObject(UI.theme.monoFont())
        title:SetJustifyH(align(c))
        if time then
            UI.tip(h, nil, c[1])
        end
        headings[i] = title
        h:SetScript("OnClick", function()
            p.desc = p.sort == i and not p.desc or false
            p.sort, p.offset = i, 0
            p.refresh()
        end)
    end
    for i = 1, math.floor((height - top) / rowHeight) do
        local r = at(CreateFrame("Button", nil, t), 0, top + (i - 1) * rowHeight)
        r:SetSize(w, rowHeight)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.cells = {}
        for j, c in ipairs(cols) do
            local item = c[1] == "Name" or c[1] == "Item"
            if item then
                r.itemIcon = at(r:CreateTexture(nil, "ARTWORK"), c[2] + 12, 4)
                r.itemIcon:SetSize(22, 22)
                UI.theme.itemRim(r, r.itemIcon)
            end
            local pad = item and 43 or 12
            r.cells[j] = label(r, c[2] + pad, 3.3, c[3] - pad - 12)
            r.cells[j]:SetFontObject(UI.theme.tableFont())
            r.cells[j]:SetJustifyH(align(c))
            r.cells[j]:SetWordWrap(false)
        end
        local bg = UI.theme.rect(r, "BACKGROUND", 0, UI.theme.rgb.panel2)
        r.bg = bg
        bg:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -1, 0)
        r.rule = theme.rect(r, "BORDER", 0, colors.line, 0.55)
        r:SetScript("OnClick", function(self, b)
            click(self.entry, b)
        end)
        rows[i] = r
    end
    t:EnableMouseWheel(true)
    t:SetScript("OnMouseWheel", function(_, d)
        p.offset = p.offset - d * 3
        p.refresh()
        if d < 0 and p.more and p.offset >= math.max(0, p.resultCount - #rows) then
            p.more()
        end
    end)
    local visible, sorted, column, descending
    return function(data, chosen)
        for i, c in ipairs(cols) do
            local arrow = i == p.sort
                    and (" " .. theme.iconText(p.desc and "descending" or "ascending", 8, colors.muted))
                or ""
            local caption = c[1] == "Time left" and UI.theme.iconText("clock", 11, UI.theme.rgb.muted)
                or theme.caps(L(c[1]))
            headings[i]:SetText(caption .. arrow)
        end
        -- Buy replaces the array on each search, page or changed quote.
        -- Selection, quantity edits and scrolling leave its sort keys intact.
        if p.sort and (data ~= sorted or p.sort ~= column or p.desc ~= descending) then
            table.sort(data, function(a, b)
                local x, y = a.values[p.sort], b.values[p.sort]
                if x == y then
                    return a.title < b.title
                end
                if p.desc then
                    return y < x
                end
                return x < y
            end)
            if browse then
                sorted, column, descending = data, p.sort, p.desc
            end
        end
        p.offset = math.max(0, math.min(p.offset, #data - #rows))
        local count = math.min(#rows, #data)
        if count ~= visible then
            -- The 28 px item with 4 px padding above and below and a 1 px
            -- line repeats every 37 design pixels. Keep the buttons in place.
            local edge = firstEdge
            for i = 1, count do
                local row = rows[i]
                row.bg:SetPoint("TOPLEFT", header, "BOTTOMLEFT", -3, -edge)
                local style = i % 2 == 0 and 2 or (i == count and 3 or 1)
                edge = theme.tableRule(row.rule, header, origin, i * 37 * 787 / 960, style, 0)
            end
            visible = count
        end
        for i, r in ipairs(rows) do
            local v = data[p.offset + i]
            r.entry = v
            r:SetShown(v ~= nil)
            if v then
                if rawget(r, "itemIcon") then
                    r.itemIcon:SetTexture(S.icon(v.id))
                end
                local selected = v == chosen or v.selected
                r.bg:SetShown(i % 2 == 0 or selected)
                r.bg:SetAlpha(selected and 0.65 or 0.4)
                for j, cell in ipairs(r.cells) do
                    cell:SetText(v[j])
                end
            end
        end
    end,
        emptyRule
end

-- One open path at a time. A branch can narrow the same query twice, e.g.
-- Armor > Cloth > Chest, without pushing the last category out of the panel.
local function browseCategories(p)
    local groups = UI.browseCategories()
    local left = panel(p.frame, 19, 12, 214, 684)
    theme.houseRules(left, left, 23, 81, 285, 915, false)
    label(left, 14, 4.5, 187, theme.caps(L("Categories"))):SetFontObject(theme.tracked("CodexGroup", 9, colors.dim))
    local wash = left:CreateTexture(nil, "BACKGROUND", nil, 1)
    wash:SetTexture(theme.PATH .. "fade")
    wash:SetVertexColor(unpack(colors.accentSoft))
    local stripe = theme.rect(left, "ARTWORK", 0, colors.blue)
    stripe:SetPoint("LEFT", wash, "LEFT")
    stripe:SetSize(2.46, 19.67)
    local opened, expanded, selected
    function p.suspendCategories()
        local group, child, row = opened, expanded, selected
        opened, expanded, selected = nil, nil, nil
        return function()
            opened, expanded, selected = group, child, row
        end
    end
    local function choose(group, child, leaf)
        local entry = leaf or child or group
        if entry and entry == selected and not p.stars then
            if entry.children and #entry.children > 0 then
                if child then
                    expanded = expanded ~= child and child or nil
                else
                    opened, expanded = opened ~= group and group or nil, nil
                end
                p.layoutCategories()
            end
            return
        end
        opened, expanded, selected = group, child, entry
        p.beforeLookup = nil
        p.stars = false
        p.spec.class = group and group.class
        p.spec.sub = entry and entry.sub
        p.newSearch()
    end
    local function make(group, child, leaf)
        local node = leaf or child or group
        local b = CreateFrame("Button", nil, left)
        local x = leaf and 54 or child and 46 or group and 32 or 14
        local width = (child and 205 or 173) - x
        local caption = label(b, x, 0, width, node and node.title or L("All"))
        caption:SetWordWrap(child ~= nil)
        if leaf then
            caption:SetFontObject(theme.text("CodexBrowseDetail", 11, colors.soft))
        end
        local row = { button = b, caption = caption, node = node, width = width }
        if group and not child then
            row.count = label(b, 173, 0, 30)
            row.count:SetJustifyH("RIGHT")
            row.count:SetFontObject(theme.text("CodexCategoryCount", 10, colors.dim))
        end
        if node and node.children and #node.children > 0 then
            row.arrow = b:CreateTexture(nil, "ARTWORK")
            row.arrow:SetSize(13, 13)
            row.arrow:SetPoint("LEFT", b, "LEFT", x - 21, 0)
            row.arrow:SetVertexColor(unpack(colors.muted))
        end
        theme.rect(b, "HIGHLIGHT", 0, colors.white, 0.045):SetAllPoints()
        b:SetScript("OnClick", function()
            choose(group, child, leaf)
        end)
        return row
    end
    local rows, all = {}, make()
    for i, group in ipairs(groups) do
        rows[i] = make(group)
    end
    function p.layoutCategories()
        local order, extra = {}, 0
        local function collect(row, group)
            order[#order + 1] = row
            local node, caption = row.node, row.caption
            row.extra = 0
            if group then
                local measure = caption.GetUnboundedStringWidth or caption.GetStringWidth
                if (tonumber((measure(caption))) or 0) > row.width then
                    row.extra, extra = 15, extra + 15
                end
            end
            if not row.arrow then
                return
            end
            local show = node == opened or node == expanded
            theme.asset(row.arrow, show and "icon-chevron-down" or "icon-chevron-right")
            if show then
                if not row.children then
                    row.children = {}
                    for i, entry in ipairs(node.children) do
                        row.children[i] = group and make(group, node, entry) or make(node, entry)
                    end
                end
                for _, sub in ipairs(row.children) do
                    collect(sub, group or node)
                end
            end
        end
        -- Rows are siblings to share the highlight and align to a single grid.
        for _, row in ipairs(rows) do
            collect(row)
        end
        order[#order + 1] = all
        local step = math.min(29.51, (650 - extra) / #order)
        local y = 29
        wash:Hide()
        stripe:Hide()
        for _, row in ipairs(p.visibleCategories or {}) do
            row.button:Hide()
        end
        p.visibleCategories = order
        for _, row in ipairs(order) do
            local h = step + (row.extra or 0)
            local current = not p.stars and row.node == selected
            local c = current and colors.word or (row.count or row == all) and colors.white or colors.soft
            row.button:SetSize(214, h)
            row.button:ClearAllPoints()
            at(row.button, 0, y)
            row.button:Show()
            row.caption:SetHeight(h - 1)
            row.caption:SetTextColor(unpack(c))
            if row.count then
                row.count:SetHeight(h - 1)
            end
            if current then
                wash:SetSize(212, h)
                wash:ClearAllPoints()
                at(wash, 1, y)
                wash:Show()
                stripe:Show()
            end
            y = y + h
        end
    end
    function p.updateCounts(data)
        local totals = {}
        for _, entry in pairs(data) do
            local ok, class = pcall(A.browseClass, entry.id)
            if ok and U.finite(class) then
                if class == 11 then
                    class = 1
                end -- Quivers and ammo pouches belong to Containers.
                totals[class] = (totals[class] or 0) + 1
            end
        end
        for i, group in ipairs(groups) do
            rows[i].count:SetText(totals[group.class] or "")
        end
        p.layoutCategories()
    end
end
local function ownedCategories(p, title, all)
    local step = 27.87
    local left = panel(p.frame, 19, 12, 214, 666)
    theme.houseRules(left, left, 23, 81, 285, 893, false)
    label(left, 14, 4.5, 187, theme.caps(L(title))):SetFontObject(theme.tracked("CodexGroup", 9, colors.dim))
    local active = left:CreateTexture(nil, "BACKGROUND", nil, 1)
    active:SetTexture(theme.PATH .. "fade")
    active:SetVertexColor(unpack(colors.accentSoft))
    active:SetSize(212, step)
    local stripe = theme.rect(left, "ARTWORK", 0, colors.blue)
    stripe:SetPoint("LEFT", active, "LEFT")
    stripe:SetSize(2.46, 19.67)
    local function choose(class)
        p.class, p.offset = class, 0
        p.refresh()
    end
    local categoriesByIndex = {}
    function p.updateCounts(data)
        local totals = {}
        for _, entry in pairs(data) do
            local class = select(12, U.itemInfo(entry.id))
            if class then
                totals[class] = (totals[class] or 0) + 1
            end
        end
        local y = 29
        active:Hide()
        stripe:Hide()
        for _, row in ipairs(categoriesByIndex) do
            local class = row.class
            local visible = not class or totals[class] or p.class == class
            row.button:SetShown(visible and true or false)
            if visible then
                row.button:ClearAllPoints()
                at(row.button, 0, y)
                if class == p.class and not p.stars then
                    active:ClearAllPoints()
                    at(active, 1, y)
                    active:Show()
                    stripe:Show()
                end
                row.label:SetText(class and totals[class] or not class and #data or "")
                y = y + step
            end
        end
    end
    local function category(caption, class)
        local b = CreateFrame("Button", nil, left)
        b:SetSize(214, step)
        label(b, class and 29 or 14, step / 2 - 11.5, 156, L(caption))
        local count = label(b, 173, step / 2 - 11.5, 28)
        count:SetJustifyH("RIGHT")
        count:SetFontObject(theme.text("CodexCategoryCount", 10, colors.dim))
        categoriesByIndex[#categoriesByIndex + 1] = { label = count, button = b, class = class }
        b:SetScript("OnClick", function()
            choose(class)
        end)
    end
    category(all)
    for _, c in ipairs({
        { "Weapons", 2 },
        { "Armor", 4 },
        { "Containers", 1 },
        { "Consumables", 0 },
        { "Trade Goods", 7 },
        { "Ammo", 6 },
        { "Recipes", 9 },
        { "Quest Items", 12 },
        { "Miscellaneous", 15 },
    }) do
        category(c[1], c[2])
    end
end
-- Build once. Edits stay in the flyout until Apply, so closing it cannot
-- leave the visible rows out of sync with the next server query.
local function browseFilters(p)
    local box = panel(p.frame, 815, 53, 346, 441)
    box:SetFrameStrata("DIALOG")
    box:EnableMouse(true)
    box:Hide()
    local function heading(title, top)
        label(box, 16, top, 314, theme.caps(L(title))):SetFontObject(
            theme.strong("CodexBrowseSection", 11, colors.word)
        )
    end
    local function number(title, x, top, w, limit)
        label(box, x, top, w, L(title))
        local input = field(box, x, top + 24, w)
        input:SetNumeric(true)
        input:SetMaxLetters(limit)
        return input
    end
    local function option(title, x, y, w, c)
        local b = at(CreateFrame("CheckButton", nil, box), x, y)
        b:SetSize(w, 27)
        local square = at(CreateFrame("Frame", nil, b), 2, 5)
        square:SetSize(17, 17)
        local fill = theme.surface(square, colors.panel2, colors.hair)
        local tick = square:CreateTexture(nil, "OVERLAY")
        tick:SetSize(13, 13)
        tick:SetPoint("CENTER")
        theme.asset(tick, "icon-check")
        local text = label(b, 28, 2, w - 29, L(title))
        text:SetTextColor(unpack(c or colors.white))
        theme.rect(b, "HIGHLIGHT", 0, colors.white, 0.05):SetAllPoints()
        function b:set(on)
            self:SetChecked(on)
            local tone = on and colors.blueA or colors.panel2
            fill:SetColorTexture(tone[1], tone[2], tone[3], 1)
            tick:SetShown(on)
        end
        b:SetScript("OnClick", function(self)
            self:set(self:GetChecked() and true or false)
            if self.changed then
                self.changed()
            end
        end)
        return b
    end
    heading("Level Range", 9)
    local low = number("Minimum level", 16, 33, 150, 3)
    local high = number("Maximum level", 180, 33, 150, 3)
    local uncollected = option("Uncollected Only", 16, 99, 314)
    local usable = option("Usable Only", 16, 127, 314)
    rule(box, 16, 163, 314)
    heading("Rarity", 171)
    local choices, syncing = {}, false
    local names = { "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }
    local tints = {
        { 0.62, 0.62, 0.62 },
        { 1, 1, 1 },
        { 0.12, 1, 0 },
        { 0.26, 0.6, 1 },
        { 0.75, 0.45, 1 },
        { 1, 0.5, 0 },
    }
    for i, title in ipairs(names) do
        choices[i] = option(title, i <= 3 and 16 or 180, 198 + ((i - 1) % 3) * 28, 150, tints[i])
    end
    rule(box, 16, 290, 314)
    label(box, 16, 303, 214, L("Minimum quality"))
    local quality = field(box, 238, 299, 92)
    quality:SetNumeric(true)
    quality:SetMaxLetters(1)
    label(box, 16, 342, 214, L("Minimum available"))
    local minimum = field(box, 238, 338, 92)
    minimum:SetNumeric(true)
    minimum:SetMaxLetters(9)
    local warning = label(box, 16, 367, 314)
    warning:SetTextColor(unpack(colors.red))
    warning:SetHeight(36)
    warning:SetWordWrap(true)
    -- The original numeric shortcut selects a contiguous range. A custom
    -- selection (e.g. Common and Epic) clears that shortcut, not the checks.
    local function syncQuality()
        local floor, gap = nil, false
        for i, choice in ipairs(choices) do
            if choice:GetChecked() then
                floor = floor or i - 1
            elseif floor then
                gap = true
            end
        end
        syncing = true
        quality:SetText(not gap and floor and floor > 0 and tostring(floor) or "")
        syncing = false
    end
    for _, choice in ipairs(choices) do
        choice.changed = syncQuality
    end
    quality:SetScript("OnTextChanged", function(self)
        if syncing then
            return
        end
        local floor = tonumber(self:GetText()) or 0
        if floor > 5 then
            self:SetText("5")
            return
        end
        for i, choice in ipairs(choices) do
            choice:set(i - 1 >= floor)
        end
    end)
    local function showValues()
        local spec = p.spec
        low:SetText(tostring(spec.minLevel or ""))
        high:SetText(tostring(spec.maxLevel or ""))
        minimum:SetText(tostring(p.minimum or ""))
        uncollected:set(spec.uncollected or false)
        usable:set(spec.usable or false)
        for i, choice in ipairs(choices) do
            choice:set(not spec.rarities or spec.rarities[i - 1] or false)
        end
        syncQuality()
    end
    local filter = button(p.frame, 998, 12, 88, "Filter", function()
        if box:IsShown() then
            box:Hide()
            return
        end
        warning:SetText("")
        showValues()
        box:Show()
    end)
    filter:SetSize(88, 33)
    theme.searchControl(filter, "filter")
    theme.buttonIcon(filter, "filter")
    local indicator = theme.rect(filter, "OVERLAY", 1, colors.blue)
    indicator:SetSize(66, 2)
    indicator:SetPoint("BOTTOM", filter, "BOTTOM")
    indicator:Hide()
    function p.updateFilterIndicator()
        local spec = p.spec
        indicator:SetShown(
            not not (spec.minLevel or spec.maxLevel or p.minimum or spec.rarities or spec.usable or spec.uncollected)
        )
    end
    local function apply(reset)
        local spec = { class = p.spec.class, sub = p.spec.sub }
        if not reset then
            local function bound(edit)
                local n = tonumber(edit:GetText())
                if n and n > 0 then
                    return math.floor(n)
                end
            end
            spec.minLevel, spec.maxLevel = bound(low), bound(high)
            if spec.minLevel and spec.maxLevel and spec.minLevel > spec.maxLevel then
                warning:SetText(L("Minimum level exceeds maximum level"))
                return
            end
            spec.usable, spec.uncollected = usable:GetChecked(), uncollected:GetChecked()
            local selected, count = {}, 0
            for i, choice in ipairs(choices) do
                if choice:GetChecked() then
                    selected[i - 1], count = true, count + 1
                end
            end
            if count < #choices then
                spec.rarities = selected
            end
            p.minimum = bound(minimum)
        else
            p.minimum = nil
        end
        p.spec, p.beforeLookup = spec, nil
        p.updateFilterIndicator()
        box:Hide()
        p.newSearch()
    end
    button(box, 16, 401, 116, "Reset", function()
        apply(true)
    end)
    local submit = button(box, 142, 401, 188, "Apply", function()
        apply(false)
    end)
    theme.variant(submit, "primary", true)
    for _, edit in ipairs({ low, high, quality, minimum }) do
        edit:SetScript("OnEnterPressed", function()
            apply(false)
        end)
        edit:SetScript("OnEscapePressed", function()
            box:Hide()
        end)
    end
    box:SetScript("OnHide", function()
        for _, edit in ipairs({ low, high, quality, minimum }) do
            edit:ClearFocus()
        end
    end)
    return box
end

local function buy()
    local p = page()
    p.spec = {}
    browseCategories(p)
    local saved = F.db.settings
    saved.favorites = saved.favorites or {}
    local fav = saved.favorites
    local q = field(p.frame, 292, 11, 695)
    q:SetHeight(35)
    theme.searchControl(q, "query")
    local ghost = label(q, 6, 6.5, 230, L("Search"))
    ghost:SetFontObject(theme.text("CodexSearchHint", 12, colors.dim))
    q.ghost = ghost
    q:SetScript("OnTextChanged", function(self)
        ghost:SetShown((self:GetText() or "") == "" and not self.codexField.typing)
        p.request = nil
    end)
    local linking = IsShiftKeyDown and (ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink)
    local hint = label(
        p.frame,
        480,
        702,
        681,
        L(
            linking and "Right click items to favorite them · Shift click a row to link it"
                or "Right click items to favorite them"
        )
    )
    hint:SetFontObject(theme.text("CodexBrowseHint", 11, colors.dim))
    hint:SetJustifyH("RIGHT")
    local footer = panel(p.frame, 245, 645, 916, 51)
    theme.houseRules(footer, footer, 299, 853, 1417, 915, false)
    local info = label(footer, 12, 15, 565)
    info:SetFontObject(UI.theme.bodyFont())
    local summary = CreateFrame("Frame", nil, footer)
    summary:SetAllPoints()
    local itemIcon = at(summary:CreateTexture(nil, "ARTWORK"), 12, 10)
    itemIcon:SetSize(31, 31)
    theme.itemRim(summary, itemIcon)
    local itemName = label(summary, 54, 14, 225)
    itemName:SetWordWrap(false)
    local function caption(x, width, title)
        local text = label(summary, x, 14, width, theme.caps(L(title)))
        text:SetFontObject(theme.tracked("CodexBuyCaption", 9, colors.muted))
        text:SetJustifyH("RIGHT")
        return text
    end
    local amount = caption(282, 83, "Quantity")
    local qty = field(p.frame, 621, 655, 74, "1")
    qty:SetJustifyH("RIGHT")
    qty:SetNumeric(true)
    qty:SetMaxLetters(9)
    caption(455, 59, "Total")
    local priceBox = at(CreateFrame("Frame", nil, summary), 525, 10)
    priceBox:SetSize(133, 31)
    theme.panel(priceBox, colors.ink, colors.line)
    local total = label(priceBox, 4, 4, 125)
    total:SetJustifyH("CENTER")
    total:SetWordWrap(false)
    local data, chosen, ready, pending = {}, nil, nil, nil
    p.stars = next(fav) ~= nil
    local favoriteIcon, favoriteBorder
    local function clear()
        p.inspecting = nil
        if chosen and T.op and T.op.key == chosen.key and (T.op.state == "quoted" or T.op.state == "quote") then
            T.cancel()
        end
        if pending and F.Shopping.orderEntry(pending.key) == pending.order then
            F.Shopping.orders[pending.key] = pending.old
        end
        chosen, ready, pending = nil, nil, nil
    end
    local draw = list(
        p,
        245,
        916,
        { { "Price", 0, 164 }, { "Name", 164, 590 }, { "Available", 754, 162 } },
        function(v, b)
            if v.version then
                if b == "LeftButton" then
                    p.inspect(v)
                end
                return
            end
            if linking and IsShiftKeyDown() then
                local link = v.link or select(2, U.itemInfo(v.id))
                if v.key:sub(1, 2) == "g:" and U.key("gear", v.id, U.linkName(link)) ~= v.key then
                    return
                end
                if link and F.Compat.insertLink(link) then
                    return
                end
            end
            if b == "RightButton" then
                if v.favorite then
                    fav[v.favorite] = nil
                else
                    fav[v.key] = true
                end
                p.search()
                return
            end
            clear()
            qty:SetText("1")
            chosen = v
            itemIcon:SetTexture(S.icon(v.id))
            itemName:SetText(v.title)
            local quality = select(3, U.itemInfo(v.link or v.id))
            if not U.finite(quality) then
                quality = select(3, U.itemInfo(v.id))
            end
            local color = U.finite(quality) and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
            if color then
                itemName:SetTextColor(color.r, color.g, color.b)
            else
                itemName:SetTextColor(unpack(colors.white))
            end
            p.refresh()
        end
    )
    p.sort = 1
    local action = button(p.frame, 915, 655, 234, "Buy", function()
        if not chosen then
            return
        end
        local v, n = chosen, tonumber(qty:GetText())
        if not n or n < 1 or n % 1 ~= 0 or n > v.count then
            F.Engine.notify("values")
            return
        end
        if ready and ready == D.get(v.key) and n == ready.qty then
            UI.buyDeal(v.key)
        else
            if T.op then
                return
            end
            local old = F.Shopping.orderEntry(v.key)
            if not F.Shopping.order(v.key, v.price, n, v.title) then
                return
            end
            local order = F.Shopping.orderEntry(v.key)
            pending = { key = v.key, order = order, old = old }
            local function checked(d)
                if not pending or pending.order ~= order then
                    return
                end
                pending = nil
                if F.Shopping.orderEntry(v.key) == order then
                    F.Shopping.orders[v.key] = old
                end
                if chosen == v then
                    ready = d and d.qty == n and d.cost <= v.price * n and d or nil
                    if not ready then
                        info:SetText(L("Check price"))
                    end
                    p.refresh()
                end
            end
            if not D.verify(v.key, checked) then
                checked()
            end
        end
    end)
    action:SetHeight(33)
    theme.variant(action, "primary", true)
    local filters
    local function currentQuery(request)
        return request
            and request.text == (q:GetText() or "")
            and request.scope == F.Engine.scope()
            and request.serial == A.browseSerial
            and p.frame:IsShown()
            and UI.win.frame:IsShown()
    end
    local function send(r)
        r.queued = nil
        local previous = p.sent
        if A.playerBrowse(r.text, p.spec) then
            r.serial, r.at = A.browseSerial, F.Engine.clock()
            if previous and r.at - previous.at <= F.Shopping.LOOKUP_TIMEOUT then
                r.replaced = previous.text
                r.replacedSpec = previous.spec
            end
            p.sent = { text = r.text, at = r.at, spec = A.browseSpec(p.spec) }
        else
            p.request = nil
            p.failure = L("Filters unavailable")
        end
    end
    local function expired(r)
        local since = r.at or r.wantMore
        return since and F.Engine.clock() - since > F.Shopping.LOOKUP_TIMEOUT
    end
    local function updateRequest()
        local r = p.request
        if not r then
            return
        end
        if not currentQuery(r) then
            p.request = nil
        elseif expired(r) then
            p.request = nil
            p.failure = L("The auction house is busy. Try again in a moment.")
        elseif r.queued and not chosen and not F.Shopping.lookup and T.wayReady() and T.wayFree() then
            send(r)
        end
    end
    function p.refresh()
        updateRequest()
        if
            p.live
            and p.live.waitingAt
            and next(p.live.waiting)
            and F.Engine.clock() - p.live.waitingAt > F.Shopping.LOOKUP_TIMEOUT
        then
            p.live.waiting, p.live.unavailable = {}, true
        end
        if p.live and p.live.redraw then
            p.live.redraw = nil
            p.search(false, true, true)
            return
        end
        favoriteIcon:SetVertexColor(unpack(p.stars and colors.amber or colors.muted))
        if favoriteBorder then
            favoriteBorder(p.stars)
        end
        draw(data, chosen)
        local d = chosen and D.get(chosen.key)
        local n = tonumber(qty:GetText())
        local valid = chosen and n and n >= 1 and n % 1 == 0 and n <= chosen.count
        local ok = ready and d == ready and n == d.qty
        local commodity = chosen and chosen.key:sub(1, 2) == "c:" or false
        local op = T.op
        local other = op and chosen and op.key ~= chosen.key
        summary:SetShown(chosen ~= nil)
        info:SetShown(not chosen)
        qty:SetShown(commodity)
        amount:SetShown(commodity)
        itemName:SetWidth(commodity and 225 or 390)
        action:SetShown(chosen ~= nil)
        action:SetText(ok and not other and UI.buyState(d) or L("Check price"))
        action:SetEnabled(not pending and not other and valid and (not ok or select(2, UI.buyState(d))) or false)
        if chosen then
            -- The server may quote less than the verified ceiling. The total
            -- and the confirmation button must describe the same purchase.
            local quoted = ok and op and not other and op.state == "quoted" and op.qty == n
            local cost = quoted and op.cost or ok and d.cost or valid and chosen.price * n
            total:SetText(money(cost))
            return
        end
        if p.inspecting then
            info:SetText(L("Loading item data…"))
            return
        end
        if #data == 0 or (not chosen and p.failure) then
            local waiting = p.request and not p.live or p.live and next(p.live.waiting)
            -- Local filters (especially favorites and quantity) can hide an
            -- entire server page. No scrollbar is available in an empty list.
            if not waiting and #data == 0 and p.request and p.live == p.request and (not p.stars or next(fav)) then
                p.more(true)
                waiting = p.request and (p.request.at or p.request.wantMore)
            end
            info:SetText(
                waiting and (L("Search") .. "…")
                    or p.failure
                    or p.live and p.live.unavailable and L("Item data unavailable. Try searching again.")
                    or p.empty
                    or ""
            )
            return
        end
        info:SetText(
            UI.C.dim .. L(p.stars and "Favorites · select an item to buy it" or "Select an item to buy") .. "|r"
        )
    end
    function p.search(online, append, reply)
        if not reply then
            clear()
        end
        if p.request then
            p.request.wantMore = nil
        end
        data = {}
        local last = F.Scan.last
        local groups = last and last.scope == F.Engine.scope() and last.groups or {}
        local live = p.live
        if currentQuery(live) then
            groups = live.groups
        else
            p.live = nil
        end
        local query = U.fold(q:GetText())
        local unknown, kept = false, false
        -- Gear saved by name can acquire a numbered key at the next login.
        -- Only expose an unresolved group for inspection, never for purchase.
        local byKey, gear = {}, {}
        for key, active in pairs(fav) do
            if active and type(key) == "string" then
                byKey[U.currentKey(key)] = key
                local id = key:match("^g:(%d+):")
                if id then
                    gear[tonumber(id)] = true
                end
            end
        end
        local function add(k, g, price, count)
            local favorite = byKey[k]
            if p.stars and not favorite and not (g.version and gear[g.id]) then
                return
            end
            if not price or not count or count < (p.minimum or 1) then
                return
            end
            local match = A.matchesBrowse(g.id, p.spec, p.live ~= nil)
            if match == nil then
                unknown = true
            end
            if not match then
                return
            end
            -- A page can arrive during price verification. Its callback owns
            -- this exact row object. Never carry a quote over to a new price.
            if chosen and k == chosen.key and price == chosen.price and count >= (tonumber(qty:GetText()) or 1) then
                chosen.count, chosen[3], chosen.values[3] = count, count, count
                data[#data + 1] = chosen
                kept = true
                return
            end
            local title = name(g)
            if g.version then
                title = title .. " · " .. L("View variants")
            end
            if not p.live and query ~= "" and not string.find(U.fold(title), query, 1, true) then
                return
            end
            data[#data + 1] = {
                money(price),
                title .. (favorite and ("    " .. theme.iconText("favorite", 10, colors.coin)) or ""),
                count,
                id = g.id,
                link = g.link,
                version = g.version,
                favorite = favorite,
                key = k,
                title = title,
                price = price,
                count = count,
                values = { price, title, count },
            }
        end
        p.updateCounts(groups)
        for k, g in pairs(groups) do
            local count, price = 0, nil
            for _, r in ipairs(g.rows or {}) do
                if r.unit and r.qty and (not price or r.unit <= price) then
                    if price ~= r.unit then
                        count = 0
                    end
                    count, price = count + r.qty, r.unit
                end
            end
            add(k, g, price, count)
        end
        for _, d in ipairs(D.list) do
            if not p.live and not groups[d.key] and d.qty > 0 then
                add(d.key, d, math.ceil(d.cost / d.qty), d.qty)
            end
        end
        if chosen and not kept then
            clear()
        end
        if online and A.canBrowse() and (not p.spec.rarities or next(p.spec.rarities)) then
            p.request = {
                text = q:GetText() or "",
                scope = F.Engine.scope(),
                serial = A.browseSerial,
                at = F.Engine.clock(),
                queued = true,
            }
            if not F.Shopping.lookup and T.wayFree() then
                send(p.request)
            end
        end
        p.resultCount = #data
        if not append then
            p.offset = 0
        end
        if unknown then
            p.empty = L("Filters unavailable")
        elseif
            p.live
            or p.spec.sub
            or p.spec.rarities
            or p.minimum
            or p.spec.minLevel
            or p.spec.maxLevel
            or p.spec.usable
            or p.spec.uncollected
            or query ~= ""
        then
            p.empty = L("No items found")
        else
            p.empty = L("No results") .. "  ·  " .. L("Full scan")
        end
        p.refresh()
    end
    function p.newSearch()
        if filters then
            filters:Hide()
        end
        p.request, p.live, p.failure = nil, nil, nil
        p.search(true)
    end
    function p.more(automatic)
        local r = p.request
        if not currentQuery(r) or r ~= p.live or r.at or chosen or pending or p.inspecting then
            return
        end
        if A.browseFull() then
            p.request = nil
            return
        end
        if automatic then
            r.wantMore = r.wantMore or F.Engine.clock()
        end
        if not F.Shopping.lookup and (not automatic or T.wayReady()) and T.wayFree() then
            r.at, r.wantMore = F.Engine.clock(), nil
            if not pcall(A.browseMore) then
                p.failed()
            end
        end
    end
    function p.failed()
        local r = p.request
        if currentQuery(r) and r.at and not r.queued then
            p.request, p.sent = nil, nil
            p.failure = L("The auction house is busy. Try again in a moment.")
            p.refresh()
        end
    end
    local function collect(groups, key, id, link, title, unit, count, version)
        local g = groups[key]
        if not g then
            -- A previous scan can supply the original case and link for a
            -- learned ending. Its prices and quantities stay out of this page.
            local last = F.Scan.last
            local known = not link and last and last.scope == F.Engine.scope() and last.groups and last.groups[key]
            if known and U.linkName(known.link) then
                link = known.link
            end
            g = { id = id, link = link, name = title, version = version, rows = {} }
            groups[key] = g
        end
        g.rows[#g.rows + 1] = { unit = unit, qty = count }
    end
    local function receive(live, row)
        if not A.matchesBrowse(row.id, p.spec, true, row.itemKey) then
            return
        end
        local key, link, title = A.browseIdentity(row)
        if key then
            collect(live.groups, key, row.id, link, title, row.minPrice, row.qty)
        elseif title and row.itemKey then
            local k = row.itemKey
            local index = "version:" .. row.id .. ":" .. (k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0)
            collect(live.groups, index, row.id, nil, title, row.minPrice, row.qty, k)
        else
            if not next(live.waiting) then
                live.waitingAt = F.Engine.clock()
            end
            local rows = live.waiting[row.id] or {}
            live.waiting[row.id] = rows
            rows[#rows + 1] = row
        end
    end
    function p.itemReady(id, ok)
        local live = p.live
        local waiting = live and live.waiting[id]
        if not waiting or not currentQuery(live) then
            return
        end
        live.waiting[id] = nil
        if ok then
            for _, row in ipairs(waiting) do
                receive(live, row)
            end
        else
            live.unavailable = true
        end
        -- Coalesce item loads until the next regular refresh.
        live.redraw = true
    end
    function p.inspect(v)
        local live = p.live
        if not currentQuery(live) or p.inspecting or T.op then
            return
        end
        clear()
        p.inspecting, p.failure = v, nil
        local function inspected(_, rows, complete)
            if p.inspecting ~= v then
                return
            end
            p.inspecting = nil
            if live ~= p.live or not currentQuery(live) then
                return
            end
            local found = false
            for _, lot in ipairs(complete and rows or {}) do
                local title = U.linkName(lot.link)
                if
                    title
                    and title ~= ""
                    and tonumber(lot.link:match("|Hitem:(%d+)")) == v.id
                    and A.matchesVariant(lot.link, p.spec)
                then
                    local key = A.keyFor(v.id, lot.link)
                    if key then
                        collect(live.groups, key, v.id, lot.link, title, lot.unit, lot.qty)
                        found = true
                    end
                end
            end
            if found then
                live.groups[v.key] = nil
                p.search(false, true, true)
            else
                p.failure = L("No available variants. Try searching again.")
                p.refresh()
            end
        end
        if not D.inspectVersion(v.version, inspected, p.spec) then
            inspected()
        end
        p.refresh()
    end
    -- UPDATED has no request ID. When two name queries overlap, leave the
    -- current request open if every identifiable result belongs exclusively
    -- to the displaced query. Preserve server matching for unknown names.
    local function displaced(r, rows)
        if A.displacedBrowse(rows, r.replacedSpec, p.spec) then
            return true
        end
        if not r.replaced or r.text == "" or #rows == 0 then
            return false
        end
        local before, now = U.fold(r.replaced), U.fold(r.text)
        if before == now then
            return false
        end
        for _, row in ipairs(rows) do
            local key, _, title = A.browseIdentity(row)
            if not key then
                return false
            end
            local value = U.fold(title or U.itemInfo(row.id))
            if value == "" or value:find(now, 1, true) or not value:find(before, 1, true) then
                return false
            end
        end
        return true
    end
    -- Keep browse results separate from the scan. A purchase always checks
    -- the exact item and quantity again through the trade module.
    function p.browse(rows, first)
        local r = p.request
        if not currentQuery(r) or r.queued then
            return
        end
        if expired(r) then
            p.failed()
            return
        end
        if first then
            if displaced(r, rows) then
                return
            end
            p.sent, r.replaced, r.replacedSpec, r.unavailable = nil, nil, nil, nil
            r.groups, r.waiting, p.inspecting = {}, {}, nil
            p.live = r
        end
        if not p.live then
            return
        end
        -- A complete UPDATED page must grow. An empty ADDED event is not
        -- progress either. Avoid issuing an unbounded chain on a stuck page.
        local received = first and #rows or (r.received or 0) + #rows
        local stalled = r.received and received <= r.received and r.at
        r.at, r.wantMore, r.received = nil, nil, received
        for _, row in ipairs(rows) do
            receive(r, row)
        end
        if A.browseFull() then
            p.request = nil
        elseif stalled then
            p.request = nil
            p.failure = L("The auction house is busy. Try again in a moment.")
        end
        p.search(false, not first, true)
    end
    local favorites = button(p.frame, 245, 12, 33, "", function()
        filters:Hide()
        p.stars = not p.stars
        p.search()
    end)
    favorites:SetSize(33, 33)
    favoriteBorder = theme.searchControl(favorites, "star")
    favoriteIcon = favorites:CreateTexture(nil, "OVERLAY")
    theme.asset(favoriteIcon, "favorite")
    favoriteIcon:SetSize(16, 16)
    favoriteIcon:SetPoint("CENTER")
    UI.tip(favorites, nil, "Favorites")
    local search = button(p.frame, 1095, 12, 66, "Search", function()
        p.stars = false
        p.newSearch()
    end)
    search:SetSize(66, 33)
    theme.variant(search, "primary", true)
    theme.searchControl(search, "search")
    q:SetScript("OnEnterPressed", function()
        q:ClearFocus()
        p.stars = false
        p.newSearch()
    end)
    qty:SetScript("OnTextChanged", function()
        if ready then
            if T.op and chosen and T.op.key == chosen.key then
                T.cancel()
            end
            ready = nil
        end
        if chosen then
            p.refresh()
        end
    end)
    filters = browseFilters(p)
    -- Simple's explicit item lookup needs a clean search. Remember the previous
    -- Buy view until the player chooses a category or applies different filters.
    function p.findItem(text)
        p.beforeLookup = p.beforeLookup
            or {
                text = q:GetText(),
                stars = p.stars,
                spec = p.spec,
                minimum = p.minimum,
                restoreCategories = p.suspendCategories(),
            }
        p.spec, p.minimum, p.stars = {}, nil, false
        p.updateFilterIndicator()
        q:SetText(text)
        q:ClearFocus()
        p.newSearch()
    end
    function p.reset()
        clear()
        filters:Hide()
        p.request, p.live, p.failure = nil, nil, nil
        local previous = p.beforeLookup
        p.beforeLookup = nil
        if previous and not p.stars then
            previous.restoreCategories()
            p.spec, p.minimum, p.stars = previous.spec, previous.minimum, previous.stars
            p.updateFilterIndicator()
            q:SetText(previous.text)
        end
    end
    return p
end
local function sell()
    local p = page()
    local form = panel(p.frame, 19, 12, 327, 699)
    theme.houseRules(form, form, 23, 81, 423, 933, false)
    local heading = label(form, 15, 6, 290, theme.caps(L("Create Auction")))
    heading:SetFontObject(theme.monoFont(colors.white))
    rule(form, 1, 33.5, 325)
    rule(form, 15, 122.6, 297)
    rule(form, 15, 280, 297)
    at(theme.rect(form, "ARTWORK", 0, colors.blue), 10, 32.5):SetSize(104, 2)
    local selected, duration = nil, 3
    local slot = at(CreateFrame("Frame", nil, form), 15, 48)
    slot:SetSize(62, 62)
    theme.panel(slot, colors.ink, false)
    local rim = slot:CreateTexture(nil, "BORDER")
    theme.asset(rim, "slot")
    rim:SetAllPoints()
    rim:SetVertexColor(unpack(colors.hair))
    local plus = label(slot, 0, 17, 62, "+")
    plus:SetFontObject(theme.text("CodexSlotPrompt", 21, colors.dim))
    plus:SetJustifyH("CENTER")
    local picture = at(slot:CreateTexture(nil, "ARTWORK"), 3, 3)
    picture:SetSize(56, 56)
    local prompt = UI.C.dim .. L("Click an item in your backpack to put it here.") .. "|r"
    local hint = label(form, 89, 55, 223, prompt)
    hint:SetHeight(48)
    hint:SetWordWrap(true)
    hint:SetFontObject(theme.statusFont("CodexSlotLabel", 11, colors.white))
    hint:SetJustifyH("CENTER")
    local itemName = label(form, 89, 59, 225)
    itemName:SetFontObject(theme.strong("CodexSlotItem", 13))
    itemName:SetWordWrap(false)
    local inBags = label(form, 89, 77, 225)
    inBags:SetFontObject(theme.text("CodexSlotCount", 11, colors.dim))
    label(form, 15, 139, 115, L("Quantity"))
    local qty = field(form, 189, 134, 70)
    qty:SetHeight(33)
    local max = button(form, 267, 136, 45, "Max", function()
        if selected then
            qty:SetText(tostring(A.postCount(selected)))
        end
    end)
    max:SetWidth(45)
    local cost = label(form, 15, 171, 47, L("Buyout Price"))
    cost:SetHeight(31)
    cost:SetWordWrap(true)
    local per = label(form, 15, 206.5, 70, L("per item"))
    per:SetFontObject(theme.text("CodexPerUnit", 10, colors.dim))
    local function amount(index, x, width, currency)
        local entry = field(form, x + 6, 185, width - 8)
        entry:SetHeight(33)
        local coin = at(form:CreateTexture(nil, "ARTWORK"), x + width + 5, 196)
        theme.priceCoin(coin, index)
        coin:SetSize(11, 11)
        UI.tip(entry, nil, currency)
        return entry
    end
    local gold = amount(1, 63, 68, "Gold")
    local silver = amount(2, 157, 54, "Silver")
    local copper = amount(3, 237, 54, "Copper")
    local inputs = { qty, gold, silver, copper }
    label(form, 15, 240, 110, L("Duration"))
    -- Store the original duration index. The trade API expects 1/2/3.
    local function period(i)
        return string.format(L("%d Hours"), T.DURATION_HOURS[i])
    end
    local menu = panel(form, 189, 269, 123, 99)
    menu:SetFrameStrata("DIALOG")
    menu:Hide()
    local toggle = button(form, 189, 237, 123, "", function()
        menu:SetShown(not menu:IsShown())
    end)
    theme.variant(toggle, "select", true)
    local durationText = toggle:GetFontString()
    durationText:ClearAllPoints()
    durationText:SetPoint("LEFT", toggle, "LEFT", 12, 0)
    durationText:SetJustifyH("LEFT")
    local arrow = at(toggle:CreateTexture(nil, "OVERLAY"), 108, 10)
    theme.asset(arrow, "chevron-down")
    arrow:SetSize(12, 12)
    arrow:SetVertexColor(unpack(colors.dim))
    local function selectPeriod(index)
        duration = index
        toggle:SetText(period(index))
        menu:Hide()
    end
    for i = 1, #T.DURATION_HOURS do
        button(menu, 3, (i - 1) * 31 + 3, 117, period(i), function()
            selectPeriod(i)
            p.refresh()
        end)
    end
    selectPeriod(duration)
    local function summary(y, title)
        label(form, 15, y + 4, 120, L(title))
        local value = CreateFrame("Frame", nil, form)
        value:SetPoint("TOPRIGHT", form, "TOPRIGHT", -15, -y)
        value:SetSize(39, 31)
        theme.panel(value, colors.ink, colors.line)
        local number = label(value, 3, 4, 33)
        number:SetJustifyH("CENTER")
        return function(copperValue)
            number:SetWidth(155)
            number:SetText(money(copperValue))
            local width = math.min(155, math.max(25, math.ceil(textWidth(number))))
            value:SetWidth(width + 14)
            number:SetWidth(width + 8)
        end
    end
    local deposit, total = summary(293, "Deposit"), summary(335, "Total Price")
    local note = label(form, 15, 370, 297)
    local function values()
        local g, s, c =
            tonumber(gold:GetText() or "") or 0,
            tonumber(silver:GetText() or "") or 0,
            tonumber(copper:GetText() or "") or 0
        if g < 0 or s < 0 or c < 0 or s >= 100 or c >= 100 or g % 1 + s % 1 + c % 1 ~= 0 then
            return 0, 0
        end
        return tonumber(qty:GetText()) or 0, g * 10000 + s * 100 + c
    end
    local function setPrice(n)
        n = U.stepDown(n)
        gold:SetText(tostring(math.floor(n / 10000)))
        silver:SetText(tostring(math.floor(n / 100) % 100))
        copper:SetText(tostring(n % 100))
    end
    -- Keep the exact request until the server either creates the auction or asks
    -- for a second click. Editing or leaving the form abandons its confirmation.
    local request
    local function abandon()
        if request then
            T.dismissPostWarning(request)
            request = nil
            note:SetText("")
        end
    end
    local function choose(v)
        abandon()
        selected = v
        itemName:SetText(name(v))
        local _, _, quality = U.itemInfo(v.id)
        local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        if color then
            itemName:SetTextColor(color.r, color.g, color.b)
        else
            itemName:SetTextColor(unpack(colors.white))
        end
        qty:SetText(tostring(A.postCount(v)))
        setPrice(T.clickPrice(v) or 0)
        note:SetText("")
        p.refresh()
    end
    UI.selectAuctionItem = choose
    -- The normal bag click reaches the game's auction frame. Mirror only
    -- a location accepted by its item or commodity form, after validation.
    -- The player still edits the price and presses Create Auction here.
    local house = AuctionHouseFrame
    if house and type(house.SetPostItem) == "function" and hooksecurefunc then
        hooksecurefunc(house, "SetPostItem", function(frame, loc)
            if UI.win.view ~= "sell" or not p.frame:IsVisible() or not frame:IsShown() then
                return
            end
            if not loc or not loc.GetBagAndSlot then
                return
            end
            local function accepted(form)
                return type(form) == "table" and form.GetItem and rawequal(form:GetItem(), loc)
            end
            if not accepted(frame.ItemSellFrame) and not accepted(frame.CommoditiesSellFrame) then
                return
            end
            local bag, slot = loc:GetBagAndSlot()
            for _, item in ipairs(A.readBags()) do
                if item.bag == bag and item.slot == slot and not item.locked then
                    choose(item)
                    return
                end
            end
        end)
    end
    local function selectedItem(items)
        for _, v in ipairs(items) do
            if v.key == selected.key and v.slot == selected.slot and v.bag == selected.bag and not v.locked then
                return v
            end
        end
    end
    local create
    create = button(form, 15, 619, 297, "Create Auction", function()
        -- A lock or bag change may have happened since the last frame's redraw.
        local item = selected and selectedItem(A.readBags())
        if not item then
            create:SetEnabled(false)
            return
        end
        local n, price = values()
        local ok, why = T.post(item, n, price, duration)
        if not ok then
            F.Engine.notify(why)
            note:SetText(L(why or "Error"))
        else
            request = T.lastItem
            note:SetText(L(why == "confirm" and "Confirm" or "Posting..."))
        end
        p.refresh()
    end)
    create:SetHeight(38)
    theme.variant(create, "primary", true)
    theme.toolbarButton(create, 364, 297, 0, "btn-blue-off", 316, 38)
    -- Buyout is the only supported posting mode. This is a status, not a toggle.
    at(theme.rect(form, "BACKGROUND", 0, colors.blue), 15, 668.5):SetSize(13, 13)
    local checkMark = at(form:CreateTexture(nil, "ARTWORK"), 15, 668.5)
    theme.asset(checkMark, "check")
    checkMark:SetVertexColor(unpack(colors.plate))
    checkMark:SetSize(13, 13)
    local buyout = label(form, 36, 664, 265, L("Buyout Mode"))
    local explanation = label(form, 44 + textWidth(buyout), 664, 165, "· " .. L("no starting bid"))
    explanation:SetFontObject(theme.text("CodexBuyoutNote", 11, colors.dim))
    label(p.frame, 358, 18, 430, L("Current auctions")):SetFontObject(theme.strong("CodexAuctionsTitle", 13))
    local refresh = refreshButton(p.frame, function()
        if selected then
            T.checkPrice(selected.key, function()
                p.refresh()
            end)
        end
    end)
    local draw, emptyRule = list(p, 358, 803, {
        { "Bid price", 0, 183 },
        { "Buyout price", 183, 224 },
        { "Available", 407, 180 },
        { "Seller", 587, 138 },
        { "Time left", 725, 78 },
    }, function(v)
        setPrice(v.price)
        p.refresh()
    end)
    local empty = label(p.listFrame, 13, 95, 777, L("Put an item in the slot to see the auctions of it."))
    empty:SetFontObject(theme.text("CodexAuctionPrompt", 12, colors.dim))
    empty:SetJustifyH("CENTER")
    function p.refresh()
        local n, price = values()
        if request then
            if request.qty ~= n or request.price ~= price or request.duration ~= duration then
                abandon()
            elseif T.pendingPost == request then
                note:SetText(L("Confirm"))
            elseif not T.postingNow() then
                p.reset()
                n, price = 0, 0
            end
        end
        local active = selected ~= nil
        if p.inputsActive ~= active then
            p.inputsActive = active
            for _, entry in ipairs(inputs) do
                local enabled = active and (entry ~= copper or U.priceGrid == 1)
                entry:SetEnabled(enabled)
                entry:SetAlpha(enabled and 1 or theme.fieldDisabledAlpha)
            end
            toggle:SetEnabled(active)
            max:SetEnabled(active)
            refresh:SetEnabled(active)
            hint:SetShown(not active)
            itemName:SetShown(active)
            inBags:SetShown(active)
        end
        empty:SetShown(not selected)
        emptyRule:SetShown(not selected)
        plus:SetShown(not selected)
        picture:SetTexture(selected and S.icon(selected.id) or nil)
        local calc = selected and A.depositFn(selected.id, selected.kind, duration)
        deposit(calc and n > 0 and calc(n) or 0)
        total(n * price)
        -- Show the same live limit used by the posting check, even
        -- when the player is still editing the quantity or price.
        local item = selected and selectedItem(A.bagItems())
        local available = item and A.postCount(item) or 0
        if selected then
            inBags:SetText(string.format(L("In your bags · %d"), available))
        end
        create:SetEnabled(item ~= nil and T.wayReady() and price > 0 and n % 1 == 0 and n > 0 and n <= available)
        if not T.postingNow() and not selected then
            note:SetText("")
        end
        local data = {}
        local check = selected and (T.prices[selected.key] or T.scanPrice(selected.key))
        for _, r in ipairs(check and check.rows or {}) do
            data[#data + 1] = {
                "-",
                money(r.unit),
                r.qty,
                r.owner or "-",
                r.timeLeft and math.ceil(r.timeLeft / 3600) .. " h"
                    or L(({ "Short", "Medium", "Long", "Very long" })[r.band] or "-"),
                price = r.unit,
                title = "",
                values = {
                    0,
                    r.unit,
                    r.qty,
                    r.owner or "",
                    r.timeLeft or r.band or 0,
                },
            }
        end
        draw(data)
    end
    for _, e in ipairs(inputs) do
        e:SetNumeric(true)
        e:SetJustifyH("RIGHT")
        e:SetScript("OnTextChanged", function()
            p.refresh()
        end)
    end
    function p.reset()
        abandon()
        selected = nil
        menu:Hide()
        for _, fieldBox in ipairs(inputs) do
            fieldBox:SetText("")
        end
    end
    return p
end

local function mine()
    local p = page()
    ownedCategories(p, "Your auctions", "All Auctions")
    local bids, chosen = false, nil
    local tabs, captions = {}, {}
    for i, title in ipairs({ "Auctions", "Bids" }) do
        local tab = at(CreateFrame("Button", nil, p.frame), i == 1 and 245 or 327, 12)
        local width = i == 1 and 82 or 57
        tab:SetSize(width, 34)
        local caption = label(tab, 0, 5, width, UI.theme.caps(L(title)))
        captions[i] = caption
        caption:SetFontObject(UI.theme.monoFont())
        caption:SetJustifyH("CENTER")
        tabs[i] = at(UI.theme.rect(tab, "ARTWORK", 0, UI.theme.rgb.blue), 9, 32)
        tabs[i]:SetSize(width - 18, 2)
        tab:SetScript("OnClick", function()
            bids, chosen, p.class, p.offset = i == 2, nil, nil, 0
            p.refresh()
        end)
    end
    local refresh = refreshButton(p.frame, function()
        if bids then
            A.queryBids()
        else
            A.queryOwned()
        end
        p.refresh()
    end)
    local refreshWidth = refresh:GetSize()
    local count = label(p.frame, 1061 - refreshWidth, 18, 170)
    count:SetJustifyH("RIGHT")
    count:SetFontObject(UI.theme.tracked("CodexAuctionCount", 9, UI.theme.rgb.dim))
    local draw = list(
        p,
        245,
        916,
        { { "Item", 0, 498 }, { "Bid price", 498, 172 }, { "Buyout price", 670, 155 }, { "Time left", 825, 91 } },
        function(v)
            chosen = v.auction.auctionID
            p.refresh()
        end
    )
    local cancel = button(p.frame, 1034, 687, 128, "Cancel Auction", function()
        if not chosen or bids then
            return
        end
        for _, a in ipairs(T.owned or {}) do
            if a.auctionID == chosen and not a.sold then
                if T.cancelAuction(a) then
                    chosen = nil
                end
                break
            end
        end
        p.refresh()
    end)
    function p.refresh()
        local data = {}
        local canCancel = false
        local auctions = bids and (A.bids() or {}) or A.owned()
        p.updateCounts(auctions)
        for _, a in ipairs(auctions) do
            if not p.class or select(12, U.itemInfo(a.id)) == p.class then
                local title = name(a)
                local left = a.timeLeft and math.ceil(a.timeLeft / 3600) .. " h"
                    or L(({ "Short", "Medium", "Long", "Very long" })[a.band] or "-")
                local price = a.hasBuyout and a.price or a.buyout
                data[#data + 1] = {
                    title .. "  " .. UI.C.dim .. "×" .. (a.qty or 1) .. "|r",
                    a.bid and U.tableMoney(a.bid) or "-",
                    price and U.tableMoney(price) or "-",
                    a.sold and L("Sold") or left,
                    id = a.id,
                    auction = a,
                    selected = chosen == a.auctionID,
                    title = title,
                    values = { title, a.bid or 0, price or 0, a.timeLeft or a.band or 0 },
                }
                if chosen == a.auctionID and not a.sold then
                    canCancel = true
                end
            end
        end
        count:SetText(#data .. " " .. UI.theme.caps(L(bids and "Bids" or "Auctions")))
        for i, tab in ipairs(tabs) do
            local active = (i == 2) == bids
            tab:SetShown(active)
            local c = active and UI.theme.rgb.white or UI.theme.rgb.muted
            captions[i]:SetTextColor(c[1], c[2], c[3])
        end
        cancel:SetShown(not bids)
        cancel:SetEnabled(canCancel)
        draw(data)
    end
    function p.reset()
        chosen = nil
    end
    return p
end

local builders = { buy = buy, sell = sell, mine = mine }
function UI.searchHouseItem(text)
    if not pages.buy or UI.win.view ~= "buy" then
        return false
    end
    pages.buy.findItem(text)
    return A.canBrowse()
end

function UI.housePage(key)
    for k, p in pairs(pages) do
        if k ~= key and p.frame:IsShown() then
            if p.reset then
                p.reset()
            end
            p.frame:Hide()
        end
    end
    if not builders[key] then
        return
    end
    if not pages[key] then
        pages[key] = builders[key]()
    end
    local p = pages[key]
    p.frame:Show()
    if p.search then
        p.search()
    else
        p.refresh()
    end
end
F.Engine.listen("houseBrowse", function(rows, first)
    if pages.buy and UI.win.view == "buy" then
        pages.buy.browse(rows, first)
    end
end)
F.Engine.listen("houseBrowseFailure", function()
    if pages.buy and UI.win.view == "buy" then
        pages.buy.failed()
    end
end)
F.Engine.listen("houseItemReady", function(id, ok)
    if pages.buy and UI.win.view == "buy" then
        pages.buy.itemReady(id, ok)
    end
end)
function UI.refreshHousePage()
    local p = pages[UI.win.view]
    if p and p.frame:IsShown() and UI.win.frame:IsShown() then
        p.refresh()
    end
end
