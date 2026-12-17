local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L

-- Only row identifiers survive redraws. Trading and reconciliation never consume these marks.
local tables = setmetatable({}, { __mode = "k" })

function UI.clearMeasures()
    for t in pairs(tables) do
        t.measure = nil
        for _, row in ipairs(t.rows) do
            local mark = rawget(row, "measureMark")
            if mark then
                mark:Hide()
            end
        end
    end
end

local function rowID(t, row)
    if t == UI.lotTable then
        return (row.owner or "") .. ":" .. row.key .. ":" .. row.id
    elseif t == UI.auctionTable or t == UI.undercutTable then
        return (row.auction or row).auctionID
    end
    return row.key or row.id
end

function UI.rangeClick(t, i)
    local m, list = t.measure, t.sorted
    local index = (t.offset or 0) + i
    local key = list[index] and rowID(t, list[index])
    if not key then
        return false
    end
    local shift = IsShiftKeyDown and IsShiftKeyDown()
    local ctrl = IsControlKeyDown and IsControlKeyDown()
    if not shift and not ctrl then
        local had = next(m.ids)
        m.anchor, m.ids = key, {}
        if had then
            UI.refresh()
        end
        return false
    end
    if shift then
        local start = index
        for n, row in ipairs(list) do
            if rowID(t, row) == m.anchor then
                start = n
                break
            end
        end
        if not ctrl then
            m.ids = {}
        end
        for n = math.min(start, index), math.max(start, index) do
            local id = rowID(t, list[n])
            if id then
                m.ids[id] = true
            end
        end
        if start == index then
            m.anchor = key
        end
    else
        m.ids[key] = not m.ids[key] or nil
        m.anchor = key
    end
    UI.refresh()
    return true
end

-- Take quantities and monetary amounts from the full sorted list, not the visible slice.
-- Unknown prices are excluded explicitly. Never add incoming to outgoing money.
function UI.measure(t, filter, label, values, secondLabel)
    tables[t] = true
    if not t.measure or t.measure.filter ~= filter then
        t.measure = { ids = {}, filter = filter }
    end
    local m = t.measure
    local n, qty, amount, second, missing = 0, 0, 0, 0, 0
    local keep = {}
    if next(m.ids) then
        for _, entry in ipairs(t.sorted) do
            local id = rowID(t, entry)
            if m.ids[id] and not keep[id] then
                local units, total, other = values(entry)
                keep[id] = true
                n, qty = n + 1, qty + (units or 0)
                if U.finite(total) then
                    amount = amount + total
                else
                    missing = missing + 1
                end
                second = second + (other or 0)
            end
        end
        m.ids = keep
    end
    for i, row in ipairs(t.rows) do
        local entry = t.sorted[(t.offset or 0) + i]
        local selected = entry and keep[rowID(t, entry)]
        local mark = rawget(row, "measureMark")
        if selected and not mark then
            mark = UI.theme.rect(row, "BACKGROUND", 3, UI.theme.rgb.blue, 0.32)
            mark:SetAllPoints(row)
            row.measureMark = mark
        end
        if mark then
            mark:SetShown(selected == true)
        end
    end
    if n > 0 then
        local summary = string.format(L("Rows %d • units %d"), n, qty)
        summary = summary .. " • " .. L(label) .. " " .. (missing < n and U.plainMoney(amount) or "-")
        if secondLabel then
            summary = summary .. " • " .. L(secondLabel) .. " " .. U.plainMoney(second)
        end
        if missing > 0 then
            summary = summary .. " • " .. string.format(L("%d unpriced"), missing)
        end
        return summary
    end
end

-- Journal and both Analytics pages share a scope without changing the active character.
local function changeScope(scope)
    UI.characterScope = scope
    if UI.overview then
        UI.overview.hour = nil
    end
    UI.journalSelected = nil
    for _, t in ipairs({ UI.lotTable, UI.statsTable, UI.marketTable }) do
        t.offset = 0
    end
    UI.clearMeasures()
    UI.refresh()
end

function UI.characterButton(parent)
    local b = S.button(parent, "This character", 146, function()
        changeScope(not UI.characterScope or nil)
    end)
    UI.tip(
        b,
        "Character",
        "Switch between this character and all characters on this realm. Today uses local time, 7 and 30 days use UTC. Item details cover up to 500 events per character. Ctrl-click a row to toggle it or Shift-click for a range."
    )
    return b
end

function UI.scopeLabel()
    local scope = UI.characterScope
    return not scope and L("This character") or scope == true and L("All characters") or scope:match("[^%-]+$")
end

function UI.nextCharacter()
    local player = F.Engine.owner()
    local nextOne = UI.characterScope == true
    for _, who in ipairs(F.Analytics.characters(true)) do
        if who.owner ~= player then
            if nextOne then
                changeScope(who.owner)
                return
            end
            nextOne = who.owner == UI.characterScope
        end
    end
    changeScope(true)
end
