-- Auction Codex window: the Between houses page (F.Transfer), the trip from the faction's auction
-- house to the neutral one and back.
local UI = AuctionCodex.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local button = S.button
local text = S.text
local table_ = S.table_
local icon = S.icon

local SIDE_NAMES = { Alliance = "Alliance AH", Horde = "Horde AH", Neutral = "Neutral AH" }

local function houseOf(scope)
    local side = scope and scope:match("%-(%a+)$")
    return side and L(SIDE_NAMES[side] or side) or "?"
end

-- Between houses
local ROWS = 11
local state = { direction = "out" }
UI.transferState = state

function UI.createTransfer(p)
    state.summary = UI.strategySummary(p, { "Deals", "All: cost", "Profit", "Sells there" })
    state.insight = UI.buildInsight(p, UI.DEAL_ACTIONS + 9)
    local head = CreateFrame("Frame", nil, p)
    -- Keep the route and direction control in the same hint strip as other deal pages.
    local hintBottom = UI.DEAL_ACTIONS + 9 + UI.DEAL_DETAIL + 2
    head:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, hintBottom)
    head:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, hintBottom)
    head:SetHeight(UI.DEAL_HINT)
    state.route = text(head, "GameFontNormalSmall")
    state.route:SetPoint("LEFT", head, "LEFT", 6, 0)
    state.route:SetWordWrap(false)
    state.totals = text(head, "GameFontHighlightSmall")
    state.totals:SetPoint("LEFT", state.route, "RIGHT", 16, 0)
    state.totals:SetPoint("RIGHT", head, "RIGHT", -170, 0)
    state.totals:SetWordWrap(false)
    state.totals:SetJustifyH("LEFT")
    state.swap = button(head, "Other direction", 150, function()
        state.direction = state.direction == "out" and "back" or "out"
        UI.refresh()
    end)
    state.swap:SetPoint("RIGHT", head, "RIGHT", -12, 0)

    local area = CreateFrame("Frame", nil, p)
    -- The route summary leaves the same fractional table origin as the
    -- strategy totals. Its insight card already has its own clearance.
    area.hintGap = 0
    area:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -UI.KPI_HEIGHT - UI.PAGE_GAP)
    area:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, hintBottom + UI.DEAL_HINT + 9)
    state.table = table_(
        area,
        {
            { "Name" },
            { "Qty", 60, nil, "How many to take; under way, bought of how many." },
            {
                "Buy up to",
                90,
                nil,
                "The most to pay each and still make 25% after the other house's cut and deposit.",
            },
            { "Sells there", 90, nil, "The usual price at the house you sell in." },
            { "Profit", 90 },
        },
        ROWS,
        function(row)
            state.selected = row.key
            UI.refresh()
        end,
        nil,
        UI.PAGE_SIZE
    )

    local bar = UI.dealActionBar(p, state.insight)
    state.help = bar.text
    state.help:ClearAllPoints()
    state.help:SetPoint("TOPLEFT", bar, "TOPLEFT", 8, -8)
    state.help:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -300, -8)
    state.help:SetJustifyH("LEFT")
    state.help:SetFontObject(UI.theme.text("CodexRouteHelp", 11, UI.theme.rgb.muted))
    state.help:SetSpacing(2)
    state.take = UI.strategyAction(bar, "Take this trip", function()
        if F.Transfer.start(state.direction) then
            UI.refresh()
        end
    end)
    state.take:SetPoint("RIGHT", bar, "RIGHT", -7, 0)
    state.check = button(bar, "Check prices", 130, function()
        F.Deals.startBatch("shop", F.Transfer.wanted(), true)
        UI.show("shop")
    end)
    state.cancel = button(bar, "End the trip", 130, function()
        F.Transfer.cancel()
        UI.refresh()
    end)
    state.cancel:SetPoint("RIGHT", bar, "RIGHT", -7, 0)
    state.check:SetPoint("RIGHT", state.cancel, "LEFT", -9, 0)
    for _, action in ipairs({ state.take, state.check, state.cancel }) do
        action.labelHeight = 33
        action:SetHeight(33)
    end
    UI.theme.variant(state.take, "primary", true)
    UI.theme.variant(state.check, "primary", true)
end

local function lines()
    local trip = F.Transfer.trip()
    if not trip then
        local plan = F.Transfer.plan(state.direction)
        return plan and plan.lines or {}, plan
    end
    local out = {}
    for key, e in pairs(trip.items) do
        out[#out + 1] = {
            key = key,
            name = e.name,
            qty = e.qty,
            bought = e.bought,
            max = e.max,
            sell = e.sell,
            profit = e.profit or math.floor((e.net - e.max) * e.qty),
        }
    end
    table.sort(out, function(a, b)
        return a.key < b.key
    end)
    return out, trip
end

local function age(scope)
    local at = F.Transfer.scannedAt(scope)
    return houseOf(scope) .. ": " .. (at and UI.age(at) or L("never scanned"))
end

-- Count the same transfer lines the visible page will display.
function UI.transferCount()
    -- Avoid populating the Advisor cache before both houses have data.
    local from, to = F.Transfer.houses(state.direction)
    if not F.Transfer.trip() and (not from or not F.Transfer.scannedAt(from) or not F.Transfer.scannedAt(to)) then
        return 0
    end
    local rows = lines()
    return #rows
end

function UI.refreshTransfer()
    local list, plan = lines()
    local trip = F.Transfer.trip()
    local t = state.table
    local shown = t.sort(list, function(e, column)
        local item = U.parseKey(e.key)
        local stored = item and e.name ~= "item:" .. item.id and e.name or nil
        return ({ S.nameOf(e.key, nil, stored), e.qty, e.max, e.sell, e.profit })[column]
    end)
    local preview, cost, profit, sale = shown[1], 0, 0, 0
    for _, e in ipairs(list) do
        if e.key == state.selected then
            preview = e
        end
        cost = cost + e.max * e.qty
        profit = profit + e.profit
        sale = sale + e.sell * e.qty
    end
    state.summary(#list, cost, profit, sale)
    UI.previewMarket(
        state.insight,
        preview and preview.key,
        preview and preview.max,
        not preview or preview.key ~= state.selected
    )
    for i, r in ipairs(t.rows) do
        local e = shown[i]
        if e then
            local item = U.parseKey(e.key)
            UI.bindRowItem(r, e.key)
            r.selected:SetShown(e.key == state.selected)
            r.icon:SetTexture(icon(item.id))
            r.name:SetText(S.nameOf(e.key, nil, e.name ~= "item:" .. item.id and e.name or nil))
            r.cols[1]:SetText(trip and e.bought .. " / " .. e.qty or tostring(e.qty))
            r.cols[2]:SetText(U.money(e.max))
            r.cols[3]:SetText(U.money(e.sell))
            r.cols[4]:SetText(UI.C.good .. U.money(e.profit) .. "|r")
            r:Show()
        else
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    state.swap:SetShown(not trip)
    state.cancel:SetShown(trip ~= nil)
    state.check:SetShown(trip ~= nil)
    state.check:SetEnabled(#F.Transfer.wanted() > 0 and F.AH.isOpen())
    state.take:SetShown(not trip)
    state.take:SetEnabled(#list > 0)
    if not plan then
        state.route:SetText(L("This server has one auction house."))
        state.totals:SetText("")
        state.help:SetText("")
    else
        state.route:SetText(houseOf(plan.from) .. "  >  " .. houseOf(plan.to))
        state.totals:SetText(
            trip and L("Trip under way.")
                or string.format(
                    L("Spend %s, expect %s, %d bag slots."),
                    U.money(plan.cost),
                    UI.C.good .. U.money(plan.profit) .. "|r",
                    plan.slots
                )
        )
        local here = F.Engine.scope()
        local help
        if not trip and #list == 0 then
            help = L("Check bag space and spending limits. Buy prices must be at most a day old.")
        elseif not trip then
            help = L("Take this trip: its items become shopping deals at the house you buy in.")
        elseif here == trip.from then
            help = L("Buy here: Check prices, then buy the deals on the shopping list. Then walk to the other house.")
        elseif here == trip.to then
            help = L("You are at the selling house: post from Selling.")
        else
            help = L("Go to the house you buy in.")
        end
        state.help:SetText(help .. "\n" .. age(plan.from) .. "     " .. age(plan.to))
    end
    local empty = t.empty
    if #list == 0 then
        local needsScans = plan and (not F.Transfer.scannedAt(plan.from) or not F.Transfer.scannedAt(plan.to))
        empty:SetText(
            not plan and L("No transfer route available.")
                or needsScans and L("Scan both auction houses to compare prices.")
                or L("No items meet the trip requirements.")
        )
        empty:Show()
    else
        empty:Hide()
    end
end
