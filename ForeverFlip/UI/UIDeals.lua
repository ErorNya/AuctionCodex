-- Forever Flip window: Deals, Shopping list, Bids and My bids pages.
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
local icon = S.icon
local nameOf = S.nameOf
local table_ = S.table_
local dropSelection = S.dropSelection
local footer = S.footer

-- Deals page
local DEAL_ROWS = 10 -- nine standard rows or ten compact rows at the default window height
-- The model's table: rows 43 and the header 38 high, at the window's 0.82.
local DEAL_SIZE = { row = 35.25, head = 31, top = 1, iconTip = true }
-- The Buy button of the Deals page and of the simple window. Gear and items in one click; a
-- commodity in two, as the game wants (the first asks the price, the second buys).
function UI.averageCost(op, format, row)
    if not op.qty or op.qty < 1 or not U.finite(op.cost) then
        return "?"
    end
    return (op.cost % op.qty ~= 0 and "~" or "") .. (format or U.tradeMoney)(math.floor(op.cost / op.qty + 0.5), row)
end

function UI.quoteText(op)
    if not op.qty or op.qty < 1 or not U.finite(op.cost) then
        return L("Check the current listings to update this offer.")
    end
    local avg = UI.averageCost(op)
    local line = string.format(L("%d units  ·  Avg each %s  ·  Total %s"), op.qty, avg, U.tradeMoney(op.cost))
    if op.estimate and op.estimate ~= op.cost then
        line = line .. string.format(L("  ·  Previous total %s"), U.tradeMoney(op.estimate))
    end
    return line
end

local function purchaseLot(d, op)
    if not d or d.review or d.provisional or d.limitsChanged or not d.qty then
        return
    end
    if d.qty < 1 then
        return 0, 0
    end
    if op and op.state == "quoted" and F.Trade.quoteFor(d, op) then
        return op.qty, op.cost, true
    end
    local lot = d.kind ~= "commodity" and d.lots and d.lots[1]
    if lot then
        return 1, lot.unit
    end
    return d.qty, d.cost
end

function UI.purchaseSummary(d, op)
    local count, cost, quoted = purchaseLot(d, op)
    local buy = { qty = count, cost = cost }
    if not U.finite(buy.cost) or buy.cost <= 0 or not U.finite(buy.qty) or buy.qty < 1 then
        return
    end
    local qty = string.format(L("%d units"), buy.qty)
    local available = (d.offer or d).qty
    if available and available > buy.qty then
        qty = string.format(L("%d of %d"), buy.qty, available)
    elseif buy.qty == 1 then
        qty = L("1 unit")
    end
    local each = qty .. "  ·  " .. L("Avg each") .. " " .. UI.averageCost(buy)
    local total = (quoted and L("Final total") or L("Estimated total")) .. " " .. U.tradeMoney(buy.cost)
    local previous = quoted
        and op.estimate ~= op.cost
        and op.estimate
        and string.format(L("was %s"), U.tradeMoney(op.estimate))
    local war
    if d.mode == "flip" then
        war = UI.warNote(F.Deals.sure(d, F.Engine.clock()))
    end
    return each, total, previous, war
end

-- Quote totals can change between the first and second clicks. Use this
-- click's quantity and cost, including the one-auction limit for gear.
function UI.purchaseRisk(d, op, h, now)
    if not d or d.mode ~= "flip" or not U.finite(d.exit) then
        return
    end
    local qty, cost = purchaseLot(d, op)
    if not qty or qty < 1 or not U.finite(cost) or cost <= 0 then
        return
    end
    local m = F.Market
    local net = m.net(d.exit, qty)
    local risk = U.finite(d.risk) and math.floor(d.risk * qty / d.qty + 0.5) or m.postDeposit(d.id, d.kind, qty)
    local detail = string.format(
        L(
            "Buy %s  •  Cut %s (%d%%)  •  Deposit at risk %s  •  Break-even %s each  •  Profit %s (%s if it sells on the first post)"
        ),
        U.money(cost),
        U.money(qty * d.exit - net),
        UI.pct(m.CUT),
        U.money(risk),
        U.money(m.breakEven(cost, qty)),
        UI.signed(net - cost - risk),
        UI.signed(net - cost)
    )
    local change, before, current = m.dayChange(h, now)
    local day = change
            and string.format(L("Market in 24 h %+.1f%% (%s to %s)"), change * 100, U.money(before), U.money(current))
        or L("24 h change unknown. The price forecast is uncertain.")
    if change and change <= m.WARN_DROP - 1 then
        return detail, UI.C.bad .. day .. "|r", true
    end
    return detail, day
end

function UI.buyDeal(key, mode)
    local op = F.Trade.op
    if op and (op.state == "quote" or op.state == "quoted") and not F.Trade.matchesQuote(key, mode) then
        F.Trade.cancel()
        return
    end
    if op and op.state == "quoted" then
        F.Trade.confirmClick()
        return
    end
    if key then
        local ok, why = F.Trade.buy(key, mode)
        if ok and not mode and F.Trade.op then
            F.Trade.op.dealSelection = true
        elseif not ok then
            if why == "verify_first" then
                F.Deals.verify(key)
            end
            F.Engine.notify(why)
        end
    end
end

-- Opening a review is a read-only price check. Approving a vendor offer and
-- buying it each take another click on the To vendor page.
function UI.common.reviewClick()
    if not UI.selected and UI.onlyReviews then
        local first = UI.dealSorted and UI.dealSorted[1]
        if first and first.review then
            UI.selectDeal(first.key, true)
        end
        return true
    end
    local lead = UI.selected and F.Deals.review(UI.selected, UI.filter)
    if lead and lead.mode == "vendor" then
        if UI.filter == "all" then
            UI.show("deals:vendor")
            UI.selectDeal(lead.key, true)
        elseif UI.filter == "vendor" and UI.classic then
            F.Deals.approveVendorReview(lead.key)
            UI.refresh()
        end
        return true
    end
    return false
end

function UI.common.canApprove(d)
    return d
        and d.review
        and d.mode == "vendor"
        and d.profit > 0
        and d.checkedAt
        and not d.provisional
        and not d.limitsChanged
        and not F.Trade.run
        and not F.Trade.op
        and F.AH.isOpen()
        and not F.Scan.blocking()
        and not F.Deals.pending(d.key)
        and not F.Trade.busy()
end

-- Its label for the deal `d`, and whether a click goes through.
function UI.buyState(d, reviewList)
    if not d and not UI.selected and reviewList then
        local first = UI.dealSorted and UI.dealSorted[1]
        return L("Review the first deal"), first ~= nil and not F.Trade.busy()
    end
    if d and d.pendingDeposit then
        return L("Loading item data…"), false
    end
    if d and d.review then
        if d.mode == "vendor" and UI.filter == "all" then
            return L("To vendor"), not F.Trade.busy()
        elseif UI.classic and UI.filter == "vendor" and UI.common.canApprove(d) then
            return L("Approve once"), true
        end
        return L("Review only"), false
    end
    local op = F.Trade.op
    if op and op.state == "quoted" then
        if not d or not F.Trade.matchesQuote(d.key, d.browseOrder and "browse" or F.Deals.routeOf(d)) then
            return L("Buy"), false
        end
        return L("Confirm") .. " " .. U.tradeMoney(op.cost), true
    elseif op and op.state == "quote" then
        return L("Asking the price..."), false
    end
    local ready = d and F.Trade.readyToBuy(d)
    -- Why a checked deal cannot be bought yet, for the trace.
    if d and not ready and F.Trade.canBuy(d) and not F.Deals.pending(d.key) then
        F.Log.trace(
            "buy.queued",
            "%s: searching %s, sniper %s, server ready %s, posting %s, short %s",
            d.key,
            tostring(F.Deals.search and F.Deals.search.key),
            tostring(F.Sniper.inFlight()),
            tostring(F.AH.available()),
            tostring(F.Trade.postingNow()),
            tostring(d.short)
        )
    end
    local caption = d and F.Deals.pending(d.key) and L("checking...")
        or d and F.Trade.canBuy(d) and not ready and L("queued")
        or d and d.kind == "commodity" and L("Buy (2 clicks)")
        or L("Buy")
    return caption, ready and true or false
end

UI.KPI_HEIGHT = 64
UI.STAT_CARD = 270
UI.SURE_BAR = 28
-- The model's foot of the page, at 0.82: the hint line (18 + 12 + 13 apart), the detail 137
-- and the action bar 58 high, 11 apart.
UI.DEAL_HINT, UI.DEAL_DETAIL, UI.DEAL_ACTIONS = 24, 112, 48

-- The bar in front of a row's Sure: as long as the chance, green, amber or red as its figure.
-- Sure as on the site (.sure): the figure, then 7 px on a short bar filled in its colour, at the
-- cell's right edge. `col` is the Sure cell's index in each row's cols.
function UI.addSureBars(t, col, lift)
    if not UI.theme then
        return
    end
    for _, r in ipairs(t.rows) do
        local cell = r.cols[col]
        local right = rawget(cell, "ffRight")
        local track = UI.theme.rect(r, "ARTWORK", 0, UI.theme.rgb.line)
        track:SetSize(UI.SURE_BAR, 3)
        if right then
            -- Resale and All share the same rows. Keep the meter attached to
            -- the column as its width changes, without creating new textures.
            local row = r
            function cell.placeInColumn()
                local edge = cell.ffRight
                local offset = -(rawget(row, "baseline") or 0)
                track:SetPoint("RIGHT", row, "RIGHT", edge, offset)
                cell:ClearAllPoints()
                -- Match the numeric baseline without lifting the centred bar.
                cell:SetPoint("RIGHT", row, "RIGHT", edge - UI.SURE_BAR - 7, offset + (lift or 0))
                cell:SetWidth(math.max(20, (rawget(cell, "ffWidth") or 60) - UI.SURE_BAR - 7))
            end
            cell.placeInColumn()
        else
            track:SetPoint("LEFT", cell, "LEFT", 2, 0)
        end
        local fill = UI.theme.rect(r, "ARTWORK", 1, UI.theme.rgb.green)
        fill:SetHeight(3)
        fill:SetPoint("LEFT", track, "LEFT", 0, 0)
        r.sureBar = { track = track, fill = fill }
    end
end

function UI.paintSureBar(r, sure)
    local bar = rawget(r, "sureBar")
    if not bar then
        return
    end
    local shown = U.finite(sure)
    bar.track:SetShown(shown)
    bar.fill:SetShown(shown and sure > 0)
    if shown then
        local rgb = UI.theme.rgb
        local c = sure >= 0.7 and rgb.green or sure >= 0.4 and rgb.amber or rgb.red
        bar.fill:SetColorTexture(c[1], c[2], c[3], 1)
        bar.fill:SetWidth(math.max(1, math.floor(UI.SURE_BAR * math.min(1, sure) + 0.5)))
    end
end
-- The standard single-row action card under an insight.
function UI.dealActionBar(page, insight)
    local bar = footer(page, UI.DEAL_ACTIONS - 1, "GameFontHighlightSmall")
    for _, rule in ipairs(bar.rules) do
        rule:Hide()
    end
    UI.theme.panel(bar, UI.theme.rgb.panel, UI.theme.rgb.line)
    insight.actions = bar
    return bar
end

UI.insights = {}

-- A saved rule keeps its own quantity and limits. A new item opens a draft
-- so that navigating from another page cannot place an order.
function UI.shopLink(key, link, qty)
    local item = U.parseKey(key)
    if not item then
        return
    end
    if F.Shopping.saved(key) then
        UI.openShopping(key)
        return
    end
    UI.shopSelected = nil
    UI.openShopping()
    local name = U.linkName(link) or item.name or U.itemInfo(item.id) or ("item:" .. item.id)
    UI.shopItem:SetText(name)
    UI.shopDraft = { key = key, name = name }
    UI.shopQty:SetText(tostring(math.max(1, qty or 1)))
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local price = F.Shopping.cheapest(key, history, F.Engine.clock()) or F.Market.usual(history[key])
    local merchant = F.Crafting.merchantPrice(item.id)
    if merchant and (not price or merchant < price) then
        price = merchant
    end
    UI.shopMax:SetText(price and U.plainMoney(math.ceil(price)) or "")
    -- Classic lays the three fields in its footer and has no responsive
    -- entry layout helper. The shared action still opens the page there.
    if UI.layoutShopEntry then
        UI.layoutShopEntry()
    end
    F.Trade.checkPrice(key)
end

function UI.checkProduct(id)
    if id and id > 0 and F.AH.isOpen() then
        local key = F.AH.keyFor(id)
        if key then
            F.Trade.checkPrice(key)
        end
    end
end

-- Quote one unit on the same basis as Selling, including expected lost
-- deposits. The minimum posting price is not evidence of a sale at that price.
function UI.saleLine(key, id, quote)
    local item = key and U.parseKey(key)
    id = id or item and item.id
    if not id or id <= 0 then
        return
    end
    local q = quote or item and F.Trade.quote(key, id) or {}
    local net = q.net
    if q.belowFloor then
        net = q.marketNet
    end
    local function amount(price)
        return U.finite(price) and U.money(math.floor(price + 0.5)) or "—"
    end
    local de = q.disenchant
    local requires = false
    if not de and (not item or item.kind == "gear") and not F.Disenchant.canDisenchant() then
        de = F.Disenchant.value(id)
        requires = de ~= nil
    end
    return UI.C.dim
        .. L("Net per item")
        .. "|r    "
        .. L("AH")
        .. " "
        .. amount(net)
        .. "    "
        .. L("Vendor")
        .. " "
        .. amount(q.vendor or F.AH.vendorPrice(id, true))
        .. "    "
        .. L("Disenchant")
        .. " "
        .. (de and "~" or "")
        .. amount(de)
        .. (requires and " " .. L("(requires Enchanting)") or "")
end

local function itemLinks(view, parent)
    local function link(label, action)
        local b = CreateFrame("Button", nil, parent)
        local fs = text(b, "GameFontHighlightSmall")
        fs:SetFontObject(UI.theme.text("ForeverFlipItemLink", 10.5, UI.theme.rgb.word))
        fs:SetText(L(label))
        fs:SetPoint("LEFT")
        b.linkWidth = math.ceil(UI.textWidth(fs, L(label))) + 4
        b:SetSize(b.linkWidth, 17)
        b:SetScript("OnClick", function()
            local tip = view.itemTip
            if tip.key then
                F.Engine.input()
                action(tip.key, tip.link, view.qty)
            end
        end)
        b:SetScript("OnEnter", function(self)
            fs:SetTextColor(1, 1, 1)
            if GameTooltip and view.itemTip.key then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(view.name:GetText(), 1, 0.82, 0)
                GameTooltip:AddLine(UI.saleLine(view.itemTip.key), 1, 1, 1, true)
                UI.tipShow(GameTooltip)
            end
        end)
        b:SetScript("OnLeave", function()
            local c = UI.theme.rgb.word
            fs:SetTextColor(c[1], c[2], c[3])
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        b:Hide()
        return b
    end
    view.shopLink = link("Shopping list", UI.shopLink)
    view.sellLink = link("Selling", function(key)
        UI.sellStock(key)
    end)
    view.shopLink:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 16, 2)
end

-- The model's detail under a table (insight()): the chart card with the item, its price and the
-- chart tabs, and the stat card of four facts beside it, `bottom` above the foot of the page `p`.
function UI.buildInsight(p, bottom)
    -- The model's detail: the chart card, then the stat card 330 wide, 12 apart, over the action bar.
    local view = {}
    local insight = CreateFrame("Frame", nil, p)
    insight:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, bottom)
    insight:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -UI.STAT_CARD - 10, bottom)
    insight:SetHeight(UI.DEAL_DETAIL)
    UI.theme.panel(insight, UI.theme.rgb.panel, UI.theme.rgb.line)

    local itemIcon = insight:CreateTexture(nil, "ARTWORK")
    itemIcon:SetSize(34, 34)
    itemIcon:SetPoint("TOPLEFT", insight, "TOPLEFT", 16, -24)
    UI.theme.itemRim(insight, itemIcon, true)

    local itemName = text(insight, "GameFontHighlight")
    itemName:SetPoint("TOPLEFT", itemIcon, "TOPRIGHT", 10, -1)
    itemName:SetPoint("RIGHT", insight, "LEFT", 196, 0)
    itemName:SetWordWrap(false)
    itemName:SetFontObject(UI.theme.strong("ForeverFlipInsightTitle", 13, UI.theme.rgb.white))

    local itemTip = CreateFrame("Button", nil, insight)
    view.itemTip = itemTip
    itemTip:SetPoint("TOPLEFT", itemIcon, "TOPLEFT", 0, 3)
    itemTip:SetPoint("BOTTOMRIGHT", itemName, "BOTTOMRIGHT", 0, -20)
    itemTip:EnableMouse(true)
    itemTip:RegisterForClicks("RightButtonUp")
    itemTip:SetScript("OnClick", F.historyClick)
    itemLinks(view, insight)
    itemTip:SetScript("OnEnter", function(self)
        local title = itemName:GetText()
        if GameTooltip and title and title ~= "" then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(title, 1, 0.82, 0, 1, true)
            local sale = UI.saleLine(self.key, self.historyID)
            if sale then
                GameTooltip:AddLine(sale, 1, 1, 1, true)
            end
            if view.site then
                GameTooltip:AddLine(
                    string.format(L("Website price · %s · %s"), U.money(view.site.m), UI.age(view.site.at, true)),
                    0.8,
                    0.8,
                    1,
                    true
                )
                if view.median then
                    GameTooltip:AddLine(string.format(L("Displayed median · %s"), U.money(view.median)), 1, 1, 1, true)
                elseif view.localLow then
                    GameTooltip:AddLine(string.format(L("Last scan low · %s"), U.money(view.localLow)), 1, 1, 1, true)
                end
            end
            if view.coverage then
                GameTooltip:AddLine(view.coverage, 0.8, 0.8, 0.8, true)
                if view.site then
                    GameTooltip:AddLine(
                        string.format(
                            L("Each website download includes up to %d days of history."),
                            F.Market.MONTH_KEPT
                        ),
                        0.8,
                        0.8,
                        0.8,
                        true
                    )
                end
            end
            UI.tipShow(GameTooltip)
        end
    end)
    itemTip:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    local itemSource = text(insight, "GameFontHighlightSmall")
    itemSource:SetPoint("TOPLEFT", itemName, "BOTTOMLEFT", 0, -3)
    itemSource:SetPoint("RIGHT", itemName, "RIGHT", 14, 0)
    itemSource:SetWordWrap(false)
    itemSource:SetFontObject(UI.theme.text("ForeverFlipInsightSource", 10.25, UI.theme.rgb.muted))
    itemSource:SetText(L("Market reference"))

    local prompt = text(insight, "GameFontHighlightSmall")
    prompt:SetPoint("BOTTOMLEFT", insight, "BOTTOMLEFT", 16, 5)
    prompt:SetPoint("RIGHT", insight, "LEFT", 196, 0)
    prompt:SetFontObject(UI.theme.text("ForeverFlipInsightPrompt", 10.5, UI.theme.rgb.word))
    prompt:SetJustifyH("LEFT")
    prompt:SetWordWrap(false)
    prompt:SetText(L("Select an item"))
    prompt:Hide()

    local itemPrice = text(insight, "GameFontHighlightLarge")
    -- Match the tabular figures of the price cell, so a one-digit value
    -- keeps its adjacent coin at the same position for every numeral.
    itemPrice:SetPoint("BOTTOMLEFT", insight, "BOTTOMLEFT", 16, 22.8)
    itemPrice:SetFontObject(UI.theme.figures("ForeverFlipInsightPrice", 18.8))

    local itemChange = text(insight, "GameFontHighlightSmall")
    itemChange:SetPoint("LEFT", itemPrice, "RIGHT", 8, 0)
    itemChange:SetFontObject(UI.theme.face("ForeverFlipInsightChange", 12, UI.theme.rgb.muted))
    -- The model's .chg: the change in a pill of its own colour at 14%.
    local changePill = UI.theme.rect(insight, "ARTWORK", 0, UI.theme.rgb.green, 0.14)
    changePill:SetPoint("TOPLEFT", itemChange, "TOPLEFT", -6, 2)
    changePill:SetPoint("BOTTOMRIGHT", itemChange, "BOTTOMRIGHT", 6, -2)
    changePill:Hide()
    view.changePill = changePill

    -- The stat card beside the chart: the deal's figures and the best time to buy, each a line icon,
    -- a grey name and the figure at the right.
    local card = CreateFrame("Frame", nil, insight)
    card:SetWidth(UI.STAT_CARD)
    card:SetPoint("TOPLEFT", insight, "TOPRIGHT", 10, 0)
    card:SetPoint("BOTTOMLEFT", insight, "BOTTOMRIGHT", 10, 0)
    UI.theme.panel(card, UI.theme.rgb.panel, UI.theme.rgb.line)
    local metrics = CreateFrame("Frame", nil, card)
    metrics:SetPoint("TOPLEFT", card, "TOPLEFT", 16, -6)
    metrics:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -16, 6)
    local metricValues, metricCaptions, metricGlyphs, metricRules, metricNotes = {}, {}, {}, {}, {}
    local METRIC_VIEWS = { "buy", "sell", "sales", "history" }
    -- Short captions, because "Best time to buy" left "~Sun…" of the weekday and time; the hover
    -- tooltip keeps the full title.
    local metricLabels = { "Buy on", "Sell on", "Sells in", "Price swing" }
    local metricTitles = { "Best time to buy", "Best time to sell", "Sells in", "Price swing" }
    -- Each metric has the concept's line icon in front of its name.
    local metricIcons = { "time-buy", "time-sell", "clock", "swing" }
    local row = (UI.DEAL_DETAIL - 12) / #metricLabels
    for i, caption0 in ipairs(metricLabels) do
        local label = metricTitles[i]
        local y = (i - 0.5) * row
        local icon = metrics:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        UI.theme.asset(icon, "icon-" .. metricIcons[i])
        icon:SetPoint("LEFT", metrics, "TOPLEFT", 0, -y)
        local caption = text(metrics, "GameFontHighlightSmall")
        caption:SetPoint("LEFT", icon, "RIGHT", 9, 0)
        caption:SetText(L(caption0))
        caption:SetFontObject(UI.theme.text("ForeverFlipInsightMetric" .. i, 11.88, UI.theme.rgb.soft))
        -- Leave enough room for the translated weekday, time and percentage.
        if (caption:GetStringWidth() or 0) > 110 then
            caption:SetFontObject(UI.theme.text("ForeverFlipInsightCompact", 10.24, UI.theme.rgb.soft))
        end
        if i > 1 then
            metricRules[i] = UI.theme.rect(metrics, "ARTWORK", 0, UI.theme.rgb.line)
        end
        local value = text(metrics, "GameFontHighlightSmall")
        -- A long value ("Tue morning −50.1%") stops before its caption instead of running into it.
        value:SetPoint("LEFT", caption, "RIGHT", 6, 0)
        value:SetJustifyH("RIGHT")
        value:SetWordWrap(false)
        value:SetFontObject(UI.theme.text("ForeverFlipInsightValue", 11.88, UI.theme.rgb.white))
        local note = text(metrics, "GameFontHighlightSmall")
        note:SetPoint("RIGHT", metrics, "TOPRIGHT", 0, -y)
        note:SetFontObject(UI.theme.text("ForeverFlipInsightNote", 10.24, UI.theme.rgb.dim))
        note:SetWordWrap(false)
        metricNotes[i] = note
        metricValues[i] = value
        metricCaptions[i] = caption
        metricGlyphs[i] = icon
        -- The model's facts open their view of the chart on a click (.stat[data-cv]).
        local cv = METRIC_VIEWS[i]
        if cv then
            local hit = CreateFrame("Button", nil, metrics)
            hit:SetPoint("LEFT", metrics, "TOPLEFT", -4, -y)
            hit:SetPoint("RIGHT", metrics, "TOPRIGHT", 4, -y)
            hit:SetHeight(row)
            local glow = UI.theme.rect(hit, "HIGHLIGHT", 0, UI.theme.rgb.white, 0.04)
            glow:SetAllPoints(hit)
            if cv == "buy" or cv == "sell" then
                hit:SetScript("OnEnter", function(self)
                    if not GameTooltip or not view.timing then
                        return
                    end
                    local timing = view.timing
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetText(L(label), 1, 0.82, 0, 1, true)
                    if timing.preliminary then
                        GameTooltip:AddLine(
                            string.format(
                                L("Site history · %d days · %d hourly prices"),
                                timing.model.dates,
                                timing.model.hours
                            ),
                            0.8,
                            0.8,
                            1,
                            true
                        )
                    end
                    local note = timing.flat and L("No clear price difference.")
                        or not timing.ready and L("Needs 4 weekdays and 2 observations in each of 3 parts of the day.")
                        or timing.preliminary and L(
                            "~ is a preliminary estimate. Weekdays use completed UTC days. Local time bands use the last 24 hours. Your own scans take priority in matching slots."
                        )
                        or timing.low and timing.low.from and L("Site history · two-week price by hour of day")
                        or L("Based on scans at different times of the week.")
                    GameTooltip:AddLine(note, 0.9, 0.9, 0.9, true)
                    UI.tipShow(GameTooltip)
                end)
                hit:SetScript("OnLeave", function()
                    if GameTooltip then
                        GameTooltip:Hide()
                    end
                end)
            elseif cv == "sales" then
                hit:EnableMouse(true)
                hit:SetScript("OnEnter", function(self)
                    local sale = view.siteDemand
                    if GameTooltip and sale then
                        GameTooltip:SetOwner(self, "ANCHOR_TOP")
                        GameTooltip:SetText(L("Sells in"), 1, 0.82, 0, 1, true)
                        if not sale.siteOnly and sale.at then
                            GameTooltip:AddLine("FF · " .. UI.age(sale.at, true), 0.8, 0.8, 1, true)
                        end
                        if sale.siteAt then
                            GameTooltip:AddLine(L("Site") .. " · " .. UI.age(sale.siteAt, true), 0.8, 0.8, 1, true)
                        end
                        GameTooltip:AddLine(UI.siteDemandNote(), 0.9, 0.9, 0.9, true)
                        GameTooltip:AddLine(L("Click to see observed sales quantity over time."), 0.9, 0.9, 0.9, true)
                        UI.tipShow(GameTooltip)
                    end
                end)
                hit:SetScript("OnLeave", function()
                    if GameTooltip then
                        GameTooltip:Hide()
                    end
                end)
                view.demandHit = hit
            end
            hit:SetScript("OnClick", function()
                UI.dealChartView = cv
                for _, other in ipairs(UI.insights) do
                    other.paintView()
                end
            end)
        end
    end

    -- Keep the secondary figure smaller and dimmer, leaving its measured
    -- width and a six-pixel gap to the right of the main value.
    function view.setMetric(i, main, secondary)
        local note, value = metricNotes[i], metricValues[i]
        note:SetText(secondary or "")
        local inset = secondary and ((note:GetStringWidth() or 0) + 4.92) or 0
        value:SetPoint("RIGHT", metrics, "TOPRIGHT", -inset, -(i - 0.5) * row)
        value:SetText(main)
    end

    local chart = CreateFrame("Frame", nil, insight)
    chart:SetPoint("TOPLEFT", insight, "TOPLEFT", 215, -9)
    chart:SetPoint("BOTTOMRIGHT", insight, "BOTTOMRIGHT", -15.57, 10)
    -- The same observation window drives all three chart views.
    local CHART_VIEWS = {
        { "history", "Price history", "History", "trending-up" },
        { "buy", "Best time to buy", "Buy time", "time-buy" },
        { "sell", "Best time to sell", "Sell time", "time-sell" },
        { "sales", "Sales quantity", "Sales", "chart-no-axes-column-increasing" },
    }
    UI.dealChartView = UI.dealChartView or "history"
    local chartTabs = {}
    -- The views as one segmented bar over the chart: equal segments, each a line icon and a short
    -- name (the whole name on hover); the open one in a box of the accent with its icon lit. The bar
    -- always fits its width: a segment too narrow for its name keeps the icon alone.
    local function pill(b)
        local surface = UI.theme.box(b, "BACKGROUND", 0, "chart-on")
        b.line = {
            SetShown = function(_, on)
                surface:show(on)
            end,
        }
    end
    local tabFont = UI.theme.text("ForeverFlipChartSegment", 10.24, UI.theme.rgb.dim)
    local tabHeight = 19
    local tabGap = 3
    local rangeTabs, spark
    local layoutChartTabs
    local bar = CreateFrame("Frame", nil, chart)
    bar:SetPoint("TOPLEFT", chart, "TOPLEFT", -5.75, 1.85)
    bar:SetPoint("TOPRIGHT", chart, "TOPRIGHT", 0, 1.85)
    bar:SetHeight(tabHeight)
    local track = UI.theme.rect(bar, "BACKGROUND", -2, UI.theme.rgb.white, 0.025)
    track:SetAllPoints(bar)
    local function tabInk(b, hover)
        local on = b.view == UI.dealChartView
        local c = on and UI.theme.rgb.word or hover and UI.theme.rgb.soft or UI.theme.rgb.dim
        b.label:SetTextColor(c[1], c[2], c[3])
        local i = on and UI.theme.rgb.blue or c
        b.glyph:SetVertexColor(i[1], i[2], i[3])
    end
    for i, v in ipairs(CHART_VIEWS) do
        local b = CreateFrame("Button", nil, bar)
        b:SetHeight(tabHeight)
        local glyph = b:CreateTexture(nil, "OVERLAY")
        glyph:SetSize(12, 12)
        UI.theme.asset(glyph, "icon-" .. v[4])
        b.glyph = glyph
        local fs = b:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(tabFont or "GameFontHighlightSmall")
        fs:SetText(L(v[3]))
        fs:SetWordWrap(false)
        b.label = fs
        pill(b)
        b.view = v[1]
        b:SetScript("OnEnter", function(self)
            tabInk(self, true)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(L(v[2]), 1, 1, 1, 1, true)
                UI.tipShow(GameTooltip)
            end
        end)
        b:SetScript("OnLeave", function(self)
            tabInk(self, false)
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        b:SetScript("OnClick", function()
            UI.dealChartView = v[1]
            for _, other in ipairs(UI.insights) do
                other.paintView()
            end
        end)
        chartTabs[i] = b
    end

    -- Equal segments across the bar; the icon and name centred in each, the name dropped where it
    -- would not fit (measured on every layout: the client loads the font after the first measure).
    layoutChartTabs = function()
        local rawWidth = bar.GetWidth and bar:GetWidth()
        local width = rawWidth and tonumber(rawWidth) or 0
        if width <= 0 then
            rawWidth = chart.GetWidth and chart:GetWidth()
            width = (rawWidth and tonumber(rawWidth) or 0) + 5.75
        end
        if width <= 5.75 then
            return
        end
        local each = (width - tabGap * (#chartTabs - 1)) / #chartTabs
        for i, b in ipairs(chartTabs) do
            b:ClearAllPoints()
            b:SetWidth(each)
            b:SetPoint("TOPLEFT", bar, "TOPLEFT", (i - 1) * (each + tabGap), 0)
            local words = tonumber((b.label:GetStringWidth())) or 0
            local named = words > 0 and words + 12 + 5 + 10 <= each
            b.label:SetShown(named)
            b.glyph:ClearAllPoints()
            if named then
                local x = -(words + 5) / 2
                b.glyph:SetPoint("CENTER", b, "CENTER", x, 0)
                b.label:ClearAllPoints()
                b.label:SetPoint("LEFT", b.glyph, "RIGHT", 5, 0)
            else
                b.glyph:SetPoint("CENTER", b, "CENTER", 0, 0)
            end
        end
        local top = -(tabHeight + 4)
        if rangeTabs and rangeTabs[1] then
            for i, b in ipairs(rangeTabs) do
                b:ClearAllPoints()
                if i == 1 then
                    b:SetPoint("TOPLEFT", chart, "TOPLEFT", 0, top)
                else
                    b:SetPoint("TOPLEFT", rangeTabs[i - 1], "BOTTOMLEFT", 0, -3)
                end
            end
        end
        local plotTop = tabHeight + 4.5
        if spark then
            spark:ClearAllPoints()
            spark:SetPoint("TOPLEFT", chart, "TOPLEFT", 46, -plotTop)
            spark:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", 0, 1)
        end
        if view.insightEmpty then
            view.insightEmpty:SetPoint("TOPLEFT", chart, "TOPLEFT", 47, -plotTop)
        end
    end
    view.chartTabInk = function()
        for _, b in ipairs(chartTabs) do
            tabInk(b, false)
        end
    end
    bar:SetScript("OnShow", function()
        layoutChartTabs()
    end)
    chart:SetScript("OnSizeChanged", layoutChartTabs)

    -- A dedicated column keeps the plot's mouse area off the range buttons.
    local rangeWidth, rangeGap = 40, 6
    local RANGES = { { "hours", "24 h" }, { "week", "7 d" }, { "month", "30 d" } }
    UI.dealChartRange = UI.dealChartRange or "week"
    rangeTabs = {}
    for i, v in ipairs(RANGES) do
        local b = CreateFrame("Button", nil, chart)
        b:SetHeight(17)
        local fs = b:CreateFontString(nil, "OVERLAY")
        fs:SetPoint("CENTER", b, "CENTER", 0, 0)
        fs:SetFontObject(UI.theme.mono("ForeverFlipRangeTab", 10, UI.theme.rgb.muted) or "GameFontHighlightSmall")
        fs:SetText(UI.theme.caps(L(v[2])))
        b.label = fs
        b:SetWidth(rangeWidth)
        pill(b)
        if i == 1 then
            b:SetPoint("TOPLEFT", chart, "TOPLEFT", 0, -21)
        else
            b:SetPoint("TOPLEFT", rangeTabs[i - 1], "BOTTOMLEFT", 0, -3)
        end
        b.range = v[1]
        b:SetScript("OnClick", function()
            UI.dealChartRange = v[1]
            for _, other in ipairs(UI.insights) do
                other.paintView()
            end
        end)
        rangeTabs[#rangeTabs + 1] = b
    end

    spark = CreateFrame("Frame", nil, chart)
    local plotTop = 21.5
    spark:SetPoint("TOPLEFT", chart, "TOPLEFT", rangeWidth + rangeGap, -plotTop)
    spark:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", 0, 1)
    local function plotWidth()
        -- The scrolling pages can change their right inset after construction.
        local left = spark.GetLeft and spark:GetLeft()
        local right = left and spark.GetRight and spark:GetRight()
        return right and right - left or spark:GetWidth() or 0
    end
    local sparkGrid = {}
    for _, fraction in ipairs({ 0.33, 0.66 }) do
        local grid = UI.theme.rect(spark, "BACKGROUND", -1, UI.theme.rgb.line, 0.8)
        grid:SetHeight(1)
        sparkGrid[#sparkGrid + 1] = { texture = grid, fraction = fraction }
    end
    local function showGrid(shown)
        for _, entry in ipairs(sparkGrid) do
            entry.texture:SetShown(shown)
        end
    end
    local function layoutSparkGrid()
        local height = spark:GetHeight() or 0
        local scale = 787 / 960
        local top = UI.theme.windowTop(spark)
        local start = spark.GetTop and spark:GetTop()
        local origin = top and start and top - start
        for i, entry in ipairs(sparkGrid) do
            local grid, offset = entry.texture, -height * entry.fraction
            if origin and math.abs(height - 86 * scale) < 0.5 then
                -- Use the fractional SVG strokes in make_kit.table_rules.
                local y = (math.floor(origin / scale + 0.5) + math.floor(86 * entry.fraction)) * scale
                local center = math.floor(y + 0.5)
                local u = math.floor((y - center + 0.5) * 128) * 4
                local v = 208 + (i - 1) * 8
                grid:SetTexture(UI.theme.PATH .. "rules")
                grid:SetTexCoord((u + 1) / 1024, (u + 3) / 1024, (v + 1) / 256, (v + 6) / 256)
                grid:SetHeight(5)
                offset = origin - center + 2
            else
                local c = UI.theme.rgb.line
                grid:SetColorTexture(c[1], c[2], c[3], 0.8)
                grid:SetHeight(1)
            end
            grid:ClearAllPoints()
            grid:SetPoint("TOPLEFT", spark, "TOPLEFT", 0, offset)
            grid:SetPoint("TOPRIGHT", spark, "TOPRIGHT", 0, offset)
        end
    end

    -- The concept's curve: a smooth violet line and the area under it filled, fading
    -- to clear at the bottom. Pieces are made as the curve needs them and reused.
    local sparkLines, sparkFill = {}, {}
    local violet = UI.theme.rgb.word
    local function piece(pool, i, layer, sub, alpha)
        if not pool[i] then
            if pool == sparkLines then
                -- A soft one-unit edge keeps diagonal segments smooth at
                -- fractional UI scales. The ramp is shared by every plot.
                local stroke = spark:CreateTexture(nil, layer, nil, sub)
                stroke:SetTexture(UI.theme.PATH .. "stroke")
                -- Snapping each short segment independently leaves steps and gaps at the joins.
                if stroke.SetRoundLayoutToNearestPixel then
                    stroke:SetRoundLayoutToNearestPixel(false)
                end
                if stroke.SetSnapToPixelGrid then
                    stroke:SetSnapToPixelGrid(false)
                end
                if stroke.SetTexelSnappingBias then
                    stroke:SetTexelSnappingBias(0)
                end
                pool[i] = stroke
            else
                pool[i] = UI.theme.rect(spark, layer, sub, violet, alpha)
            end
        end
        if pool == sparkLines then
            local line = pool[i]
            if rawget(line, "strokeR") ~= violet[1] or line.strokeG ~= violet[2] or line.strokeB ~= violet[3] then
                line:SetVertexColor(violet[1], violet[2], violet[3], alpha)
                line.strokeR, line.strokeG, line.strokeB = violet[1], violet[2], violet[3]
            end
        end
        return pool[i]
    end
    local sparkDot = spark:CreateTexture(nil, "OVERLAY", nil, 2)
    sparkDot:SetTexture(UI.theme.PATH .. "dot")
    sparkDot:SetSize(6, 6)
    sparkDot:Hide()

    local insightEmpty = text(chart, "GameFontHighlightSmall")
    -- Include the chart's leading border when centring the hint between
    -- the reserved range columns, even with a fractional scroll gutter.
    insightEmpty:SetPoint("TOPLEFT", chart, "TOPLEFT", rangeWidth + rangeGap + 1, -21)
    insightEmpty:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", -rangeWidth - rangeGap, 2)
    insightEmpty:SetFontObject(UI.theme.text("ForeverFlipInsightEmpty", 11.15, UI.theme.rgb.dim))
    insightEmpty:SetJustifyH("CENTER")
    insightEmpty:SetWordWrap(true)
    insightEmpty:SetText(L("Select an item to see its prices."))
    view.insightEmpty = insightEmpty

    -- Display individual observed prices. The separate summary to the right is a
    -- forecast from the weekday model. Empty hours keep their place on the axis.
    local bars = {}
    local bestBand = UI.theme.rect(spark, "BACKGROUND", 0, UI.theme.rgb.green, 0.1)
    local summary = text(spark, "GameFontHighlightSmall")
    summary:SetFontObject(UI.theme.mono("ForeverFlipObserved", 10, UI.theme.rgb.soft))
    summary:SetPoint("TOPLEFT", spark, "TOPLEFT", 0, 0)
    summary:SetPoint("TOPRIGHT", spark, "TOPRIGHT", 0, 0)
    summary:SetJustifyH("CENTER")
    summary:SetWordWrap(false)
    local function hideBars()
        bestBand:Hide()
        summary:Hide()
        for _, b in ipairs(bars) do
            b.bar:Hide()
            b.label:Hide()
        end
        view.slots, view.extreme, view.slotCount = nil, nil, nil
    end
    hideBars()
    local function slotText(d, unit, short)
        if unit == 3600 then
            return date(short and "%H" or "%d.%m %H:00", d * unit)
        end
        return date(short and "!%d" or "!%d.%m", d * unit)
    end
    local function drawTimes(points, first, last, mode)
        hideBars()
        view.drawn = points
        local width, height = plotWidth(), spark:GetHeight() or 0
        if not first or #points == 0 or width <= 20 or height < 30 then
            return
        end
        local count, slots = last - first + 1, {}
        local lo, hi
        for _, p in ipairs(points) do
            slots[p.d] = p
            -- Of equal prices prefer the most recent observation.
            if not lo or p.v <= lo.v then
                lo = p
            end
            if not hi or p.v >= hi.v then
                hi = p
            end
        end
        local span, step = hi.v - lo.v, width / count
        local best = span > 0 and (mode == "sell" and hi or mode == "sales" and hi or lo) or nil
        view.slots, view.slotCount, view.slotStart, view.extreme = slots, count, first, best
        local stride = math.max(1, math.ceil(14 / step))
        local label = mode == "sales" and (#points == 1 and L("One sales observation") or L("Units sold"))
            or #points == 1 and L("Only one price")
            or not best and L("Same price")
            or mode == "sell" and L("Observed high")
            or L("Observed low")
        local at = (best or #points == 1) and slotText((best or hi).d, view.unit) .. "  ·  " or ""
        local value = mode == "sales" and string.format(L("%d units"), math.floor((best or hi).v + 0.5))
            or U.exactMoney((best or hi).v)
        summary:SetText(label .. "  ·  " .. at .. value)
        summary:Show()
        local ink = UI.theme.rgb
        for i = 1, count do
            local d, x = first + i - 1, (i - 0.5) * step
            local p, b = slots[d], bars[i]
            if not b then
                b = {
                    bar = UI.theme.rect(spark, "ARTWORK", 0, ink.line),
                    label = text(spark, "GameFontHighlightSmall"),
                }
                b.label:SetFontObject(UI.theme.mono("ForeverFlipTimeTick", 9, ink.muted))
                bars[i] = b
            end
            local marked = best and p == best
            local c = marked and ink.green or ink.word
            if p then
                local fraction = span > 0 and (p.v - lo.v) / span or 0.5
                local scale = mode == "sales" and p.v / hi.v or (0.18 + 0.82 * fraction)
                local h = math.max(3, (height - 28) * scale)
                b.bar:SetColorTexture(c[1], c[2], c[3], marked and 0.94 or 0.56)
                b.bar:SetSize(math.max(1, math.min(36, step * 0.76)), h)
                b.bar:SetPoint("BOTTOM", spark, "BOTTOMLEFT", x, 12)
                b.bar:Show()
            end
            if marked then
                bestBand:SetSize(step, height - 14)
                bestBand:SetPoint("BOTTOM", spark, "BOTTOMLEFT", x, 0)
                bestBand:Show()
            end
            if (i - 1) % stride == 0 then
                local tint = marked and ink.green or p and ink.soft or ink.dim
                b.label:SetTextColor(tint[1], tint[2], tint[3])
                b.label:SetText(slotText(d, view.unit, count > 7))
                b.label:SetPoint("BOTTOM", spark, "BOTTOMLEFT", x, 0)
                b.label:Show()
            end
        end
        showGrid(true)
        insightEmpty:Hide()
    end

    for k, v in pairs({
        frame = insight,
        icon = itemIcon,
        name = itemName,
        source = itemSource,
        prompt = prompt,
        price = itemPrice,
        change = itemChange,
        metrics = metricValues,
        spark = spark,
        lines = sparkLines,
        dot = sparkDot,
        empty = insightEmpty,
        captions = metricCaptions,
    }) do
        view[k] = v
    end

    -- A refresh can return a new array for the same prices. Compare the
    -- samples themselves, including edits to an existing hour or day.
    local curveState, visiblePieces = nil, 0
    local function sameCurve(points, from, to, width, height, phase, accent)
        local s = curveState
        if
            not s
            or s.width ~= width
            or s.height ~= height
            or s.phase ~= phase
            or s.first ~= from
            or s.last ~= to
            or #s ~= #points
            or s.r ~= violet[1]
            or s.g ~= violet[2]
            or s.b ~= violet[3]
            or s.fr ~= accent[1]
            or s.fg ~= accent[2]
            or s.fb ~= accent[3]
        then
            return false
        end
        for i, p in ipairs(points) do
            if p.v ~= s[i].v or p.d ~= s[i].d then
                return false
            end
        end
        return true
    end
    local function trimCurve(count)
        for i = count + 1, visiblePieces do
            sparkLines[i]:Hide()
            sparkFill[i]:Hide()
        end
        visiblePieces = count
    end

    -- `from`, `to`: the range's first and last slot. Given, each point stands at its own time, so a
    -- few hours of prices fill only their part of the 24 hours; without, the points share the width.
    local function drawSpark(points, from, to)
        points = points or {}
        view.drawn = points
        local width, height = plotWidth(), spark:GetHeight()
        if #points == 0 or not width or not height or width < 4 or height < 4 then
            curveState, view.xy = nil, nil
            trimCurve(0)
            sparkDot:Hide()
            showGrid(false)
            insightEmpty:SetShown(true)
            return
        end
        local accent = UI.theme.rgb.blue
        local origin = UI.theme.windowTop(spark)
        local bottom = origin and spark.GetBottom and spark:GetBottom()
        local baseline = bottom and origin - bottom or 0
        local phase = baseline - math.floor(baseline + 0.5)
        if sameCurve(points, from, to, width, height, phase, accent) then
            return
        end
        showGrid(true)
        local state = {
            width = width,
            height = height,
            phase = phase,
            first = from,
            last = to,
            r = violet[1],
            g = violet[2],
            b = violet[3],
            fr = accent[1],
            fg = accent[2],
            fb = accent[3],
        }
        local low, high = points[1].v, points[1].v
        for _, point in ipairs(points) do
            low, high = math.min(low, point.v), math.max(high, point.v)
        end
        -- A constant series sits on the same minimum-price baseline.
        local span = high > low and high - low or 1
        local xy = {}
        local timed = from and to and to > from
        for i, point in ipairs(points) do
            state[i] = { d = point.d, v = point.v }
            local share = timed and (point.d - from) / (to - from) or #points == 1 and 0.5 or (i - 1) / (#points - 1)
            xy[i] = {
                -- SVG plot spans the full width and reserves 6 of 80 units
                -- below its minimum and 10 above its maximum.
                x = math.max(0, math.min(1, share)) * width,
                y = height * (6 + 64 * (point.v - low) / span) / 80,
            }
        end
        -- Monotone cubic Hermite interpolation. Keep time linear across missing slots.
        -- Neighbouring stretches share a tangent and level out at real highs and lows.
        local tangent, previous = {}, nil
        for i = 1, #xy - 1 do
            local a, b = xy[i], xy[i + 1]
            local rate = b.x > a.x and (b.y - a.y) / (b.x - a.x) or 0
            if not previous then
                tangent[i] = rate
            elseif previous * rate > 0 then
                tangent[i] = 2 * previous * rate / (previous + rate)
            else
                tangent[i] = 0
            end
            previous = rate
        end
        tangent[#xy] = previous
        local curve, peak = {}, xy[#xy].y
        for i = 1, #xy - 1 do
            local a, b = xy[i], xy[i + 1]
            local dx, dy = b.x - a.x, b.y - a.y
            local start, finish = dx * tangent[i], dx * tangent[i + 1]
            local quadratic, cubic = 3 * dy - 2 * start - finish, start + finish - 2 * dy
            local steps = math.max(6, math.ceil(dx / 1.5))
            peak = math.max(peak, a.y)
            for step = 0, steps - 1 do
                local t = step / steps
                local y = a.y + t * (start + t * (quadratic + t * cubic))
                curve[#curve + 1] = { x = a.x + dx * t, y = y }
            end
        end
        curve[#curve + 1] = xy[#xy]
        -- The gradient peaks at the highest recorded price.
        local slope = 0.55 / peak
        local lowColor
        for i = 1, #curve - 1 do
            local a, b = curve[i], curve[i + 1]
            local dx, dy = b.x - a.x, b.y - a.y
            local length = math.sqrt(dx * dx + dy * dy) + 0.6
            local angle = math.atan2 and math.atan2(dy, dx) or math.atan(dy / (dx == 0 and 0.0001 or dx))
            local line = piece(sparkLines, i, "ARTWORK", 1, 1)
            -- The anchor is always CENTER. Moving that point replaces
            -- its offsets without invalidating the entire attachment.
            line:SetSize(length, 4)
            if line.SetRotation then
                line:SetRotation(angle)
            end
            line:SetPoint("CENTER", spark, "BOTTOMLEFT", (a.x + b.x) / 2, (a.y + b.y) / 2)
            if i > visiblePieces then
                line:Show()
            end
            -- The fill under this piece: a column from the bottom up to the curve, violet at the top
            -- and clear at the bottom.
            local column = piece(sparkFill, i, "BACKGROUND", 0, 0.3)
            local top = (a.y + b.y) / 2
            column:SetSize(math.max(1, dx), math.max(1, top))
            if rawget(column, "sampleX") ~= a.x then
                column:SetPoint("BOTTOMLEFT", spark, "BOTTOMLEFT", a.x, 0)
                column.sampleX = a.x
            end
            -- The SVG uses a single gradient across the whole plot. Each
            -- column samples the same ramp up to its own local height.
            local opacity = (math.floor(top - phase + 0.5) + phase - 0.5) * slope
            local shaded
            if column.SetGradient and CreateColor then
                -- A gradient multiplies its base texture in the client.
                if not rawget(column, "whiteBase") then
                    column:SetColorTexture(1, 1, 1, 1)
                end
                lowColor = lowColor or CreateColor(accent[1], accent[2], accent[3], (0.5 + phase) * slope)
                shaded = pcall(
                    column.SetGradient,
                    column,
                    "VERTICAL",
                    lowColor,
                    CreateColor(accent[1], accent[2], accent[3], opacity)
                )
            end
            column.whiteBase = shaded
            if not shaded then
                column:SetColorTexture(accent[1], accent[2], accent[3], top * slope / 2)
            end
            if i > visiblePieces then
                column:Show()
            end
        end
        trimCurve(#curve - 1)
        curveState, view.xy = state, xy
        local last = xy[#xy]
        sparkDot:ClearAllPoints()
        sparkDot:SetPoint("CENTER", spark, "BOTTOMLEFT", last.x, last.y)
        sparkDot:Show()
        insightEmpty:Hide()
    end
    view.draw = drawSpark
    view.tabs, view.ranges = chartTabs, rangeTabs

    -- The chart answers the mouse as the model's does: a line at the nearest point and, over it, when
    -- that was and what the item cost then.
    local hoverLine = UI.theme.rect(spark, "OVERLAY", 1, UI.theme.rgb.muted, 0.5)
    hoverLine:SetWidth(1)
    hoverLine:Hide()
    local tip = CreateFrame("Frame", nil, chart)
    tip:SetFrameLevel((chart:GetFrameLevel() or 1) + 5)
    tip:SetHeight(18)
    UI.theme.panel(tip, UI.theme.rgb.panel2, UI.theme.rgb.hair)
    local tipText = text(tip, "GameFontHighlightSmall")
    tipText:SetFontObject(UI.theme.numericFont())
    tipText:ClearAllPoints()
    tipText:SetPoint("CENTER", tip, "CENTER", 0, 0)
    tip:Hide()
    view.chartTip = tip
    view.chartTipText = tipText
    local function when(slot)
        local unit = view.unit or 86400
        local ago = math.floor((view.now or 0) / unit) - slot
        if unit == 3600 then
            return ago <= 0 and L("now") or string.format(L("%d h ago"), ago)
        end
        return ago <= 0 and L("today") or ago == 1 and L("1 day ago") or string.format(L("%d days ago"), ago)
    end
    local function hoverPoint(cx)
        if UI.dealChartView ~= "history" then
            local step = view.slots and plotWidth() / view.slotCount
            if not step or step <= 0 or cx < 0 or cx > plotWidth() then
                return
            end
            local index = math.min(view.slotCount - 1, math.floor(cx / step))
            local d = view.slotStart + index
            local p = view.slots[d]
            local external = view.unit == 86400 and view.h.externalDays and view.h.externalDays[d]
            local source = external and "Auctionator · " or p and p.site and L("Site") .. " · " or ""
            if UI.dealChartView == "sales" then
                source = p and p.site and L("Site") .. " · " or ""
            end
            local shown = p
                    and (UI.dealChartView == "sales" and string.format(L("%d units sold"), math.floor(p.v + 0.5)) or U.exactMoney(
                        p.v
                    ))
                or L("No observation")
            return step * (index + 0.5), source .. slotText(d, view.unit) .. " · " .. shown
        end
        local xy, points = view.xy, view.drawn
        if not xy or not points or #xy == 0 then
            return
        end
        if curveState.first and curveState.last and curveState.last > curveState.first then
            local step = curveState.width / (curveState.last - curveState.first)
            if cx < xy[1].x - step / 2 or cx > xy[#xy].x + step / 2 then
                return
            end
        end
        local best, gap = 1, math.huge
        for i, p in ipairs(xy) do
            local d = math.abs(p.x - cx)
            if d < gap then
                best, gap = i, d
            end
        end
        local external = view.h and view.h.externalDays and view.unit == 86400 and view.h.externalDays[points[best].d]
        local source = external and "Auctionator · " or points[best].site and L("Site") .. " · " or ""
        local shown = UI.dealChartView == "sales"
                and string.format(L("%d units sold"), math.floor(points[best].v + 0.5))
            or U.money(points[best].v)
        if UI.dealChartView == "sales" then
            source = ""
        end
        return xy[best].x, source .. when(points[best].d) .. " · " .. shown
    end
    local lastX, lastDetail, lastWidth
    local function hideTip()
        if not lastX then
            return
        end
        lastX, lastDetail, lastWidth = nil, nil, nil
        hoverLine:Hide()
        tip:Hide()
    end
    local function hover()
        if not GetCursorPosition then
            return
        end
        local scale = spark:GetEffectiveScale() or 1
        local px, detail = hoverPoint(GetCursorPosition() / scale - (spark:GetLeft() or 0))
        if not px then
            return hideTip()
        end
        local width = plotWidth()
        if px == lastX and detail == lastDetail and width == lastWidth then
            return
        end
        lastX, lastDetail, lastWidth = px, detail, width
        hoverLine:ClearAllPoints()
        hoverLine:SetPoint("TOP", spark, "TOPLEFT", px, 0)
        hoverLine:SetPoint("BOTTOM", spark, "BOTTOMLEFT", px, 0)
        hoverLine:Show()
        tipText:SetText(detail)
        local w = (tonumber((tipText:GetStringWidth())) or 80) + 18
        tip:SetWidth(w)
        local x = math.max(0, math.min(width - w, px - w / 2))
        tip:ClearAllPoints()
        tip:SetPoint("BOTTOMLEFT", spark, "TOPLEFT", x, 4.92)
        tip:Show()
    end
    if spark.EnableMouse then
        spark:EnableMouse(true)
    end
    spark:SetScript("OnEnter", function(self)
        self:SetScript("OnUpdate", hover)
        hover()
    end)
    spark:SetScript("OnLeave", function(self)
        self:SetScript("OnUpdate", nil)
        hideTip()
    end)
    -- The history of the chosen range (Market.rangePrices); the 14 days of the facts stay as they are.
    function view.rangePoints()
        if not view.h then
            view.unit = 86400
            return view.points or {}
        end
        local points, unit, from, to
        if UI.dealChartView == "sales" then
            -- A display-only history can be made from Auctionator lows. Prefer the original
            -- history for demand, but fall back to the display table when a page supplied only
            -- one of them. This keeps the Sales tab populated on every insight card that has the
            -- same item's scan data.
            local sources = {}
            if view.salesHistory then
                sources[#sources + 1] = view.salesHistory
            end
            if view.h ~= view.salesHistory then
                sources[#sources + 1] = view.h
            end
            for i, source in ipairs(sources) do
                points, unit, from, to = F.Market.salesPoints(source, view.now or 0, UI.dealChartRange)
                if #points > 0 or i == #sources then
                    break
                end
            end
        else
            points, unit, from, to = F.Market.rangePrices(view.h, view.now or 0, UI.dealChartRange, view.site)
        end
        view.unit = unit
        return points, from, to
    end
    -- Shows the chart of the open tab: the curve of the days, or the actual hourly/daily prices.
    function view.paintView()
        local mode = UI.dealChartView or "history"
        UI.theme.cardRules(insight, insight)
        UI.theme.cardRules(card, card)
        if view.actions then
            UI.theme.cardRules(view.actions, view.actions, false, 58)
        end
        -- The fact of the open view in violet, as the model's .stat.on.
        for i, caption in ipairs(metricCaptions) do
            local on = METRIC_VIEWS[i] == mode
            local c = on and UI.theme.rgb.word or UI.theme.rgb.soft
            caption:SetTextColor(c[1], c[2], c[3])
            local glyph = on and UI.theme.rgb.word or UI.theme.rgb.muted
            metricGlyphs[i]:SetVertexColor(glyph[1], glyph[2], glyph[3])
            if metricRules[i] then
                UI.theme.panelRule(metricRules[i], card, 6 + (i - 1) * row, 12, -12)
            end
        end
        for _, b in ipairs(chartTabs) do
            tabInk(b, false)
            b.line:SetShown(b.view == mode)
        end
        layoutChartTabs()
        hideTip()
        layoutSparkGrid()
        for _, b in ipairs(rangeTabs) do
            local on = b.range == UI.dealChartRange
            local c = on and UI.theme.rgb.word or UI.theme.rgb.dim
            b.label:SetTextColor(c[1], c[2], c[3])
            b.line:SetShown(on)
        end
        local points, from, to = view.rangePoints()
        if mode == "history" then
            hideBars()
            drawSpark(points, from, to)
        else
            drawSpark({})
            drawTimes(points, from, to, mode)
        end
        local source = view.baseSource
        view.coverage = nil
        if from and to then
            local label = view.unit == 3600 and L("%d/%d h") or L("%d/%d days")
            view.coverage = string.format(label, #points, to - from + 1)
            if mode == "sales" and #points > 0 then
                local own, site
                for _, point in ipairs(points) do
                    own, site = own or not point.site, site or point.site
                end
                source = (site and (own and L("FF + Site") or L("Site")) or "FF") .. " · " .. view.coverage
            elseif view.siteLabel then
                source = view.siteLabel .. " · " .. view.coverage
            end
        end
        if #points == 0 then
            view.empty:SetText(
                mode == "sales"
                        and view.h
                        and view.unit == 3600
                        and L("No hourly sales yet: they come with the site's hourly updates.")
                    -- Est./day can come from listings that went away or the site's estimate,
                    -- not from counted sales: say so, or the empty chart reads as a bug.
                    or mode == "sales" and view.h and type(view.estimate) == "number" and string.format(
                        L("No recorded sales in this range. Est./day %s is an estimate, not counted sales."),
                        string.format("~%.1f", view.estimate)
                    )
                    or mode == "sales" and view.h and L("No recorded sales in this range.")
                    or view.emptyText
                    or view.site and view.unit == 3600 and L("No hourly prices in the last 24 hours.")
                    or view.h and L("No prices in this range yet.")
                    or L("Select an item to see its prices.")
            )
        end
        if source and source ~= view.source:GetText() then
            view.source:SetText(source)
        end
    end
    layoutSparkGrid()
    spark:SetScript("OnSizeChanged", function()
        layoutSparkGrid()
        if (UI.dealChartView or "history") == "history" then
            drawSpark(view.rangePoints())
        else
            local points, from, to = view.rangePoints()
            drawTimes(points, from, to, UI.dealChartView)
        end
    end)

    layoutChartTabs()
    UI.insights[#UI.insights + 1] = view
    return view
end

-- The main action shares the Deals footer's footprint. Wider translations
-- and enabled actions use the normal resizable button surface.
function UI.strategyAction(bar, label, onClick)
    local action = button(bar, label, 156, onClick)
    if UI.theme and UI.theme.toolbarButton then
        UI.theme.toolbarButton(action, 804, 156, 0, "btn-blue-off", 428, UI.PAGE_ROW)
    end
    return action
end

function UI.strategyHint(page, insight, label)
    local hint = label or text(page, "GameFontHighlightSmall")
    hint:ClearAllPoints()
    hint:SetPoint("BOTTOMLEFT", insight.frame, "TOPLEFT", 5, 10)
    hint:SetPoint("BOTTOMRIGHT", insight.frame, "TOPRIGHT", UI.STAT_CARD + (label and -25 or 5), 10)
    hint:SetFontObject(UI.theme.text("ForeverFlipStrategyHint", 11, UI.theme.rgb.muted))
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    if not label then
        UI.hoverOnly(hint)
    end
    return hint
end

-- `value` (copper) and `price` (its text alone) order and label the row in the hover (UI.scrollText).
function UI.materialLine(lines, line, id, label, action, each, cost, qty, value, price)
    local n = #lines + 1
    lines[n] = line
    lines.materials = lines.materials or {}
    lines.materials[n] = {
        id = id,
        qty = qty,
        label = label,
        action = action or "",
        each = each or "",
        cost = cost or "",
        value = value,
        price = price,
    }
end

local function materialRows(detail, box, spacing)
    local body = UI.theme.text("ForeverFlipMaterial", 11.5, UI.theme.rgb.white)
    local note = UI.theme.text("ForeverFlipMaterialNote", 11, UI.theme.rgb.soft)
    local function materialTip(b)
        if GameTooltip and rawget(b, "material") then
            GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
            GameTooltip:SetText(U.itemInfo(b.material.id) or ("#" .. b.material.id), 1, 1, 1)
            GameTooltip:AddLine(
                L("Click to open the shopping list for this material. Right-click for price history."),
                1,
                0.82,
                0,
                true
            )
            UI.tipShow(GameTooltip)
        end
    end
    local function materialClick(b, mouse)
        local row = rawget(b, "material")
        if row then
            local key = F.AH.keyFor(row.id)
            if key then
                if mouse == "RightButton" then
                    UI.showHistory(key)
                else
                    UI.shopLink(key, nil, row.qty)
                end
            end
        end
    end
    local function column(font, align)
        local fs = detail:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(font)
        fs:SetWordWrap(false)
        fs:SetJustifyH(align)
        return fs
    end
    local cells = {}
    for i, line in ipairs(box.rowTexts) do
        line:SetFontObject(body)
        local cell = {}
        cell.bg = UI.theme.rect(detail, "BACKGROUND", 2, UI.theme.rgb.white, 0.035)
        cell.bg:SetPoint("TOPLEFT", line, "TOPLEFT", -4, 3)
        cell.bg:SetPoint("TOPRIGHT", line, "TOPRIGHT", 4, 3)
        cell.bg:SetHeight(spacing)
        local b = CreateFrame("Button", nil, detail)
        cell.target = b
        b:SetAllPoints(cell.bg)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", materialClick)
        b:SetScript("OnEnter", materialTip)
        b:SetScript("OnLeave", function()
            if GameTooltip and GameTooltip:IsOwned(b) then
                GameTooltip:Hide()
            end
        end)
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel", detail:GetScript("OnMouseWheel"))
        b:Hide()
        cell.icon = detail:CreateTexture(nil, "ARTWORK")
        cell.icon:SetPoint("TOPLEFT", line, "TOPLEFT", 2, 1)
        cell.icon:SetSize(16, 16)
        cell.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        cell.name = column(body, "LEFT")
        cell.name:SetPoint("TOPLEFT", line, "TOPLEFT", 25, 0)
        cell.action = column(note, "LEFT")
        cell.each = column(body, "RIGHT")
        cell.cost = column(body, "RIGHT")
        cell.cost:SetPoint("TOPRIGHT", line, "TOPRIGHT", -5, 0)
        cells[i] = cell
    end
    box.cells = cells
    function box.wrapRows(lines, wrap, width)
        local out, columns = {}, {}
        box.columns, box.materials = columns, {}
        local first = cells[1]
        local w = width or 874
        local costWidth = math.floor(w * 0.18)
        local eachWidth = math.floor(w * 0.2)
        local actionX = math.floor(w * 0.34)
        for i, line in ipairs(lines) do
            local row = lines.materials and lines.materials[i]
            if
                row
                and row.label
                and UI.textWidth(first.name, row.label) <= actionX - 36
                and UI.textWidth(first.action, row.action) <= w - costWidth - eachWidth - actionX - 12
                and UI.textWidth(first.each, row.each) <= eachWidth - 12
                and UI.textWidth(first.cost, row.cost) <= costWidth - 12
            then
                row.actionX, row.costWidth = actionX, costWidth
                out[#out + 1] = line
                columns[#out] = row
                box.materials[#out] = row
            else
                for _, part in ipairs(wrap(line, width)) do
                    out[#out + 1] = part
                    box.materials[#out] = row
                end
            end
        end
        return out
    end
    function box.formatRow(i, _, index)
        local row, c = box.columns[index], cells[i]
        local target, material = c.target, box.materials[index]
        local previous = rawget(target, "material")
        local changed = (previous and previous.id) ~= (material and material.id)
        target.material = material
        target:SetShown(material ~= nil)
        if changed and GameTooltip and GameTooltip:IsOwned(target) then
            if material then
                materialTip(target)
            else
                GameTooltip:Hide()
            end
        end
        c.bg:SetShown(row ~= nil and index % 2 == 0)
        c.icon:SetShown(row ~= nil)
        c.name:SetShown(row ~= nil)
        c.action:SetShown(row ~= nil)
        c.each:SetShown(row ~= nil)
        c.cost:SetShown(row ~= nil)
        if not row then
            return
        end
        local anchor = box.rowTexts[i]
        c.icon:SetTexture(icon(row.id))
        c.name:SetText(row.label)
        c.action:SetPoint("TOPLEFT", anchor, "TOPLEFT", row.actionX, 0)
        c.action:SetText(row.action)
        c.each:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", -row.costWidth - 5, 0)
        c.each:SetText(row.each)
        c.cost:SetText(row.cost)
        return ""
    end
end

function UI.strategyDetail(p, rows, spacing)
    local detail = CreateFrame("Frame", nil, p)
    local materials = not rows
    rows, spacing = rows or 4, spacing or 20
    detail.layoutHeight = 40 + rows * spacing
    detail:SetHeight(detail.layoutHeight)
    UI.theme.panel(detail, UI.theme.rgb.panel, UI.theme.rgb.line)
    local tint = UI.theme.rect(detail, "BACKGROUND", 2, UI.theme.rgb.blue, 0.055)
    tint:SetPoint("TOPLEFT", detail, "TOPLEFT", 1, -1)
    tint:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -1, -1)
    tint:SetHeight(29)
    local rule = UI.theme.rect(detail, "ARTWORK", 0, UI.theme.rgb.hair)
    rule:SetPoint("TOPLEFT", detail, "TOPLEFT", 1, -30)
    rule:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -1, -30)
    rule:SetHeight(1)
    detail.metrics = S.text(detail, "GameFontHighlightSmall")
    detail.metrics:SetFontObject(UI.theme.text("ForeverFlipDetailMetrics", 11.5, UI.theme.rgb.white))
    detail.metrics:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -14, -8)
    detail.metrics:SetJustifyH("RIGHT")
    detail.metrics:SetWordWrap(false)
    detail.title = S.text(detail, "GameFontHighlight")
    detail.title:SetFontObject(UI.theme.strong("ForeverFlipDetailTitle", 12.5, UI.theme.rgb.white))
    detail.title:SetPoint("TOPRIGHT", detail.metrics, "TOPLEFT", -14, 1)
    detail.title:SetWordWrap(false)
    local item = detail:CreateTexture(nil, "ARTWORK")
    item:SetPoint("TOPLEFT", detail, "TOPLEFT", 12, -5)
    item:SetSize(20, 20)
    item:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    detail.icon, detail.tint, detail.rule = item, tint, rule
    local title = CreateFrame("Button", nil, detail)
    title:SetAllPoints(tint)
    title:RegisterForClicks("RightButtonUp")
    title:SetScript("OnClick", F.historyClick)
    function detail.setIcon(id)
        title.historyID = id
        title:SetShown(id ~= nil)
        detail.title:SetPoint("TOPLEFT", detail, "TOPLEFT", id and 40 or 12, -7)
        item:SetShown(id ~= nil)
        if id then
            item:SetTexture(icon(id))
        end
    end
    detail.setIcon(nil)
    detail.lines = UI.scrollText(detail, rows, 37, 0, rows * spacing - 2, spacing, 14)
    if materials then
        materialRows(detail, detail.lines, spacing)
    end
    return detail
end

function UI.strategyLayout(page, insight, lists, bar, above)
    local chart = insight.frame
    local panel = UI.theme.box(bar, "BACKGROUND", -7, "panel", bar, nil, 7)
    local hint = UI.strategyHint(page, insight)
    local expanded, previous
    return function(details)
        local selected = details and true or false
        local full = selected and not above
        if not selected then
            local message = bar.text:GetText() or ""
            if previous ~= message then
                previous = message
                hint:SetText(message)
                UI.tip(hint, nil, message, "ANCHOR_TOP")
            end
        end
        if selected == expanded then
            return
        end
        expanded = selected
        local bottom = full and 120 or UI.PAGE_FOOT + UI.PAGE_GAP
        chart:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, bottom)
        chart:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -UI.STAT_CARD - 10, bottom)
        local gap = selected and 10 or UI.DEAL_HINT + 5
        if above then
            above:SetShown(selected)
            if selected then
                above:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, bottom + UI.DEAL_DETAIL + gap)
                above:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, bottom + UI.DEAL_DETAIL + gap)
                gap = gap + above.layoutHeight + 8
            end
        end
        for _, list in ipairs(lists) do
            list.hintGap = selected and 0 or 6
            list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, bottom + UI.DEAL_DETAIL + gap)
        end
        local pad = full and 0 or 7
        bar:SetHeight(full and 116 or UI.PAGE_ROW)
        bar:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", pad, pad)
        bar:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -pad, pad)
        for _, rule in ipairs(bar.rules) do
            rule:SetShown(full)
        end
        panel:show(not full)
        UI.theme.cardRules(bar, not full and panel.m, false, 58)
        hint:SetShown(not selected)
        bar.text:SetShown(full)
    end
end

-- Keep the same sorted order for keyboard and mouse selection.
function UI.dealKey(key)
    if UI.section ~= "deals" or UI.capturing or (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()) then
        return false
    end
    if key == "DOWN" or key == "UP" then
        local list = UI.dealSorted or {}
        if #list == 0 then
            return false
        end
        local index = key == "DOWN" and 0 or #list + 1
        for i, d in ipairs(list) do
            if d.key == UI.selected then
                index = i
                break
            end
        end
        index = math.max(1, math.min(#list, index + (key == "DOWN" and 1 or -1)))
        local view = UI.dealView()
        view.offset = math.max(index - view.size, math.min(view.offset or 0, index - 1))
        UI.selectDeal(list[index].key, true)
    elseif key == "ESCAPE" and F.Trade.op and (F.Trade.op.state == "quote" or F.Trade.op.state == "quoted") then
        F.Trade.cancel()
        UI.refresh()
    elseif key == "ENTER" and UI.selected and UI.buyButton:IsEnabled() then
        UI.buyDeal(UI.selected)
    elseif key == "DELETE" and UI.selected then
        UI.ignoreButton:Click()
    else
        return false
    end
    return true
end

-- Wheel/drag can reuse the displayed order until an event or clock tick.
-- Keep the full refresh for pending trades and custom price checks.
local function scrollDeals(view)
    if
        F.Engine.dirty
        or F.Engine.urgent
        or F.Trade.op
        or UI.dealCheck
        or UI.section ~= "deals"
        or view ~= UI.dealView()
        or not UI.dealSorted
        or view.sortedAt ~= F.Engine.clock()
        or view.sourceCount ~= #F.Deals.list
        or view.total ~= #F.Deals.list
        or UI.dealPage
        or UI.revealDeal
    then
        return false
    end
    UI.refreshDeals(view)
    return true
end

-- The four figures over a deal list (Deals and My bids), filled by the page's refresh.
local function dealKpis(p)
    local bar = UI.theme.kpis(p, {
        { "list", L("Deals"), "blue" },
        { "wallet", L("All: cost"), "info" },
        { "trending-up", L("Profit"), "green" },
        { "target", L("Expected"), "amber" },
    }, UI.KPI_HEIGHT)
    bar:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    return bar
end

local function costAndProfit(tiles, cost, profit, vendor)
    local purse = GetMoney and GetMoney() or 0
    local share = cost > 0 and purse > 0 and string.format(L("%d%% of your gold"), math.floor(cost / purse * 100 + 0.5))
    local roi = cost > 0 and string.format(L("return %d%%"), math.floor(profit / cost * 100 + 0.5))
    tiles[2]:set(U.tileMoney(cost), nil, share or L("purchase cost"))
    tiles[3]:set(U.tileMoney(profit), nil, roi or L(vendor and "based on vendor prices" or "after fees"))
end

function UI.createDeals(p)
    if p.EnableKeyboard and p.SetPropagateKeyboardInput then
        p:EnableKeyboard(true)
        p:SetPropagateKeyboardInput(true)
        p:SetScript("OnKeyDown", function(self, key)
            if InCombatLockdown and InCombatLockdown() then
                return
            end
            self:SetPropagateKeyboardInput(not UI.dealKey(key))
        end)
    end
    UI.filter, UI.dealPage = "all", 1
    UI.dealSort, UI.dealDescending = 5, true
    -- The page's figures in four tiles over the table, as on the site (refreshDeals fills them).
    local top = 0
    if UI.theme and UI.theme.kpis then
        UI.kpis = dealKpis(p)
        UI.kpis.tiles[4]:EnableMouse(true)
        top = UI.KPI_HEIGHT + 10
    end
    local list = CreateFrame("Frame", nil, p)
    list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -top)
    list.hintGap = 6
    list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, UI.DEAL_ACTIONS + 9 + UI.DEAL_DETAIL + UI.DEAL_HINT + 5)
    if UI.theme then
        UI.theme.panel(list, UI.theme.rgb.panel, UI.theme.rgb.line)
    end
    -- The columns every deal shares. A vendor deal is sure money and is read on its own figures:
    -- Qty and Cost are the whole offer on the shelf (an offer too dear to buy is still shown), Buy
    -- at and Sells at are prices of one unit, and Profit is what the deal brings once it is sold.
    local DEAL_COLUMNS = {
        { "Name" },
        -- Computed th widths at the reference size. The last column also
        -- reserves space for the mouse-wheel and drag controls.
        { "Qty", 68.82 },
        { "Avg each", 98.91 },
        { "Sells at", 109.52 },
        { "Profit", 98.91 },
        { "Est./day", 109.52 },
        { "Sure", 111.23 },
        { "Status", 94.1, "LEFT", inset = 16 }, -- the green dot and "from scan"
    }
    -- To vendor: the same figures without the resale ones (a vendor deal has no Est./day and no
    -- Sure, it is paid at once) and with Cost, the money the whole lot asks for.
    local VENDOR_COLUMNS = {
        { "Name" },
        { "Qty", 79.4 },
        { "Avg each", 114.2 },
        { "Sells at", 126.4 },
        { "Cost", 114.2 },
        { "Profit/unit", 114.2 },
        { "Status", 110.5, "LEFT", inset = 16 }, -- the green dot and "from scan"
    }
    -- A column click sorts by that column, a second click on the same one reverses it. Names start A
    -- to Z; the figures that mean "the bigger the better" start with the largest (Profit, Est./day
    -- and Sure on the general page; Cost and Profit on the vendor page). Status starts with the
    -- actionable deals (its own order, see sortValue). The two layouts number their columns
    -- differently (the vendor page has Cost where the other has Est./day and Sure), so the filter is
    -- remembered with the index.
    local BIG_FIRST = { all = { 5, 6, 7 }, vendor = { 5, 6 } }
    local function onSort(index)
        if UI.dealSort == index and UI.dealSortView == UI.filter then
            UI.dealDescending = not UI.dealDescending
        else
            UI.dealSort, UI.dealSortView = index, UI.filter
            UI.dealDescending = false
            for _, column in ipairs(BIG_FIRST[UI.filter] or BIG_FIRST.all) do
                if index == column then
                    UI.dealDescending = true
                end
            end
        end
        UI.dealPage = 1
        UI.refresh()
    end
    UI.dealTables = {}
    local function pick(row, key)
        UI.selectDeal(key or row.key, true)
    end
    UI.dealTable = table_(list, DEAL_COLUMNS, DEAL_ROWS, pick, onSort, DEAL_SIZE)
    UI.dealTables.all = UI.dealTable
    UI.addSureBars(UI.dealTable, 6, 1.35)
    local function styleDealColumns(t, column)
        local font = UI.theme.text("ForeverFlipDealStatus", 11, UI.theme.rgb.white)
        for _, row in ipairs(t.rows) do
            -- The coloured gain uses inline money. The neutral price
            -- columns have their own coin bearing in the numeric font.
            for i = 2, column == 7 and 4 or 5 do
                local price = row.cols[i]
                price.columnLift = i == 5 and -0.35 or 1
                price:SetPoint("RIGHT", row, "RIGHT", price.ffRight, price.columnLift)
            end
            local cell = row.cols[column]
            cell:SetFontObject(font)
            cell.columnLift = 0
            cell:SetPoint("RIGHT", row, "RIGHT", cell.ffRight, 0)
        end
    end
    styleDealColumns(UI.dealTable, 7)
    UI.vendorTable = table_(list, VENDOR_COLUMNS, DEAL_ROWS, pick, onSort, DEAL_SIZE)
    UI.dealTables.vendor = UI.vendorTable
    UI.dealTable.redraw, UI.vendorTable.redraw = scrollDeals, scrollDeals
    styleDealColumns(UI.vendorTable, 6)
    -- Which table is on screen for the chosen filter.
    function UI.dealView()
        return UI.filter == "vendor" and UI.vendorTable or UI.dealTable
    end
    -- All, Resale and Market reset share the same columns and hit targets.
    function UI.showDealTable()
        for _, t in pairs(UI.dealTables) do
            t.show(t == UI.dealView())
        end
    end
    UI.showDealTable()
    -- Header tooltips: what Sells at and Est./day are made of. `values` (optional) gives the numbers
    -- of a body written as a format, read when the tooltip opens (the cut depends on the house).
    local function headerTip(header, title, body, values)
        header:SetScript("OnEnter", function(self)
            if GameTooltip then
                local shown = values and string.format(L(body), values()) or L(body)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(L(title) .. "\n\n" .. shown, 1, 1, 1, 1, true)
                UI.tipShow(GameTooltip)
            end
        end)
        header:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end
    headerTip(
        UI.dealTable.headers[4],
        "Sells at",
        "The price to sell one unit at: list it at this price on the auction house (a vendor deal: what a merchant pays for one). For a resale it is just below the next other seller, at most the usual price and at most what a quarter of the sales seen reached; only as many units as sell in a day at that price are bought. Profit counts the %d%% cut and the deposits. * means no sales were seen yet: the price is only the asking price (vendor deal: the price less the safety margin).",
        function()
            return UI.pct(F.Market.CUT)
        end
    )
    headerTip(
        UI.dealTable.headers[3],
        "Avg each",
        "Average price per unit across all lots. ~ marks a rounded average. The total uses exact prices. Confirm shows the final auction house quote."
    )
    UI.vendorTable.headers[3]:SetScript("OnEnter", UI.dealTable.headers[3]:GetScript("OnEnter"))
    UI.vendorTable.headers[3]:SetScript("OnLeave", UI.dealTable.headers[3]:GetScript("OnLeave"))
    headerTip(
        UI.dealTable.headers[5],
        "Profit",
        "What the deal earns once every unit sells at its Sells at price, after the cut and with the deposits counted as lost (a post that sells gets its deposit back, so the line under the table also shows that figure). Sorting by it puts the largest profit first; to weigh it by the chance of a sale, sort by Sure. The line under the table adds the expected sum."
    )
    headerTip(
        UI.dealTable.headers[6],
        "Est./day",
        "Est./day measures demand in units per day near the selling price. Sure shows the probability of selling.\n\nLocal estimates track purchases at 85% of the price or higher across full scans. A partial purchase carries more weight than a whole lot disappearing. Short samples are smoothed.\n\nSite estimates use half the drop in listed units over at least two hours. Expired/cancelled lots can also reduce supply. FF + Site combines this estimate with limited local observations.\n\nOrange marks uncertain estimates and grey marks data over 3 hours old. Zero means no measured purchases and a dash means unknown."
    )
    headerTip(
        UI.dealTable.headers[7],
        "Sure",
        "How sure the deal is to pay back at its Sells at price: the chance that real buyers take a lot listed at that price within 2 days. It depends on the price alone, not on how many you buy or hold.\n\nFrom the sales seen at 95% of the price or more. Few sales give a low number even when they came fast (four sales in one hour are no promise). A whole lot that vanished counts half (often another reseller, not a buyer); shelves cleared in one go, a rival who undercuts often, stock of the item that did not sell and old sales data lower it. A price war can lower Sure further when repeated undercuts outpace buying.\n\nGreen 70% and more, yellow 40%, red below. Vendor deals: 100% (a merchant pays at once)."
    )
    -- The vendor page has its own headers (Cost in place of Est./day and Sure).
    headerTip(
        UI.vendorTable.headers[5],
        "Cost",
        "The exact total for the whole offer. Avg each can be rounded. If your wallet only covers part of it, the purchase bar shows how many units you can buy and their total."
    )
    headerTip(
        UI.vendorTable.headers[6],
        "Profit/unit",
        "Vendor payout per unit minus the average cost per unit. There is no auction house fee or deposit."
    )
    -- The deals scroll like every table (the scrollbar on the right); the line below counts them.
    UI.pageText = text(p, "GameFontHighlightSmall")
    UI.pageText:SetPoint("TOPRIGHT", list, "BOTTOMRIGHT", -8, -8)
    UI.pageText:SetJustifyH("RIGHT")
    if UI.pageText.SetWordWrap then
        UI.pageText:SetWordWrap(false)
    end
    -- Over the line, for the whole of it on hover once UI.fitPageText has cut it.
    UI.pageHover = CreateFrame("Frame", nil, p)
    UI.pageHover:SetAllPoints(UI.pageText)
    UI.pageHover:EnableMouse(true)
    UI.pageHover:SetScript("OnEnter", function(self)
        if GameTooltip and UI.pageCut then
            GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
            GameTooltip:SetText(UI.pageCut, 1, 1, 1, 1, true)
            UI.tipShow(GameTooltip)
        end
    end)
    UI.pageHover:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    UI.dealInsight = UI.buildInsight(p, UI.DEAL_ACTIONS + 9)

    local bar = UI.dealActionBar(p, UI.dealInsight)
    -- The hint line between the table and the detail, as in the model ("Select a deal..."); a
    -- selected deal's details scroll in it, so every line remains reachable.
    local hint = CreateFrame("Frame", nil, p)
    hint:SetPoint("TOPLEFT", list, "BOTTOMLEFT", -3, -2)
    hint:SetPoint("TOPRIGHT", list, "BOTTOMRIGHT", 0, -2)
    hint:SetHeight(UI.DEAL_HINT)
    UI.dealHint = hint
    UI.dealBox = UI.scrollText(hint, 1, 1, 0, UI.DEAL_HINT - 2)
    UI.dealText = UI.dealBox.text
    UI.strategyHint(p, UI.dealInsight, UI.dealBox.rowTexts[1])
    -- The concept's footer: Ignore item at the left; Check price, Cancel and Buy at the right, as wide
    -- as one another, Buy set off from its neighbours. Buy grows only while its caption is longer (the
    -- price it shows before a commodity is confirmed).
    UI.cancelButton = button(bar, "Cancel", 106, function()
        F.Trade.cancel()
    end)
    -- One button buys: gear and items in one click; a commodity in two, as the game wants (the
    -- first click asks the price of the whole quantity, the same button then shows "Confirm" and the
    -- total, and the second click buys). UI.confirmButton stays for older key bindings, hidden.
    local function buyClick()
        if not UI.common.reviewClick() then
            UI.buyDeal(UI.selected)
        end
    end
    UI.confirmButton = button(bar, "Confirm purchase", 150, function()
        if F.Trade.matchesQuote(UI.selected) then
            F.Trade.confirm()
        end
    end)
    UI.confirmButton:Hide()
    UI.buyButton = button(bar, "Buy", 112, buyClick)
    UI.buyButton:SetMotionScriptsWhileDisabled(true)
    UI.buyButton:SetScript("OnEnter", function()
        UI.buyHoverKey = UI.selected
        if UI.selected then
            F.Trade.prepareBuy(UI.selected)
        end
        F.Engine.changed()
        UI.refresh()
    end)
    local function leaveBuy()
        UI.buyHoverKey = nil
        F.Engine.changed()
    end
    UI.buyButton:SetScript("OnLeave", leaveBuy)
    UI.buyButton:SetScript("OnHide", leaveBuy)
    -- Keep the purchase button on the right, with a separator before it.
    UI.buyButton:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -7, 7)
    if UI.theme then
        local vsep = UI.theme.rect(bar, "ARTWORK", 0, UI.theme.rgb.line)
        vsep:SetSize(1, 23)
        vsep:SetPoint("LEFT", UI.cancelButton, "RIGHT", 8, 0)
    end
    UI.checkButton = button(bar, "Check price", 112, function()
        if UI.selected then
            F.Trade.checkSelection(UI.selected)
            F.Engine.changed()
            UI.refresh()
        end
    end)
    UI.ignoreButton = button(bar, "Ignore item", 107, function()
        local d = UI.selected and (F.Deals.forPurchase(UI.selected) or F.Deals.review(UI.selected, UI.filter))
        if d then
            F.Shopping.block(d.key, U.linkName(d.link) or d.key)
            dropSelection()
            UI.refresh()
        end
    end)
    UI.ignoreButton:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 7)
    UI.ignoreSeller = button(bar, "Ignore seller", 154, function()
        local d = UI.selected and (F.Deals.forPurchase(UI.selected) or F.Deals.review(UI.selected, UI.filter))
        if d then
            UI.showSellers(F.Sellers.details(d))
        end
    end)
    UI.ignoreSeller:SetHeight(33)
    UI.ignoreSeller:SetPoint("LEFT", UI.ignoreButton, "RIGHT", 8, 0)
    UI.fastCheck = button(bar, "Fast check", 112, function()
        if not F.Deals.stoppingWork() and not F.Scan.blocking() and not F.Trade.busy() and not F.Trade.run then
            UI.checkStatuses(true)
        end
    end)
    UI.fastCheck:SetHeight(33)
    UI.fastCheck:SetPoint("LEFT", UI.ignoreSeller, "RIGHT", 12, 0)
    UI.tip(
        UI.fastCheck,
        "Fast check",
        "Checks prices across this list, then verifies the top 10 offers and uncertain results. Select any other item to verify its listings before buying.",
        "ANCHOR_TOP"
    )
    UI.fastCheck:Hide()
    UI.approveVendor = button(bar, "Approve once", 148, function()
        if UI.selected and UI.filter == "vendor" then
            F.Deals.approveVendorReview(UI.selected)
            UI.refresh()
        end
    end)
    UI.approveVendor:SetHeight(33)
    -- Vendor reviews use the primary action slot on the right.  Keeping the
    -- approval beside the secondary controls left a disabled "Review only"
    -- button in the slot players naturally click.
    UI.approveVendor:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -7, 7)
    UI.tip(
        UI.approveVendor,
        "Approve once",
        "Recheck this offer and allow one purchase below your profit limits. A higher price or a different quantity requires another review. Buying still needs a separate click.",
        "ANCHOR_TOP"
    )
    UI.approveVendor:Hide()
    for _, b in ipairs({ UI.ignoreButton, UI.checkButton, UI.cancelButton, UI.buyButton }) do
        b:SetHeight(33)
    end
    UI.ignoreButton:SetWidth(88)
    UI.buyButton:SetWidth(156)
    -- To vendor: every deal bought click after click (F.Trade.runClick). Each click buys one lot
    -- (a commodity: one click asks the price, the next confirms); the next is checked meanwhile.
    UI.runButton = button(bar, "Buy first", 170, function()
        F.Engine.input()
        if F.Trade.confirmTooSoon() then
            return
        end
        local ok, why = F.Trade.runClick()
        if not ok and why and why ~= "run_checking" then
            F.Engine.notify(why)
        end
        UI.refresh()
    end)
    -- As the model: Buy first takes Buy's place in the footer while no lot is selected or a run is
    -- going (UI.refreshRun), and Stop sits before Check price. Above the footer it covered the chart's
    -- facts card.
    UI.runButton:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -7, 7)
    UI.runStop = button(bar, "Stop", 70, function()
        F.Trade.runStop()
        UI.refresh()
    end)
    UI.runStop:SetPoint("RIGHT", UI.checkButton, "LEFT", -9, 0)
    UI.runButton:SetSize(118, 33)
    UI.runStop:SetSize(62, 33)
    local price = CreateFrame("Frame", nil, bar)
    UI.dealPrice = price
    price:SetPoint("LEFT", UI.ignoreSeller, "RIGHT", 6, 0)
    price:SetHeight(36)
    price.each, price.total = text(price), text(price)
    for i, label in ipairs({ price.each, price.total }) do
        label:SetPoint("TOPLEFT", price, "TOPLEFT", 0, (1 - i) * 18)
        label:SetPoint("TOPRIGHT", price, "TOPRIGHT", 0, (1 - i) * 18)
        label:SetHeight(18)
        label:SetWordWrap(false)
        label:SetJustifyH("CENTER")
        if UI.theme then
            label:SetFontObject(
                UI.theme.text(
                    "ForeverFlipOrder" .. i,
                    i == 1 and 11.25 or 12,
                    i == 1 and UI.theme.rgb.soft or UI.theme.rgb.white
                )
            )
        end
    end
    price:EnableMouse(true)
    price:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.detail, 1, 1, 1, 1, true)
            UI.tipShow(GameTooltip)
        end
    end)
    price:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    price:Hide()
    if UI.theme and UI.theme.variant then
        UI.theme.variant(UI.buyButton, "primary", true)
        UI.theme.variant(UI.runButton, "primary", true)
    end
    local batch
    function UI.fitDealActions()
        UI.checkButton:SetWidth(math.max(88, math.ceil(UI.labelWidth(UI.checkButton)) + 20))
        UI.ignoreSeller:SetWidth(math.max(154, math.ceil(UI.labelWidth(UI.ignoreSeller)) + 20))
        UI.cancelButton:SetWidth(math.max(batch and 63 or 62, math.ceil(UI.labelWidth(UI.cancelButton)) + 12))
    end
    local surface = UI.theme and UI.theme.toolbarButton
    if surface then
        surface(UI.ignoreButton, 516, 88, 0, "btn-off", 428, 33)
        surface(UI.buyButton, 804, 156, 0, "btn-blue-off", 428, 33)
        surface(UI.runButton, 804, 118, 0, "btn-blue", 472, 33)
    end
    -- Align the neighbouring buttons to the visible action. A translated
    -- caption or the total of a pending purchase can widen it at any time.
    function UI.layoutDealActions(multiple)
        if batch == multiple then
            return
        end
        batch = multiple
        local cancel = UI.cancelButton
        cancel:SetPoint("RIGHT", batch and UI.runButton or UI.buyButton, "LEFT", -17, 0)
        UI.fitDealActions()
        UI.checkButton:SetPoint("RIGHT", cancel, "LEFT", batch and -8 or -9, 0)
        price:SetPoint("RIGHT", batch and UI.runStop or UI.checkButton, "LEFT", -6, 0)
        if surface then
            local v = batch and 472 or 428
            surface(UI.checkButton, 620, 88, 0, "btn-off", v, 33)
            surface(cancel, 724, batch and 63 or 62, 0, "btn-off", v, 33)
        end
    end
    UI.layoutDealActions(false)
    -- A sell price of the player's own for the selected resale, on the same line (the To vendor
    -- page has the Buy first buttons there instead): Check Sure recomputes Sells at, Profit, Est./day
    -- and Sure at that price (F.Deals.checkDeal), Reset brings the deal's own figures back.
    UI.dealCheckReset = button(bar, "Reset", 60, function()
        UI.dealCheck, UI.dealCheckFor = nil, nil
        UI.refresh()
    end)
    UI.dealCheckReset:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", -6, 4)
    UI.dealCheckButton = button(bar, "Check Sure", 80, function()
        UI.checkDeal(UI.dealCheckPrice:GetText())
    end)
    UI.dealCheckButton:SetPoint("RIGHT", UI.dealCheckReset, "LEFT", -10, 0)
    UI.dealCheckPrice = editbox(bar, 68)
    UI.dealCheckPrice:SetPoint("RIGHT", UI.dealCheckButton, "LEFT", -10, 0)
    UI.dealCheckLabel = text(bar, "GameFontNormalSmall")
    UI.dealCheckLabel:SetPoint("RIGHT", UI.dealCheckPrice, "LEFT", -8, 0)
    UI.dealCheckLabel:SetText(L("Sell at"))
    if UI.theme and UI.theme.labelFont() then
        UI.dealCheckLabel:SetFontObject(UI.theme.labelFont())
    end
    -- The concept marks the field in red, label and border: a price typed here overrides the deal's
    -- own. The border turns violet while typing, as other fields do, and red again after.
    local theme = UI.theme
    local field = UI.dealCheckPrice
    if theme and theme.fieldOutline then
        local red = theme.rgb.red
        UI.dealCheckLabel:SetTextColor(red[1], red[2], red[3])
        theme.fieldOutline(field, red)
    end
    for _, w in ipairs({ UI.dealCheckLabel, UI.dealCheckPrice, UI.dealCheckButton, UI.dealCheckReset }) do
        w:Hide()
    end
end

-- The count and totals under the table share their line with Sell at, its box and buttons: a long
-- total ("..., expected 33s") ran under them. Buy first and Stop live in the footer now. The line now ends before the
-- leftmost of them that is shown; what does not fit is cut with "..." and shown whole on hover.
-- Without positions (before the first layout) the line keeps its own width.
UI.PAGE_TEXT_GAP = 12
function UI.fitPageText()
    local fs = UI.pageText
    local left = fs.GetLeft and fs:GetLeft()
    local label = UI.dealCheckLabel
    local stop = label and label:IsShown() and label.GetLeft and label:GetLeft()
    local room = left and stop and stop - left - UI.PAGE_TEXT_GAP
    fs:SetWidth(0)
    local need = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
    if room and room > 0 and need and need > room then
        fs:SetWidth(room)
        UI.pageCut = fs:GetText()
    else
        UI.pageCut = nil
    end
end

-- Why the Disenchant page has no deal, and what to do about it (F.Disenchant.status).
local NO_DISENCHANT = {
    unlearned = "This character has not learned Disenchant (Enchanting), so no disenchant deal is looked for. Log in with your enchanter, or learn Enchanting from a trainer.",
    noscan = "No full scan of this auction house yet. Press Full scan: disenchant deals are found in it.",
    noprices = "No disenchanting material has a known price yet (dusts, essences, shards). They are learned from full scans: run one with the materials on the auction house.",
}
function UI.noDisenchantText()
    local why = F.Disenchant.status(F.Scan.last ~= nil)
    if why then
        return L(NO_DISENCHANT[why])
    end
    return string.format(
        L(
            "No gear on the auction house sells now below what its materials bring after the cut, less your minimum profit (%s). Deals appear here after a full scan finds one."
        ),
        U.money(F.Market.thresholds(F.db.settings).minProfit)
    )
end

-- Check Sure on the selected resale at the price typed (`price`, as the price boxes read it).
function UI.checkDeal(price)
    local d = UI.selected and F.Deals.forPurchase(UI.selected)
    local value = U.parseMoney(price or "")
    if not d or d.mode ~= "flip" or not value or value <= 0 then
        return false
    end
    UI.dealCheck = { key = d.key, price = value }
    F.Engine.changed()
    UI.refresh()
    return true
end

-- The Buy first button: what the next click does, and how many deals are left.
function UI.refreshRun()
    -- To vendor: with nothing selected the one button buys down the list; with a lot selected Buy
    -- takes that lot. The two share one place in the footer.
    local shown = UI.filter == "vendor" and (F.Trade.run ~= nil or not UI.selected and not UI.onlyReviews)
    UI.runButton:SetShown(shown)
    UI.buyButton:SetShown(not shown)
    UI.layoutDealActions(shown)
    UI.runStop:SetShown(UI.filter == "vendor" and F.Trade.run ~= nil)
    if not shown then
        return
    end
    local left = #F.Trade.runTargets()
    local state = F.Trade.runState()
    local op = F.Trade.op
    if state == "confirm" then
        UI.runButton:SetText(L("Confirm") .. " " .. U.tradeMoney(op.cost))
        UI.runButton:SetEnabled(true)
    elseif state == "ready" then
        UI.runButton:SetText(string.format(L("Buy next (%d left)"), left))
        UI.runButton:SetEnabled(true)
    elseif state == "checking" or state == "busy" then
        UI.runButton:SetText(L("checking..."))
        UI.runButton:SetEnabled(false)
    else
        UI.runButton:SetText(string.format(L("Buy first (%d)"), left))
        UI.runButton:SetEnabled(left > 0 and F.AH.isOpen() and not F.Trade.busy())
    end
    local run = UI.runButton
    run:resetLabel()
    local need = UI.labelWidth(run)
    run:SetWidth(math.max(F.Trade.run and 156 or 118, math.ceil(need) + 24))
    run:fitLabel()
end

-- A click on the deal banner: Forever Flip's Deals page on All with that deal selected, scrolled
-- into view and checked, so Buy is one more click away. Away from the auction house only the
-- page is remembered: nothing can be bought there.
function UI.openNoticeDeal(key)
    if not key or not F.AH.isOpen() then
        return false
    end
    if UI.simpleMode and UI.simpleMode() then
        UI.setMode("expert")
    elseif UI.win and UI.win.show then
        UI.win.show("codex")
    end
    if not F.Deals.get(key, "all") then
        UI.openShopping(key) -- a shopping-list find
        return true
    end
    UI.show("deals:all")
    UI.revealDeal = key
    UI.selectDeal(key, true)
    return true
end

function UI.selectDeal(key, clicked)
    F.Engine.input()
    F.Deals.vendorApproval = nil
    local op = F.Trade.op
    if op and (op.state == "quote" or op.state == "quoted") and not F.Trade.matchesQuote(key) then
        F.Trade.cancel() -- Confirm must never buy an item other than the selected one
    end
    UI.selected, UI.selectedAt, UI.buyHoverKey = key, F.Engine.clock(), nil
    -- A checked price belongs to its deal: another deal starts from its own figures.
    if UI.dealCheck and UI.dealCheck.key ~= key then
        UI.dealCheck = nil
    end
    if key and clicked then
        F.Trade.checkSelection(key)
    elseif key then
        local lead = F.Deals.review(key, UI.filter)
        if not lead then
            F.Trade.prepareBuy(key)
        elseif
            not F.Trade.busy()
            and (not lead.checkedAt or lead.limitsChanged or UI.selectedAt - lead.checkedAt > F.Deals.FRESH)
        then
            F.Engine.message = nil
            F.Deals.verify(key)
        end
    end
    F.Engine.changed()
    UI.refresh()
end

-- Why a resale sells at its price, one line for the Resale panel and the tooltip: the reason
-- Market.postPrice gave (d.exitWhy), the same rule as the Sell page's suggested price.
function UI.exitWhy(d, h)
    if d.mode ~= "flip" or not U.finite(d.exit) then
        return nil
    end
    local how = d.exitWhy
    if not how then
        -- An entry made before exitWhy was kept: read the reason from the prices.
        local usual, cap = F.Market.usual(h), F.Market.saleCap(h)
        how = U.finite(d.exitNext) and U.below(d.exitNext) <= d.exit and "undercut"
            or cap and U.finite(usual) and cap < usual and "sales"
            or "usual"
    end
    return UI.priceWhy(d.exit, how, d.exitNext, h)
end

local function statusText(d, compact)
    if d.pendingDeposit then
        return UI.C.warn .. L("deposit") .. "|r"
    end
    local now = F.Engine.clock()
    local asked = F.Deals.queued[d.key] or F.Deals.search and F.Deals.search.key == d.key and F.Deals.search
    local fresh = not d.limitsChanged and d.verified and now - d.verified <= F.Deals.FRESH
    if asked and (asked.source == "manual" or asked.source == nil) then
        fresh = false
    end
    local batch = F.Deals.batch
    if (not fresh or batch and batch.active and batch.keySet and batch.keySet[d.key]) and F.Deals.pending(d.key) then
        local active = F.Deals.search and F.Deals.search.key == d.key
        return UI.C.gold .. L(active and (compact and "checking" or "checking...") or "queued") .. "|r"
    end
    if d.checkFailed then
        return UI.C.bad .. L("retry") .. "|r"
    end
    if d.provisional and now - d.provisional <= 1200 then
        return UI.C.warn .. L(compact and "priced" or "price only") .. "|r"
    end
    if d.limitsChanged then
        return UI.C.warn .. L(compact and "recheck" or "check again") .. "|r"
    end
    if d.review then
        return UI.C.warn .. L(compact and "review" or "Review only") .. "|r"
    end
    F.Deals.fitWallet(d)
    -- A vendor deal is listed as the whole offer even when no part of it fits the purse: the status
    -- says what the click does (Buy then takes the part the money covers, as many units as it buys).
    if d.mode == "vendor" and d.short then
        return UI.C.bad .. L(compact and "funds" or "cannot afford it yet") .. "|r"
    end
    if d.cost > F.Engine.wallet() then
        return UI.C.bad .. L(compact and "funds" or "not enough money") .. "|r"
    end
    if fresh then
        return UI.C.good .. L("ready") .. "|r"
    end
    if d.verified then
        return UI.C.soft .. L(compact and "recheck" or "check again") .. "|r"
    end
    if now - (d.found or now) > 1200 then
        return UI.C.soft .. L("old scan") .. "|r"
    end
    if d.quick then
        return UI.C.soft .. L(compact and "quick" or "from quick scan") .. "|r"
    end
    if d.weak then
        return UI.C.warn .. L(compact and "few sales" or "limited data") .. "|r"
    end
    return UI.C.white .. L("from scan") .. "|r", "green"
end

-- Every status has a dot in front, as in the concept, in the colour of its text; a price as fresh
-- as the last scan has a green one.
local function dealStatus(d)
    local text, dot = statusText(d, true)
    local rgb = UI.theme.rgb
    if not dot then
        for code, name in pairs({ bad = "red", gold = "word", good = "green", warn = "amber" }) do
            if text:sub(1, #UI.C[code]) == UI.C[code] then
                dot = name
            end
        end
    end
    return UI.theme.iconText("dot", 10, rgb[dot or "off"]) .. " " .. text
end
-- A deal's state in words alone (the simple window's rows have no dot).
function UI.dealStateText(d)
    return (statusText(d))
end

-- Return on the money and, for resale, how long the bought units take to sell at the estimate.
-- The second line of a deal UI.dealDetail does not lay out itself (shopping list, disenchant).
local function dealOutlook(d)
    local roi = d.cost > 0 and d.profit / d.cost or 0
    if d.mode == "shop" and d.planMode then
        return string.format(L("Planned for %s."), L(F.STRATEGY[d.planMode].label))
    elseif d.mode == "shop" and d.transfer then
        return L("Between houses")
    elseif d.mode == "shop" and d.resell then
        return string.format(
            L(
                "Bought out against an undercut (Selling, Undercuts): with the cheaper lot gone, yours is first again. %d left to buy."
            ),
            d.wanted or d.qty
        )
    elseif d.mode == "shop" then
        return L("Bought for your own use: it stays out of Post next bought.")
    elseif d.mode == "disenchant" then
        return L("Estimate from the Classic disenchanting table and the usual material prices.")
    end
    return string.format(L("Return %d%%."), UI.pct(roi))
end

-- A review row shows its Est./day and Sure too (from the site while the item has no sales of its
-- own); it still stays out of the totals and cannot be bought.
local function saleEstimate(d, history, now)
    if d.mode ~= "flip" then
        return { known = false }
    end
    return F.Deals.rateOf(d.key, history[d.key], d.exit, now, F.Deals.sellQty(d))
end

-- The deal's Sure, or the one of the item's other endings when it has none (approx = true).
function UI.dealSure(d, now)
    if d and d.review then
        if d.mode == "vendor" then
            return 1, false
        elseif d.mode ~= "flip" or not U.finite(d.exit) then
            return nil, false
        end
        return F.Deals.sureOf(d.key, d.exit, F.Deals.sellQty(d), now)
    end
    local sure = F.Deals.sure(d, now)
    if U.finite(sure) or not d or (d.mode ~= "flip" and d.mode ~= "median") then
        return sure, false
    end
    return F.Deals.sureOf(d.key, d.exit, F.Deals.sellQty(d), now)
end

-- Sure as the pages show it: an approximation from other endings keeps the status colour and adds "~".
local function formatDealSure(sure, approx)
    if approx then
        return UI.sureEstimateText(sure)
    end
    return UI.sureText(sure)
end

function UI.dealSureText(d, now)
    return formatDealSure(UI.dealSure(d, now))
end

function UI.warNote(sure, parts)
    if not parts or not parts.war then
        return nil
    end
    if U.finite(sure) and U.finite(parts.beforeWar) and UI.pct(sure) < UI.pct(parts.beforeWar) then
        return string.format(L("Price war  ·  Sure %d%% (was %d%%)"), UI.pct(sure), UI.pct(parts.beforeWar))
    end
    return L("Price war")
end

function UI.dealExpected(d, now, score)
    if d.review then
        return nil
    end
    if d.strategy ~= "median" then
        return U.finite(d.ev) and d.ev or d.profit
    end
    local sure, approx = d.sure, false
    if d.key then
        sure, approx = (score or UI.dealSure)(d, now)
    end
    if not U.finite(sure) then
        return nil
    end
    if not approx and U.finite(d.ev) and U.finite(d.sure) then
        return d.ev, sure, false
    end
    return F.Market.expectedProfit(d.profit, d.risk, sure), sure, approx
end

-- Use the very same lot estimates for the total and its breakdown. A row's displayed Sure
-- can describe one unit, whereas its stored expected profit covers the full purchase.
function UI.dealTotals(list, now, vendor, score)
    local t = {
        cost = 0,
        profit = 0,
        expected = 0,
        -- Headline figures describe money that can be gained. Keep a separate positive
        -- total so a loss-making review row cannot hide a profitable row beside it.
        positiveProfit = 0,
        positiveExpected = 0,
        known = 0,
        qualified = 0,
        losses = 0,
        approximate = 0,
    }
    for _, d in ipairs(list) do
        if not d.review then
            local o = vendor and (d.offer or d) or d
            local rowCost, rowProfit = o.cost or 0, o.profit or 0
            t.cost, t.profit = t.cost + rowCost, t.profit + rowProfit
            t.positiveProfit = t.positiveProfit + math.max(0, rowProfit)
            t.qualified = t.qualified + 1
            t.vendor = t.vendor or vendor or d.mode == "vendor"
            t.disenchant = t.disenchant or d.mode == "disenchant"
            t.resale = t.resale or d.mode == "flip" or d.strategy == "median"
            local amount, _, approx = UI.dealExpected(d, now, score)
            amount = vendor and o.profit or amount
            if U.finite(amount) then
                t.expected, t.known = t.expected + amount, t.known + 1
                t.positiveExpected = t.positiveExpected + math.max(0, amount)
                t.losses = t.losses + math.min(amount, 0)
                if approx then
                    t.approximate = t.approximate + 1
                end
            end
        end
    end
    return t
end

function UI.expectedNote(t)
    local lines = { string.format(L("Forecast for %d of %d current deals."), t.known, t.qualified) }
    if t.resale then
        lines[#lines + 1] = L("Resale = profit × chance of selling − deposit × chance of no sale.")
    end
    if t.vendor then
        lines[#lines + 1] = L("Vendor profit is the vendor price less the purchase cost. No auction deposit.")
    end
    if t.disenchant then
        lines[#lines + 1] = L("Disenchanting uses the estimated value of the materials recovered.")
    end
    if t.losses < 0 then
        lines[#lines + 1] = string.format(
            L("Profitable deals %s • Losing deals %s"),
            UI.signed(math.floor(t.expected - t.losses + 0.5)),
            UI.signed(math.floor(t.losses + 0.5))
        )
        if t.resale then
            lines[#lines + 1] = L("When sales are unlikely, lost deposits can outweigh the likely profit.")
        end
    end
    if t.approximate > 0 then
        lines[#lines + 1] = string.format(L("Estimates from similar items • %d"), t.approximate)
    end
    if t.known < t.qualified then
        lines[#lines + 1] = L("Deals without an estimate are excluded.")
    end
    return table.concat(lines, "\n")
end

function UI.expectedCaption(t, fallback)
    if t.known < t.qualified then
        return string.format(L("Sure for %d/%d deals"), t.known, t.qualified)
    elseif not t.resale and t.vendor and not t.disenchant then
        return L("based on vendor prices")
    elseif not t.resale and t.disenchant and not t.vendor then
        return L("based on material prices")
    end
    return L(fallback)
end

-- What the deal sells at, per unit: the vendor price, or the resale price the deal counts on (the
-- usual asking price, at most what a quarter of the sales seen reached). A resale price with no
-- sales seen yet is only the asking price: marked with "*".
-- Buy at and Sells at are prices of ONE unit, as the game's own lists and the tooltips show them
-- (in game, totals of several units next to a per-unit "sold at" price read as selling far above
-- the market). Profit stays the deal's whole profit.
local function unitCost(d)
    return math.floor((d.cost or 0) / math.max(1, d.qty or 1) + 0.5)
end

-- Leave the gap to the coin's transparent inset. Even a Forever Flip font can
-- fall back to a game font without a hair-space glyph at runtime.
local function rowMoney(value, format)
    return (format or U.tableMoney)(value)
end
S.rowMoney = rowMoney

-- The price one unit is listed at (a vendor deal: what a merchant pays); "*" when the price is not
-- backed by sales seen (a resale) or by a merchant (a vendor deal).
local function unitExit(d)
    if U.finite(d.exit) and d.exit > 0 then
        return math.floor(d.exit)
    end
    return math.floor(((d.cost or 0) + (d.profit or 0)) / math.max(1, d.qty or 1) + 0.5)
end

function UI.bindDeal(row, d, offer, preview, sure, approx, perDay, sale)
    offer = offer or d
    local source = UI.rateSource(sale)
    local old = rawget(row, "dealView")
    local exit = preview or unitExit(d)
    local check = F.Trade.prices[d.key]
    local buyQty, buyCost, quoted = purchaseLot(d, F.Trade.op)
    if
        old
        and old.deal == d
        and old.offer == offer
        and old.cost == offer.cost
        and old.qty == offer.qty
        and old.buyCost == buyCost
        and old.buyQty == buyQty
        and old.quoted == quoted
        and old.exit == exit
        and old.mode == d.mode
        and old.sure == sure
        and old.approx == approx
        and old.perDay == perDay
        and old.rateSource == source
        and old.preview == preview
        and old.verified == d.verified
        and old.check == check
        and old.maxUnit == offer.maxUnit
        and old.style == F.db.settings.moneyStyle
        and old.review == d.review
        and old.version == F.Engine.version
    then
        UI.bindRowItem(row, d.key, d.link, nil, old)
        return
    end
    UI.bindRowItem(row, d.key, d.link, nil, {
        deal = d,
        offer = offer,
        cost = offer.cost,
        qty = offer.qty,
        buyCost = buyCost,
        buyQty = buyQty,
        quoted = quoted,
        exit = exit,
        mode = d.mode,
        sure = sure,
        approx = approx,
        perDay = perDay,
        rateSource = source,
        siteDemand = sale and sale.siteAt,
        preview = preview,
        verified = d.verified,
        check = check,
        maxUnit = offer.maxUnit,
        style = F.db.settings.moneyStyle,
        review = d.review,
        version = F.Engine.version,
    })
end

-- The client's font can be wider than the one the table was laid out with.
-- Decimal gold keeps every copper when the three coins do not fit.
local function priceCell(cell, price, prefix, compactFormat)
    prefix = prefix or ""
    cell:SetText(prefix .. U.exactMoney(price, true))
    if U.finite(price) and cell.IsTruncated and cell:IsTruncated() then
        -- AVG each keeps the table's coin/letter preference. Other price cells retain the
        -- decimal-gold fallback, which preserves every copper in a long sell price.
        cell:SetText(prefix .. (compactFormat or U.shortMoney)(price))
        if cell:IsTruncated() then
            -- The last resort remains compact, but keeps the approximation marker supplied by
            -- the caller instead of replacing it with a second marker.
            cell:SetText((prefix ~= "" and prefix or "~") .. UI.compactMoney(price, 3))
        end
    end
end

local function averageCell(cell, offer)
    if not U.finite(offer.cost) or not offer.qty or offer.qty < 1 then
        cell:SetText("?")
        return
    end
    priceCell(cell, unitCost(offer), offer.cost % offer.qty ~= 0 and "~" or "", U.tableMoney)
end

local function sellsAtCell(cell, d, history)
    local unsure = d.mode == "vendor" and d.vendorHow == "estimate"
        or d.mode == "flip" and F.Market.saleCap(history[d.key]) == nil
    -- The mark goes in front: the sums stay aligned on the right edge.
    priceCell(cell, unitExit(d), unsure and UI.C.dim .. "*|r " or "")
end

-- Sure (Deals.sure) as a percentage: green from 70%, yellow from 40%, red below.
function UI.showSure(row, column, sure, approx, thin)
    local label = formatDealSure(sure, approx and U.finite(sure))
    row.cols[column]:SetText(label .. (thin and UI.C.warn .. "?|r" or ""))
    UI.paintSureBar(row, sure)
end

function UI.sureText(sure)
    if not U.finite(sure) then
        return "-"
    end
    local pct = UI.pct(sure)
    local color = sure >= 0.7 and UI.C.good or sure >= 0.4 and UI.C.warn or UI.C.bad
    return color .. pct .. "%|r"
end

function UI.sureEstimateText(sure)
    if not U.finite(sure) then
        return "-"
    end
    local pct = UI.pct(sure)
    local color = sure >= 0.7 and UI.C.good or sure >= 0.4 and UI.C.warn or UI.C.bad
    return color .. "~" .. pct .. "%|r"
end

-- Sample quality (F.Market.quality): what an Est./day or a Sure rests on. Below the
-- thresholds the pages show "No reliable data" and the reason instead of the number.
local QUALITY_REASONS = {
    no_data = "no lots compared yet: two full scans are needed",
    flow_only = "only lots that disappeared were seen (expired and cancelled lots look the same)",
    few_pairs = "too few scan pairs compared yet",
    few_hours = "too few hours watched yet",
    stale = "the sales data is more than three days old",
    legacy = "measured by an older version; new scans will update it",
}
function UI.qualityReason(q)
    return L(QUALITY_REASONS[q and q.reason or "no_data"] or QUALITY_REASONS.no_data)
end

function UI.noReliable(q)
    return UI.C.warn .. L("No reliable data") .. "|r: " .. UI.qualityReason(q)
end

local function rate(v)
    if not U.finite(v) then
        return "-"
    end
    return v < 0.05 and "0" or string.format("%.1f", v)
end

-- Est./day as every page shows it: the same number (F.Deals.saleability at the price, one
-- formula; thin gear data leans on similar gear), the same format, and "~" before it while the
-- sample is below the thresholds
-- (UI.noReliable says why). A thin sample still gives the best estimate there is (sales over the
-- hours watched plus M.PRIOR_HOURS, which pulls a few early sales towards 0); hiding it on one page
-- and showing it on another made two answers to one question.
function UI.perDayText(perDay, q, sale)
    if not U.finite(perDay) then
        return "-"
    end
    if sale and sale.siteAt then
        return (sale.stale and UI.C.dim or UI.C.warn) .. "~" .. rate(perDay) .. "|r"
    end
    if q and not q.reliable then
        return UI.C.warn .. "~|r" .. rate(perDay)
    end
    return rate(perDay)
end

function UI.dailyCell(perDay, sale, approximate)
    if sale and sale.siteAt then
        return UI.perDayText(perDay, nil, sale)
    end
    return perDay and string.format(approximate and "~%.1f" or "%.1f", perDay) or "-"
end

-- Disappearing listings are weaker evidence than the local lot history.
-- Label an estimate even when no full scan exists to compare against it.
function UI.rateSource(sale, compact)
    if sale and sale.siteAt then
        local label = sale.siteOnly and L("Site") or L("FF + Site")
        return not compact and sale.stale and label .. L(" (old data)") or label
    elseif sale and sale.sibling then
        return L("Similar items")
    end
end

function UI.siteDemandNote()
    return L("Site estimates use changes in listings. Cancelled or expired lots can look like sales.")
end

-- "Est./day 3.2", units a day sold near the price; nil without a figure at the price. The 80%
-- limits are not shown: two more numbers to read for no decision of the player's.
function UI.estimateLimits(q)
    if not q or not U.finite(q.perDay) then
        return nil
    end
    return string.format(L("Est./day %s"), rate(q.perDay))
end

-- "Sure 64%": one number, the same on every page (its 80% limits are no longer shown).
function UI.sureLimitsText(sure)
    if not U.finite(sure) then
        return "-"
    end
    return string.format(L("Sure %d%%"), UI.pct(sure))
end

-- "6 scan pairs, 2.5 hours: reliable" or the reason it is not.
function UI.sampleLine(q)
    if not q then
        return nil
    end
    return string.format(
        L("%d scan pairs, %s hours: %s"),
        q.pairs or 0,
        string.format("%.1f", U.finite(q.watched) and q.watched or 0),
        q.reliable and L("reliable") or UI.qualityReason(q)
    )
end

-- What the Sure number of a resale is made of, in one line.
function UI.sureSentence(d, now)
    local sure, parts = F.Deals.sure(d, now)
    if not sure or type(parts) ~= "table" then
        return nil
    end
    if parts.flow then
        return string.format(
            L(
                "|cffffd100Sure|r %s: only lots that disappeared are known yet (%d near this price in %.1f h), no purchase confirmed: at most %d%% until two full scans track the lots."
            ),
            UI.sureText(sure),
            math.floor(parts.units + 0.5),
            parts.hours,
            UI.pct(F.Market.FLOW_SURE_MAX)
        )
    end
    local line = string.format(
        L(
            "|cffffd100Sure|r %s chance of selling one lot at this price in %d h. Buyers took %d units at 95%% of this price or more in %.1f h. Estimated real buyers %d%%."
        ),
        UI.sureText(sure),
        math.floor(parts.selling + 0.5),
        math.floor(parts.units + 0.5),
        parts.hours,
        UI.pct(parts.real)
    )
    local extra = {}
    if parts.war then
        extra[#extra + 1] = UI.warNote(sure, parts)
    end
    if parts.rival > 0 and parts.selling < F.Market.SURE_HOURS - 0.5 then
        extra[#extra + 1] =
            string.format(L("a rival undercuts about every %d h"), math.max(1, math.floor(1 / parts.rival + 0.5)))
    end
    if parts.sweep < 1 then
        extra[#extra + 1] = L("shelves cleared in one go lower it")
    end
    if parts.fresh < 0.95 then
        extra[#extra + 1] = string.format(L("sales data %d h old"), math.floor(parts.age / 3600))
    end
    if extra[1] then
        line = line .. " " .. table.concat(extra, "; ") .. "."
    end
    return line
end

local MODE_LABELS = { vendor = "vendor", shop = "shopping list", disenchant = "disenchant", bid = "bid" }
-- The cheap column's word: a vendor deal carries its warning there, so the warning is seen in the
-- list itself rather than only in the selected deal's lines.
local function modeText(d)
    if d.mode == "vendor" and d.refused then
        return L("vendor, refuses")
    end
    return L(MODE_LABELS[d.mode] or d.mode)
end
-- Est./day: grey when the data is old, orange when no lot was seen bought in part at the price
-- (only whole lots that vanished, confirmed by the next scan: the weaker evidence).
local function estimateText(d, estimate, h, price, now)
    if d.mode ~= "flip" then
        return modeText(d)
    elseif not estimate.known then
        return "-"
    end
    price = price or d.exit
    if estimate.siteAt then
        return UI.perDayText(estimate.perDay, nil, estimate)
    end
    local value = rate(estimate.perDay)
    if estimate.sibling then
        return UI.C.dim .. "~" .. value .. "|r"
    end
    local q = h and U.finite(price) and F.Market.quality(h, price, now) or nil
    local mark = q and not q.reliable and "~" or ""
    if estimate.stale then
        return UI.C.dim .. mark .. value .. "|r"
    end
    local e = h and U.finite(price) and F.Market.saleEvidence(h, 0.85 * price)
    if e and e.sure == 0 then
        return UI.C.warn .. mark .. value .. "|r"
    end
    return (mark ~= "" and UI.C.warn .. mark .. "|r" or "") .. value
end

-- The sales an estimate rests on, in words: units, buys, how sure, prices (UI.saleEvidenceLine).
function UI.saleEvidenceLine(h, floor)
    local seen = UI.C.gold .. L("Seen") .. "|r"
    local e = h and F.Market.saleEvidence(h, floor)
    if not e then
        return seen .. " " .. L("No purchase seen at this price yet.")
    end
    local line = string.format(
        L("%s %d purchases, %d units (%d from lots bought in part, %d whole lots)  •  paid %s - %s, median %s"),
        seen,
        e.buys,
        math.floor(e.units + 0.5),
        math.floor(e.sure + 0.5),
        math.floor(e.lots + 0.5),
        U.money(e.low),
        U.money(e.high),
        U.money(e.median)
    )
    if e.sweeps > 0 then
        line = line .. " " .. string.format(L("%d one-off sweeps counted at a ceiling."), e.sweeps)
    end
    return line
end

local function dealSentence(d)
    if d.mode == "disenchant" then
        return string.format(
            L("Buy %d for %s and disenchant: the materials fetch about %s each. Profit: %s."),
            d.qty,
            U.money(d.cost),
            U.money(d.exit),
            U.money(d.profit)
        )
    end
    if d.mode == "shop" and d.planMode == "vendor" then
        return string.format(
            L("Buy %d for %s. The plan allows up to %s each."),
            d.qty,
            U.money(d.cost),
            U.money(d.shopMax)
        )
    end
    if d.mode == "shop" and d.resell and (d.plan or d.transfer) then
        return string.format(L("Buy %d for %s and relist at %s each."), d.qty, U.money(d.cost), U.money(d.resell))
    end
    if d.mode == "shop" and d.resell then
        -- The same figure as the buy out on Undercuts: what the units bring once resold, after the cut.
        return string.format(
            L("Buy %d for %s and resell at %s with your auction: %s after the %d%% cut once they sell."),
            d.qty,
            U.money(d.cost),
            U.money(d.resell),
            UI.signed(d.profit),
            UI.pct(F.Market.CUT)
        )
    end
    if d.mode == "shop" then
        return string.format(
            L("Buy %d for %s; your shopping list allows up to %s each (saving %s)."),
            d.qty,
            U.money(d.cost),
            U.money(d.exit),
            U.money(d.profit)
        )
    end
    return string.format(
        L("Buy %d for %s; list at %s each. Profit after the %d%% cut: +%s."),
        d.qty,
        U.money(d.cost),
        U.money(d.exit),
        UI.pct(F.Market.CUT),
        U.money(d.profit)
    )
end

-- A span of time in words: "40 min", "3.5 h", "2.1 days".
-- Time left in the game's own bands (Enum.AuctionHouseTimeLeftBand), as its Auctions tab and the
-- model say it: under 30 minutes Short, under 2 hours Medium, under 12 hours Long, else Very long.
function UI.timeBand(seconds)
    if not U.finite(seconds) or seconds < 0 then
        return "-"
    end
    return L(seconds < 1800 and "Short" or seconds < 7200 and "Medium" or seconds < 43200 and "Long" or "Very long")
end

function UI.duration(seconds)
    if not U.finite(seconds) or seconds < 0 then
        return "?"
    end
    local hours = seconds / 3600
    if hours < 1 then
        return string.format(L("%d min"), math.max(1, math.floor(hours * 60 + 0.5)))
    elseif hours < 48 then
        return string.format(L("%.1f h"), hours)
    end
    return string.format(L("%.1f days"), hours / 24)
end

-- The lines of a Check Sure (F.Deals.checkAt): what the price gives, and a plain warning when too
-- few sales were seen to judge it, instead of a figure that reads as certain.
function UI.checkLines(c)
    -- Below the sample thresholds the figures are not shown as numbers.
    local q = c.quality
    local unreliable = q and not q.reliable
    local perDay = c.sale and c.sale.known and UI.perDayText(c.sale.perDay, q, c.sale) or "-"
    local source = UI.rateSource(c.sale)
    local line = UI.C.info
        .. L("Check")
        .. "|r "
        .. string.format(
            L("at %s each: Sure %s, about %s a day sell, %s after the cut"),
            U.money(c.price),
            -- Too few sales to trust: the figure is still shown, marked "?", so a new price visibly
            -- moves it.
            c.approx and UI.sureEstimateText(c.sure)
                or unreliable and (U.finite(c.sure) and UI.sureText(c.sure) .. "?" or "-")
                or UI.sureText(c.sure),
            perDay,
            U.money(c.net)
        )
    if source then
        line = line .. "  •  " .. source
    end
    if c.profit then
        line = line .. L("  •  ") .. L("Profit") .. " " .. UI.signed(math.floor(c.profit + 0.5))
    end
    local lines = { line }
    if c.sale and c.sale.siteAt then
        lines[#lines + 1] = UI.siteDemandNote()
    end
    if unreliable then
        lines[#lines + 1] = UI.noReliable(q)
    elseif q then
        local shown = {}
        shown[#shown + 1] = UI.estimateLimits(q)
        if U.finite(c.sure) then
            shown[#shown + 1] = UI.sureLimitsText(c.sure)
        end
        shown[#shown + 1] = UI.sampleLine(q)
        lines[#lines + 1] = UI.C.dim .. table.concat(shown, "  •  ") .. "|r"
    end
    if c.thin then
        lines[#lines + 1] = UI.C.warn
            .. L("Too few sales were seen at this price to judge it: these figures are a guess, not a promise.")
            .. "|r"
    end
    lines[#lines + 1] =
        L("Only this check uses the price: market data and the deal stay as they were. Reset goes back.")
    return lines
end

local function gold(s)
    return UI.C.gold .. L(s) .. "|r"
end

-- What a resale is worth on average (Market.expectedProfit: its profit times Sure, less the
-- deposits lost when it does not sell) and the return a day on the money it ties up until its
-- units sell at `perDay` (Market.dayReturn). nil without a Sure.
function UI.expectedLine(d, perDay, expected, approx)
    if d.strategy ~= "median" then
        expected = d.ev
    end
    if not U.finite(expected) or not U.finite(d.profit) then
        return nil
    end
    local line = string.format(
        L("%s %s on average (profit times Sure, less lost deposits)"),
        gold("Expected"),
        (approx and "~" or "") .. UI.signed(math.floor(expected + 0.5))
    )
    local daily, days = F.Market.dayReturn(expected, d.cost, d.qty, perDay)
    if daily then
        line = line
            .. "  •  "
            .. string.format(
                L("%s%% a day on the money over %s"),
                string.format("%.1f", daily * 100),
                UI.duration(days * 86400)
            )
    end
    return line
end

-- A resale below the median: what it buys, the median it relists at, the profit after the
-- cut and the deposits, and its risk (Sure with its limits, the sales sample behind them).
function UI.medianDetail(d, roi, each, estimate, now)
    local lines = {
        string.format(
            L("%s %d x %s = %s  •  %s at %s each (usual price of %d days)"),
            gold("Buy"),
            d.qty,
            U.money(each),
            U.money(d.cost),
            gold("Relist"),
            U.money(d.exit),
            d.days or 0
        ),
        string.format(
            L("%s %s (%d%%) after the %d%% cut and %s of deposits at risk"),
            gold("Profit"),
            UI.signed(d.profit),
            roi,
            UI.pct(F.Market.CUT),
            U.money(d.risk or 0)
        ),
    }
    local expected, sure, approx = UI.dealExpected(d, now)
    local perDay = estimate and estimate.known and estimate.perDay or d.perDay
    lines[#lines + 1] = UI.expectedLine(d, perDay, expected, approx)
    local risk = gold("Risk") .. " " .. UI.sureLimitsText(sure)
    if d.key and (approx or not U.finite(sure)) then
        local other = F.Deals.otherEstimate(d.key, d.exit, F.Deals.sellQty(d), now)
        if other then
            risk = gold("Risk")
                .. " "
                .. string.format(
                    other.peers and L("about Sure %s, Est./day %.1f from %d gear items of about this price")
                        or L("about Sure %s, Est./day %.1f from %d other endings of the item"),
                    U.finite(sure) and (UI.pct(sure) .. "%") or "-",
                    other.perDay,
                    other.n
                )
        end
    end
    local limits = UI.estimateLimits(d.quality)
    if limits then
        risk = risk .. "  •  " .. limits
    end
    lines[#lines + 1] = risk
    if d.quality then
        lines[#lines + 1] = UI.C.dim .. UI.sampleLine(d.quality) .. "|r"
    end
    if d.weak then
        local warning = d.quality
                and (d.quality.perDay or 0) <= 0
                and L("No sales measured near this price. This one-unit reset is speculative.")
            or L(
                "Limited data. The reset is capped at one day of estimated sales, with a minimum allowance of one unit."
            )
        lines[#lines + 1] = UI.C.warn .. warning .. "|r"
    end
    lines[#lines + 1] = string.format(
        L(
            "Market reset buys every lot below the target price (%d lots, up to %s per unit, limit %d lots). Other sellers can undercut you before you sell."
        ),
        d.lots and #d.lots or 0,
        U.money(d.maxUnit or d.exit or 0),
        F.Market.RESET_MAX_LOTS
    )
    return lines
end

-- The selected deal under the table, one subject per line, each line led by its subject:
--   Buy / Sell / Profit   what it costs, where it goes, what it brings
--   Demand                buyers a day at the price, how long the units take, how old the data is
--   Seen                  the purchases the demand rests on
--   Sure                  how sure the resale is to pay back (UI.sureSentence)
local function disenchantRange(d)
    local low, high, n = F.Disenchant.observedRange(d.id)
    if low then
        return string.format(
            L("After the cut, %d of your disenchants in this group yielded %s to %s in materials."),
            n,
            U.money(low),
            U.money(high)
        )
    end
    return L("The estimate includes the auction cut. Results vary. Too few priced disenchants to show a range.")
end

function UI.dealDetail(d, estimate, h, now)
    if d.pendingDeposit then
        return {
            UI.C.warn
                .. L("Waiting for item data to calculate the deposit. Check the price again once it loads.")
                .. "|r",
        }
    end
    if d.limitsChanged and not d.review and not d.provisional then
        return { UI.C.warn .. L("Check the current listings to update this offer.") .. "|r" }
    end
    local roi = d.cost > 0 and UI.pct(d.profit / d.cost) or 0
    local each = math.floor(d.cost / math.max(1, d.qty) + 0.5)
    if d.review then
        if d.mode == "vendor" then
            local t = F.Market.thresholds(F.db.settings)
            local reason
            if d.review == "unit" then
                reason = string.format(L("Minimum profit per unit %s"), U.money(t.vendorMinProfit))
            elseif d.profit < t.vendorMinDeal then
                reason = string.format(L("Minimum total profit %s"), U.money(t.vendorMinDeal))
            elseif d.cost > 0 and d.profit / d.cost < t.vendorMinROI then
                reason = string.format(L("Minimum return %d%%"), UI.pct(t.vendorMinROI))
            end
            return {
                UI.C.warn
                    .. L("Review only")
                    .. "|r  •  "
                    .. (reason or L("Check price"))
                    .. "  •  "
                    .. string.format(
                        L("%d × %s  •  Vendor pays %s each  •  Profit %s (%d%%)"),
                        d.qty,
                        U.money(each),
                        U.money(d.vendor),
                        U.money(d.profit),
                        roi
                    ),
                L("Approve once checks the exact price again. Buy is a separate step."),
            }
        end
        local reason
        if d.mode == "disenchant" then
            local t = F.Market.thresholds(F.db.settings)
            reason = d.review == "total" and string.format(L("Minimum total profit %s"), U.money(t.minProfit))
                or d.review == "roi" and string.format(L("Minimum return %d%%"), UI.pct(t.minROI))
                or d.review == "budget" and L("The current spending budget does not cover this item")
            if reason then
                return {
                    UI.C.warn
                        .. L("Review only")
                        .. "|r  •  "
                        .. string.format(
                            L("%d × %s  •  Disenchant value %s each  •  Profit %s"),
                            d.qty or 1,
                            U.money(each),
                            U.money(d.exit or 0),
                            U.money(d.profit or 0)
                        ),
                    reason,
                    L(
                        "Disenchant value is estimated from expected materials and their usual prices. Check the current listings before buying."
                    ),
                    disenchantRange(d),
                }
            end
        end
        return {
            UI.C.warn
                .. L("Review only")
                .. "|r  •  "
                .. (
                    reason
                    or L(
                        "Asking prices show possible profit, not sales. Review rows are excluded from totals and buying."
                    )
                ),
            string.format(
                L("Potential profit %s after the auction cut and deposit. Collect another Full Scan to measure demand."),
                U.money(d.profit)
            ),
        }
    end
    if d.strategy == "median" then
        return UI.medianDetail(d, roi, each, estimate, now)
    end
    if d.mode == "vendor" then
        local offer = d.offer or d
        local lines = {
            string.format(
                L("%s %d x %s = %s  •  %s %s each  •  %s %s (%d%%), no risk"),
                gold("Offer"),
                offer.qty or 0,
                U.money(math.floor((offer.cost or 0) / math.max(1, offer.qty or 1) + 0.5)),
                U.money(offer.cost or 0),
                gold("Merchant pays"),
                U.money(d.exit),
                gold("Profit"),
                UI.signed(offer.profit or d.profit),
                offer.cost and offer.cost > 0 and UI.pct((offer.profit or 0) / offer.cost) or 0
            ),
        }
        -- What this click buys, when it is not the whole offer (the money in the bags, or a limit).
        if d.short then
            lines[#lines + 1] = string.format(
                L(
                    "The money in the bags cannot buy any of it yet: %s is needed. The offer stays listed; press Check price later."
                ),
                U.money(offer.cost or 0)
            )
        elseif (offer.qty or 0) > (d.qty or 0) then
            lines[#lines + 1] = string.format(
                L("%s buys the %d units the money covers now (of %d on the shelf): %s. The rest needs %s more."),
                gold("Buy"),
                d.qty or 0,
                offer.qty or 0,
                U.money(d.cost or 0),
                U.money(math.max(0, (offer.cost or 0) - (d.cost or 0)))
            )
        end
        if d.vendorHow == "estimate" then
            lines[#lines + 1] = L("The vendor price includes the safety margin in Settings > Limits.")
        end
        if d.refused then
            lines[#lines + 1] = L("A merchant has refused this item before: check that it can be sold before buying.")
        end
        if d.kind ~= "commodity" then
            lines[#lines + 1] = L("Items are bought one auction per click; the next lot is checked ahead.")
        end
        return lines
    end
    if d.mode == "disenchant" then
        local lines = { dealSentence(d) }
        if d.keep then
            lines[#lines + 1] = string.format(L("Selling the item intact could bring %s each."), U.money(d.keep))
        end
        lines[#lines + 1] = disenchantRange(d)
        return lines
    end
    if d.mode ~= "flip" then
        return { dealSentence(d), dealOutlook(d) }
    end
    local lines = {
        string.format(
            L("%s %d x %s = %s  •  %s at %s each  •  %s %s (%d%%) after the %d%% cut"),
            gold("Buy"),
            d.qty,
            U.money(each),
            U.money(d.cost),
            gold("Sell"),
            U.money(d.exit),
            gold("Profit"),
            UI.signed(d.profit),
            roi,
            UI.pct(F.Market.CUT)
        ),
    }
    lines[#lines + 1] = UI.expectedLine(d, estimate and estimate.known and estimate.perDay)
    local why = UI.exitWhy(d, h)
    if why then
        lines[#lines + 1] = why
    end
    local floor = U.finite(d.exit) and math.floor(0.85 * d.exit) or nil
    -- The sample behind Demand and Sure. Below the thresholds the same numbers as the columns,
    -- Demand marked "~" (Sure "?"), and the reason under them.
    local q = U.finite(d.exit) and F.Market.quality(h, d.exit, now) or nil
    local thin = q and not q.reliable and (q.reason ~= "no_data" or (estimate and estimate.known))
    if estimate and estimate.known then
        local line = string.format(
            L("%s %s a day at %s or more"),
            gold("Demand"),
            UI.perDayText(estimate.perDay, thin and q or nil, estimate),
            U.money(floor or 0)
        )
        if estimate.perDay > 0 then
            line = line
                .. "  •  "
                .. string.format(L("%d sell in about %s"), d.qty, UI.duration(d.qty / estimate.perDay * 86400))
        end
        if estimate.age then
            line = line
                .. "  •  "
                .. string.format(L("data %s old"), UI.duration(estimate.age))
                .. (estimate.stale and L(" (old data)") or "")
        end
        if estimate.siteAt then
            line = line .. "  •  " .. UI.rateSource(estimate, true)
        end
        lines[#lines + 1] = line
        if estimate.siteAt then
            lines[#lines + 1] = UI.siteDemandNote()
        end
    elseif not thin then
        lines[#lines + 1] = gold("Demand")
            .. " "
            .. L("Sale estimate unavailable: collect two full scans with usable price data.")
    end
    if thin then
        lines[#lines + 1] = UI.noReliable(q)
        if q.watched then
            lines[#lines + 1] = UI.C.dim .. UI.sampleLine(q) .. "|r"
        end
    end
    lines[#lines + 1] = UI.saleEvidenceLine(h, floor)
    local sure = UI.sureSentence(d, now)
    if sure then
        lines[#lines + 1] = sure
    end
    if q and q.reliable then
        local shown = {}
        shown[#shown + 1] = UI.estimateLimits(q)
        local s = F.Deals.sure(d, now)
        if s then
            shown[#shown + 1] = UI.sureLimitsText(s)
        end
        shown[#shown + 1] = UI.sampleLine(q)
        lines[#lines + 1] = UI.C.dim .. table.concat(shown, "  •  ") .. "|r"
    end
    return lines
end

-- The stat card's four facts, as the model's facts(): the part of the week an item is cheapest in
-- (to buy) and dearest in (to sell), how long `qty` of it takes to sell at `perDay`, and how far
-- its price swung around its median in the 14 days of `points`.
local function observedTiming(view, h, now)
    if not h or not F.Market.rangePrices or not F.Market.slot then
        return
    end
    local range = UI.dealChartRange or "week"
    local points, unit = F.Market.rangePrices(h, now, range, view and view.site)
    local low, high, distinct = nil, nil, false
    for _, point in ipairs(points or {}) do
        if U.finite(point.v) and point.v > 0 then
            if not low or point.v < low.v then
                low = point
            end
            if not high or point.v > high.v then
                high = point
            end
        end
    end
    if not low or not high or low.v >= high.v then
        return
    end
    for _, point in ipairs(points) do
        if U.finite(point.v) and point.v > 0 and point.v ~= low.v and point.v ~= high.v then
            distinct = true
            break
        end
    end
    -- Two different observations are enough for a useful observed timing. The explicit check
    -- keeps a pair of duplicate points from turning an otherwise flat range into a forecast.
    if not distinct and low.d == high.d then
        return
    end
    local stats = F.Market.priceStats(points)
    if not stats or not U.finite(stats.median) or stats.median <= 0 then
        return
    end
    local _, lowPart = F.Market.slot(low.d * unit)
    local _, highPart = F.Market.slot(high.d * unit)
    if not lowPart or not highPart then
        return
    end
    return {
        low = { p = lowPart, f = low.v / stats.median, observed = true },
        high = { p = highPart, f = high.v / stats.median, observed = true },
        observed = true,
    }
end

function UI.insightFacts(view, h, now, qty, perDay, vendor, points, rateSource)
    local setMetric = view.setMetric
    local timing = h and F.Market.timing(h, now)
    local observed = observedTiming(view, view and view.h or h, now)
    view.timing = timing
    local function gap(f)
        local v = (f or 1) - 1
        return (v < 0 and "−" or "+") .. string.format("%.1f%%", math.abs(v * 100))
    end
    if timing and timing.ready and UI.slotName then
        -- A site pattern can know only the weekday: its slot then has no time of day and read
        -- "Any time" beside a Buy time chart with a clear low and high. The chart's own hours win.
        local low = not timing.low.p and observed and observed.low or timing.low
        local high = not timing.high.p and observed and observed.high or timing.high
        setMetric(1, UI.slotName(low), gap(low.f))
        setMetric(2, UI.slotName(high), gap(high.f))
    elseif timing and timing.flat then
        setMetric(1, L("No clear pattern"))
        setMetric(2, L("No clear pattern"))
    elseif observed and UI.slotName then
        setMetric(1, UI.slotName(observed.low), gap(observed.low.f))
        setMetric(2, UI.slotName(observed.high), gap(observed.high.f))
    else
        setMetric(1, "—")
        setMetric(2, "—")
    end
    if vendor then
        setMetric(3, L("at once"), L("merchant"))
    elseif U.finite(perDay) and perDay > 0 then
        local days = math.max(1, qty or 1) / perDay
        local shown = days < 1 / 24 and "<1 h"
            or days < 1 and string.format("~%d h", math.floor(days * 24 + 0.5))
            or string.format("~%.1f d", days)
        setMetric(3, shown, rateSource)
    else
        setMetric(3, "—")
    end
    local stats = F.Market.priceStats(points)
    if (stats.n or 0) >= 2 and (stats.median or 0) > 0 then
        local swing = (stats.high - stats.low) / 2 / stats.median
        setMetric(4, string.format("±%d%%", math.floor(swing * 100 + 0.5)), L("14 days"))
    else
        setMetric(4, "—")
    end
end

-- Fills `view` (UI.buildInsight) for an item: `o` has key, link, id, source (the line under the
-- name), price (the figure when no market price is known), qty, perDay and vendor.
function UI.fillInsight(view, o, h, now)
    if not view then
        return
    end
    view.siteDemand, view.salesHistory, view.estimate = nil, h, false
    local value = view.metrics[3]
    local white = UI.theme.rgb.white
    value:SetTextColor(white[1], white[2], white[3])
    view.prompt:SetShown(o and o.preview or false)
    view.itemTip.key, view.itemTip.link, view.itemTip.historyID = o and o.key, o and o.link, o and o.id
    view.qty = o and o.qty
    local selected = o and o.key and not o.preview
    local shop = selected and view ~= UI.shopInsight
    view.shopLink:SetShown(shop or false)
    view.sellLink:SetShown(selected and view ~= UI.sellInsight or false)
    view.sellLink:SetPoint("BOTTOMLEFT", view.frame, "BOTTOMLEFT", shop and 24 + view.shopLink.linkWidth or 16, 2)
    view.site, view.siteLabel, view.median, view.localLow = nil, nil, nil, nil
    if not o then
        view.icon:SetTexture(nil)
        view.icon:SetAlpha(0)
        view.name:SetText("")
        view.source:ClearAllPoints()
        view.source:SetPoint("LEFT", view.frame, "LEFT", 16, -10)
        view.source:SetPoint("RIGHT", view.frame, "LEFT", 201, -10)
        view.baseSource = L("Market reference (14 days)")
        view.price:SetText("")
        view.change:SetText("")
        if view.changePill then
            view.changePill:Hide()
        end
        for i in ipairs(view.metrics) do
            view.setMetric(i, "—")
        end
        view.points, view.h, view.now, view.timing = {}, nil, now, nil
        view.emptyText = L("Select an item to see its prices.")
        view.empty:SetText(view.emptyText)
        view.paintView()
        return
    end
    local item = U.parseKey(o.key)
    local id = o.id or item and item.id
    view.icon:SetTexture(id and icon(id))
    view.icon:SetAlpha(id and 1 or 0)
    local rawName = nameOf(o.key, o.link, o.name)
    local title = U.linkName(rawName) or rawName or o.key
    view.name:SetText(title)
    if view.lastTitle ~= title or view.titleSize ~= F.db.settings.textSize then
        view.lastTitle, view.titleSize = title, F.db.settings.textSize
        view.name:SetFontObject(UI.theme.strong("ForeverFlipInsightTitle", 13, UI.theme.rgb.white))
        local measure = view.name.GetUnboundedStringWidth or view.name.GetStringWidth
        if (measure(view.name) or 0) > 135 then
            view.name:SetFontObject(UI.theme.strong("ForeverFlipInsightCompactTitle", 11.25, UI.theme.rgb.white))
        end
    end
    view.source:ClearAllPoints()
    view.source:SetPoint("TOPLEFT", view.name, "BOTTOMLEFT", 0, o.preview and -3 or -4.5)
    view.source:SetPoint("RIGHT", view.name, "RIGHT", o.preview and 6 or 14, 0)
    local imported = UI.localHistory(o.key, h, now)
    local display = imported or h and UI.chartHistory(o.key, h, now)
    local external = display and display.externalDays and next(display.externalDays)
    view.baseSource = imported and L("Auctionator median low")
        or external and L("FF with Auctionator lows")
        or o.source
        or L("Market reference")
    local reference = o.reference or F.Market.marketReference(h, now)
    local current = reference.current and reference.current.price
    local median = reference.combined and reference.combined.median
    view.site = h and o.key and F.Raw.siteQuote(F.Engine.scope(), o.key, h, now)
    if view.site and not imported then
        if U.finite(current) then
            view.localLow = current
        elseif U.finite(median) then
            view.median = median
        end
        if o.market and not external then
            view.siteLabel = (view.localLow or reference.own.n > 0) and L("FF + Site") or L("Site")
        end
    end
    local marketPrice = imported and imported.reference
        or U.finite(current) and current
        or U.finite(median) and median
        or o.price
    view.price:SetText(U.finite(marketPrice) and U.insightMoney(marketPrice) or "")
    local change = reference.current and reference.current.vsMedian
    if not U.finite(change) then
        local trend = reference.trends and reference.trends[3]
        change = trend and trend.change
    end
    if U.finite(change) and math.abs(change) >= 0.0005 then
        local sign = change > 0 and "+" or "−"
        local color = change > 0 and UI.C.good or UI.C.bad
        view.change:SetText(color .. sign .. string.format("%.1f%%", math.abs(change * 100)) .. "|r")
        if view.changePill then
            local c = change > 0 and UI.theme.rgb.green or UI.theme.rgb.red
            view.changePill:SetColorTexture(c[1], c[2], c[3], 0.14)
            view.changePill:Show()
        end
    else
        view.change:SetText("")
        if view.changePill then
            view.changePill:Hide()
        end
    end
    local points = F.Market.dayPrices(h and h.days, now, 14, "m")
    view.points, view.h, view.now = points, display or h, now
    view.emptyText = not display and L("No prices in this range yet.") or nil
    -- A bid, spending limit or crafting cost is not a resale target. Only
    -- use an explicit sale price or the item's usual market price.
    local perDay, sale = o.perDay, o.sale
    if not o.vendor and not perDay and o.key and h and not imported then
        local price = o.sellPrice or F.Market.usual(h)
        if U.finite(price) and price > 0 then
            sale = F.Deals.rateOf(o.key, h, price, now, o.qty)
            if sale.known then
                perDay = sale.perDay
            end
        end
    end
    if not o.vendor and sale and sale.siteAt then
        view.siteDemand = sale
        local tint = sale.stale and UI.theme.rgb.dim or UI.theme.rgb.amber
        value:SetTextColor(tint[1], tint[2], tint[3])
    end
    UI.insightFacts(view, h, now, o.qty, perDay, o.vendor, points, UI.rateSource(sale, true))
    view.estimate = not o.vendor and U.finite(perDay) and perDay > 0 and perDay or false
    view.paintView()
end

-- Strategy pages share Deals' chart controls, including when a scan has no history.
function UI.previewMarket(view, key, price, preview, id, name)
    local now = F.Engine.clock()
    if not key and not id then
        UI.fillInsight(view, nil, nil, now)
        return
    end
    -- The recipe can identify the product before the auction house resolves its market key.
    local h = key and F.Data.market(F.db, F.Engine.scope()).history[key]
    UI.fillInsight(view, {
        key = key,
        id = id,
        name = name or not key and (U.itemInfo(id) or ("item:" .. id)) or nil,
        price = price,
        preview = preview,
        market = true,
        source = preview and L("Preview · market") or L("Market reference"),
    }, h, now)
end

-- The strategy pages share the same four money tiles. Keep the subtitle beside each figure so a
-- zero or an empty table still says what the figure measures. The optional `subtitles` entries are
-- locale keys or functions of the values passed to the callable summary.
function UI.strategySummary(p, labels, subtitles)
    local bar = UI.theme.kpis(p, {
        { "list", L(labels[1]), "blue" },
        { "wallet", L(labels[2]), "info" },
        { "trending-up", L(labels[3]), "green" },
        { "target", L(labels[4]), "amber" },
    }, UI.KPI_HEIGHT)
    bar:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    -- Keep the summary callable for page refreshes while exposing its tiles to diagnostics and
    -- focused UI tests. Lua 5.1 functions cannot carry fields, so use a callable table.
    return setmetatable({ tiles = bar.tiles, bar = bar }, {
        __call = function(_, count, second, third, fourth)
            bar.place()
            local values = { count, second, third, fourth }
            for i = 1, 4 do
                local amount = values[i]
                local subtitle = subtitles and subtitles[i]
                if type(subtitle) == "function" then
                    subtitle = subtitle(count, second, third, fourth)
                elseif subtitle then
                    subtitle = L(subtitle)
                end
                local value = i == 1 and tostring(count) or U.tileMoney(U.finite(amount) and math.max(0, amount) or 0)
                bar.tiles[i]:set(value, nil, subtitle or "")
            end
        end,
    })
end

function UI.updateDealInsight(d, estimate, h, now, preview)
    local view = UI.dealInsight
    if not view then
        return
    end
    if not d then
        UI.fillInsight(view, nil, nil, now)
        return
    end
    local reference = F.Market.marketReference(h, now)
    local known = reference.current and U.finite(reference.current.price)
        or reference.combined and U.finite(reference.combined.median)
    -- No period in the name: the range pills beside it choose 24 hours, 7 or 30 days.
    local source = preview and "Preview · market" or "Market reference"
    if not known then
        source = d.mode == "vendor" and (preview and "Preview · vendor price" or "Vendor price")
            or (preview and "Preview · sell price" or "Suggested sell price")
    end
    UI.fillInsight(view, {
        key = d.key,
        link = d.link,
        id = d.id,
        source = L(source),
        market = known,
        reference = reference,
        preview = preview,
        price = unitExit(d),
        qty = d.qty,
        perDay = estimate and estimate.known and estimate.perDay or nil,
        sale = estimate,
        sellPrice = (d.mode == "flip" or d.mode == "median") and d.exit or nil,
        vendor = d.mode == "vendor",
    }, h, now)
end

local allSwitch = {
    flip = "allFlip",
    median = "allMedian",
    vendor = "allVendor",
    disenchant = "allDisenchant",
    shop = "allShop",
}

local function matchesRoute(d, now, score)
    local s = F.db.settings
    local route = F.Deals.routeOf(d)
    if s[allSwitch[route]] == false or not F.Deals.profileAllows(d) then
        return false
    end
    local cap = tonumber(s.allMaxGold) or 0
    local cost = d.offer and d.offer.cost or d.cost
    if cap > 0 and cost and cost > cap * 10000 then
        return false
    end
    if d.mode ~= "flip" then
        return true
    end
    if s.allHideWeak then
        local h = F.Data.market(F.db, F.Engine.scope()).history[d.key]
        local sale = h and F.Market.saleability(h, d.exit, now)
        if not sale or not sale.known or (sale.pairs or 0) < 2 then
            return false
        end
    end
    local minimum = tonumber(s.allMinSure) or 0
    if minimum <= 0 then
        return true
    end
    local sure = (score or UI.dealSure)(d, now)
    return U.finite(sure) and sure >= minimum
end

function UI.allRoute(d, now, score, ignoreSelection)
    for route in F.Deals.eachRoute(d) do
        if matchesRoute(route, now, score) then
            return route
        end
    end
    if
        not ignoreSelection
        and F.Deals.profileAllows(d)
        and UI.section == "deals"
        and UI.filter == "all"
        and d.key == UI.selected
    then
        return d
    end
end

function UI.matchesAll(d, now, score)
    return UI.allRoute(d, now, score, true) ~= nil
end

-- Whether All shows a strategy at all (Settings -> Deals -> Strategies in All).
function UI.allShows(route)
    return F.db.settings[allSwitch[route]] ~= false
end

function UI.dealsForView(filter, score, actionable)
    local list = F.Deals.visible(filter)
    if not actionable then
        F.Deals.appendReviews(filter, list, UI.allShows)
    end
    if filter ~= "all" then
        return list
    end
    local now, kept = F.Engine.clock(), 0
    for _, d in ipairs(list) do
        local route = UI.allRoute(d, now, score)
        if route then
            kept = kept + 1
            list[kept] = route
        end
    end
    for i = #list, kept + 1, -1 do
        list[i] = nil
    end
    return list
end

-- Chips and the Check all button don't need a copy of the sorted results.
-- One count for a page, the same rows its table lists: the chips, the side menu's Deals badge and
-- the status line all read it, so All never shows fewer than a page it takes in. Returns the
-- count, the review leads among it and, for "all", the checked deals among it.
function UI.dealCount(filter, score, firstOnly)
    local now, count, checked = F.Engine.clock(), 0, 0
    for _, d in ipairs(F.Deals.list) do
        local route = F.Deals.route(d, filter)
        if
            route
            and (filter == "all" and UI.allRoute(d, now, score) or filter ~= "all" and F.Deals.profileAllows(route))
        then
            if firstOnly then
                return 1
            end
            count = count + 1
            if d.verified then
                checked = checked + 1
            end
        end
    end
    if firstOnly then
        return 0, 0
    end
    local reviews = 0
    if filter == "all" then
        local leads = {}
        F.Deals.appendReviews("all", leads, UI.allShows)
        for _, d in ipairs(leads) do
            if UI.allRoute(d, now, score) then
                reviews = reviews + 1
            end
        end
    else
        reviews = F.Deals.appendReviews(filter)
    end
    return count + reviews, reviews, checked
end

function UI.dealChipCounts(relayout, current, score)
    if not (UI.theme and UI.theme.chipCount) then
        return
    end
    local hasReviews = false
    -- The other groups' chips that have a list of their own to count.
    local others = {
        stats = function()
            return #F.Deals.list
        end,
        journal = function()
            return #F.Data.lots(F.Engine.char())
        end,
        ["shop:hidden"] = function()
            return #F.Shopping.blockedKeys()
        end,
        transfer = UI.transferCount,
        crafting = function()
            return F.Scan.last and #F.Crafting.profits() or nil
        end,
        levelling = function()
            local plan = UI.levelling and UI.levelling.plan
            return plan and #plan.steps or 0
        end,
        bids = function()
            return #F.Bids.current()
        end,
        shop = function()
            return #F.Shopping.keys()
        end,
        mybids = function()
            return #F.Bids.mine()
        end,
        auctions = function()
            local n = 0
            for _, a in ipairs(F.Trade.owned or {}) do
                n = n + (a.sold and 0 or 1)
            end
            return n
        end,
        undercuts = function()
            return F.Trade.undercutList and #F.Trade.undercutList() or 0
        end,
    }
    for _, chip in ipairs(UI.chips or {}) do
        local row, id = chip.row, chip.row.id
        local filter = type(id) == "string" and id:match("^deals:(.+)$")
        if filter and filter ~= "shop" then
            local count, reviews
            if filter == UI.filter and current then
                count = #current
            else
                count, reviews = UI.dealCount(filter, score)
                hasReviews = hasReviews or reviews > 0
            end
            UI.theme.chipCount(row, count)
        elseif others[id] then
            local ok, n = pcall(others[id])
            UI.theme.chipCount(row, ok and n or nil)
        end
    end
    if relayout and UI.chips and UI.layoutChips then
        UI.layoutChips(UI.chips)
    end
    return hasReviews
end

local function sortDeals(view, vendor, now, estimate, score)
    local list = UI.dealsForView(UI.filter, score)
    view.hasReviews = UI.dealChipCounts(true, list, score)
    -- The vendor filter has its own columns (Cost instead of Est./day and Sure), so the page uses
    -- one table at a time and the sort and window work on that one.
    UI.showDealTable()
    -- The figures the two layouts share. The general page keeps the columns it always had (Status,
    -- the last one, falls through to the state ranking below); the vendor page has one column fewer
    -- and its fifth is the collection cost, its sixth the profit of one unit (Sells at - Buy at).
    local function sortValue(d)
        local field = UI.dealSort
        local offer = vendor and d.offer or d
        if field == 1 then
            local name = nameOf(d.key, d.link)
            return string.lower(U.linkName(name) or name)
        elseif field == 2 then
            return offer.qty
        elseif field == 3 then
            return unitCost(offer)
        elseif field == 4 then
            return unitExit(d)
        elseif field == 5 then
            -- The profit the column shows: sorting by the expected value (profit times Sure) put a
            -- 271g row above a 580g one, and the column looked unsorted. Sure has its own column.
            return vendor and offer.cost or d.profit
        elseif field == 6 then
            return vendor and (unitExit(d) - unitCost(offer)) or estimate(d).perDay
        elseif field == 7 and not vendor then
            return score(d)
        end
        if F.Deals.search and F.Deals.search.key == d.key then
            return 0
        elseif F.Deals.pending(d.key) then
            return 1
        elseif d.verified and now - d.verified <= F.Deals.FRESH then
            return 2
        elseif d.verified then
            return 3
        end
        return 4
    end
    local batch = F.Deals.batch
    if batch and batch.active and batch.scope == "deals:" .. UI.filter and batch.keySet then
        list = UI.batchRows(list, batch.keySet)
    else
        local values = {}
        for _, d in ipairs(list) do
            values[d.key] = sortValue(d)
        end
        table.sort(list, function(a, b)
            if (not a.review) ~= not b.review then
                return not a.review
            end
            local av, bv = values[a.key], values[b.key]
            if (not vendor and (UI.dealSort == 6 or UI.dealSort == 7)) and (av == nil) ~= (bv == nil) then
                return av ~= nil
            end
            if av == bv then
                return a.key < b.key
            end
            if UI.dealDescending then
                return av > bv
            end
            return av < bv
        end)
    end
    view.setSort(UI.dealSort, UI.dealDescending)
    UI.dealSorted = list -- Check all goes down the page as sorted (UI.order)
    -- Buy first takes the top row of the To vendor table as it is sorted now (F.Trade.runTargets).
    if vendor then
        local order = {}
        for i, d in ipairs(list) do
            order[d.key] = i
        end
        UI.vendorOrder = order
    end
    if UI.dealPage == 1 then
        view.offset, UI.dealPage = 0, nil -- a new filter or sort starts at the top
    end
    if UI.revealDeal then
        for i, d in ipairs(list) do
            if d.key == UI.revealDeal then
                view.offset = i - 1 -- view.window keeps it within the list
            end
        end
        UI.revealDeal = nil
    end
    view.sortedAt, view.sourceCount = now, #F.Deals.list
    return list
end

function UI.refreshDeals(scrolled)
    local now = F.Engine.clock()
    local history = F.Data.market(F.db, F.Engine.scope()).history
    -- Different routes for one item share a key but can differ in price and confidence.
    local estimates, sures, approximate = {}, {}, {}
    local function estimate(d)
        if not estimates[d] then
            estimates[d] = saleEstimate(d, history, now)
        end
        return estimates[d]
    end
    local function score(d)
        -- Even a missing score has a boolean approximation flag.
        if approximate[d] == nil then
            sures[d], approximate[d] = UI.dealSure(d, now)
        end
        return sures[d], approximate[d]
    end
    local view = UI.dealView()
    local vendor = view == UI.vendorTable
    local list = scrolled == view and UI.dealSorted or sortDeals(view, vendor, now, estimate, score)
    -- Check Sure: the selected resale at a price of the player's own. The check is kept by key, so
    -- it stays through a sort and a refresh; it goes with the selection, or when the deal is gone.
    local check
    local selectedDeal = UI.selected and (F.Deals.forPurchase(UI.selected) or F.Deals.review(UI.selected, UI.filter))
    if UI.selected and not selectedDeal then
        dropSelection()
    end
    if UI.dealCheck and (not selectedDeal or selectedDeal.key ~= UI.dealCheck.key) then
        UI.dealCheck = nil
    end
    if UI.dealCheck and not vendor and not selectedDeal.review and selectedDeal.mode == "flip" then
        local result = F.Deals.checkDeal(selectedDeal, UI.dealCheck.price, now)
        if result then
            check = { key = selectedDeal.key, price = UI.dealCheck.price, result = result }
        end
    end
    -- A deal opened from its banner (UI.openNoticeDeal) is scrolled into view once.
    if UI.revealDeal then
        for i, d in ipairs(list) do
            if d.key == UI.revealDeal then
                view.offset = math.max(i - view.size, math.min(view.offset or 0, i - 1))
                break
            end
        end
        UI.revealDeal = nil
    end
    local shown = view.window(list)
    for i, r in ipairs(view.rows) do
        local d = shown[i]
        if d then
            r.icon:SetTexture(icon(d.id))
            local name = nameOf(d.key, d.link)
            -- All lists a lot that pays both ways once, by its better route: the other one is named
            -- beside it (the Resale and To vendor pages each list it with its own figures).
            if (UI.filter or "all") == "all" and d.alt then
                name = name .. " " .. UI.C.good .. L(d.alt.mode == "vendor" and "+ vendor" or "+ resale") .. "|r"
            end
            r.name:SetText(name)
            if vendor then
                -- The whole offer on the shelf, its price a unit, and the money it asks for: a deal
                -- too dear for the purse is still read here (the money of the click is in Cost).
                local o = d.offer or d
                r.cols[1]:SetText(o.qty or 0)
                averageCell(r.cols[2], o)
                sellsAtCell(r.cols[3], d, history)
                priceCell(r.cols[4], o.cost or 0)
                -- One unit, the difference of the two price columns; the line under the table adds
                -- up the whole offers.
                local gain = unitExit(d) - unitCost(o)
                local tint = gain < 0 and UI.theme.rgb.red or UI.theme.rgb.green
                r.cols[5]:SetTextColor(tint[1], tint[2], tint[3])
                r.cols[5]:SetText(rowMoney(gain, U.money))
                r.cols[6]:SetText(dealStatus(d))
                UI.bindDeal(r, d, o, nil, score(d))
            elseif check and check.key == d.key then
                -- The selected resale at the price checked (blue), its figures from F.Deals.checkDeal.
                r.cols[1]:SetText(d.qty)
                averageCell(r.cols[2], d)
                r.cols[3]:SetText(UI.C.info .. rowMoney(check.price, U.money) .. "|r")
                r.cols[4]:SetText(rowMoney(math.floor(check.result.profit + 0.5)))
                r.cols[5]:SetText(estimateText(d, check.result.sale, history[d.key], check.price, now))
                UI.showSure(r, 6, check.result.sure, false, check.result.thin)
                r.cols[7]:SetText(dealStatus(d))
                UI.bindDeal(r, d, nil, check.price, check.result.sure, false, r.cols[5]:GetText(), check.result.sale)
            else
                r.cols[1]:SetText(d.qty)
                averageCell(r.cols[2], d)
                sellsAtCell(r.cols[3], d, history)
                r.cols[4]:SetText(rowMoney(d.profit))
                r.cols[5]:SetText(estimateText(d, estimate(d), history[d.key], d.exit, now))
                local sure, approx = score(d)
                UI.showSure(r, 6, sure, approx)
                r.cols[7]:SetText(dealStatus(d))
                UI.bindDeal(r, d, nil, nil, sure, approx, r.cols[5]:GetText(), estimate(d))
            end
            if d.key == UI.selected then
                r.selected:Show()
            else
                r.selected:Hide()
            end
            r:Show()
        else
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    local insightDeal = selectedDeal or shown[1]
    UI.updateDealInsight(
        insightDeal,
        check and check.result.sale or insightDeal and estimate(insightDeal),
        insightDeal and history[insightDeal.key],
        now,
        selectedDeal == nil and insightDeal ~= nil
    )
    if scrolled == view then
        return
    end
    -- The totals: the vendor page counts the whole offers on the shelf (what is on offer, not only
    -- what the purse covers), every other page the deals as its rows buy them.
    local t = UI.dealTotals(list, now, vendor, score)
    local cost, known = t.cost, t.known
    local qualified, reviews = t.qualified, #list - t.qualified
    UI.onlyReviews = qualified == 0 and reviews > 0
    local totals = ""
    -- Losses remain in the rows and the breakdown under Expected.
    local shownProfit, shownExpected = t.positiveProfit, t.positiveExpected
    if #list > 0 then
        totals = L("  •  ") .. string.format(L("all: cost %s  •  profit %s"), U.money(cost), U.money(shownProfit))
        if not vendor and known > 0 and math.floor(shownExpected) < shownProfit then
            totals = totals .. string.format(L("  •  expected %s"), U.money(math.floor(shownExpected + 0.5)))
        end
    end
    UI.pageText:SetText(string.format(L("Deals: %d"), qualified) .. totals)
    if UI.kpis then
        UI.kpis.place()
        local rgb, tiles = UI.theme.rgb, UI.kpis.tiles
        -- The model's lines under the figures: how many were checked and still hold, the share of the
        -- money on hand, the return, and what Expected means.
        local checked, ready = 0, 0
        for _, d in ipairs(list) do
            if d.verified then
                checked = checked + 1
                if now - d.verified <= (F.Deals.FRESH or 300) then
                    ready = ready + 1
                end
            end
        end
        tiles[1].label:SetText(UI.theme.caps(L(UI.onlyReviews and "For review" or "Deals")))
        if UI.onlyReviews then
            tiles[1]:set(tostring(reviews), rgb.amber, L("No qualifying deals"))
        else
            tiles[1]:set(
                tostring(qualified),
                nil,
                reviews > 0 and string.format(L("%d ready • %d to review"), ready, reviews)
                    or string.format(L("%d checked • %d ready"), checked, ready)
            )
        end
        costAndProfit(tiles, cost, shownProfit, vendor)
        local ev = math.floor(shownExpected + 0.5)
        tiles[4]:set(
            known > 0 and U.tileMoney(ev) or "—",
            nil,
            UI.expectedCaption(t, vendor and "based on vendor prices" or "profit weighted by Sure")
        )
        local note = UI.expectedNote(t)
        if note ~= tiles[4].note then
            tiles[4].note = note
            UI.tip(tiles[4], "Expected", note, "ANCHOR_TOP")
        end
    end
    local empty = view.empty
    local reviewSettings = false
    if #list == 0 then
        if UI.filter == "all" and #F.Deals.list > 0 then
            local s = F.db.settings or {}
            local cap = tonumber(s.allMaxGold) or 0
            local sure = tonumber(s.allMinSure) or 0
            local capText = cap > 0 and U.money(math.floor(cap * 10000 + 0.5)) or L("no limit")
            local sureText = sure > 0 and (UI.pct(sure) .. "%") or L("no limit")
            empty:SetText(
                L("No deals match the filters for All. Choose a strategy or adjust Settings.")
                    .. "\n"
                    .. string.format(
                        L(
                            "Active All limits   ·   maximum cost %s   ·   minimum Sure %s   ·   sparse sales hidden %s"
                        ),
                        capText,
                        sureText,
                        s.allHideWeak and L("yes") or L("no")
                    )
            )
        elseif UI.filter == "disenchant" and (not F.Scan.busy() or F.Disenchant.status(true)) then
            empty:SetText(UI.noDisenchantText())
        elseif UI.filter == "median" and F.Deals.medianOff() then
            empty:SetText(UI.noMedianText())
        elseif F.Scan.busy() then
            empty:SetText(L("The full scan is being processed. Deals appear when it ends."))
        elseif not F.Scan.last then
            empty:SetText(
                L(
                    "Press Full scan to compare vendor prices, resale, Market reset and your shopping list.\nResale uses sales observed between scans. Open each strategy to see its offers.\nThe next Full scan is normally ready in 15 min 20 s. Use Quick scan while you wait."
                )
            )
        elseif UI.filter == "median" then
            empty:SetText(UI.noMedianText(F.Scan.last.stats))
        elseif vendor or UI.filter == "flip" then
            reviewSettings = true
            empty:SetText((vendor and UI.noVendorText or UI.noResaleText)(F.Scan.last.stats))
        else
            empty:SetText(L("No deals available. Quick scan checks current prices."))
        end
        view.showEmpty()
    else
        empty:Hide()
    end
    if reviewSettings or (view.profitSettings and view.profitSettings:IsShown()) then
        UI.dealSettingsLinks(view, vendor, reviewSettings)
    end
    local d, op = selectedDeal, F.Trade.op
    local risk, change, falling
    if
        op
        and op.dealSelection
        and (op.state == "quote" or op.state == "quoted")
        and not F.Trade.matchesQuote(UI.selected)
    then
        F.Trade.cancel()
        op = nil
    end
    if d then
        local lines = UI.dealDetail(d, estimate(d), history[d.key], now)
        lines[#lines + 1] = UI.saleLine(d.key, d.id)
        local lost, sold, got = F.Advisor.record(d.key)
        if lost then
            local warning = string.format(
                L("This item has lost you %s so far (%d sold of %d bought)."),
                U.money(math.floor(lost + 0.5)),
                sold,
                got
            )
            table.insert(lines, 1, UI.C.bad .. warning .. "|r")
        end
        if check and check.key == d.key then
            local first = UI.checkLines(check.result)
            for _, line in ipairs(lines) do
                first[#first + 1] = line
            end
            lines = first
        end
        if d.provisional then
            local warning = d.browseUnit
                    and string.format(
                        L("Lowest price %s. Quantity and profit await verification."),
                        U.money(d.browseUnit)
                    )
                or L("Price only. Check the exact listings before buying.")
            table.insert(lines, 1, UI.C.warn .. warning .. "|r")
        end
        local sellers, uncertain = F.Sellers.details(d)
        if uncertain then
            table.insert(
                lines,
                d.review and #lines + 1 or 1,
                UI.C.warn .. L("Seller uncertain. The auction house may choose the supplier.") .. "|r"
            )
        end
        if #sellers > 0 then
            lines[#lines + 1] = table.concat(sellers, ", ")
        end
        if d.checkFailed then
            table.insert(lines, 1, UI.C.warn .. L("No complete reply. Use Check price to retry.") .. "|r")
        end
        risk, change, falling = UI.purchaseRisk(d, op, history[d.key], now)
        if risk then
            table.insert(lines, 1, risk)
            table.insert(lines, falling and 1 or 2, change)
        end
        UI.ignoreSeller:SetEnabled(#sellers > 0)
        UI.dealBox.set(lines, d.key)
    else
        UI.ignoreSeller:SetEnabled(false)
        local lines = UI.onlyReviews and (vendor or UI.filter == "flip") and UI.reviewLines(vendor) or {}
        local line
        if UI.filter == "all" and view.hasReviews then
            line = L("Select an item")
                .. "  ·  "
                .. L("All lists each item once. Open Resale and To vendor to see additional offers for review.")
        elseif reviews == 0 then
            line = L("Select a deal. Its price is checked on the auction house before you can buy.")
        elseif vendor then
            line = L("Select an item to check the current price. Totals exclude offers marked for review.")
        else
            line = L("Profit is based on asking prices. Review rows are excluded from totals and buying.")
            if #lines == 0 then
                line = L("Select an item") .. "  ·  " .. line
            end
        end
        lines[#lines + 1] = line
        UI.dealBox.set(lines, lines[1])
    end
    UI.checkButton:SetEnabled(d ~= nil and not F.Deals.pending(d.key) and not F.Trade.busy() and not F.Scan.blocking())
    UI.ignoreButton:SetEnabled(d ~= nil)
    -- The price box starts at the deal's own Sells at; Reset puts it back.
    local canCheck = not vendor and d ~= nil and not d.review and d.mode == "flip"
    local typing = UI.dealCheckPrice.HasFocus and UI.dealCheckPrice:HasFocus()
    if not canCheck then
        if not typing then
            UI.dealCheckPrice:SetText("")
        end
        UI.dealCheckFor = nil
    elseif not check and UI.dealCheckFor ~= d.key and not typing then
        UI.dealCheckPrice:SetText(U.plainMoney(unitExit(d)))
        UI.dealCheckFor = d.key
    end
    UI.dealCheckButton:SetEnabled(canCheck)
    UI.dealCheckReset:SetEnabled(check ~= nil)
    UI.refreshRun()
    UI.pageText:Hide()
    UI.pageHover:Hide()
    UI.confirmButton:SetEnabled(op ~= nil and op.state == "quoted" and F.Trade.matchesQuote(UI.selected))
    UI.cancelButton:SetEnabled(op ~= nil and (op.state == "quote" or op.state == "quoted"))
    local caption, ready = UI.buyState(d, UI.onlyReviews)
    UI.buyButton:SetText(caption)
    UI.buyButton:SetEnabled(ready)
    local fs = UI.buyButton.GetFontString and UI.buyButton:GetFontString()
    local shown = fs and fs.GetStringWidth and fs:GetStringWidth() or 0
    UI.buyButton:SetWidth(math.max(156, math.ceil(shown) + 24))
    local run = F.Trade.run
    local buying = run and run.key and F.Deals.forPurchase(run.key, "vendor") or d
    local each, total, previous, war = UI.purchaseSummary(buying, op)
    local price = UI.dealPrice
    price:SetShown(each ~= nil)
    if each then
        price.detail = each .. "\n" .. total .. (previous and "\n" .. previous or "") .. (war and "\n" .. war or "")
        if risk then
            price.detail = price.detail
                .. "\n"
                .. risk
                .. "\n"
                .. change
                .. "\n"
                .. L("The deposit is refunded on sale and lost once on expiry or cancellation.")
        end
        local function fit(label, line, suffix)
            label:SetText(line .. (suffix and "  ·  " .. suffix or ""))
            if suffix and label:IsTruncated() then
                label:SetText(line)
            end
        end
        fit(price.each, each, war and UI.C.warn .. L("Price war") .. "|r")
        fit(price.total, UI.C.gold .. total .. "|r", previous)
        if GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(price) then
            GameTooltip:SetText(price.detail, 1, 1, 1, 1, true)
        end
    end
    local vendorReview = vendor and d and d.review
    local approve = vendorReview and d.profit > 0 and not run and not op
    local approveReady = approve and UI.common.canApprove(d)
    -- A vendor review is read-only until its exact check is complete.  Hide
    -- the inactive Buy/Review-only button for that state and put the one-use
    -- approval in its primary slot once it can actually be pressed.
    UI.buyButton:SetShown(not vendorReview and not UI.runButton:IsShown())
    UI.approveVendor:SetShown(approveReady and true or false)
    UI.approveVendor:SetEnabled(approveReady and true or false)
    UI.fastCheck:SetShown(
        not approve
            and not each
            and not run
            and not op
            and not F.Deals.stoppingWork()
            and F.Deals.canBulk("deals:" .. UI.filter, #list)
    )
    UI.fastCheck:SetEnabled(F.AH.isOpen() and not F.Scan.blocking() and not F.Trade.busy())
end

-- What a planned entry waits for, in its Status cell (F.Shopping.waiting).
local PARTS = { "night", "morning", "day", "evening" }
function UI.shopWaitText(why, arg)
    local text = why == "hours" and string.format(L("waits until %02d:00"), arg or 0)
        or why == "best" and string.format(L("waits for the %s"), L(PARTS[arg] or "day"))
        or why == "budget" and L("budget spent")
        or why == "today" and L("today's buys made")
        or L("waiting")
    return UI.C.soft .. text .. "|r"
end

-- The purchase plan of the selected entry: hours, its cheapest time of day, a budget, buys a day.
function UI.createShopPlanner(p)
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, UI.PAGE_FOOT + UI.PAGE_GAP)
    f:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, UI.PAGE_FOOT + UI.PAGE_GAP)
    f:SetHeight(UI.DEAL_DETAIL)
    f:SetFrameLevel((p:GetFrameLevel() or 1) + 20)
    UI.theme.panel(f, UI.theme.rgb.panel, UI.theme.rgb.line)
    f:EnableMouse(true)
    f:Hide()
    UI.shopPlanner = f
    f.title = text(f, "GameFontHighlight")
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -12)
    local function label(caption, x, y)
        local fs = text(f, "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        fs:SetText(L(caption))
        return fs
    end
    local function box(width, anchor)
        local e = editbox(f, width)
        e:ClearAllPoints()
        e:SetPoint("LEFT", anchor, "RIGHT", 8, 0)
        e:SetHeight(UI.PAGE_ROW)
        return e
    end
    local between = label("Buy between", 16, -48)
    f.from = box(40, between)
    f.from:SetNumeric(true)
    f.from:SetMaxLetters(2)
    local andLabel = text(f, "GameFontHighlightSmall")
    andLabel:SetPoint("LEFT", f.from, "RIGHT", 8, 0)
    andLabel:SetText(L("and"))
    f.to = box(40, andLabel)
    f.to:SetNumeric(true)
    f.to:SetMaxLetters(2)
    local hours = text(f, "GameFontHighlightSmall")
    hours:SetPoint("LEFT", f.to, "RIGHT", 6, 0)
    hours:SetText(L("h, your computer's time"))
    local budget = label("Budget for the item", 360, -48)
    f.budget = box(110, budget)
    local perDay = label("Buys a day", 16, -88)
    f.perDay = box(40, perDay)
    f.perDay:SetNumeric(true)
    f.perDay:SetMaxLetters(3)
    f.best = button(f, "Only at its cheapest time of day", 250, function()
        f.bestOn = not f.bestOn
        UI.theme.variant(f.best, f.bestOn and "cell-on" or "cell", true)
    end)
    f.best:SetPoint("LEFT", f.perDay, "RIGHT", 24, 0)
    f.state = text(f, "GameFontHighlightSmall")
    f.state:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 14)
    f.state:SetPoint("RIGHT", f, "RIGHT", -330, 0)
    f.state:SetJustifyH("LEFT")
    f.save = button(f, "Save plan", 104, function()
        local key = f.key
        if not key then
            return
        end
        local plan = UI.common.readPlan(f.from, f.to, f.budget, f.perDay)
        if not plan then
            return
        end
        plan.best = f.bestOn or nil
        if not F.Shopping.setPlan(key, plan) then
            return
        end
        UI.shopPlanOpen = nil
        F.Engine.notify("saved")
        UI.refresh()
    end)
    UI.theme.variant(f.save, "primary", true)
    f.save:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 10)
    f.clear = button(f, "No plan", 96, function()
        if f.key then
            F.Shopping.setPlan(f.key, nil)
        end
        UI.shopPlanOpen = nil
        UI.refresh()
    end)
    f.clear:SetPoint("RIGHT", f.save, "LEFT", -8, 0)
    f.close = button(f, "Close", 80, function()
        UI.shopPlanOpen = nil
        UI.refresh()
    end)
    f.close:SetPoint("RIGHT", f.clear, "LEFT", -8, 0)
end

-- Fills the planner with the selected entry's plan when it opens (or the entry changes).
function UI.refreshShopPlanner()
    local f, key = UI.shopPlanner, UI.shopSelected
    local e = key and not UI.shopHidden and F.Shopping.saved(key)
    local open = UI.shopPlanOpen and e and true or false
    f:SetShown(open)
    if UI.shopInsight and UI.shopInsight.frame then
        UI.shopInsight.frame:SetShown(not open)
    end
    UI.shopPlanButton:SetEnabled(e and true or false)
    if not open then
        f.key = nil
        return
    end
    f.title:SetText(string.format(L("Purchase plan: %s"), nameOf(key, nil, e.name)))
    local p = e.plan or {}
    if f.key ~= key then
        f.key = key
        f.from:SetText(p.from and tostring(p.from) or "")
        f.to:SetText(p.to and tostring(p.to) or "")
        f.budget:SetText(p.budget and U.plainMoney(p.budget) or "")
        f.perDay:SetText(p.perDay and tostring(p.perDay) or "")
        f.bestOn = p.best == true
        UI.theme.variant(f.best, f.bestOn and "cell-on" or "cell", true)
    end
    local lines = {}
    if p.budget then
        lines[#lines + 1] = string.format(L("Spent %s of %s"), U.money(p.spent or 0), U.money(p.budget))
    end
    if p.perDay then
        local today = p.day == math.floor(F.Engine.clock() / 86400) and p.today or 0
        lines[#lines + 1] = string.format(L("%d of %d buys today"), today, p.perDay)
    end
    local waits, opens = F.Shopping.waiting(key)
    lines[#lines + 1] = waits and UI.shopWaitText(waits, opens) or UI.C.good .. L("may be bought now") .. "|r"
    f.state:SetText(table.concat(lines, "   ·   "))
end

-- Shopping list page
local SHOP_ROWS = 10 -- the model: 31 + 10 x 35 under the item field, over the chart and the buttons
function UI.createShop(p)
    -- The model's page: the item field on top (with the price and quantity it is bought at), the
    -- list, the chart of the selected item, and Export, Import ... Ignore item, Remove, Add.
    UI.shopItem = UI.inputRow(p, "Item name, e.g. Silk Cloth")
    -- Narrow price and quantity boxes leave the item field most of the row.
    UI.shopQty = editbox(p, 60)
    UI.shopQty:ClearAllPoints()
    UI.shopQty:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    UI.shopQty:SetHeight(UI.PAGE_ROW)
    UI.shopMax = editbox(p, 96)
    UI.shopMax:ClearAllPoints()
    UI.shopMax:SetPoint("RIGHT", UI.shopQty, "LEFT", -8, 0)
    UI.shopMax:SetHeight(UI.PAGE_ROW)
    -- The empty list starts with a single full-width field. Keep both
    -- precise inputs available for a new entry or a retained custom limit.
    local function layoutEntry()
        local expanded = UI.shopItem:GetText() ~= "" or UI.shopQty:GetText() ~= "" or UI.shopMax:GetText() ~= ""
        UI.shopQty:SetShown(expanded and not UI.shopHidden)
        UI.shopMax:SetShown(expanded and not UI.shopHidden)
        -- Add stands at the end of the field's row, the price and quantity between them once typed.
        if UI.shopAdd then
            UI.shopQty:ClearAllPoints()
            UI.shopQty:SetPoint("TOPRIGHT", UI.shopAdd, "TOPLEFT", -8, 0)
            UI.shopQty:SetHeight(UI.PAGE_ROW)
            UI.hiddenItem:SetPoint("TOPRIGHT", UI.shopAdd, "TOPLEFT", -8, 0)
        end
        if expanded then
            UI.shopItem:SetPoint("TOPRIGHT", UI.shopMax, "TOPLEFT", -8, 0)
        else
            UI.shopItem:SetPoint(
                "TOPRIGHT",
                UI.shopAdd or p,
                UI.shopAdd and "TOPLEFT" or "TOPRIGHT",
                UI.shopAdd and -8 or 0,
                0
            )
        end
        -- Both fields resolve their right anchors only after the parent
        -- receives the scrolled page width. Refresh after changing it.
        local entry = UI.shopHidden and UI.hiddenItem or UI.shopItem
        if entry and entry.fitSearch then
            entry.fitSearch()
        end
    end
    UI.layoutShopEntry = layoutEntry
    function UI.shopItem:onEntryChanged()
        UI.shopDraft = nil
        layoutEntry()
        if UI.shopSuggest then
            UI.shopSuggest(self)
        end
        UI.shopIgnore:SetEnabled(UI.shopSelected ~= nil or self:GetText() ~= "")
    end
    UI.hiddenItem = UI.inputRow(p, "Item name to hide, e.g. Copper Ore")
    for _, pair in ipairs({ { UI.shopMax, "Up to: 1s" }, { UI.shopQty, "Qty: 20" } }) do
        local e = pair[1]
        local ghost = e:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        ghost:SetPoint("LEFT", e, "LEFT", 6, 0)
        ghost:SetText(L(pair[2]))
        if UI.theme and UI.theme.face then
            ghost:SetFontObject(UI.theme.face("ForeverFlipFieldHint", 12, UI.theme.rgb.dim))
        end
        local function paint()
            ghost:SetShown((e:GetText() or "") == "" and not (e.HasFocus and e:HasFocus()))
        end
        e:HookScript("OnTextChanged", paint)
        e:HookScript("OnEditFocusGained", paint)
        e:HookScript("OnEditFocusLost", paint)
        paint()
    end
    UI.tip(
        UI.shopMax,
        "Up to",
        "The most you pay for one: a price (12g 50s) or a share of the usual price (80%). Empty: 1s."
    )
    local list = UI.pageList(p, UI.PAGE_ROW + UI.PAGE_GAP, true, UI.PAGE_FOOT)
    UI.createShoppingActions(p, list)
    UI.shopTable = table_(
        list,
        {
            { "Name" },
            { "Price range", 132 },
            { "Qty", 53 },
            { "Cheapest", 102, nil, "The cheapest lot seen today; - when the item was not scanned today." },
            { "Status", 158 },
            { "Vendor buy", 111, nil, "What a merchant charges per unit. A tilde marks an estimate." },
            { "Craft", 98, nil, "Estimated material cost per unit. Select the item to see its ingredients." },
        },
        SHOP_ROWS,
        function(_, key)
            UI.selectShopping(key)
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.watchTable = UI.shopTable
    UI.hiddenTable = table_(
        list,
        {
            { "Name" },
            { "From", 194.7 },
            { "Cheapest", 297.9 },
            { "Usual", 212 },
        },
        SHOP_ROWS,
        function(row)
            UI.shopSelected = UI.shopSelected ~= row.key and row.key or nil
            UI.refresh()
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.hiddenTable.show(false)
    UI.shopInsight = UI.buildInsight(p, UI.PAGE_FOOT + UI.PAGE_GAP)
    -- What the page is for, on hover of its buttons (the model has no line of text for it).
    UI.shopText = text(p, "GameFontHighlightSmall")
    UI.shopText:Hide()
    UI.shopAdd = button(p, "Add", 90, function()
        if UI.shopHidden then
            local typed = UI.hiddenItem:GetText()
            F.Engine.notify("looking")
            F.Shopping.find(typed, function(found, name, message)
                if not found then
                    return F.Engine.notify(message)
                end
                if not F.Shopping.blocked(found) then
                    local saved = F.Shopping.saved(found)
                    if saved then
                        F.Shopping.remove(found)
                    end
                    F.Shopping.block(found, name, saved or "here")
                end
                if UI.hiddenItem:GetText() == typed then
                    UI.hiddenItem:SetText("")
                end
                F.Engine.notify("saved")
            end)
            return
        end
        UI.common.addShoppingRule()
    end)
    -- The selected entry (or the item in the field) on the ignore list: it never becomes a deal.
    -- Add sits beside the field it adds from (the page's one primary action), not in the footer.
    UI.shopAdd.labelHeight = UI.PAGE_ROW
    UI.shopAdd:SetSize(96, UI.PAGE_ROW)
    UI.shopAdd:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    UI.theme.variant(UI.shopAdd, "primary", true)
    UI.shopItem:SetScript("OnEnterPressed", function(self)
        if UI.shopSuggestPick and UI.shopSuggestPick() then
            return
        end
        self:ClearFocus()
        UI.shopAdd:Click()
    end)
    if UI.shopSuggestKeys then
        UI.shopSuggestKeys(UI.shopItem, p)
    end
    UI.hiddenItem:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        UI.shopAdd:Click()
    end)
    UI.shopIgnore = button(p, "Ignore item", 95, function()
        local key = UI.shopSelected
        if key and F.Shopping.saved(key) then
            local e = F.Shopping.saved(key)
            F.Shopping.remove(key)
            F.Shopping.block(key, e.name or nameOf(key), e)
            UI.shopSelected = nil
            F.Engine.notify("saved")
            return
        end
        F.Engine.notify("looking")
        F.Shopping.find(UI.shopItem:GetText(), function(found, name, message)
            if not found then
                F.Engine.notify(message)
                return
            end
            F.Shopping.block(found, name)
            UI.shopItem:SetText("")
            F.Engine.notify("saved")
        end)
    end)
    UI.shopRemove = button(p, "Remove", 90, function()
        if UI.shopSelected then
            if not UI.shopHidden and F.Shopping.saved(UI.shopSelected) then
                F.Shopping.remove(UI.shopSelected)
            else
                F.Shopping.unblock(UI.shopSelected, true)
                F.Deals.verify(UI.shopSelected)
            end
            UI.shopSelected = nil
        end
    end)
    UI.shopRemoveAll = button(p, "Remove all", 104, function()
        local n = #F.Shopping.keys()
        if n == 0 or not StaticPopupDialogs or not StaticPopup_Show then
            return
        end
        StaticPopupDialogs.FOREVERFLIP_SHOP_CLEAR = {
            text = string.format(L("Remove all %d items from the shopping list?"), n),
            button1 = L("Remove all"),
            button2 = L("Cancel"),
            OnAccept = function()
                F.Shopping.removeAll()
                UI.shopSelected = nil
                F.Engine.notify("saved")
                UI.refresh()
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
        UI.popup("FOREVERFLIP_SHOP_CLEAR", true)
    end)
    UI.shopExport = button(p, "Export", 90, function()
        UI.showText(L("Shopping list as text: press Ctrl+C to copy."), F.Shopping.export())
    end)
    UI.shopImport = button(p, "Import", 90, function()
        UI.showText(L("Paste a shopping list (Ctrl+V), then press Import."), "", function(value)
            UI.previewShopping(F.Shopping.preview(value))
            return true
        end)
    end)
    UI.shopAuctionator = button(p, "From Auctionator", 144, UI.auctionatorShopping)
    UI.shopDrafts = button(p, "Drafts", 90, function()
        if UI.lastShoppingPreview then
            UI.previewShopping(UI.lastShoppingPreview)
        end
    end)
    UI.hiddenRefresh = button(p, "Refresh", 90, function()
        UI.refreshShop()
    end)
    -- The selected entry's purchase plan (F.Shopping.setPlan), over the chart while it is open.
    UI.shopPlanButton = button(p, "Plan", 90, function()
        UI.shopPlanOpen = not UI.shopPlanOpen and UI.shopSelected ~= nil or nil
        UI.refresh()
    end)
    UI.tip(
        UI.shopPlanButton,
        "Plan",
        "When the selected item may be bought: between set hours, only at its cheapest time of day, within a total budget or a number of buys a day. Outside its plan it is not offered and makes no alert.",
        "ANCHOR_TOP"
    )
    UI.createShopPlanner(p)
    UI.hiddenRemove = button(p, "Remove", 90, function()
        if UI.shopHidden and UI.shopSelected then
            F.Shopping.unblock(UI.shopSelected)
            UI.shopSelected = nil
            UI.refresh()
        end
    end)
    local function buttons()
        UI.shopRemove:SetText(L(UI.shopHidden and "Show again" or "Remove"))
        if UI.shopHidden then
            UI.shopRemoveAll:Hide()
            UI.shopPlanButton:Hide()
            UI.buttonRow(p, { UI.hiddenRefresh }, { UI.shopRemove, UI.hiddenRemove })
            UI.shopRemove:resetLabel()
            UI.shopRemove:SetWidth(math.max(95, math.ceil(UI.labelWidth(UI.shopRemove)) + 20))
            UI.shopRemove:fitLabel()
            UI.theme.footerButton(UI.hiddenRefresh, "first")
            UI.theme.footerButton(UI.hiddenRemove, "secondLast")
        else
            local left = { UI.shopExport, UI.shopImport, UI.shopPlanButton }
            if UI.shopAuctionator:IsShown() then
                left[#left + 1] = UI.shopAuctionator
            end
            if UI.shopDrafts:IsShown() then
                left[#left + 1] = UI.shopDrafts
            end
            UI.shopRemoveAll:Show()
            UI.shopPlanButton:Show()
            UI.buttonRow(p, left, { UI.shopIgnore, UI.shopRemoveAll, UI.shopRemove })
            UI.theme.footerButton(UI.shopExport, "first")
            UI.theme.footerButton(UI.shopImport, "second")
            UI.theme.footerButton(UI.shopIgnore, "thirdLast")
        end
        UI.theme.footerButton(UI.shopRemove, UI.shopHidden and "thirdLast" or "secondLast")
        -- Add is in the entry row: the footer's last button keeps the plain look.
        local last = UI.shopHidden and UI.hiddenRemove or UI.shopRemove
        UI.theme.variant(last, nil, true)
        UI.theme.footerButton(last, "secondLast")
        UI.layoutShopEntry()
    end
    UI.layoutShopButtons = buttons
    buttons()
    F.Compat.onInsertLink(function(link)
        if UI.shopHidden and UI.hiddenItem.HasFocus and UI.hiddenItem:HasFocus() then
            UI.hiddenItem:SetText(link)
            return
        end
        if UI.shopItem and UI.shopItem.HasFocus and UI.shopItem:HasFocus() then
            UI.shopItem:SetText(link)
        end
    end)
end

-- The sidebar, row status and login notice use the same inclusive limits.
local function shoppingQuote(key, history, now, maximum, minimum)
    local cheap = F.Shopping.cheapest(key, history, now)
    local deal = F.Shopping.savedDeal(key)
    local live = deal and deal.verified and now - deal.verified <= F.Deals.FRESH
    return cheap, live or F.Shopping.inRange(cheap, minimum, maximum), live
end

function UI.shoppingMatches()
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local now, count = F.Engine.clock(), 0
    for _, key in ipairs(F.Shopping.keys()) do
        local _, match = shoppingQuote(key, history, now, F.Shopping.maxPrice(key), F.Shopping.saved(key).min)
        if match then
            count = count + 1
        end
    end
    return count
end

function UI.refreshShop()
    local active = UI.shopHidden and UI.hiddenTable or UI.watchTable
    if UI.shopTable ~= active then
        UI.shopTable.show(false)
        UI.shopTable = active
        active.offset = 0
        active.show(true)
        UI.layoutShopButtons()
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local rows = {}
    for _, key in ipairs(not UI.shopHidden and F.Shopping.keys() or {}) do
        local e = F.Shopping.saved(key)
        local max = F.Shopping.maxOf(e, key)
        rows[#rows + 1] = { key = key, name = e.name, min = e.min, max = max, qty = e.qty, percent = e.percent }
    end
    for _, b in ipairs(UI.shopHidden and F.Shopping.blockedKeys() or {}) do
        local origin = type(b.origin) == "table" and "Shopping list" or b.origin == "here" and "Added here" or "Deals"
        rows[#rows + 1] = {
            key = b.key,
            name = b.name,
            blocked = true,
            origin = L(origin),
            usual = F.Market.usual(history[b.key]),
        }
    end
    local now = F.Engine.clock()
    if not UI.shopHidden and UI.shopSelected and not F.Shopping.saved(UI.shopSelected) then
        UI.shopSelected = nil
    end
    local context = not UI.shopHidden and #rows > 0 and F.Shopping.sourceContext() or nil
    UI.refreshShoppingActions(not UI.shopHidden and UI.shopSelected or nil, history, context)
    for _, e in ipairs(rows) do
        local cheap, match, live = shoppingQuote(e.key, history, now, e.max, e.min)
        e.live = live
        e.cheap = cheap
        e.state = e.blocked and 4 or match and 1 or not cheap and 3 or 2
    end
    if not UI.shopTable.sortIndex then
        table.sort(rows, function(a, b)
            return (a.name or a.key):lower() < (b.name or b.key):lower()
        end)
    end
    rows = UI.shopTable.sort(rows, function(e, column)
        if e.blocked then
            return ({ nameOf(e.key, nil, e.name), e.origin, e.cheap, e.usual })[column]
        end
        if column >= 6 then
            e.source = F.Shopping.sources(e.key, history, context)
            return column == 6 and e.source.merchant or column == 7 and e.source.craft or nil
        end
        return ({ nameOf(e.key, nil, e.name), e.max, e.qty, e.cheap, e.state })[column]
    end)
    rows = UI.revealShoppingRow(rows)
    for i, r in ipairs(UI.shopTable.rows) do
        local e = rows[i]
        if e then
            local item = U.parseKey(e.key)
            UI.bindRowItem(r, e.key)
            r.icon:SetTexture(icon(item and item.id))
            r.name:SetText(nameOf(e.key, nil, e.name))
            local cheap = e.cheap and rowMoney(e.cheap) or "-"
            if e.blocked then
                r.cols[1]:SetText(e.origin)
                r.cols[2]:SetText(cheap)
                r.cols[3]:SetText(e.usual and rowMoney(e.usual) or "-")
            else
                local max = e.max and e.max > 0 and rowMoney(e.max) or "-"
                if e.max and e.max >= 10000 and e.max % 100 ~= 0 then
                    max = U.plainMoney(e.max):gsub(" ", "")
                end
                local limit = e.percent and e.percent .. "% " .. max or max
                if e.min then
                    limit = U.plainMoney(e.min):gsub(" ", "")
                        .. "–"
                        .. (e.percent and e.percent .. "%" or U.plainMoney(e.max):gsub(" ", ""))
                end
                r.cols[1]:SetText(limit)
                r.cols[2]:SetText(e.qty or L("any"))
                r.cols[3]:SetText(cheap)
                local waits, opens = F.Shopping.waiting(e.key)
                r.cols[4]:SetText(
                    waits and UI.shopWaitText(waits, opens)
                        or F.Deals.pending(e.key) and L("checking...")
                        or e.live and UI.C.good .. L("for sale now") .. "|r"
                        or not e.cheap and UI.C.dim .. L("not on sale") .. "|r"
                        or e.min and e.cheap < e.min and L("below your minimum")
                        or e.max and e.max > 0 and (e.state == 1 and UI.C.good .. L("at your price") .. "|r" or L(
                            "above your price"
                        ))
                        or L("watching")
                )
                local source = e.source or F.Shopping.sources(e.key, history, context)
                r.cols[5]:SetText(
                    source.merchant and (source.estimated and "~" or "") .. rowMoney(source.merchant) or "—"
                )
                r.cols[6]:SetText(source.craft and "~" .. rowMoney(math.ceil(source.craft)) or "—")
            end
            if e.key == UI.shopSelected then
                r.selected:Show()
            else
                r.selected:Hide()
            end
            r:Show()
        else
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    local empty = UI.shopTable.empty
    if #rows == 0 then
        empty:SetText(
            L(
                "Add an item and your maximum price per unit. Select its row to check auction prices, compare sources and buy."
            )
        )
        empty:Show()
    else
        empty:Hide()
    end
    UI.shopText:SetText(
        L(
            "Ignored items (Ignore item here or on a deal) are listed here too: they never become deals. Select one and press Remove to stop ignoring it."
        )
    )
    for _, w in ipairs({ UI.shopItem, UI.shopIgnore, UI.shopImport, UI.shopExport }) do
        w:SetShown(not UI.shopHidden)
    end
    UI.shopAuctionator:SetShown(not UI.shopHidden and #F.Compat.auctionatorLists() > 0)
    UI.shopDrafts:SetShown(not UI.shopHidden and UI.lastShoppingPreview ~= nil)
    UI.layoutShopButtons()
    UI.layoutShopEntry()
    UI.hiddenItem:SetShown(UI.shopHidden)
    UI.hiddenRefresh:SetShown(UI.shopHidden)
    UI.hiddenRemove:SetShown(UI.shopHidden)
    UI.hiddenRemove:SetEnabled(UI.shopSelected ~= nil)
    UI.shopRemove:SetEnabled(UI.shopSelected ~= nil)
    UI.shopRemoveAll:SetEnabled(not UI.shopHidden and F.Shopping.keys()[1] ~= nil)
    UI.refreshShopPlanner()
    UI.shopIgnore:SetEnabled(UI.shopSelected ~= nil or UI.shopItem:GetText() ~= "")
    if UI.shopHidden then
        if #rows == 0 then
            empty:SetText(L("Nothing here yet."))
        end
        local row = rows[1]
        for _, entry in ipairs(rows) do
            if entry.key == UI.shopSelected then
                row = entry
            end
        end
        UI.fillInsight(UI.shopInsight, row and {
            key = row.key,
            name = row.name,
            price = row.cheap,
            preview = UI.shopSelected ~= row.key,
            source = L(UI.shopSelected and "Hidden" or "First hidden") .. " · " .. row.origin,
        }, row and history[row.key], F.Engine.clock())
        return
    end
    -- The chart: the selected entry, else the first on the list.
    local shown = UI.shopSelected and F.Shopping.saved(UI.shopSelected) and UI.shopSelected
        or rows[1] and not rows[1].blocked and rows[1].key
    local e = shown and F.Shopping.saved(shown)
    if e then
        local max = F.Shopping.maxOf(e, shown)
        local qty = e.qty and tostring(e.qty) or L("any")
        -- Coins as the rest of the card shows them; the plain form only measures the length.
        local plain = max and max > 0 and U.plainMoney(max):gsub(" ", "") or "-"
        local limit = max and max > 0 and U.money(max) or "-"
        local source = string.format(
            L(UI.shopSelected and "On your list · %s up to %s" or "First on the list · %s up to %s"),
            qty,
            limit
        )
        if #plain > 6 or #qty > 4 then
            source = string.format(L("%s up to %s"), qty, limit)
        end
        if e.min then
            source = qty .. " × " .. U.money(e.min) .. "–" .. limit
        end
        UI.fillInsight(UI.shopInsight, {
            key = shown,
            name = e.name,
            source = source,
            qty = e.qty,
            price = max,
            preview = shown ~= UI.shopSelected,
        }, history[shown], F.Engine.clock())
    else
        UI.fillInsight(UI.shopInsight, nil, nil, F.Engine.clock())
    end
end

-- Bids page
-- As the model's Bids, a deal view like Resale: the four tiles, the deal columns (one unit's next bid
-- under Buy at, its worth under Sells at), and Ignore item, Check price and the bid in the page row.
local BID_ROWS = 15
function UI.createBids(p)
    local top = 0
    if UI.theme and UI.theme.kpis then
        UI.bidKpis = dealKpis(p)
        top = UI.KPI_HEIGHT + 10
    end
    local list = CreateFrame("Frame", nil, p)
    list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -top)
    UI.bidInsight = UI.buildInsight(p, 120)
    list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 130 + UI.DEAL_DETAIL)
    UI.bidTable = table_(
        list,
        {
            { "Name" },
            { "Qty", 60 },
            { "Avg each", 86 },
            { "Sells at", 86 },
            { "Profit", 86 },
            { "Est./day", 70 },
            { "Sure", 90 },
            { "Status", 110, "LEFT" },
        },
        BID_ROWS,
        function(row)
            UI.bidSelected = row.key
            if row.key and not F.Bids.offer(row.key) then
                F.Bids.check(row.key)
            end
            UI.refresh()
        end,
        nil,
        DEAL_SIZE
    )
    UI.addSureBars(UI.bidTable, 6)
    local bar = footer(p, 116, "GameFontHighlightSmall")
    UI.bidLayout = UI.strategyLayout(p, UI.bidInsight, { list }, bar)
    UI.bidText = bar.text
    UI.bidButton = UI.strategyAction(bar, "Place bid", function()
        if UI.bidSelected then
            local ok, why = F.Bids.place(UI.bidSelected)
            if not ok then
                if why == "verify_first" then
                    F.Bids.check(UI.bidSelected)
                end
                F.Engine.notify(why)
            end
        end
    end)
    UI.bidCheck = button(bar, "Check price", 88, function()
        if UI.bidSelected then
            F.Bids.check(UI.bidSelected)
        end
    end)
    UI.bidIgnore = button(bar, "Ignore item", 88, function()
        local c = UI.bidSelected
        if c then
            F.Shopping.block(c, nameOf(c))
            UI.bidSelected = nil
            UI.refresh()
        end
    end)
    UI.buttonRow(bar, nil, { UI.bidButton })
    -- Align the two shared actions with Deals, leaving the space between
    -- checking and bidding clear. A bid has no pending purchase to cancel.
    for _, action in ipairs({ UI.bidIgnore, UI.bidCheck }) do
        action.labelHeight = UI.PAGE_ROW
        action.fitWidth()
    end
    UI.bidIgnore:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 1, 0)
    UI.bidCheck:SetPoint("RIGHT", UI.bidButton, "LEFT", -88, 0)
    if UI.theme and UI.theme.toolbarButton then
        UI.theme.toolbarButton(UI.bidIgnore, 516, 88, 0, "btn-off", 428, UI.PAGE_ROW)
        UI.theme.toolbarButton(UI.bidCheck, 620, 88, 0, "btn-off", 428, UI.PAGE_ROW)
    end
    -- Check Sure for the selected bid at a sell price of the player's own, as on Resale: the price
    -- box starts at the item's usual price, Reset brings the bid's own figures back.
    UI.bidCheckLabel = text(bar, "GameFontNormalSmall")
    UI.bidCheckLabel:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 9)
    UI.bidCheckLabel:SetText(L("Sell at"))
    if UI.theme and UI.theme.labelFont() then
        UI.bidCheckLabel:SetFontObject(UI.theme.labelFont())
    end
    UI.bidCheckPrice = editbox(bar, 90)
    UI.bidCheckPrice:SetPoint("LEFT", UI.bidCheckLabel, "RIGHT", 8, 0)
    UI.bidCheckButton = button(bar, "Check Sure", 110, function()
        UI.checkBid(UI.bidCheckPrice:GetText())
    end)
    UI.bidCheckButton:SetPoint("LEFT", UI.bidCheckPrice, "RIGHT", 6, 0)
    UI.bidCheckPrice:SetScript("OnEnterPressed", function(self)
        UI.checkBid(self:GetText())
        self:ClearFocus()
    end)
    UI.bidCheckReset = button(bar, "Reset", 70, function()
        UI.bidChecked, UI.bidCheckFor = nil, nil
        UI.refresh()
    end)
    UI.bidCheckReset:SetPoint("LEFT", UI.bidCheckButton, "RIGHT", 4, 0)
    -- Not in the model: the Sell at / Check Sure / Reset bar stays hidden.
    for _, w in ipairs({ UI.bidCheckLabel, UI.bidCheckPrice, UI.bidCheckButton, UI.bidCheckReset }) do
        w:Hide()
    end
end

local function bidOf(key)
    for _, c in ipairs(F.Bids.current()) do
        if c.key == key then
            return c
        end
    end
end

-- Start the price check at the price in Sells at.
local function bidUnitPrice(c)
    return F.Bids.figures(c).exit or 0
end

-- Sure, sales and profit of the selected bid sold again at `price` (one unit, as typed).
function UI.checkBid(price)
    local c = UI.bidSelected and bidOf(UI.bidSelected)
    local value = U.parseMoney(price or "")
    if not c or not value or value <= 0 then
        return false
    end
    UI.bidChecked = { key = c.key, price = value }
    F.Engine.changed()
    UI.refresh()
    return true
end

function UI.bidCheckResult(c, now)
    local check = UI.bidChecked
    if not check or not c or check.key ~= c.key then
        return nil
    end
    local row = F.Bids.figures(c)
    local _, _, deposit = F.Market.auctionNet(c.id, c.kind, c.key, check.price, row.qty)
    return F.Deals.checkAt(c.key, check.price, row.qty, row.cost, deposit, now)
end

function UI.common.bidRows(now)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local candidates, figures, listed = {}, {}, {}
    local cost, profit, expected, known, checked, ready = 0, 0, 0, 0, 0, 0
    -- One exact search returns the best current auction for this key. Several
    -- scanned lots may point to it, but it can only be won once.
    for _, c in ipairs(F.Bids.current()) do
        if not listed[c.key] then
            local row = F.Bids.figures(c)
            listed[c.key] = row.offer
            figures[c] = row
            candidates[#candidates + 1] = c
        end
    end
    for _, c in ipairs(candidates) do
        local row = figures[c]
        row.sure, row.approx = F.Bids.sure(c, now, row)
        cost = cost + row.cost
        profit = profit + math.max(0, row.profit)
        if U.finite(row.sure) then
            expected = expected + math.max(0, F.Market.expectedProfit(row.profit, row.risk, row.sure))
            known = known + 1
        end
        checked = checked + (F.Bids.offers[c.key] and 1 or 0)
        ready = ready + (row.offer and 1 or 0)
    end
    local function perDay(c)
        local row = figures[c]
        if not row.sale and row.exit then
            row.sale = F.Deals.rateOf(c.key, history[c.key], row.exit, now, row.qty)
        end
        return row.sale and row.sale.known and row.sale.perDay or nil
    end
    local list = UI.bidTable.sort(candidates, function(c, column)
        local row = figures[c]
        if column == 6 then
            return perDay(c) or -1
        end
        return ({
            nameOf(c.key),
            row.qty,
            row.cost / row.qty,
            row.exit,
            row.profit,
            nil,
            row.sure or -1,
            row.offer and 1 or F.Deals.pending(c.key) and 2 or 3,
        })[column]
    end)
    for i, r in ipairs(UI.bidTable.rows) do
        local c = list[i]
        if c then
            local row = figures[c]
            local o = row.offer
            if UI.classic then
                r.key = c.key
            else
                UI.bindRowItem(r, c.key)
            end
            r.icon:SetTexture(icon(c.id))
            local uncertain = F.Sellers.status(o or c) ~= "known"
            r.name:SetText((uncertain and UI.C.warn .. L("Seller?") .. "|r  " or "") .. nameOf(c.key))
            r.cols[1]:SetText(row.qty)
            averageCell(r.cols[2], row)
            priceCell(r.cols[3], row.exit)
            local rowProfit = row.profit
            local profitColor = rowProfit < 0 and UI.C.bad or UI.C.good
            r.cols[4]:SetText(profitColor .. U.tableMoney(rowProfit) .. "|r")
            local day = perDay(c)
            r.cols[5]:SetText(UI.dailyCell(day, row.sale))
            if UI.classic then
                r.cols[6]:SetText(row.approx and UI.sureEstimateText(row.sure) or UI.sureText(row.sure))
            else
                UI.showSure(r, 6, row.sure, row.approx)
            end
            r.cols[7]:SetText(
                o and UI.C.good .. L("ready") .. "|r"
                    or F.Deals.pending(c.key) and UI.C.gold .. L("checking...") .. "|r"
                    or L("from scan")
            )
            if c.key == UI.bidSelected then
                r.selected:Show()
            else
                r.selected:Hide()
            end
            r:Show()
        else
            if UI.classic then
                r.key = nil
            else
                UI.bindRowItem(r)
            end
            r:Hide()
        end
    end
    if UI.bidKpis then
        UI.bidKpis.place()
        local tiles, n = UI.bidKpis.tiles, #candidates
        tiles[1]:set(tostring(n), nil, string.format(L("%d checked • %d ready"), checked, ready))
        costAndProfit(tiles, cost, profit)
        local label = known < n and string.format(L("Sure for %d/%d deals"), known, n) or L("profit weighted by Sure")
        tiles[4]:set(known > 0 and U.tileMoney(math.floor(expected + 0.5)) or "—", nil, label)
    end
    return list, figures
end

function UI.refreshBids()
    local now = F.Engine.clock()
    local list, figures = UI.common.bidRows(now)
    local open = F.Bids.open()
    local selectedBid = UI.bidSelected and bidOf(UI.bidSelected)
    if UI.bidChecked and (not selectedBid or UI.bidChecked.key ~= selectedBid.key) then
        UI.bidChecked = nil
    end
    local result = UI.bidCheckResult(selectedBid, now)
    local worth = L(
        "Worth: the vendor price, or the usual auction price after the cut for an item that sells. Another player can still outbid you; the money then comes back by mail."
    )
    if selectedBid and figures[selectedBid] then
        worth = UI.quoteText(figures[selectedBid])
    end
    if #open == 0 and not result then
        UI.bidText:SetText(worth)
    end
    UI.bidLayout(#open > 0 or result)
    local preview = list[1]
    for _, offer in ipairs(list) do
        if UI.bidSelected == offer.key then
            preview = offer
            break
        end
    end
    UI.previewMarket(
        UI.bidInsight,
        preview and preview.key,
        preview and figures[preview].cost / figures[preview].qty,
        not selectedBid
    )
    UI.bidIgnore:SetEnabled(UI.bidSelected ~= nil)
    local empty = UI.bidTable.empty
    if #list == 0 then
        -- Why the page is empty: no scan yet, or the bid auctions of the last one have ended.
        local last = F.Scan.last
        local age = last and last.at and UI.age(last.at)
        if not age then
            empty:SetText(
                L(
                    "Auctions with a bid that end within 2 hours and whose next bid is well below the item's worth appear here after a full scan."
                )
            )
        else
            empty:SetText(
                string.format(
                    L(
                        "No bid is worth it now. The last full scan was %s: its auctions ending soon are over or were not worth a bid. A new full scan finds new ones."
                    ),
                    age
                )
            )
        end
        UI.bidTable.showEmpty()
    else
        empty:Hide()
    end
    local lines = { worth }
    if #open > 0 then
        -- A bid placed in the game's own window may have no name yet (its item data not loaded).
        local latest = open[1].name or open[1].key and nameOf(open[1].key) or "?"
        lines[#lines + 1] =
            string.format(L("Your open bids: %d (latest: %s, %s)."), #open, latest, U.money(open[1].amount))
    end
    -- Check Sure: the selected bid at the player's price, above the explanation it replaces.
    if result then
        local checked = UI.checkLines(result)
        for i = 2, #lines do
            checked[#checked + 1] = lines[i]
        end
        lines = checked
    end
    if #open > 0 or result then
        UI.bidText:SetText(table.concat(lines, "\n"))
    end
    local typing = UI.bidCheckPrice.HasFocus and UI.bidCheckPrice:HasFocus()
    if not selectedBid then
        if not typing then
            UI.bidCheckPrice:SetText("")
        end
        UI.bidCheckFor = nil
    elseif not result and UI.bidCheckFor ~= selectedBid.key and not typing then
        UI.bidCheckPrice:SetText(U.plainMoney(bidUnitPrice(selectedBid)))
        UI.bidCheckFor = selectedBid.key
    end
    UI.bidCheckButton:SetEnabled(selectedBid ~= nil)
    UI.bidCheckReset:SetEnabled(result ~= nil)
    local selected = UI.bidSelected
    UI.bidButton:SetEnabled(selected ~= nil and F.Bids.offer(selected) ~= nil)
    UI.bidCheck:SetEnabled(selected ~= nil and not F.Deals.pending(selected))
end

-- My bids page (Shopping list)
-- Every bid of the player: leading, outbid (with the next bid the house takes), won or lost, and
-- whether answering an outbid pays (F.Bids.mine, F.Bids.maxBid).
local MY_BID_STATUS = {
    leading = { UI.C.good, "leading" },
    outbid = { UI.C.bad, "outbid" },
    ended = { UI.C.gold, "ended" },
    won = { UI.C.good, "won" },
    lost = { UI.C.dim, "lost" },
}
local MY_BID_ADVICE = {
    rebid = { UI.C.good, "bid %s" },
    buyout = { UI.C.info, "buy out %s" },
    hold = { UI.C.white, "keep" },
    let_go = { UI.C.dim, "let it go" },
    no_money = { UI.C.warn, "not enough money" },
    planned_later = { UI.C.warn, "planned_later" },
}
local MY_BID_ROWS = 11 -- the model: 31 + 11 x 35 over the chart and the buttons
function UI.createMyBids(p)
    -- Reserve two compact planner rows below the insight card. Search and
    -- planning stay on this page so bulk buying never requires another tab.
    local myBidFoot = UI.PAGE_FOOT + 44
    local list = UI.pageList(p, 0, true, myBidFoot)
    UI.myBidTable = table_(
        list,
        {
            { "Name" },
            { "Qty", 50 },
            { "My bid", 92 },
            { "Next bid", 92 },
            { "Up to", 92, nil, "Your own limit for this auction (Bid up to below); Bid again stops at it." },
            { "Worth", 92 },
            { "Time left", 78 },
            { "Status", 84, "LEFT" },
            { "Advice", 112, "LEFT" },
        },
        MY_BID_ROWS,
        function(row)
            UI.myBidSelected = row.auctionID
            UI.refresh()
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.myBidInsight = UI.buildInsight(p, myBidFoot + UI.PAGE_GAP)
    -- The advice on the selected bid, in its buttons' tooltips (the model shows none on the page).
    UI.myBidText = text(p, "GameFontHighlightSmall")
    UI.myBidText:Hide()
    local function answer(how)
        if UI.myBidSelected then
            local ok, why = F.Bids.answer(UI.myBidSelected, how)
            if not ok then
                F.Engine.notify(why)
            end
        end
    end
    UI.myBidBuyout = button(p, "Buy out", 90, function()
        answer("buyout")
    end)
    UI.myBidAgain = button(p, "Bid again", 90, function()
        answer("rebid")
    end)
    UI.myBidRefresh = button(p, "Refresh", 90, function()
        F.Bids.liveDue = 0
    end)
    for _, b in ipairs({ UI.myBidBuyout, UI.myBidAgain }) do
        b:SetMotionScriptsWhileDisabled(true)
        b:HookScript("OnEnter", function(self)
            local said = UI.myBidText:GetText()
            if said and said ~= "" and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(said, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        b:HookScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end
    UI.buttonRow(p, { UI.myBidRefresh }, { UI.myBidBuyout, UI.myBidAgain })
    local searchLabel = text(p, "GameFontHighlightSmall")
    searchLabel:SetText(L("Search"))
    searchLabel:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, UI.PAGE_ROW + 8)
    -- Names are often long in the game's language. Keep the search field
    -- wide enough to filter them without replacing it with an item ID.
    UI.myBidSearch = editbox(p, 320)
    UI.myBidSearch:ClearAllPoints()
    UI.myBidSearch:SetPoint("LEFT", searchLabel, "RIGHT", 8, 0)
    UI.myBidSearch:SetHeight(UI.PAGE_ROW)
    UI.myBidSearch:SetAutoFocus(false)
    UI.myBidSearch:SetScript("OnTextChanged", function()
        if UI.section == "mybids" then
            UI.refresh()
        end
    end)
    -- Bid up to: the most the selected auction may cost; Enter keeps it, an empty box removes it.
    UI.myBidCapLabel = text(p, "GameFontHighlightSmall")
    UI.myBidCapLabel:SetText(L("Bid up to"))
    UI.myBidCapLabel:SetPoint("LEFT", UI.myBidRefresh, "RIGHT", 16, 0)
    UI.myBidCap = editbox(p, 110)
    UI.myBidCap:ClearAllPoints()
    UI.myBidCap:SetPoint("LEFT", UI.myBidCapLabel, "RIGHT", 8, 0)
    UI.myBidCap:SetHeight(UI.PAGE_ROW)
    UI.myBidCap:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if UI.myBidSelected then
            local text = self:GetText()
            local cap = text ~= "" and U.parseMoney(text) or nil
            if text ~= "" and (not cap or cap <= 0) then
                F.Engine.notify("values")
                return
            end
            F.Bids.setCap(UI.myBidSelected, cap)
            F.Engine.notify("saved")
            UI.refresh()
        end
    end)
    UI.tip(
        UI.myBidCap,
        "Bid up to",
        "The most you will bid on the selected auction. Press Enter to keep it; empty removes it.",
        "ANCHOR_TOP"
    )
    -- Optional execution window, spend limit and daily count for answering
    -- outbids. The cap remains independent, so a planned bid can still have
    -- a strict maximum price.
    local planLabel = text(p, "GameFontHighlightSmall")
    planLabel:SetText(L("Plan"))
    planLabel:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 300, UI.PAGE_ROW * 2 + 8)
    UI.myBidFrom = editbox(p, 34)
    UI.myBidFrom:SetNumeric(true)
    UI.myBidFrom:SetMaxLetters(2)
    UI.myBidFrom:SetPoint("LEFT", planLabel, "RIGHT", 8, 0)
    local fromLabel = text(p, "GameFontHighlightSmall")
    fromLabel:SetText(L("from"))
    fromLabel:SetPoint("LEFT", UI.myBidFrom, "RIGHT", 3, 0)
    UI.myBidTo = editbox(p, 34)
    UI.myBidTo:SetNumeric(true)
    UI.myBidTo:SetMaxLetters(2)
    UI.myBidTo:SetPoint("LEFT", fromLabel, "RIGHT", 3, 0)
    local toLabel = text(p, "GameFontHighlightSmall")
    toLabel:SetText(L("to"))
    toLabel:SetPoint("LEFT", UI.myBidTo, "RIGHT", 3, 0)
    UI.myBidBudget = editbox(p, 70)
    UI.myBidBudget:SetPoint("LEFT", toLabel, "RIGHT", 3, 0)
    local budgetLabel = text(p, "GameFontHighlightSmall")
    budgetLabel:SetText(L("budget"))
    budgetLabel:SetPoint("LEFT", UI.myBidBudget, "RIGHT", 3, 0)
    UI.myBidPerDay = editbox(p, 38)
    UI.myBidPerDay:SetNumeric(true)
    UI.myBidPerDay:SetMaxLetters(3)
    UI.myBidPerDay:SetPoint("LEFT", budgetLabel, "RIGHT", 3, 0)
    local perDayLabel = text(p, "GameFontHighlightSmall")
    perDayLabel:SetText(L("/day"))
    perDayLabel:SetPoint("LEFT", UI.myBidPerDay, "RIGHT", 3, 0)
    UI.myBidPlanSave = button(p, "Save plan", 94, UI.common.saveBidPlan)
    UI.myBidPlanSave:SetPoint("LEFT", perDayLabel, "RIGHT", 8, 0)
    UI.tip(
        UI.myBidPlanSave,
        "Plan",
        "Sets when My bids may answer an outbid, with a total budget and a number of bids a day.",
        "ANCHOR_TOP"
    )
    UI.theme.footerButton(UI.myBidRefresh, "first")
    UI.theme.footerButton(UI.myBidBuyout, "secondLast")
    UI.theme.footerButton(UI.myBidAgain, "primary")
end

function UI.refreshMyBids()
    local order = { outbid = 1, leading = 2, ended = 3, won = 4, lost = 5 }
    local wanted = U.fold(UI.myBidSearch and UI.myBidSearch:GetText() or "")
    local mine = {}
    for _, b in ipairs(F.Bids.mine()) do
        local name = U.fold(nameOf(b.key or "", nil, b.name))
        if wanted == "" or name:find(wanted, 1, true) then
            mine[#mine + 1] = b
        end
    end
    local list = UI.myBidTable.sort(mine, function(b, column)
        return ({
            nameOf(b.key or "", nil, b.name),
            b.qty,
            b.mine,
            b.next,
            b.cap or -1,
            b.value,
            b.band or 9,
            order[b.status] or 9,
            b.profit,
        })[column]
    end)
    local selected
    for i, r in ipairs(UI.myBidTable.rows) do
        local b = list[i]
        if b then
            r.auctionID = b.auctionID
            UI.bindRowItem(r, b.key)
            r.icon:SetTexture(icon(b.id))
            r.name:SetText(nameOf(b.key or "", nil, b.name))
            r.cols[1]:SetText(b.qty)
            r.cols[2]:SetText(b.mine and U.tableMoney(b.mine) or "-")
            r.cols[3]:SetText(b.next and U.tableMoney(b.next) or "-")
            local over = b.cap and b.next and b.next > b.cap
            r.cols[4]:SetText(
                b.cap and ((over and UI.C.bad or "") .. U.tableMoney(b.cap) .. (over and "|r" or "")) or "-"
            )
            r.cols[5]:SetText(b.value and U.tableMoney(b.value) or "-")
            local band = b.band and ({ [0] = "Short", "Medium", "Long", "Very long" })[b.band]
            r.cols[6]:SetText(band and L(band) or "-")
            local st = MY_BID_STATUS[b.status] or { "", b.status or "" }
            r.cols[7]:SetText(st[1] .. L(st[2]) .. "|r")
            local ad = b.advice and MY_BID_ADVICE[b.advice]
            r.cols[8]:SetText(
                ad and ad[1] .. string.format(L(ad[2]), b.price and U.tableMoney(b.price) or "") .. "|r" or ""
            )
            if b.auctionID == UI.myBidSelected and b.live then
                r.selected:Show()
                selected = b
            else
                r.selected:Hide()
            end
            r:Show()
        else
            r.auctionID = nil
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    -- The limit box shows the selected auction's own limit when another is selected.
    local chosen = selected and selected.auctionID
    if UI.myBidCapFor ~= chosen then
        UI.myBidCapFor = chosen
        UI.myBidCap:SetText(selected and selected.cap and U.plainMoney(selected.cap) or "")
    end
    UI.myBidCap:SetEnabled(selected ~= nil)
    UI.myBidPlanSave:SetEnabled(selected ~= nil)
    local plan = selected and selected.plan
    if UI.myBidFrom and UI.myBidPlanFor ~= (selected and selected.auctionID) then
        UI.myBidPlanFor = selected and selected.auctionID
        UI.myBidFrom:SetText(plan and plan.from and tostring(plan.from) or "")
        UI.myBidTo:SetText(plan and plan.to and tostring(plan.to) or "")
        UI.myBidBudget:SetText(plan and plan.budget and U.plainMoney(plan.budget) or "")
        UI.myBidPerDay:SetText(plan and plan.perDay and tostring(plan.perDay) or "")
    end
    local empty = UI.myBidTable.empty
    if #list == 0 then
        UI.myBidTable.emptyHint(
            L(
                "Your bids appear here while the auction house is open: those placed from Deals, Bids and those placed in the game's own window."
            )
        )
        empty:Show()
    else
        empty:Hide()
    end
    local lines = {}
    if selected then
        local s = F.db.settings
        if selected.value and selected.maxBid then
            lines[#lines + 1] = string.format(
                L(
                    "Worth to you %s (what %d brings: the vendor price, or the usual price after the cut and deposit). Worth bidding up to %s: that keeps your minimum profit %s and return %d%%."
                ),
                U.money(selected.value),
                selected.qty,
                U.money(math.max(0, selected.maxBid)),
                U.money(F.Market.thresholds(s).minProfit),
                UI.pct(F.Market.thresholds(s).minROI)
            )
        end
        if selected.seller == "unknown" or selected.seller == "mixed" then
            lines[#lines + 1] = L("Seller uncertain. The auction house may choose the supplier.")
        end
        if selected.waiting then
            local why, arg = selected.waiting, selected.waitingArg
            -- Shopping.waiting returns an optional opening hour or day part.
            -- Keep this text beside the action advice so a disabled button has
            -- a reason that remains visible without hovering it.
            lines[#lines + 1] = UI.shopWaitText(why, arg)
        end
        if selected.plan then
            local p = selected.plan
            if p.budget then
                lines[#lines + 1] = string.format(L("Spent %s of %s"), U.money(p.spent or 0), U.money(p.budget))
            end
            if p.perDay then
                local today = p.day == math.floor(F.Engine.clock() / 86400) and p.today or 0
                lines[#lines + 1] = string.format(L("%d of %d buys today"), today, p.perDay)
            end
        end
        if selected.advice == "ignored" then
            lines[#lines + 1] = L("Seller excluded from purchases.")
        elseif selected.advice == "rebid" then
            lines[#lines + 1] = string.format(
                L("Outbid. Bidding %s again brings %s if you win; if you are outbid again the money comes back."),
                U.money(selected.price),
                U.money(selected.profit or 0)
            )
        elseif selected.advice == "buyout" then
            lines[#lines + 1] = string.format(
                L("Buying out for %s ends it now with %s profit: hours are left for others to bid more."),
                U.money(selected.price),
                U.money(selected.profit or 0)
            )
        elseif selected.advice == "let_go" then
            lines[#lines + 1] = string.format(
                L(
                    "Outbid past its worth: the next bid %s leaves less than your minimum. Let it go; your money is back by mail."
                ),
                U.money(selected.next or 0)
            )
        elseif selected.advice == "hold" then
            lines[#lines + 1] =
                L("You lead. If someone bids more, your money comes back and this page shows whether to answer.")
        end
    else
        lines[#lines + 1] =
            L("Select a bid: an outbid one shows whether bidding again still pays, from what the item brings you.")
    end
    UI.myBidText:SetText(table.concat(lines, "\n"))
    -- Only a bid still on the house can be answered: an ended one (gone from the list, its mail not
    -- read yet) has no auction left to bid on or buy out.
    local open = selected ~= nil
        and selected.seller ~= "blocked"
        and (selected.status == "leading" or selected.status == "outbid")
    UI.myBidAgain:SetEnabled(
        open
            and selected.status == "outbid"
            and selected.next ~= nil
            and selected.advice ~= "planned_later"
            and F.AH.isOpen()
    )
    UI.myBidBuyout:SetEnabled(open and selected.buyout ~= nil and selected.advice ~= "planned_later" and F.AH.isOpen())
    UI.myBidRefresh:SetEnabled(F.AH.isOpen())
    -- The chart: the selected bid, else the first.
    local b = selected or list[1]
    if b and b.key then
        local source = string.format(
            L(selected and "Your bid · %s at %s" or "First bid · %s at %s"),
            tostring(b.qty or 1),
            b.mine and U.money(b.mine) or "-"
        )
        local history = F.Data.market(F.db, F.Engine.scope()).history
        UI.fillInsight(UI.myBidInsight, {
            key = b.key,
            id = b.id,
            name = b.name,
            source = source,
            qty = b.qty,
            price = b.value,
            preview = not selected,
        }, history[b.key], F.Engine.clock())
    else
        UI.fillInsight(UI.myBidInsight, nil, nil, F.Engine.clock())
    end
end

-- Locals later UI files share.
S.gold = gold

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.bidOf = bidOf
UI.common.bidUnitPrice = bidUnitPrice
UI.common.reviewDetail = UI.dealDetail
UI.common.unitCost = unitCost
UI.common.unitExit = unitExit
UI.common.priceCell = priceCell
UI.common.averageCell = averageCell
UI.common.sellsAtCell = sellsAtCell
