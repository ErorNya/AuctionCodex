-- Forever Flip window: the Levelling page (Professions), the route of F.Levelling and what to buy
-- for it. The plan is worked out when asked and kept: it does not change under the player while
-- they buy and craft.
local UI = ForeverFlip.UI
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

local function resetPlan()
    state.plan, state.step, state.material = nil, nil, nil
    UI.levelTable.offset, UI.levelBuyTable.offset = 0, 0
end

function UI.planLevelling()
    local from = tonumber(UI.levelFrom:GetText())
    local to = tonumber(UI.levelTo:GetText()) or F.Levelling.MAX_SKILL
    to = math.max(2, math.min(F.Levelling.MAX_SKILL, math.floor(to)))
    from = from and math.max(1, math.min(to - 1, math.floor(from))) or nil
    resetPlan()
    from = from or math.max(1, math.min(to - 1, F.Levelling.skillOf(state.line) or 1))
    UI.levelFrom:SetText(tostring(from))
    UI.levelTo:SetText(tostring(to))
    state.plan = F.Levelling.now(state.line, from, to, state.route)
    UI.refresh()
end

local function choose(line)
    resetPlan()
    state.line = line
    UI.levelFrom:SetText(tostring(F.Levelling.skillOf(line) or 1))
end

function UI.common.buyLevelMaterials()
    if UI.materialRun and UI.materialRun.owner == "level" then
        UI.materialRunStep("level")
        return
    end
    local plan = UI.levelling.plan
    if not plan then
        return
    end
    local needs = {}
    for _, row in ipairs(F.Levelling.shopping(plan, F.Levelling.have, F.Levelling.price)) do
        if row.buy > 0 then
            needs[row.item] = row.buy
        end
    end
    local items = F.Crafting.needOrder(needs)
    if not UI.showMaterialPopup then
        UI.startMaterialRun("level", items)
        UI.refresh()
        return
    end
    local materialCost = 0
    local professionName = L(F.Levelling.NAMES[state.line] or state.line or "Levelling")
    for _, item in ipairs(items) do
        materialCost = materialCost + (item.total or item.max * item.qty)
    end
    local title = string.format(L("Buy materials for %s"), professionName)
    local subtitle = string.format(
        L("Skill %d–%d  ·  %d materials  ·  total %s"),
        plan.from,
        plan.to,
        #items,
        U.money(math.floor(materialCost + 0.5))
    )
    UI.showMaterialPopup("level", items, { title = title, subtitle = subtitle, product = plan.to }, function(apply)
        UI.startMaterialRun("level", apply(items))
        UI.refresh()
    end)
end

function UI.createLevelling(p)
    state.summary = UI.strategySummary(p, { "Materials", "All: cost", "Training", "Vendor return" }, {
        [1] = function(count)
            return string.format(L("%d materials needed"), count)
        end,
        [2] = "purchase cost",
        [3] = "training costs",
        [4] = "vendor prices",
    })
    UI.levelTotalsBar = state.summary
    state.insight = UI.buildInsight(p, UI.PAGE_FOOT + UI.PAGE_GAP)
    local listTop = UI.KPI_HEIGHT + UI.PAGE_GAP
    local function area()
        local f = CreateFrame("Frame", nil, p)
        f:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -listTop)
        f:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 130 + UI.DEAL_DETAIL)
        return f
    end
    state.routeFrame, state.buyFrame = area(), area()
    UI.levelTable = table_(
        state.routeFrame,
        {
            { "Name" },
            { "Skill", 70 },
            { "Crafts", 90, nil, "On average, and how many to be ready for so it is enough 49 times in 50." },
            { "Each", 100, nil, "Materials of one craft at today's prices." },
            { "To learn", 150, "LEFT" },
            { "Sells at", 92, nil, "What the product sells for on the auction house." },
            { "Est./day", 66, nil, "Units a day of the product sold on the auction house." },
            { "Sure", 96, nil, "The chance a lot of the product sells at that price." },
        },
        ROWS,
        function(row)
            UI.checkProduct(row.historyID)
            if state.step == row.step then
                state.step = nil
            else
                state.step = row.step
            end
            UI.refresh()
        end,
        function() end,
        UI.PAGE_SIZE
    )
    UI.addSureBars(UI.levelTable, 7)
    UI.levelBuyTable = table_(
        state.buyFrame,
        {
            { "Material" },
            { "Have", 60 },
            { "Need", 60 },
            { "Buy", 60 },
            { "Each", 116 },
            { "Cost", 132 },
        },
        ROWS,
        function(row)
            UI.checkProduct(row.item)
            if state.material == row.item then
                state.material = nil
            else
                state.material = row.item
            end
            UI.refresh()
        end,
        nil,
        UI.PAGE_SIZE
    )
    local bar = footer(p, UI.PAGE_ROW)
    bar.text:SetText(L("Choose a target skill level. Plan uses the latest prices and the materials in your bags."))
    local controls = CreateFrame("Frame", nil, bar)
    controls:SetHeight(UI.PAGE_ROW)
    state.detail = UI.strategyDetail(p)
    state.layout = UI.strategyLayout(p, state.insight, { state.routeFrame, state.buyFrame }, bar, state.detail)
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
        resetPlan()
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
        box:HookScript("OnTextChanged", function(_, user)
            if user and state.plan then
                resetPlan()
                UI.refresh()
            end
        end)
    end
    if UI.theme and UI.theme.labelFont and UI.theme.labelFont() then
        fromLabel:SetFontObject(UI.theme.labelFont())
        toLabel:SetFontObject(UI.theme.labelFont())
    end
    UI.levelView = button(bar, "Materials", 130, function()
        state.view = state.view == "route" and "buy" or "route"
        state.step, state.material = nil, nil
        UI.refresh()
    end)
    UI.levelShop = UI.strategyAction(bar, "Buy materials", UI.common.buyLevelMaterials)
    -- While a run buys, Stop buying takes the place of Plan.
    UI.levelStop = button(controls, "Stop buying", 110, UI.stopMaterialRun)
    UI.levelStop:SetPoint("RIGHT", UI.levelPlan, "RIGHT", 0, 0)
    UI.levelStop:Hide()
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
        return s.cost > 0 and U.tableMoney(s.cost) or "-"
    end
    if not s.learn then
        return ""
    end
    local cost = s.learn.cost and U.tableMoney(s.learn.cost) or L("no price")
    return (s.learn.pattern and L("recipe") or L("trainer")) .. " " .. cost
end

local function metric(label, value)
    return UI.C.dim .. L(label) .. "|r  " .. value
end

local function price(value)
    return value and U.money(math.floor(value)) or UI.C.warn .. L("no price") .. "|r"
end

local function overview(plan, rows, materials, total, need, missing, short)
    local detail, lines = state.detail, {}
    detail.setIcon(nil)
    detail.title:SetText(
        UI.C.gold
            .. L(F.Levelling.NAMES[state.line])
            .. "|r    "
            .. plan.from
            .. "–"
            .. plan.to
            .. "    "
            .. L(ROUTE_LABELS[state.route])
    )
    detail.metrics:SetText(
        metric("Materials", price(materials)) .. "      " .. metric("Recipes", price(plan.patternCost))
    )
    lines[1] = metric("Training", price(plan.training))
        .. "      "
        .. metric("Vendor return", price(plan.vendorBack))
        .. "      "
        .. metric("Net cost", price(total))
    if plan.gap then
        lines[#lines + 1] = UI.C.warn .. string.format(L("No recipe gives points past %d."), plan.gap) .. "|r"
    end
    if missing or plan.unknownTraining then
        lines[#lines + 1] = UI.C.warn .. L("The estimate excludes missing material and training prices.") .. "|r"
    end
    if short > 0 then
        lines[#lines + 1] = UI.C.bad .. L("The last scan found too few units of the materials shown in red.") .. "|r"
    end
    if need == 0 then
        if #rows > 0 then
            lines[#lines + 1] = UI.C.good .. L("You already have all the required materials.") .. "|r"
        end
    else
        for _, row in ipairs(rows) do
            if row.buy > 0 then
                local label = (row.listed and UI.C.bad or UI.C.head) .. row.buy .. " × " .. itemName(row.item) .. "|r"
                local action = metric("Have", row.have) .. "    " .. metric("Need", row.need)
                local each, cost = metric("Each", price(row.unit)), metric("Cost", price(row.cost))
                UI.materialLine(
                    lines,
                    table.concat({ metric("Buy", label), action, each, cost }, "    "),
                    row.item,
                    label,
                    UI.C.dim .. L("Buy") .. "|r    " .. action,
                    each,
                    cost,
                    row.buy,
                    row.cost,
                    price(row.cost)
                )
            end
        end
    end
    detail.lines.set(lines, plan)
end

local function showMaterial(row)
    local detail = state.detail
    detail.setIcon(row.item)
    detail.title:SetText(UI.C.gold .. itemName(row.item) .. "|r")
    detail.metrics:SetText(
        metric("Each", price(row.unit)) .. "      " .. metric("Cost", price(row.cost or row.buy == 0 and 0))
    )
    local lines = {
        metric("Need", row.need) .. "      " .. metric("Have", row.have) .. "      " .. metric("Buy", row.buy),
    }
    if row.listed then
        lines[#lines + 1] = UI.C.bad
            .. string.format(L("Last scan found %d units. You still need %d more."), row.listed, row.buy - row.listed)
            .. "|r"
    end
    if not row.unit and row.buy > 0 then
        lines[#lines + 1] = UI.C.warn .. L("The estimate excludes missing material and training prices.") .. "|r"
    end
    if row.buy > 0 and row.unit then
        lines[#lines + 1] = UI.C.dim .. L("Buy materials checks the missing supplies for the entire plan.") .. "|r"
    end
    local sale = UI.saleLine(F.AH.keyFor(row.item), row.item)
    if sale then
        lines[#lines + 1] = sale
    end
    detail.lines.set(lines, row.item)
end

local function showStep(step, byItem)
    local detail, lines = state.detail, {}
    local first
    if step.kind == "rank" then
        detail.setIcon(step.rank.item)
        detail.title:SetText(UI.C.gold .. L(step.rank.name) .. "|r")
        detail.metrics:SetText(metric("Training", price(step.cost)))
        lines[1] = stepName(step)
        first = step.rank.item
    else
        detail.setIcon((step.recipe.item or 0) > 0 and step.recipe.item or nil)
        detail.title:SetText(UI.C.gold .. stepName(step) .. "|r    " .. step.from .. "–" .. step.to)
        detail.metrics:SetText(metric("Crafts", step.crafts) .. "      " .. metric("Each", price(step.costPerCraft)))
        if step.learn then
            lines[#lines + 1] = metric("To learn", learnText(step))
        end
        if step.safe > step.crafts then
            lines[#lines + 1] = UI.C.dim
                .. string.format(L("Allow for up to %d crafts to cover most unlucky runs."), step.safe)
                .. "|r"
        end
        for _, reagent in ipairs(step.materials) do
            local item, count = reagent[1], reagent[2]
            first = first or item
            local row = byItem[item]
            local unit = row and row.unit
            local label = UI.C.head .. count .. " × " .. itemName(item) .. "|r"
            local each, total = metric("Each", price(unit)), metric("Cost", price(unit and unit * count))
            local action = metric("Have", row and row.have or 0)
            UI.materialLine(
                lines,
                table.concat({ label, action, each, total }, "    "),
                item,
                label,
                action,
                each,
                total,
                math.max(0, count - (row and row.have or 0))
            )
        end
        local product = step.recipe.item
        local sale = UI.saleLine(F.AH.keyFor(product), product)
        if sale then
            lines[#lines + 1] = sale
        end
    end
    detail.lines.set(lines, step)
    return first
end

local MATERIAL_FIELDS = { "item", "have", "need", "buy", "unit", "cost" }

local function materialValue(row, col)
    if col == 1 then
        return itemName(row.item)
    end
    return row[MATERIAL_FIELDS[col]]
end

local function fill(t, shown, draw)
    for i, r in ipairs(t.rows) do
        local e = shown[i]
        if e then
            draw(r, e)
            r:Show()
        else
            r.step, r.item, r.historyID = nil, nil, nil
            r:Hide()
        end
    end
end

-- What a step's product brings on the auction house: its sell price (Deals.sellPriceOf, after the
-- cut as every page reads it), Est./day and Sure there; nil for what is not sold there (gear,
-- items with no price).
local function productSale(id)
    local key = F.AH.keyFor(id)
    if not key then
        return nil
    end
    local sellPrice, h = F.Deals.sellPriceOf(key)
    if not U.finite(sellPrice) or sellPrice <= 0 then
        return nil
    end
    local now = F.Engine.clock()
    local sale = F.Deals.rateOf(key, h, sellPrice, now, 1)
    local sure, approx = F.Deals.sureOf(key, sellPrice, 1, now)
    return { price = sellPrice, perDay = sale.known and sale.perDay or nil, sure = sure, approx = approx }
end

function UI.refreshLevelling()
    if not state.line then
        choose(firstLine())
    end
    local plan = state.plan
    if not plan then
        state.view = "route"
    end
    state.layout(plan)
    UI.levelProfession:SetText(L(F.Levelling.NAMES[state.line]))
    UI.levelRoute:SetText(L(ROUTE_LABELS[state.route]))
    UI.levelView:SetText(state.view == "route" and L("Materials") or L("Route"))
    state.placeControls()
    state.routeFrame:SetShown(state.view == "route")
    state.buyFrame:SetShown(state.view == "buy")
    local rows, total, byItem = {}, 0, {}
    if plan then
        rows, total, byItem = F.Levelling.shopping(plan, F.Levelling.have, F.Levelling.price, F.Levelling.listed)
    end
    local materials, need, short, missing, canShop = 0, 0, 0, false, false
    local current
    for _, row in ipairs(rows) do
        if row.item == state.material then
            current = row
        end
        if row.buy > 0 then
            materials = materials + (row.cost or 0)
            need = need + row.buy
            short = short + (row.listed and 1 or 0)
            missing = missing or not row.unit
            if row.unit and not canShop then
                local kind = F.AH.kindOf(row.item)
                canShop = kind ~= nil and kind ~= "gear"
            end
        end
    end
    UI.levelView:SetEnabled(#rows > 0)
    local why = not plan and "Choose a skill range first."
        or need == 0 and "Nothing to buy: your bags already hold every material of this plan."
        or missing and "A material of this plan has no auction price yet."
        or nil
    local running = UI.common.materialButton("level", UI.levelShop, UI.levelStop, canShop, why)
    UI.levelPlan:SetShown(not running)
    state.summary(#rows, plan and total, plan and plan.training, plan and plan.vendorBack)
    local first = rows[1]
    local id = first and first.item
    local unit = first and first.unit
    local preview = true
    if current then
        showMaterial(current)
        id, unit, preview = current.item, current.unit, false
    elseif state.step then
        local reagent = showStep(state.step, byItem)
        if reagent then
            id, unit, preview = reagent, byItem[reagent] and byItem[reagent].unit, false
        end
    elseif plan then
        overview(plan, rows, materials, total, need, missing, short)
    end
    UI.previewMarket(state.insight, id and F.AH.keyFor(id), unit, preview, id)
    if state.view == "route" then
        UI.levelTable.sorted = plan and plan.steps or {}
        fill(UI.levelTable, UI.levelTable.window(UI.levelTable.sorted), function(r, s)
            r.step, r.historyID = s, s.recipe and s.recipe.item
            r.selected:SetShown(s == state.step)
            local texture = s.recipe and (s.recipe.item > 0 and icon(s.recipe.item) or F.Compat.spellTexture(s.spell))
            r.icon:SetTexture(texture or (s.kind == "rank" and 133739 or 136244))
            r.name:SetText(stepName(s))
            r.cols[1]:SetText(s.kind == "rank" and tostring(s.from) or s.from .. "–" .. s.to)
            r.cols[2]:SetText(
                s.kind == "rank" and "" or s.safe > s.crafts and s.crafts .. " (" .. s.safe .. ")" or tostring(s.crafts)
            )
            r.cols[3]:SetText(
                s.costPerCraft and U.tableMoney(math.floor(s.costPerCraft)) or s.kind == "rank" and "" or "?"
            )
            r.cols[4]:SetText(learnText(s))
            local sale = s.kind ~= "rank"
                and s.recipe
                and s.recipe.item
                and s.recipe.item > 0
                and productSale(s.recipe.item)
            r.cols[5]:SetText(sale and U.tableMoney(sale.price) or "-")
            r.cols[6]:SetText(sale and sale.perDay and string.format("%.1f", sale.perDay) or "-")
            UI.showSure(r, 7, sale and sale.sure, sale and sale.approx)
        end)
    else
        fill(UI.levelBuyTable, UI.levelBuyTable.sort(rows, materialValue), function(r, e)
            r.item, r.historyID = e.item, e.item
            r.selected:SetShown(e == current)
            r.icon:SetTexture(icon(e.item))
            r.name:SetText(itemName(e.item))
            r.cols[1]:SetText(tostring(e.have))
            r.cols[2]:SetText(tostring(e.need))
            r.cols[3]:SetText(e.listed and UI.C.bad .. e.buy .. "|r" or tostring(e.buy))
            r.cols[4]:SetText(e.unit and U.tableMoney(math.floor(e.unit)) or "?")
            r.cols[5]:SetText(e.cost and U.tableMoney(math.floor(e.cost)) or e.buy == 0 and "—" or "?")
        end)
    end
    local empty = UI.levelTable.empty
    if not plan then
        empty:SetText(
            L(
                "Scan the auction house, choose a profession and set your target. Click Plan to see recipes, training and materials."
            )
        )
        empty:Show()
    elseif #plan.steps == 0 then
        empty:SetText(string.format(L("No recipe gives points past %d."), plan.to))
        empty:Show()
    else
        empty:Hide()
    end
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.firstLine = firstLine
UI.common.stepName = stepName
