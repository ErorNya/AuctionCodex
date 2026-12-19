-- Forever Flip window: the Between houses page (F.Transfer), the trip from the faction's auction
-- house to the neutral one and back.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local button = S.button
local text = S.text
local table_ = S.table_
local icon = S.icon

local SIDE_NAMES = { Alliance = "Alliance AH", Horde = "Horde AH", Neutral = "Neutral AH" }

-- Each house in its faction's colour, as the header's house mark (UIStatus).
local SIDE_COLORS = { Alliance = "6F9BFF", Horde = "F0625A", Neutral = "E0BE5C" }

local function houseOf(scope)
    local side = scope and scope:match("%-(%a+)$")
    if not side then
        return "?"
    end
    local name = L(SIDE_NAMES[side] or side)
    local color = SIDE_COLORS[side]
    return color and ("|cff" .. color .. name .. "|r") or name
end

-- Between houses
local ROWS = 11
local state = { direction = "out" }
UI.transferState = state

function UI.createTransfer(p)
    state.summary = UI.strategySummary(p, { "Deals", "All: cost", "Profit", "Sells there" }, {
        [1] = function(count)
            return string.format(L("%d routes shown"), count)
        end,
        [2] = "purchase cost",
        [3] = "after fees",
        [4] = "at the selling house",
    })
    state.insight = UI.buildInsight(p, UI.DEAL_ACTIONS + 9)
    state.help = UI.strategyHint(p, state.insight)
    local area = CreateFrame("Frame", nil, p)
    state.area = area
    area.hintGap = 6
    area:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -UI.KPI_HEIGHT - UI.PAGE_GAP)
    area:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, UI.DEAL_ACTIONS + 9 + UI.DEAL_DETAIL + UI.DEAL_HINT + 5)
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
            {
                "Est./day",
                66,
                nil,
                "Units a day sold at the house you sell in, at its price there; from the site while that house has no sales of its own.",
            },
            { "Sure", 102, nil, "The chance a lot sells at that price at the house you sell in." },
        },
        ROWS,
        function(row)
            state.selected = row.key
            UI.refresh()
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.addSureBars(state.table, 6)

    local bar = UI.dealActionBar(p, state.insight)
    state.route = bar.text
    state.route:ClearAllPoints()
    state.route:SetPoint("LEFT", bar, "LEFT", 15, 8)
    state.route:SetPoint("RIGHT", bar, "RIGHT", -340, 8)
    state.route:SetJustifyH("LEFT")
    state.route:SetWordWrap(false)
    state.route:SetFontObject(UI.theme.strong("ForeverFlipRoute", 13, UI.theme.rgb.word))
    state.totals = text(bar, "GameFontHighlightSmall")
    state.totals:SetPoint("LEFT", bar, "LEFT", 15, -9)
    state.totals:SetPoint("RIGHT", bar, "RIGHT", -340, -9)
    state.totals:SetFontObject(UI.theme.text("ForeverFlipRouteInfo", 11, UI.theme.rgb.muted))
    state.totals:SetWordWrap(false)
    state.totals:SetJustifyH("LEFT")
    state.swap = button(bar, "Other direction", 150, function()
        if not F.Transfer.trip() then
            state.direction = state.direction == "out" and "back" or "out"
            state.selected = nil
            UI.refresh()
        end
    end)
    state.take = UI.strategyAction(bar, "Take this trip", function()
        if F.Transfer.start(state.direction) then
            local wanted = F.Transfer.wanted()
            if wanted[1] then
                -- Stay on the trip page and check the first lot immediately.
                -- The same button becomes Buy or Confirm when the quote is
                -- ready, so taking a trip is an active purchase flow.
                state.purchase = wanted[1]
                F.Trade.checkSelection(state.purchase)
            end
            UI.refresh()
        end
    end)
    state.take:SetPoint("RIGHT", bar, "RIGHT", -7, 0)
    state.swap:SetPoint("RIGHT", state.take, "LEFT", -9, 0)
    state.check = button(bar, "Check prices", 130, function()
        if state.purchase then
            local key, T = state.purchase, F.Trade
            local op = T.op
            if op and T.matchesQuote(key, "shop") and op.state == "quoted" then
                T.confirmClick()
            else
                local d = F.Deals.forPurchase(key, "shop")
                if d and T.readyToBuy(d) then
                    T.buy(key, "shop")
                elseif not F.Deals.pending(key) and not T.busy() then
                    T.checkSelection(key)
                end
            end
            UI.refresh()
            return
        end
        local rank = {}
        for i, e in ipairs(state.table.sorted or {}) do
            if e.key and not rank[e.key] then
                rank[e.key] = i
            end
        end
        F.Deals.startBatch("shop", U.inOrder(F.Transfer.wanted(), rank), true)
        UI.show("shop")
    end)
    state.cancel = button(bar, "End the trip", 130, function()
        F.Transfer.cancel()
        UI.refresh()
    end)
    state.cancel:SetPoint("RIGHT", bar, "RIGHT", -7, 0)
    state.check:SetPoint("RIGHT", state.cancel, "LEFT", -9, 0)
    for _, action in ipairs({ state.take, state.swap, state.check, state.cancel }) do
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
            cost = e.cost,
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

-- The route already names both houses. Keep the line below it compact and avoid
-- repeating those names while still showing when each source was scanned.
local function ageOnly(scope)
    local at = F.Transfer.scannedAt(scope)
    return at and UI.age(at) or L("never scanned")
end

-- Count the same transfer lines the visible page will display.
function UI.transferOffers()
    if not F.Transfer.trip() and UI.section ~= "transfer" then
        local from, to = F.Transfer.houses(state.direction)
        local markets = F.db.markets
        local a, b = markets and markets[from], markets and markets[to]
        if not (a and a.history and next(a.history) and b and b.history and next(b.history)) then
            return {}
        end
    end
    return lines()
end

function UI.transferCount()
    return #UI.transferOffers()
end

function UI.refreshTransfer()
    local list, plan = lines()
    local trip = F.Transfer.trip()
    if trip then
        local wanted = F.Transfer.wanted()
        local current = state.purchase and trip.items[state.purchase]
        if not current or current.bought >= current.qty then
            state.purchase = wanted[1]
        end
    else
        state.purchase = nil
    end
    local t = state.table
    local width = math.floor((state.area:GetWidth() or 0) + 0.5)
    width = width >= 700 and width - 18 or 894
    if state.width ~= width then
        state.width = width
        t.columnWidths({
            [2] = math.floor(width * 0.11),
            [3] = math.floor(width * 0.18),
            [4] = math.floor(width * 0.18),
            [5] = math.floor(width * 0.17),
        })
    end
    -- Est./day and Sure are those of the house the goods are sold in (plan.to), at its price there.
    local now, sells = F.Engine.clock(), {}
    for _, e in ipairs(list) do
        local perDay, sure, site = F.Deals.houseSales(plan and plan.to, e.key, e.sell, now)
        sells[e] = { perDay = perDay, sure = sure, site = site }
    end
    local shown = t.sort(list, function(e, column)
        local item = U.parseKey(e.key)
        local stored = item and e.name ~= "item:" .. item.id and e.name or nil
        local there = sells[e]
        return ({ S.nameOf(e.key, nil, stored), e.qty, e.max, e.sell, e.profit, there.perDay or -1, there.sure or -1 })[column]
    end)
    local preview, cost, positiveProfit, sale = shown[1], 0, 0, 0
    for _, e in ipairs(list) do
        if e.key == state.selected then
            preview = e
        end
        cost = cost + (e.cost or e.max * e.qty)
        local rowProfit = e.profit or 0
        positiveProfit = positiveProfit + math.max(0, rowProfit)
        sale = sale + e.sell * e.qty
    end
    -- A route that turned stale can carry a loss. Keep it in the table and route details, but do
    -- not let it cancel a profitable route in the opportunity headline.
    state.summary(#list, cost, positiveProfit, sale)
    UI.previewMarket(
        state.insight,
        preview and preview.key,
        preview and preview.max,
        not preview or preview.key ~= state.selected,
        nil,
        preview and preview.name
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
            r.cols[2]:SetText(U.tableMoney(e.max))
            r.cols[3]:SetText(U.tableMoney(e.sell))
            local gainColor = (e.profit or 0) < 0 and UI.C.bad or UI.C.good
            r.cols[4]:SetText(gainColor .. U.tableMoney(e.profit or 0) .. "|r")
            local there = sells[e]
            local day = there.perDay and string.format("%.1f", there.perDay) or "-"
            r.cols[5]:SetText(there.site and there.perDay and UI.C.warn .. "~" .. day .. "|r" or day)
            UI.showSure(r, 6, there.sure, there.site)
            r:Show()
        else
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    state.swap:SetShown(not trip and plan ~= nil)
    state.cancel:SetShown(trip ~= nil)
    state.check:SetShown(trip ~= nil)
    local Trade = F.Trade
    local op = Trade.op
    local purchase = state.purchase and F.Deals.forPurchase(state.purchase, "shop")
    local matching = op and state.purchase and Trade.matchesQuote(state.purchase, "shop")
    if trip and state.purchase then
        if matching and op.state == "quoted" then
            state.check:SetText(L("Confirm") .. " " .. U.tradeMoney(op.cost))
        elseif matching and op.state == "quote" then
            state.check:SetText(L("Asking the price..."))
        elseif purchase and Trade.readyToBuy(purchase) then
            state.check:SetText(L("Buy"))
        elseif F.Deals.pending(state.purchase) then
            state.check:SetText(L("Checking..."))
        else
            state.check:SetText(L("Check price"))
        end
    else
        state.check:SetText(L("Check prices"))
    end
    state.check:SetEnabled(
        #F.Transfer.wanted() > 0 and F.AH.isOpen() and (not Trade.busy() or matching and op.state == "quoted")
    )
    state.take:SetShown(not trip)
    state.take:SetEnabled(#list > 0)
    if not plan then
        state.route:SetText(L("This server has one auction house."))
        state.totals:SetText("")
        state.help:SetText("")
    else
        local route = houseOf(plan.from) .. "   →   " .. houseOf(plan.to)
        local extra = trip and L("Trip under way.")
            or plan.slots == 1 and L("1 bag slot")
            or string.format(L("%d bag slots"), plan.slots)
        state.route:SetText(route .. "    " .. UI.C.dim .. extra .. "|r")
        state.totals:SetText(ageOnly(plan.from) .. "  •  " .. ageOnly(plan.to))
        UI.hoverOnly(state.route)
        UI.tip(state.route, route, age(plan.from) .. "\n" .. age(plan.to), "ANCHOR_TOP")
        local here = F.Engine.scope()
        local help
        if not trip and #list == 0 then
            help = L("Check bag space and spending limits. Buy prices must be at most a day old.")
        elseif not trip then
            help = L("Take this trip: its items become shopping deals at the house you buy in.")
        elseif here == trip.from then
            help = L("Buy here: the next trip lot is checked and bought from this page. Then walk to the other house.")
        elseif here == trip.to then
            help = L("You are at the selling house: post from Selling.")
        else
            help = L("Go to the house you buy in.")
        end
        state.help:SetText(help)
        UI.tip(state.help, nil, help, "ANCHOR_TOP")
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
