-- ForeverFlip v3.5.0-beta.1 (UI/UITransfer.lua), adapted for the current engine.
ForeverFlip.classicWindow(function()
    -- ForeverFlip window: the Between houses page (F.Transfer), the trip from the faction's auction
    -- house to the neutral one and back.
    local UI = ForeverFlip.UI
    local S = UI.shared
    local F = S.F
    local U = S.U
    local L = S.L
    local button = S.button
    local text = S.text
    local table_ = S.table_
    local footer = S.footer
    local icon = S.icon

    local SIDE_NAMES = { Alliance = "Alliance AH", Horde = "Horde AH", Neutral = "Neutral AH" }

    local function houseOf(scope)
        local side = scope and scope:match("%-(%a+)$")
        return side and L(SIDE_NAMES[side] or side) or "?"
    end

    -- Between houses ----------------------------------------------------------------------------------
    local ROWS = 11
    local state = { direction = "out", purchase = nil }
    UI.transferState = state

    function UI.createTransfer(p)
        local head = CreateFrame("Frame", nil, p)
        head:SetPoint("TOPLEFT", p, "TOPLEFT", 6, -6)
        head:SetPoint("TOPRIGHT", p, "TOPRIGHT", -6, -6)
        head:SetHeight(58)
        local line = head:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 0.82, 0, 0.25)
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 0, 0)
        line:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", 0, 0)
        state.route = text(head, "GameFontNormalLarge")
        state.route:SetPoint("TOPLEFT", head, "TOPLEFT", 14, -10)
        state.totals = text(head, "GameFontHighlight")
        state.totals:SetPoint("TOPLEFT", head, "TOPLEFT", 14, -34)
        state.totals:SetPoint("RIGHT", head, "RIGHT", -170, 0)
        state.totals:SetJustifyH("LEFT")
        state.swap = button(head, "Other direction", 150, function()
            state.direction = state.direction == "out" and "back" or "out"
            UI.refresh()
        end)
        state.swap:SetPoint("RIGHT", head, "RIGHT", -12, 0)

        local area = CreateFrame("Frame", nil, p)
        area:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -68)
        area:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 84)
        state.table = table_(area, {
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
            { "Sure", 90, nil, "The chance a lot sells at that price at the house you sell in." },
        }, ROWS, function() end)

        local bar = footer(p, 80, "GameFontHighlightSmall")
        state.help = bar.text
        state.take = button(bar, "Take this trip", 140, function()
            if F.Transfer.start(state.direction) then
                -- Taking a trip starts the purchase flow on this page.  Keep the
                -- first lot selected so the next click checks or buys it here
                -- instead of sending the player to Shopping.
                local wanted = F.Transfer.wanted()
                state.purchase = wanted[1]
                if state.purchase then
                    F.Trade.checkSelection(state.purchase)
                end
                UI.refresh()
            end
        end)
        state.take:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -6, 6)
        state.check = button(bar, "Check prices", 130, function()
            local key, T = state.purchase, F.Trade
            local op = key and T.op
            if key then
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
            F.Deals.startBatch("shop", F.Transfer.wanted(), true)
            UI.show("shop")
        end)
        state.check:SetPoint("RIGHT", state.take, "LEFT", -6, 0)
        state.cancel = button(bar, "End the trip", 130, function()
            F.Transfer.cancel()
            UI.refresh()
        end)
        state.cancel:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 6, 6)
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

    local function ageOnly(scope)
        local at = F.Transfer.scannedAt(scope)
        return at and UI.age(at) or L("never scanned")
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
        local shown = t.sort(list, function(e, column)
            local perDay, sure = F.Deals.houseSales(plan and plan.to, e.key, e.sell, F.Engine.clock())
            return ({ e.name, e.qty, e.max, e.sell, e.profit, perDay or -1, sure or -1 })[column]
        end)
        for i, r in ipairs(t.rows) do
            local e = shown[i]
            if e then
                local item = U.parseKey(e.key)
                r.icon:SetTexture(icon(item.id))
                r.name:SetText(e.name)
                r.cols[1]:SetText(trip and e.bought .. " / " .. e.qty or tostring(e.qty))
                r.cols[2]:SetText(U.tableMoney(e.max))
                r.cols[3]:SetText(U.tableMoney(e.sell))
                local gainColor = e.profit < 0 and UI.C.bad or UI.C.good
                r.cols[4]:SetText(gainColor .. U.tableMoney(e.profit) .. "|r")
                local perDay, sure, site = F.Deals.houseSales(plan and plan.to, e.key, e.sell, F.Engine.clock())
                r.cols[5]:SetText(
                    site and perDay and UI.C.gold .. "~" .. string.format("%.1f", perDay) .. "|r"
                        or perDay and string.format("%.1f", perDay)
                        or "-"
                )
                r.cols[6]:SetText(site and UI.sureEstimateText(sure) or UI.sureText(sure))
                r:Show()
            else
                r:Hide()
            end
        end
        state.swap:SetShown(not trip)
        state.cancel:SetShown(trip ~= nil)
        state.check:SetShown(trip ~= nil)
        local T = F.Trade
        local op = T.op
        local purchase = state.purchase and F.Deals.forPurchase(state.purchase, "shop")
        local matching = op and state.purchase and T.matchesQuote(state.purchase, "shop")
        if trip and state.purchase then
            if matching and op.state == "quoted" then
                state.check:SetText(L("Confirm") .. " " .. U.tradeMoney(op.cost))
            elseif matching and op.state == "quote" then
                state.check:SetText(L("Asking the price..."))
            elseif purchase and T.readyToBuy(purchase) then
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
            #F.Transfer.wanted() > 0 and F.AH.isOpen() and (not T.busy() or matching and op.state == "quoted")
        )
        state.take:SetShown(not trip)
        state.take:SetEnabled(#list > 0)
        if not plan then
            state.route:SetText(L("This server has one auction house."))
            state.totals:SetText("")
            state.help:SetText("")
        else
            state.route:SetText(houseOf(plan.from) .. "  →  " .. houseOf(plan.to))
            state.totals:SetText(ageOnly(plan.from) .. "  •  " .. ageOnly(plan.to))
            local here = F.Engine.scope()
            local summary = trip and L("Trip under way.")
                or string.format(
                    L("Spend %s, expect %s, %d bag slots."),
                    U.tableMoney(plan.cost),
                    UI.C.good .. U.tableMoney(plan.profit) .. "|r",
                    plan.slots
                )
            local help
            if not trip then
                help = L("Take this trip: its items become shopping deals at the house you buy in.")
            elseif here == trip.from then
                help =
                    L("Buy here: the next trip lot is checked and bought from this page. Then walk to the other house.")
            elseif here == trip.to then
                help = L("You are at the selling house: post from Selling.")
            else
                help = L("Go to the house you buy in.")
            end
            state.help:SetText(summary .. "\n" .. help)
        end
        local empty = t.empty
        if #list == 0 then
            empty:SetText(
                L("Nothing worth carrying. Both houses need a full scan: this one, and the other within the last day.")
            )
            empty:Show()
        else
            empty:Hide()
        end
    end
end)
