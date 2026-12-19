local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U

-- A recipe's name in the client's language: the saved one is from the session that read the
-- profession and may be in another (Russian names on an English client).
local function recipeName(e)
    local live = e.id and F.Compat.spellName(e.id)
    if type(live) == "string" and live ~= "" then
        return live
    end
    return e.name or ("#" .. e.id)
end
local L = S.L
local button = S.button
local editbox = S.editbox
local text = S.text
local icon = S.icon
local table_ = S.table_
local footer = S.footer
local gold = S.gold

-- Crafting page
local CRAFT_ROWS = 14
function UI.createCrafting(p)
    local list = CreateFrame("Frame", nil, p)
    UI.craftTotals = UI.strategySummary(p, { "Deals", "All: cost", "Profit", "Expected" }, {
        [1] = function(count)
            return string.format(L("%d recipes shown"), count)
        end,
        [2] = "Materials of one craft",
        [3] = "after fees",
        [4] = "weighted by Sure",
    })
    UI.craftInsight = UI.buildInsight(p, UI.PAGE_FOOT + UI.PAGE_GAP)
    list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -UI.KPI_HEIGHT - 10)
    list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 130 + UI.DEAL_DETAIL)
    UI.craftTable = table_(
        list,
        {
            { "Name" },
            { "Materials", 96, nil, "What the materials of one craft cost now, at their cheapest." },
            {
                "Up to",
                96,
                nil,
                "The most the materials of one craft may cost while the product still makes a profit.",
            },
            { "Product", 96 },
            { "Profit", 96 },
            {
                "Can make",
                78,
                nil,
                "Products that can be made at a profit from the lots, merchants and stock there are now.",
            },
            { "Est./day", 66 },
            { "Sure", 90 },
            { "Best", 68, "LEFT" },
        },
        CRAFT_ROWS,
        function(row)
            UI.checkProduct(row.recipe.out)
            if UI.craftSelected == row.recipe then
                UI.craftSelected = nil
            else
                UI.craftSelected = row.recipe
            end
            UI.craftCountRecipe = nil
            UI.refresh()
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.addSureBars(UI.craftTable, 7)
    UI.craftTable.rowTooltip = function(row)
        if row.recipe then
            UI.craftTooltip(row, row.recipe)
            return true
        end
    end
    local bar = footer(p, UI.PAGE_ROW)
    bar.text:SetText(L("Material prices: the cheapest of the auction house, a merchant and your own recipes."))
    local detail = UI.strategyDetail(p)
    UI.craftDetail, UI.craftTitle, UI.craftText, UI.craftPlanText = detail, detail.title, detail.metrics, detail.lines
    UI.craftLayout = UI.strategyLayout(p, UI.craftInsight, { list }, bar, detail)
    local function importHelp(self)
        if not GameTooltip then
            return
        end
        local count = 0
        for _ in pairs(F.Engine.char().recipes or {}) do
            count = count + 1
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("Import recipes"), 1, 0.82, 0)
        GameTooltip:AddLine(
            L(
                "1. Open each of your own professions and wait for the recipe list to load. Recipes are saved automatically for this character."
            ),
            1,
            1,
            1,
            true
        )
        GameTooltip:AddLine(
            L("2. Run a Full Scan at the auction house to price materials and products."),
            1,
            1,
            1,
            true
        )
        GameTooltip:AddLine(
            L("3. Return to Deals > Crafting. Switch to All recipes to include unlearned recipes."),
            1,
            1,
            1,
            true
        )
        GameTooltip:AddLine(string.format(L("Saved recipes on this character: %d"), count), 0.59, 0.88, 0.76, true)
        UI.tipShow(GameTooltip)
    end
    UI.craftHelp = button(bar, "?", UI.PAGE_ROW, importHelp)
    UI.craftHelp:SetScript("OnEnter", importHelp)
    UI.craftHelp:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    -- Recipes the character has not learned cannot be crafted: this leaves them out of the table.
    -- The label carries the count, so the player sees what is hidden before turning it off.
    UI.craftHideButton = button(bar, "Learned recipes only", 160, function()
        F.db.settings.hideUnlearned = not F.db.settings.hideUnlearned
        UI.craftSelected = nil
        F.Engine.changed()
        UI.refresh()
    end)
    UI.craftShop = UI.strategyAction(bar, "Buy materials", UI.craftStartRun)
    UI.craftStop = button(bar, "Stop buying", 110, UI.stopMaterialRun)
    UI.craftCount = editbox(bar, 54)
    UI.craftCount:SetNumeric(true)
    UI.craftCount:SetMaxLetters(4)
    UI.craftCount:SetJustifyH("RIGHT")
    -- Product quantity is edited in the material confirmation window.  Keep
    -- the value field hidden as an internal model input so existing plans and
    -- material runs continue to use the same source of truth.
    UI.craftCount:Hide()
    UI.craftCountLabel = text(bar, "GameFontDisableSmall")
    UI.craftCountLabel:Hide()
    UI.craftCountRecipe = nil
    UI.craftCount:SetScript("OnTextChanged", function(_, userInput)
        if userInput then
            UI.craftCountRecipe = UI.craftSelected and UI.craftSelected.id or UI.craftCountRecipe
            UI.refreshCrafting()
        end
    end)
    -- The model's page row: what the list shows at the left, what to do with the selected recipe at
    -- the right, Buy materials the primary.
    UI.buttonRow(bar, { UI.craftHelp, UI.craftHideButton }, { UI.craftStop, UI.craftShop })
    UI.craftStop:ClearAllPoints()
    UI.craftStop:SetPoint("RIGHT", UI.craftShop, "LEFT", -8, 0)
    UI.craftHelp:SetWidth(UI.PAGE_ROW)
end

-- Products asked for, in crafts of the selected recipe.
local function requestedCrafts(s)
    local products = tonumber(UI.craftCount:GetText())
    if not s or not products or products <= 0 then
        return nil, products
    end
    return math.ceil(products / math.max(1, s.n or 1)), products
end

function UI.common.craftSelection(s)
    local plan
    if s and not s.missing then
        if UI.craftCountRecipe ~= s.id then
            local default = F.Crafting.plan(s.id, s)
            UI.craftCountRecipe = s.id
            UI.craftCount:SetText(default and tostring(default.output or 0) or "")
        end
        local crafts = requestedCrafts(s)
        plan = crafts and F.Crafting.plan(s.id, s, crafts, { anySales = true }) or F.Crafting.plan(s.id, s)
    elseif UI.craftCountRecipe then
        UI.craftCountRecipe = nil
        UI.craftCount:SetText("")
    end
    -- Buy materials opens the review for any learned recipe with prices: the player sets how many
    -- to make there. It was greyed when the bags held the plan or the plan did not pay, so neither
    -- more products nor a single unprofitable craft could be bought.
    local why = not s and "Select a recipe first."
        or s.learned == false and "You have not learned this recipe."
        or s.missing and "A material of this recipe has no price yet."
        or nil
    return plan, why == nil, why
end

function UI.craftStartRun()
    if UI.materialRun and UI.materialRun.owner == "craft" then
        UI.materialRunStep("craft")
        return
    end
    local s = UI.craftSelected
    if not s or s.learned == false or s.missing then
        return
    end
    local crafts, products = requestedCrafts(s)
    if not crafts then
        -- A plan that does not pay holds 0 products: start the review at one craft.
        UI.craftCount:SetText(tostring(math.max(1, s.n or 1)))
        crafts, products = requestedCrafts(s)
        if not crafts then
            return
        end
    end
    local scope = F.Engine.scope()
    local canMake = F.Crafting.canMake(s) or 0
    local function show(plan)
        if
            UI.section ~= "crafting"
            or not UI.craftSelected
            or UI.craftSelected.id ~= s.id
            or tonumber(UI.craftCount:GetText()) ~= products
            or F.Engine.scope() ~= scope
        then
            return
        end
        local title = string.format(L("Buy materials for %s"), recipeName(s))
        local subtitle = string.format(
            L("%d products  ·  %d crafts  ·  total %s"),
            products,
            crafts,
            U.money(math.floor(plan.spend + 0.5))
        )
        if products > canMake then
            subtitle = subtitle .. "  ·  " .. string.format(L("only %d profitable now"), canMake)
        end
        UI.showMaterialPopup("craft", F.Crafting.materialOrder(plan), {
            title = title,
            subtitle = subtitle,
            quantity = products,
            product = recipeName(s),
            onQuantity = function(value)
                if value and value > 0 then
                    UI.craftCount:SetText(tostring(math.floor(value)))
                    local changedCrafts, changedProducts = requestedCrafts(s)
                    local changedPlan = changedCrafts
                        and F.Crafting.plan(s.id, s, changedCrafts, { force = true, anySales = true })
                    if
                        changedPlan
                        and changedPlan.crafts == changedCrafts
                        and changedProducts == math.floor(value)
                        and UI.materialPopup
                        and UI.materialPopup.updateItems
                    then
                        local changedTitle = string.format(L("Buy materials for %s"), recipeName(s))
                        local changedSubtitle = string.format(
                            L("%d products  ·  %d crafts  ·  total %s"),
                            changedProducts,
                            changedCrafts,
                            U.money(math.floor(changedPlan.spend + 0.5))
                        )
                        UI.materialPopup.updateItems(
                            F.Crafting.materialOrder(changedPlan),
                            { title = changedTitle, subtitle = changedSubtitle, quantity = changedProducts }
                        )
                    end
                end
            end,
        }, function(apply)
            local newCrafts, newProducts = requestedCrafts(UI.craftSelected)
            local current = newCrafts and F.Crafting.plan(s.id, UI.craftSelected, newCrafts, { force = true })
            if
                not current
                or current.crafts ~= newCrafts
                or UI.section ~= "crafting"
                or tonumber(UI.craftCount:GetText()) ~= newProducts
            then
                F.Engine.notify(L("The materials changed. Check the plan again."))
                return
            end
            UI.startMaterialRun("craft", apply(F.Crafting.materialOrder(current)))
            UI.refresh()
        end)
    end
    local plan = F.Crafting.plan(s.id, s, crafts, { force = products > canMake, anySales = true })
    if not plan or plan.crafts ~= crafts then
        F.Engine.notify(L("There are too few materials for that many products."))
        return
    end
    if not UI.showMaterialPopup then
        UI.startMaterialRun("craft", F.Crafting.materialOrder(plan))
        UI.refresh()
        return
    end
    show(plan)
end

local function craftSure(e)
    if e.route == "vendor" then
        return 1, false
    end
    if e.route then
        return e.sure or e.approxSure, e.approx or not e.sure and e.approxSure ~= nil
    end
end
UI.common.craftSure = craftSure

function UI.refreshCrafting()
    local recipes = F.Crafting.profits()
    -- Keep a selected recipe across pages, but never show an old product after it disappears.
    if UI.craftSelected then
        local id = UI.craftSelected.id
        UI.craftSelected = nil
        for _, recipe in ipairs(recipes) do
            if recipe.id == id then
                UI.craftSelected = recipe
                break
            end
        end
    end
    local unlearned = F.Crafting.unlearnedCount(recipes)
    UI.craftLayout(UI.craftSelected)
    local now = F.Engine.clock()
    local rows = UI.craftTable.sort(recipes, function(e, column)
        if column == 6 then
            return F.Crafting.canMake(e, now) or -1
        end
        return ({
            recipeName(e),
            e.cost,
            F.Crafting.breakEven(e),
            e.value,
            e.profit,
            0,
            e.perDay,
            craftSure(e) or -1,
            e.route,
        })[column]
    end)
    for i, r in ipairs(UI.craftTable.rows) do
        local e = rows[i]
        if e then
            r.recipe, r.historyID = e, e.out
            r.icon:SetTexture(icon(e.out))
            -- A recipe not learned is greyed with a mark: with the setting off it is still listed,
            -- and the player must be able to tell it apart from one that can be crafted.
            local name = recipeName(e)
            r.name:SetText(
                e.learned == false and (UI.C.dim .. name .. "|r " .. UI.C.dim .. L("(not learned)") .. "|r") or name
            )
            r.cols[1]:SetText(e.cost and U.tableMoney(e.cost) or "?")
            local upTo = F.Crafting.breakEven(e)
            r.cols[2]:SetText(upTo and U.tableMoney(upTo) or "-")
            r.cols[3]:SetText(e.value and U.tableMoney(e.value) or "?")
            if e.profit then
                r.cols[4]:SetText((e.profit < 0 and UI.C.bad or UI.C.good) .. U.tableMoney(e.profit) .. "|r")
            else
                r.cols[4]:SetText("-")
            end
            local canMake = e.learned ~= false and F.Crafting.canMake(e, now) or nil
            r.cols[5]:SetText(canMake and tostring(canMake) or "-")
            r.cols[6]:SetText(e.perDay and string.format("~%.1f", e.perDay) or "-")
            UI.showSure(r, 7, craftSure(e))
            r.cols[8]:SetText(UI.routeLabel(e.route) or "")
            r.selected:SetShown(UI.craftSelected == e)
            r:Show()
        else
            r.recipe, r.historyID = nil, nil
            r:Hide()
        end
    end
    local cost, profit, expected
    for _, e in ipairs(UI.craftTable.sorted) do
        if e.cost then
            cost = (cost or 0) + e.cost
        end
        if e.profit then
            profit = (profit or 0) + math.max(0, e.profit)
            local sure = craftSure(e)
            if U.finite(sure) and e.profit > 0 then
                local gain = F.Market.expectedProfit(e.profit, e.risk, sure)
                expected = (expected or 0) + math.max(0, gain)
            end
        end
    end
    UI.craftTotals(#UI.craftTable.sorted, cost, profit, expected and math.floor(expected + 0.5))
    local shown = UI.craftSelected or rows[1]
    local id = shown and shown.out
    UI.previewMarket(UI.craftInsight, id and F.AH.keyFor(id), shown and shown.exit, not UI.craftSelected, id)
    local empty = UI.craftTable.empty
    if #rows == 0 then
        -- Every recipe is unlearned (not merely "some recipes exist"): a learned recipe with no
        -- material price is still a row, and the reason for an empty page must name the real one.
        local hiddenAll = #recipes == 0 and unlearned > 0
        empty:SetText(
            hiddenAll
                    and L(
                        "This character has not learned any saved recipes. Click Learned recipes only to show all recipes."
                    )
                or L("Open each profession window once to import recipes and compare material costs with sale prices.")
        )
        empty:Show()
    else
        empty:Hide()
    end
    UI.craftHideButton:SetShown(unlearned > 0)
    UI.craftHideButton:SetText(
        (F.db.settings.hideUnlearned and L("Learned recipes only") or L("All recipes"))
            .. (unlearned > 0 and string.format(" (%d)", unlearned) or "")
    )
    UI.craftHideButton.fitWidth() -- the count and the Ukrainian label must stay inside the button
    local s = UI.craftSelected
    local plan, canStart, why = UI.common.craftSelection(s)
    UI.craftPlanText.set(s and UI.craftPlanLines(s, plan) or {}, s and ("plan" .. s.id) or "")
    if s then
        UI.craftDetail.setIcon(s.out)
        local route = UI.routeLabel(s.route)
        UI.craftTitle:SetText(UI.C.gold .. recipeName(s) .. "|r" .. (route and ("   " .. route) or ""))
        local unknown = UI.C.warn .. L("no price") .. "|r"
        UI.craftText:SetText(
            UI.C.dim
                .. L("Materials")
                .. "|r  "
                .. (s.cost and U.money(s.cost) or unknown)
                .. "      "
                .. UI.C.dim
                .. L("Product")
                .. "|r  "
                .. (s.value and U.money(s.value) or unknown)
                .. "      "
                .. UI.C.dim
                .. L("Profit per craft")
                .. "|r  "
                .. (s.profit and UI.signed(s.profit) or "—")
                .. (plan and plan.output and string.format(L("  ·  Output %d"), plan.output) or "")
        )
    end
    UI.common.materialButton("craft", UI.craftShop, UI.craftStop, canStart, why)
end

-- A recipe row's hover, in the look of Forever Flip's item tooltips: the recipe, the Forever Flip
-- header, then Materials (each with its price and where it comes from), Product (what it sells for
-- and how fast) and the profit of one craft. The figures are the row's own (F.Crafting.profits),
-- so the hover never disagrees with the table; each is said once.
local SOURCE = { auction = "auction", merchant = "merchant", estimate = "merchant, estimated", craft = "your recipe" }

function UI.craftTooltip(owner, e)
    if not GameTooltip then
        return
    end
    local tip = GameTooltip
    local function grey(s)
        return UI.C.dim .. s .. "|r"
    end
    local function section(title)
        tip:AddLine(UI.C.head .. L(title) .. "|r")
    end
    local function line(left, right, r, g, b)
        UI.tipPair(tip, left, right, r or 0.6, g or 0.6, b or 0.6)
    end
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    local title = UI.classic and (e.name or ("#" .. e.id)) or recipeName(e)
    if e.learned == false then
        tip:SetText(title, 0.6, 0.6, 0.6)
    else
        tip:SetText(title, 1, 1, 1)
    end
    tip:AddLine(UI.C.gold .. (UI.classic and "ForeverFlip" or "Forever Flip") .. "|r  " .. grey(L("Crafting")))
    if e.learned == false then
        tip:AddLine("  " .. L("Not learned by this character: it cannot be crafted yet."), 1, 0.6, 0.3, true)
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local ctx = F.Crafting.context()
    section("Materials")
    for _, m in ipairs(e.reagents or {}) do
        local id, qty = m[1], m[2]
        local name = U.itemInfo(id) or ("#" .. id)
        local unit, source = F.Crafting.materialCost(history, id, ctx, e.out)
        local from = source and L(SOURCE[source])
        line(
            "  " .. qty .. " x " .. name .. (unit and (" " .. grey("(" .. from .. ")")) or ""),
            unit and U.money(math.floor(unit * qty + 0.5)) or UI.C.bad .. L("no price") .. "|r",
            0.85,
            0.85,
            0.85
        )
    end
    if e.missing then
        tip:AddLine(
            "  " .. L("A material of this recipe has no price yet: it needs a full scan or a merchant that sells it."),
            1,
            0.6,
            0.3,
            true
        )
    elseif e.cost then
        line("  " .. L("Materials of one craft"), U.money(e.cost))
    end
    if not e.missing then
        section("Product")
        local product = e.out and U.itemInfo(e.out) or nil
        line("  " .. (e.n or 1) .. " x " .. (product or ("#" .. tostring(e.out))), "", 0.85, 0.85, 0.85)
        if e.value then
            line(
                "  "
                    .. (
                        e.route == "vendor" and L("A merchant pays")
                        or L("Sells for") .. " " .. grey("(" .. L("after the cut and the deposit") .. ")")
                    ),
                U.money(e.value)
            )
        else
            line("  " .. L("Sells for"), e.neverSold and L("no sales seen: not counted") or L("no price yet"))
        end
        if e.route ~= "vendor" then
            for _, warning in ipairs(UI.warningLines(e.key and history[e.key], F.Engine.clock())) do
                tip:AddLine("  " .. warning, 1, 0.6, 0.25, true)
            end
            line("  " .. L("Bought a day"), e.perDay and string.format("~%.1f", e.perDay) or L("not measured yet"))
        end
        if e.profit then
            local good = e.profit >= 0
            line(
                L("Profit per craft"),
                UI.signed(e.profit),
                good and 0.25 or 1,
                good and 1 or 0.38,
                good and 0.25 or 0.38
            )
        end
    end
    tip:AddLine(
        grey(L("Material prices: the cheapest of the auction house, a merchant and your own recipes.")),
        1,
        1,
        1,
        true
    )
    UI.tipShow(tip)
end

-- The plan of the selected recipe (F.Crafting.plan), in the lines under the table: how many crafts
-- and what stopped there, each material to buy with its price limit, and the profit.
local PLAN_LIMIT = {
    sales = "a day of its sales",
    stock = "you already hold a day of its sales",
    no_sales = "the product hardly sells",
    unknown_sales = "its sales are not measured yet: one craft to try",
    price = "the next craft would not pay at the next lots' prices",
    no_profit = "it does not pay even with the cheapest materials",
    supply = "no more material is listed",
    money = "the money on hand",
    max = "the most one plan makes",
    selected = "selected number of crafts",
}
local function metric(label, value)
    return UI.C.dim .. L(label) .. "|r  " .. value
end

function UI.craftPlanLines(s, plan)
    local lines = {}
    if s.learned == false then
        lines[#lines + 1] = UI.C.warn .. L("Not learned by this character: it cannot be crafted yet.") .. "|r"
    end
    if plan then
        local reason = L(PLAN_LIMIT[plan.limit] or plan.limit)
        lines[#lines + 1] = gold("Plan")
            .. "  "
            .. string.format(L("%d crafts"), plan.crafts)
            .. (plan.output and string.format(L("  ·  Output %d"), plan.output) or "")
            .. "    "
            .. (plan.crafts == 0 and UI.C.warn or UI.C.dim)
            .. reason
            .. "|r"
    elseif s.missing then
        lines[#lines + 1] = UI.C.warn
            .. L("A material of this recipe has no price yet: it needs a full scan or a merchant that sells it.")
            .. "|r"
    else
        lines[#lines + 1] = UI.C.warn
            .. L("Product price unavailable. Check the market before planning a craft.")
            .. "|r"
    end
    if plan and plan.crafts > 0 then
        for _, mat in ipairs(plan.materials) do
            local name = U.itemInfo(mat.id) or mat.name or ("#" .. mat.id)
            local line = string.format(
                L("%s: %d needed, %d held, buy %d"),
                UI.C.head .. name .. "|r",
                mat.per * plan.crafts,
                math.min(mat.held, mat.per * plan.crafts),
                mat.buy
            )
            if mat.make > 0 then
                line = line .. string.format(L(", make %d"), mat.make)
            end
            if mat.guessed then
                line = line .. " " .. UI.C.gold .. L("(merchant price estimated)") .. "|r"
            end
            if mat.buy > 0 and mat.maxPrice then
                line = line
                    .. string.format(L(" at up to %s each, %s in all"), U.money(mat.maxPrice), U.money(mat.spend))
                    .. (mat.estimated and (" " .. UI.C.gold .. L("(usual price: no lots read)") .. "|r") or "")
            end
            local needed = mat.per * plan.crafts
            local action = metric("Have", math.min(mat.held, needed)) .. "    " .. metric("Buy", mat.buy)
            if mat.make > 0 then
                action = action .. "    " .. metric("Craft", mat.make)
            end
            if mat.guessed or mat.buy > 0 and mat.maxPrice and mat.estimated then
                lines[#lines + 1] = line
                lines.materials = lines.materials or {}
                lines.materials[#lines] = { id = mat.id, qty = mat.buy }
            else
                UI.materialLine(
                    lines,
                    line,
                    mat.id,
                    UI.C.head .. needed .. " × " .. name .. "|r",
                    action,
                    mat.buy > 0 and mat.maxPrice and metric("Up to", U.money(mat.maxPrice)) or nil,
                    metric("Cost", U.money(mat.spend)),
                    mat.buy
                )
            end
        end
        lines[#lines + 1] = gold("Profit")
            .. " "
            .. string.format(
                L("about %s for %d crafts, %s to spend"),
                UI.signed(plan.profit),
                plan.crafts,
                U.money(plan.spend)
            )
    else
        local history = F.Data.market(F.db, F.Engine.scope()).history
        local ctx = F.Crafting.context()
        for _, m in ipairs(s.reagents or {}) do
            local id, qty = m[1], m[2]
            local unit, source = F.Crafting.materialCost(history, id, ctx, s.out)
            local cost = unit and U.money(math.floor(qty * unit + 0.5)) or UI.C.warn .. L("no price") .. "|r"
            local label = source and UI.C.dim .. L(SOURCE[source] or source) .. "|r" or ""
            local name = UI.C.head .. qty .. " × " .. (U.itemInfo(id) or ("#" .. id)) .. "|r"
            local each = unit and metric("Each", U.money(math.floor(unit + 0.5))) or ""
            local total = metric("Cost", cost)
            UI.materialLine(
                lines,
                table.concat({ name, label, each, total }, "    "),
                id,
                name,
                label,
                each,
                total,
                qty
            )
        end
    end
    local sale = UI.saleLine(s.key or F.AH.keyFor(s.out), s.out)
    if sale then
        lines[#lines + 1] = sale
    end
    return lines
end

-- Profession book
-- A button under the profession book disenchants what was bought on the Disenchant page
-- (Disenchant.queue), one item a click: a spell needs a click of the player's own for each cast.
-- It is a secure button of ours casting Disenchant with the item as its target (target-bag and
-- target-slot), set for the next item before each click, out of combat only. The game's targeting
-- uses the item only while the spell waits for one, so a cast that fails never equips the item.
-- Nothing of the book is called or changed: the button is only placed under it.
local function inCombat()
    return InCombatLockdown and InCombatLockdown() or false
end

function UI.updateDisenchantButton()
    local b = UI.deButton
    if not b then
        return 0
    end
    local n = #F.Disenchant.queue()
    b:SetText(string.format(L("Disenchant bought (%d)"), n))
    if not inCombat() then
        if F.Disenchant.canDisenchant() then
            b:Show()
        else
            b:Hide()
        end
    end
    return n
end

-- Sets the button's cast for the first item of the queue; none when it is empty or a cast or loot
-- window is still running (that click would be lost on a busy cast).
function UI.aimDisenchant(b)
    if inCombat() then
        return nil
    end
    local busy = (UnitCastingInfo and UnitCastingInfo("player")) or (GetNumLootItems and (GetNumLootItems() or 0) > 0)
    local nextItem = not busy and F.Disenchant.canDisenchant() and F.Disenchant.queue()[1] or nil
    if nextItem then
        b:SetAttribute("type", "spell")
        b:SetAttribute("spell", F.Disenchant.SPELL)
        b:SetAttribute("target-bag", nextItem.bag)
        b:SetAttribute("target-slot", nextItem.slot)
    else
        b:SetAttribute("type", nil)
        b:SetAttribute("target-bag", nil)
        b:SetAttribute("target-slot", nil)
    end
    return nextItem
end

function UI.professionBook()
    local book = ProfessionsBookFrame
    if UI.deButton or not book or inCombat() then
        return
    end
    local ok, b = pcall(
        CreateFrame,
        "Button",
        "ForeverFlipDisenchantButton",
        book,
        "SecureActionButtonTemplate, UIPanelButtonTemplate"
    )
    if not ok or not b then
        return
    end
    UI.deButton = b
    b:SetSize(190, 22)
    b:SetPoint("TOPRIGHT", book, "BOTTOMRIGHT", -8, -2)
    UI.skin("button", b, nil, "Disenchant")
    if b.RegisterForClicks then
        -- Both: the secure click acts on the press when ActionButtonUseKeyDown is on (the
        -- default) and on the release when it is off. Registered for the release only, a click
        -- with the default setting did nothing.
        b:RegisterForClicks("AnyUp", "AnyDown")
    end
    b:SetScript("PreClick", function(self)
        F.Engine.input()
        UI.aimDisenchant(self)
    end)
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Forever Flip", 1, 0.82, 0)
        GameTooltip:AddLine(
            L("Disenchants the items bought on the Disenchant page, one a click, while they are in your bags."),
            1,
            1,
            1,
            true
        )
        local first = F.Disenchant.queue()[1]
        if first then
            GameTooltip:AddLine(string.format(L("Next: %s"), first.link or U.itemInfo(first.id) or "?"), 1, 1, 1)
        end
        UI.tipShow(GameTooltip)
    end)
    b:SetScript("OnLeave", function(self)
        if GameTooltip and GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end)
    -- The count follows the bags while the book is open, on a plain frame of ours: it keeps its
    -- clock while the button is hidden (a character who has not learned Disenchant yet).
    local watch = CreateFrame("Frame", nil, book)
    UI.deWatch = watch
    local since = 0
    watch:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since >= 0.5 then
            since = 0
            UI.updateDisenchantButton()
        end
    end)
    UI.updateDisenchantButton()
end
