-- Shopping preview and seller controls.
local UI = ForeverFlip.UI
local F, U, L = UI.shared.F, UI.shared.U, UI.shared.L
local button, text, edit = UI.shared.button, UI.shared.text, UI.shared.editbox
local icon = UI.shared.icon
local S = F.Shopping

-- A mistyped budget or a single hour must not remove a working limit.
function UI.common.readPlan(fromBox, toBox, budgetBox, dailyBox)
    local function number(box, low, high)
        local value = box:GetText()
        if value == "" then
            return nil
        end
        local n = tonumber(value)
        if not U.finite(n) or n < low or high and n > high or n ~= math.floor(n) then
            return false
        end
        return n
    end
    local from, to = number(fromBox, 0, 23), number(toBox, 0, 23)
    local perDay = number(dailyBox, 1)
    local text = budgetBox:GetText()
    local budget = U.parseMoney(text, true)
    if
        from == false
        or to == false
        or perDay == false
        or from and (not to or from == to)
        or to and not from
        or text ~= "" and (not budget or budget <= 0)
    then
        F.Engine.notify("values")
        return nil
    end
    return { from = from, to = to, budget = budget, perDay = perDay }
end

function UI.common.saveBidPlan()
    if not UI.myBidSelected then
        F.Engine.notify("select_item")
        return
    end
    local plan = UI.common.readPlan(UI.myBidFrom, UI.myBidTo, UI.myBidBudget, UI.myBidPerDay)
    if plan and F.Bids.setPlan(UI.myBidSelected, plan) then
        F.Engine.notify("saved")
        UI.refresh()
    end
end

function UI.common.addShoppingRule()
    local rawMax, rawQty = UI.shopMax:GetText(), UI.shopQty:GetText()
    local max, percent = S.parseMax(rawMax == "" and not UI.classic and "1s" or rawMax)
    local qty = tonumber(rawQty)
    if not max and not percent or rawQty ~= "" and (not U.finite(qty) or qty < 1 or qty ~= math.floor(qty)) then
        F.Engine.notify("values")
        return
    end
    if not qty and not UI.classic then
        qty = 20
    end
    local typed, draft = UI.shopItem:GetText(), UI.shopDraft
    local function addItem(key, name, message)
        if not key then
            F.Engine.notify(message)
            return
        end
        if not S.add(key, max, qty, name, nil, percent) then
            F.Engine.notify(L("Invalid price range. Check the minimum and maximum."))
            return
        end
        if UI.shopItem:GetText() == typed and UI.shopDraft == draft then
            UI.shopItem:SetText("")
            UI.shopDraft = nil
            if UI.section == "shop" and not UI.shopHidden then
                UI.revealShopping = key
                UI.selectShopping(key)
            end
        end
        F.Engine.notify("saved")
    end
    if draft and typed == draft.name then
        addItem(draft.key, draft.name)
    else
        F.Engine.notify("looking")
        S.find(typed, addItem)
    end
end

-- Selecting a row asks about this exact key, including an equipment suffix. It never submits a
-- purchase. Clicking the selected row again, or Buy while the server is busy, left a check under
-- way or a fresh one alone: each click threw the checked lots away and searched again, and the list
-- kept showing "checking". Check price (`force`) always checks again.
function UI.selectShopping(key, force)
    if not key or not S.saved(key) or UI.shopHidden then
        return
    end
    local again = UI.shopSelected == key
    UI.shopSelected, UI.shopSelectedAt = key, F.Engine.clock()
    if not force and again then
        local d = S.savedDeal(key)
        local fresh = d and d.verified and F.Engine.clock() - d.verified <= F.Deals.FRESH
        if F.Deals.pending(key) or fresh then
            UI.refresh()
            return
        end
    end
    F.Trade.checkSelection(key)
    UI.refresh()
end

function UI.openShopping(key)
    UI.show("shop")
    if key and S.saved(key) then
        UI.revealShopping = key
        UI.selectShopping(key)
    end
end

function UI.revealShoppingRow(rows)
    if not UI.revealShopping or UI.shopHidden then
        return rows
    end
    local t = UI.shopTable
    for i, row in ipairs(t.sorted) do
        if row.key == UI.revealShopping then
            t.offset = math.max(i - t.size, math.min(t.offset, i - 1))
            rows = t.window(t.sorted)
            break
        end
    end
    UI.revealShopping = nil
    return rows
end

function UI.buyShopping()
    local key, T = UI.shopSelected, F.Trade
    if UI.section ~= "shop" or UI.shopHidden or not key then
        return
    end
    local d, op = S.savedDeal(key), T.op
    if op then
        if d and op.shoppingRule == S.saved(key) and T.matchesQuote(key, "shop") then
            T.confirmClick()
        end
        return
    end
    if not d or not T.readyToBuy(d) then
        UI.selectShopping(key)
        return
    end
    -- The same key may also be a profitable vendor or resale deal.
    -- Buy for personal use at the list limits only.
    local ok, why = T.buy(key, "shop")
    if ok then
        T.op.shoppingRule = S.saved(key)
    else
        F.Engine.notify(why)
    end
end

-- Use the same exact listing check and hardware clicks as the Buy page. A saved shopping
-- rule can have a different quantity, price or schedule and must stay independent of this plan.
local function releaseMaterial(it)
    if it.op and it.op == F.Trade.op then
        F.Trade.cancel()
    end
    if it.deal and it.deal == F.Deals.browseOffer then
        F.Deals.browseOffer = nil
    end
    it.op, it.deal = nil, nil
end

local function clearRun()
    local run = UI.materialRun
    if run then
        local it = run.items[run.i]
        if it then
            releaseMaterial(it)
        end
        UI.materialRun = nil
    end
end
UI.common.clearMaterialRun = clearRun

-- A compact confirmation window shared by Crafting and Levelling.  It keeps
-- the purchase plan visible before any auction-house request is sent.
local materialPopup
local MATERIAL_ROWS = 8

local function materialRow(w, i)
    local theme, colors = UI.theme, UI.theme and UI.theme.rgb
    local r = CreateFrame("Frame", nil, w, theme and nil or "InsetFrameTemplate")
    if theme then
        theme.surface(r, i % 2 == 0 and colors.panel2 or colors.panel, colors.hair)
    end
    local accent = theme and theme.rect(r, "ARTWORK", 0, colors.blue, 0.65)
    if accent and accent.SetPoint then
        r.accent = accent
        accent:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -1)
        accent:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 1)
        accent:SetWidth(2)
    end
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(34, 34)
    r.icon:SetPoint("LEFT", r, "LEFT", 8, 0)
    r.name = text(r, "GameFontHighlight")
    if theme then
        r.name:SetFontObject(theme.strong("ForeverFlipMaterialRow", 12, colors.white))
    end
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -1)
    r.name:SetWordWrap(false)
    r.status = text(r, "GameFontHighlightSmall")
    if theme then
        r.status:SetFontObject(theme.text("ForeverFlipMaterialRowStatus", 10, colors.info))
    else
        r.status:SetTextColor(0.55, 0.75, 1)
    end
    r.status:SetPoint("RIGHT", r, "RIGHT", -10, 0)
    r.status:SetJustifyH("RIGHT")
    r.status:SetWordWrap(false)
    r.name:SetPoint("RIGHT", r.status, "LEFT", -8, 0)
    r.detail = text(r, "GameFontHighlightSmall")
    if theme then
        r.detail:SetFontObject(theme.text("ForeverFlipMaterialRowDetail", 11, colors.muted))
    else
        r.detail:SetTextColor(0.7, 0.7, 0.7)
    end
    r.detail:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 1)
    r.detail:SetPoint("RIGHT", r.status, "LEFT", -8, 0)
    r.detail:SetWordWrap(false)
    return r
end

local function fillMaterialRow(r, item, product, color)
    r.icon:SetTexture(icon(item.id))
    r.name:SetText(item.name or U.itemInfo(item.id) or string.format(L("Item %d"), item.id))
    local unit = item.max or item.unit
    local total = item.total or item.cost or unit and unit * item.qty
    local detail = string.format(
        L("Buy %d  ·  %s each  ·  %s total"),
        item.qty,
        unit and U.money(unit) or "?",
        total and U.money(total) or "?"
    )
    if product then
        detail = detail .. "  ·  " .. string.format(L("for %s"), product)
    end
    r.detail:SetText(detail)
    if color and r.accent and type(r.accent) ~= "function" and r.accent.SetColorTexture then
        r.accent:SetColorTexture(color[1], color[2], color[3], 0.72)
    end
end

local function ensureMaterialPopup()
    if materialPopup then
        return materialPopup
    end
    local theme, colors = UI.theme, UI.theme and UI.theme.rgb
    local w = CreateFrame("Frame", "ForeverFlipMaterialPlan", UIParent, theme and nil or "InsetFrameTemplate")
    materialPopup = w
    UI.materialPopup = w
    w:SetFrameStrata("DIALOG")
    if w.SetToplevel then
        w:SetToplevel(true)
    end
    w:SetMovable(true)
    w:EnableMouse(true)
    w:SetClampedToScreen(true)
    w.running = false
    w.completed = false
    w.positioned = false
    if theme then
        theme.panel(w, colors.panel, colors.line)
        -- Use the same branded shell and violet rule as the main Forever Flip window.
        theme.box(w, "BACKGROUND", -8, "window")
    end
    w.header = CreateFrame("Frame", nil, w)
    w.header:SetPoint("TOPLEFT", w, "TOPLEFT", 12, -8)
    w.header:SetPoint("TOPRIGHT", w, "TOPRIGHT", -52, -8)
    w.header:SetHeight(52)
    w.header:EnableMouse(true)
    w.header:RegisterForDrag("LeftButton")
    w.header:SetScript("OnDragStart", function()
        w:StartMoving()
    end)
    w.header:SetScript("OnDragStop", function()
        w:StopMovingOrSizing()
        w.positioned = true
        local point, _, relPoint, x, y = w:GetPoint(1)
        if point and x and y and F.db and F.db.settings then
            F.db.settings.materialPopupPos = { point, relPoint or point, math.floor(x + 0.5), math.floor(y + 0.5) }
        end
    end)
    local headerRule = theme and theme.rect(w.header, "ARTWORK", 0, colors.blue, 0.9)
    if headerRule and headerRule.SetPoint then
        headerRule:SetPoint("BOTTOMLEFT", w.header, "BOTTOMLEFT", 4, 0)
        headerRule:SetPoint("BOTTOMRIGHT", w.header, "BOTTOMRIGHT", -4, 0)
        headerRule:SetHeight(1)
        w.headerRule = headerRule
    end
    w.headerIcon = w.header:CreateTexture(nil, "ARTWORK")
    w.headerIcon:SetSize(22, 22)
    -- Without a point the icon sat at the window's centre and pushed the title into the corner.
    w.headerIcon:SetPoint("TOPLEFT", w.header, "TOPLEFT", 8, -6)
    if theme then
        theme.asset(w.headerIcon, "icon-shopping-bag", 22, 22)
        w.headerIcon:SetVertexColor(colors.blue[1], colors.blue[2], colors.blue[3])
    end
    w.title = text(w, "GameFontHighlight")
    if theme then
        w.title:SetFontObject(theme.strong("ForeverFlipMaterialTitle", 16, colors.white))
    else
        w.title:SetTextColor(1, 0.82, 0)
    end
    w.title:SetPoint("TOPLEFT", w.headerIcon, "TOPRIGHT", 10, 1)
    w.title:SetPoint("RIGHT", w.header, "RIGHT", -6, 0)
    w.title:SetJustifyH("LEFT")
    w.title:SetWordWrap(false)
    w.subtitle = text(w, "GameFontHighlightSmall")
    if theme then
        w.subtitle:SetFontObject(theme.text("ForeverFlipMaterialSubtitle", 11, colors.muted))
    else
        w.subtitle:SetTextColor(0.7, 0.7, 0.7)
    end
    w.subtitle:SetPoint("TOPLEFT", w.title, "BOTTOMLEFT", 0, -5)
    w.subtitle:SetPoint("RIGHT", w.header, "RIGHT", -6, 0)
    w.subtitle:SetJustifyH("LEFT")
    w.subtitle:SetWordWrap(false)
    w.rows, w.offset = {}, 0
    -- The list shows MATERIAL_ROWS rows and scrolls the rest with the addon's own bar, because a
    -- long Levelling plan (14 materials for Enchanting) ran past the window's bottom edge.
    w.listAnchor = CreateFrame("Frame", nil, w)
    w.listAnchor:SetSize(1, 1)
    local function scrollTo(offset)
        local most = math.max(0, #(w.items or {}) - (w.visible or 0))
        w.offset = math.max(0, math.min(most, math.floor(offset or 0)))
        if w.paintRows then
            w.paintRows()
        end
    end
    local function wheel(_, delta)
        scrollTo((w.offset or 0) - (delta or 0))
    end
    w.scrollTo = scrollTo
    w.bar = UI.scrollBar(w, w.listAnchor, 100, scrollTo, wheel)
    w.bar.autoHide = true
    if w.EnableMouseWheel then
        w:EnableMouseWheel(true)
    end
    w:SetScript("OnMouseWheel", wheel)
    w.close = UI.closeControl(w)
    w.close:SetPoint("TOPRIGHT", w, "TOPRIGHT", -12, -12)
    w.cancel = button(w, "Cancel", 120, function()
        w.running, w.completed = false, false
        if UI.materialRun and UI.materialRun.owner == w.owner then
            UI.stopMaterialRun()
        end
        w:Hide()
    end)
    w.confirm = button(w, "Buy materials", 170, function()
        if w.running then
            UI.materialRunStep(w.owner)
        elseif w.onConfirm then
            w.onConfirm()
        end
        if UI.materialRun and UI.materialRun.owner == w.owner then
            w.running, w.completed = true, false
        end
        if w.syncRun then
            w.syncRun()
        end
    end)
    if theme then
        theme.variant(w.confirm, "primary", true)
    end
    w.quantityBox = CreateFrame("Frame", nil, w, theme and nil or "InsetFrameTemplate")
    if theme then
        theme.surface(w.quantityBox, colors.panel2, colors.line)
    end
    w.quantityBox:SetHeight(34)
    w.quantityLabel = text(w.quantityBox, "GameFontHighlightSmall")
    if theme then
        w.quantityLabel:SetFontObject(theme.text("ForeverFlipMaterialQuantity", 11, colors.muted))
    else
        w.quantityLabel:SetTextColor(0.7, 0.7, 0.7)
    end
    w.quantity = edit(w.quantityBox, 70)
    w.quantity:SetNumeric(true)
    w.quantity:SetMaxLetters(5)
    w.quantity:SetJustifyH("RIGHT")
    w.quantity:SetScript("OnTextChanged", function(_, user)
        if user and w.onQuantity then
            w.onQuantity(tonumber(w.quantity:GetText()))
        end
    end)
    w.quantityIcon = w.quantityBox:CreateTexture(nil, "ARTWORK")
    w.quantityIcon:SetSize(16, 16)
    if theme then
        theme.asset(w.quantityIcon, "icon-package", 16, 16)
        w.quantityIcon:SetVertexColor(colors.word[1], colors.word[2], colors.word[3])
    end
    w.close:SetScript("OnClick", function()
        w.running, w.completed = false, false
        if UI.materialRun and UI.materialRun.owner == w.owner then
            UI.stopMaterialRun()
        end
        w:Hide()
    end)
    return w
end

local function paintMaterialPopup(owner, items, options, onConfirm)
    local w = ensureMaterialPopup()
    local theme, colors = UI.theme, UI.theme and UI.theme.rgb
    options = options or {}
    local rows = {}
    for _, item in ipairs(items or {}) do
        if item and item.id and item.qty and item.qty > 0 then
            rows[#rows + 1] = item
        end
    end
    local rowHeight = 48
    local head = options.quantity ~= nil and 142 or 102
    local foot = 66
    local visible = math.min(#rows, MATERIAL_ROWS)
    local listHeight = math.max(1, visible) * rowHeight
    local height = head + listHeight + foot
    local width = 590
    w:SetSize(width, height)
    if UI.scaleWindow then
        UI.scaleWindow(w, width, height)
    end
    if not w.positioned then
        local at = F.db and F.db.settings and F.db.settings.materialPopupPos
        if type(at) == "table" and type(at[3]) == "number" and type(at[4]) == "number" then
            w:ClearAllPoints()
            w:SetPoint(at[1] or "CENTER", UIParent, at[2] or at[1] or "CENTER", at[3], at[4])
            w.positioned = true
        else
            w:ClearAllPoints()
            w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end
    end
    w.title:SetText(options.title or L("Buy materials"))
    w.subtitle:SetText(options.subtitle or L("Review the materials, limits and total before buying."))
    w.quantityBox:SetShown(options.quantity ~= nil)
    if options.quantity ~= nil then
        w.quantityLabel:SetText(L("Products"))
        w.quantityBox:ClearAllPoints()
        w.quantityBox:SetPoint("TOPLEFT", w, "TOPLEFT", 20, -80)
        w.quantityBox:SetPoint("TOPRIGHT", w, "TOPRIGHT", -20, -80)
        w.quantityIcon:SetPoint("LEFT", w.quantityBox, "LEFT", 12, 0)
        w.quantityLabel:SetPoint("LEFT", w.quantityIcon, "RIGHT", 8, 0)
        w.quantity:SetText(tostring(options.quantity))
        w.quantity:SetPoint("RIGHT", w.quantityBox, "RIGHT", -10, 0)
    end
    w.items, w.visible, w.product = rows, visible, options.product or false
    w.accentColor = options.accent or colors and colors.blue or false
    w.listAnchor:ClearAllPoints()
    w.listAnchor:SetPoint("BOTTOMRIGHT", w, "TOPRIGHT", -30, -head)
    w.bar.resize(listHeight)
    for i = #w.rows + 1, visible do
        w.rows[i] = materialRow(w, i)
    end
    for i, r in ipairs(w.rows) do
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", w, "TOPLEFT", 24, -head - (i - 1) * rowHeight)
        r:SetPoint("TOPRIGHT", w, "TOPRIGHT", -36, -head - (i - 1) * rowHeight)
        r:SetHeight(rowHeight - 4)
    end
    w.paintRows = function()
        local most = math.max(0, #w.items - w.visible)
        w.offset = math.max(0, math.min(most, w.offset or 0))
        for i, r in ipairs(w.rows) do
            local index = w.offset + i
            local item = i <= w.visible and w.items[index]
            if item then
                fillMaterialRow(r, item, w.product, w.accentColor)
                r.status:SetText(w.statusOf and w.statusOf(index, item) or "")
                r:Show()
            else
                r:Hide()
            end
        end
        w.bar.update(w.offset, #w.items, w.visible)
    end
    w.offset = 0
    w.statusOf = false
    w.paintRows()
    if not w.footerRule or type(w.footerRule) == "function" or not w.footerRule.SetPoint then
        local footerRule = theme and theme.rect(w, "ARTWORK", 0, colors.line, 0.9)
        if footerRule and footerRule.SetPoint then
            w.footerRule = footerRule
        end
    end
    if w.footerRule and type(w.footerRule) ~= "function" and w.footerRule.SetPoint then
        w.footerRule:ClearAllPoints()
        w.footerRule:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 20, foot - 4)
        w.footerRule:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -20, foot - 4)
        w.footerRule:SetHeight(1)
    end
    w.cancel:SetHeight(32)
    w.confirm:SetHeight(32)
    w.cancel:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -20, 16)
    w.confirm:SetPoint("RIGHT", w.cancel, "LEFT", -8, 0)
    w.onConfirm = onConfirm
    w.onQuantity = options.onQuantity
    w.owner = owner
    if not UI.materialRun or UI.materialRun.owner ~= owner then
        w.running, w.completed = false, false
        w.quantity:SetEnabled(true)
    end
    w.currentOptions = options
    w.updateItems = function(nextItems, nextOptions)
        nextOptions = nextOptions or {}
        local merged = {}
        for key, value in pairs(w.currentOptions or {}) do
            merged[key] = value
        end
        for key, value in pairs(nextOptions) do
            merged[key] = value
        end
        -- Keep the same callbacks and the current quantity editor while the
        -- material rows are repainted after a quantity change.
        merged.onConfirm = nil
        local quantity = w.quantity:GetText()
        local updated = paintMaterialPopup(owner, nextItems, merged, onConfirm)
        if merged.quantity ~= nil and quantity ~= "" then
            updated.quantity:SetText(quantity)
        end
        return updated
    end
    w.syncRun = function()
        if not w:IsShown() then
            return
        end
        local run = UI.materialRun
        if run and run.owner == w.owner then
            w.running, w.completed = true, false
            w.items = run.items
            local current = run.items[run.i]
            local label, enabled = L("Buy materials"), false
            if current then
                if current.request then
                    label = L("Checking...")
                elseif current.op then
                    label = current.op.state == "quoted" and L("Confirm purchase")
                        or current.op.state == "quote" and L("Asking the price...")
                        or L("Buying…")
                    enabled = current.op.state == "quoted"
                elseif current.failed then
                    label, enabled = L("Check price"), true
                elseif current.deal then
                    label, enabled = string.format(L("Buy %s (%d/%d)"), current.name, run.i, #run.items), true
                else
                    label, enabled = L("Check price"), true
                end
            else
                w.completed = true
                label = L("Completed")
            end
            w.confirm:SetText(label)
            w.quantity:SetEnabled(not w.running)
            w.confirm:SetEnabled(
                (
                    (enabled and F.AH.isOpen() and not F.Trade.busy())
                    or current and current.op and current.op.state == "quoted"
                )
                        and true
                    or false
            )
            w.statusOf = function(index, item)
                return index < run.i and L("bought")
                    or index > run.i and L("queued")
                    or item.request and L("Checking...")
                    or item.op and (item.op.state == "quoted" and L("Confirm purchase") or L("Buying…"))
                    or item.failed and L("Check price")
                    or item.deal and L("ready")
                    or L("queued")
            end
            -- Keep the material being bought in view while the run moves down the list.
            if run.i > w.offset + w.visible then
                w.offset = run.i - w.visible
            elseif run.i <= w.offset then
                w.offset = math.max(0, run.i - 1)
            end
            w.paintRows()
        elseif w.completed then
            w.completed = true
            w.quantity:SetEnabled(false)
            w.confirm:SetText(L("Completed"))
            w.confirm:SetEnabled(false)
            w.statusOf = function()
                return L("bought")
            end
            w.paintRows()
        elseif w.running then
            w.running = false
            w.quantity:SetEnabled(true)
            w.confirm:SetText(L("Buy materials"))
            w.confirm:SetEnabled(false)
        else
            -- A popup can be opened again after Stop or after a completed run. Re-enable its
            -- initial action instead of leaving the disabled state from the previous run behind.
            w.quantity:SetEnabled(true)
            w.confirm:SetText(L("Buy materials"))
            w.confirm:SetEnabled(F.AH.isOpen() and not F.Trade.busy())
        end
    end
    w:Show()
    w.syncRun()
    return w
end

function UI.showMaterialPopup(owner, items, options, onConfirm)
    if not items or not items[1] then
        F.Engine.notify("craft_nothing")
        return nil
    end
    return paintMaterialPopup(owner, items, options, onConfirm)
end

function UI.refreshMaterialPopup()
    if materialPopup and materialPopup:IsShown() and materialPopup.syncRun then
        materialPopup.syncRun()
    end
end

local function checkMaterial(run, it, qty)
    local D = F.Deals
    local item = U.parseKey(it.key)
    local request = { key = it.key, scope = run.scope, qty = item.kind == "commodity" and qty or 1, partial = true }
    it.request, it.deal, it.failed, it.repriced = request, nil, nil, nil
    local function receive(_, rows, complete)
        if UI.materialRun ~= run or run.items[run.i] ~= it or it.request ~= request then
            return
        end
        local d, why = D.browsePrice(request, rows, complete)
        it.request = nil
        if d then
            -- The planned price may be gone by the time the run reaches this material. The run still
            -- buys at the current price on the next click, and says so first; the tables show the
            -- new price from the listings just read.
            it.deal = d
            D.holdUntil = math.max(D.holdUntil or 0, F.Engine.clock() + D.SELECTED_HOLD)
            if d.maxUnit > it.max or d.cost > it.budget or d.qty < qty then
                it.repriced = true
                F.Engine.notify(
                    string.format(
                        L("The planned price for %s is gone. Buy %d for %s at the current price (up to %s each)."),
                        it.name,
                        d.qty,
                        U.money(d.cost),
                        U.money(d.maxUnit)
                    )
                )
            else
                F.Engine.notify(string.format(L("Buy %d x %s for %s"), d.qty, it.name, U.money(d.cost)))
            end
            UI.refresh()
        else
            it.failed = true
            if why == "spend_limit" or why == "no_money" then
                F.Engine.notify(why)
            elseif why == "ignored" then
                F.Engine.notify(L("The item or its seller is on your ignore list."))
            elseif why == "search_failed" then
                F.Engine.notify(L("The price check failed. Click to try again."))
            else
                F.Engine.notify(string.format(L("No %s at the planned price. Check again or stop buying."), it.name))
            end
        end
    end
    if not D.enqueue(it.key, receive, request, nil, true, nil, "listings") then
        receive()
    end
end

function UI.startMaterialRun(owner, items)
    if not F.AH.isOpen() or F.Trade.busy() then
        return nil
    end
    clearRun()
    local run = { owner = owner, scope = F.Engine.scope(), items = {}, i = 1 }
    if owner == "craft" then
        run.recipe, run.count = UI.craftSelected and UI.craftSelected.id, UI.craftCount:GetText()
    else
        run.plan = UI.levelling.plan
    end
    for _, it in ipairs(items or {}) do
        if U.parseKey(it.key) and it.qty > 0 and it.max and it.max > 0 then
            if S.blocked(it.key) then
                F.Engine.notify(L("The item or its seller is on your ignore list."))
                return nil
            end
            it.target, it.left = F.Crafting.have(it.id) + it.qty, it.qty
            it.budget = it.total or it.qty * it.max
            it.name = U.itemInfo(it.id) or it.name or string.format(L("Item %d"), it.id)
            run.items[#run.items + 1] = it
        end
    end
    if not run.items[1] then
        F.Engine.notify("craft_nothing")
        return nil
    end
    UI.materialRun = run
    F.Engine.notify("run_checking")
    UI.materialRunCurrent(owner)
    return run
end

function UI.materialRunCurrent(owner)
    local run = UI.materialRun
    if not run or owner and run.owner ~= owner then
        return nil
    end
    if
        not F.AH.isOpen()
        or run.scope ~= F.Engine.scope()
        or run.owner == "level" and run.plan ~= UI.levelling.plan
        or run.owner == "craft"
            and (not UI.craftSelected or run.recipe ~= UI.craftSelected.id or run.count ~= UI.craftCount:GetText())
    then
        clearRun()
        return nil
    end
    while run.items[run.i] do
        local it = run.items[run.i]
        if it.op and it.op ~= F.Trade.op then
            -- The server confirms a purchase before a mail or bag update reaches the addon.
            if it.op.result == "bought" then
                it.left = it.left - it.op.qty
                it.budget = it.budget - it.op.cost
            elseif it.op.state == "awaiting" and (not it.op.result or it.op.result == "buy_no_answer") then
                -- A late reply can still settle this purchase. Keep the Journal warning visible.
                clearRun()
                return nil
            end
            releaseMaterial(it)
        end
        local qty = math.min(it.left, it.target - F.Crafting.have(it.id))
        if it.op and it.op.state == "awaiting" then
            return it, run
        end
        if it.deal and it.deal.qty > qty then
            releaseMaterial(it)
        end
        if qty > 0 then
            if not it.request and not it.deal and not it.failed and not F.Trade.busy() then
                checkMaterial(run, it, qty)
            end
            return it, run
        end
        run.i = run.i + 1
    end
    local completedOwner = run.owner
    clearRun()
    if materialPopup and materialPopup.owner == completedOwner then
        materialPopup.running = false
        materialPopup.completed = true
        if materialPopup.syncRun then
            materialPopup.syncRun()
        end
    end
    F.Engine.notify("materials_bought")
    return nil
end

function UI.stopMaterialRun()
    clearRun()
    UI.refresh()
end

function UI.materialRunStep(owner)
    local it = UI.materialRunCurrent(owner)
    local D, T = F.Deals, F.Trade
    if not it or it.request then
        return
    end
    if T.op then
        if it.op == T.op and T.matchesQuote(it.key, "browse") then
            T.confirmClick()
        end
        return
    end
    local d = it.deal
    if not d or not T.canBuy(d) or d.kind ~= "commodity" and not F.AH.searchedLast(d.id, d.key) then
        releaseMaterial(it)
        it.failed = nil
        UI.materialRunCurrent(owner)
    elseif not T.readyToBuy(d) then
        D.holdUntil = F.Engine.clock() + D.SELECTED_HOLD
        F.Engine.notify("buy_busy")
    else
        D.browseOffer = d
        local ok, why = T.buy(it.key, "browse")
        if ok then
            it.op = T.op
        else
            releaseMaterial(it)
            F.Engine.notify(why)
        end
    end
    UI.refresh()
end

function UI.common.materialButton(owner, button, stop, canStart)
    local it, run = UI.materialRunCurrent(owner)
    local label = L("Buy materials")
    if it then
        if it.op then
            label = it.op.state == "quoted" and L("Confirm purchase")
                or it.op.state == "quote" and L("Asking the price...")
                or L("Buying…")
        elseif it.failed then
            label = L("Check price")
        else
            label = string.format(L("Buy %s (%d/%d)"), it.name, run.i, #run.items)
        end
    end
    if button:GetText() ~= label then
        button:SetText(label)
        if button.fitLabel then
            button:fitLabel()
        end
    end
    stop:SetShown(it ~= nil)
    local ready = it and not it.request and (not F.Trade.busy() or it.op and it.op.state == "quoted")
    local enabled = F.AH.isOpen() and (ready or not it and canStart and not F.Trade.busy()) or false
    button:SetEnabled(enabled)
    -- A greyed button said nothing: players took it for a bug when their bags already held the plan.
    local why = nil
    if not enabled and not it then
        why = not F.AH.isOpen() and "Open the auction house to buy materials."
            or F.Trade.busy() and "Another auction house action is running. Wait for it to end."
            or "Nothing to buy: your bags already hold every material of this plan."
    end
    button.ffDisabledWhy = why
    if not button.ffWhyHooked then
        button.ffWhyHooked = true
        button:SetMotionScriptsWhileDisabled(true)
        local enter, leave = button:GetScript("OnEnter"), button:GetScript("OnLeave")
        button:SetScript("OnEnter", function(self, ...)
            if self.ffDisabledWhy and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(L("Buy materials"), 1, 0.82, 0, 1, true)
                GameTooltip:AddLine(L(self.ffDisabledWhy), 1, 1, 1, true)
                UI.tipShow(GameTooltip)
            elseif enter then
                enter(self, ...)
            end
        end)
        button:SetScript("OnLeave", function(self, ...)
            if GameTooltip then
                GameTooltip:Hide()
            end
            if leave then
                leave(self, ...)
            end
        end)
    end
    return it ~= nil
end

-- A separate action row keeps the list controls available on small windows.
function UI.createShoppingActions(p, list)
    local bar = CreateFrame("Frame", nil, p)
    local base = UI.classic and 100 or UI.PAGE_FOOT + UI.DEAL_DETAIL + 2 * UI.PAGE_GAP
    bar:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, base)
    bar:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, base)
    bar:SetHeight(46)
    local theme = UI.theme
    if theme then
        local c = theme.rgb
        theme.panel(bar, c.panel, c.line)
        local tile = theme.rect(bar, "ARTWORK", 0, c.word, 0.1)
        tile:SetPoint("LEFT", bar, "LEFT", 8, 0)
        tile:SetSize(32, 32)
        bar.stateIcon = bar:CreateTexture(nil, "OVERLAY")
        bar.stateIcon:SetPoint("CENTER", tile, "CENTER")
        function bar.paint(glyph, color)
            if bar.glyph ~= glyph then
                bar.glyph = glyph
                theme.asset(bar.stateIcon, "icon-" .. glyph, 18, 18)
            end
            local tint = c[color]
            bar.stateIcon:SetVertexColor(tint[1], tint[2], tint[3])
            tile:SetColorTexture(tint[1], tint[2], tint[3], 0.10)
        end
    end
    UI.shopBar = bar
    local function action(label, width, previous, click)
        local b = UI.shared.button(bar, label, width, click)
        b:SetHeight(UI.PAGE_ROW or 24)
        b:SetPoint("RIGHT", previous or bar, previous and "LEFT" or "RIGHT", -7, 0)
        return b
    end
    UI.shopBuy = action("Buy", 158, nil, UI.buyShopping)
    if UI.theme then
        UI.theme.variant(UI.shopBuy, "primary", true)
    end
    UI.shopCheck = action("Check price", 111, UI.shopBuy, function()
        UI.selectShopping(UI.shopSelected, true)
    end)
    UI.shopCancel = action("Cancel", 94, UI.shopBuy, function()
        F.Trade.cancel()
        UI.refresh()
    end)
    UI.shopIngredients = action("Buy materials", 129, UI.shopCheck, function()
        local key = S.shopIngredients(UI.shopSelected)
        if key then
            UI.openShopping(key)
        else
            F.Engine.notify("craft_nothing")
        end
    end)
    if theme then
        UI.shopCheck:SetWidth(151)
        UI.shopCancel:SetWidth(132)
        UI.shopIngredients:SetWidth(178)
        UI.shopBuy:SetWidth(188)
        theme.buttonIcon(UI.shopCheck, "scan-search")
        theme.buttonIcon(UI.shopBuy, "shopping-cart")
        theme.buttonIcon(UI.shopCancel, "x")
        theme.buttonIcon(UI.shopIngredients, "hammer")
    end
    UI.tip(
        UI.shopIngredients,
        "Buy materials",
        "Adds missing ingredients for the quantity on your list. Keeps the finished item and your existing limits.",
        "ANCHOR_TOP"
    )
    local function line(y, name, colour)
        local label = UI.shared.text(bar, "GameFontHighlightSmall")
        label:SetPoint("LEFT", bar, "LEFT", theme and 51 or 10, y)
        if UI.theme then
            local font = y > 0 and theme.strong or theme.text
            label:SetFontObject(font(name, y > 0 and 12 or 11, theme.rgb[colour]))
        end
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        UI.hoverOnly(label)
        return label
    end
    bar.summary = line(9, "ForeverFlipShopSummary", "white")
    bar.detail = line(-9, "ForeverFlipShopDetail", "muted")
    function bar.layout(selected)
        if bar.expanded ~= selected then
            bar.expanded = selected
            bar:SetShown(selected)
            list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, base + (selected and 54 or 0))
        end
    end
    bar.layout(false)
end

local function overview(source)
    local parts = {}
    if source.merchant then
        parts[1] = L("Vendor") .. " " .. (source.estimated and "~" or "") .. U.noteMoney(source.merchant)
    end
    if source.recipe then
        local terms = {}
        for i, part in ipairs(source.parts) do
            local name = U.itemInfo(part.id) or ("item:" .. part.id)
            local price = part.price and U.noteMoney(part.price) or "?"
            terms[i] = part.qty .. " × " .. name .. " (" .. price .. ")"
        end
        local yield = source.recipe.n > 1 and " / " .. source.recipe.n or ""
        local cost = source.craft and U.noteMoney(math.ceil(source.craft)) or "?"
        parts[#parts + 1] = L("Craft") .. " ~" .. cost .. " = (" .. table.concat(terms, " + ") .. ")" .. yield
    end
    return table.concat(parts, "  ·  ")
end

local function shoppingProgress(key)
    local phase, elapsed, n, total = F.Deals.checkProgress(key)
    if not phase then
        return
    end
    local status
    if phase == "queued" then
        status = L("Waiting for the auction house")
    elseif phase == "browse" then
        status = L("Finding the exact item")
    elseif phase == "pages" then
        status = string.format(L("Reading auction page %d"), n)
    elseif phase == "versions" then
        status = string.format(L("Checking item variant %d/%d"), n, total)
    else
        status = L("Checking live prices")
    end
    return elapsed > 0 and status .. "  ·  " .. string.format(L("%d s"), elapsed) or status
end

function UI.refreshShoppingActions(key, history, ctx)
    local e = key and S.saved(key)
    local bar, T = UI.shopBar, F.Trade
    if T.op and T.op.shoppingRule and T.op.shoppingRule ~= e then
        T.cancel()
    end
    bar.layout(e ~= nil)
    if not e then
        return
    end
    local source, d, op = S.sources(key, history, ctx), S.savedDeal(key), T.op
    local label, ready = UI.buyState(d)
    local quoting = op and (op.state == "quote" or op.state == "quoted") or false
    local progress = shoppingProgress(key)
    local matching = quoting and op.shoppingRule == e and T.matchesQuote(key, "shop")
    if quoting and not matching then
        label, ready = L("Buy"), false
    end
    UI.shopBuy:SetText(label)
    UI.shopBuy:SetEnabled(ready)
    UI.shopCheck:SetShown(not quoting)
    UI.shopCheck:SetEnabled(not progress and not T.busy() and F.AH.isOpen())
    UI.shopCancel:SetShown(quoting)
    UI.shopIngredients:SetShown(source.recipe ~= nil and not quoting)
    UI.shopIngredients:SetEnabled(source.craft ~= nil and not T.busy())
    local anchor = quoting and UI.shopCancel or source.recipe and UI.shopIngredients or UI.shopCheck
    local first, total = UI.purchaseSummary(d, op)
    local waits, opens = S.waiting(key, nil, e)
    local summary = matching and UI.quoteText(op)
        or progress
        or waits and UI.shopWaitText(waits, opens)
        or first and first .. "  ·  " .. total
        or L("No current offer within your limits.")
    local detail = overview(source)
    local name = UI.shared.nameOf(key, nil, e.name)
    if detail == "" then
        detail = name
    elseif UI.theme and name then
        detail = name .. "  ·  " .. detail
    end
    if UI.theme then
        if matching then
            bar.paint("shopping-cart", "word")
        elseif progress then
            bar.paint("scan-search", "info")
        elseif ready then
            bar.paint("check", "green")
        elseif waits or first then
            bar.paint("clock", "amber")
        else
            bar.paint("tag", "muted")
        end
    end
    for _, line in ipairs({ bar.summary, bar.detail }) do
        local value = line == bar.summary and summary or detail
        line:SetPoint("RIGHT", anchor, "LEFT", -8, line == bar.summary and 9 or -9)
        if line:GetText() ~= value then
            line:SetText(value)
            UI.tip(line, nil, value, "ANCHOR_TOP")
        end
    end
end

local PAGE = 7
local SELLER_WIDTH, REVIEW_WIDTH = 488, 710
local ROW, HEADER, FOOTER = 43, 82, 50

-- A small paged window shared by the review, the item picker, and the local
-- seller list. Only the visible rows allocate frames.
local function window()
    if UI.shoppingDialog then
        return UI.shoppingDialog
    end
    local w = CreateFrame("Frame", "ForeverFlipShoppingReview", UIParent)
    UI.shoppingDialog = w
    w:SetSize(REVIEW_WIDTH, HEADER + PAGE * ROW + FOOTER)
    UI.scaleWindow(w, REVIEW_WIDTH, HEADER + PAGE * ROW + FOOTER)
    w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    w:SetFrameStrata("DIALOG")
    w:EnableMouse(true)
    local theme, colors = UI.theme, UI.theme.rgb
    theme.panel(w)
    UI.padWindow(w)
    w.close = UI.closeControl(w)
    local function caption(y, right, font)
        local label = text(w, "GameFontHighlightSmall")
        label:SetFontObject(font)
        label:SetPoint("TOPLEFT", w, "TOPLEFT", 18, y)
        label:SetPoint("RIGHT", w, "RIGHT", -right, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        return label
    end
    w.title = caption(-14, 44, theme.text("ForeverFlipReviewTitle", 16, colors.white))
    w.summary = caption(-45, 18, theme.text("ForeverFlipReviewSummary", 12, colors.soft))
    w.summary:SetWordWrap(true)
    w.empty = text(w, "GameFontHighlight")
    w.empty:SetFontObject(theme.text("ForeverFlipSellerEmpty", 14, colors.white))
    w.empty:SetPoint("TOP", w, "TOP", 0, -HEADER - 20)
    w.help = text(w, "GameFontHighlightSmall")
    w.help:SetFontObject(theme.text("ForeverFlipSellerHelp", 12, colors.muted))
    w.help:SetPoint("TOP", w.empty, "BOTTOM", 0, -9)
    w.help:SetWidth(SELLER_WIDTH - 48)
    w.help:SetWordWrap(true)
    w.help:SetJustifyH("CENTER")
    local function rule(y)
        local line = theme.rect(w, "ARTWORK", 0, colors.line)
        line:SetPoint("TOPLEFT", w, "TOPLEFT", 14, y)
        line:SetPoint("TOPRIGHT", w, "TOPRIGHT", -14, y)
        line:SetHeight(1)
        return line
    end
    rule(-HEADER)
    w.rows = {}
    local function control(label, width)
        return button(w, label, width, function(self)
            if self.action then
                self.action()
            end
        end)
    end
    for i = 1, PAGE do
        local y = -HEADER - (i - 1) * ROW
        local b = control("Choose", 174)
        b:SetPoint("RIGHT", w, "TOPRIGHT", -18, y - ROW / 2)
        b:SetHeight(28)
        local row = {
            title = caption(y - 6, 204, theme.text("ForeverFlipReviewRow", 13, colors.white)),
            info = caption(y - 23, 204, theme.text("ForeverFlipReviewDetail", 11, colors.muted)),
            button = b,
            line = rule(y - ROW),
        }
        w.rows[i] = row
    end
    w.prev, w.next, w.back, w.apply =
        control("‹", 42), control("›", 42), control("Cancel", 140), control("Import", 140)
    w.prev:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 18, 16)
    w.page = text(w, "GameFontHighlightSmall")
    w.page:SetWidth(92)
    w.page:SetJustifyH("CENTER")
    w.page:SetPoint("LEFT", w.prev, "RIGHT", 0, 0)
    w.next:SetPoint("LEFT", w.prev, "RIGHT", 92, 0)
    w.apply:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -18, 16)
    w.back:SetPoint("RIGHT", w.apply, "LEFT", -8, 0)
    w.price = edit(w, 100)
    w.price:SetPoint("RIGHT", w.back, "LEFT", -18, 0)
    w.price:Hide()
    w:SetScript("OnHide", function()
        w.preview = nil
        w.price:ClearFocus()
    end)
    return w
end

local function page(title, summary, rows, offset, render, refresh, sellers)
    local w = window()
    offset = math.max(0, math.min(offset or 0, math.floor((#rows - 1) / PAGE) * PAGE))
    local paged = #rows > PAGE
    local count = math.min(#rows - offset, PAGE)
    local footer = (paged or not sellers) and FOOTER or 8
    local height = sellers and (count == 0 and 104 or ROW * count) or PAGE * ROW
    w:SetSize(sellers and SELLER_WIDTH or REVIEW_WIDTH, HEADER + height + footer)
    local iconName = sellers and "eye-off" or "shopping-cart"
    w.title:SetText(UI.theme.iconText(iconName, 17, UI.theme.rgb.word) .. "  " .. title)
    w.summary:SetText(summary)
    w.empty:SetShown(sellers and count == 0 or false)
    w.help:SetShown(sellers and count == 0 or false)
    w.page:SetShown(paged)
    w.prev:SetShown(paged)
    w.next:SetShown(paged)
    w.page:SetText((offset / PAGE + 1) .. " / " .. math.max(1, math.ceil(#rows / PAGE)))
    w.prev:SetEnabled(offset > 0)
    w.next:SetEnabled(offset + PAGE < #rows)
    w.prev.action = function()
        refresh(offset - PAGE)
    end
    w.next.action = function()
        refresh(offset + PAGE)
    end
    w.price:Hide()
    w.back:Hide()
    w.apply:Hide()
    w.preview = nil
    for i, row in ipairs(w.rows) do
        local data = rows[offset + i]
        local name, info, label, action
        if data then
            name, info, label, action = render(data, offset)
        end
        row.line:SetShown(i < count or i == count and footer == FOOTER)
        row.title:SetText(name or "")
        row.info:SetText(info or "")
        row.button:SetShown(label ~= nil)
        row.button:SetText(label or "")
        row.button.action = action
        row.button:SetEnabled(action ~= nil)
    end
    w:Show()
    return w
end

function UI.showSellers(names)
    local scope = F.Engine.scope()
    local function show(offset)
        local rows = names or F.Sellers.names()
        local function render(name, at)
            local ignored = F.Sellers.ignored(name)
            return name,
                L(ignored and "Ignored" or "Allowed"),
                ignored and L("Allow seller") or L("Ignore seller"),
                function()
                    if F.Sellers.set(name, not ignored, scope) then
                        show(at)
                        UI.refresh()
                    else
                        window():Hide()
                    end
                end
        end
        local title = names and L("Ignore seller") or L("Ignored sellers")
        local w = page(
            title .. "   " .. UI.C.gold .. #rows .. "|r",
            UI.houseName() .. "   ·   " .. L("Purchase exclusions apply only to this auction house."),
            rows,
            offset,
            render,
            show,
            true
        )
        if #rows == 0 then
            w.empty:SetText(names and L("No known sellers.") or L("No sellers ignored here."))
            w.help:SetText(L("Select a deal with a known seller, then choose Ignore seller."))
        end
    end
    show()
end

local reasonText = {
    ignored = "Ignored item",
    unknown = "Unknown item. Search the auction house.",
    price = "No maximum price. Enter a price or a percentage.",
    filters = "Unsupported search filters. Kept as a draft.",
    range = "Invalid price range. Check the minimum and maximum.",
    invalid = "Invalid entry",
    choose = "Choose the item and variant to import.",
    duplicate = "Multiple rules for the same item",
    existing = "A purchase rule already exists.",
    house = "Return to the original auction house.",
    api = "Auctionator could not read this list.",
    limit = "Import limit reached (500 entries or 100,000 characters).",
}

local function plain(s)
    return (tostring(s or ""):gsub("[|%c]", " "))
end

local function summary(c)
    return string.format(
        L("Ready %d    Imported %d    Conflicts %d    Drafts %d    Skipped %d"),
        c.ready,
        c.imported,
        c.conflict,
        c.draft,
        c.skipped
    )
end

local function chooseItem(e, back, offset)
    local function render(item)
        return plain(item.name),
            item.key,
            L("Choose"),
            function()
                e.key, e.label = item.key, item.name
                back()
            end
    end
    local w = page(L("Choose the item and variant to import."), plain(e.name), e.choices, offset, render, function(at)
        chooseItem(e, back, at)
    end)
    w.back:Show()
    w.back.action = back
end

function UI.previewShopping(p, offset)
    local c = S.review(p)
    UI.lastShoppingPreview = p
    local function refresh(at)
        UI.previewShopping(p, at)
    end
    local function render(e, at)
        local function back()
            refresh(at)
        end
        local title = plain(e.label or e.name or e.raw)
        if e.key then
            title = title .. "   [" .. plain(e.key) .. "]"
        end
        if e.qty then
            title = title .. "   ×" .. e.qty
        end
        if e.min then
            title = title
                .. "   "
                .. U.plainMoney(e.min)
                .. " – "
                .. (e.max and U.plainMoney(e.max) or e.percent and e.percent .. "%" or "…")
        elseif e.max then
            title = title .. "   " .. U.plainMoney(e.max)
        elseif e.percent then
            title = title .. "   " .. e.percent .. "%"
        end
        local info = e.reason and UI.C.warn .. L(reasonText[e.reason]) .. "|r"
            or UI.C.good .. (e.imported and L("Imported") or L("Ready to import")) .. "|r"
        if e.reason == "choose" then
            return title, info, L("Choose"), function()
                chooseItem(e, back)
            end
        elseif e.reason == "unknown" then
            return title,
                info,
                L("Search"),
                function()
                    local w = window()
                    w.summary:SetText(L("checking..."))
                    if
                        not S.resolveDraft(p, e, function()
                            if w:IsShown() and w.preview == p then
                                back()
                            end
                        end)
                    then
                        w.summary:SetText(L("Unknown item. Search the auction house."))
                    end
                end
        elseif e.reason == "price" then
            return title,
                info,
                L("Set maximum"),
                function()
                    local w = window()
                    w.price:SetText("")
                    w.price:Show()
                    w.price:SetFocus()
                    w.back:Show()
                    w.back.action = back
                    w.summary:SetText(title .. "   " .. L("Enter a maximum, e.g. 1g 25s or 80%."))
                    w.apply:SetText(L("Apply"))
                    w.apply:Show()
                    w.apply:SetEnabled(true)
                    w.apply.action = function()
                        local max, percent = S.parseMax(w.price:GetText())
                        if (max or percent) and S.validRange(e.min, max) then
                            e.max, e.percent = max, percent
                            w.price:ClearFocus()
                            back()
                        else
                            w.summary:SetText(L(reasonText.range))
                        end
                    end
                end
        end
        return title, info
    end
    local title = p.error and L(reasonText[p.error]) or L("Review shopping list")
    local w = page(title, summary(c), p.rows, offset, render, refresh)
    w.preview = p
    w.apply:Show()
    w.apply:SetText(L("Import"))
    w.apply:SetEnabled(c.ready > 0)
    w.apply.action = function()
        local counts = S.applyPreview(p)
        F.Engine.notify(summary(counts))
        UI.refresh()
        refresh(offset)
    end
end

function UI.auctionatorShopping()
    local names = F.Compat.auctionatorLists()
    local function render(name)
        return plain(name), "", L("Choose"), function()
            UI.previewShopping(S.preview(nil, name))
        end
    end
    local function show(offset)
        page(L("From Auctionator"), L("Choose a shopping list to review."), names, offset, render, show)
    end
    show()
end

-- Suggestions under the Shopping list's item field: items whose name holds what is typed, from the
-- prices this house has (and the list itself), names starting with it first, with the usual price.
-- A click (or Up/Down and Enter) puts the name in the field and its usual price in "Up to" when that
-- is empty; Add (or Enter again) saves it.
local SUGGEST_ROWS, SUGGEST_ROW = 7, 26
local suggestIndex

-- { key, id, name, folded } of every item with a usual price on this house, built once a scope.
local function suggestNames()
    local scope = F.Engine.scope()
    if suggestIndex and suggestIndex.scope == scope then
        return suggestIndex.list
    end
    local list, seen = {}, {}
    local history = F.Data.market(F.db, scope).history
    local function add(key)
        local item = U.parseKey(key)
        if not item or seen[item.id] then
            return
        end
        local name = U.itemInfo(item.id)
        if type(name) == "string" and name ~= "" then
            seen[item.id] = true
            list[#list + 1] = { key = key, id = item.id, name = name, folded = U.fold(name) }
        end
    end
    for _, key in ipairs(S.keys()) do
        add(key)
    end
    for key in pairs(history) do
        add(key)
    end
    suggestIndex = { scope = scope, list = list }
    return list
end

function UI.forgetShopSuggestions()
    suggestIndex = nil
end

local function suggestFrame(entry)
    local box = UI.shopSuggestBox
    if box then
        return box
    end
    local T, C = UI.theme, UI.theme.rgb
    box = CreateFrame("Frame", nil, UI.shopSuggestParent or entry)
    box:SetFrameStrata("DIALOG")
    box:SetPoint("TOPLEFT", entry, "BOTTOMLEFT", 0, -2)
    box:SetPoint("TOPRIGHT", entry, "BOTTOMRIGHT", 0, -2)
    box:SetHeight(8)
    box:EnableMouse(true)
    T.box(box, "BACKGROUND", 0, "panel")
    box.rows = {}
    for i = 1, SUGGEST_ROWS do
        local row = CreateFrame("Button", nil, box)
        row:SetHeight(SUGGEST_ROW)
        row:SetPoint("TOPLEFT", box, "TOPLEFT", 4, -4 - (i - 1) * SUGGEST_ROW)
        row:SetPoint("TOPRIGHT", box, "TOPRIGHT", -4, -4 - (i - 1) * SUGGEST_ROW)
        row.lit = T.rect(row, "ARTWORK", 0, C.blue, 0.16)
        row.lit:SetAllPoints()
        row.lit:Hide()
        T.rect(row, "HIGHLIGHT", 0, C.white, 0.05):SetAllPoints()
        row.icon = row:CreateTexture(nil, "OVERLAY")
        row.icon:SetSize(18, 18)
        row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)
        row.name = text(row, "GameFontHighlightSmall")
        row.name:SetFontObject(T.text("ForeverFlipSuggestName", 12, C.white))
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.price = text(row, "GameFontHighlightSmall")
        row.price:SetFontObject(T.text("ForeverFlipSuggestPrice", 11.5, C.soft))
        row.price:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row.price:SetJustifyH("RIGHT")
        row.name:SetPoint("RIGHT", row.price, "LEFT", -10, 0)
        row:SetScript("OnClick", function(self)
            UI.shopSuggestChoose(self.entry)
        end)
        box.rows[i] = row
    end
    box:Hide()
    UI.shopSuggestBox = box
    return box
end

local function paintSuggestions(box)
    for i, row in ipairs(box.rows) do
        row.lit:SetShown(i == box.cursor)
    end
end

-- Fills and shows the list for what `entry` holds; hides it for a link, a number or under 2 letters.
function UI.shopSuggest(entry)
    local typed = entry and entry:GetText() or ""
    local box = UI.shopSuggestBox
    local wanted = U.fold(typed:match("^%s*(.-)%s*$") or "")
    if
        UI.shopChoosing
        or #wanted < 2
        or typed:find("|H", 1, true)
        or wanted:match("^%d+$")
        or not (entry.HasFocus and entry:HasFocus())
    then
        if box then
            box:Hide()
        end
        return
    end
    local first, inside = {}, {}
    for _, e in ipairs(suggestNames()) do
        local at = e.folded:find(wanted, 1, true)
        if at == 1 then
            first[#first + 1] = e
        elseif at then
            inside[#inside + 1] = e
        end
        if #first >= SUGGEST_ROWS then
            break
        end
    end
    local byName = function(a, b)
        return a.name < b.name
    end
    table.sort(first, byName)
    table.sort(inside, byName)
    for _, e in ipairs(inside) do
        if #first >= SUGGEST_ROWS then
            break
        end
        first[#first + 1] = e
    end
    box = suggestFrame(entry)
    if #first == 0 then
        box:Hide()
        return
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    for i, row in ipairs(box.rows) do
        local e = first[i]
        row:SetShown(e ~= nil)
        row.entry = e
        if e then
            row.icon:SetTexture(icon(e.id))
            row.name:SetText(e.name)
            local usual = history[e.key] and F.Market.usual(history[e.key])
            row.price:SetText(U.finite(usual) and U.money(usual) or "")
        end
    end
    box.cursor, box.count = nil, #first
    paintSuggestions(box)
    box:SetHeight(8 + #first * SUGGEST_ROW)
    box:Show()
end

-- Puts suggestion `e` in the field; its usual price goes in "Up to" when that is still empty.
function UI.shopSuggestChoose(e)
    local box = UI.shopSuggestBox
    if box then
        box:Hide()
    end
    if not e then
        return
    end
    UI.shopChoosing = true
    UI.shopItem:SetText(e.name)
    UI.shopChoosing = nil
    local h = F.Data.market(F.db, F.Engine.scope()).history[e.key]
    local usual = h and F.Market.usual(h)
    if UI.shopMax:GetText() == "" and U.finite(usual) and usual > 0 then
        UI.shopMax:SetText(U.plainMoney(math.floor(usual + 0.5)))
    end
    if UI.layoutShopEntry then
        UI.layoutShopEntry()
    end
end

-- Enter in the field: takes the suggestion under the cursor. False when none is (Enter adds).
function UI.shopSuggestPick()
    local box = UI.shopSuggestBox
    if not box or not box:IsShown() or not box.cursor then
        return false
    end
    UI.shopSuggestChoose(box.rows[box.cursor].entry)
    return true
end

-- Up and Down move the cursor in the list; Escape closes it.
function UI.shopSuggestKeys(entry, parentPage)
    UI.shopSuggestParent = parentPage
    if entry.SetAltArrowKeyMode then
        entry:SetAltArrowKeyMode(false)
    end
    entry:HookScript("OnArrowPressed", function(_, key)
        local box = UI.shopSuggestBox
        if not box or not box:IsShown() then
            return
        end
        local n = box.count or 0
        if key == "DOWN" then
            box.cursor = math.min(n, (box.cursor or 0) + 1)
        elseif key == "UP" then
            box.cursor = (box.cursor or 1) > 1 and box.cursor - 1 or nil
        end
        paintSuggestions(box)
    end)
    -- The names are read again on each visit to the field: a scan since may have added items.
    entry:HookScript("OnEditFocusGained", function()
        suggestIndex = nil
    end)
    entry:HookScript("OnEscapePressed", function()
        if UI.shopSuggestBox then
            UI.shopSuggestBox:Hide()
        end
    end)
    entry:HookScript("OnEditFocusLost", function()
        -- After a click on a row has been handled.
        if C_Timer and C_Timer.After then
            C_Timer.After(0.2, function()
                if UI.shopSuggestBox and not (entry.HasFocus and entry:HasFocus()) then
                    UI.shopSuggestBox:Hide()
                end
            end)
        end
    end)
end
