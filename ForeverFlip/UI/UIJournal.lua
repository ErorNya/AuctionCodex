local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local text = S.text
local button = S.button
local icon = S.icon
local nameOf = S.nameOf
local table_ = S.table_
local rowMoney = S.rowMoney

-- The strategy chips sit above a single card. Reserve its foot for the
-- purchase history (or weekly summary) and the reconciliation and export
-- buttons. An unconfirmed purchase gets a separate row above the card.
local JOURNAL_TOP, JOURNAL_ASK = 38, 70
local JOURNAL_DETAIL = 66
-- The six numeric/text columns after Name in the sketch. Reserve the Loss
-- column whenever fees are present, including lots outside the visible page.
local NO_FEES = { 0, 126.5, 72.5, 116.7, 116.7, 0, 116.7, 107.92, 0 }
local WITH_FEES = { 0, 92, 70, 110, 88, 64, 90, 108, 0 }
local REALM = { 0, 88, 68, 96, 93, 0, 96, 102, 102 }
local REALM_FEES = { 0, 82, 64, 88, 84, 64, 85, 95, 98 }
local HOUSES = { "Alliance", "Horde", "Neutral", "Server", "Unknown" }
function UI.createJournal(p)
    UI.journalPage = p
    UI.unknownText = text(p, "GameFontHighlightSmall")
    UI.unknownText:SetPoint("TOPLEFT", p, "TOPLEFT", 4, -JOURNAL_TOP)
    UI.unknownText:SetPoint("TOPRIGHT", p, "TOPRIGHT", -290, -JOURNAL_TOP)
    UI.unknownText:SetJustifyH("LEFT")
    UI.unknownText:SetSpacing(2)
    UI.unknownNo = button(p, "Not bought", 130, function()
        if not UI.characterScope then
            F.Trade.settle(1, false)
        end
    end)
    UI.unknownNo:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -JOURNAL_TOP)
    UI.unknownYes = button(p, "It was bought", 130, function()
        if not UI.characterScope then
            F.Trade.settle(1, true)
        end
    end)
    UI.unknownYes:SetPoint("RIGHT", UI.unknownNo, "LEFT", -UI.PAGE_GAP, 0)
    -- Every purchase and what became of it: what it cost, what its posts lost, what it sold for.
    UI.journalList = CreateFrame("Frame", nil, p)
    UI.journalList.footerHeight = UI.PAGE_ROW + JOURNAL_DETAIL + UI.PAGE_GAP
    UI.theme.panel(UI.journalList, UI.theme.rgb.panel, UI.theme.rgb.line)
    UI.lotTable = table_(
        UI.journalList,
        {
            { "Name" },
            { "Strategy", 92 },
            { "Sold", 70 }, -- "4878/5148" fits
            { "Buy at", 110 },
            { "Cost", 88 },
            {
                "Lost",
                64,
                nil,
                "Lost deposits and cancellation fees. ~ includes estimates or charges without a surviving journal entry.",
            },
            { "Sold for", 90 },
            {
                "Profit",
                108,
                nil,
                "Unconfirmed: some vendor stock is absent from bags, but no sale was recorded. It may be elsewhere; no revenue is invented.",
            },
            { "Character", 102 },
        },
        12,
        function(r)
            if r.lotID and r.key then
                UI.journalSelected = { id = r.lotID, key = r.key, owner = rawget(r, "lotOwner") }
                UI.refreshJournal()
            end
        end,
        nil,
        UI.PAGE_SIZE
    )
    -- Some saved lots have only a plain name. A live item link still
    -- supplies its own quality colour when one is available.
    for _, row in ipairs(UI.lotTable.rows) do
        row.name:SetTextColor(118 / 255, 199 / 255, 77 / 255)
        -- Loss and profit use coloured inline amounts or status text.
        for i = 3, 7 do
            local price = row.cols[i]
            price.columnLift = i == 7 and 0 or i == 5 and -0.35 or 0.82
            price:SetPoint("RIGHT", row, "RIGHT", price.ffRight, price.columnLift)
        end
    end
    -- The movements scroll independently of the table above them.
    UI.journalHistoryFrame = CreateFrame("Frame", nil, UI.journalList)
    UI.journalHistoryFrame:SetPoint("BOTTOMLEFT", UI.journalList, "BOTTOMLEFT", 0, UI.PAGE_ROW + UI.PAGE_GAP)
    UI.journalHistoryFrame:SetPoint("BOTTOMRIGHT", UI.journalList, "BOTTOMRIGHT", 0, UI.PAGE_ROW + UI.PAGE_GAP)
    UI.journalHistoryFrame:SetHeight(JOURNAL_DETAIL)
    UI.journalHistory = UI.scrollText(UI.journalHistoryFrame, 4, 8, 8, nil, 14, 12)
    local note = UI.theme.text("ForeverFlipJournalHistory", 11, UI.theme.rgb.soft)
    for _, line in ipairs(UI.journalHistory.rowTexts) do
        line:SetFontObject(note)
    end
    local actions = CreateFrame("Frame", nil, UI.journalList)
    actions:SetPoint("BOTTOMLEFT", UI.journalList, "BOTTOMLEFT", 12, 7)
    actions:SetPoint("BOTTOMRIGHT", UI.journalList, "BOTTOMRIGHT", -12, 7)
    actions:SetHeight(UI.PAGE_ROW)
    UI.exportButton = button(actions, "Export CSV", 120, function()
        UI.showExport()
    end)
    UI.journalResolve = {}
    local function resolve(state)
        local pick = UI.journalSelected
        if UI.characterScope or not pick or pick.owner then
            return
        end
        local c = F.Engine.char()
        local lot, older
        for _, candidate in ipairs(F.Data.lots(c)) do
            if candidate.id == pick.id and candidate.key == pick.key then
                lot = candidate
                break
            end
            if candidate.key == pick.key and (candidate.left or 0) > 0 then
                older = candidate
            end
        end
        -- A lot is resolved once: a second Vendor sold would book its units again.
        if not lot or lot.reconciled then
            return
        end
        if state == "vendor" then
            -- The sale is booked on the item's oldest open lots first (F.Data.sale): with an older
            -- purchase still open it would empty that one, not the lot chosen here.
            if older then
                F.Engine.notify("older_lot")
                return
            end
            local item = U.parseKey(lot.key)
            -- What a merchant really paid (buyback list), else the client's price without the
            -- safety margin of deal estimates: the money that came in.
            local price = item and F.AH.vendorPrice(item.id, true)
            if not price or lot.left <= 0 then
                return
            end
            F.Trade.onVendorSale(lot.key, lot.left, price)
        end
        lot.reconciled = state
        F.Engine.changed()
        UI.refreshJournal()
    end
    local left = {}
    for _, spec in ipairs({
        { "Vendor sold", "vendor" },
        { "Still held", "held" },
        { "Sold outside addon", "external" },
    }) do
        local b = button(actions, spec[1], 130, function()
            resolve(spec[2])
        end)
        UI.journalResolve[spec[2]] = b
        left[#left + 1] = b
    end
    UI.journalScope = UI.characterButton(actions)
    UI.journalCharacter = button(actions, "Next character", 150, UI.nextCharacter)
    UI.journalCharacter:SetPoint("BOTTOMLEFT", actions, "BOTTOMLEFT")
    UI.journalHouseButton = button(actions, "All houses", 105, function()
        local index = 0
        for i, house in ipairs(HOUSES) do
            if UI.journalHouse == house then
                index = i
            end
        end
        UI.journalHouse = HOUSES[index + 1]
        UI.journalSelected = nil
        UI.lotTable.offset = 0
        UI.refresh()
    end)
    UI.buttonRow(actions, left, { UI.journalHouseButton, UI.journalScope, UI.exportButton })
    UI.placeJournalLines(false)
end

function UI.placeJournalLines(ask)
    UI.journalList:ClearAllPoints()
    UI.journalList:SetPoint("TOPLEFT", UI.journalPage, "TOPLEFT", 0, -(ask and JOURNAL_ASK or JOURNAL_TOP))
    UI.journalList:SetPoint("BOTTOMRIGHT", UI.journalPage, "BOTTOMRIGHT", 0, UI.PAGE_GAP)
end

-- Each line is one observed movement, with the purchase's original intent kept on the buy.
-- Old aggregate totals are never presented as invented historical transactions.
function UI.lotHistory(lot)
    local lines = { nameOf(lot.key or "", nil, lot.name) }
    if lot.character then
        lines[1] = lot.character .. " • " .. lines[1]
    end
    if lot.historyIncomplete then
        lines[#lines + 1] = L("History incomplete: older movements were not retained; totals may include them.")
    end
    local labels = {
        sell = "Auction sale",
        vendor = "Vendor sale",
        post = "Listed",
        cancel = "Cancelled",
        expired = "Expired",
        ["return"] = "Returned",
        loss = "Holding loss",
        disenchant = "Disenchanted",
        craft = "Used in a craft",
    }
    local chains = {}
    if lot.chain then
        chains[1] = lot.chain
    end
    for _, e in ipairs(lot.events or {}) do
        local label = L(labels[e.kind] or "Purchase")
        if e.chain and e.chain ~= chains[#chains] then
            chains[#chains + 1] = e.chain
        end
        if e.kind == "buy" and (e.source == "disenchant" or e.source == "craft") then
            label = L(e.source == "disenchant" and "Made by disenchanting" or "Made by crafting")
        elseif e.kind == "buy" then
            label = L(e.source == "buyer_invoice" and "Purchase confirmed by mail" or e.bid and "Bid won" or "Buyout")
                .. " • "
                .. L(
                    e.mode == "vendor" and "intended for vendor"
                        or e.mode == "flip" and lot.strategy == "median" and "intended for a market reset"
                        or e.mode == "flip" and lot.strategy == "transfer" and "intended for the other auction house"
                        or e.mode == "flip" and "intended for resale"
                        or e.mode == "disenchant" and "intended for disenchanting"
                        or e.mode == "shop" and "from the shopping list"
                        or "purchase intent unknown"
                )
        end
        local detail = string.format(
            "%s • %s • %d × • %s%s",
            e.at and U.stamp(e.at) or "?",
            label,
            e.qty or 0,
            e.estimated and "~" or "",
            U.money(e.amount or 0)
        )
        if e.kind == "post" and e.deposit then
            detail = detail .. " • " .. string.format(L("deposit %s (held)"), U.money(e.deposit))
        elseif e.kind == "return" and e.accounted then
            detail = detail .. " • " .. L("loss already recorded")
        end
        lines[#lines + 1] = detail
    end
    if lot.reconciled then
        local label = lot.reconciled == "vendor" and "Vendor sold"
            or lot.reconciled == "held" and "Still held"
            or "Sold outside addon"
        lines[#lines + 1] = L(label)
    end
    local c = lot.characterData or F.Engine.char()
    for _, id in ipairs(chains) do
        lines[#lines + 1] = UI.chainSummary(c, id, lot.characterLots)
    end
    return lines
end

-- One line on a chain purchase -> craft or disenchant -> sale: what the materials cost, what
-- the products brought so far and the profit (final once every product is sold).
function UI.chainSummary(char, id, lots)
    local p = F.Data.chainProfit(char, id, lots)
    if not p then
        return L("Chain no longer kept.")
    end
    return string.format(
        L(
            p.done and "Chain (%s): cost %s, products brought %s, profit %s"
                or "Chain (%s): cost %s, products brought %s so far, profit %s (%d unsold)"
        ),
        L(p.op == "disenchant" and "disenchant" or "craft"),
        U.money(p.cost),
        U.money(p.received - p.lost),
        U.money(p.profit),
        p.left
    )
end

local function lotProfit(lot)
    -- Converted units passed their cost to the chain's products.
    if lot.left <= 0 then
        return lot.received + (lot.convertedCost or 0) - lot.cost - (lot.lost or 0)
    end
end

local function unitCost(lot)
    return math.floor(lot.cost / math.max(lot.qty, 1) + 0.5)
end

function UI.lotRow(lot)
    return {
        sold = string.format("%d/%d", lot.sold, lot.qty),
        each = unitCost(lot),
        profit = lotProfit(lot),
        closed = lot.left <= 0,
    }
end

UI.lotKind = F.Analytics.lotKind

-- A purchase may combine fills. Do not assign a mixed lot to a single house.
local function purchaseHouse(lot, houses)
    local side = houses[lot.id]
    for _, event in ipairs(lot.events or {}) do
        if event.kind == "buy" and event.scope then
            local house = F.Analytics.house(event)
            side = side and side ~= house and "Unknown" or house
        end
    end
    return side or "Unknown"
end

-- Check all uses the same filter. Only the page needs counts and bag reconciliation.
function UI.journalLots(counts, pending)
    local view = UI.journalFilter or "all"
    local out = {}
    local scope = UI.characterScope
    if counts then
        counts.all = 0
    end
    for _, who in ipairs(F.Analytics.characters(scope)) do
        local c, houses = who.data, {}
        local lots = F.Analytics.lots(c, scope)
        if UI.journalHouse then
            for _, e in ipairs(c.journal or {}) do
                if e.kind == "buy" and e.scope then
                    local side = F.Analytics.house(e)
                    for _, ref in ipairs(e.lots or {}) do
                        local known = houses[ref.id]
                        houses[ref.id] = known and known ~= side and "Unknown" or side
                    end
                end
            end
        end
        for _, lot in ipairs(lots) do
            if not UI.journalHouse or purchaseHouse(lot, houses) == UI.journalHouse then
                local kind = (counts or view ~= "all") and UI.lotKind(lot)
                if counts then
                    counts.all = counts.all + 1
                    counts[kind] = (counts[kind] or 0) + 1
                end
                if not scope and pending and lot.mode == "vendor" and not lot.reconciled then
                    pending[lot.key] = (pending[lot.key] or 0) + lot.left
                end
                if view == "all" or kind == view then
                    if scope then
                        out[#out + 1] = setmetatable({
                            owner = who.owner,
                            character = who.name,
                            characterData = c,
                            characterLots = lots,
                        }, { __index = lot })
                    else
                        out[#out + 1] = lot
                    end
                end
            end
        end
    end
    return out
end

function UI.journalCounts(counts)
    if not counts then
        counts = {}
        UI.journalLots(counts)
    end
    local changed
    for _, c in ipairs(UI.categories or {}) do
        for _, sub in ipairs(c.subs or {}) do
            for _, k in ipairs(sub.kids or {}) do
                local id = k.id and k.id:match("^journal:(.+)$")
                if id and UI.theme and UI.theme.chipCount then
                    local n = counts[id] or 0
                    changed = changed or rawget(k, "ffCount") ~= n
                    k.ffCount = n
                    UI.theme.chipCount(k, n)
                end
            end
        end
    end
    -- A count that grew widens its chip: the row is laid out again.
    if changed and UI.menuGroup then
        UI.layoutMenu(UI.menuGroup, UI.menuId, true)
    end
end

local function sortValue(lot, column)
    if column == 1 then
        return nameOf(lot.key or "", nil, lot.name)
    end
    if column == 2 then
        local st = F.STRATEGY[UI.lotKind(lot)]
        return st and st.order or 99
    end
    if column == 3 then
        return lot.sold
    end
    if column == 4 then
        return unitCost(lot)
    end
    if column == 5 then
        return lot.cost
    end
    if column == 6 then
        return lot.lost or 0
    end
    if column == 7 then
        return lot.received
    end
    if column == 8 then
        return lotProfit(lot)
    end
    if column == 9 then
        return lot.character
    end
end

function UI.refreshJournal()
    local scope = UI.characterScope
    UI.journalScope:SetText(UI.scopeLabel())
    UI.journalCharacter:SetShown(not not scope)
    UI.journalHouseButton:SetText(L(UI.journalHouse or "All houses"))
    local s = F.Analytics.summary(7, scope)
    local summary = string.format(
        L("Last 7 days: spent %s • received %s • profit of closed sales %s\nIn stock (bought, not sold yet): %s"),
        U.noteMoney(s.spent),
        U.noteMoney(s.earned),
        U.noteMoney(s.profit),
        U.noteMoney(s.held)
    )
    local c = F.Engine.char()
    local u = not scope and c.unknown and c.unknown[1] or nil
    if u then
        UI.unknownText:SetText(
            string.format(
                L('Unconfirmed purchase: %d x %s for %s. Check the chat for "You won an auction".'),
                u.qty,
                u.name,
                U.money(u.cost)
            )
        )
        UI.unknownYes:Show()
        UI.unknownNo:Show()
    else
        UI.unknownText:SetText("")
        UI.unknownYes:Hide()
        UI.unknownNo:Hide()
    end
    UI.placeJournalLines(u ~= nil)
    local counts, held, pending = {}, {}, {}
    local lots = UI.journalLots(counts, pending)
    UI.journalCounts(counts)
    if not scope then
        for _, item in ipairs(F.AH.merchantItems()) do
            held[item.key] = (held[item.key] or 0) + item.count
        end
    end
    local selected, fees
    for _, lot in ipairs(lots) do
        if (lot.lost or 0) > 0 then
            fees = true
        end
        local pick = UI.journalSelected
        if pick and lot.id == pick.id and lot.key == pick.key and pick.owner == lot.owner then
            selected = lot
        end
    end
    if not scope and UI.lotTable.sortIndex == 9 then
        UI.lotTable.sortIndex = nil
    end
    local loss = fees or UI.lotTable.sortIndex == 6
    local widths = scope and (loss and REALM_FEES or REALM) or (loss and WITH_FEES or NO_FEES)
    UI.lotTable.columnWidths(widths)
    if not selected then
        UI.journalSelected = nil
    end
    local week = {}
    for line in summary:gmatch("[^\n]+") do
        week[#week + 1] = line
    end
    week[#week + 1] = UI.C.dim .. L("Click a purchase for its history.") .. "|r"
    week[#week + 1] = L("Daily totals in UTC • events in local time • CSV up to 500 events per character")
    -- Keep secondary actions on the card's surface. Give a reconciliation
    -- its normal button face only while a purchase can be resolved.
    local enabled = not scope and selected ~= nil and not selected.reconciled
    for _, b in pairs(UI.journalResolve or {}) do
        b:SetShown(not scope)
        b:SetEnabled(enabled)
        b.ffSlice:set(enabled and "btn-gray" or "chip")
    end
    UI.exportButton.ffSlice:set("tab-active")
    table.sort(lots, function(a, b)
        if (a.at or 0) ~= (b.at or 0) then
            return (a.at or 0) > (b.at or 0)
        end
        if a.owner ~= b.owner then
            return a.owner < b.owner
        end
        return a.id > b.id
    end)
    if UI.journalHouse then
        week[1] = L("Filtered by purchase house. CSV uses the house recorded on each event.")
        week[2] = #lots > 0 and date("%Y-%m-%d", lots[#lots].at or 0) .. " – " .. date("%Y-%m-%d", lots[1].at or 0)
            or "-"
    end
    lots = UI.lotTable.sort(lots, sortValue)
    local measured = UI.measure(
        UI.lotTable,
        (UI.journalFilter or "all") .. (UI.journalHouse or ""),
        "Cost",
        function(lot)
            return lot.qty, lot.cost, lot.received
        end,
        "Received"
    )
    local lines = selected and UI.lotHistory(selected) or week
    if measured then
        table.insert(lines, 1, measured)
    end
    UI.journalHistory.set(
        lines,
        measured or selected and ((selected.owner or "") .. ":" .. selected.key .. ":" .. selected.id) or "week"
    )
    local keys = {}
    for _, lot in ipairs(lots) do
        if (lot.lost or 0) > 0 then
            local owner = lot.characterData or c
            keys[owner] = keys[owner] or {}
            table.insert(keys[owner], lot.key)
        end
    end
    local losses = {}
    for owner, items in pairs(keys) do
        losses[owner] = F.Data.lossEvidenceFor(owner, items)
    end
    for i, r in ipairs(UI.lotTable.rows) do
        local lot = lots[i]
        if lot then
            local row = UI.lotRow(lot)
            local item = U.parseKey(lot.key or "")
            UI.bindRowItem(r, lot.key)
            r.lotID = lot.id
            r.lotOwner = lot.owner
            r.cols[8]:SetText(lot.character or "")
            r.icon:SetTexture(icon(item and item.id))
            r.name:SetText(nameOf(lot.key or "", nil, lot.name))
            local st = F.STRATEGY[UI.lotKind(lot)]
            r.cols[1]:SetText(st and L(st.label) or "-")
            r.cols[2]:SetText(lot.sold == lot.qty and tostring(lot.sold) or row.sold)
            r.cols[3]:SetText(rowMoney(row.each))
            r.cols[4]:SetText(rowMoney(lot.cost))
            local personal = losses[lot.characterData or c]
            local evidence = personal and personal[lot.key]
            local approximate = evidence and (evidence.estimated > 0 or evidence.unattributed > 0)
            r.cols[5]:SetText(
                (lot.lost or 0) > 0
                        and (UI.C.warn .. (approximate and "~" or "") .. rowMoney(lot.lost, U.money) .. "|r")
                    or "-"
            )
            r.cols[6]:SetText(lot.sold > 0 and rowMoney(lot.received) or "-")
            if row.profit then
                r.cols[7]:SetText((approximate and (lot.lost or 0) > 0 and "~" or "") .. UI.signed(row.profit))
            elseif lot.reconciled then
                local label = lot.reconciled == "vendor" and "Vendor sold"
                    or lot.reconciled == "held" and "Still held"
                    or "Sold outside addon"
                r.cols[7]:SetText(UI.C.info .. L(label) .. "|r")
            elseif lot.mode == "vendor" and (held[lot.key] or 0) < (pending[lot.key] or 0) then
                r.cols[7]:SetText(UI.C.warn .. L("Unconfirmed") .. "|r")
            else
                r.cols[7]:SetText(UI.C.dim .. string.format(L("%d in stock"), lot.left) .. "|r")
            end
            r.selected:SetShown(selected == lot)
            r:Show()
        else
            UI.bindRowItem(r)
            r.lotID, r.lotOwner = nil, nil
            r:Hide()
        end
    end
    local empty = UI.lotTable.empty
    if #lots == 0 then
        empty:SetText(L("No trades yet."))
        empty:Show()
    else
        empty:Hide()
    end
end

-- /ff dump: how the auction house window is built, frame by frame: name, type, size, anchors,
-- strata and level, and every texture (atlas or file, coordinates, colour, layer, size, anchors)
-- and text (font, size, colour, justification, anchors). Shown in a box to copy, to rebuild
-- Forever Flip's window with the same sizes, distances, fonts and colours.
local function num(v)
    v = tonumber(v)
    if not v then
        return "?"
    end
    if v == math.floor(v) then
        return tostring(v)
    end
    return string.format("%.2f", v)
end

local function pointsOf(region)
    local out = {}
    if not region.GetNumPoints then
        return ""
    end
    for i = 1, region:GetNumPoints() do
        local ok, point, rel, relPoint, x, y = pcall(region.GetPoint, region, i)
        if ok and point then
            local relName = rel and (rel.GetDebugName and rel:GetDebugName() or rel.GetName and rel:GetName())
                or "parent"
            out[#out + 1] =
                string.format("%s>%s.%s(%s,%s)", point, tostring(relName), tostring(relPoint), num(x), num(y))
        end
    end
    return table.concat(out, " ")
end

local function regionLine(region, indent)
    local kind = region.GetObjectType and region:GetObjectType()
    local name = region.GetDebugName and region:GetDebugName() or "?"
    name = name:gsub("^AuctionHouseFrame%.?", "AH.")
    local w, h = 0, 0
    if region.GetSize then
        w, h = region:GetSize()
    end
    local parts = { indent .. kind .. " " .. name, "size " .. num(w) .. "x" .. num(h) }
    if region.IsShown and not region:IsShown() then
        parts[#parts + 1] = "hidden"
    end
    if kind == "Texture" then
        local atlas = region.GetAtlas and region:GetAtlas()
        parts[#parts + 1] = atlas and ("atlas " .. atlas) or ("file " .. tostring(region:GetTexture()))
        local c = { region:GetTexCoord() }
        for i, v in ipairs(c) do
            c[i] = num(v)
        end
        parts[#parts + 1] = "coords " .. table.concat(c, ",")
        local layer, sub = region:GetDrawLayer()
        parts[#parts + 1] = "layer " .. tostring(layer) .. ":" .. tostring(sub)
        local r, g, b, a = region:GetVertexColor()
        parts[#parts + 1] = "color " .. num(r) .. "," .. num(g) .. "," .. num(b) .. "," .. num(a)
        parts[#parts + 1] = "blend " .. tostring(region:GetBlendMode())
    elseif kind == "FontString" then
        local path, size, flags = region:GetFont()
        local r, g, b, a = region:GetTextColor()
        local object = region.GetFontObject and region:GetFontObject()
        parts[#parts + 1] = string.format("text '%s'", tostring(region:GetText()))
        parts[#parts + 1] = "font "
            .. tostring(object and object.GetName and object:GetName() or "")
            .. " "
            .. tostring(path)
            .. " "
            .. num(size)
            .. " "
            .. tostring(flags)
        parts[#parts + 1] = "color " .. num(r) .. "," .. num(g) .. "," .. num(b) .. "," .. num(a)
        parts[#parts + 1] = "justify " .. tostring(region:GetJustifyH()) .. "/" .. tostring(region:GetJustifyV())
        local layer = region:GetDrawLayer()
        parts[#parts + 1] = "layer " .. tostring(layer)
    end
    parts[#parts + 1] = "at " .. pointsOf(region)
    return table.concat(parts, " | ")
end

local function dumpFrame(frame, depth, out, limit)
    if #out >= limit or depth > 7 then
        return
    end
    local indent = string.rep("  ", depth)
    local w, h = frame:GetSize()
    local name = (frame.GetDebugName and frame:GetDebugName() or "?"):gsub("^AuctionHouseFrame%.?", "AH.")
    out[#out + 1] = string.format(
        "%s%s %s | size %sx%s | %s | strata %s level %s | at %s",
        indent,
        tostring(frame:GetObjectType()),
        name,
        num(w),
        num(h),
        frame:IsShown() and "shown" or "hidden",
        tostring(frame:GetFrameStrata()),
        num(frame:GetFrameLevel()),
        pointsOf(frame)
    )
    if not frame:IsShown() and depth > 1 then
        return -- hidden branches (other tabs) only by their own line
    end
    for _, region in ipairs({ frame:GetRegions() }) do
        if #out >= limit then
            return
        end
        local ok, line = pcall(regionLine, region, indent .. "  ")
        out[#out + 1] = ok and line or (indent .. "  ? " .. tostring(line))
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        dumpFrame(child, depth + 1, out, limit)
    end
end

function UI.dumpAuctionHouse()
    local out = {}
    local root = AuctionHouseFrame
    if type(root) ~= "table" or not root.GetChildren then
        return "The auction house window is not open."
    end
    out[#out + 1] = string.format(
        "Forever Flip %s dump of the auction house window (UI scale %s)",
        F.Util.brand(F.version),
        num(UIParent and UIParent:GetEffectiveScale() or 1)
    )
    local ok, err = pcall(dumpFrame, root, 0, out, 4000)
    if not ok then
        out[#out + 1] = "error: " .. tostring(err)
    end
    if #out >= 4000 then
        out[#out + 1] = "(cut at 4000 lines)"
    end
    return table.concat(out, "\n")
end

function UI.showDump()
    UI.showText(L("Auction house window: press Ctrl+C to copy, then paste it into the message."), UI.dumpAuctionHouse())
end

-- CSV export: the journal of the character in a text box to copy (Ctrl+A, Ctrl+C).
function UI.showExport()
    UI.showText(
        L("Journal as CSV: press Ctrl+A, then Ctrl+C to copy."),
        F.Analytics.csv(UI.characterScope, UI.journalHouse)
    )
end

-- A window with a text to copy, or (with onImport) a box to paste into and an Import button.
function UI.showText(title, value, onImport)
    local w = UI.exportFrame
    if not w then
        w = CreateFrame("Frame", "ForeverFlipExport", UIParent)
        w:SetSize(640, 420)
        UI.scaleWindow(w, 640, 420)
        w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        w:SetFrameStrata("DIALOG")
        local bg = w:CreateTexture(nil, "BACKGROUND")
        bg:SetColorTexture(0.05, 0.05, 0.06, 0.95)
        bg:SetAllPoints()
        UI.skin("window", w, bg)
        UI.padWindow(w)
        w.title = text(w, "GameFontNormal")
        w.title:SetPoint("TOPLEFT", w, "TOPLEFT", 12, -63)
        w.title:SetText(L("Journal as CSV: press Ctrl+A, then Ctrl+C to copy."))
        w.close = UI.closeControl(w)
        local editor = CreateFrame("Frame", nil, w)
        editor:SetPoint("TOPLEFT", w, "TOPLEFT", 9, -84)
        editor:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -10, 10)
        UI.theme.editor(editor)
        local scroll = CreateFrame("ScrollFrame", nil, w, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", editor, "TOPLEFT", 5, -5)
        scroll:SetPoint("BOTTOMRIGHT", editor, "BOTTOMRIGHT", -24, 5)
        w.box = CreateFrame("EditBox", nil, scroll)
        w.box:SetMultiLine(true)
        w.box:SetAutoFocus(false)
        w.box:SetFontObject(ChatFontNormal or "GameFontHighlightSmall")
        w.box:SetWidth(584)
        w.box:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
        w.box:SetScript("OnEscapePressed", function()
            w:Hide()
        end)
        scroll:SetScrollChild(w.box)
        UI.skin("scrollbar", rawget(scroll, "ScrollBar"))
        UI.exportFrame = w
    end
    if not rawget(w, "import") then
        w.import = button(w, "Import", 110, function()
            if w.onImport and w.onImport(w.box:GetText()) then
                w:Hide()
            end
        end)
        w.import:SetPoint("TOPRIGHT", w.close, "TOPLEFT", -6, 0)
    end
    w.title:SetText(title)
    w.onImport = onImport
    if onImport then
        w.import:Show()
    else
        w.import:Hide()
    end
    w.box:SetText(value or "")
    w:Show()
    w.box:SetFocus()
    w.box:HighlightText()
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.dumpFrame = dumpFrame
UI.common.num = num
UI.common.pointsOf = pointsOf
UI.common.regionLine = regionLine
