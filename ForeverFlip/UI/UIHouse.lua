-- Auction house tabs share the addon's search queue, confirmation state and posting queue.
local UI = ForeverFlip.UI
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
    return v and U.exactMoney(v, true) or "-"
end
local function actionMessage(key)
    return L(S.MESSAGES[key] or key or "Error")
end
local function showListing(self)
    if self.entry and not self.entry.version and rawget(self, "key") then
        UI.showTooltip(self, self.key, rawget(self, "link"))
    end
end
local function hideListing(self)
    if GameTooltip and GameTooltip:IsOwned(self) then
        GameTooltip:Hide()
    end
end
local function bindListing(row, entry, order, final)
    if not entry or entry.version or not entry.key then
        if rawget(row, "dealView") then
            UI.bindRowItem(row)
        end
        return
    end
    local old = rawget(row, "dealView")
    local qty, cost = order and order.qty, order and order.cost
    if
        old
        and old.listing == entry
        and old.qty == qty
        and old.cost == cost
        and old.quoted == final
        and old.style == F.db.settings.moneyStyle
    then
        return
    end
    UI.bindRowItem(row, entry.key, entry.link, nil, {
        listing = entry,
        key = entry.key,
        qty = qty,
        cost = cost,
        quoted = final,
        style = F.db.settings.moneyStyle,
    })
end
local function list(p, x, w, cols, click)
    local browse = cols[1][1] == "Price"
    local owned = cols[1][1] == "Item"
    local rowHeight, top = 30.32, browse and 32.8 or 35.2
    local height, inset = p.height or (browse and 581 or owned and 622 or 656), p.inset or 55.5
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
    elseif not p.inset then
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
    local function addRow(i)
        local r = at(CreateFrame("Button", nil, t), 0, top + (i - 1) * rowHeight)
        r:SetSize(w, rowHeight)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        if browse or p.inset then
            r:SetScript("OnEnter", showListing)
            r:SetScript("OnLeave", hideListing)
            r:SetScript("OnHide", hideListing)
        end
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
        r.bg, r.wasSelected = bg, false
        r.selectedMark = at(theme.rect(r, "ARTWORK", 0, colors.blue), 1, 2)
        r.selectedMark:SetSize(3, rowHeight - 4)
        local hover = theme.rect(r, "HIGHLIGHT", 0, colors.accentSoft, 0.3)
        hover:SetAllPoints()
        bg:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -1, 0)
        r.rule = theme.rect(r, "BORDER", 0, colors.line, 0.55)
        r:SetScript("OnClick", function(self, b)
            if self.entry then
                click(self.entry, b)
            end
        end)
        rows[i] = r
    end
    local capacity = math.floor((height - top) / rowHeight)
    t:EnableMouseWheel(true)
    t:SetScript("OnMouseWheel", function(_, d)
        p.offset = p.offset - d * 3
        p.refresh()
        if d < 0 and p.more and p.offset >= math.max(0, p.resultCount - capacity) then
            p.more()
        end
    end)
    local thumb = theme.rect(t, "OVERLAY", 1, colors.muted, 0.65)
    local visible, sorted, column, descending, previousHeight
    return function(data, chosen, order, final)
        rowHeight = F.db.settings.compactRows and 25.32 or 30.32
        capacity = math.floor((height - top) / rowHeight)
        local count = math.min(capacity, #data)
        local first = previousHeight == rowHeight and #rows + 1 or 1
        for i = #rows + 1, count do
            addRow(i)
        end
        for i = first, #rows do
            local r = rows[i]
            r:ClearAllPoints()
            at(r, 0, top + (i - 1) * rowHeight)
            r:SetHeight(rowHeight)
            r.selectedMark:SetHeight(rowHeight - 4)
            if rawget(r, "itemIcon") then
                local size = rowHeight < 28 and 18 or 22
                r.itemIcon:SetSize(size, size)
                r.itemIcon:ClearAllPoints()
                at(r.itemIcon, cols[2][1] == "Name" and cols[2][2] + 12 or cols[1][2] + 12, (rowHeight - size) / 2)
            end
            for j, text in ipairs(r.cells) do
                local c = cols[j]
                local item = c[1] == "Name" or c[1] == "Item"
                text:ClearAllPoints()
                at(text, c[2] + (item and 43 or 12), (rowHeight - 22) / 2)
            end
        end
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
                local leftValue, y = a.values[p.sort], b.values[p.sort]
                if leftValue == y then
                    return a.title < b.title
                end
                if p.desc then
                    return y < leftValue
                end
                return leftValue < y
            end)
            if browse or p.inset then
                sorted, column, descending = data, p.sort, p.desc
            end
        end
        p.offset = math.max(0, math.min(p.offset, #data - capacity))
        thumb:SetShown(#data > capacity)
        if #data > capacity then
            local track = height - top - 4
            local size = math.max(16, math.floor(track * capacity / #data))
            thumb:SetSize(3, size)
            thumb:ClearAllPoints()
            at(thumb, w - 5, top + 2 + math.floor((track - size) * p.offset / (#data - capacity)))
        end
        if count ~= visible or rowHeight ~= previousHeight then
            -- The 28 px item with 4 px padding above and below and a 1 px
            -- line repeats every 37 design pixels. Keep the buttons in place.
            local edge = firstEdge
            for i = 1, count do
                local row = rows[i]
                row.bg:SetPoint("TOPLEFT", header, "BOTTOMLEFT", -3, -edge)
                local style = i % 2 == 0 and 2 or (i == count and 3 or 1)
                edge = theme.tableRule(row.rule, header, origin, i * rowHeight, style, 0)
            end
            visible, previousHeight = count, rowHeight
        end
        for i, r in ipairs(rows) do
            local v = i <= capacity and data[p.offset + i] or nil
            r.entry = v
            r:SetShown(v ~= nil)
            if browse or p.inset then
                bindListing(r, v, chosen and v == chosen and order or nil, chosen and v == chosen and final or nil)
            end
            if v then
                if rawget(r, "itemIcon") then
                    r.itemIcon:SetTexture(S.icon(v.id))
                end
                local selected = v == chosen or v.selected or false
                r.bg:SetShown(i % 2 == 0 or selected)
                if selected ~= r.wasSelected then
                    r.wasSelected = selected
                    local tint = selected and colors.accentSoft or colors.panel2
                    r.bg:SetColorTexture(tint[1], tint[2], tint[3], 1)
                end
                r.bg:SetAlpha(selected and 1 or 0.4)
                r.selectedMark:SetShown(selected)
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
    label(left, 14, 4.5, 187, theme.caps(L("Categories"))):SetFontObject(
        theme.tracked("ForeverFlipGroup", 9, colors.dim)
    )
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
            caption:SetFontObject(theme.text("ForeverFlipBrowseDetail", 11, colors.soft))
        end
        local row = { button = b, caption = caption, node = node, width = width }
        if group and not child then
            row.count = label(b, 173, 0, 30)
            row.count:SetJustifyH("RIGHT")
            row.count:SetFontObject(theme.text("ForeverFlipCategoryCount", 10, colors.dim))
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
    label(left, 14, 4.5, 187, theme.caps(L(title))):SetFontObject(theme.tracked("ForeverFlipGroup", 9, colors.dim))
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
        count:SetFontObject(theme.text("ForeverFlipCategoryCount", 10, colors.dim))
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
            theme.strong("ForeverFlipBrowseSection", 11, colors.word)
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

local function listingRows(key, rows, atTime, scope, link)
    local result, total, byID = {}, 0, {}
    if key:sub(1, 2) == "c:" then
        local cost = 0
        for _, row in ipairs(rows) do
            local level = result[#result]
            if not level or level.price ~= row.unit then
                level = { key = key, link = link, price = row.unit, count = 0, title = tostring(row.unit) }
                result[#result + 1] = level
            end
            total, cost = total + row.qty, cost + row.qty * row.unit
            level.count = level.count + row.qty
            level.through = total
            level[1], level[2], level[3], level[4] = money(row.unit), level.count, total, money(cost)
            level.values = { row.unit, level.count, total, cost }
        end
    else
        local function add(lot, unit)
            local id = lot.auctionID
            if not U.finite(id) or id <= 0 or byID[id] then
                return
            end
            local quantity = lot.available or lot.qty or 1
            local entry =
                { key = key, link = lot.link or link, lot = lot, title = tostring(id), count = quantity, price = unit }
            byID[id] = entry
            result[#result + 1] = entry
            total = total + quantity
        end
        for _, lot in ipairs(rows) do
            add(lot, lot.unit)
        end
        for _, bid in ipairs(F.Bids.rows(key) or {}) do
            if not bid.buyout then
                add(bid)
            end
            local entry = byID[bid.auctionID]
            if entry and entry.price == bid.buyout then
                bid.at, bid.scope = atTime, scope
                entry.bid = bid
            end
        end
        for _, entry in ipairs(result) do
            local lot, bid = entry.lot, entry.bid
            local band = lot.band or bid and bid.band
            local timeLeft = ({ "Short", "Medium", "Long", "Very long" })[band]
            entry[1], entry[2], entry[3] = money(bid and bid.current), money(entry.price), entry.count
            entry[4], entry[5] = lot.owner or "-", timeLeft and L(timeLeft) or "-"
            entry.values =
                { bid and bid.current or math.huge, entry.price or math.huge, entry.count, lot.owner or "", band or 0 }
        end
        table.sort(result, function(a, b)
            if a.values[2] == b.values[2] then
                return a.lot.auctionID < b.lot.auctionID
            end
            return a.values[2] < b.values[2]
        end)
    end
    return result, total
end

local function listingMessage(why)
    if why == "ignored" then
        return L("The item or its seller is on your ignore list.")
    elseif why == "unavailable" then
        return L("Too few units available. Change the quantity or search again.")
    elseif why == "search_failed" then
        return L("Incomplete results. Press Refresh to try again.")
    end
    return actionMessage(why)
end

local function listingTables(view, selectLot)
    local tables = {}
    local function showTable(kind)
        if not tables[kind] then
            local grid = {
                frame = view.frame,
                height = 511,
                inset = 70,
                offset = 0,
                refresh = function()
                    view.refresh()
                end,
            }
            local cols = kind == "commodity"
                    and {
                        { "Price each", 0, 226 },
                        { "Quantity", 226, 182 },
                        { "Up to", 408, 215 },
                        { "Running total", 623, 288 },
                    }
                or {
                    { "Current bid", 0, 176 },
                    { "Buyout Price", 176, 181 },
                    { "Available", 357, 121 },
                    { "Seller", 478, 268 },
                    { "Time left", 746, 165 },
                }
            grid.draw = list(grid, 0, 916, cols, selectLot)
            tables[kind] = grid
        end
        for groupName, grid in pairs(tables) do
            grid.listFrame:SetShown(kind == groupName)
        end
        local grid = tables[kind]
        grid.sort, grid.offset, grid.desc = kind == "commodity" and 1 or 2, 0, false
        return grid.draw
    end
    return showTable
end

local function listingForms(footer)
    local function caption(parent, x, width, key)
        local text = label(parent, x, 14, width, theme.caps(L(key)))
        text:SetFontObject(theme.tracked("ForeverFlipBuyCaption", 9, colors.muted))
        return text
    end
    local form = CreateFrame("Frame", nil, footer)
    form:SetAllPoints()
    caption(form, 15, 100, "Quantity")
    local qty = field(form, 108, 10, 78, "1")
    qty:SetJustifyH("RIGHT")
    qty:SetNumeric(true)
    qty:SetMaxLetters(9)
    caption(form, 212, 90, "Avg each")
    local each = label(form, 304, 14, 144)
    caption(form, 459, 76, "Total")
    local total = label(form, 533, 14, 146)
    total:SetFontObject(theme.strong("ForeverFlipOrderCost", 13))
    local bidForm = CreateFrame("Frame", nil, footer)
    bidForm:SetAllPoints()
    local minimum = label(bidForm, 12, 14, 228)
    minimum:SetWordWrap(false)
    local bidInput = field(bidForm, 248, 10, 153)
    bidInput:SetJustifyH("RIGHT")
    bidInput:SetMaxLetters(23)
    return form, bidForm, qty, each, total, minimum, bidInput
end

local function buyListings(p, fav, close)
    local view = { frame = at(CreateFrame("Frame", nil, p.frame), 245, 55.5) }
    view.frame:SetSize(916, 665)
    view.frame:Hide()
    local head = panel(view.frame, 0, 0, 916, 61)
    local footer = panel(view.frame, 0, 589.5, 916, 51)
    local back = button(head, 12, 15, 88, "Back", close)
    local icon = at(head:CreateTexture(nil, "ARTWORK"), 115, 10)
    icon:SetSize(41, 41)
    theme.itemRim(head, icon)
    local title = label(head, 171, 18, 376)
    title:SetFontObject(theme.strong("ForeverFlipLotName", 15))
    title:SetWordWrap(false)
    local count = label(head, 541, 18, 193)
    count:SetJustifyH("RIGHT")
    local selected, entries, rows, picked, ready, sent, status, bidConfirm, bidUntil
    local commodity, atTime, scope, draw
    local star = button(head, 749, 15, 34, "", function()
        if selected.favorite then
            fav[selected.favorite], selected.favorite = nil, nil
        else
            fav[selected.key], selected.favorite = true, selected.key
        end
        view.favoriteChanged = true
        view.refresh()
    end)
    local starIcon = star:CreateTexture(nil, "ARTWORK")
    theme.asset(starIcon, "favorite")
    starIcon:SetPoint("CENTER")
    starIcon:SetSize(16, 16)
    UI.tip(star, nil, "Favorites")
    local refresh = refreshButton(head, function()
        view.open(selected, true)
    end)
    local empty = label(view.frame, 20, 169, 876)
    empty:SetJustifyH("CENTER")
    empty:SetFontObject(theme.text("ForeverFlipLotEmpty", 13, colors.dim))
    local feedback = label(view.frame, 0, 644, 916)
    feedback:SetFontObject(theme.text("ForeverFlipBrowseStatus", 11, colors.amber))
    feedback:SetWordWrap(false)
    local form, bidForm, qty, each, total, minimum, bidInput = listingForms(footer)
    local function bidValue()
        local value = bidInput:GetText() or ""
        return U.parseMoney(value, true)
    end
    local function release()
        if ready and T.op and T.op.browseOrder == ready.browseOrder then
            T.cancel()
        end
        if D.browseOffer == ready then
            D.browseOffer = nil
        end
        ready, sent, status, bidConfirm, bidUntil = nil, nil, nil, nil, nil
    end
    local function stale()
        return not atTime
            or scope ~= F.Engine.scope()
            or F.Engine.clock() - atTime > D.FRESH
            or not commodity and not A.searchedLast(selected.id)
    end
    local function reprice()
        release()
        if not rows or stale() then
            return
        end
        local n = commodity and tonumber(qty:GetText()) or 1
        if commodity then
            picked = nil
            if not n or n < 1 or n % 1 ~= 0 or n > view.available then
                status = string.format(L("Enter a quantity from 1 to %d."), view.available)
                return
            end
            for _, level in ipairs(entries) do
                if n <= level.through and n > level.through - level.count then
                    picked = level
                    break
                end
            end
        elseif not picked or not picked.price then
            return
        end
        local request = {
            key = selected.key,
            qty = n,
            scope = scope,
            link = selected.link,
            auctionID = not commodity and picked.lot.auctionID or nil,
        }
        local deal, why = D.browsePrice(request, rows, true)
        if deal then
            deal.verified = atTime
            ready, D.browseOffer = deal, deal
        else
            status = listingMessage(why)
        end
    end
    local function selectLot(entry, mouse)
        if not rows or T.op and T.op.state == "awaiting" or mouse == "RightButton" then
            return
        end
        if commodity then
            qty:SetText(tostring(entry.through))
        else
            picked = entry
            bidInput:SetText(entry.bid and U.tradeMoney(entry.bid.bid) or "")
            reprice()
            view.refresh()
        end
    end
    local showTable = listingTables(view, selectLot)
    local bidButton = button(bidForm, 413, 10, 153, "Bid", function()
        local value = bidValue()
        if not picked or not picked.bid or stale() or not F.Bids.canBid(selected.key, picked.bid, value) then
            bidConfirm = nil
            view.refresh()
            return
        end
        if bidConfirm ~= value or not bidUntil or F.Engine.clock() > bidUntil then
            bidConfirm, bidUntil = value, F.Engine.clock() + 10
        else
            local ok, why = F.Bids.placeListing(selected.key, picked.bid, value)
            bidConfirm = nil
            if ok then
                release()
                rows, picked, entries, atTime = nil, nil, {}, nil
                status = actionMessage("bid_placed")
            else
                status = listingMessage(why)
            end
        end
        view.refresh()
    end)
    local price = label(bidForm, 575, 14, 119)
    price:SetJustifyH("RIGHT")
    price:SetWordWrap(false)
    local action = button(footer, 705, 9, 199, "Buyout", function()
        local deal = selected and D.forPurchase(selected.key, "browse")
        local n = commodity and tonumber(qty:GetText()) or 1
        if
            deal
            and deal == ready
            and n == deal.qty
            and not stale()
            and (T.matchesQuote(deal.key, "browse") or T.readyToBuy(deal))
        then
            bidConfirm = nil
            UI.buyDeal(deal.key, "browse")
            if T.op and T.op.browseOrder == ready.browseOrder then
                sent = T.op
            else
                status = actionMessage(F.Engine.message or "error")
            end
        end
        view.refresh()
    end)
    theme.variant(action, "primary", true)
    action:SetHeight(33)
    function view.refresh()
        if not selected then
            return
        end
        local op = T.op
        if sent and op ~= sent then
            local notice = sent.result or F.Engine.message
            release()
            status = notice and actionMessage(notice) or L("Refresh to see current listings.")
            rows, picked, entries, atTime = nil, nil, {}, nil
        elseif rows and stale() and not (sent and sent.state == "awaiting") then
            release()
            status = L("Refresh to see current listings.")
            rows, picked, entries, atTime = nil, nil, {}, nil
            op = T.op
        end
        starIcon:SetVertexColor(unpack(selected.favorite and colors.amber or colors.muted))
        count:SetText(rows and string.format(L("%d available"), view.available) or "")
        empty:SetShown(#entries == 0)
        empty:SetText(view.pending and L("Loading auctions…") or status or L("No auctions found."))
        refresh:SetEnabled(not view.pending and not op and A.isOpen() or false)
        back:SetEnabled(true)
        form:SetShown(commodity)
        bidForm:SetShown(not commodity)
        local valid = ready and ready == D.forPurchase(selected.key, "browse")
        local other = op and op ~= sent
        local busy = op and op.state == "awaiting"
        local quoted = valid and sent and op == sent and op.state == "quoted"
        draw(entries, picked, quoted and op or valid and ready, quoted)
        local captionText, enabled = commodity and L("Buy") or L("Buyout"), false
        local message = status
        if valid and not other then
            if busy then
                captionText, message = L("Buying…"), L("Waiting for purchase confirmation.")
            elseif commodity then
                captionText, enabled = UI.buyState(ready)
                if quoted then
                    enabled = enabled and not T.confirmTooSoon()
                end
            else
                enabled = T.readyToBuy(ready)
            end
        end
        if commodity then
            local cost = quoted and op.cost or valid and ready.cost
            local n = valid and ready.qty
            qty:SetEnabled(not busy and not other and rows and view.available > 0 or false)
            each:SetText(cost and ((cost % n ~= 0 and "~" or "") .. money(cost / n)) or "-")
            total:SetText(money(cost))
            if quoted then
                message = UI.quoteText(op)
            elseif valid and not message then
                message =
                    string.format(L("Cheapest units first. Highest price per item %s."), U.tradeMoney(ready.maxUnit))
            end
        else
            local bid = picked and picked.bid
            local value = bid and bidValue()
            local canBid, why = F.Bids.canBid(selected.key, bid, value)
            bidInput:SetEnabled(bid and not op or false)
            if not canBid or not bidUntil or F.Engine.clock() > bidUntil or op then
                bidConfirm = nil
            end
            bidButton:SetEnabled(canBid and T.wayShown() or false)
            bidButton:SetText(bidConfirm and L("Confirm bid") or L("Bid"))
            minimum:SetText(
                bid and string.format(L("Next bid %s"), U.tradeMoney(bid.bid)) or picked and L("Buyout only") or ""
            )
            local amount = picked and picked.price
            price:SetText(money(amount))
            local width = price.GetUnboundedStringWidth and price:GetUnboundedStringWidth() or textWidth(price)
            if amount and width > 119 then
                price:SetText(U.tradeMoney(amount))
            end
            if bidConfirm then
                message = string.format(L("Place a bid of %s for one item?"), U.tradeMoney(bidConfirm))
            elseif bid and not canBid and not message then
                message = why == "values" and L("Bid at least the next bid and stay below the buyout.")
                    or listingMessage(why)
            elseif picked and not message then
                message = L("Each bid or buyout is for one auction.")
            end
        end
        action:SetText(captionText)
        action:SetEnabled(enabled and not other and not A.restricted() or false)
        feedback:SetText(#entries > 0 and message or "")
    end
    function view.close()
        release()
        selected, rows, picked, entries, atTime, view.pending = nil, nil, nil, {}, nil, nil
        view.frame:Hide()
    end
    function view.open(item, refreshing)
        if not item then
            return
        end
        release()
        selected, rows, picked, entries, atTime = item, nil, nil, {}, nil
        scope = F.Engine.scope()
        commodity = item.key:sub(1, 2) == "c:"
        view.frame:Show()
        draw = showTable(commodity and "commodity" or "item")
        if not refreshing then
            qty:SetText("1")
        end
        bidInput:SetText("")
        icon:SetTexture(S.icon(item.id))
        title:SetText(item.title)
        local quality = select(3, U.itemInfo(item.link or item.id))
        if not U.finite(quality) then
            quality = select(3, U.itemInfo(item.id))
        end
        local color = U.finite(quality) and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        if color then
            title:SetTextColor(color.r, color.g, color.b)
        else
            title:SetTextColor(unpack(colors.white))
        end
        local ticket = {}
        view.pending = ticket
        local function receive(key, answer, complete)
            if view.pending ~= ticket or selected ~= item or key ~= item.key then
                return
            end
            view.pending = nil
            if not complete or not answer or scope ~= F.Engine.scope() then
                status = listingMessage("search_failed")
            else
                atTime = F.Engine.clock()
                entries, view.available = listingRows(key, answer, atTime, scope, selected.link)
                rows = answer
                if #entries > 0 then
                    if commodity then
                        reprice()
                    else
                        selectLot(entries[1])
                    end
                end
            end
            view.refresh()
        end
        if not D.enqueue(item.key, receive, nil, nil, true, nil, true) then
            receive(item.key)
        else
            view.refresh()
        end
    end
    qty:SetScript("OnTextChanged", function()
        if selected and commodity and rows and not (sent and sent.state == "awaiting") then
            reprice()
            view.refresh()
        end
    end)
    bidInput:SetScript("OnTextChanged", function()
        bidConfirm = nil
        if selected and not commodity and rows then
            view.refresh()
        end
    end)
    function view.quantity()
        return commodity and tonumber(qty:GetText()) or 1
    end
    return view
end

local function browseReplies(p, currentQuery, expired, clear)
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
            if complete and rows then
                local ok, bids = pcall(A.bidRows, { id = v.id, kind = "item" }, v.version)
                for _, bid in ipairs(ok and bids or {}) do
                    if not bid.buyout then
                        rows[#rows + 1] = { link = bid.link, qty = bid.qty, unit = 0 }
                    end
                end
            end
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
    function p.browse(rows, first, bidOnly)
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
        local added = #rows + (bidOnly and #bidOnly or 0)
        local received = first and added or (r.received or 0) + added
        local stalled = r.received and received <= r.received and r.at
        r.at, r.wantMore, r.received = nil, nil, received
        for _, row in ipairs(rows) do
            receive(r, row)
        end
        for _, row in ipairs(bidOnly or {}) do
            if A.kindOf(row.id) ~= "commodity" then
                A.rememberKey(row.itemKey)
                receive(r, row)
            end
        end
        if A.browseFull() then
            p.request = nil
        elseif stalled then
            p.request = nil
            p.failure = L("The auction house is busy. Try again in a moment.")
        end
        p.search(false, not first, true)
    end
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
    ghost:SetFontObject(theme.text("ForeverFlipSearchHint", 12, colors.dim))
    q.ghost = ghost
    q:SetScript("OnTextChanged", function(self)
        local field = rawget(self, "ffField") -- none under ElvUI or EllesmereUI
        ghost:SetShown((self:GetText() or "") == "" and not (field and field.typing))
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
    hint:SetFontObject(theme.text("ForeverFlipBrowseHint", 11, colors.dim))
    hint:SetJustifyH("RIGHT")
    local footer = panel(p.frame, 245, 645, 916, 51)
    theme.houseRules(footer, footer, 299, 853, 1417, 915, false)
    local info = label(footer, 12, 15, 565)
    info:SetFontObject(UI.theme.bodyFont())
    local data, chosen, detail = {}, nil, nil
    p.stars = next(fav) ~= nil
    local favoriteIcon, favoriteBorder
    local function clear()
        p.inspecting = nil
        if detail then
            detail.close()
            detail.favoriteChanged = nil
        end
        chosen = nil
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
            chosen = v
            if not detail then
                detail = buyListings(p, fav, function()
                    local changed = detail.favoriteChanged
                    clear()
                    if changed then
                        p.search(false, true, true)
                    else
                        p.refresh()
                    end
                end)
            end
            detail.open(v)
            p.refresh()
        end
    )
    p.sort = 1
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
        p.listFrame:SetShown(not chosen)
        footer:SetShown(not chosen)
        hint:SetShown(not chosen)
        if chosen then
            detail.refresh()
            return
        end
        draw(data)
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
            if chosen and k == chosen.key and price == chosen.price and count >= (detail.quantity() or 1) then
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
                price > 0 and money(price) or L("Bid only"),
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
                values = { price > 0 and price or math.huge, title, count },
            }
        end
        p.updateCounts(groups)
        for k, g in pairs(groups) do
            local count, price = 0, nil
            for _, r in ipairs(g.rows or {}) do
                if r.unit and r.qty and r.unit > 0 and r.qty > 0 then
                    count, price = count + r.qty, math.min(price or r.unit, r.unit)
                elseif p.live and r.unit == 0 and k:sub(1, 2) ~= "c:" then
                    count = count + r.qty
                end
            end
            add(k, g, price or (count > 0 and 0 or nil), count)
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
            p.empty = L("Enter an item name or press Search to browse live auctions.")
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
        if not currentQuery(r) or r ~= p.live or r.at or chosen or p.inspecting then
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
    browseReplies(p, currentQuery, expired, clear)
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
local function bagPicker(form, choose)
    local grid = at(CreateFrame("Frame", nil, form), 15, 399)
    grid:SetSize(297, 210)
    rule(grid, 0, 0, 297)
    local title = label(grid, 0, 9, 136, theme.caps(L("Bags")))
    title:SetFontObject(theme.monoFont())
    local count = label(grid, 135, 9, 86)
    count:SetJustifyH("RIGHT")
    count:SetFontObject(theme.text("ForeverFlipBagCount", 11, colors.dim))
    local empty = label(grid, 0, 88, 297, L("No sellable items in your bags."))
    empty:SetJustifyH("CENTER")
    local cells, pageNumber, capacity = {}, 1, 28
    local items, selected, redraw
    local function step(delta)
        pageNumber = pageNumber + delta
        redraw(items, selected)
    end
    local function arrow(x, delta, icon)
        local b = button(grid, x, 6, 28, "", function()
            step(delta)
        end)
        b:SetSize(28, 27)
        local texture = b:CreateTexture(nil, "ARTWORK")
        theme.asset(texture, "icon-" .. icon)
        texture:SetPoint("CENTER")
        texture:SetSize(13, 13)
        texture:SetVertexColor(unpack(colors.white))
        return b
    end
    local prev, nextPage = arrow(232, -1, "chevron-left"), arrow(269, 1, "chevron-right")
    grid:EnableMouseWheel(true)
    grid:SetScript("OnMouseWheel", function(_, delta)
        step(delta > 0 and -1 or 1)
    end)
    for i = 1, capacity do
        local cell = at(CreateFrame("Button", nil, grid), (i - 1) % 7 * 43, 41 + math.floor((i - 1) / 7) * 42)
        cell:SetSize(39, 39)
        cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        theme.panel(cell, colors.ink, colors.line)
        local mark = theme.rect(cell, "BORDER", 1, colors.blue)
        mark:SetAllPoints()
        local icon = at(cell:CreateTexture(nil, "ARTWORK"), 2, 2)
        icon:SetSize(35, 35)
        icon:SetTexCoord(0.055, 0.945, 0.055, 0.945)
        local amount = label(cell, 1, 19, 34)
        amount:SetHeight(17)
        amount:SetFontObject(theme.strong("ForeverFlipBagStack", 11))
        amount:SetJustifyH("RIGHT")
        amount:SetShadowOffset(1, -1)
        cell:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
        cell:SetScript("OnClick", function(self)
            local target = self.bagItem
            if not target or target.locked or T.postingNow() then
                return
            end
            A.invalidateBags()
            for _, item in ipairs(A.readBags()) do
                if
                    item.bag == target.bag
                    and item.slot == target.slot
                    and item.key == target.key
                    and not item.locked
                    and (item.kind == "commodity" or item.link == target.link)
                then
                    choose(item, true)
                    return
                end
            end
            F.Engine.changed()
        end)
        cell:SetScript("OnEnter", function(self)
            local item = self.bagItem
            if GameTooltip and item then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if GameTooltip.SetBagItem then
                    GameTooltip:SetBagItem(item.bag, item.slot)
                else
                    GameTooltip:SetText(name(item))
                end
                GameTooltip:Show()
            end
        end)
        cell:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        cells[i] = { frame = cell, mark = mark, icon = icon, count = amount }
    end
    function redraw(listing, current)
        items, selected = listing, current
        local pageCount = math.max(1, math.ceil(#items / capacity))
        pageNumber = math.min(pageCount, math.max(1, pageNumber))
        prev:SetEnabled(pageNumber > 1)
        nextPage:SetEnabled(pageNumber < pageCount)
        count:SetText(pageNumber .. " / " .. pageCount)
        empty:SetShown(#items == 0)
        for i, c in ipairs(cells) do
            local item = items[(pageNumber - 1) * capacity + i]
            c.frame.bagItem = item
            c.frame:SetShown(item ~= nil)
            if item then
                local active = current
                    and current.bag == item.bag
                    and current.slot == item.slot
                    and current.key == item.key
                c.mark:SetShown(active and true or false)
                c.frame:SetEnabled(not item.locked and not T.postingNow())
                c.frame:SetAlpha(item.locked and 0.45 or 1)
                c.icon:SetTexture(S.icon(item.id))
                c.count:SetText(item.count > 1 and item.count or "")
            end
        end
    end
    return redraw
end

local function bagSelection(p, choose, current)
    local house = AuctionHouseFrame
    local picks, picking = {}, nil
    function picks.canPick()
        return UI.win.view == "sell" and p.frame:IsVisible() and A.isOpen() and not T.postingNow() and not picking
    end
    local function pickBag(bag, index, releasing)
        if not U.finite(bag) or not U.finite(index) or bag < 0 or index < 1 then
            return
        end
        A.invalidateBags()
        for _, item in ipairs(A.bagItems()) do
            if item.bag == bag and item.slot == index and not item.bound then
                if item.locked then
                    if releasing then
                        picks.waiting = item
                        picks.waiting.untilTime = GetTime() + 1
                    end
                    return
                end
                local selected = current()
                if
                    picks.at == GetTime()
                    and selected
                    and selected.bag == bag
                    and selected.slot == index
                    and selected.key == item.key
                    and selected.link == item.link
                then
                    return
                end
                picks.at = GetTime()
                choose(item, true)
                return
            end
        end
    end
    if house and type(house.SetPostItem) == "function" and hooksecurefunc then
        hooksecurefunc(house, "SetPostItem", function(frame, loc)
            if not picks.canPick() or not frame:IsShown() then
                return
            end
            if not loc or not loc.GetBagAndSlot then
                return
            end
            local bag, index = loc:GetBagAndSlot()
            local function accepted(sellFrame)
                local item = type(sellFrame) == "table" and sellFrame.GetItem and sellFrame:GetItem()
                if rawequal(item, loc) then
                    return true
                end
                if item and item.GetBagAndSlot then
                    local b, i = item:GetBagAndSlot()
                    return bag == b and index == i
                end
            end
            local source = accepted(frame.ItemSellFrame) and frame.ItemSellFrame
                or accepted(frame.CommoditiesSellFrame) and frame.CommoditiesSellFrame
            if not source then
                return
            end
            local releasing
            if type(source.SetItem) == "function" then
                picking = true
                releasing = pcall(source.SetItem, source, nil, nil, false)
                picking = nil
            end
            pickBag(bag, index, releasing)
        end)
    end
    if hooksecurefunc and type(ContainerFrameItemButton_OnClick) == "function" then
        hooksecurefunc("ContainerFrameItemButton_OnClick", function(cell, mouse)
            if
                mouse ~= "RightButton"
                or not picks.canPick()
                or not cell
                or (IsModifierKeyDown and IsModifierKeyDown())
                or (GetCursorInfo and GetCursorInfo())
            then
                return
            end
            local bag = cell.GetBagID and cell:GetBagID()
            local parent = not bag and cell.GetParent and cell:GetParent()
            pickBag(bag or parent and parent.GetID and parent:GetID(), cell.GetID and cell:GetID())
        end)
    end
    return picks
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
    local slot = at(CreateFrame("Button", nil, form), 15, 48)
    slot:SetSize(62, 62)
    theme.panel(slot, colors.ink, false)
    local rim = slot:CreateTexture(nil, "BORDER")
    theme.asset(rim, "slot")
    rim:SetAllPoints()
    rim:SetVertexColor(unpack(colors.hair))
    local plus = label(slot, 0, 17, 62, "+")
    plus:SetFontObject(theme.text("ForeverFlipSlotPrompt", 21, colors.dim))
    plus:SetJustifyH("CENTER")
    local picture = at(slot:CreateTexture(nil, "ARTWORK"), 3, 3)
    picture:SetSize(56, 56)
    local prompt = UI.C.dim .. L("Right-click an item in your bags to prepare a sale.") .. "|r"
    local hint = label(form, 89, 55, 223, prompt)
    hint:SetHeight(48)
    hint:SetWordWrap(true)
    hint:SetFontObject(theme.statusFont("ForeverFlipSlotLabel", 11, colors.white))
    hint:SetJustifyH("CENTER")
    local itemName = label(form, 89, 59, 225)
    itemName:SetFontObject(theme.strong("ForeverFlipSlotItem", 13))
    itemName:SetWordWrap(false)
    local inBags = label(form, 89, 77, 225)
    inBags:SetFontObject(theme.text("ForeverFlipSlotCount", 11, colors.dim))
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
    per:SetFontObject(theme.text("ForeverFlipPerUnit", 10, colors.dim))
    local function amount(index, x, width, currency)
        local entry = field(form, x + 6, 185, width - 8)
        entry:SetHeight(33)
        local coin = at(form:CreateTexture(nil, "ARTWORK"), x + width + 5, 196)
        coin:SetSize(11, 11)
        theme.priceCoin(coin, index)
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
    local note = label(form, 15, 368, 297)
    note:SetHeight(30)
    note:SetFontObject(theme.text("ForeverFlipPostStatus", 11, colors.amber))
    note:SetWordWrap(true)
    local filling, edited, checking, postStatus, autoQty, initialStock
    local picks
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
        filling = true
        n = U.stepDown(n)
        gold:SetText(tostring(math.floor(n / 10000)))
        silver:SetText(tostring(math.floor(n / 100) % 100))
        copper:SetText(tostring(n % 100))
        filling = nil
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
    local function requestPrice()
        local v = selected
        if not v or checking == v or request or T.postingNow() then
            return
        end
        checking, postStatus = v, nil
        local function received(_, rows)
            if selected ~= v or checking ~= v then
                return
            end
            checking = nil
            if not rows then
                postStatus = L("No reply. Refresh or enter your own price.")
            elseif not edited then
                local price = T.clickPrice(v)
                setPrice(price or 0)
                if not price then
                    postStatus = L("Enter a buyout price per item.")
                end
            end
            p.refresh()
        end
        if not T.checkPrice(v.key, received) then
            received()
        end
    end
    local function choose(v, fromGrid)
        if not v or v.locked or v.bound or T.postingNow() then
            return
        end
        abandon()
        selected, edited, checking, postStatus, p.offset, picks.waiting = v, nil, nil, nil, 0, nil
        filling = true
        menu:Hide()
        itemName:SetText(name(v))
        local _, _, quality = U.itemInfo(v.id)
        local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        if color then
            itemName:SetTextColor(color.r, color.g, color.b)
        else
            itemName:SetTextColor(unpack(colors.white))
        end
        autoQty, initialStock = A.postCount(v)
        qty:SetText(tostring(autoQty))
        local price = T.clickPrice(v)
        setPrice(price or 0)
        note:SetText("")
        local live = T.prices[v.key]
        if not price or fromGrid and not (live and live.at and F.Engine.clock() - live.at < 15) then
            requestPrice()
        end
        p.refresh()
    end
    local drawBags = bagPicker(form, choose)
    slot:SetScript("OnClick", function()
        if selected and not T.postingNow() then
            p.reset()
            p.refresh()
        end
    end)
    UI.selectAuctionItem = choose
    picks = bagSelection(p, choose, function()
        return selected
    end)
    local function selectedItem(items, target)
        target = target or selected
        for _, v in ipairs(items) do
            if
                v.key == target.key
                and v.slot == target.slot
                and v.bag == target.bag
                and not v.locked
                and (v.kind == "commodity" or v.link == target.link)
            then
                return v
            end
        end
    end
    local create
    create = button(form, 15, 619, 297, "Create Auction", function()
        -- A lock or bag change may have happened since the last frame's redraw.
        local items = A.readBags()
        local item = selected and selectedItem(items)
        if not item then
            abandon()
            note:SetText(L("This bag slot changed. Select the item again."))
            create:SetEnabled(false)
            return
        end
        local n, price = values()
        if n > A.postCount(item, items) or checking then
            abandon()
            note:SetText(L("This bag slot changed. Select the item again."))
            create:SetEnabled(false)
            return
        end
        local ok, why = T.post(item, n, price, duration)
        if not ok then
            F.Engine.notify(why)
            postStatus = actionMessage(why)
            note:SetText(postStatus)
        else
            request, postStatus = T.lastItem, nil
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
    explanation:SetFontObject(theme.text("ForeverFlipBuyoutNote", 11, colors.dim))
    label(p.frame, 358, 18, 430, L("Current auctions")):SetFontObject(theme.strong("ForeverFlipAuctionsTitle", 13))
    local refresh = refreshButton(p.frame, function()
        requestPrice()
        p.refresh()
    end)
    local draw, emptyRule = list(p, 358, 803, {
        { "Bid price", 0, 183 },
        { "Buyout price", 183, 224 },
        { "Available", 407, 180 },
        { "Seller", 587, 138 },
        { "Time left", 725, 78 },
    }, function(v)
        if not selected or T.postingNow() then
            return
        end
        edited = true
        abandon()
        setPrice(v.price)
        p.refresh()
    end)
    local empty = label(p.listFrame, 13, 95, 777, L("Put an item in the slot to see the auctions of it."))
    empty:SetFontObject(theme.text("ForeverFlipAuctionPrompt", 12, colors.dim))
    empty:SetJustifyH("CENTER")
    function p.refresh()
        if filling then
            return
        end
        local n, price = values()
        if request then
            if request.qty ~= n or request.price ~= price or request.duration ~= duration then
                abandon()
            elseif T.pendingPost == request then
                note:SetText(L("Confirm"))
            elseif not T.postingNow() then
                local message = F.Engine.message
                if request.completed then
                    p.reset()
                    postStatus = actionMessage("posted")
                    n, price = 0, 0
                else
                    abandon()
                    postStatus = actionMessage(message or "post_unconfirmed")
                end
            end
        end
        local active = selected ~= nil
        local items = A.bagItems()
        if picks.waiting then
            if GetTime() > picks.waiting.untilTime or not picks.canPick() or request then
                picks.waiting = nil
            else
                local unlocked = selectedItem(items, picks.waiting)
                if unlocked then
                    return choose(unlocked, true)
                end
            end
        end
        local item = selected and selectedItem(items)
        local available, totalHeld = 0, 0
        if item then
            available, totalHeld = A.postCount(item, items)
            if
                autoQty
                and totalHeld == initialStock
                and not request
                and not T.postingNow()
                and n == autoQty
                and available > n
            then
                autoQty, n, filling = available, available, true
                qty:SetText(tostring(n))
                filling = nil
            end
        end
        local posting = T.postingNow()
        drawBags(items, selected)
        if p.inputsActive ~= active or p.posting ~= posting then
            p.posting = posting
            p.inputsActive = active
            for _, entry in ipairs(inputs) do
                local enabled = active and not posting and (entry ~= copper or U.priceGrid == 1)
                entry:SetEnabled(enabled)
                entry:SetAlpha(enabled and 1 or theme.fieldDisabledAlpha)
            end
            toggle:SetEnabled(active and not posting)
            max:SetEnabled(active and not posting)
            hint:SetShown(not active)
            itemName:SetShown(active)
            inBags:SetShown(active)
        end
        refresh:SetEnabled(active and item and not (posting or checking or request) or false)
        slot:SetEnabled(active and not posting)
        plus:SetShown(not selected)
        picture:SetTexture(selected and S.icon(selected.id) or nil)
        local calc = selected and A.depositFn(selected.id, selected.kind, duration)
        deposit(calc and n > 0 and calc(n) or 0)
        total(n * price)
        -- Show the same live limit used by the posting check, even
        -- when the player is still editing the quantity or price.
        if selected then
            inBags:SetText(
                totalHeld
                        and totalHeld > available
                        and string.format(L("In bags %d  ·  Available %d"), totalHeld, available)
                    or string.format(L("In your bags · %d"), available)
            )
        end
        local valid = item ~= nil and price >= U.priceGrid and n % 1 == 0 and n > 0 and n <= available
        if request and not posting and not valid then
            abandon()
        end
        create:SetEnabled(valid and not checking and T.wayShown() or false)
        local confirm = request and T.pendingPost == request
        create:SetText(L(confirm and "Confirm" or "Create Auction"))
        if not request then
            local message = postStatus
            if selected then
                if not item then
                    message = L("This bag slot changed. Select the item again.")
                elseif checking then
                    message = L("Checking the current price first...")
                elseif A.restricted() then
                    message = L("Trading is temporarily restricted.")
                elseif available <= 0 then
                    message = L("No units available to post yet.")
                elseif n > available or n < 1 then
                    message = string.format(L("Enter a quantity from 1 to %d."), available)
                elseif price < U.priceGrid then
                    message = message or L("Enter a buyout price per item.")
                elseif not T.wayReady() then
                    message = L("The auction house is busy. Try again in a moment.")
                end
            end
            note:SetText(message or "")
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
        empty:SetShown(#data == 0)
        emptyRule:SetShown(#data == 0)
        if #data == 0 then
            empty:SetText(
                L(
                    not selected and "Choose an item from the bags below."
                        or checking and "Checking the current price first..."
                        or check and "No competing auctions."
                        or "Refresh to check current listings."
                )
            )
        end
        draw(data)
    end
    for _, e in ipairs(inputs) do
        e:SetNumeric(true)
        e:SetJustifyH("RIGHT")
        e:SetMaxLetters(e == qty and 9 or e == gold and 9 or 2)
        e:SetScript("OnTextChanged", function(self)
            if filling then
                return
            end
            if self ~= qty then
                edited = true
            else
                autoQty = nil
            end
            postStatus = nil
            if request and not T.postingNow() then
                abandon()
            end
            p.refresh()
        end)
    end
    function p.reset()
        abandon()
        autoQty, picks.at, picks.waiting, initialStock = nil, nil, nil, nil
        selected, checking, edited, postStatus = nil, nil, nil, nil
        filling = true
        menu:Hide()
        for _, fieldBox in ipairs(inputs) do
            fieldBox:SetText("")
        end
        filling = nil
    end
    return p
end

local function mine()
    local p = page()
    ownedCategories(p, "Your auctions", "All Auctions")
    local bids, chosen = false, nil
    local pending, notice, accepted, scope, waiting
    local function clear()
        chosen, accepted, notice = nil, nil, nil
    end
    local function request()
        if not A.isOpen() then
            return
        end
        if not T.wayReady() or F.Scan.blocking() then
            waiting = true
            return
        end
        waiting = nil
        local now = F.Engine.clock()
        pending = now
        local ok, sent = pcall(bids and A.queryBids or A.queryOwned)
        if not ok or not sent then
            pending, notice = nil, L("Auction data unavailable. Try Refresh.")
        elseif bids then
            F.Bids.liveDue = now + F.Bids.LIVE_EVERY
        else
            T.ownedAsked, T.ownedDue = now, now + 60
        end
    end
    function p.open()
        clear()
        scope, pending, waiting = F.Engine.scope(), nil, nil
        request()
    end
    function p.arrived(isBids)
        if bids == isBids then
            pending, waiting = nil, nil
            F.Engine.changed()
        end
    end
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
            bids, p.class, p.offset = i == 2, nil, 0
            p.open()
            p.refresh()
        end)
    end
    local refresh = refreshButton(p.frame, function()
        if not pending and not waiting then
            notice, accepted = nil, nil
            request()
        end
        p.refresh()
    end)
    local refreshWidth = refresh:GetSize()
    local count = label(p.frame, 1061 - refreshWidth, 18, 170)
    count:SetJustifyH("RIGHT")
    count:SetFontObject(UI.theme.tracked("ForeverFlipAuctionCount", 9, UI.theme.rgb.dim))
    local draw = list(
        p,
        245,
        916,
        { { "Item", 0, 498 }, { "Bid price", 498, 172 }, { "Buyout price", 670, 155 }, { "Time left", 825, 91 } },
        function(v)
            clear()
            chosen = v.auction.auctionID
            p.refresh()
        end
    )
    local status = label(p.frame, 247, 692, 717)
    status:SetFontObject(theme.text("ForeverFlipAuctionNotice", 12, colors.muted))
    status:SetWordWrap(false)
    local empty = label(p.listFrame, 14, 108, 888)
    empty:SetJustifyH("CENTER")
    local function feeFor(id)
        local ok, fee = pcall(A.cancelCost, id)
        if ok and U.finite(fee) and fee >= 0 then
            return fee
        end
        if ok and not F.AH.hasCancelCost() then
            return 0
        end
    end
    local cancel = button(p.frame, 976, 687, 185, "Cancel Auction", function()
        if not chosen or bids or scope ~= F.Engine.scope() or not T.wayReady() then
            return
        end
        local ok, auctions = pcall(A.owned)
        local current
        for _, a in ipairs(ok and auctions or {}) do
            if a.auctionID == chosen and T.canCancel(a) then
                current = a
                break
            end
        end
        if not current then
            clear()
            notice = L("This auction is no longer active.")
        else
            local fee = feeFor(chosen)
            if fee == nil then
                notice = L("Auction data unavailable. Try Refresh.")
            elseif fee > 0 and accepted ~= fee then
                accepted, notice = fee, nil
            else
                current.key = A.keyFor(current.id, current.link)
                local sent = T.cancelAuction(current, fee)
                clear()
                notice = sent and L("Cancellation requested. Waiting for the auction house.")
                    or L("Could not cancel this auction. Refresh and try again.")
            end
        end
        p.refresh()
    end)
    function p.refresh()
        if scope ~= F.Engine.scope() then
            p.open()
        end
        if waiting then
            request()
        end
        if pending and F.Engine.clock() - pending > F.Shopping.LOOKUP_TIMEOUT then
            pending, notice = nil, L("Auction data unavailable. Try Refresh.")
        end
        local data = {}
        local selected
        local ok, auctions = pcall(bids and A.bids or A.owned)
        local available = ok and type(auctions) == "table"
        if not available then
            auctions = {}
        end
        p.updateCounts(auctions)
        for _, a in ipairs(auctions) do
            if not p.class or select(12, U.itemInfo(a.id)) == p.class then
                local title = a.id and name(a) or U.linkName(a.link) or L("Loading item data…")
                local left = a.timeLeft and math.ceil(a.timeLeft / 3600) .. " h"
                    or L(({ "Short", "Medium", "Long", "Very long" })[a.band] or "-")
                local price = a.hasBuyout and a.price or a.buyout
                data[#data + 1] = {
                    title .. "  " .. UI.C.dim .. "×" .. (a.qty or 1) .. "|r",
                    money(a.bid or a.minBid),
                    money(price),
                    a.sold and L("Sold") or not bids and not T.canCancel(a) and L("Pending") or left,
                    id = a.id,
                    auction = a,
                    selected = chosen == a.auctionID,
                    title = title,
                    values = { title, a.bid or a.minBid or 0, price or 0, a.timeLeft or a.band or 0 },
                }
                if chosen == a.auctionID and (bids or T.canCancel(a)) then
                    selected = a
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
        if chosen and not selected then
            clear()
        end
        local fee = selected and not bids and feeFor(chosen)
        if fee ~= accepted then
            accepted = nil
        end
        local message = notice
        if not available then
            message = L("Auction data unavailable. Try Refresh.")
        elseif selected and bids then
            message = selected.leading == true and L("You are the highest bidder.")
                or selected.leading == false and L("You have been outbid.")
                or name(selected)
        elseif selected and fee then
            message = accepted
                    and string.format(L("Confirm cancellation • Fee %s • The deposit is lost."), U.money(fee))
                or fee > 0 and string.format(L("Cancel cost besides the deposit: %s."), U.money(fee))
                or L("Cancelling returns the item by mail and forfeits the deposit.")
        elseif selected then
            message = L("Auction data unavailable. Try Refresh.")
        end
        status:SetText(message or (pending or waiting) and L("Waiting for the complete list") or "")
        empty:SetShown(#data == 0)
        empty:SetText(
            not available and L("Auction data unavailable. Try Refresh.")
                or (pending or waiting) and L("Waiting for the complete list")
                or L(bids and "No active bids" or "No active auctions")
        )
        refresh:SetEnabled(not (waiting or pending))
        cancel:SetShown(not bids)
        cancel:SetText(L(accepted and "Confirm" or "Cancel Auction"))
        cancel:SetEnabled(not bids and selected and fee ~= nil and T.wayShown() or false)
        draw(data)
    end
    function p.reset()
        clear()
        pending, waiting = nil, nil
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
    if p.open then
        p.open()
    end
    if p.search then
        p.search()
    else
        p.refresh()
    end
end
F.Engine.listen("houseList", function(isBids)
    if pages.mine and UI.win.view == "mine" then
        pages.mine.arrived(isBids)
    end
end)
F.Engine.listen("houseBrowse", function(rows, first, bidOnly)
    if pages.buy and UI.win.view == "buy" then
        pages.buy.browse(rows, first, bidOnly)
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
