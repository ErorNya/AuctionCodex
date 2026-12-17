-- Forever Flip window: Sell, My auctions and Undercuts pages.
-- Moved from UI.lua as it was and loaded after it (ForeverFlip.toc); locals of the
-- earlier UI files come through UI.shared.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local text = S.text
local button = S.button
local editbox = S.editbox
local hint = S.hint
local icon = S.icon
local nameOf = S.nameOf
local table_ = S.table_
local footer = S.footer
local gold = S.gold

-- Sell page
-- Where a suggested price comes from when nobody else sells the item.
UI.FALLBACK_TEXT = {
    last = "Nobody else sells it now. Suggested: your last price %s.",
    aux = "Nobody else sells it now. Suggested: auxForever's usual price %s.",
    history = "Nobody else sells it now. Suggested: its older market price %s.",
    similar = "Nobody else sells it now. Suggested: the usual price of its other versions, %s.",
    cost = "Nobody sells it and there is no price history. Suggested: your cost plus 25%%, %s.",
    vendor = "Nobody sells it and there is no price history. Suggested: 1.5 x the vendor price, %s.",
}
local SELL_ROWS = 11 -- a 12th row ran under the For sale / Hidden / Rule / Hide buttons

-- The button row in three groups, all on one line with the same gaps: Hide and Rule at the left;
-- the Check Sure box, its button and Reset at the right (Reset undoes the check and the chosen
-- route); Choose AH and Choose vendor, shown only for a disputed item, centred in the space between.
-- The right group is chained from the right edge. The box's template draws its border outside the
-- frame, so it keeps a wider gap. When the full Choose labels do not fit (a narrow window, a long
-- translation), the buttons read just "AH" and "Vendor" (their hover says what they do).
local function widthOf(f, default)
    local w = f and f.GetWidth and f:GetWidth() or 0
    return (w and w > 0) and w or default
end
UI.SELL_GAP = 4 -- between the buttons of a group
UI.SELL_BOX_GAP = 10 -- around the Check Sure box (its border is drawn outside it)
UI.SELL_MIN_SPACE = 12 -- the least space between two groups

-- SetText fits the label to the button's old width (cut and in the small font when it was the
-- short one): the label is measured whole again, the button sized to it, and then fitted anew.
local function labelButton(b, text)
    b:SetText(L(text))
    if b.resetLabel then
        b:resetLabel()
    end
    b:SetWidth(math.ceil(UI.labelWidth(b)) + 24)
    if b.fitLabel then
        b:fitLabel()
    end
end

-- Choose AH and Choose vendor, shown only for a disputed item, sit in the bottom right corner of
-- the list (the page's button row is the model's: Hide, the post fields, Post). When the full labels
-- leave less than UI.SELL_KEEP of the list clear, they read just "AH" and "Vendor".
UI.SELL_KEEP = 300
function UI.layoutSellButtons()
    local list = UI.sellButtonsList
    if not list or not UI.chooseAH then
        return
    end
    local gap = UI.SELL_GAP
    local total = widthOf(list, 0)
    local function chooseWidth()
        return widthOf(UI.chooseAH, 86) + widthOf(UI.chooseVendor, 104) + widthOf(UI.sellSureReset, 64) + 2 * gap
    end
    local short = false
    if total > 0 then
        if UI.chooseShort then
            labelButton(UI.chooseAH, "Choose AH")
            labelButton(UI.chooseVendor, "Choose vendor")
        end
        short = total - UI.SELL_KEEP - chooseWidth() < 2 * UI.SELL_MIN_SPACE
        if short then
            labelButton(UI.chooseAH, "AH")
            labelButton(UI.chooseVendor, "Vendor")
        end
    end
    UI.chooseShort = short
    UI.chooseVendor:ClearAllPoints()
    UI.chooseVendor:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -24, 8)
    UI.chooseAH:ClearAllPoints()
    UI.chooseAH:SetPoint("RIGHT", UI.chooseVendor, "LEFT", -gap, 0)
    UI.sellSureReset:ClearAllPoints()
    UI.sellSureReset:SetPoint("RIGHT", UI.chooseAH, "LEFT", -gap, 0)
end

-- Preview the next priced lot without advancing the queue, starting
-- searches, holding items or acknowledging a decoy warning. The actual
-- click always rechecks availability, price and safeguards in Trade.
local function previewNext(queue)
    if UI.sellSelected or UI.sellView == "hidden" then
        return
    end
    for _, item in ipairs(U.inOrder(queue, UI.order("sell"))) do
        if not F.Trade.held[item.key] then
            local price = F.Trade.clickPrice(item)
            if price then
                local qty = math.min(F.AH.postCount(item), item.unposted)
                if qty >= 1 then
                    return item, qty, price
                end
            end
        end
    end
end

-- Keep the tooltip, label and hints on the same snapshot between refreshes.
local nextItem, nextQty, nextPrice

function UI.clearSellSelection()
    UI.sellSelected = nil
    if UI.sellPrice then
        UI.sellPrice:SetText("")
    end
    if UI.sellQty then
        UI.sellQty:SetText("")
    end
end

local function durationPreview()
    local item = UI.sellSelected
    if item then
        local qty = tonumber(UI.sellQty:GetText())
        if not U.finite(qty) or qty < 1 or qty % 1 ~= 0 or qty > (item.count or 0) then
            return
        end
        return item, qty, U.parseMoney(UI.sellPrice:GetText())
    end
    return nextItem, nextQty, nextPrice
end

function UI.autoDurationTip(control, preview)
    preview = preview or durationPreview
    control:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("Automatic duration"), 1, 0.82, 0)
        local item, qty, price = preview()
        local costs, choice, hours, source, cuts = nil, nil, nil, nil, nil
        if item then
            costs, choice, hours, source, cuts = F.Trade.durationCosts(item.key, qty, price)
        end
        if choice then
            GameTooltip:AddLine(
                string.format(L("Auto will post for %d hours."), F.Trade.DURATION_HOURS[choice]),
                0.46,
                1,
                0.55,
                true
            )
        else
            GameTooltip:AddLine(L("Select an item and quantity to preview the duration."), 0.82, 0.82, 0.86, true)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(
            string.format(
                L(
                    "The deposit is refunded on sale and lost on expiry or cancellation. Auto compares expected losses per sale. It prefers a longer listing if the extra loss is at most %d%% of the lot price (minimum tolerance 1 copper)."
                ),
                UI.pct(F.Trade.DURATION_SLACK)
            ),
            1,
            1,
            1,
            true
        )
        if costs then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format(L("Expected to sell in about %.1f h."), hours), 0.8, 0.8, 0.8)
            local from = source == "own posts" and L("From your own posts of it: sold against expired.")
                or source == "own sales" and L("From your own sales of it.")
                or L("From the market: the queue ahead of you and the sales an hour.")
            GameTooltip:AddLine(from, 0.8, 0.8, 0.8, true)
            if (cuts or 0) > 0 then
                GameTooltip:AddLine(string.format(L("Undercut about every %.1f h."), 1 / cuts), 0.8, 0.8, 0.8)
            end
            for d = 1, 3 do
                local lost = costs[d] == math.huge and "-" or U.money(math.floor(costs[d] + 0.5))
                UI.tipPair(
                    GameTooltip,
                    string.format(
                        L("%d h: deposit %s, lost per sale"),
                        F.Trade.DURATION_HOURS[d],
                        U.money(F.Trade.depositFor(item.key, qty, d) or 0)
                    ),
                    lost,
                    d == choice and 0.25 or 1,
                    1,
                    d == choice and 0.25 or 1,
                    1,
                    1,
                    1
                )
            end
        elseif item then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L("No sales estimate yet. Auto uses the longest duration."), 0.8, 0.8, 0.8, true)
        end
        UI.tipShow(GameTooltip)
    end)
    control:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

function UI.createSell(p)
    local list = UI.pageList(p, 0, true, UI.PAGE_FOOT)
    UI.sellTable = table_(
        list,
        {
            { "Name" },
            -- The model's columns (at 0.903): Qty, Best, Sells at (the quick sale), Patient (the
            -- price sales usually reach), Sure, Note.
            { "Qty", 64.3 },
            { "Best", 96 },
            { "Sells at", 119.3 },
            { "Patient", 108.9 },
            { "Sure", 119.8 }, -- the figure and its bar, "100%" whole
            { "Note", 80, "LEFT" },
        },
        SELL_ROWS,
        function(row)
            UI.selectSell(row.item)
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.addSureBars(UI.sellTable, 5)
    UI.sellInsight = UI.buildInsight(p, UI.PAGE_FOOT + UI.PAGE_GAP)
    UI.tip(
        UI.sellTable.headers[5],
        "Patient",
        "The price for a patient sale: what sales of this item usually reach, the median of the last 14 days. It sells later than at Sells at. Choose Quick or Patient in the post bar."
    )
    local noteHeader = UI.sellTable.headers[7]
    UI.tip(
        noteHeader,
        "Note",
        "The note shows why you bought the item. Current prices can favor another route. Choose AH or Vendor to override the recommendation. Reset restores it."
    )
    -- The Best and Sells at cells answer "why this route": a vendor pays at once with no cut, the
    -- auction house pays after its cut and the deposits a lot is expected to lose. The Note cell of
    -- an item waiting for the player's route says what waiting means.
    local function hide()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end
    for _, row in ipairs(UI.sellTable.rows) do
        for _, cell in ipairs({ row.cols[2], row.cols[3] }) do
            UI.hoverOnly(cell)
            cell:SetScript("OnEnter", function(self)
                if row.bestWay then
                    UI.bestTooltip(self, row.bestWay, row.bestName)
                end
            end)
            cell:SetScript("OnLeave", hide)
        end
        local note = row.cols[5]
        UI.hoverOnly(note)
        note:SetScript("OnEnter", function(self)
            if GameTooltip and row.bestWay and row.bestWay.name == "undecided" then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(L("Choose a route"), 1, 0.38, 0.38, 1, true)
                GameTooltip:AddLine(
                    L(
                        "The auction house and a vendor both pay, and neither is clearly better. Select the item and press Choose AH or Choose vendor."
                    ),
                    1,
                    1,
                    1,
                    true
                )
                GameTooltip:AddLine(
                    L("Until a route is chosen, the item is not offered at a vendor and Post AH-worthy skips it."),
                    1,
                    0.82,
                    0,
                    true
                )
                UI.tipShow(GameTooltip)
            end
        end)
        note:SetScript("OnLeave", hide)
    end
    noteHeader:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    -- For sale and Hidden are the two views of My items in the menu on the left (UI.GROUPS); the
    -- buttons that act on the selected item, Hide and Rule..., sit at the bottom left of the list.
    UI.sellView = UI.sellView or "sale"
    UI.sellHide = button(p, "Hide", 80, function()
        local item = UI.sellSelected
        if not item then
            return
        end
        if UI.sellView == "hidden" then
            F.Trade.unhide(item.key)
            F.Engine.notify("unhidden")
        else
            F.Trade.hide(item.key, item.name or U.linkName(item.link) or nameOf(item.key))
            F.Engine.notify("hidden")
        end
        UI.clearSellSelection()
        UI.refresh()
    end)
    -- Rule of the selected item (minimum and maximum price, units kept in the bags), in a panel over
    -- the bottom of the list, opened with "Rule..." beside Hide. Most items need none.
    local panel = CreateFrame("Frame", nil, p)
    panel:SetPoint("BOTTOMLEFT", list, "BOTTOMLEFT", 4, 4)
    panel:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -4, 4)
    panel:SetHeight(64)
    if panel.SetFrameLevel and list.GetFrameLevel then
        panel:SetFrameLevel((list:GetFrameLevel() or 1) + 20)
    end
    UI.theme.editor(panel)
    panel:Hide()
    UI.rulePanel = panel
    local help = text(panel, "GameFontHighlightSmall")
    help:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 10, 8)
    help:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 8)
    help:SetText(
        L("min: never post below this price. max: sellers asking more are ignored. keep: units that stay in the bags.")
    )
    local ruleLabel = text(panel, "GameFontNormal")
    ruleLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -10)
    ruleLabel:SetText(L("Rule: min"))
    UI.ruleMin = editbox(panel, 70)
    UI.ruleMin:SetPoint("LEFT", ruleLabel, "RIGHT", 8, 0)
    local maxLabel = text(panel, "GameFontNormal")
    maxLabel:SetPoint("LEFT", UI.ruleMin, "RIGHT", 10, 0)
    maxLabel:SetText(L("max"))
    UI.ruleMax = editbox(panel, 70)
    UI.ruleMax:SetPoint("LEFT", maxLabel, "RIGHT", 8, 0)
    local keepLabel = text(panel, "GameFontNormal")
    keepLabel:SetPoint("LEFT", UI.ruleMax, "RIGHT", 10, 0)
    keepLabel:SetText(L("keep"))
    UI.ruleKeep = editbox(panel, 40)
    UI.ruleKeep:SetPoint("LEFT", keepLabel, "RIGHT", 8, 0)
    -- A group name: the rule is the group's, and every item of the group posts by it.
    local groupLabel = text(panel, "GameFontNormal")
    groupLabel:SetPoint("LEFT", UI.ruleKeep, "RIGHT", 10, 0)
    groupLabel:SetText(L("group"))
    UI.ruleGroup = editbox(panel, 80)
    UI.ruleGroup:SetPoint("LEFT", groupLabel, "RIGHT", 8, 0)
    hint(
        UI.ruleGroup,
        "group",
        "Items with the same group name share one rule: saving it here sets it for all of them. Empty: the item's own rule."
    )
    UI.ruleSave = button(panel, "Save rule", 95, function()
        local item = UI.sellSelected
        if item then
            local rule = {
                min = U.parseMoney(UI.ruleMin:GetText()),
                max = U.parseMoney(UI.ruleMax:GetText()),
                keep = tonumber(UI.ruleKeep:GetText()),
            }
            local group = UI.ruleGroup:GetText() or ""
            if group:match("%S") then
                F.Trade.setGroup(item.key, group, rule)
            else
                F.Trade.setGroup(item.key, "")
                F.Trade.setRule(item.key, rule)
            end
            F.Engine.notify("saved")
            panel:Hide()
        end
    end)
    UI.ruleSave:SetPoint("LEFT", UI.ruleGroup, "RIGHT", 10, 0)
    UI.ruleToggle = button(p, "Rule", 64, function()
        if panel:IsShown() then
            panel:Hide()
        elseif UI.sellSelected then
            panel:Show()
        end
    end)
    -- Check Sure, as on Deals -> Resale: a sell price of the player's own in its own box (not the
    -- posting price below), checked with F.Deals.checkAt; the row's Sure shows the price checked and
    -- the footer the figures. Enter in the box checks too. The check is kept with the item's key
    -- until Reset or another item. The box has no label beside it: the Choose buttons share the
    -- line, so its name is on hover.
    UI.sellCheckPrice = editbox(p, 60)
    UI.sellCheckPrice:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        UI.checkSell(self:GetText())
    end)
    UI.sellCheckPrice:SetScript("OnTextChanged", function()
        F.Engine.changed()
    end)
    hint(UI.sellCheckPrice, "Sell at", "A price of your own to check: Check Sure shows how sure it sells at it")
    UI.sellCheckPrice:Hide() -- not in the model: the box and its two buttons stay hidden
    UI.sellSureButton = button(p, "Check Sure", 90, function()
        UI.checkSell(UI.sellCheckPrice:GetText())
    end)
    -- Reset drops the check, and the route the player chose (AH / V): Best decides again.
    UI.sellSureReset = button(p, "Reset", 64, function()
        UI.sellSureCheck = nil
        UI.sellCheckPrice:SetText("")
        if UI.sellSelected and F.Trade.routeChoice(UI.sellSelected.key) then
            F.Trade.setRouteChoice(UI.sellSelected.key, nil)
            F.Engine.changed()
        end
        UI.refresh()
    end)
    UI.sellSureButton:Hide()
    UI.sellSureReset:Hide()
    -- When both routes pay (Best "AH / V"), the player decides; the footer gives the sums. The
    -- choice is kept per item (Trade.setRouteChoice) and decides Post AH-worthy and the merchant.
    UI.chooseVendor = button(p, "Choose vendor", 104, function()
        if UI.sellSelected then
            F.Trade.setRouteChoice(UI.sellSelected.key, "vendor")
            F.Engine.changed()
            UI.refresh()
        end
    end)

    UI.chooseAH = button(p, "Choose AH", 86, function()
        if UI.sellSelected then
            F.Trade.setRouteChoice(UI.sellSelected.key, "auction")
            F.Engine.changed()
            UI.refresh()
        end
    end)
    hint(UI.chooseAH, "Choose AH", "Sell this item at the auction house. Kept until Reset.")
    hint(UI.chooseVendor, "Choose vendor", "Sell this item to a merchant. Kept until Reset.")
    -- Laid out again when the list or a button's width changes (UI.layoutSellButtons).
    UI.sellButtonsList = list
    UI.layoutSellButtons()
    list:SetScript("OnSizeChanged", UI.layoutSellButtons)

    -- The model's button row: Hide (and Rule) at the left; the post fields, each with its name in
    -- small capitals above it, and Post at the right. The selected item's figures, which the model
    -- has no room for, are in the hover of Post and of the chart card.
    local bar = CreateFrame("Frame", nil, p)
    bar:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
    bar:SetHeight(UI.PAGE_FOOT)
    local notes = CreateFrame("Frame", nil, p)
    notes:SetSize(600, 120)
    notes:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    notes:Hide()
    UI.sellBox = UI.scrollText(notes, 6, 6, 26)
    UI.sellText = UI.sellBox.text
    local function fieldLabel(anchor, caption)
        local t = text(bar, "GameFontDisableSmall")
        t:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 5)
        t:SetText(UI.theme.caps(L(caption)))
        if UI.theme and UI.theme.face then
            t:SetFontObject(UI.theme.tracked("CodexFieldCaps", 9, UI.theme.rgb.dim))
        end
        return t
    end
    local CELL = UI.POST_CELL
    -- Snap the ends of each 70px cell independently. The 4px gaps
    -- alternate between three and four pixels at the window scale.
    UI.sellPrice = editbox(bar, CELL * 3 + 8)
    UI.sellPrice:SetScript("OnTextChanged", function(self, userInput)
        if self:GetText() == "" then
            UI.sellPriceAuto = nil
        elseif userInput then
            UI.sellPriceAuto = nil -- typed by the player: kept as it is
        end
        F.Engine.changed()
    end)
    UI.sellQty = editbox(bar, CELL)
    UI.durations = {}
    local values = { 1, 2, 3, 0 }
    for i = 1, 4 do
        local b = button(bar, UI.durationLabel(values[i]), i == 4 and 55 or 48, function()
            UI.setDuration(values[i])
            UI.refresh()
        end)
        b.value = values[i]
        b.labelHeight = UI.PAGE_ROW
        b:SetHeight(UI.PAGE_ROW)
        UI.durations[i] = b
    end
    UI.autoDurationTip(UI.durations[4])
    UI.postButton = button(bar, "Post", 90, function()
        local item = UI.sellSelected
        if not item then
            return
        end
        local price = U.parseMoney(UI.sellPrice:GetText())
        local qty = tonumber(UI.sellQty:GetText())
        local ok, why = F.Trade.post(item, qty, price, F.Trade.durationFor(item.key, qty, price))
        F.Engine.notify(why)
        if ok and why == "post_sent" then
            UI.clearSellSelection()
        end
    end)
    -- Nothing selected: the same place reads Post next and posts the next item bought.
    UI.postNext = button(bar, "Post next", 90, function()
        local _, why = F.Trade.postNext()
        F.Engine.notify(why)
    end)
    -- Post all and Post AH-worthy stay for key bindings and the simple window; the model has no
    -- room for them on this page.
    UI.postAll = button(bar, "Post all", 105, function()
        local _, why = F.Trade.postAll()
        F.Engine.notify(why)
    end)
    UI.postAll:Hide()
    -- Post all, except what a merchant pays at least as much for (the Best column says "Vendor").
    UI.postAuction = button(bar, "Post AH-worthy", 150, function()
        local _, why = F.Trade.postAll(true)
        F.Engine.notify(why)
    end)
    UI.postAuction:Hide()
    UI.buttonRow(p, { UI.sellHide, UI.ruleToggle }, { UI.postButton })
    -- Rule shares this row with the sale mode selector. The generic
    -- page button minimum would put its right edge under Quick.
    UI.ruleToggle:SetWidth(64)
    UI.postNext.labelHeight = UI.PAGE_ROW
    UI.postNext:SetSize(UI.PAGE_BUTTON, UI.PAGE_ROW)
    -- Reserve the same space for Post and Post next. A long translation
    -- can borrow up to nine pixels from each short hour selector.
    UI.postNext:fitLabel()
    if rawget(UI.postNext, "labelCut") then
        local trim = math.min(9, math.ceil((UI.labelWidth(UI.postNext) + 14 - UI.PAGE_BUTTON) / 3))
        if trim > 0 then
            UI.postNext:SetWidth(UI.PAGE_BUTTON + 3 * trim)
            UI.postButton:SetWidth(UI.PAGE_BUTTON + 3 * trim)
            for i = 1, 3 do
                UI.durations[i]:SetWidth(UI.durations[i]:GetWidth() - trim)
            end
        end
    end
    UI.postNext:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
    if UI.theme and UI.theme.variant then
        UI.theme.variant(UI.postNext, "primary", true)
    end
    -- The fields, right to left from Post: Duration, Quantity, Price per unit, 16 apart.
    for i = 4, 1, -1 do
        local b = UI.durations[i]
        b:ClearAllPoints()
        if i == 4 then
            b:SetPoint("BOTTOMRIGHT", UI.postButton, "BOTTOMLEFT", -8, 0)
        else
            b:SetPoint("RIGHT", UI.durations[i + 1], "LEFT", i == 2 and -4 or -3, 0)
        end
    end
    fieldLabel(UI.durations[1], "Duration")
    UI.sellQty:ClearAllPoints()
    UI.sellQty:SetHeight(UI.PAGE_ROW)
    -- The stack Post takes when the box is empty, in grey as the model's placeholder.
    UI.sellQtyGhost = UI.sellQty:CreateFontString(nil, "OVERLAY")
    UI.sellQtyGhost:SetFontObject(UI.theme and UI.theme.face("CodexCoinHint", 12, UI.theme.rgb.dim) or GameFontDisable)
    UI.sellQtyGhost:SetPoint("RIGHT", UI.sellQty, "RIGHT", -9, 0)
    if UI.sellQty.SetJustifyH then
        UI.sellQty:SetJustifyH("RIGHT")
    end
    if UI.sellQty.SetTextInsets then
        UI.sellQty:SetTextInsets(5, 9, 0, 0)
    end
    UI.sellQtyGhost:SetJustifyH("RIGHT")
    UI.sellQty:SetScript("OnTextChanged", function(self)
        UI.sellQtyGhost:SetShown((self:GetText() or "") == "")
    end)
    UI.sellQty:SetPoint("BOTTOMRIGHT", UI.durations[1], "BOTTOMLEFT", -13, 0)
    fieldLabel(UI.sellQty, "Quantity")
    UI.sellPrice:ClearAllPoints()
    UI.sellPrice:SetHeight(UI.PAGE_ROW)
    UI.sellPrice:SetPoint("BOTTOMRIGHT", UI.sellQty, "BOTTOMLEFT", -13, 0)
    fieldLabel(UI.sellPrice, "Price per unit")
    -- The model's post bar: the price in three boxes, gold, silver and copper, each with its coin;
    -- empty, they show the suggested price in grey, and what is typed replaces it. The one price box
    -- behind them keeps the price the page works with (UI.sellPrice).
    if UI.theme then
        UI.sellPrice:SetAlpha(0)
        UI.sellPrice:EnableMouse(false)
        UI.sellCoins = {}
        local function compose()
            local g, sv, c = {}, nil, nil
            for i, box in ipairs(UI.sellCoins) do
                g[i] = tonumber(box:GetText())
            end
            sv, c = g[2], g[3]
            if not g[1] and not sv and not c then
                UI.sellComposing = true
                UI.sellPrice:SetText("")
                UI.sellComposing = nil
                return
            end
            local copper = (g[1] or 0) * 10000 + (sv or 0) * 100 + (c or 0)
            UI.sellComposing = true
            UI.sellPrice:SetText(copper > 0 and U.plainMoney(copper) or "")
            UI.sellComposing = nil
            UI.sellPriceAuto = nil
            F.Engine.changed()
        end
        for i = 1, 3 do
            local box = editbox(bar, CELL + (i == 3 and 1 or 0))
            box:SetHeight(UI.PAGE_ROW)
            box:ClearAllPoints()
            if i == 1 then
                box:SetPoint("BOTTOMLEFT", UI.sellPrice, "BOTTOMLEFT", 0, 0)
            else
                box:SetPoint("LEFT", UI.sellCoins[i - 1], "RIGHT", i == 2 and 4 or 3, 0)
            end
            if box.SetNumeric then
                box:SetNumeric(true)
            end
            if box.SetMaxLetters then
                box:SetMaxLetters(i == 1 and 7 or 2)
            end
            if box.SetJustifyH then
                box:SetJustifyH("RIGHT")
            end
            if box.SetTextInsets then
                box:SetTextInsets(4, 21, 0, 0)
            end
            UI.theme.postUnit(box, i, 7)
            local ghost = box:CreateFontString(nil, "OVERLAY")
            ghost:SetFontObject(UI.theme.face("CodexCoinHint", 12, UI.theme.rgb.dim))
            ghost:SetPoint("RIGHT", box, "RIGHT", -21, 0)
            ghost:SetJustifyH("RIGHT")
            box.ghost = ghost
            box:HookScript("OnTextChanged", function(self, userInput)
                ghost:SetShown(self:GetText() == "")
                if userInput then
                    compose()
                end
            end)
            box:HookScript("OnTabPressed", function()
                local nextBox = UI.sellCoins[i % 3 + 1]
                if nextBox then
                    nextBox:SetFocus()
                end
            end)
            UI.sellCoins[i] = box
        end
        -- A price the page sets (the suggestion, or nothing) shows in the boxes' grey hints and
        -- clears what was typed; a price composed from the boxes leaves them as they are.
        local setText = UI.sellPrice.SetText
        UI.sellPrice.SetText = function(self, value)
            setText(self, value)
            local copper = U.parseMoney(value or "") or 0
            local parts = {
                math.floor(copper / 10000),
                math.floor(copper / 100) % 100,
                copper % 100,
            }
            for i, box in ipairs(UI.sellCoins) do
                if not UI.sellComposing then
                    box:SetText("")
                end
                box.ghost:SetText(
                    copper > 0 and (i == 1 and tostring(parts[1]) or string.format("%02d", parts[i])) or "0"
                )
                box.ghost:SetShown(box:GetText() == "")
            end
        end
        local hasFocus = UI.sellPrice.HasFocus
        UI.sellPrice.HasFocus = function(self)
            for _, box in ipairs(UI.sellCoins) do
                if box.HasFocus and box:HasFocus() then
                    return true
                end
            end
            return hasFocus and hasFocus(self) or false
        end
        -- The Sale switch: Quick and Patient, as two cells under their caption, after Rule.
        UI.saleModes = {}
        for i, mode in ipairs({ { "quick", "Quick" }, { "patient", "Patient" } }) do
            local b = button(bar, mode[2], CELL - 5, function()
                F.db.settings.saleMode = mode[1]
                UI.sellPriceAuto = UI.sellPrice:GetText() -- the suggestion follows the mode
                F.Engine.changed()
                UI.refresh()
            end)
            b.labelHeight = UI.PAGE_ROW
            b:SetHeight(UI.PAGE_ROW)
            b:SetWidth(math.max(CELL, math.ceil(UI.labelWidth(b)) + 14))
            b.mode = mode[1]
            UI.saleModes[i] = b
        end
        -- Right to left from the price, 13 apart as the other fields.
        UI.saleModes[2]:ClearAllPoints()
        UI.saleModes[2]:SetPoint("BOTTOMRIGHT", UI.sellCoins[1], "BOTTOMLEFT", -13, 0)
        UI.saleModes[1]:ClearAllPoints()
        UI.saleModes[1]:SetPoint("RIGHT", UI.saleModes[2], "LEFT", -4, 0)
        fieldLabel(UI.saleModes[1], "Sale")
        for i, control in ipairs({
            UI.saleModes[1],
            UI.saleModes[2],
            UI.sellCoins[1],
            UI.sellCoins[2],
            UI.sellCoins[3],
            UI.sellQty,
            UI.durations[1],
            UI.durations[2],
            UI.durations[3],
            UI.durations[4],
        }) do
            UI.theme.searchControl(control, i)
        end
        UI.theme.footerButton(UI.postButton, "primary")
        UI.theme.footerButton(UI.postNext, "primary")
        UI.theme.footerButton(UI.sellHide, "first")
        UI.tip(UI.saleModes[1], "Quick", "Quick sale: at the Sells at price. It goes soon.", "ANCHOR_TOP")
        UI.tip(
            UI.saleModes[2],
            "Patient",
            "Patient sale: at the price sales usually reach. It takes longer.",
            "ANCHOR_TOP"
        )
    end
    local function why(self)
        local lines = UI.sellBox.lines or {}
        if #lines > 0 and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            for i, line in ipairs(lines) do
                if i == 1 then
                    GameTooltip:SetText(line, 1, 1, 1, 1, true)
                else
                    GameTooltip:AddLine(line, 0.8, 0.8, 0.8, true)
                end
            end
            UI.tipShow(GameTooltip)
        end
    end
    for _, b in ipairs({ UI.postButton, UI.postNext }) do
        b:SetMotionScriptsWhileDisabled(true)
        b:HookScript("OnEnter", why)
        b:HookScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end
    -- The bottom row holds the posting buttons; checking the selected item's price sits at the end
    -- of the rule row above.
    -- Check price: reads the selected item's listings again (selecting it already does once).
    UI.sellCheck = CreateFrame("Button", nil, bar)
    UI.sellCheck:SetSize(22, 22)
    if UI.sellCoins then
        -- With the three coin boxes the refresh sits at the right of the price's caption.
        UI.sellCheck:SetSize(14, 14)
        UI.sellCheck:SetPoint("BOTTOMRIGHT", UI.sellCoins[3], "TOPRIGHT", 0, 3)
        UI.theme.glyph(UI.sellCheck, "control-refresh", 12)
    else
        UI.sellCheck:SetPoint("RIGHT", UI.sellPrice, "RIGHT", -4, 0)
        UI.theme.glyph(UI.sellCheck, "control-refresh", 17)
    end
    UI.sellCheck:SetScript("OnClick", function()
        if UI.sellSelected then
            F.Engine.message = nil
            F.Trade.checkPrice(UI.sellSelected.key)
            F.Engine.changed()
            UI.refresh()
        end
    end)
    UI.tip(UI.sellCheck, "Check price", "Reads the item's current listings again.", "ANCHOR_TOP")
end

-- An item of My items is picked: its price is checked and its rule shown.
function UI.selectSell(item)
    if F.Trade.pendingPost then
        F.Trade.dismissPostWarning()
    end
    UI.sellSelected = item
    UI.sellPrice:SetText("")
    if item and UI.sellView ~= "hidden" then
        -- An item a fresh full scan did not see has no lots: a search would get no answer.
        if not F.Scan.notListed(item.key) then
            F.Trade.checkPrice(item.key)
        end
        UI.sellQty:SetText(item.count)
        local rule = F.Trade.rule(item.key) or {}
        UI.ruleMin:SetText(rule.min and U.plainMoney(rule.min) or "")
        UI.ruleMax:SetText(rule.max and U.plainMoney(rule.max) or "")
        UI.ruleKeep:SetText(rule.keep and tostring(rule.keep) or "")
        UI.ruleGroup:SetText(F.Trade.groupOf(item.key) or "")
    end
    F.Engine.changed()
    UI.refresh()
end

-- Check Sure on the selected item of My items at `price` (as the price box reads it), for the
-- quantity in the box (else every unit held). What the units cost is known for bought stock.
function UI.checkSell(price)
    local item = UI.sellSelected
    local value = U.parseMoney(price or "")
    if not item or UI.sellView == "hidden" or not value or value <= 0 then
        return false
    end
    UI.sellSureCheck = { key = item.key, price = value }
    F.Engine.changed()
    UI.refresh()
    return true
end

function UI.sellCheckResult(item)
    local c = UI.sellSureCheck
    if not c or not item or c.key ~= item.key then
        return nil
    end
    local qty = tonumber(UI.sellQty:GetText()) or item.count or 1
    local p = item.position
    local cost = p and p.qty and p.qty > 0 and p.cost / p.qty * qty or nil
    return F.Deals.checkAt(item.key, c.price, qty, cost, nil, 0, F.Engine.clock())
end

-- Why an item is "AH / V": both routes for the `n` units held, as sums of the analytics, and what
-- the auction house is expected to bring once the chance it sells is counted.
--   AH      n x post - cut - deposits expected lost - cost = profit
--   Vendor  n x vendor price - cost = profit, at once
--   S       Sure of selling the n units at post within 48 h (Deals.sureAt)
--   E       S x AH revenue after the cut + (1 - S) x vendor revenue - lost deposits - cost: what
--           the auction house brings when an unsold lot still goes to a vendor afterwards
-- E above the vendor profit says the auction house pays for the wait; below it, the vendor.
function UI.choiceLines(item, w)
    local r = w.routes
    local a, v = r and r.auction, r and r.vendor
    if not (a and v) then
        return {}
    end
    local function m(x)
        return U.money(math.floor(math.abs(x) + 0.5))
    end
    local n = math.max(1, item.count or 1)
    local q = w.quote or {}
    local post = q.belowFloor and q.marketPost or q.post or 0
    local lines = {}
    lines[#lines + 1] = gold("AH")
        .. " "
        .. string.format(
            "%d x %s = %s - %s %s - %s %s - %s %s = %s%s",
            n,
            U.money(post),
            m(a.revenue),
            L("cut"),
            m(a.cut),
            L("lost deposits"),
            m(a.lost),
            L("cost"),
            m(a.cost),
            a.profit < 0 and "-" or "",
            m(a.profit)
        )
    lines[#lines + 1] = gold("Vendor")
        .. " "
        .. string.format(
            "%d x %s = %s - %s %s = %s%s, %s",
            n,
            U.money(q.vendor or 0),
            m(v.revenue),
            L("cost"),
            m(v.cost),
            v.profit < 0 and "-" or "",
            m(v.profit),
            L("at once")
        )
    if q.planTitle then
        lines[#lines + 1] = gold(L("Site plan"))
            .. " "
            .. string.format(
                L("%s: sell at %s, not below %s"),
                tostring(q.planTitle),
                q.planTarget and U.money(q.planTarget) or "-",
                q.floor and U.money(q.floor) or "-"
            )
    end
    local sure = r.sure
    if not r.both and post > 0 then
        sure = F.Deals.sureAt(item.key, post, n)
    end
    if U.finite(sure) then
        local expected = sure * (a.revenue - a.cut) + (1 - sure) * v.revenue - a.lost - a.cost
        local pace = a.perDay and a.perDay > 0 and string.format(L("about %.1f days to sell %d"), n / a.perDay, n)
            or L("sales not measured")
        lines[#lines + 1] = gold("Expected")
            .. " "
            .. string.format(
                L("Sure %s x %s + (1 - Sure) x %s at a vendor - %s - %s = %s%s (%s)"),
                UI.sureText(sure),
                m(a.revenue - a.cut),
                m(v.revenue),
                m(a.lost),
                m(a.cost),
                expected < 0 and "-" or "",
                m(expected),
                pace
            )
        lines[#lines + 1] = expected > v.profit
                and string.format(
                    L("The auction house is expected to bring %s more than a vendor, if you can wait."),
                    m(expected - v.profit)
                )
            or string.format(L("A vendor pays %s more than the auction house is expected to."), m(v.profit - expected))
    end
    return lines
end

-- Bag items for sale, or (hidden = true) the hidden items, also those no longer in the bags.
local function sellItems(hidden)
    local positions = F.Engine.char().positions
    local items, byKey = {}, {}
    for _, b in ipairs(F.AH.bagItems()) do
        if F.Trade.hidden(b.key) == (hidden and true or false) then
            local merged = byKey[b.key]
            if merged then
                merged.count = merged.count + b.count
            else
                b.position = positions[b.key]
                items[#items + 1] = b
                byKey[b.key] = b
            end
        end
    end
    if hidden then
        for _, h in ipairs(F.Trade.hiddenItems()) do
            if not byKey[h.key] then
                local item = U.parseKey(h.key)
                items[#items + 1] = { key = h.key, id = item and item.id, count = 0, name = h.name, away = true }
            end
        end
    end
    table.sort(items, function(a, b)
        if (a.position ~= nil) ~= (b.position ~= nil) then
            return a.position ~= nil
        end
        return a.key < b.key
    end)
    return items
end

-- Opens My items on the item `key` (Advisor -> Stock review); says so when the bags lack it.
function UI.sellStock(key)
    for _, item in ipairs(sellItems()) do
        if item.key == key then
            UI.show("sell")
            for i, e in ipairs(UI.sellTable.sorted or {}) do
                if e.key == key then
                    UI.sellTable.offset = i - 1 -- the list scrolls to it
                    item = e
                    break
                end
            end
            UI.selectSell(item)
            return true
        end
    end
    F.Engine.notify("not_in_bags")
    UI.refresh()
    return false
end

-- Capture every item in the selected category, independently of pagination and later updates.
function UI.statusTargets(unordered)
    ---@type boolean|fun(key: string, complete: function): boolean
    local verifyDeals = false
    local keys, scope = {}, UI.section
    if UI.section == "deals" then
        scope, verifyDeals = "deals:" .. UI.filter, true
        for _, d in ipairs(UI.dealsForView(UI.filter)) do
            keys[#keys + 1] = d.key
        end
    elseif UI.section == "sell" then
        for _, item in ipairs(sellItems()) do
            keys[#keys + 1] = item.key
        end
    elseif UI.section == "auctions" or UI.section == "undercuts" then
        keys = F.Trade.ownedKeys()
    elseif UI.section == "shop" then
        -- The items on the shopping list are checked as deals: a lot under the list's maximum
        -- price becomes a shopping deal, one no longer there is dropped.
        verifyDeals = true
        for _, key in ipairs(F.Shopping.keys()) do
            keys[#keys + 1] = key
        end
        for _, key in ipairs(F.Transfer.wanted()) do
            keys[#keys + 1] = key
        end
    elseif UI.section == "bids" then
        verifyDeals = function(key, complete, ahead)
            return F.Bids.check(key, complete, ahead)
        end
        -- The list the page shows: this house's, without auctions that ended.
        for _, c in ipairs(F.Bids.current()) do
            keys[#keys + 1] = c.key
        end
    elseif UI.section == "crafting" then
        keys = F.Crafting.keys()
    elseif UI.section == "journal" then
        -- The journal lists purchases and what became of them, per item: checking them reads the
        -- current price of every item the page shows (the cheapest lots), so the figures behind the
        -- rows are as fresh as the deals'. The view (all, resale, to vendor, bids) chooses which
        -- items; a check is a price, not a deal, so `verifyDeals` stays false.
        local seen = {}
        for _, lot in ipairs(UI.journalLots()) do
            if lot.key and not seen[lot.key] then
                seen[lot.key] = true
                keys[#keys + 1] = lot.key
            end
        end
    else
        return nil, keys, false
    end
    -- Only a real batch needs to follow the player's sort order.
    if not unordered then
        keys = U.inOrder(keys, UI.order(UI.section))
    end
    return scope, keys, verifyDeals
end

function UI.hasStatusTargets()
    if UI.section == "crafting" then
        return F.Crafting.hasKeys()
    elseif UI.section == "deals" then
        return UI.dealCount(UI.filter, nil, true) > 0 or F.Deals.appendReviews(UI.filter) > 0
    end
    local scope, keys = UI.statusTargets(true)
    return scope ~= nil and #keys > 0
end

UI.checkAllHint =
    "Checks every eligible offer. On large lists Ctrl-click for a quick price check of all items and exact checks of the leading offers. Shift-click for all listings."

function UI.checkBatch(scope, keys, verifyDeals, pricesOnly)
    local bulk = verifyDeals == true
        and F.Deals.canBulk(scope, #keys)
        and (pricesOnly or not (IsShiftKeyDown and IsShiftKeyDown()))
    if pricesOnly and not bulk then
        return false
    end
    local fast = bulk and (pricesOnly or IsControlKeyDown and IsControlKeyDown())
    local started =
        F.Deals.startBatch(scope, keys, verifyDeals, bulk, bulk and (fast and F.Deals.BULK_LIVE or #keys) or nil)
    if started and started > 0 then
        F.Engine.message = nil
        UI.captureOrder(F.Deals.batch)
    end
    return started
end

function UI.checkStatuses(pricesOnly)
    local scope, keys, verifyDeals = UI.statusTargets()
    if not scope or #keys == 0 then
        return
    end
    UI.checkBatch(scope, keys, verifyDeals, pricesOnly)
    F.Engine.changed()
    UI.refresh()
end

-- A Best column's route, the same on My items and Crafting: AH green, Vendor orange, "AH / V" for
-- an open choice (Market.routeVerdict left it undecided). Nil for an unknown route.
function UI.routeLabel(way)
    if way == "undecided" then
        return UI.C.good .. L("AH") .. "|r / " .. UI.C.vendor .. L("V") .. "|r"
    end
    local r = UI.ROUTE[way]
    return r and r[1] .. L(r[2]) .. "|r" or nil
end

-- My items' Best column: the route alone (its price is in Sells at).
local function routeText(w)
    local label = UI.routeLabel(w.name)
    if not label then
        -- No auction price yet but a guess or a merchant's price: the likely route, greyed with a
        -- "?" so the row is never empty (the merchant's list and Post AH-worthy do not act on it).
        local q = w.quote
        if q and U.finite(q.net) and q.net > 0 and not (U.finite(q.vendor) and q.vendor >= q.net) then
            return UI.C.dim .. L("AH") .. "?|r"
        elseif q and U.finite(q.vendor) and q.vendor > 0 then
            return UI.C.dim .. L("Vendor") .. "?|r"
        end
        return UI.C.dim .. "-|r"
    end
    return label
end

-- What one unit sells for on a route: the auction house's price (the one the Price each box
-- gets) or what a vendor pays. Nil when the route has no price.
local function routePrice(w, way)
    local q = w.quote
    if not q then
        return nil
    end
    if way == "vendor" then
        return U.finite(q.vendor) and q.vendor > 0 and q.vendor or nil
    elseif way == "auction" then
        return not q.guess and U.finite(q.post) and q.post > 0 and q.post or nil
    end
end
-- The Sells at column: one unit's price on the chosen route, both when the player still has to
-- choose; a guess (no auction price yet) greyed with "~". The profit is on hover and below.
local function priceText(w)
    if w.name == "undecided" then
        local a, v = routePrice(w, "auction"), routePrice(w, "vendor")
        return (a and U.money(a) or "-") .. " / " .. (v and U.money(v) or "-")
    end
    local x = routePrice(w, w.name)
    if not x and w.name == "unknown" and w.quote then
        local q = w.quote
        local unit = U.finite(q.post) and q.post > 0 and q.post or U.finite(q.vendor) and q.vendor > 0 and q.vendor
        if unit then
            return UI.C.dim .. "~|r" .. U.money(unit)
        end
    end
    return x and U.money(x) or "-"
end
local function sortPrice(w)
    if w.name == "undecided" then
        return math.max(routePrice(w, "auction") or -math.huge, routePrice(w, "vendor") or -math.huge)
    end
    return routePrice(w, w.name)
end

-- The Note column's word for how stock came: the strategy it was bought for (F.STRATEGIES), else
-- its mode.
UI.STRATEGY_NOTE = { other = "other" }
for _, st in ipairs(F.STRATEGIES) do
    UI.STRATEGY_NOTE[st.id] = st.note
end

-- The model's two ways to sell: Quick at the Sells at price (it goes soon), Patient at the price
-- sales of the item usually reach, the median of its last 14 days (it takes longer).
function UI.saleMode()
    return F.Trade.patientMode() and "patient" or "quick"
end

-- The patient price of an item on the auction house: the 14-day median, at least a copper over the
-- quick price. Nil for an item a merchant takes or without prices.
function UI.patientPrice(item, w)
    w = w or {}
    if w.name ~= "auction" and w.name ~= "undecided" then
        return nil
    end
    return F.Trade.patientPrice(item.key, routePrice(w, "auction"))
end

-- All four selling pages share these chips, even when My auctions is
-- opened directly. Count distinct item keys the same way the sale list
-- merges stacks. Hidden items still have a row while out of the bags.
local function saleChips(saleCount)
    if not UI.menuKids or UI.menuGroup ~= UI.groupOf("sell:sale") then
        return
    end
    if not saleCount then
        local seen = {}
        saleCount = 0
        for _, b in ipairs(F.AH.bagItems()) do
            if not seen[b.key] and not F.Trade.hidden(b.key) then
                seen[b.key] = true
                saleCount = saleCount + 1
            end
        end
    end
    local changed = false
    local function count(id, name, n)
        local row = UI.menuKids[id]
        if not row then
            return
        end
        if UI.theme and UI.theme.chipCount then
            local badge = rawget(row, "codexBadge")
            if badge and badge.text:GetText() == tostring(n) and row.label:GetText() == L(name) then
                return
            end
            row.label:SetText(L(name))
            UI.theme.chipCount(row, n)
        else
            row.label:SetText(L(name) .. " (" .. n .. ")")
        end
        changed = true
    end
    count("sell:sale", "For sale", saleCount)
    count("sell:hidden", "Hidden", #F.Trade.hiddenItems())
    if changed and UI.chips and UI.layoutChips then
        UI.layoutChips(UI.chips)
    end
end

local function refreshSell(slice)
    local hiddenView = UI.sellView == "hidden"
    local ways, sures = {}, {}
    local way
    -- Sure of selling the units held at the price the row would be posted at (Deals.sureAt); a
    -- gear ending with no sales of its own takes the one of the item's other endings (approx).
    local approxSure = {}
    local function sureOf(item)
        if sures[item.key] == nil then
            local q = way(item).quote
            local post = q and not q.guess and q.post
            local sure, approx = F.Deals.sureOf(item.key, post, math.max(1, item.count or 1))
            approxSure[item.key] = approx
            sures[item.key] = U.finite(sure) and sure or false
        end
        return sures[item.key] or nil, approxSure[item.key] or false
    end
    function way(item)
        local w = ways[item.key]
        if not w then
            -- Each route judged apart (T11): "AH / V" (undecided) when the two both pass their
            -- thresholds and the player has not chosen one.
            local name, value, quote, routes, chosen, strategy = F.Trade.sellWay(item.key, item.id, item.count, slice)
            local p = item.position
            w = { name = name, value = value, quote = quote, routes = routes, chosen = chosen, strategy = strategy }
            w.count = item.count
            w.cost = p
                    and U.finite(p.cost)
                    and U.finite(p.qty)
                    and p.qty > 0
                    and p.cost / p.qty * math.min(item.count or 0, p.qty)
                or 0
            ways[item.key] = w
            slice.posting[item.key] = w
        end
        return w
    end
    -- The bags are read once for the view shown (each read walks every bag slot).
    local shown = sellItems(hiddenView)
    local items = UI.sellTable.sort(shown, function(item, column)
        local p = item.position
        local w = way(item)
        if column == 3 then
            return w.name
        elseif column == 4 then
            return sortPrice(w)
        elseif column == 5 then
            return UI.patientPrice(item, w)
        elseif column == 6 then
            return (w.name == "auction" or w.name == "undecided") and sureOf(item) or nil
        end
        return ({
            item.name or U.linkName(item.link) or nameOf(item.key),
            item.count,
            nil,
            nil,
            nil,
            nil,
            p and p.mode or nil,
        })[column]
    end)
    if UI.sellSelected then
        local found
        for _, it in ipairs(shown) do
            if it.key == UI.sellSelected.key then
                found = it
                break
            end
        end
        if found then
            UI.sellSelected = found
        else
            UI.clearSellSelection()
        end
    end
    saleChips(not hiddenView and #shown)
    -- "Return to sale" needs the width the Check Sure box takes on For sale (hidden there).
    UI.sellHide:SetWidth(hiddenView and 130 or UI.PAGE_BUTTON)
    UI.layoutSellButtons()
    UI.sellHide:SetText(L(hiddenView and "Return to sale" or "Hide"))
    -- The model has no Check Sure bar: the box and its buttons stay hidden on both views.
    UI.sellCheckPrice:Hide()
    UI.sellSureButton:Hide()
    UI.sellSureReset:Hide()
    UI.sellHide:SetEnabled(UI.sellSelected ~= nil)
    UI.ruleToggle:SetEnabled(UI.sellSelected ~= nil and not hiddenView)
    -- Hidden items get no rule, and the wider Return to sale needs Rule's place: shown, it sat under
    -- the Quick and Patient switch.
    UI.ruleToggle:SetShown(not hiddenView)
    local rule = UI.sellSelected and F.Trade.rule(UI.sellSelected.key)
    UI.ruleToggle:SetText(L("Rule") .. (rule and " " .. UI.C.good .. "*|r" or ""))
    if not UI.sellSelected or hiddenView then
        UI.rulePanel:Hide()
    end

    -- Check Sure of the selected item (UI.checkSell): its row shows Sure at the price checked and
    -- the price in Note, in blue, as Deals -> Resale shows a checked resale.
    local checked = not hiddenView and UI.sellSelected and UI.sellCheckResult(UI.sellSelected)
    for i, r in ipairs(UI.sellTable.rows) do
        local item = items[i]
        if item then
            r.item = item
            UI.bindRowItem(r, item.key, item.link, item.count)
            r.icon:SetTexture(icon(item.id))
            -- nameOf: a bag link named "[]" (the item not loaded, as during a scan) showed as "|...".
            local linked = item.link and U.linkName(item.link) ~= "" and item.link
            local named = type(item.name) == "string" and item.name ~= "" and item.name
            r.name:SetText(linked or named or nameOf(item.key, item.link))
            r.cols[1]:SetText(item.away and "-" or item.count)
            local p = item.position
            -- Best is the route alone, Sells at one unit's price on it (both routes while the
            -- player has to choose); both explain themselves on hover. Sure is the auction house's: a vendor
            -- buys at once.
            local w = way(item)
            r.bestWay = w
            r.bestName = item.name or U.linkName(item.link) or nameOf(item.key)
            r.cols[2]:SetText(routeText(w))
            -- The price of the sale mode chosen in the post bar is white, the other one grey.
            local patientMode = UI.saleMode() == "patient"
            local quickText = priceText(w)
            local patient = UI.patientPrice(item, w)
            r.cols[3]:SetText(
                patientMode and patient and UI.C.dim .. quickText:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r"
                    or quickText
            )
            -- Coins as every price column; grey in Quick mode, as the model's dimmed cell.
            local patientText = patient and U.money(patient) or "-"
            r.cols[4]:SetText(
                patient
                        and not patientMode
                        and UI.C.dim .. patientText:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r"
                    or patientText
            )
            local ah = w.name == "auction" or w.name == "undecided"
            local sure, approx = sureOf(item)
            -- A merchant pays at once: the model's 100%, as Deals shows for a vendor deal.
            local merchant = not item.away and not ah and w.name == "vendor"
            local overridden = checked and UI.sellSelected.key == item.key
            if overridden then
                UI.showSure(r, 5, checked.sure, false, checked.thin)
            else
                UI.showSure(r, 5, merchant and 1 or (not item.away and ah) and sure or nil, not merchant and approx)
            end
            if overridden then
                r.cols[6]:SetText(UI.C.info .. U.money(checked.price) .. "|r")
            elseif hiddenView then
                r.cols[6]:SetText(item.away and L("not in the bags") or L("hidden"))
            elseif w.name == "undecided" then
                r.cols[6]:SetText(UI.C.bad .. L("Choose") .. "|r")
            elseif w.chosen then
                r.cols[6]:SetText(UI.C.info .. L("your choice") .. "|r")
            else
                -- The Deals strategy it was bought for (it holds the route, Trade.boughtWay), else
                -- how it came; the header's tooltip says what each means.
                local s = w.routes and w.routes.strategy or w.strategy or p and p.mode
                r.cols[6]:SetText(UI.STRATEGY_NOTE[s] and L(UI.STRATEGY_NOTE[s]) or "")
            end
            if UI.sellSelected and UI.sellSelected.key == item.key then
                r.selected:Show()
                UI.sellSelected = item
            else
                r.selected:Hide()
            end
            r:Show()
        else
            r.item = nil
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    local empty = UI.sellTable.empty
    if #items == 0 then
        UI.sellTable.emptyHint(
            hiddenView
                    and L(
                        "No hidden items. Select an item under For sale and press Hide to keep it out of the list and out of Post all."
                    )
                or L("No items in your bags can be sold on the auction house.")
        )
        empty:Show()
    else
        empty:Hide()
    end
    -- The post row stays interactive on Hidden. Refresh selected cells
    -- there too, and clear the previous item's automatic duration.
    for _, b in ipairs(UI.durations) do
        local on = F.db.settings.duration == b.value
        b:SetText(L(UI.durationLabel(b.value)))
        if UI.theme and UI.theme.variant then
            b:SetEnabled(true)
            UI.theme.variant(b, on and "cell-on" or "cell", true)
        else
            b:SetEnabled(not on)
        end
    end
    for _, b in ipairs(UI.saleModes or {}) do
        UI.theme.variant(b, UI.saleMode() == b.mode and "cell-on" or "cell", true)
    end
    local measured = UI.measure(UI.sellTable, UI.sellView, "Estimated gross", function(entry)
        if entry.away then
            return 0
        end
        local w = way(entry)
        local unit = routePrice(w, w.name)
        if w.name == "auction" and UI.saleMode() == "patient" then
            unit = UI.patientPrice(entry, w) or unit
        end
        return entry.count, unit and unit * entry.count
    end)
    if hiddenView then
        UI.sellBox.set({
            measured
                or UI.sellSelected and L("Return to sale puts the item back in the list and in Post all.")
                or L(
                    "Hidden items are not shown for sale and Post all and Post next bought skip them. Select one to return it."
                ),
        }, "hidden")
        UI.postButton:Disable()
        UI.sellCheck:Disable()
        UI.sellSureButton:Disable()
        UI.sellSureReset:Disable()
        UI.chooseAH:Hide()
        UI.chooseVendor:Hide()
        UI.ruleSave:Disable()
        UI.refreshPostAll(slice)
        return
    end
    UI.refreshPostAll(slice)
    UI.ruleSave:SetEnabled(UI.sellSelected ~= nil)
    local item = UI.sellSelected
    if not item then
        UI.sellBox.set({ measured or L("Select an item. Its current listings are read to suggest a price.") }, "empty")
        UI.postButton:Disable()
        UI.sellCheck:Disable()
        UI.sellSureButton:Disable()
        UI.sellSureReset:Disable()
        UI.chooseAH:Hide()
        UI.chooseVendor:Hide()
        return
    end
    if UI.sellSureCheck and UI.sellSureCheck.key ~= item.key then
        UI.sellSureCheck = nil -- a check belongs to its item
    end
    -- The player's route (AH / V) is reset with the check.
    UI.sellSureReset:SetEnabled(UI.sellSureCheck ~= nil or F.Trade.routeChoice(item.key) ~= nil)
    UI.sellCheck:SetEnabled(not F.Deals.pending(item.key) and not F.Trade.busy() and not F.Scan.blocking())
    -- One sum for the page, the tooltip and the Best column (F.Trade.quote, through way()); read
    -- first, it also takes the prices of a full scan up to 5 minutes old.
    way(item)
    local price, floor, cheapest, why, passed, lowest = F.Trade.suggest(item)
    -- Best and why come first: the reason for the route is what the footer is read for. The
    -- routes follow the price lines (UI.bestLines).
    local w = way(item)
    local verdict, routes = UI.bestLines(w)
    local open = w.name == "undecided"
        or w.chosen
        or w.routes and w.routes.preferred and w.routes.auction and w.routes.vendor
    UI.chooseAH:SetShown(open and true or false)
    UI.chooseVendor:SetShown(open and true or false)
    UI.chooseAH:SetEnabled(not (w.chosen and w.name == "auction"))
    UI.chooseVendor:SetEnabled(not (w.chosen and w.name == "vendor"))
    UI.sellSureReset:SetShown(F.Trade.routeChoice(item.key) ~= nil)
    local lines = {}
    local checked = UI.sellCheckResult(item)
    if checked then
        for _, line in ipairs(UI.checkLines(checked)) do
            lines[#lines + 1] = line
        end
    end
    lines[#lines + 1] = UI.rivalLine(item.key)
    for _, line in ipairs(verdict) do
        lines[#lines + 1] = line
    end
    -- Both routes pay and the player decides (or decided): the sums of each (UI.choiceLines).
    if open then
        for _, line in ipairs(UI.choiceLines(item, w)) do
            lines[#lines + 1] = line
        end
    end
    if item.position and item.position.mode == "vendor" and w.name == "vendor" then
        lines[#lines + 1] = L("Bought as a vendor deal: sell it to any vendor (button at the merchant).")
    end
    if price and not F.Trade.prices[item.key] and F.Scan.notListed(item.key) then
        lines[#lines + 1] = string.format(L("Nobody listed it at the last full scan (%s)."), UI.age(F.Scan.last.at))
    elseif price and F.Trade.noAnswer[item.key] and not F.Trade.prices[item.key] then
        lines[#lines + 1] = L("The auction house did not answer the check: nobody seems to sell it.")
    end
    if price then
        -- Patient (the post bar's Sale switch): the price sales of the item usually reach.
        local patient = UI.saleMode() == "patient" and UI.patientPrice(item, way(item))
        local suggested = U.plainMoney(math.max(patient or price, floor or 0))
        local typing = UI.sellPrice.HasFocus and UI.sellPrice:HasFocus()
        local shown = UI.sellPrice:GetText()
        if not typing and (shown == "" or shown == UI.sellPriceAuto) and shown ~= suggested then
            UI.sellPrice:SetText(suggested)
            UI.sellPriceAuto = suggested
        end
        local decoy = F.Trade.decoy(item)
        if decoy then
            lines[#lines + 1] = UI.C.gold .. decoy .. "|r"
        end
        if F.Deals.pending(item.key) then
            -- A check is on the way: the price shown is the last one known.
            lines[#lines + 1] = UI.C.gold .. L("Reading current listings...") .. "|r"
        end
        if F.Trade.GUESSES[why] and UI.sellPrice.SetTextColor then
            UI.sellPrice:SetTextColor(1, 0.82, 0)
        elseif UI.sellPrice.SetTextColor then
            UI.sellPrice:SetTextColor(1, 1, 1)
        end
        -- Every suggestion names the price the box gets: never below the floor (break-even, rule).
        if why == "normal" and cheapest then
            lines[#lines + 1] = gold("Price")
                .. " "
                .. string.format(
                    L("The cheapest other seller asks %s, above the maximum. Suggested: the normal price %s."),
                    U.money(cheapest),
                    U.money(math.max(price, floor or 0))
                )
        elseif UI.FALLBACK_TEXT[why] then
            lines[#lines + 1] = gold("Price")
                .. " "
                .. string.format(L(UI.FALLBACK_TEXT[why]), U.money(math.max(price, floor or 0)))
            if F.Trade.GUESSES[why] then
                lines[#lines + 1] = UI.C.gold
                    .. L(
                        "This is a guess: check the price, change it if needed and press Post. Post next bought and Post all skip guessed prices."
                    )
                    .. "|r"
            end
        elseif cheapest and (passed or 0) > 0 then
            lines[#lines + 1] = gold("Price")
                .. " "
                .. string.format(
                    L("%d listed from %s sell within the hour and set no price. Next seller: %s each. Suggested: %s."),
                    passed,
                    U.money(lowest),
                    U.money(cheapest),
                    U.money(math.max(price, floor or 0))
                )
        else
            lines[#lines + 1] = gold("Price")
                .. " "
                .. (
                    cheapest
                        and string.format(
                            L("Cheapest other seller: %s each. Suggested: %s."),
                            U.money(cheapest),
                            U.money(math.max(price, floor or 0))
                        )
                    or L("Nobody else sells it now. Suggested: the usual asking price.")
                )
        end
    elseif F.Deals.search and F.Deals.search.key == item.key then
        lines[#lines + 1] = L("Reading current listings...")
    elseif F.Deals.pending(item.key) then
        lines[#lines + 1] = L("queued")
    elseif F.Trade.prices[item.key] and F.Engine.clock() - F.Trade.prices[item.key].at <= 300 then
        lines[#lines + 1] = L(
            "Nobody sells it on the auction house now and Forever Flip knows no price for it. Type a price and press Post; it is remembered for the next time."
        )
    elseif F.Trade.noAnswer[item.key] and F.Engine.clock() - F.Trade.noAnswer[item.key] <= 300 then
        lines[#lines + 1] =
            L("The auction house did not answer the check. Press Check price again, or type a price and press Post.")
    else
        lines[#lines + 1] = L("Press Check price to read the current listings.")
    end
    for _, line in ipairs(routes) do
        lines[#lines + 1] = line
    end
    local h = F.Data.market(F.db, F.Engine.scope()).history[item.key]
    -- What buyers really paid (sales seen between full scans), and how much sells a day at the price.
    local sale = h and F.Market.salePrice(h)
    local asking = U.parseMoney(UI.sellPrice:GetText()) or price
    local demand = asking and h and F.Deals.rateOf(item.key, h, asking, F.Engine.clock())
    local market = {}
    if sale then
        market[#market + 1] = string.format(L("buyers paid about %s lately"), U.money(sale))
    end
    if demand and demand.known then
        local source = UI.rateSource(demand)
        local rate = UI.perDayText(demand.perDay, F.Market.quality(h, asking, F.Engine.clock()), demand)
        market[#market + 1] = string.format(L("at %s about %s a day sell"), U.money(asking), rate)
            .. (source and " (" .. source .. ")" or "")
    end
    if #market > 0 then
        lines[#lines + 1] = gold("Market") .. " " .. table.concat(market, "; ") .. "."
    end
    if demand and demand.siteAt then
        lines[#lines + 1] = UI.siteDemandNote()
    end
    local timing = h and F.Market.timing(h, F.Engine.clock())
    if timing and timing.ready and timing.now <= 0.95 and timing.spread >= 0.08 then
        lines[#lines + 1] = timing.preliminary
                and string.format(
                    L("Site estimate for %s: up to %d%% more than now."),
                    UI.slotName(timing.high),
                    UI.pct(timing.high.f / timing.now - 1)
                )
            or string.format(
                L("Prices for it are usually %d%% higher on %s: posting then may pay more."),
                UI.pct(timing.high.f / timing.now - 1),
                UI.slotName(timing.high)
            )
    end
    if floor then
        lines[#lines + 1] = string.format(
            L("Minimum after the %d%% cut, margin and rules: %s each."),
            UI.pct(F.Market.CUT),
            U.money(floor)
        )
        if price and price < floor then
            lines[#lines + 1] = UI.C.bad
                .. L("The market is below your minimum: wait, change the rule, or choose another sale route.")
                .. "|r"
        end
    end
    if measured then
        table.insert(lines, 1, measured)
    end
    UI.sellBox.set(lines, measured or item.key)
    UI.sellSureButton:SetEnabled(U.parseMoney(UI.sellCheckPrice:GetText() or "") ~= nil)
    UI.postButton:SetEnabled(UI.sellPrice:GetText() ~= "" and F.Trade.wayReady())
    UI.postButton:SetText(F.Trade.pendingPost and L("Confirm post") or L("Post"))
end

function UI.refreshSell()
    local slice = { posting = {} }
    refreshSell(slice)
    nextItem, nextQty, nextPrice = previewNext(UI.refreshPostNext(slice))
    local item = UI.sellSelected
    UI.postButton:SetShown(item ~= nil)
    UI.postNext:SetShown(item == nil)
    -- Chart counts refer to all matching stacks in the bags. The hints
    -- below refer only to the part of them eligible for the next listing.
    local rows = UI.sellTable.sorted or {}
    local shown = item or rows[1]
    if nextItem then
        shown = nextItem
        for _, row in ipairs(rows) do
            if row.key == nextItem.key then
                shown = row
                break
            end
        end
    end
    if not item and UI.sellCoins then
        local copper = U.finite(nextPrice) and nextPrice > 0 and nextPrice or 0
        local parts = { math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100 }
        for i, box in ipairs(UI.sellCoins) do
            box.ghost:SetText(copper > 0 and (i == 1 and tostring(parts[1]) or string.format("%02d", parts[i])) or "0")
        end
    end
    if UI.sellQtyGhost then
        local stack = item and item.count or nextQty or 0
        UI.sellQtyGhost:SetText(stack > 0 and tostring(stack) or "")
        UI.sellQtyGhost:SetShown((UI.sellQty:GetText() or "") == "")
    end
    if shown and shown.key then
        local count = shown.count or 0
        local source = string.format(L(nextItem and "Next to post · %d in bags" or "In your bags · %d"), count)
        local history = F.Data.market(F.db, F.Engine.scope()).history
        UI.fillInsight(UI.sellInsight, {
            key = shown.key,
            id = shown.id,
            link = shown.link,
            name = shown.name,
            source = source,
            qty = count,
            sellPrice = item and U.parseMoney(UI.sellPrice:GetText()) or nextItem and nextPrice or nil,
            preview = not item and not nextItem,
        }, history[shown.key], F.Engine.clock())
    else
        UI.fillInsight(UI.sellInsight, nil, nil, F.Engine.clock())
    end
end

-- My auctions page
function UI.createAuctions(p)
    local list = UI.pageList(p, 0, true, UI.PAGE_FOOT)
    UI.auctionTable = table_(
        list,
        {
            { "Name" },
            { "Qty", 75.1 },
            { "My price", 132.5 },
            { "Cheapest other", 201.3 },
            { "Status", 129.9 },
            { "Time", 126.1 },
        },
        11,
        function(row)
            UI.ownedSelected = row.auction and row.auction.auctionID
            F.Engine.changed()
            UI.refresh()
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.auctionInsight = UI.buildInsight(p, UI.PAGE_FOOT + UI.PAGE_GAP)
    -- The model's button row: Refresh (with Check prices and Search) at the left, Cancel auction
    -- the primary at the right; between them what is on sale and the selected auction's notes.
    UI.cancelAuction = button(p, "Cancel auction", 112, function()
        for _, a in ipairs(F.Trade.owned) do
            if a.auctionID == UI.ownedSelected then
                F.Trade.cancelAuction(a)
            end
        end
    end)
    UI.refreshOwned = button(p, "Refresh", 90, function()
        F.Trade.ownedDue = 0
    end)
    UI.checkOwned = button(p, "Check prices", 90, function()
        F.Trade.checkOwned()
        UI.refreshAuctions()
    end)
    -- A real search of the selected auction's item: Check all answers an item nobody else sold at
    -- the last scan from that scan (T10), this asks the server now.
    UI.searchOwned = button(p, "Search", 90, function()
        for _, a in ipairs(F.Trade.owned or {}) do
            if a.auctionID == UI.ownedSelected and a.key and not a.sold then
                F.Trade.checkPrice(a.key)
                break
            end
        end
        UI.refreshAuctions()
    end)
    UI.buttonRow(p, { UI.refreshOwned, UI.checkOwned, UI.searchOwned }, { UI.cancelAuction })
    UI.theme.footerButton(UI.refreshOwned, "first")
    UI.theme.footerButton(UI.cancelAuction, "cancel")
    UI.auctionTotal = text(p, "GameFontHighlightSmall")
    UI.auctionTotal:SetPoint("BOTTOMLEFT", UI.searchOwned, "RIGHT", 14, 1)
    UI.auctionTotal:SetPoint("RIGHT", UI.cancelAuction, "LEFT", -14, 0)
    UI.auctionTotal:SetJustifyH("RIGHT")
    UI.auctionTotal:SetWordWrap(false)
    UI.auctionText = text(p, "GameFontDisableSmall")
    UI.auctionText:SetPoint("TOPLEFT", UI.searchOwned, "RIGHT", 14, -1)
    UI.auctionText:SetPoint("RIGHT", UI.cancelAuction, "LEFT", -14, 0)
    UI.auctionText:SetJustifyH("RIGHT")
    UI.auctionText:SetWordWrap(false)
end

-- Selling, Undercuts (anti-undercut): every undercut auction, the advice, and every option priced
-- (T.fightPlan); the player picks one with its button.
-- The Advice column as the model writes it (advice()): the answer's own name, coloured by what it
-- does: waiting grey, buying green, undercutting soft, a merchant amber.
local ADVICE = {
    wait = { UI.C.dim, "Wait" },
    undercut = { UI.C.soft, "Undercut" },
    buyout = { UI.C.good, "Buy out" },
    raise = { UI.C.good, "Raise" },
    vendor = { UI.C.warn, "To a vendor" },
}
local FIGHT_ROWS, FIGHT_LINE = 9, 20
UI.UCARD = 40 + FIGHT_ROWS * FIGHT_LINE
-- The translucent warning has filtered edges at native size. The cut card
-- remains underneath and draws the whole border at other dimensions.
local function warningRule(bar, v, height, y)
    local edge = bar:CreateTexture(nil, "BACKGROUND", nil, 4)
    edge.codex = true
    edge:SetTexture(UI.theme.PATH .. "search")
    edge:SetTexCoord(2 / 1024, 896 / 1024, v / 256, (v + height) / 256)
    edge:SetSize(894, height)
    edge:SetPoint("TOPLEFT", bar, "TOPLEFT", 8, y)
    edge:Hide()
    return edge
end

local function fitWarning(bar)
    local left, right = bar:GetLeft(), bar:GetRight()
    local show = bar.hasPlans
        and left ~= nil
        and right ~= nil
        and math.abs(right - left - 910) < 0.5
        and bar:GetHeight() == 48
        and UI.theme.textDelta == 0
        and not UI.theme.customAccent
        and UI.theme.nativePixels(bar)
    bar.topRule:SetShown(show)
    bar.bottomRule:SetShown(show)
end

function UI.createUndercuts(p)
    -- The model's war bar over the table: red when rivals answer within hours, else the count.
    local war = CreateFrame("Frame", nil, p)
    war:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    war:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    war:SetHeight(UI.PAGE_ROW + 15)
    UI.theme.panel(war, UI.theme.rgb.panel, UI.theme.rgb.line)
    war.hasPlans = false
    war.topRule = warningRule(war, 90, 5, 2)
    war.bottomRule = warningRule(war, 100, 6, -44)
    war:SetScript("OnSizeChanged", fitWarning)
    war:SetScript("OnShow", fitWarning)
    war.tag = text(war, "GameFontHighlightSmall")
    war.tag:SetPoint("LEFT", war, "LEFT", 14, 0)
    war.tag:SetFontObject(UI.theme.caption("CodexWarTag", 9.25, UI.theme.rgb.dim))
    war.text = text(war, "GameFontHighlightSmall")
    war.text:SetPoint("LEFT", war.tag, "RIGHT", 12, 0)
    war.text:SetPoint("RIGHT", war, "RIGHT", -14, 0)
    war.text:SetHeight(34)
    war.text:SetJustifyH("LEFT")
    war.text:SetJustifyV("MIDDLE")
    war.text:SetWordWrap(true)
    war.text:SetFontObject(UI.theme.text("CodexWarMessage", 11, UI.theme.rgb.white))
    UI.warBar = war
    local list = UI.pageList(p, UI.PAGE_ROW + 15 + UI.PAGE_GAP, false, UI.PAGE_ROW + UI.PAGE_GAP + UI.UCARD)
    UI.fightList = list
    UI.undercutTable = table_(
        list,
        {
            { "Name" },
            { "Qty", 73.3 },
            { "My price", 129.2 },
            { "Cheapest other", 196.4 },
            { "Their qty", 140.4 },
            { "Advice", 144.6 },
        },
        13,
        function(row)
            UI.fightSelected = row.plan and row.plan.auction.auctionID
            UI.fightReveal = UI.fightSelected
            F.Engine.changed()
            UI.refresh()
        end,
        nil,
        UI.PAGE_SIZE
    )
    local card = UI.strategyDetail(p, FIGHT_ROWS, FIGHT_LINE)
    card:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, UI.PAGE_ROW + UI.PAGE_GAP)
    card:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, UI.PAGE_ROW + UI.PAGE_GAP)
    local box = card.lines
    UI.fightCard, UI.fightBox, UI.fightText = card, box, box.text
    card.close = UI.closeControl(card)
    card.close:SetPoint("TOPRIGHT", card, "TOPRIGHT", -5, -3)
    card.close:SetScript("OnClick", function()
        UI.fightSelected, UI.fightReveal = nil, nil
        UI.refreshUndercuts()
    end)
    card.metrics:SetPoint("TOPRIGHT", card, "TOPRIGHT", -36, -8)
    card.prompt = text(card, "GameFontHighlight")
    card.prompt:SetPoint("LEFT", card, "LEFT", 15, 0)
    card.prompt:SetPoint("RIGHT", card, "RIGHT", -15, 0)
    card.prompt:SetJustifyH("CENTER")
    card.prompt:SetFontObject(UI.theme.text("CodexUndercutPrompt", 12, UI.theme.rgb.muted))
    local body = UI.theme.text("CodexUndercutDescription", 11.5, UI.theme.rgb.white)
    local cells = {}
    local function column()
        local fs = card:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(body)
        fs:SetWordWrap(false)
        return fs
    end
    for i, line in ipairs(box.rowTexts) do
        line:SetFontObject(body)
        local bg = UI.theme.rect(card, "ARTWORK", 0, UI.theme.rgb.blue, 0.12)
        bg:SetPoint("TOPLEFT", line, "TOPLEFT", -5, 3)
        bg:SetPoint("TOPRIGHT", line, "TOPRIGHT", 5, 3)
        bg:SetHeight(FIGHT_LINE)
        local mark = UI.theme.rect(card, "ARTWORK", 1, UI.theme.rgb.green)
        mark:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
        mark:SetSize(2, FIGHT_LINE)
        local rule = UI.theme.rect(card, "ARTWORK", 0, UI.theme.rgb.hair)
        rule:SetPoint("TOPLEFT", line, "TOPLEFT", 0, 3)
        rule:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, 3)
        rule:SetHeight(1)
        cells[i] = { value = column(), note = column(), other = column(), bg = bg, mark = mark, rule = rule }
    end
    function box.wrapRows(lines, wrap, width)
        local out, columns = {}, {}
        box.columns = columns
        width = width or math.max(1, (card:GetWidth() or 0) - 40)
        if width < 360 then
            width = 872
        end
        local first = cells[1]
        local valueX = math.floor(width * 0.255)
        local noteX = valueX + 24
        local bodyX, costX, sumX = 64, math.floor(width * 0.625), math.floor(width * 0.625) + 99
        for _, line in ipairs(lines) do
            local row = box.options and box.options[line]
            local summary = box.summaries and box.summaries[line]
            if
                summary
                and UI.textWidth(first.value, summary[1]) <= bodyX - 6
                and UI.textWidth(first.other, summary[3]) <= sumX - costX - 6
                and UI.textWidth(first.note, summary[4]) <= width - sumX
            then
                for index, piece in ipairs(wrap(summary[2], costX - bodyX - 14)) do
                    local start = index == 1
                    local part = {
                        start and summary[1] or "",
                        piece,
                        start and summary[3] or "",
                        start and summary[4] or "",
                        bodyX = bodyX,
                        costX = costX,
                        sumX = sumX,
                    }
                    out[#out + 1] = table.concat(part, "  ")
                    columns[#out] = part
                end
            elseif row and UI.textWidth(box.rowTexts[1], row[1]) + UI.textWidth(first.value, row[2]) <= valueX - 10 then
                local label = row[1]:gsub("^> ", "")
                local pieces = wrap(row[3], width - noteX - 4)
                if #pieces > 1 then
                    local prefix, suffix = row[3]:match("^(.*)  •  (.-)$")
                    if prefix and #wrap(prefix, width - noteX - 4) == 1 and #wrap(suffix, width - noteX - 4) == 1 then
                        pieces = { prefix, suffix }
                    end
                end
                for index, piece in ipairs(pieces) do
                    local start = index == 1
                    local part = {
                        start and label or "",
                        start and row[2] or "",
                        piece,
                        best = row.best,
                        heading = row.heading,
                        valueX = valueX,
                        noteX = noteX,
                    }
                    out[#out + 1] = start and table.concat(part, "    ") or piece
                    columns[#out] = part
                end
            else
                for _, piece in ipairs(wrap(line, width)) do
                    out[#out + 1] = piece
                end
            end
        end
        return out
    end
    function box.formatRow(i, line, index)
        local row, cell = box.columns[index], cells[i]
        cell.bg:SetShown(row and row.best or false)
        cell.mark:SetShown(row and row.best or false)
        cell.rule:SetShown(row and row.heading or false)
        cell.note:SetShown(row ~= nil)
        cell.value:SetShown(row ~= nil)
        cell.other:SetShown(row and row.sumX ~= nil or false)
        if not row then
            return
        end
        local anchor = box.rowTexts[i]
        cell.value:ClearAllPoints()
        cell.value:SetJustifyH(row.sumX and "LEFT" or "RIGHT")
        cell.value:SetPoint(row.sumX and "TOPLEFT" or "TOPRIGHT", anchor, "TOPLEFT", row.bodyX or row.valueX, 0)
        cell.value:SetText(row[2])
        cell.note:SetPoint("TOPLEFT", anchor, "TOPLEFT", row.sumX or row.noteX, 0)
        cell.note:SetText(row[4] or row[3])
        if row.sumX then
            cell.other:SetPoint("TOPLEFT", anchor, "TOPLEFT", row.costX, 0)
            cell.other:SetText(row[3])
        end
        return row[1]
    end
    box.cells = cells
    UI.fightButtons = {}
    local left = {}
    for _, id in ipairs({ "wait", "undercut", "buyout", "raise", "vendor" }) do
        local b = button(p, ADVICE[id][2], 90, function()
            local job = F.Trade.fightOrderActive()
            for _, plan in ipairs(F.Trade.fightPlans()) do
                if plan.auction.auctionID == UI.fightSelected then
                    if job and id == "buyout" then
                        -- One buy-out runs at a time: the button carries it on (as Answer next does)
                        -- for its own item only; another item's would replace it, nothing bought.
                        if plan.key == job.key then
                            F.Trade.fightOrderClick()
                        end
                    else
                        F.Trade.fight(plan, id)
                    end
                end
            end
            UI.refresh()
        end)
        UI.fightButtons[id] = b
        left[#left + 1] = b
    end
    UI.fightNext = button(p, "Answer next", 117, function()
        local _, why = F.Trade.fightNext()
        F.Engine.notify(why)
    end)
    UI.buttonRow(p, left, { UI.fightNext })
end

local function percent(p)
    return UI.pctText(p)
end

local function optionNote(plan, o)
    local a = plan.auction
    if o.blocked == "floor" then
        return string.format(L("%s would be below your floor of %s"), U.money(plan.new), U.money(plan.floor))
    elseif o.blocked == "many" then
        return string.format(L("%d cheaper units are too many to buy"), o.units)
    elseif o.blocked == "money" then
        return string.format(L("the cheaper units cost %s, more than one deal may use"), U.money(o.cost))
    elseif o.id == "wait" then
        local ahead = plan.ahead + (plan.ownAhead or 0)
        if o.unknown then
            return string.format(L("Keep your listing behind %d units. Sale chance unknown."), ahead)
        end
        return string.format(
            L("%s chance all sell  •  %.1f of %d expected  •  %d units ahead"),
            percent(o.p),
            o.units,
            a.qty,
            ahead
        )
    elseif o.id == "undercut" then
        local action = string.format(L("Repost at %s for %d h"), U.money(plan.new), o.hours)
        if o.guess then
            return action .. "  •  " .. L("if it sells (chance unknown)")
        end
        return action
            .. "  •  "
            .. string.format(L("Sell %s  •  Rival first %s"), percent(o.p), percent(o.answered))
            .. "  •  "
            .. string.format(L("%.1f/%d expected"), o.units, a.qty)
    elseif o.id == "buyout" then
        local price = a.price or 0
        local action = string.format(L("Buy %d for %s and relist at %s"), o.units, U.money(o.cost), U.money(price))
        if o.unknown then
            return action .. "  •  " .. L("chance unknown")
        end
        return action
            .. "  •  "
            .. string.format(L("%s on resale if sold"), UI.signed(F.Market.net(price, o.units) - o.cost))
    elseif o.id == "raise" then
        return string.format(
            L("Buy %d for %s, cancel and post all at %s  •  %s in 24 h  •  %.1f of %d expected"),
            o.units,
            U.money(o.cost),
            U.money(o.target),
            percent(o.p),
            o.expect,
            a.qty + o.units
        )
    end
    return L("Cancel and sell to a merchant immediately.")
end

local function fightDetails(plan, measured)
    local card, box = UI.fightCard, UI.fightBox
    box.options, box.summaries = nil, nil
    if not plan then
        card.setIcon(nil)
        card.title:SetText("")
        card.metrics:SetText("")
        card.prompt:SetText(
            measured and (measured .. "    " .. L("Select an item")) or L("Select an item to compare your options.")
        )
        box.set({}, "empty")
        return
    end
    local a = plan.auction
    local name = nameOf(plan.key, a.link)
    local item = U.parseKey(plan.key)
    card.setIcon(item and item.id)
    card.title:SetText(UI.C.gold .. (U.linkName(name) or name) .. "|r    × " .. (a.qty or 1))
    card.metrics:SetText(
        UI.C.dim
            .. L("My price")
            .. "|r  "
            .. U.money(a.price or 0)
            .. "      "
            .. UI.C.dim
            .. L("Cheapest other")
            .. "|r  "
            .. U.money(plan.cheapest)
            .. "      "
            .. string.format(L("%s left"), UI.duration(a.timeLeft))
    )
    local lines = {}
    if measured then
        lines[#lines + 1] = measured
    end
    local sales = plan.rate
            and string.format(
                L("%.1f/day at your price (%d sold in %d h)"),
                plan.rate,
                math.floor((plan.sold or 0) + 0.5),
                math.floor(plan.hours or 0)
            )
        or L("none measured yet: two full scans measure them")
    box.summaries = {}
    local function summary(label, body, other, value)
        local parts = { gold(label), body, gold(other), value }
        local line = table.concat(parts, "  ")
        lines[#lines + 1] = line
        box.summaries[line] = parts
    end
    summary(
        "Sales",
        sales .. (plan.thin and ("  •  " .. L("few seen, chances kept wide")) or ""),
        "Unsold",
        string.format(L("%s per unit if relisted"), U.money(plan.fallback))
    )
    local rivals = (plan.answers or 0) > 0
            and string.format(
                L("answer about %.1f times a day  •  an undercut lasts %s"),
                plan.answers,
                UI.duration(86400 / plan.answers)
            )
        or L("no replies measured yet")
    if plan.war then
        rivals = rivals .. "   " .. UI.C.bad .. L("Price war") .. "|r"
        if (plan.rounds or 0) > 0 then
            rivals = rivals
                .. "  "
                .. string.format(L("you answered %d times today and were undercut again"), plan.rounds)
        end
    end
    summary("Rivals", rivals, "Cancel cost", U.money(plan.cancel))
    local rival = UI.rivalLine(plan.key)
    if rival then
        lines[#lines + 1] = rival
    end
    box.options = {}
    local function add(label, value, note, best, header)
        local cells = { label, value, note, best = best, heading = header }
        local line = table.concat(cells, "    ")
        box.options[line] = cells
        lines[#lines + 1] = line
    end
    local function heading(label)
        return UI.C.dim .. UI.theme.caps(L(label)) .. "|r"
    end
    add(heading("Action"), heading("Value"), heading("What happens"), false, true)
    for _, o in ipairs(plan.options) do
        local best = plan.best == o and not plan.ordering
        local label = (best and "> " or "") .. L(ADVICE[o.id][2]) .. UI.optionMark(best, "(advised)")
        local value = o.blocked and L("not offered") or U.finite(o.ev) and U.money(math.floor(o.ev)) or "—"
        local tone = o.blocked and UI.C.warn or (o.ev or 0) < 0 and UI.C.bad or best and UI.C.good or UI.C.white
        add(label, tone .. value .. "|r", optionNote(plan, o), best)
    end
    if plan.ordering then
        lines[#lines + 1] = UI.C.info
            .. string.format(
                L("Buy out in progress • %d cheaper units. Press Buy out again to continue."),
                (plan.buyout and plan.buyout.units) or 0
            )
            .. "|r"
    elseif plan.verdict == "wait" then
        lines[#lines + 1] = UI.C.dim
            .. L("Answer next skips auctions where waiting is advised. You can still choose another action.")
            .. "|r"
    end
    box.set(lines, a.auctionID)
end

-- The Advice column sorts in the order the options are offered.
local ADVICE_RANK = { wait = 1, undercut = 2, buyout = 3, raise = 4, vendor = 5 }

function UI.refreshUndercuts()
    saleChips()
    local plans = F.Trade.fightPlans()
    -- Counted over the plans just made: each plan walks the sale model, too dear to make twice.
    local act, selected = F.Trade.fightCount(plans), nil
    -- The selected plan keeps its details and buttons while its row is scrolled out of view.
    for _, plan in ipairs(plans) do
        if UI.fightSelected and plan.auction.auctionID == UI.fightSelected then
            selected = plan
        end
    end
    -- The rows show the sorted part in view; the counts below stay over every plan.
    if not selected then
        UI.fightSelected = nil
    end
    local card = UI.fightCard
    local height = selected and card.layoutHeight or 54
    if rawget(card, "activeHeight") ~= height then
        card.activeHeight = height
        card:SetHeight(height)
        card.prompt:SetShown(not selected)
        card.close:SetShown(selected ~= nil)
        card.rule:SetShown(selected ~= nil)
        card.tint:SetShown(selected ~= nil)
        UI.fightList:SetPoint("BOTTOMRIGHT", card, "TOPRIGHT", 0, UI.PAGE_GAP)
    end
    -- Keep the same auction order when switching between My auctions and Undercuts.
    -- The trade module retains its priority order for recommendations.
    local byID, ordered = {}, {}
    for _, plan in ipairs(plans) do
        byID[plan.auction.auctionID] = plan
    end
    for _, auction in ipairs(F.Trade.owned or {}) do
        local plan = byID[auction.auctionID]
        if plan then
            ordered[#ordered + 1] = plan
        end
    end
    local shown = UI.undercutTable.sort(ordered, function(plan, column)
        local a = plan.auction
        return ({
            nameOf(a.key or ("i:" .. a.id), a.link),
            a.qty,
            a.price,
            plan.cheapest,
            plan.ahead,
            ADVICE_RANK[plan.ordering and "buyout" or plan.verdict],
        })[column]
    end)
    if UI.fightReveal then
        local list = UI.undercutTable
        for i, plan in ipairs(list.sorted) do
            if plan == selected and i > (list.offset or 0) + list.size then
                list.offset = i - list.size
                shown = list.window(list.sorted)
                break
            end
        end
        UI.fightReveal = nil
    end
    for i, r in ipairs(UI.undercutTable.rows) do
        local plan = shown[i]
        if plan then
            local a = plan.auction
            r.plan = plan
            UI.bindRowItem(r, a.key, a.link)
            r.icon:SetTexture(icon(a.id))
            r.name:SetText(nameOf(a.key or ("i:" .. a.id), a.link))
            r.cols[1]:SetText(a.qty)
            r.cols[2]:SetText(S.rowMoney(a.price or 0))
            r.cols[3]:SetText(S.rowMoney(plan.cheapest))
            r.cols[4]:SetText(plan.ahead)
            local v = ADVICE[plan.verdict] or ADVICE.wait
            -- A running buy-out is not an advice any more: the decision is taken and the cheaper
            -- units are being bought. The row stays so the button can carry it on.
            -- An auction the player chose to leave (wait, or a buy-out order that ended) is skipped
            -- by Answer next until its prices change: it says so instead of its advice.
            local left = F.Trade.waiting and F.Trade.waiting[a.auctionID] == plan.cheapest
            local bought = left and F.Trade.waitWhy and F.Trade.waitWhy[a.auctionID] == "bought"
            r.cols[5]:SetText(
                plan.ordering and (UI.C.info .. L("buy out running") .. "|r")
                    or bought and (UI.C.dim .. L("bought") .. "|r")
                    or left and (UI.C.dim .. L(ADVICE.wait[2]) .. "|r")
                    or (v[1] .. L(v[2]) .. "|r" .. (plan.war and " " .. UI.C.bad .. "!|r" or ""))
            )
            if plan == selected then
                r.selected:Show()
            else
                r.selected:Hide()
            end
            r:Show()
        else
            r.plan = nil
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    local empty = UI.undercutTable.empty
    if #plans == 0 then
        empty:SetText(
            L(
                "None of your checked auctions is undercut. Check prices on My auctions, or wait for the next full scan: it checks them by itself."
            )
        )
        empty:Show()
    else
        empty:Hide()
    end
    local measured = UI.measure(UI.undercutTable, F.Engine.scope(), "Listed value", function(plan)
        local a = plan.auction
        return a.qty, a.total or a.price and a.price * a.qty
    end)
    fightDetails(selected, measured)
    -- The war bar: the items whose rivals answer within hours, in red; else how many are undercut.
    local wars, first = 0, nil
    for _, plan in ipairs(plans) do
        if plan.war then
            wars = wars + 1
            first = first or plan
        end
    end
    local bar = UI.warBar
    -- Tint the cut card itself so the window texture shows through the
    -- warning. Only a measured price war earns the stronger red label.
    local rgb = UI.theme.rgb
    local tint = #plans > 0 and rgb.red or rgb.panel
    bar.codexCard.m:SetVertexColor(tint[1], tint[2], tint[3], #plans > 0 and 0.1 or 1)
    bar.codexCard:outline(#plans > 0 and rgb.red or rgb.line, #plans > 0 and 0.55 or 0.8)
    bar.hasPlans = #plans > 0
    fitWarning(bar)
    if wars > 0 then
        bar.tag:SetText(UI.C.bad .. UI.theme.caps(L("Price war")) .. "|r")
        local affected = wars == 1 and nameOf(first.key or first.auction.key, first.auction.link)
            or string.format(L("%d auctions"), wars)
        bar.text:SetText(
            string.format(L("%s  ·  Rivals repost quickly. Waiting may save you another deposit."), affected)
        )
    else
        bar.tag:SetText(UI.theme.caps(L("Undercuts")))
        bar.text:SetText(
            #plans > 0 and string.format(L("%d of your auctions undercut  •  acting pays on %d"), #plans, act)
                or L("Nobody is below you.")
        )
    end
    -- Every offered way out stays clickable, whatever is advised (the advice is a recommendation, not
    -- a lock). One buy-out runs at a time, so while a job runs only its own item's "buy out" goes on:
    -- a click acts on the selection, and another item's would replace the order that is running.
    local job = F.Trade.fightOrderActive()
    for id, b in pairs(UI.fightButtons) do
        local o = selected and selected[id]
        local offers = o ~= nil and not o.blocked and (id == "wait" or F.Trade.wayReady())
        if job and id == "buyout" then
            offers = selected ~= nil and selected.key == job.key and F.Trade.fightOrderClickable()
        end
        b:SetEnabled(offers or false)
    end
    -- DEV log: why a way out cannot be clicked, once per change of the selection or of its state.
    if selected then
        local why = {}
        for _, id in ipairs({ "wait", "undercut", "buyout", "raise", "vendor" }) do
            local b, o = UI.fightButtons[id], selected[id]
            if b and not b:IsEnabled() then
                why[#why + 1] = id
                    .. "="
                    .. (o == nil and "not offered" or o.blocked and ("blocked " .. tostring(o.blocked)) or "way busy")
            end
        end
        local state = tostring(selected.auction.auctionID) .. " " .. table.concat(why, ", ")
        if state ~= UI.fightButtonsState then
            UI.fightButtonsState = state
            F.Log.trace(
                "fight.buttons",
                "%s auction %s disabled: %s; job %s, open %s, busy %s, posting %s, searching %s, sniper %s, throttle %s",
                tostring(selected.key),
                tostring(selected.auction.auctionID),
                #why > 0 and table.concat(why, ", ") or "none",
                job and tostring(job.key) or "-",
                tostring(F.AH.isOpen()),
                tostring(F.Trade.busy()),
                tostring(F.Trade.postingNow()),
                tostring(F.Deals.searching()),
                tostring(F.Sniper.inFlight()),
                tostring(not F.AH.ready(false))
            )
        end
    end
    UI.fightNext:SetText(L("Answer next") .. " (" .. act .. ")")
    UI.fightNext:SetEnabled(
        act > 0
            and (
                F.Trade.fightOrderActive() and F.Trade.fightOrderClickable()
                or not F.Trade.fightOrderActive() and F.Trade.wayReady()
            )
    )
end

local function refreshAuctions()
    local owned = UI.auctionTable.sort(F.Trade.owned or {}, function(a, column)
        local status, cheapest = F.Trade.ownedStatus(a)
        local rank = status == "sold" and 1
            or status == "undercut" and 2
            or (status == "cheapest" or status == "alone") and 3
            or 4
        return ({ nameOf(a.key or "", a.link), a.qty, a.price, cheapest, rank, a.timeLeft })[column]
    end)
    local selected, undercut = nil, 0
    for i, r in ipairs(UI.auctionTable.rows) do
        local a = owned[i]
        if a then
            r.auction = a
            UI.bindRowItem(r, a.key, a.link)
            r.icon:SetTexture(icon(a.id))
            r.name:SetText(nameOf(a.key or ("i:" .. a.id), a.link))
            r.cols[1]:SetText(a.qty)
            r.cols[2]:SetText(S.rowMoney(a.price or 0))
            local status, cheapest, asOf = F.Trade.ownedStatus(a)
            r.cols[3]:SetText(cheapest and S.rowMoney(cheapest) or "-")
            if asOf and status == "alone" then
                -- From the full scan, not a search (T10): marked, and said under the table.
                status = "alone_scan"
            end
            if status == "sold" then
                r.cols[4]:SetText(UI.C.good .. L("sold") .. "|r")
            elseif status == "undercut" then
                r.cols[4]:SetText(UI.C.bad .. L("undercut") .. "|r")
            elseif status == "cheapest" then
                r.cols[4]:SetText(UI.C.good .. L("cheapest") .. "|r")
            elseif status == "alone" then
                r.cols[4]:SetText(UI.C.good .. L("only yours") .. "|r")
            elseif status == "alone_scan" then
                r.cols[4]:SetText(UI.C.good .. L("only yours") .. "|r" .. UI.C.dim .. "*|r")
            elseif status == "no_answer" then
                r.cols[4]:SetText(UI.C.gold .. L("no answer") .. "|r")
            elseif status == "pending" then
                r.cols[4]:SetText(UI.C.gold .. L("checking...") .. "|r")
            else
                r.cols[4]:SetText(UI.C.dim .. L("not checked") .. "|r")
            end
            r.cols[5]:SetText(a.sold and "" or a.timeLeft and UI.timeBand(a.timeLeft) or "-")
            if a.auctionID == UI.ownedSelected then
                r.selected:Show()
                selected = a
            else
                r.selected:Hide()
            end
            r:Show()
        else
            r.auction = nil
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    local empty = UI.auctionTable.empty
    if #owned == 0 then
        empty:SetText(L("You have no auctions, or the list has not loaded yet (press Refresh)."))
        empty:Show()
    else
        empty:Hide()
    end
    local queue = F.Trade.checksRemaining()
    -- Total on sale (price of one unit x quantity of every auction still listed) and pending
    -- (sold, the gold on its way by mail), centered as in Auctionator's Cancelling tab.
    -- The undercut count covers every auction too, not only the rows in view.
    local onSale, pending = 0, 0
    for _, a in ipairs(F.Trade.owned or {}) do
        local value = a.total or (a.price or 0) * (a.qty or 1)
        if a.sold then
            pending = pending + value
        else
            onSale = onSale + value
        end
        if F.Trade.ownedStatus(a) == "undercut" then
            undercut = undercut + 1
        end
    end
    local measured = UI.measure(UI.auctionTable, F.Engine.scope(), "Listed value", function(a)
        return a.qty, a.total or a.price and a.price * a.qty
    end)
    UI.auctionTotal:SetText(
        measured
            or #(F.Trade.owned or {}) > 0 and string.format(
                L("Total on sale: %s (%s pending)"),
                U.money(onSale),
                U.money(pending)
            )
            or ""
    )
    local lines = {}
    if queue == 0 and undercut > 0 then
        lines[#lines + 1] = string.format(L("Undercut: %d"), undercut)
    end
    local searchable = selected ~= nil and not selected.sold and selected.key ~= nil
    if searchable then
        local status, _, asOf = F.Trade.ownedStatus(selected)
        if status == "alone" and asOf then
            lines[#lines + 1] = string.format(
                L("*Only yours as of the scan %s ago: Search checks it now."),
                UI.duration(math.max(60, F.Engine.clock() - asOf))
            )
        end
        local cost = F.AH.cancelCost(selected.auctionID)
        lines[#lines + 1] = string.format(L("Cancel cost besides the deposit: %s."), U.money(cost or 0))
    end
    UI.auctionText:SetText(table.concat(lines, "  •  "))
    UI.searchOwned:SetEnabled(searchable and not F.Deals.pending(selected.key) or false)
    UI.cancelAuction:SetEnabled(selected ~= nil and not selected.sold and F.Trade.wayReady())
    UI.checkOwned:SetEnabled(#owned > 0 and queue == 0)
end

function UI.refreshAuctions()
    saleChips()
    refreshAuctions()
    local selected
    for _, a in ipairs(F.Trade.owned or {}) do
        if a.auctionID == UI.ownedSelected then
            selected = a
        end
    end
    local shown = selected or UI.auctionTable.sorted and UI.auctionTable.sorted[1]
    if shown and shown.key then
        local source = string.format(
            L(selected and "Your auction · %s at %s" or "First auction · %s at %s"),
            tostring(shown.qty or 1),
            U.plainMoney(shown.price or 0)
        )
        local history = F.Data.market(F.db, F.Engine.scope()).history
        UI.fillInsight(UI.auctionInsight, {
            key = shown.key,
            id = shown.id,
            link = shown.link,
            source = source,
            qty = shown.qty,
            sellPrice = shown.price,
            preview = not selected,
        }, history[shown.key], F.Engine.clock())
    else
        UI.fillInsight(UI.auctionInsight, nil, nil, F.Engine.clock())
    end
end
