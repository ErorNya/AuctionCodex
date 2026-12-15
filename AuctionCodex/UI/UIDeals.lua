-- Auction Codex window: Deals, Shopping list, Bids and My bids pages.
-- Moved from UI.lua as it was and loaded after it (AuctionCodex.toc); locals of the
-- earlier UI files come through UI.shared.
local UI = AuctionCodex.UI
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
function UI.buyDeal(key)
    local op = F.Trade.op
    if op and op.key ~= key and (op.state == "quote" or op.state == "quoted") then
        F.Trade.cancel()
        return
    end
    if op and op.state == "quoted" then
        F.Trade.confirmClick()
        return
    end
    if key then
        local ok, why = F.Trade.buy(key)
        if not ok then
            if why == "verify_first" then
                F.Deals.verify(key)
            end
            F.Engine.notify(why)
        end
    end
end

-- Its label for the deal `d`, and whether a click goes through.
function UI.buyState(d)
    local op = F.Trade.op
    if op and op.state == "quoted" then
        return L("Confirm") .. " " .. U.money(op.cost), true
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
        local right = rawget(cell, "codexRight")
        local track = UI.theme.rect(r, "ARTWORK", 0, UI.theme.rgb.line)
        track:SetSize(UI.SURE_BAR, 3)
        if right then
            -- Resale and All share the same rows. Keep the meter attached to
            -- the column as its width changes, without creating new textures.
            local row = r
            function cell.placeInColumn()
                local edge = cell.codexRight
                local offset = -(rawget(row, "baseline") or 0)
                track:SetPoint("RIGHT", row, "RIGHT", edge, offset)
                cell:ClearAllPoints()
                -- Match the numeric baseline without lifting the centred bar.
                cell:SetPoint("RIGHT", row, "RIGHT", edge - UI.SURE_BAR - 7, offset + (lift or 0))
                cell:SetWidth(math.max(20, (rawget(cell, "codexWidth") or 60) - UI.SURE_BAR - 7))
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
-- The model's detail under a table (insight()): the chart card with the item, its price and the
-- chart tabs, and the stat card of four facts beside it, `bottom` above the foot of the page `p`.
function UI.buildInsight(p, bottom)
    -- Violet Intelligence item insight: a compact, data-backed chart and the three decision metrics.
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
    itemName:SetFontObject(UI.theme.strong("CodexInsightTitle", 13, UI.theme.rgb.white))

    local itemSource = text(insight, "GameFontHighlightSmall")
    itemSource:SetPoint("TOPLEFT", itemName, "BOTTOMLEFT", 0, -3)
    itemSource:SetPoint("RIGHT", itemName, "RIGHT", 14, 0)
    itemSource:SetWordWrap(false)
    itemSource:SetFontObject(UI.theme.text("CodexInsightSource", 10.25, UI.theme.rgb.muted))
    itemSource:SetText(L("Market reference"))

    local itemPrice = text(insight, "GameFontHighlightLarge")
    -- Match the tabular figures of the price cell, so a one-digit value
    -- keeps its adjacent coin at the same position for every numeral.
    itemPrice:SetPoint("BOTTOMLEFT", insight, "BOTTOMLEFT", 16, 22.8)
    itemPrice:SetFontObject(UI.theme.figures("CodexInsightPrice", 18.8))

    local itemChange = text(insight, "GameFontHighlightSmall")
    itemChange:SetPoint("LEFT", itemPrice, "RIGHT", 8, 0)
    itemChange:SetFontObject(UI.theme.face("CodexInsightChange", 12, UI.theme.rgb.muted))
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
    -- One border pixel plus the card's 18 px of horizontal padding.
    metrics:SetPoint("TOPLEFT", card, "TOPLEFT", 15.57, -6)
    metrics:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -15.57, 6)
    local metricValues, metricCaptions, metricGlyphs, metricRules, metricNotes = {}, {}, {}, {}, {}
    local METRIC_VIEWS = { "buy", "sell", nil, "history" }
    local metricLabels = { "Best time to buy", "Best time to sell", "Sells in", "Price swing" }
    -- Each metric has the concept's line icon in front of its name.
    local metricIcons = { "time-buy", "time-sell", "clock", "swing" }
    -- Align the 20 px icon and the caption on a 30 px row. Inset the
    -- content on rows with a top border by half that border's width.
    local function metricTop(i)
        return 2 + (i - 1) * 24.59 + (i > 1 and 0.41 or 0)
    end
    local function alignCaption(i, caption, shift)
        -- Allow for the side bearings of the clock and swing labels.
        local lead = i > 2 and 25.75 or 26
        caption:SetPoint("TOPLEFT", metrics, "TOPLEFT", lead, -metricTop(i) + 0.25 - shift)
    end
    for i, label in ipairs(metricLabels) do
        local y = metricTop(i)
        local icon = metrics:CreateTexture(nil, "ARTWORK")
        UI.theme.asset(icon, "icon-" .. metricIcons[i])
        icon:SetSize(16.39, 16.39)
        icon:SetPoint("TOPLEFT", metrics, "TOPLEFT", 0, -y - 0.2)
        local caption = text(metrics, "GameFontHighlightSmall")
        alignCaption(i, caption, 0)
        caption:SetText(L(label))
        caption:SetFontObject(UI.theme.text("CodexInsightMetric" .. i, 11.88, UI.theme.rgb.soft))
        -- Leave enough room for the translated weekday, time and percentage.
        if (caption:GetStringWidth() or 0) > 110 then
            caption:SetFontObject(UI.theme.text("CodexInsightCompact", 10.24, UI.theme.rgb.soft))
        end
        if i > 1 then
            metricRules[i] = UI.theme.rect(metrics, "ARTWORK", 0, UI.theme.rgb.line)
        end
        local value = text(metrics, "GameFontHighlightSmall")
        -- A long value ("Tue morning −50.1%") stops before its caption instead of running into it.
        value:SetPoint("LEFT", caption, "RIGHT", 6, 0)
        value:SetJustifyH("RIGHT")
        value:SetWordWrap(false)
        value:SetFontObject(UI.theme.text("CodexInsightValue", 11.88, UI.theme.rgb.white))
        local note = text(metrics, "GameFontHighlightSmall")
        note:SetPoint("TOPRIGHT", metrics, "TOPRIGHT", 0, -y - 1.64)
        note:SetFontObject(UI.theme.text("CodexInsightNote", 10.24, UI.theme.rgb.dim))
        note:SetWordWrap(false)
        metricNotes[i] = note
        metricValues[i] = value
        metricCaptions[i] = caption
        metricGlyphs[i] = icon
        -- The model's facts open their view of the chart on a click (.stat[data-cv]).
        local cv = METRIC_VIEWS[i]
        if cv then
            local hit = CreateFrame("Button", nil, metrics)
            hit:SetPoint("TOPLEFT", metrics, "TOPLEFT", -4, -y + 5)
            hit:SetPoint("TOPRIGHT", metrics, "TOPRIGHT", 4, -y + 5)
            hit:SetHeight(23)
            local glow = UI.theme.rect(hit, "HIGHLIGHT", 0, UI.theme.rgb.white, 0.04)
            glow:SetAllPoints(hit)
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
        value:SetPoint("TOPRIGHT", metrics, "TOPRIGHT", -inset, -metricTop(i))
        value:SetText(main)
    end

    local chart = CreateFrame("Frame", nil, insight)
    chart:SetPoint("TOPLEFT", insight, "TOPLEFT", 215, -9)
    chart:SetPoint("BOTTOMRIGHT", insight, "BOTTOMRIGHT", -15.57, 10)
    -- The site's chart tabs: the price of the last days, or the parts of the day the item was
    -- cheapest (to buy) and dearest (to sell) in, from the scans at different times (Market.timing).
    local CHART_VIEWS =
        { { "history", "Price history" }, { "buy", "Best time to buy" }, { "sell", "Best time to sell" } }
    UI.dealChartView = UI.dealChartView or "history"
    local chartTabs = {}
    -- The model's .cv: a caption in capitals; the open one violet in a box of the accent (its edge
    -- at 40%, its fill at 12%).
    local function pill(b, index)
        local surface = UI.theme.box(b, "BACKGROUND", 0, "chart-on")
        b.line = {
            SetShown = function(_, on)
                if on and index then
                    UI.theme.chartButton(b, surface, index, insight)
                end
                surface:show(on)
            end,
        }
    end
    local tabFont = UI.theme.chartFont()
    local function tabInk(b, hover)
        local c = b.view == UI.dealChartView and UI.theme.rgb.word or hover and UI.theme.rgb.soft or UI.theme.rgb.dim
        b.label:SetTextColor(c[1], c[2], c[3])
    end
    for i, v in ipairs(CHART_VIEWS) do
        local b = CreateFrame("Button", nil, chart)
        b:SetHeight(18.45)
        local fs = b:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(tabFont or "GameFontHighlightSmall")
        fs:SetPoint("CENTER", b, "CENTER", 0, 0)
        fs:SetText(UI.theme.caps(L(v[2])))
        b.label = fs
        b.fit = function()
            local w = tonumber((fs:GetStringWidth())) or 0
            -- .cv has eight pixels of padding, a one-pixel border and
            -- 0.12em tracking. Use the actual width for wider translations.
            local measured = w > 0 and w or #L(v[2]) * 7.5
            local label = fs:GetText() or ""
            if label:match("^[A-Z ]+$") then
                measured = math.max(measured, #label * 6.074)
            end
            b:SetWidth(math.max(30, measured) + 14.75)
        end
        b.fit()
        pill(b, i)
        if i == 1 then
            b:SetPoint("TOPLEFT", chart, "TOPLEFT", -5.75, 1.85)
        else
            b:SetPoint("LEFT", chartTabs[i - 1], "RIGHT", 3.28, 0)
        end
        b.view = v[1]
        b:SetScript("OnEnter", function(self)
            tabInk(self, true)
        end)
        b:SetScript("OnLeave", function(self)
            tabInk(self, false)
        end)
        b:SetScript("OnClick", function()
            UI.dealChartView = v[1]
            for _, other in ipairs(UI.insights) do
                other.paintView()
            end
        end)
        chartTabs[i] = b
    end

    -- A dedicated column keeps the plot's mouse area off the range buttons.
    local rangeWidth, rangeGap = 40, 6
    local RANGES = { { "hours", "24 h" }, { "week", "7 d" }, { "month", "31 d" } }
    UI.dealChartRange = UI.dealChartRange or "week"
    local rangeTabs = {}
    for i, v in ipairs(RANGES) do
        local b = CreateFrame("Button", nil, chart)
        b:SetHeight(17)
        local fs = b:CreateFontString(nil, "OVERLAY")
        fs:SetPoint("CENTER", b, "CENTER", 0, 0)
        fs:SetFontObject(UI.theme.mono("CodexRangeTab", 10, UI.theme.rgb.muted) or "GameFontHighlightSmall")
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

    local spark = CreateFrame("Frame", nil, chart)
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
    insightEmpty:SetFontObject(UI.theme.text("CodexInsightEmpty", 11.15, UI.theme.rgb.dim))
    insightEmpty:SetJustifyH("CENTER")
    insightEmpty:SetWordWrap(true)
    insightEmpty:SetText(L("Select an item to see its prices."))

    -- Keep the four observed day parts. Mark the best one with the same
    -- green band used by the hourly chart in the reference.
    local partBars = {}
    local bestBand = UI.theme.rect(spark, "BACKGROUND", 0, UI.theme.rgb.green, 0.07)
    bestBand:Hide()
    for p = 1, 4 do
        local bar = UI.theme.rect(spark, "ARTWORK", 0, UI.theme.rgb.line)
        local label = text(spark, "GameFontHighlightSmall")
        label:SetFontObject(tabFont or "GameFontHighlightSmall")
        label:SetText(({ "0-6", "6-12", "12-18", "18-24" })[p])
        local value = text(spark, "GameFontHighlightSmall")
        value:SetFontObject(tabFont or "GameFontHighlightSmall")
        partBars[p] = { bar = bar, label = label, value = value }
    end
    local function drawParts(h, sell)
        local t = h and h.t
        local ready = F.Market.timing(h, view.now).ready
        local width, height = plotWidth(), spark:GetHeight() or 0
        local low, high, best
        if ready and type(t) == "table" and type(t.p) == "table" then
            for p = 1, 4 do
                if (t.pn[p] or 0) >= 2 then
                    local f = t.p[p] or 1
                    low, high = math.min(low or f, f), math.max(high or f, f)
                    if not best or (sell and f > t.p[best] or not sell and f < t.p[best]) then
                        best = p
                    end
                end
            end
        end
        bestBand:Hide()
        for p, part in ipairs(partBars) do
            local f = best and (t.pn[p] or 0) >= 2 and (t.p[p] or 1)
            local shown = f and width > 20 and height > 24 and true or false
            part.bar:SetShown(shown)
            part.label:SetShown(shown)
            part.value:SetShown(shown)
            if shown then
                local slot = width / 4
                local room = height - 26
                local span = math.max(0.0001, high - low)
                local bh = math.max(3, math.floor(room * (0.35 + 0.65 * (f - low) / span)))
                local c = p == best and UI.theme.rgb.green or UI.theme.rgb.word
                part.bar:SetColorTexture(c[1], c[2], c[3], p == best and 0.85 or 0.4)
                if p == best then
                    bestBand:SetSize(slot, height)
                    bestBand:SetPoint("BOTTOMLEFT", spark, "BOTTOMLEFT", slot * (p - 1), 0)
                    bestBand:Show()
                end
                part.bar:ClearAllPoints()
                part.bar:SetSize(math.max(8, slot * 0.8), bh)
                part.bar:SetPoint("BOTTOM", spark, "BOTTOMLEFT", slot * (p - 0.5), 12)
                part.label:ClearAllPoints()
                part.label:SetPoint("TOP", part.bar, "BOTTOM", 0, -2)
                part.value:ClearAllPoints()
                part.value:SetPoint("BOTTOM", part.bar, "TOP", 0, 2)
                part.value:SetText(string.format("%+d%%", math.floor((f - 1) * 100 + 0.5)))
            end
        end
        insightEmpty:SetText(L("not enough scans at different times yet"))
        showGrid(best ~= nil)
        insightEmpty:SetShown(best == nil)
    end

    for k, v in pairs({
        frame = insight,
        icon = itemIcon,
        name = itemName,
        source = itemSource,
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
        if #points < 2 or not width or not height or width < 4 or height < 4 then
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
            local share = timed and (point.d - from) / (to - from) or (i - 1) / (#points - 1)
            xy[i] = {
                -- SVG plot spans the full width and reserves 6 of 80 units
                -- below its minimum and 10 above its maximum.
                x = math.max(0, math.min(1, share)) * width,
                y = height * (6 + 64 * (point.v - low) / span) / 80,
            }
        end
        -- Keep the curve continuous even when only a few days have a sample.
        local curve, peak = {}, xy[#xy].y
        for i = 1, #xy - 1 do
            local p0, p1, p2, p3 = xy[math.max(i - 1, 1)], xy[i], xy[i + 1], xy[math.min(i + 2, #xy)]
            local steps = math.max(4, math.ceil((p2.x - p1.x) / 2))
            for step = 0, steps - 1 do
                local t = step / steps
                local t2, t3 = t * t, t * t * t
                local function at(k)
                    return 0.5
                        * (
                            2 * p1[k]
                            + (p2[k] - p0[k]) * t
                            + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                            + (3 * p1[k] - p0[k] - 3 * p2[k] + p3[k]) * t3
                        )
                end
                local y = math.max(2, math.min(height - 2, at("y")))
                peak = math.max(peak, y)
                curve[#curve + 1] = { x = at("x"), y = y }
            end
        end
        curve[#curve + 1] = xy[#xy]
        -- The SVG gradient spans the actual curve, including any overshoot
        -- between samples. Sample it at the centre of each pixel row.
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
    view.tabs = chartTabs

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
            local slot = plotWidth() / #partBars
            if slot <= 0 then
                return
            end
            local index = math.max(1, math.min(#partBars, math.floor(cx / slot) + 1))
            local part = partBars[index]
            if part.bar:IsShown() then
                return slot * (index - 0.5), part.label:GetText() .. " · " .. part.value:GetText()
            end
            return
        end
        local xy, points = view.xy, view.drawn
        if not xy or not points or #xy < 2 then
            return
        end
        local best, gap = 1, math.huge
        for i, p in ipairs(xy) do
            local d = math.abs(p.x - cx)
            if d < gap then
                best, gap = i, d
            end
        end
        local external = view.h and view.h.externalDays and view.unit == 86400 and view.h.externalDays[points[best].d]
        return xy[best].x,
            (external and "Auctionator · " or "") .. when(points[best].d) .. " · " .. U.money(points[best].v)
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
        local points, unit, from, to = F.Market.rangePrices(view.h, view.now or 0, UI.dealChartRange)
        view.unit = unit
        return points, from, to
    end
    -- Shows the chart of the open tab: the curve of the days, or the bars of the parts of the day.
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
                -- The card has a one-pixel border and four pixels of top padding.
                -- Clickable facts extend their divider into the hover area.
                local depth = (5 + (i - 1) * 30) * 787 / 960
                local inset = METRIC_VIEWS[i] and 12 or 16
                UI.theme.panelRule(metricRules[i], card, depth, inset, -inset)
            end
        end
        for _, b in ipairs(chartTabs) do
            b.fit() -- the font may load after the card was built (its width was guessed)
            tabInk(b, false)
            b.line:SetShown(b.view == mode)
        end
        local inset = mode == "history" and rangeWidth + rangeGap or 0
        -- The scroll gutter shifts the vertically centred plot down one
        -- design pixel. Keep the range buttons and their hit boxes fixed.
        local edge = UI.right and UI.right.GetRight and UI.right:GetRight()
        local stop = p.GetRight and p:GetRight()
        local shift = edge and stop and edge - stop > 1 and 787 / 960 or 0
        if view.plotShift ~= shift then
            -- Text follows the card's half-pixel origin before the plot snaps.
            for i, caption in ipairs(metricCaptions) do
                alignCaption(i, caption, shift * 0.5)
            end
        end
        if view.plotInset ~= inset or view.plotShift ~= shift then
            view.plotInset, view.plotShift = inset, shift
            spark:SetPoint("TOPLEFT", chart, "TOPLEFT", inset, -plotTop - shift)
            spark:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", 0, 1 - shift)
        end
        layoutSparkGrid()
        for _, b in ipairs(rangeTabs) do
            local on = b.range == UI.dealChartRange
            local c = on and UI.theme.rgb.word or UI.theme.rgb.dim
            b.label:SetTextColor(c[1], c[2], c[3])
            b.line:SetShown(on)
            b:SetShown(mode == "history")
        end
        if mode == "history" then
            bestBand:Hide()
            for _, part in ipairs(partBars) do
                part.bar:Hide()
                part.label:Hide()
                part.value:Hide()
            end
            local points, from, to = view.rangePoints()
            drawSpark(points, from, to)
            if #points < 2 then
                view.empty:SetText(
                    view.emptyText
                        or view.h and L("No prices in this range yet.")
                        or L("Select an item to see its prices.")
                )
            end
        else
            drawSpark({})
            drawParts(view.h, mode == "sell")
            if not view.h then
                view.empty:SetText(L("Select an item to see its prices."))
                view.empty:Show()
            end
        end
    end
    layoutSparkGrid()
    spark:SetScript("OnSizeChanged", function()
        layoutSparkGrid()
        if (UI.dealChartView or "history") == "history" then
            drawSpark(view.rangePoints())
        else
            drawParts(view.h, UI.dealChartView == "sell")
        end
    end)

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

-- A strategy's one-line explanation belongs above the chart. Opening a
-- plan, valuation or profession list restores the full, scrollable footer.
function UI.strategyLayout(page, insight, lists, bar)
    local chart = insight.frame
    local panel = UI.theme.box(bar, "BACKGROUND", -7, "panel", bar, nil, 7)
    local hint = text(page, "GameFontHighlightSmall")
    hint:SetPoint("BOTTOMLEFT", chart, "TOPLEFT", 5, 10)
    hint:SetPoint("BOTTOMRIGHT", chart, "TOPRIGHT", UI.STAT_CARD + 5, 10)
    hint:SetFontObject(UI.theme.text("CodexStrategyHint", 11, UI.theme.rgb.muted))
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    UI.hoverOnly(hint)
    local expanded, previous
    return function(details)
        local full = details and true or false
        if not full then
            local message = bar.text:GetText() or ""
            if previous ~= message then
                previous = message
                hint:SetText(message)
                UI.tip(hint, nil, message, "ANCHOR_TOP")
            end
        end
        if full == expanded then
            return
        end
        expanded = full
        local bottom = full and 120 or UI.PAGE_FOOT + UI.PAGE_GAP
        chart:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, bottom)
        chart:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -UI.STAT_CARD - 10, bottom)
        local gap = full and 10 or UI.DEAL_HINT + 5
        for _, list in ipairs(lists) do
            list.hintGap = full and 0 or 6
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
        hint:SetShown(not full)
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
        UI.selectDeal(list[index].key)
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
        or UI.dealPage
        or UI.revealDeal
    then
        return false
    end
    UI.refreshDeals(view)
    return true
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
        UI.kpis = UI.theme.kpis(p, {
            { "list", L("Deals"), "blue" },
            { "wallet", L("All: cost"), "info" },
            { "trending-up", L("Profit"), "green" },
            { "target", L("Expected"), "amber" },
        }, UI.KPI_HEIGHT)
        UI.kpis:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
        UI.kpis:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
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
        { "Buy at", 98.91 },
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
        { "Buy at", 114.2 },
        { "Sells at", 126.4 },
        { "Cost", 114.2 },
        { "Profit", 114.2 },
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
    UI.dealTable = table_(list, DEAL_COLUMNS, DEAL_ROWS, function(row)
        UI.selectDeal(row.key)
    end, onSort, DEAL_SIZE)
    UI.dealTables.all = UI.dealTable
    UI.addSureBars(UI.dealTable, 6, 1.35)
    local function styleDealColumns(t, column)
        local font = UI.theme.text("CodexDealStatus", 11, UI.theme.rgb.white)
        for _, row in ipairs(t.rows) do
            -- The coloured gain uses inline money. The neutral price
            -- columns have their own coin bearing in the numeric font.
            for i = 2, column == 7 and 4 or 5 do
                local price = row.cols[i]
                price.columnLift = i == 5 and -0.35 or 1
                price:SetPoint("RIGHT", row, "RIGHT", price.codexRight, price.columnLift)
            end
            local cell = row.cols[column]
            cell:SetFontObject(font)
            cell.columnLift = 0
            cell:SetPoint("RIGHT", row, "RIGHT", cell.codexRight, 0)
        end
    end
    styleDealColumns(UI.dealTable, 7)
    UI.vendorTable = table_(list, VENDOR_COLUMNS, DEAL_ROWS, function(row)
        UI.selectDeal(row.key)
    end, onSort, DEAL_SIZE)
    UI.dealTables.vendor = UI.vendorTable
    UI.dealTable.redraw, UI.vendorTable.redraw = scrollDeals, scrollDeals
    styleDealColumns(UI.vendorTable, 6)
    -- Which table is on screen for the chosen filter.
    function UI.dealView()
        return UI.filter == "vendor" and UI.vendorTable or UI.dealTable
    end
    -- Measured resale column spans. As on All, leave room for the scrollbar
    -- in the final column. The name expands into whatever space is left.
    local resaleWidths = { 0, 74.3, 100.7, 118.3, 106.8, 118.3, 110.8, 102.6 }
    -- Moving between the tables: the one in view shows, the other hides.
    function UI.showDealTable()
        if UI.filter == "flip" then
            UI.dealTable.columnWidths(resaleWidths)
        elseif UI.dealTable.activeWidths == resaleWidths then
            UI.dealTable.columnWidths(nil)
        end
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
        "Buy at",
        "The price of one unit: what the deal pays on average for each (several lots may have different prices). Qty times this is the whole cost."
    )
    headerTip(
        UI.dealTable.headers[5],
        "Profit",
        "What the deal earns once every unit sells at its Sells at price, after the cut and the deposits. Sorting by it puts the largest profit first; to weigh it by the chance of a sale, sort by Sure. The line under the table adds the expected sum."
    )
    headerTip(
        UI.dealTable.headers[6],
        "Est./day",
        "Units bought per day at 85% of the Sells at price or more, not a sale probability. Counted from lots seen bought between full scans: a lot that got smaller is a sure sale; a lot that vanished whole counts only when the next scan shows its seller did not post the item again. Expired/cancelled lots, reposts at any price, your own purchases and one-off sweeps (above three times the usual scan pair) are left out.\n\nTwo usable full scans are required. Zero means none was bought; '-' means unknown. Orange: only whole lots were seen, no lot bought in part. Vendor deals need no auction-house resale.\n\nGrey estimates use data older than 3 hours. Checking a current price does not refresh sale history. Short observations are smoothed: one unit bought in 15 minutes counts as about 5-6 a day, not 96."
    )
    headerTip(
        UI.dealTable.headers[7],
        "Sure",
        "How sure the deal is to pay back at its Sells at price: the chance that real buyers take a lot listed at that price within 2 days. It depends on the price alone, not on how many you buy or hold.\n\nFrom the sales seen at 95% of the price or more. Few sales give a low number even when they came fast (four sales in one hour are no promise). A whole lot that vanished counts half (often another reseller, not a buyer); shelves cleared in one go, a rival who undercuts often, stock of the item that did not sell and old sales data lower it.\n\nGreen 70% and more, yellow 40%, red below. Vendor deals: 100% (a merchant pays at once)."
    )
    -- The vendor page has its own headers (Cost in place of Est./day and Sure).
    headerTip(
        UI.vendorTable.headers[5],
        "Cost",
        "The money the whole offer asks for: Qty times Buy at, every lot on the shelf below the vendor price added up. A vendor deal is sure money, so an offer is listed even when the purse cannot pay for all of it; the Status column says so, and Buy then takes the part the money covers."
    )
    headerTip(
        UI.vendorTable.headers[6],
        "Profit",
        "What one unit brings once a merchant has bought it: Sells at less Buy at. No auction house cut and no deposit are counted (a merchant pays at once). The line under the table adds up the whole offers."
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
    UI.dealBox = UI.scrollText(hint, 1, 2, 0)
    UI.dealText = UI.dealBox.text
    if UI.theme then
        UI.dealBox.rowTexts[1]:SetFontObject(UI.theme.text("CodexDealHint", 11, UI.theme.rgb.muted))
    end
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
        UI.buyDeal(UI.selected)
    end
    UI.confirmButton = button(bar, "Confirm purchase", 150, function()
        F.Trade.confirm()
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
            F.Engine.message = nil -- the status shows this check, not an older message
            F.Deals.verify(UI.selected)
            F.Engine.changed()
            UI.refresh()
        end
    end)
    UI.ignoreButton = button(bar, "Ignore item", 107, function()
        local d = UI.selected and F.Deals.get(UI.selected)
        if d then
            F.Shopping.block(d.key, U.linkName(d.link) or d.key)
            dropSelection()
            UI.refresh()
        end
    end)
    UI.ignoreButton:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 7)
    UI.ignoreSeller = button(bar, "Ignore seller", 154, function()
        local d = UI.selected and F.Deals.get(UI.selected)
        if d then
            UI.showSellers(F.Sellers.details(d))
        end
    end)
    UI.ignoreSeller:SetHeight(33)
    UI.ignoreSeller:SetPoint("LEFT", UI.ignoreButton, "RIGHT", 8, 0)
    for _, b in ipairs({ UI.ignoreButton, UI.checkButton, UI.cancelButton, UI.buyButton }) do
        b:SetHeight(33)
    end
    UI.ignoreButton:SetWidth(88)
    -- Translated labels can be wider than the fixed footer art.
    UI.checkButton:SetWidth(math.max(88, math.ceil(UI.labelWidth(UI.checkButton)) + 20))
    UI.ignoreSeller:SetWidth(math.max(154, math.ceil(UI.labelWidth(UI.ignoreSeller)) + 20))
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
    if UI.theme and UI.theme.variant then
        UI.theme.variant(UI.buyButton, "primary", true)
        UI.theme.variant(UI.runButton, "primary", true)
    end
    local batch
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
        cancel:SetWidth(batch and 63 or 62)
        UI.checkButton:SetPoint("RIGHT", cancel, "LEFT", batch and -8 or -9, 0)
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
    local d = UI.selected and F.Deals.get(UI.selected)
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
    local shown = UI.filter == "vendor" and (UI.selected == nil or F.Trade.run ~= nil)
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
        UI.runButton:SetText(L("Confirm") .. " " .. U.money(op.cost))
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

function UI.selectDeal(key)
    F.Engine.input()
    local op = F.Trade.op
    if op and op.key ~= key and (op.state == "quote" or op.state == "quoted") then
        F.Trade.cancel() -- Confirm must never buy an item other than the selected one
    end
    UI.selected, UI.selectedAt, UI.buyHoverKey = key, F.Engine.clock(), nil
    -- A checked price belongs to its deal: another deal starts from its own figures.
    if UI.dealCheck and UI.dealCheck.key ~= key then
        UI.dealCheck = nil
    end
    if key then
        F.Trade.prepareBuy(key)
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
        how = U.finite(d.exitNext) and U.below(d.exitNext, d.kind) <= d.exit and "undercut"
            or cap and U.finite(usual) and cap < usual and "sales"
            or "usual"
    end
    return UI.priceWhy(d.exit, how, d.exitNext, h)
end

local function statusText(d, compact)
    local now = F.Engine.clock()
    F.Deals.fitWallet(d)
    -- A vendor deal is listed as the whole offer even when no part of it fits the purse: the status
    -- says what the click does (Buy then takes the part the money covers, as many units as it buys).
    if d.mode == "vendor" and d.short then
        return UI.C.bad .. L("cannot afford it yet") .. "|r"
    end
    if d.cost > F.Engine.wallet() then
        return UI.C.bad .. L("not enough money") .. "|r"
    end
    -- A check of the last D.FRESH seconds holds: "ready" stays while the background (sniper,
    -- auto check) checks the deal again. A check the player asked for is shown as such.
    local fresh = d.verified and now - d.verified <= F.Deals.FRESH
    local asked = F.Deals.queued[d.key] or F.Deals.search and F.Deals.search.key == d.key and F.Deals.search
    if asked and (asked.source == "manual" or asked.source == nil) then
        fresh = false
    end
    if F.Deals.search and F.Deals.search.key == d.key and not fresh then
        return UI.C.gold .. L("checking...") .. "|r"
    end
    if F.Deals.pending(d.key) and not fresh then
        return UI.C.gold .. L("queued") .. "|r"
    end
    if fresh then
        return UI.C.good .. L("ready") .. "|r"
    end
    if d.verified then
        return UI.C.soft .. L("check again") .. "|r"
    end
    if now - (d.found or now) > 1200 then
        return UI.C.soft .. L("old scan") .. "|r"
    end
    if d.quick then
        return UI.C.soft .. L("from quick scan") .. "|r"
    end
    if d.weak then
        return UI.C.warn .. L(compact and "few sales" or "few sales data") .. "|r"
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
    if d.mode == "shop" and d.resell then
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

local function saleEstimate(d, history, now)
    if d.mode ~= "flip" then
        return { known = false }
    end
    return F.Deals.rateOf(d.key, history[d.key], d.exit, now, F.Deals.sellQty(d))
end

-- The deal's Sure, or the one of the item's other endings when it has none (approx = true).
function UI.dealSure(d, now)
    local sure = F.Deals.sure(d, now)
    if U.finite(sure) or not d or (d.mode ~= "flip" and d.mode ~= "median") then
        return sure, false
    end
    return F.Deals.sureOf(d.key, d.exit, F.Deals.sellQty(d), now)
end

-- Sure as the pages show it: an approximation from other endings greyed, with "~".
local function formatDealSure(sure, approx)
    if approx then
        return UI.C.dim .. "~" .. UI.pct(sure) .. "%|r"
    end
    return UI.sureText(sure)
end

function UI.dealSureText(d, now)
    return formatDealSure(UI.dealSure(d, now))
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

-- Leave the gap to the coin's transparent inset. Even a Codex font can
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

local function sellsAtText(d, history)
    local unsure = d.mode == "vendor" and d.vendorHow == "estimate"
        or d.mode == "flip" and F.Market.saleCap(history[d.key]) == nil
    -- The mark goes in front: the sums stay aligned on the right edge.
    return (unsure and UI.C.dim .. "*|r " or "") .. rowMoney(unitExit(d))
end

-- Sure (Deals.sure) as a percentage: green from 70%, yellow from 40%, red below.
function UI.sureText(sure)
    if not U.finite(sure) then
        return "-"
    end
    local pct = UI.pct(sure)
    local color = sure >= 0.7 and UI.C.good or sure >= 0.4 and UI.C.warn or UI.C.bad
    return color .. pct .. "%|r"
end

-- Sample quality (T32, F.Market.quality): what an Est./day or a Sure rests on. Below the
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
-- formula; thin gear data leans on similar gear), the same format, and "~" before it while the sample is below the T32 thresholds
-- (UI.noReliable says why). A thin sample still gives the best estimate there is (sales over the
-- hours watched plus M.PRIOR_HOURS, which pulls a few early sales towards 0); hiding it on one page
-- and showing it on another made two answers to one question.
function UI.perDayText(perDay, q)
    if not U.finite(perDay) then
        return "-"
    end
    if q and not q.reliable then
        return UI.C.warn .. "~|r" .. rate(perDay)
    end
    return rate(perDay)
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
            "|cffffd100Sure|r %s: chance real buyers take %d at this price in %d h (%d bought at 95%% of it or more in %.1f h watched; %d%% real buyers)."
        ),
        UI.sureText(sure),
        d.qty,
        math.floor(parts.selling + 0.5),
        math.floor(parts.units + 0.5),
        parts.hours,
        UI.pct(parts.real)
    )
    local extra = {}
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
    -- T32: below the sample thresholds the figures are not shown as numbers.
    local q = c.quality
    local unreliable = q and not q.reliable
    local perDay = c.sale and c.sale.known and UI.perDayText(c.sale.perDay, q) or "-"
    local line = UI.C.info
        .. L("Check")
        .. "|r "
        .. string.format(
            L("at %s each: Sure %s, about %s a day sell, %s after the cut"),
            U.money(c.price),
            -- Too few sales to trust: the figure is still shown, marked "?", so a new price visibly
            -- moves it.
            unreliable and (U.finite(c.sure) and UI.sureText(c.sure) .. "?" or "-") or UI.sureText(c.sure),
            perDay,
            U.money(c.net)
        )
    if c.profit then
        line = line .. L("  •  ") .. L("Profit") .. " " .. UI.signed(math.floor(c.profit + 0.5))
    end
    local lines = { line }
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
function UI.expectedLine(d, perDay)
    if not U.finite(d.ev) or not U.finite(d.profit) then
        return nil
    end
    local line = string.format(
        L("%s %s on average (profit times Sure, less lost deposits)"),
        gold("Expected"),
        UI.signed(math.floor(d.ev + 0.5))
    )
    local daily, days = F.Market.dayReturn(d.ev, d.cost, d.qty, perDay)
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

-- T25: a resale below the median: what it buys, the median it relists at, the profit after the
-- cut and the deposits, and its risk (Sure with its limits, the sales sample behind them).
function UI.medianDetail(d, roi, each)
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
    lines[#lines + 1] = UI.expectedLine(d, d.perDay)
    local risk = gold("Risk") .. " " .. UI.sureLimitsText(d.sure)
    if not U.finite(d.sure) then
        local other = F.Deals.siblingEstimate(d.key, d.qty, F.Engine.clock())
        if other then
            risk = gold("Risk")
                .. " "
                .. string.format(
                    other.peers and L("about Sure %s, Est./day %.1f from %d gear items of about this price")
                        or L("about Sure %s, Est./day %.1f from %d other endings of the item"),
                    U.finite(other.sure) and (UI.pct(other.sure) .. "%") or "-",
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
        lines[#lines + 1] = UI.C.warn
            .. L(
                "Few sales data: the item's sales are not measured reliably yet (two scan pairs and enough hours). Reset only when every lot under the price is at most a day of sales."
            )
            .. "|r"
    end
    lines[#lines + 1] = string.format(
        L(
            "Market reset: every lot under the usual price is bought (%d lots, the cheapest up to %s), so your relist is the cheapest left. All or nothing: at most three days of the item's sales and %d lots. Others can list under you later: the risk is the range above."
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
function UI.dealDetail(d, estimate, h, now)
    local roi = d.cost > 0 and UI.pct(d.profit / d.cost) or 0
    local each = math.floor(d.cost / math.max(1, d.qty) + 0.5)
    if d.strategy == "median" then
        return UI.medianDetail(d, roi, each)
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
            lines[#lines + 1] = L("The vendor price counts the safety margin of Settings → General.")
        end
        if d.refused then
            lines[#lines + 1] = L("A merchant has refused this item before: check that it can be sold before buying.")
        end
        if d.kind ~= "commodity" then
            lines[#lines + 1] = L("Items are bought one auction per click; the next lot is checked ahead.")
        end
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
    -- T32: the sample behind Demand and Sure. Below the thresholds the same numbers as the columns,
    -- Demand marked "~" (Sure "?"), and the reason under them.
    local q = U.finite(d.exit) and F.Market.quality(h, d.exit, now) or nil
    local thin = q and not q.reliable and (q.reason ~= "no_data" or (estimate and estimate.known))
    if estimate and estimate.known then
        local line = string.format(
            L("%s %s a day at %s or more"),
            gold("Demand"),
            UI.perDayText(estimate.perDay, thin and q or nil),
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
        lines[#lines + 1] = line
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
function UI.insightFacts(view, h, now, qty, perDay, vendor, points)
    local setMetric = view.setMetric
    local timing = h and F.Market.timing(h, now)
    local function gap(f)
        local v = (f or 1) - 1
        return (v < 0 and "−" or "+") .. string.format("%.1f%%", math.abs(v * 100))
    end
    if timing and timing.ready and UI.slotName then
        setMetric(1, UI.slotName(timing.low), gap(timing.low.f))
        setMetric(2, UI.slotName(timing.high), gap(timing.high.f))
    else
        setMetric(1, "—")
        setMetric(2, "—")
    end
    if vendor then
        setMetric(3, L("at once"), L("merchant"))
    elseif U.finite(perDay) and perDay > 0 then
        local days = (qty or 1) / perDay
        local shown = days < 1 / 24 and "<1 h"
            or days < 1 and string.format("~%d h", math.floor(days * 24 + 0.5))
            or string.format("~%.1f d", days)
        setMetric(3, shown)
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
    if not o then
        view.icon:SetTexture(nil)
        view.icon:SetAlpha(0)
        view.name:SetText("")
        view.source:ClearAllPoints()
        view.source:SetPoint("LEFT", view.frame, "LEFT", 16, -10)
        view.source:SetPoint("RIGHT", view.frame, "LEFT", 201, -10)
        view.source:SetText(L("Market reference (14 days)"))
        view.price:SetText("")
        view.change:SetText("")
        if view.changePill then
            view.changePill:Hide()
        end
        for i in ipairs(view.metrics) do
            view.setMetric(i, "—")
        end
        view.points, view.h, view.now = {}, nil, now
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
    view.name:SetText(U.linkName(rawName) or rawName or o.key)
    view.source:ClearAllPoints()
    view.source:SetPoint("TOPLEFT", view.name, "BOTTOMLEFT", 0, o.preview and -3 or -4.5)
    view.source:SetPoint("RIGHT", view.name, "RIGHT", o.preview and 6 or 14, 0)
    local imported = UI.localHistory(o.key, h, now)
    local display = imported or h and UI.chartHistory(o.key, h, now)
    view.source:SetText(
        imported and L("Auctionator median low")
            or display and display.externalDays and next(display.externalDays) and L("ACX with Auctionator lows")
            or o.source
            or L("Market reference")
    )
    local reference = F.Market.marketReference(h, now)
    local current = reference.current and reference.current.price
    local median = reference.combined and reference.combined.median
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
    view.points, view.h, view.now = points, display, now
    view.emptyText = nil
    view.paintView()
    UI.insightFacts(view, h, now, o.qty, o.perDay, o.vendor, points)
end

-- Strategy pages share Deals' chart controls, including when a scan has no history.
function UI.previewMarket(view, key, price, preview, id)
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
        name = not key and (U.itemInfo(id) or "item:" .. id) or nil,
        price = price,
        preview = preview,
        source = preview and L("Preview · market") or L("Market reference"),
    }, h, now)
end

function UI.strategySummary(p, labels)
    local bar = UI.theme.kpis(p, {
        { "list", L(labels[1]), "blue" },
        { "wallet", L(labels[2]), "info" },
        { "trending-up", L(labels[3]), "green" },
        { "target", L(labels[4]), "amber" },
    }, UI.KPI_HEIGHT)
    bar:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    return function(count, second, third, fourth)
        bar.place()
        bar.tiles[1]:set(tostring(count))
        for i, amount in pairs({ [2] = second or false, [3] = third or false, [4] = fourth or false }) do
            bar.tiles[i]:set(amount and U.tileMoney(amount) or "-")
        end
    end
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
    -- No period in the name: the range pills beside it choose 24 hours, 7 or 31 days.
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
        preview = preview,
        price = unitExit(d),
        qty = d.qty,
        perDay = estimate and estimate.known and estimate.perDay or nil,
        vendor = d.mode == "vendor",
    }, h, now)
end

-- The All view can narrow its own rows without changing the engine list,
-- the route a purchase would take, or the dedicated strategy views.
local allSwitch = {
    flip = "allFlip",
    median = "allMedian",
    vendor = "allVendor",
    disenchant = "allDisenchant",
    shop = "allShop",
}

function UI.matchesAll(d, now, score)
    local s = F.db.settings
    local route = d.strategy == "median" and "median" or d.mode
    if s[allSwitch[route]] == false then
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

-- Keep a player or Advisor selection through a price change above the cap.
local function includeInAll(d, now, score)
    return (UI.section == "deals" and UI.filter == "all" and d.key == UI.selected) or UI.matchesAll(d, now, score)
end

function UI.dealsForView(filter, score)
    local list = F.Deals.visible(filter)
    if filter ~= "all" then
        return list
    end
    local now, kept = F.Engine.clock(), 0
    for _, d in ipairs(list) do
        if includeInAll(d, now, score) then
            kept = kept + 1
            list[kept] = d
        end
    end
    for i = #list, kept + 1, -1 do
        list[i] = nil
    end
    return list
end

-- Chips and the Check all button don't need a copy of the sorted results.
function UI.dealCount(filter, score, firstOnly)
    local now, count = F.Engine.clock(), 0
    for _, d in ipairs(F.Deals.list) do
        if F.Deals.route(d, filter) and (filter ~= "all" or includeInAll(d, now, score)) then
            if firstOnly then
                return 1
            end
            count = count + 1
        end
    end
    return count
end

function UI.dealChipCounts(relayout, current, score)
    if not (UI.theme and UI.theme.chipCount) then
        return
    end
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
            local count = filter == UI.filter and current and #current or UI.dealCount(filter, score)
            UI.theme.chipCount(row, count)
        elseif others[id] then
            local ok, n = pcall(others[id])
            UI.theme.chipCount(row, ok and n or nil)
        end
    end
    if relayout and UI.chips and UI.layoutChips then
        UI.layoutChips(UI.chips)
    end
end

local function sortDeals(view, vendor, now, estimate, score)
    local list = UI.dealsForView(UI.filter, score)
    UI.dealChipCounts(true, list, score)
    -- The vendor filter has its own columns (Cost instead of Est./day and Sure), so the page uses
    -- one table at a time and the sort and window work on that one.
    UI.showDealTable()
    -- The figures the two layouts share. The general page keeps the columns it always had (Status,
    -- the last one, falls through to the state ranking below); the vendor page has one column fewer
    -- and its fifth is the collection cost, its sixth the profit of one unit (Sells at - Buy at).
    local function sortValue(d)
        local field = UI.dealSort
        if field == 1 then
            local name = nameOf(d.key, d.link)
            return string.lower(U.linkName(name) or name)
        elseif field == 2 then
            return d.qty
        elseif field == 3 then
            return unitCost(d)
        elseif field == 4 then
            return unitExit(d)
        elseif field == 5 then
            -- The profit the column shows: sorting by the expected value (profit times Sure) put a
            -- 271g row above a 580g one, and the column looked unsorted. Sure has its own column.
            return vendor and (d.offer and d.offer.cost or d.cost) or d.profit
        elseif field == 6 then
            return vendor and (unitExit(d) - unitCost(d)) or estimate(d).perDay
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
    local values = {}
    for _, d in ipairs(list) do
        values[d.key] = sortValue(d)
    end
    table.sort(list, function(a, b)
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
    local selectedDeal = UI.selected and F.Deals.get(UI.selected)
    if UI.dealCheck and (not selectedDeal or selectedDeal.key ~= UI.dealCheck.key) then
        UI.dealCheck = nil
    end
    if UI.dealCheck and not vendor and selectedDeal.mode == "flip" then
        local result = F.Deals.checkDeal(selectedDeal, UI.dealCheck.price, now)
        if result then
            check = { key = selectedDeal.key, price = UI.dealCheck.price, result = result }
        end
    end
    local shown = view.window(list)
    for i, r in ipairs(view.rows) do
        local d = shown[i]
        if d then
            UI.bindRowItem(r, d.key, d.link)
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
                r.cols[2]:SetText(rowMoney(unitCost(d)))
                r.cols[3]:SetText(sellsAtText(d, history))
                r.cols[4]:SetText(rowMoney(o.cost or 0))
                -- One unit, the difference of the two price columns; the line under the table adds
                -- up the whole offers.
                local gain = unitExit(d) - unitCost(d)
                local tint = gain < 0 and UI.theme.rgb.red or UI.theme.rgb.green
                r.cols[5]:SetTextColor(tint[1], tint[2], tint[3])
                r.cols[5]:SetText(rowMoney(gain, U.money))
                r.cols[6]:SetText(dealStatus(d))
            elseif check and check.key == d.key then
                -- The selected resale at the price checked (blue), its figures from F.Deals.checkDeal.
                r.cols[1]:SetText(d.qty)
                r.cols[2]:SetText(rowMoney(unitCost(d)))
                r.cols[3]:SetText(UI.C.info .. rowMoney(check.price, U.money) .. "|r")
                r.cols[4]:SetText(rowMoney(math.floor(check.result.profit + 0.5)))
                r.cols[5]:SetText(estimateText(d, check.result.sale, history[d.key], check.price, now))
                r.cols[6]:SetText(UI.sureText(check.result.sure) .. (check.result.thin and UI.C.warn .. "?|r" or ""))
                UI.paintSureBar(r, check.result.sure)
                r.cols[7]:SetText(dealStatus(d))
            else
                r.cols[1]:SetText(d.qty)
                r.cols[2]:SetText(rowMoney(unitCost(d)))
                r.cols[3]:SetText(sellsAtText(d, history))
                r.cols[4]:SetText(rowMoney(d.profit))
                r.cols[5]:SetText(estimateText(d, estimate(d), history[d.key], d.exit, now))
                local sure, approx = score(d)
                r.cols[6]:SetText(formatDealSure(sure, approx))
                UI.paintSureBar(r, sure)
                r.cols[7]:SetText(dealStatus(d))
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
        insightDeal and estimate(insightDeal),
        insightDeal and history[insightDeal.key],
        now,
        selectedDeal == nil and insightDeal ~= nil
    )
    if scrolled == view then
        return
    end
    -- The totals: the vendor page counts the whole offers on the shelf (what is on offer, not only
    -- what the purse covers), every other page the deals as its rows buy them.
    local cost, profit, expected = 0, 0, 0
    for _, d in ipairs(list) do
        local o = vendor and (d.offer or d) or d
        cost, profit = cost + (o.cost or 0), profit + (o.profit or 0)
        expected = expected + (not vendor and U.finite(d.ev) and d.ev or (o.profit or 0))
    end
    local totals = ""
    if #list > 0 then
        totals = L("  •  ") .. string.format(L("all: cost %s  •  profit %s"), U.money(cost), U.money(profit))
        if not vendor and math.floor(expected) < profit then
            totals = totals
                .. string.format(
                    L("  •  expected %s"),
                    (expected < 0 and "-" or "") .. U.money(math.abs(math.floor(expected + 0.5)))
                )
        end
    end
    UI.pageText:SetText(string.format(L("Deals: %d"), #list) .. totals)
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
        local purse = GetMoney and GetMoney() or 0
        tiles[1]:set(tostring(#list), nil, string.format(L("%d checked • %d ready"), checked, ready))
        tiles[2]:set(
            U.tileMoney(cost),
            nil,
            (cost > 0 and purse > 0) and string.format(L("%d%% of your gold"), math.floor(cost / purse * 100 + 0.5))
                or "—"
        )
        tiles[3]:set(
            U.tileMoney(profit),
            profit < 0 and rgb.red or nil,
            cost > 0 and string.format(L("return %d%%"), math.floor(profit / cost * 100 + 0.5)) or "—"
        )
        local ev = math.floor(expected + 0.5)
        tiles[4]:set(
            U.tileMoney(ev),
            ev < 0 and rgb.red or nil,
            L(vendor and "based on vendor prices" or "profit weighted by Sure")
        )
    end
    local empty = view.empty
    if #list == 0 then
        if UI.filter == "all" and #F.Deals.list > 0 then
            empty:SetText(L("No deals match the filters for All. Choose a strategy or adjust Settings."))
        elseif UI.filter == "disenchant" and (not F.Scan.busy() or F.Disenchant.status(true)) then
            empty:SetText(UI.noDisenchantText())
        elseif UI.filter == "median" and F.Deals.medianOff() then
            empty:SetText(UI.noMedianText())
        elseif F.Scan.busy() then
            empty:SetText(L("The full scan is being processed. Deals appear when it ends."))
        elseif not F.Scan.last then
            empty:SetText(
                L(
                    "Press Full scan. The addon reads every auction of the house (once per 15 minutes) and lists:\n- lots cheaper than a vendor pays for them (no risk);\n- lots far below the next seller of an item that really sells (resale)."
                )
            )
        elseif UI.filter == "median" then
            empty:SetText(UI.noMedianText(F.Scan.last.stats))
        elseif UI.filter == "flip" then
            empty:SetText(UI.noResaleText(F.Scan.last.stats))
        else
            empty:SetText(
                L(
                    "No lot below the vendor price right now. Vendor prices load during the first minutes after a scan; deals appear here as soon as they are found."
                )
            )
        end
        view.showEmpty()
    else
        empty:Hide()
    end
    local d, op = selectedDeal, F.Trade.op
    if d then
        local lines = UI.dealDetail(d, estimate(d), history[d.key], now)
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
        local sellers, uncertain = F.Sellers.details(d)
        if uncertain then
            table.insert(
                lines,
                1,
                UI.C.warn .. L("Seller uncertain. The auction house may choose the supplier.") .. "|r"
            )
        end
        if #sellers > 0 then
            lines[#lines + 1] = table.concat(sellers, ", ")
        end
        UI.ignoreSeller:SetEnabled(#sellers > 0)
        UI.dealBox.set(lines, d.key)
    else
        UI.ignoreSeller:SetEnabled(false)
        UI.dealBox.set({ L("Select a deal. Its price is checked on the auction house before you can buy.") }, "")
    end
    UI.checkButton:SetEnabled(d ~= nil and not F.Deals.pending(d.key) and not F.Trade.busy() and not F.Scan.blocking())
    UI.ignoreButton:SetEnabled(d ~= nil)
    -- The price box starts at the deal's own Sells at; Reset puts it back.
    local canCheck = not vendor and d ~= nil and d.mode == "flip"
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
    UI.confirmButton:SetEnabled(op ~= nil and op.state == "quoted")
    UI.cancelButton:SetEnabled(op ~= nil and (op.state == "quote" or op.state == "quoted"))
    local caption, ready = UI.buyState(d)
    UI.buyButton:SetText(caption)
    UI.buyButton:SetEnabled(ready)
    local fs = UI.buyButton.GetFontString and UI.buyButton:GetFontString()
    local shown = fs and fs.GetStringWidth and fs:GetStringWidth() or 0
    UI.buyButton:SetWidth(math.max(156, math.ceil(shown) + 24))
end

-- Shopping list page
local SHOP_ROWS = 10 -- the model: 31 + 10 x 35 under the item field, over the chart and the buttons
function UI.createShop(p)
    -- The model's page: the item field on top (with the price and quantity it is bought at), the
    -- list, the chart of the selected item, and Export, Import ... Ignore item, Remove, Add.
    UI.shopItem = UI.inputRow(p, "Item name, e.g. Silk Cloth")
    UI.shopQty = editbox(p, 70)
    UI.shopQty:ClearAllPoints()
    UI.shopQty:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    UI.shopQty:SetHeight(UI.PAGE_ROW)
    UI.shopMax = editbox(p, 110)
    UI.shopMax:ClearAllPoints()
    UI.shopMax:SetPoint("RIGHT", UI.shopQty, "LEFT", -14, 0)
    UI.shopMax:SetHeight(UI.PAGE_ROW)
    -- The empty list starts with a single full-width field. Keep both
    -- precise inputs available for a new entry or a retained custom limit.
    local function layoutEntry()
        local expanded = UI.shopItem:GetText() ~= "" or UI.shopQty:GetText() ~= "" or UI.shopMax:GetText() ~= ""
        UI.shopQty:SetShown(expanded and not UI.shopHidden)
        UI.shopMax:SetShown(expanded and not UI.shopHidden)
        if expanded then
            UI.shopItem:SetPoint("TOPRIGHT", UI.shopMax, "TOPLEFT", -14, 0)
        else
            UI.shopItem:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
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
        layoutEntry()
        UI.shopIgnore:SetEnabled(UI.shopSelected ~= nil or self:GetText() ~= "")
    end
    UI.hiddenItem = UI.inputRow(p, "Item name to hide, e.g. Copper Ore")
    for _, pair in ipairs({ { UI.shopMax, "Up to: 1s" }, { UI.shopQty, "Qty: 20" } }) do
        local e = pair[1]
        local ghost = e:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        ghost:SetPoint("LEFT", e, "LEFT", 6, 0)
        ghost:SetText(L(pair[2]))
        if UI.theme and UI.theme.face then
            ghost:SetFontObject(UI.theme.face("CodexFieldHint", 12, UI.theme.rgb.dim))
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
    UI.shopTable = table_(
        list,
        {
            { "Name" },
            -- The model's columns at 0.903: 166, 101, 173 and 270 px, the status at the right.
            { "Price range", 150 },
            { "Qty", 92 },
            { "Cheapest", 155, nil, "The cheapest lot seen today; - when the item was not scanned today." },
            { "Status", 236 },
        },
        SHOP_ROWS,
        function(row)
            UI.shopSelected = UI.shopSelected ~= row.key and row.key or nil
            UI.refresh()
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
        local max, percent = F.Shopping.parseMax(UI.shopMax:GetText() ~= "" and UI.shopMax:GetText() or "1s")
        if not max and not percent then
            F.Engine.notify("values")
            return
        end
        local qty = tonumber(UI.shopQty:GetText()) or 20
        F.Engine.notify("looking")
        F.Shopping.find(UI.shopItem:GetText(), function(key, name, message)
            if not key then
                F.Engine.notify(message)
                return
            end
            if not F.Shopping.add(key, max, qty, name, nil, percent) then
                F.Engine.notify(L("Invalid price range. Check the minimum and maximum."))
                return
            end
            UI.shopItem:SetText("")
            F.Engine.notify("saved")
        end)
    end)
    -- The selected entry (or the item in the field) on the ignore list: it never becomes a deal.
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
            UI.buttonRow(p, { UI.hiddenRefresh }, { UI.shopRemove, UI.hiddenRemove, UI.shopAdd })
            UI.shopRemove:resetLabel()
            UI.shopRemove:SetWidth(math.max(95, math.ceil(UI.labelWidth(UI.shopRemove)) + 20))
            UI.shopRemove:fitLabel()
            UI.theme.footerButton(UI.hiddenRefresh, "first")
            UI.theme.footerButton(UI.hiddenRemove, "secondLast")
        else
            local left = { UI.shopExport, UI.shopImport }
            if UI.shopAuctionator:IsShown() then
                left[#left + 1] = UI.shopAuctionator
            end
            if UI.shopDrafts:IsShown() then
                left[#left + 1] = UI.shopDrafts
            end
            UI.buttonRow(p, left, { UI.shopIgnore, UI.shopRemove, UI.shopAdd })
            UI.theme.footerButton(UI.shopExport, "first")
            UI.theme.footerButton(UI.shopImport, "second")
            UI.theme.footerButton(UI.shopIgnore, "thirdLast")
        end
        UI.theme.footerButton(UI.shopRemove, UI.shopHidden and "thirdLast" or "secondLast")
        UI.theme.footerButton(UI.shopAdd, "primary")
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
local function shoppingQuote(key, history, day, maximum, minimum)
    local h = history[key]
    local last = h and h.days and h.days[#h.days]
    local cheap = last and last.d == day and last.min or nil
    local deal = F.Deals.get(key)
    local live = deal
        and deal.mode == "shop"
        and F.Shopping.rangeAllows(deal)
        and (not minimum or F.Shopping.inRange(deal.maxUnit, minimum, maximum))
    return cheap, live or F.Shopping.inRange(cheap, minimum, maximum), live
end

function UI.shoppingMatches()
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local day, count = math.floor(F.Engine.clock() / 86400), 0
    for _, key in ipairs(F.Shopping.keys()) do
        local _, match = shoppingQuote(key, history, day, F.Shopping.maxPrice(key), F.Shopping.saved(key).min)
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
    local day = math.floor(F.Engine.clock() / 86400)
    for _, e in ipairs(rows) do
        local cheap, match, live = shoppingQuote(e.key, history, day, e.max, e.min)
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
        return ({ nameOf(e.key, nil, e.name), e.max, e.qty, e.cheap, e.state })[column]
    end)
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
                r.cols[4]:SetText(
                    e.live and UI.C.good .. L("for sale now") .. "|r"
                        or not e.cheap and UI.C.dim .. L("not on sale") .. "|r"
                        or e.min and e.cheap < e.min and L("below your minimum")
                        or e.max and e.max > 0 and (e.state == 1 and UI.C.good .. L("at your price") .. "|r" or L(
                            "above your price"
                        ))
                        or L("watching")
                )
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
                "Add items you want to buy and the most you pay for one. The scan, the sniper and your own searches find lots at or below that price; they appear under Shopping deals."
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
        local limit = max and max > 0 and U.plainMoney(max):gsub(" ", "") or "-"
        local source = string.format(
            L(UI.shopSelected and "On your list · %s up to %s" or "First on the list · %s up to %s"),
            qty,
            limit
        )
        if #limit > 6 or #qty > 4 then
            source = string.format(L("%s up to %s"), qty, limit)
        end
        if e.min then
            source = qty .. " × " .. U.plainMoney(e.min):gsub(" ", "") .. "–" .. limit
        end
        UI.fillInsight(
            UI.shopInsight,
            { key = shown, name = e.name, source = source, qty = e.qty, price = max },
            history[shown],
            F.Engine.clock()
        )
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
        UI.bidKpis = UI.theme.kpis(p, {
            { "list", L("Deals"), "blue" },
            { "wallet", L("All: cost"), "info" },
            { "trending-up", L("Profit"), "green" },
            { "target", L("Expected"), "amber" },
        }, UI.KPI_HEIGHT)
        UI.bidKpis:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
        UI.bidKpis:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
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
            { "Buy at", 86 },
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

-- One unit of a bid at the item's usual price (the price box's start), or its worth.
local function bidUnitPrice(c)
    local item = U.parseKey(c.key)
    local usual = F.Deals.sellPriceOf(c.key)
    if U.finite(usual) and usual > 0 then
        return U.stepDown(usual, item and item.kind)
    end
    return math.floor((c.value or 0) / math.max(1, c.count or 1))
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
    local o = F.Bids.offer(c.key)
    local p = F.Engine.char().positions[c.key]
    return F.Deals.checkAt(c.key, check.price, c.count or 1, o and o.bid or c.bid, 0, p and p.qty or 0, now)
end

function UI.refreshBids()
    local now = F.Engine.clock()
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local function count(c)
        return math.max(1, c.count or 1)
    end
    local function bidOf_(c)
        local o = F.Bids.offer(c.key)
        return o and o.bid or c.bid or 0
    end
    local function profitOf(c)
        local o = F.Bids.offer(c.key)
        return o and o.profit or c.profit or 0
    end
    local rates = {}
    local function perDay(c)
        local e = rates[c.key]
        if e == nil then
            e = F.Deals.rateOf(c.key, history[c.key], math.floor((c.value or 0) / count(c)), now, count(c)) or false
            rates[c.key] = e
        end
        return e and e.known and e.perDay or nil
    end
    local open = F.Bids.open()
    local selectedBid = UI.bidSelected and bidOf(UI.bidSelected)
    if UI.bidChecked and (not selectedBid or UI.bidChecked.key ~= selectedBid.key) then
        UI.bidChecked = nil
    end
    local result = UI.bidCheckResult(selectedBid, now)
    UI.bidLayout(#open > 0 or result)
    local list = UI.bidTable.sort(F.Bids.current(), function(c, column)
        if column == 7 then
            return F.Bids.sure(c, now) or -1
        end
        return ({
            nameOf(c.key),
            count(c),
            bidOf_(c) / count(c),
            (c.value or 0) / count(c),
            profitOf(c),
            perDay(c) or -1,
            nil,
            F.Bids.offer(c.key) and 1 or F.Deals.pending(c.key) and 2 or 3,
        })[column]
    end)
    local cost, profit, expected = 0, 0, 0
    for _, c in ipairs(F.Bids.current()) do
        local sure = F.Bids.sure(c, now)
        cost, profit = cost + bidOf_(c), profit + profitOf(c)
        expected = expected + profitOf(c) * (U.finite(sure) and sure or 1)
    end
    for i, r in ipairs(UI.bidTable.rows) do
        local c = list[i]
        if c then
            local o = F.Bids.offer(c.key)
            UI.bindRowItem(r, c.key)
            r.icon:SetTexture(icon(c.id))
            local uncertain = F.Sellers.status(o or c) ~= "known"
            r.name:SetText((uncertain and UI.C.warn .. L("Seller?") .. "|r  " or "") .. nameOf(c.key))
            r.cols[1]:SetText(count(c))
            r.cols[2]:SetText(U.money(math.floor(bidOf_(c) / count(c) + 0.5)))
            r.cols[3]:SetText(U.money(math.floor((c.value or 0) / count(c) + 0.5)))
            r.cols[4]:SetText(U.money(profitOf(c)))
            local day = perDay(c)
            r.cols[5]:SetText(day and string.format("%.1f", day) or "-")
            local sure, approx = F.Bids.sure(c, now)
            r.cols[6]:SetText(approx and (UI.C.dim .. "~" .. UI.pct(sure) .. "%|r") or UI.sureText(sure))
            UI.paintSureBar(r, sure)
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
            UI.bindRowItem(r)
            r:Hide()
        end
    end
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
        preview and bidOf_(preview) / count(preview),
        not UI.bidSelected
    )
    if UI.bidKpis then
        UI.bidKpis.place()
        local tiles, n = UI.bidKpis.tiles, #list
        -- Checked: an exact read of the auction exists (Bids.offers); ready: that read is still fresh
        -- enough to bid on (Bids.offer).
        local checked, ready = 0, 0
        for _, c in ipairs(list) do
            checked = checked + (F.Bids.offers[c.key] and 1 or 0)
            ready = ready + (F.Bids.offer(c.key) and 1 or 0)
        end
        local purse = GetMoney and GetMoney() or 0
        tiles[1]:set(tostring(n), nil, string.format(L("%d checked • %d ready"), checked, ready))
        tiles[2]:set(
            U.tileMoney(cost),
            nil,
            (cost > 0 and purse > 0) and string.format(L("%d%% of your gold"), math.floor(cost / purse * 100 + 0.5))
                or "—"
        )
        tiles[3]:set(
            U.tileMoney(profit),
            nil,
            cost > 0 and string.format(L("return %d%%"), math.floor(profit / cost * 100 + 0.5)) or "—"
        )
        local ev = math.floor(expected + 0.5)
        tiles[4]:set(U.tileMoney(math.max(0, ev)), nil, L("profit weighted by Sure"))
    end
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
    local lines = {
        L(
            "Worth: the vendor price, or the usual auction price after the cut for an item that sells. Another player can still outbid you; the money then comes back by mail."
        ),
    }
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
    UI.bidText:SetText(table.concat(lines, "\n"))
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
}
local MY_BID_ROWS = 11 -- the model: 31 + 11 x 35 over the chart and the buttons
function UI.createMyBids(p)
    local list = UI.pageList(p, 0, true, UI.PAGE_FOOT)
    UI.myBidTable = table_(
        list,
        {
            { "Name" },
            { "Qty", 60 },
            { "My bid", 100 },
            { "Next bid", 100 },
            { "Worth", 100 },
            { "Status", 90, "LEFT" },
            { "Advice", 120, "LEFT" },
        },
        MY_BID_ROWS,
        function(row)
            UI.myBidSelected = row.auctionID
            UI.refresh()
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.myBidInsight = UI.buildInsight(p, UI.PAGE_FOOT + UI.PAGE_GAP)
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
    UI.theme.footerButton(UI.myBidRefresh, "first")
    UI.theme.footerButton(UI.myBidBuyout, "secondLast")
    UI.theme.footerButton(UI.myBidAgain, "primary")
end

function UI.refreshMyBids()
    local order = { outbid = 1, leading = 2, ended = 3, won = 4, lost = 5 }
    local list = UI.myBidTable.sort(F.Bids.mine(), function(b, column)
        return ({ nameOf(b.key or "", nil, b.name), b.qty, b.mine, b.next, b.value, order[b.status] or 9, b.profit })[column]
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
            r.cols[2]:SetText(b.mine and U.money(b.mine) or "-")
            r.cols[3]:SetText(b.next and U.money(b.next) or "-")
            r.cols[4]:SetText(b.value and U.money(b.value) or "-")
            local st = MY_BID_STATUS[b.status] or { "", b.status or "" }
            r.cols[5]:SetText(st[1] .. L(st[2]) .. "|r")
            local ad = b.advice and MY_BID_ADVICE[b.advice]
            r.cols[6]:SetText(ad and ad[1] .. string.format(L(ad[2]), b.price and U.money(b.price) or "") .. "|r" or "")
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
    UI.myBidAgain:SetEnabled(open and selected.status == "outbid" and selected.next ~= nil and F.AH.isOpen())
    UI.myBidBuyout:SetEnabled(open and selected.buyout ~= nil and F.AH.isOpen())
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
        UI.fillInsight(
            UI.myBidInsight,
            { key = b.key, id = b.id, name = b.name, source = source, qty = b.qty, price = b.value },
            history[b.key],
            F.Engine.clock()
        )
    else
        UI.fillInsight(UI.myBidInsight, nil, nil, F.Engine.clock())
    end
end

-- Locals later UI files share.
S.gold = gold
