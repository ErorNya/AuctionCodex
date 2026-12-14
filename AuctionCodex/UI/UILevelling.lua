-- Auction Codex window: the Levelling page (Professions), the route of F.Levelling and what to buy
-- for it. The plan is worked out when asked and kept: it does not change under the player while
-- they buy and craft.
local UI = AuctionCodex.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local button = S.button
local editbox = S.editbox
local table_ = S.table_
local footer = S.footer
local text = S.text
local icon = S.icon

local ROWS = 14
local ROUTE_LABELS = { cheapest = "Cheapest", balanced = "Balanced", fastest = "Fastest" }

local function spellName(spell, r)
    return F.Compat.spellName(spell) or r and r.item > 0 and U.itemInfo(r.item) or string.format(L("Recipe %d"), spell)
end

local function itemName(id)
    return U.itemInfo(id) or string.format(L("Item %d"), id)
end

local state = { line = nil, route = "cheapest", view = "route" }
UI.levelling = state

local function firstLine()
    for _, line in ipairs(F.Levelling.LINES) do
        if F.Levelling.skillOf(line) then
            return line
        end
    end
    return F.Levelling.LINES[1]
end

function UI.planLevelling()
    local from = tonumber(UI.levelFrom:GetText())
    local to = tonumber(UI.levelTo:GetText()) or F.Levelling.MAX_SKILL
    to = math.max(2, math.min(F.Levelling.MAX_SKILL, math.floor(to)))
    from = from and math.max(1, math.min(to - 1, math.floor(from))) or nil
    state.plan = F.Levelling.now(state.line, from, to, state.route)
    UI.refresh()
end

local function choose(line)
    state.line, state.plan = line, nil
    UI.levelFrom:SetText(tostring(F.Levelling.skillOf(line) or 1))
end

function UI.createLevelling(p)
    state.summary = UI.strategySummary(p, { "Materials", "All: cost", "Training", "Vendor return" })
    state.insight = UI.buildInsight(p, 120)
    local listTop = UI.KPI_HEIGHT + UI.PAGE_GAP
    local function area()
        local f = CreateFrame("Frame", nil, p)
        f:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -listTop)
        f:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 130 + UI.DEAL_DETAIL)
        return f
    end
    state.routeFrame, state.buyFrame = area(), area()
    UI.levelTable = table_(state.routeFrame, {
        { "Name" },
        { "Skill", 70 },
        { "Crafts", 90, nil, "On average, and how many to be ready for so it is enough 49 times in 50." },
        { "Each", 86, nil, "Materials of one craft at today's prices." },
        { "To learn", 110, "LEFT" },
    }, ROWS, function() end, function() end, UI.PAGE_SIZE)
    UI.levelBuyTable = table_(state.buyFrame, {
        { "Material" },
        { "Have", 60 },
        { "Need", 60 },
        { "Buy", 60 },
        { "Each", 86 },
        { "Cost", 96 },
    }, ROWS, function() end, function() end, UI.PAGE_SIZE)
    local bar = footer(p, 116)
    local controls = CreateFrame("Frame", nil, bar)
    controls:SetHeight(UI.PAGE_ROW)
    state.layout = UI.strategyLayout(p, state.insight, { state.routeFrame, state.buyFrame }, bar)
    UI.levelText = bar.text
    UI.levelProfession = button(controls, "Profession", 160, function()
        local lines = F.Levelling.LINES
        local at = 1
        for i, line in ipairs(lines) do
            if line == state.line then
                at = i
            end
        end
        choose(lines[at % #lines + 1])
        UI.refresh()
    end)
    UI.levelRoute = button(controls, "Cheapest", 110, function()
        for i, route in ipairs(F.Levelling.ROUTES) do
            if route == state.route then
                state.route = F.Levelling.ROUTES[i % #F.Levelling.ROUTES + 1]
                break
            end
        end
        state.plan = nil
        UI.refresh()
    end)
    UI.levelPlan = button(controls, "Plan", 90, UI.planLevelling)
    UI.buttonRow(controls, { UI.levelProfession, UI.levelRoute }, { UI.levelPlan })
    local fromLabel = text(controls, "GameFontNormal")
    fromLabel:SetPoint("LEFT", UI.levelRoute, "RIGHT", 16, 0)
    fromLabel:SetText(L("From"))
    UI.levelFrom = editbox(controls, 50)
    UI.levelFrom:SetPoint("LEFT", fromLabel, "RIGHT", 8, 0)
    local toLabel = text(controls, "GameFontNormal")
    toLabel:SetPoint("LEFT", UI.levelFrom, "RIGHT", 12, 0)
    toLabel:SetText(L("To"))
    UI.levelTo = editbox(controls, 50)
    UI.levelTo:SetPoint("LEFT", toLabel, "RIGHT", 8, 0)
    UI.levelTo:SetText(tostring(F.Levelling.MAX_SKILL))
    for _, box in ipairs({ UI.levelFrom, UI.levelTo }) do
        box:SetHeight(UI.PAGE_ROW)
    end
    if UI.theme and UI.theme.labelFont and UI.theme.labelFont() then
        fromLabel:SetFontObject(UI.theme.labelFont())
        toLabel:SetFontObject(UI.theme.labelFont())
    end
    UI.levelView = button(bar, "Materials", 130, function()
        state.view = state.view == "route" and "buy" or "route"
        UI.refresh()
    end)
    UI.levelShop = UI.strategyAction(bar, "Shop materials", function()
        if not state.plan then
            return
        end
        local needs = {}
        for _, row in ipairs(F.Levelling.shopping(state.plan, F.Levelling.have, F.Levelling.price)) do
            if row.buy > 0 then
                needs[row.item] = row.buy
            end
        end
        F.Engine.notify(F.Crafting.shopNeeds(needs) > 0 and "craft_saved" or "craft_nothing")
    end)
    UI.buttonRow(bar, { UI.levelView }, { UI.levelShop })

    -- Keep the table directly under the totals, as on the other strategy pages.
    -- If the translated inputs don't fit between the footer actions, give them
    -- their own row above both tables. Allow for the inset of the compact footer.
    local inline
    local row =
        { UI.levelView, UI.levelProfession, UI.levelRoute, UI.levelFrom, UI.levelTo, UI.levelPlan, UI.levelShop }
    local function placeControls()
        local labels = 16 + (fromLabel:GetStringWidth() or 0) + 8 + 12 + (toLabel:GetStringWidth() or 0) + 8
        local need = 2 * 7 + 4 * 8 + labels -- side insets and four button gaps
        for _, widget in ipairs(row) do
            need = need + (widget:GetWidth() or 0)
        end
        local fits = (p:GetWidth() or 0) >= need
        if fits == inline then
            return
        end
        inline = fits
        UI.theme.variant(UI.levelPlan, fits and "plain" or "primary", true)
        controls:ClearAllPoints()
        if fits then
            controls:SetPoint("BOTTOMLEFT", UI.levelView, "BOTTOMRIGHT", 8, 0)
            controls:SetPoint("BOTTOMRIGHT", UI.levelShop, "BOTTOMLEFT", -8, 0)
        else
            controls:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -listTop)
            controls:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -listTop)
        end
        local offset = fits and listTop or listTop + UI.PAGE_ROW + UI.PAGE_GAP
        state.routeFrame:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -offset)
        state.buyFrame:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -offset)
    end
    state.placeControls = placeControls
    p:HookScript("OnSizeChanged", placeControls)
end

local function stepName(s)
    if s.kind == "rank" then
        local rank = s.rank
        local how = rank.how == "book" and L("from a book")
            or rank.how == "quest" and L("from a quest")
            or L("at the trainer")
        local line = string.format(L("Skill cap %d: %s rank"), rank.cap, L(rank.name)) .. ", " .. how
        if s.levelShort then
            line = line .. ", " .. string.format(L("needs level %d"), rank.level)
        end
        return line
    end
    return spellName(s.spell, s.recipe)
end

local function learnText(s)
    if s.kind == "rank" then
        return s.cost > 0 and U.money(s.cost) or "-"
    end
    if not s.learn then
        return ""
    end
    local cost = s.learn.cost and U.money(s.learn.cost) or L("price unknown")
    return (s.learn.pattern and L("recipe") or L("trainer")) .. " " .. cost
end

local function fill(t, list, draw)
    local shown = t.window(list)
    for i, r in ipairs(t.rows) do
        local e = shown[i]
        if e then
            draw(r, e)
            r:Show()
        else
            r:Hide()
        end
    end
end

function UI.refreshLevelling()
    if not state.line then
        choose(firstLine())
    end
    local plan = state.plan
    if not plan then
        UI.levelText:SetText("")
    end
    state.layout(plan)
    UI.levelProfession:SetText(L(F.Levelling.NAMES[state.line]))
    UI.levelRoute:SetText(L(ROUTE_LABELS[state.route]))
    UI.levelView:SetText(state.view == "route" and L("Materials") or L("Route"))
    state.placeControls()
    state.routeFrame:SetShown(state.view == "route")
    state.buyFrame:SetShown(state.view == "buy")
    UI.levelShop:SetEnabled(plan ~= nil)
    local rows, total = {}, 0
    if plan then
        rows, total = F.Levelling.shopping(plan, F.Levelling.have, F.Levelling.price, F.Levelling.listed)
    end
    state.summary(#rows, plan and total, plan and plan.training, plan and plan.vendorBack)
    local first = rows[1]
    local kind = first and F.AH.kindOf(first.item)
    UI.previewMarket(state.insight, kind and U.key(kind, first.item), first and first.unit, true)
    fill(UI.levelTable, plan and plan.steps or {}, function(r, s)
        r.icon:SetTexture(s.recipe and s.recipe.item > 0 and icon(s.recipe.item) or 134400)
        r.name:SetText(stepName(s))
        r.cols[1]:SetText(s.kind == "rank" and tostring(s.from) or s.from .. "-" .. s.to)
        r.cols[2]:SetText(
            s.kind == "rank" and "" or s.safe > s.crafts and s.crafts .. " (" .. s.safe .. ")" or tostring(s.crafts)
        )
        r.cols[3]:SetText(s.costPerCraft and U.money(math.floor(s.costPerCraft)) or s.kind == "rank" and "" or "?")
        r.cols[4]:SetText(learnText(s))
    end)
    fill(UI.levelBuyTable, rows, function(r, e)
        r.icon:SetTexture(icon(e.item))
        r.name:SetText(itemName(e.item))
        r.cols[1]:SetText(tostring(e.have))
        r.cols[2]:SetText(tostring(e.need))
        r.cols[3]:SetText(e.listed and UI.C.bad .. e.buy .. "|r" or tostring(e.buy))
        r.cols[4]:SetText(e.unit and U.money(math.floor(e.unit)) or "?")
        r.cols[5]:SetText(e.cost and U.money(math.floor(e.cost)) or "?")
    end)
    local empty = UI.levelTable.empty
    if not plan then
        empty:SetText(
            L(
                "Scan the auction house, choose a profession and set your target. Click Plan to see recipes, training and materials."
            )
        )
        empty:Show()
    else
        empty:Hide()
    end
    if plan then
        local lines = {}
        lines[1] = string.format(
            L("About %s: materials, training %s, recipes %s, less %s from a merchant for what you make."),
            U.money(math.max(0, math.floor(total))),
            U.money(plan.training),
            U.money(plan.patternCost),
            U.money(plan.vendorBack)
        )
        if plan.gap then
            lines[#lines + 1] = string.format(L("No recipe gives points past %d."), plan.gap)
        end
        if next(plan.unknownPrices) or plan.unknownTraining then
            lines[#lines + 1] = L("Some prices are unknown; the total leaves them out.")
        end
        lines[#lines + 1] = L("Red: more to buy than the last scan saw listed.")
        UI.levelText:SetText(table.concat(lines, "\n"))
    end
end
