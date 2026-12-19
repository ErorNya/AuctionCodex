local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local text = S.text
local button = S.button
local icon = S.icon
local nameOf = S.nameOf
local table_ = S.table_

local refreshMarket
UI.MARKET_CARD = 298
function UI.createStats(p)
    -- Both lists share the bottom of the card with the weekly summary and
    -- controls. Reserve their height when the table fits its scrollable rows.
    local list = UI.pageList(p, 0, false, 0)
    UI.tradeList = list
    UI.priceList = UI.pageList(p, 0, false, 0)
    local footer = CreateFrame("Frame", nil, p)
    footer:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", UI.PAGE_GAP, UI.PAGE_GAP + 6)
    footer:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -UI.PAGE_GAP, UI.PAGE_GAP + 6)
    footer:SetHeight(UI.PAGE_ROW)
    list.footerHeight, UI.priceList.footerHeight = UI.PAGE_ROW + 12, UI.PAGE_ROW + 12
    UI.priceTable = table_(UI.priceList, {
        { "Name" },
        { "Usual price", 177.6 },
        { "Cheapest", 148.3 },
        { "Change", 116.6 },
        { "Sells/day", 144.32 },
    }, 16, function() end, nil, UI.PAGE_SIZE)
    function UI.setMarketPanel(expanded)
        UI.clearMeasures()
        UI.marketPanel:SetShown(expanded)
        for _, panel in ipairs({ list, UI.priceList }) do
            panel:SetPoint("TOPLEFT", p, "TOPLEFT", 0, expanded and -UI.MARKET_CARD - 24 or 0)
        end
    end
    local toggle = button(footer, "Market", 128, function()
        UI.setMarketPanel(not UI.marketPanel:IsShown())
        UI.refresh()
    end)
    toggle:SetPoint("RIGHT", footer, "RIGHT", 0, 0)
    UI.statsToggle = button(footer, "My results", 126, function()
        UI.clearMeasures()
        UI.showTrades = not UI.showTrades
        UI.refresh()
    end)
    UI.statsToggle:SetPoint("RIGHT", toggle, "LEFT", -6, 0)
    UI.statsScope = UI.characterButton(footer)
    UI.statsScope:SetPoint("RIGHT", UI.statsToggle, "LEFT", -6, 0)
    -- Each header explains its column when hovered.
    UI.statsTable = table_(list, {
        { "Name", nil, nil, "The item. Click a header to sort by it, click again to reverse." },
        { "Bought", 66, nil, "Units you bought, all time." },
        { "Sold", 60, nil, "Units you sold: on the auction house and to merchants." },
        {
            "In stock",
            70,
            nil,
            "Units bought and not sold yet: in the bags or on sale. Red: not one sold for 3 days or more.",
        },
        {
            "Profit",
            104,
            nil,
            "What the sold units brought after the auction house cut, minus what they cost (lost deposits included). Red: a loss. Units still in stock do not count yet.",
        },
        {
            "Days to sell",
            90,
            nil,
            "How many days a unit took on average from purchase to sale. Lower is better.",
        },
        {
            "Posts sold",
            96,
            nil,
            "Of your posts of the item, the share that sold; the rest expired or were cancelled (lost deposit). Shown after 3 posts.",
        },
    }, 16, function() end, nil, UI.PAGE_SIZE)
    UI.statsText = text(footer, "GameFontHighlightSmall")
    UI.statsText:SetPoint("LEFT", footer, "LEFT", 0, 0)
    UI.statsText:SetPoint("RIGHT", UI.statsScope, "LEFT", -8, 0)
    -- Localized labels and long prices can occupy a second line.
    UI.statsText:SetHeight(UI.PAGE_ROW)
    UI.statsText:SetWordWrap(true)
    UI.statsText:SetJustifyV("MIDDLE")
    UI.statsText:SetJustifyH("LEFT")
end

-- Compare the items on Deals without iterating the entire auction history on each redraw.
-- Keep personal results and their sorting independent of the market price list.
local function refreshPrices()
    local deals = F.Deals.list
    local prices = #deals > 0 and not UI.showTrades
    -- The last deal disappearing or the first returning also switches the list,
    -- without a toggle click. Leave a separately visible market panel alone.
    local hidden = prices and UI.statsTable or UI.priceTable
    hidden.measure = nil
    UI.tradeList:SetShown(not prices)
    UI.priceList:SetShown(prices)
    UI.statsToggle:SetShown(#deals > 0)
    UI.statsToggle:SetText(prices and L("My results") or L("By item"))
    if not prices then
        UI.priceMeasure = nil
        return
    end
    local now = F.Engine.clock()
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local function price(d, column)
        if column == 1 then
            return nameOf(d.key, d.link)
        end
        local h = history[d.key]
        local cheap = h and h.scan and h.scan.low
        if column == 3 then
            return cheap
        end
        local usual = F.Market.usual(h)
        if column == 2 then
            return usual
        end
        local change = usual and usual > 0 and cheap and cheap / usual - 1 or nil
        if column == 4 then
            return change
        end
        local rate = usual and F.Deals.rateOf(d.key, h, usual, now)
        local perDay = rate and rate.known and rate.perDay or nil
        if column == 5 then
            return perDay
        end
        return usual, cheap, change, perDay, rate
    end
    -- Sort a separate catalogue. Only visible rows need all four price fields.
    if not UI.priceTable.sortIndex then
        deals = F.Deals.visible("all")
        table.sort(deals, function(a, b)
            return a.key < b.key
        end)
    end
    local shown = UI.priceTable.sort(deals, price)
    UI.priceMeasure = UI.measure(UI.priceTable, F.Engine.scope(), "One each at cheapest", function(d)
        return 1, price(d, 3)
    end)
    for i, row in ipairs(UI.priceTable.rows) do
        local e = shown[i]
        row:SetShown(e ~= nil)
        if e then
            local item = U.parseKey(e.key)
            local usual, cheap, change, perDay, sale = price(e)
            UI.bindRowItem(row, e.key, e.link)
            row.icon:SetTexture(item and icon(item.id) or 134400)
            row.name:SetText(nameOf(e.key, e.link))
            row.cols[1]:SetText(usual and S.rowMoney(usual) or "-")
            row.cols[2]:SetText(cheap and S.rowMoney(cheap) or "-")
            row.cols[3]:SetText(
                change and ((change >= 0 and UI.C.good or UI.C.bad) .. string.format("%+.1f%%", change * 100) .. "|r")
                    or "-"
            )
            row.cols[4]:SetText(UI.dailyCell(perDay, sale))
            row.selected:Hide()
        else
            UI.bindRowItem(row)
        end
    end
end

local function refreshTrades(all)
    local stats = UI.statsTable.sort(all, function(s, column)
        local shown = column == 1 and nameOf(s.key, nil, s.name)
        return ({
            U.linkName(shown) or shown,
            s.bought,
            s.sold,
            s.stock,
            s.sold > 0 and s.profit or nil,
            s.days,
            s.rate,
        })[column]
    end)
    for i, r in ipairs(UI.statsTable.rows) do
        local s = stats[i]
        if s then
            local item = U.parseKey(s.key)
            UI.bindRowItem(r, s.key)
            r.icon:SetTexture(item and icon(item.id) or 134400)
            -- The journal keeps the name the client gave at the time, maybe in another language.
            r.name:SetText(nameOf(s.key, nil, s.name))
            r.cols[1]:SetText(s.bought > 0 and s.bought or "-")
            r.cols[2]:SetText(s.sold > 0 and s.sold or "-")
            -- Stock that has not sold for 3 days or more is red.
            r.cols[3]:SetText(s.stock > 0 and (s.stale and UI.C.bad .. s.stock .. "|r" or s.stock) or "-")
            if s.sold > 0 then
                r.cols[4]:SetText((s.profit < 0 and UI.C.bad .. "-|r" or "") .. U.money(math.abs(s.profit)))
            else
                r.cols[4]:SetText("-")
            end
            r.cols[5]:SetText(s.days and string.format("%.1f", s.days) or "-")
            r.cols[6]:SetText(s.rate and UI.pctText(s.rate) or "-")
            r.selected:Hide()
            r:Show()
        else
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    local empty = UI.statsTable.empty
    if #stats == 0 then
        empty:SetText(L("No trades yet. Items appear here after the first purchase."))
        empty:Show()
    else
        empty:Hide()
    end
end

function UI.refreshStats()
    UI.statsScope:SetText(UI.scopeLabel())
    refreshPrices()
    if UI.marketPanel and UI.marketPanel:IsShown() then
        refreshMarket(UI.analyticsDays or 7)
    end
    -- Populate both tabs with client-localized names on first use. Later price
    -- updates only need the stock count until the player opens My results.
    local scope = UI.characterScope
    local player = scope or F.Engine.owner()
    if UI.tradeList:IsShown() or UI.statsTable.player ~= player then
        refreshTrades(F.Analytics.itemStats(scope))
        UI.statsTable.player = player
    end
    local measured = UI.priceMeasure
    if UI.tradeList:IsShown() then
        measured = UI.measure(UI.statsTable, "trades", "Profit", function(row)
            return row.sold, row.profit
        end)
    end
    local stale = 0
    if scope then
        for _, row in ipairs(UI.statsTable.sorted or {}) do
            stale = stale + (row.stale and 1 or 0)
        end
    else
        stale = F.Trade.staleCount()
    end
    local sum = F.Analytics.summary(7, scope)
    UI.statsText:SetText(
        measured
            or string.format(
                L("7 days: profit of closed sales %s • in stock %s • stale items (3+ days without a sale): %d"),
                U.money(sum.profit),
                U.money(sum.held),
                stale
            )
    )
end

-- Analytics page
-- The market lists, each with a name anyone understands and one line on what to do with it.
local MARKET_VIEWS = {
    { "gaps", "Bargains", "Selling today far below their usual price: click one to check it and buy." },
    { "liquid", "Popular", "Bought the most every day: the easiest to resell." },
    { "falling", "Cheaper", "Their price is dropping: wait before buying, sell yours soon." },
    { "rising", "Dearer", "Their price is rising: a good time to sell what you hold." },
    { "cheapNow", "Buy now", "Usually cheapest at this time of the week: buy now, sell at the time shown." },
    { "sellNow", "Sell now", "Usually dearest at this time of the week: sell now, buy at the time shown." },
    {
        "results",
        "My results",
        "What each item earned or lost in the period chosen above: profit, money in, units sold and return.",
    },
    {
        "strategies",
        "By strategy",
        "What the purchases of each strategy in the period turned into: profit of the units gone, units sold of those bought, return on their cost and per day held.",
    },
}
-- The list buttons share the row's width: seven at a fixed 96 px ran past the window's edge.
UI.VIEW_GAP = 3
function UI.layoutViewButtons()
    local row = UI.viewRow
    if not row then
        return
    end
    local total = tonumber(row.GetWidth and row:GetWidth() or 0) or 0
    local n = #MARKET_VIEWS
    local width = 71
    if total > 0 then
        width = math.floor((total - 12 - UI.VIEW_GAP * (n - 1)) / n)
    end
    for i, v in ipairs(MARKET_VIEWS) do
        local b = UI.viewButtons[v[1]]
        b:ClearAllPoints()
        b:SetWidth(width)
        b:SetPoint("LEFT", row, "LEFT", 6 + (i - 1) * (width + UI.VIEW_GAP), 0)
        if b.fitLabel then
            b:fitLabel()
        end
    end
end

-- The column names of the market lists and of My results (the table is the same).
local MARKET_HEADERS = { "Usual price", "Cheapest", "Change", "Sells/day" }
local RESULT_HEADERS = { "Profit", "Earned", "Sold", "Return" }
local STRATEGY_HEADERS = { "Profit", "Sold", "Return", "Per day" }

-- Timing is measured in six-hour buckets.  Showing a weekday made the result
-- look like a calendar appointment even though the model only knows the time
-- of day.  Keep the labels explicit and use the familiar AM/PM clock.
local TIME_PARTS = { "12 AM - 6 AM", "6 AM - 12 PM", "12 PM - 6 PM", "6 PM - 12 AM" }
-- An hour in the AM/PM clock of TIME_PARTS; Locale.lua gives Ukrainian the 24-hour one.
local function hourName(hour)
    local h = hour % 12 == 0 and 12 or hour % 12
    return L(h .. (hour < 12 and " AM" or " PM"))
end
local function slotName(s)
    if s and s.from and s.to then
        return string.format(L("%s - %s"), hourName(s.from % 24), hourName(s.to % 24))
    end
    local period = s and s.p and L(TIME_PARTS[s.p]) or L("Any time")
    return (s and s.preliminary and "~" or "") .. period
end
UI.slotName = slotName

function UI.createAnalytics(p)
    UI.analyticsDays, UI.marketView = 7, "gaps"
    -- As the model's Analytics: four figure tiles, then two cards side by side (the period's
    -- results; the profit chart), then the market lists in a card of their own.
    local head = 0
    if UI.theme and UI.theme.kpis then
        UI.analyticsKpis = UI.theme.kpis(p, {
            { "trending-up", L("Earned"), "green" },
            { "coins", L("On sale now"), "blue" },
            { "tag", L("Undercut auctions"), "red" },
            { "target", L("Deals expected"), "amber" },
        }, UI.KPI_HEIGHT)
        -- Span the inner 1110 px grid, including its fractional left edge.
        UI.analyticsKpis:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
        UI.analyticsKpis:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
        head = UI.KPI_HEIGHT + UI.PAGE_GAP
    end
    local LEFT_W, LABEL_W = 340, 84
    local cards = {}
    for i = 1, 2 do
        local card = CreateFrame("Frame", nil, p)
        card:SetHeight(196)
        UI.theme.panel(card, UI.theme.rgb.panel, UI.theme.rgb.hair)
        cards[i] = card
    end
    cards[1]:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -head)
    cards[1]:SetWidth(LEFT_W + 14)
    cards[2]:SetPoint("TOPLEFT", cards[1], "TOPRIGHT", UI.PAGE_GAP, 0)
    cards[2]:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -head)
    local top = CreateFrame("Frame", nil, p)
    top:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -head)
    top:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -head)
    top:SetHeight(196)
    top:SetFrameLevel((tonumber((cards[1]:GetFrameLevel())) or 1) + 2)
    -- Left: the headline (did I earn?), the plain-word lines, a rule, then the items that earned
    -- and lost most and what to do, each label with its text indented beside it. Right: the
    -- chart's title with the period buttons, the chart under them.
    UI.resultsHead = text(top, "GameFontNormal")
    UI.resultsHead:SetPoint("TOPLEFT", top, "TOPLEFT", 10, -8)
    UI.resultsHead:SetWidth(LEFT_W)
    UI.resultsHead:SetHeight(20)
    UI.resultsHead:SetJustifyH("LEFT")
    UI.resultsText = text(top, "GameFontHighlightSmall")
    UI.resultsText:SetPoint("TOPLEFT", UI.resultsHead, "BOTTOMLEFT", 0, -6)
    UI.resultsText:SetWidth(LEFT_W)
    UI.resultsText:SetHeight(36)
    UI.resultsText:SetJustifyH("LEFT")
    UI.resultsText:SetSpacing(3)
    local rule = top:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(UI.theme.rgb.line[1], UI.theme.rgb.line[2], UI.theme.rgb.line[3], 1)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", UI.resultsText, "BOTTOMLEFT", 0, -5)
    rule:SetWidth(LEFT_W)
    UI.resultsPairs = {}
    local above = rule
    -- The labels share one column; each text starts at the same x and wraps under itself, at most
    -- two lines (the block must not run into the tabs).
    for _, id in ipairs({ "best", "worst", "todo" }) do
        local label = text(top, "GameFontHighlightSmall")
        -- Under the rule, then under the text above (which starts LABEL_W + 4 further right).
        label:SetPoint("TOPLEFT", above, "BOTTOMLEFT", id == "best" and 0 or -(LABEL_W + 4), id == "best" and -5 or -3)
        label:SetWidth(LABEL_W)
        label:SetHeight(26)
        label:SetJustifyH("LEFT")
        local value = text(top, "GameFontHighlightSmall")
        value:SetPoint("TOPLEFT", label, "TOPRIGHT", 4, 0)
        value:SetPoint("RIGHT", top, "LEFT", 10 + LEFT_W, 0)
        value:SetJustifyH("LEFT")
        value:SetWordWrap(true)
        value:SetHeight(26)
        value:SetSpacing(2)
        if value.SetMaxLines then
            value:SetMaxLines(2)
        end
        UI.resultsPairs[id] = { label = label, value = value }
        above = value
    end
    -- KPI lines are fitted to LEFT_W (UI.fitText); the hidden probe measures them.
    UI.kpiWidth = LEFT_W
    UI.kpiLabelWidth = LABEL_W
    UI.kpiProbe = top:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    UI.kpiProbe:Hide()
    -- Profit per day: bars above (profit) or below (loss) a zero line placed so the bars use the
    -- whole height (UI.refreshAnalytics).
    local chart = CreateFrame("Frame", nil, top)
    chart:SetPoint("TOPLEFT", top, "TOPLEFT", 34 + LEFT_W, -50)
    chart:SetPoint("BOTTOMRIGHT", top, "BOTTOMRIGHT", -8, 22)
    UI.theme.editor(chart)
    -- How well Sure foretold the player's own posts (Analytics.calibration), under the chart.
    UI.calibrationText = text(top, "GameFontDisableSmall")
    UI.calibrationText:SetPoint("BOTTOMLEFT", top, "BOTTOMLEFT", 34 + LEFT_W, 6)
    UI.calibrationText:SetPoint("BOTTOMRIGHT", top, "BOTTOMRIGHT", -8, 6)
    UI.calibrationText:SetJustifyH("LEFT")
    UI.calibrationText:SetWordWrap(false)
    local zero = chart:CreateTexture(nil, "ARTWORK")
    zero:SetColorTexture(1, 1, 1, 0.25)
    zero:SetHeight(1)
    UI.chart, UI.bars, UI.chartZero = chart, {}, zero
    UI.chartTitle = text(top, "GameFontNormalSmall")
    -- Under the period buttons, the chart's whole width: beside them the room was so narrow that
    -- only ".." was left of the title.
    UI.chartTitle:SetPoint("TOPLEFT", top, "TOPLEFT", 34 + LEFT_W, -34)
    UI.chartTitle:SetPoint("RIGHT", top, "RIGHT", -8, 0)
    UI.chartTitle:SetJustifyH("LEFT")
    UI.chartTitle:SetWordWrap(false)
    -- The model's Overview has the cards of UI.buildOverview in place of the period's results and
    -- the profit chart; those stay built (and filled) but out of sight. The market lists are the
    -- model's By item page: their card stands at the top of that page.
    top:Hide()
    cards[1]:Hide()
    cards[2]:Hide()
    UI.buildOverview(p, head)
    local host = UI.pages and UI.pages.stats or p
    local market = CreateFrame("Frame", nil, host)
    market:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    market:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
    market:SetHeight(UI.MARKET_CARD)
    UI.marketPanel = market
    market:Hide()
    UI.theme.panel(market, UI.theme.rgb.panel, UI.theme.rgb.hair)
    local views = CreateFrame("Frame", nil, market)
    views:SetPoint("TOPLEFT", market, "TOPLEFT", 0, -6)
    views:SetPoint("TOPRIGHT", market, "TOPRIGHT", -4, -6)
    views:SetHeight(26)
    UI.viewButtons = {}
    UI.viewRow = views
    for _, v in ipairs(MARKET_VIEWS) do
        UI.viewButtons[v[1]] = button(views, v[2], 96, function()
            UI.marketView = v[1]
            UI.refresh()
        end)
        -- A list's name, not an action: never the violet of Buy ("Buy now" read as one).
        if UI.theme and UI.theme.variant then
            UI.theme.variant(UI.viewButtons[v[1]], "plain", true)
        end
    end
    views:SetScript("OnSizeChanged", UI.layoutViewButtons)
    UI.layoutViewButtons()
    local list = CreateFrame("Frame", nil, market)
    list:SetPoint("TOPLEFT", views, "BOTTOMLEFT", 2, -4)
    list:SetPoint("BOTTOMRIGHT", market, "BOTTOMRIGHT", -2, 2)
    UI.marketTable = table_(
        list,
        {
            { "Name" },
            -- Cheapest holds "sell: Wed evening" on the timing lists: the widest column.
            { "Usual price", 96 },
            { "Cheapest", 124 },
            { "Change", 64 },
            { "Sells/day", 72 },
        },
        7,
        function(row)
            if row.key then
                F.Deals.verify(row.key)
                F.Engine.notify("verify_first")
            end
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.marketText = text(market, "GameFontHighlightSmall")
    UI.marketText:SetPoint("TOPLEFT", market, "BOTTOMLEFT", 8, -4)
    UI.marketText:SetPoint("TOPRIGHT", market, "BOTTOMRIGHT", -8, -4)
    UI.marketText:SetWordWrap(false)
end

local function overviewCard(parent, caption)
    local card = CreateFrame("Frame", nil, parent)
    UI.theme.panel(card, UI.theme.rgb.panel, UI.theme.rgb.line)
    local lbl = card:CreateFontString(nil, "OVERLAY")
    lbl:SetFontObject(UI.theme.caption("ForeverFlipOverviewLabel", 9.1, UI.theme.rgb.dim) or "GameFontHighlightSmall")
    lbl:SetPoint("TOPLEFT", card, "TOPLEFT", 15.75, -13.1)
    lbl:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    lbl:SetJustifyH("LEFT")
    lbl:SetWordWrap(false)
    lbl:SetText(UI.theme.caps(caption))
    card.lbl = lbl
    return card
end

local function small(parent, size, colour, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    local tone = colour == UI.theme.rgb.dim and "Dim" or colour == UI.theme.rgb.muted and "Muted" or ""
    fs:SetFontObject(UI.theme.text("ForeverFlipOverview" .. size .. tone, size, colour))
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function overviewTarget(parent, explain, action)
    local target = CreateFrame("Button", nil, parent)
    local hover = UI.theme.rect(target, "ARTWORK", 0, UI.theme.rgb.word, 0.1)
    hover:SetAllPoints()
    hover:Hide()
    target:SetScript("OnEnter", function(self)
        hover:Show()
        if GameTooltip then
            local title, note = explain()
            if title then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(title, 1, 0.82, 0, 1, true)
                if note then
                    GameTooltip:AddLine(note, 1, 1, 1, true)
                end
                UI.tipShow(GameTooltip)
            end
        end
    end)
    local function leave()
        if hover:IsShown() then
            hover:Hide()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end
    end
    target:SetScript("OnLeave", leave)
    target:SetScript("OnHide", leave)
    target:SetScript("OnClick", function()
        leave()
        action()
    end)
    return target
end

local function openResults()
    UI.clearMeasures()
    UI.marketView, UI.showTrades = "results", true
    UI.marketTable.sortIndex, UI.marketTable.offset = nil, 0
    UI.setMarketPanel(true)
    UI.show("stats")
end

local function overviewLinks(o)
    local pages = {
        openResults,
        function()
            UI.show("auctions")
        end,
        function()
            UI.show("undercuts")
        end,
        function()
            UI.show("deals:all")
        end,
    }
    local captions = { "By item", "My auctions", "Undercuts", "All deals" }
    for i, tile in ipairs(UI.analyticsKpis.tiles) do
        local destination = captions[i]
        tile.target = overviewTarget(tile, function()
            return L(destination),
                (rawget(tile, "note") or tile.sub:GetText() or "") .. "\n" .. (tile.value:GetText() or "")
        end, pages[i])
        tile.target:SetAllPoints()
    end
    local routes = { "journal:all", "auctions", "undercuts", "sell:sale" }
    local labels = { "Journal and profit", "My auctions", "Undercuts", "For sale" }
    for i, key in ipairs(o.goldKeys) do
        local page, dest = routes[i], labels[i]
        local function detail()
            return key.label .. "    " .. U.money(key.amount or 0),
                string.format(L("%.1f%% of the total • %s"), key.percent or 0, L(dest))
        end
        local function open()
            UI.show(page)
        end
        key.target = overviewTarget(o.gold, detail, open)
        key.target:SetPoint("TOPLEFT", key.square, "TOPLEFT", -3, 5)
        key.target:SetPoint("BOTTOMRIGHT", key.text, "BOTTOMRIGHT", 3, -4)
        key.segment = overviewTarget(o.gold, detail, open)
        key.segment:SetAllPoints(o.goldParts[i])
    end
end

local function overviewMoney(fs, v, room)
    local label = U.noteMoney(v)
    if UI.textWidth(fs, label) > room then
        label = UI.compactMoney(v, 2)
        if UI.textWidth(fs, label) > room then
            label = UI.compactMoney(v, 3)
        end
    end
    return label
end

local function hourSummary(hour, count)
    return string.format(L("%02d:00–%02d:59 • %d sold"), hour, hour, count)
end

function UI.buildOverview(p, head)
    if not UI.theme then
        return
    end
    local rgb = UI.theme.rgb
    local gap = UI.PAGE_GAP or 10
    local o = { counts = {} }
    UI.overview = o
    local gold = overviewCard(p, L("Where your gold is"))
    o.gold = gold
    local anchor
    UI.periodButtons = {}
    for _, period in ipairs({ { 30, "30 days" }, { 7, "7 days" }, { 1, "Today" } }) do
        local n = period[1]
        local b = button(gold, period[2], 70, function()
            UI.clearMeasures()
            UI.analyticsDays = n
            o.hour = nil
            UI.refresh()
        end)
        UI.periodButtons[n] = b
        b:SetHeight(25)
        if anchor then
            b:SetPoint("RIGHT", anchor, "LEFT", -5, 0)
        else
            b:SetPoint("TOPRIGHT", gold, "TOPRIGHT", -12, -6)
        end
        anchor = b
    end
    UI.analyticsScope = UI.characterButton(gold)
    UI.analyticsScope:SetHeight(25)
    UI.analyticsScope:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
    gold.lbl:SetPoint("RIGHT", UI.analyticsScope, "LEFT", -8, 0)
    gold:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -head)
    gold:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -head)
    -- The allocation bar is 18 CSS pixels high, 45 below the card top.
    gold:SetHeight(89)
    local track = UI.theme.rect(gold, "ARTWORK", 0, rgb.line, 0)
    track:SetHeight(14.75)
    track:SetPoint("TOPLEFT", gold, "TOPLEFT", 16, -36.88)
    track:SetPoint("TOPRIGHT", gold, "TOPRIGHT", -16, -36.88)
    o.goldTrack, o.goldParts, o.goldKeys = track, {}, {}
    local GOLD = {
        { "Gold", rgb.amber },
        { "On the auction house", rgb.blue },
        { "Undercut auctions", rgb.red },
        { "In bags, for sale", rgb.green },
    }
    for i, part in ipairs(GOLD) do
        -- The atlas includes the filtered edges above and below each fill.
        local seg = gold:CreateTexture(nil, "ARTWORK", nil, 1)
        seg:SetTexture(UI.theme.PATH .. "allocation")
        local u = (i - 1) * 8
        seg:SetTexCoord((u + 2) / 256, (u + 6) / 256, 2 / 256, 22 / 256)
        seg:SetHeight(20)
        o.goldParts[i] = seg
        local sq = UI.theme.rect(gold, "ARTWORK", 1, part[2])
        sq:SetSize(8, 8)
        local key = small(gold, 11, rgb.muted)
        key:SetPoint("LEFT", sq, "RIGHT", 6, 0)
        o.goldKeys[i] = { label = L(part[1]), text = key, square = sq }
    end
    -- Earned by item and when things sell, side by side.
    overviewLinks(o)
    local midTop = head + 89 + gap
    local earned = overviewCard(p, L("Earned by item"))
    earned:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -midTop)
    earned:SetPoint("RIGHT", p, "CENTER", -gap / 2, 0)
    local middleHeight = 181
    earned:SetHeight(middleHeight)
    o.items, o.earnedCard = {}, earned
    o.allItems = button(earned, "By item", 112, openResults)
    o.allItems:SetPoint("TOPRIGHT", earned, "TOPRIGHT", -12, -6)
    o.allItems:SetHeight(23)
    earned.lbl:SetPoint("RIGHT", o.allItems, "LEFT", -8, 0)
    for i = 1, 6 do
        -- .hrow: the name 115 wide, the bar 156 by 8 after 8, the money after 8, the return at the
        -- right; a row every 23 from 36.
        local y = -37.1 - (i - 1) * 23.13
        local name = small(earned, 11, rgb.white)
        name:SetPoint("TOPLEFT", earned, "TOPLEFT", 16, y)
        name:SetWidth(115)
        -- Each 10 px track has a fractional vertical phase in the design
        -- grid. Stretch the ramp only in the direction of the live value.
        local u, v = 128 * ((i - 1) % 2), 24 + 16 * math.floor((i - 1) / 2)
        local designTop = math.floor(442.40625 + 28.21875 * (i - 1) + 0.5)
        local top = math.floor(designTop * 787 / 960 + 0.5) - 3
        local cardTop = math.floor(394.109375 * 787 / 960 + 0.5)
        local bar = earned:CreateTexture(nil, "ARTWORK")
        bar:SetTexture(UI.theme.PATH .. "allocation")
        bar:SetTexCoord((u + 122) / 256, (u + 126) / 256, v / 256, (v + 15) / 256)
        bar:SetSize(156.52, 15)
        bar:SetPoint("TOPLEFT", earned, "TOPLEFT", 138.8, cardTop - top)
        local fill = earned:CreateTexture(nil, "ARTWORK", nil, 1)
        fill:SetTexture(UI.theme.PATH .. "allocation")
        fill:SetTexCoord((u + 2) / 256, (u + 118) / 256, v / 256, (v + 15) / 256)
        fill:SetHeight(15)
        fill:SetPoint("LEFT", bar, "LEFT", 0, 0)
        local value = small(earned, 11, rgb.white)
        value:SetPoint("LEFT", name, "RIGHT", 172.52, 0)
        value:SetWidth(79)
        local roi = small(earned, 9, rgb.dim, "RIGHT")
        roi:SetPoint("RIGHT", name, "RIGHT", 303.82, 0)
        roi:SetWidth(44)
        local row = { name = name, bar = bar, fill = fill, value = value, roi = roi }
        o.items[i] = row
        row.target = overviewTarget(earned, function()
            local item = row.item
            if item then
                return name:GetText(),
                    string.format(
                        L("Sold %d • Profit %s • Revenue %s"),
                        item.sales,
                        U.money(item.profit),
                        U.money(item.earned)
                    ) .. "\n" .. L("Click to open price history.")
            end
        end, function()
            if row.item and row.item.key then
                UI.showHistory(row.item.key)
            end
        end)
        row.target:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.target:SetPoint("TOPLEFT", earned, "TOPLEFT", 9, -32 - (i - 1) * 23)
        row.target:SetPoint("TOPRIGHT", earned, "TOPRIGHT", -9, -32 - (i - 1) * 23)
        row.target:SetHeight(23)
    end
    o.itemsEmpty = small(earned, 11, rgb.muted, "CENTER")
    o.itemsEmpty:SetPoint("CENTER", earned, "CENTER", 0, -8)
    o.itemsEmpty:SetText(L("Nothing sold in this period yet."))
    local hours = overviewCard(p, L("When things sell"))
    hours:SetPoint("TOPLEFT", p, "TOP", gap / 2, -midTop)
    hours:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -midTop)
    hours:SetHeight(middleHeight)
    o.hourReadout = small(hours, 11, rgb.white, "RIGHT")
    o.hourReadout:SetPoint("TOPRIGHT", hours, "TOPRIGHT", -16, -12)
    hours.lbl:SetPoint("RIGHT", o.hourReadout, "LEFT", -8, 0)
    o.hourNote = small(hours, 10.5, rgb.muted)
    o.hourNote:SetPoint("BOTTOMLEFT", hours, "BOTTOMLEFT", 16, 11)
    o.resetHour = button(hours, "All hours", 96, function()
        o.hour = nil
        UI.refresh()
    end)
    o.resetHour:SetHeight(23)
    o.resetHour:SetPoint("BOTTOMRIGHT", hours, "BOTTOMRIGHT", -12, 6)
    o.hoursCard = hours
    local plot = CreateFrame("Frame", nil, hours)
    plot:SetPoint("TOPLEFT", hours, "TOPLEFT", 16, -36)
    plot:SetPoint("BOTTOMRIGHT", hours, "BOTTOMRIGHT", -16, 52)
    o.plot, o.hourBars, o.hours = plot, {}, {}
    for h = 0, 23 do
        o.hourBars[h] = UI.theme.rect(plot, "ARTWORK", 0, rgb.word, 0.6)
        local target = overviewTarget(plot, function()
            return hourSummary(h, o.counts[h] or 0), L("Select an hour to filter items sold at auction.")
        end, function()
            if o.hour == h then
                o.hour = nil
            else
                o.hour = h
            end
            UI.refresh()
        end)
        target.marker = UI.theme.rect(target, "BACKGROUND", 0, rgb.blue, 0.20)
        target.marker:SetAllPoints()
        o.hours[h] = target
    end
    o.hourTicks = {}
    for i, h in ipairs({ 0, 6, 12, 18 }) do
        local t = small(hours, 9, rgb.dim, "CENTER")
        t:SetText(tostring(h))
        o.hourTicks[i] = { text = t, hour = h }
    end
    o.hoursEmpty = small(hours, 11, rgb.muted, "CENTER")
    o.hoursEmpty:SetPoint("CENTER", hours, "CENTER", 0, -8)
    o.hoursEmpty:SetText(L("No sales in this period yet."))
    -- Profit of each strategy, down to the bottom of the page.
    local strat = overviewCard(p, L("Profit by strategy"))
    strat:SetPoint("TOPLEFT", earned, "BOTTOMLEFT", 0, -gap)
    strat:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    strat:SetHeight(186)
    o.strategyCard, o.strategies = strat, {}
    o.zero = UI.theme.rect(strat, "ARTWORK", 0, rgb.line)
    o.zero:SetHeight(1)
    o.projections = button(strat, "Current deals", 127, function()
        o.purchased = false
        UI.refresh()
    end)
    o.realized = button(strat, "Purchased lots", 127, function()
        o.purchased = true
        UI.refresh()
    end)
    o.realized:SetPoint("TOPRIGHT", strat, "TOPRIGHT", -12, -6)
    o.projections:SetPoint("RIGHT", o.realized, "LEFT", -6, 0)
    for _, control in ipairs({ o.realized, o.projections }) do
        control:SetHeight(24)
    end
    strat.lbl:SetPoint("RIGHT", o.projections, "LEFT", -8, 0)
    UI.tip(
        o.projections,
        "Current deals",
        "Each strategy includes its own opportunities. The same item can appear in more than one strategy."
    )
    UI.tip(
        o.realized,
        "Purchased lots",
        "Profit after costs and lost deposits on lots bought during the selected period."
    )
    for i, st in ipairs(F.STRATEGIES or {}) do
        local bar = strat:CreateTexture(nil, "ARTWORK")
        bar:SetTexture(UI.theme.PATH .. "allocation")
        local value = small(strat, 11, rgb.white, "CENTER")
        local label = small(strat, 11, rgb.muted, "CENTER")
        label:SetText(L(st.label))
        local col = { id = st.id, bar = bar, value = value, label = label }
        o.strategies[i] = col
        col.target = overviewTarget(strat, function()
            if col.id == "level" and not o.purchased then
                return L(st.label), L("Open your levelling plan to review training costs.")
            end
            local caption = label:GetText() .. "    " .. U.money(col.profit or 0)
            if o.purchased then
                return caption, string.format(L("Sold %d of %d • Open the journal"), col.sold or 0, col.qty or 0)
            end
            return caption, string.format(L("Current offers • %d. Click to open this strategy."), col.count or 0)
        end, function()
            UI.show(o.purchased and "journal:" .. st.id or st.page)
        end)
    end
    -- The bars are measured from the cards' widths: drawn again once the cards have their size.
    o.cards = { gold, earned, hours, strat }
    for _, card in ipairs(o.cards) do
        card:SetScript("OnSizeChanged", function()
            if o.last then
                UI.refreshOverview(o.last[1], o.last[2])
            end
        end)
    end
    o.calibration = small(p, 10, rgb.dim, "CENTER")
    o.calibration:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 4, 4)
    o.calibration:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -4, 4)
end

-- Value only sellable units actually in the bags. The journal's held cost
-- also covers posted units, which the allocation bar counts separately.
local function bagValue()
    local positions = F.Engine.char().positions
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local vendor, sum = F.db.toVendor or {}, 0
    for _, item in ipairs(F.AH.bagItems()) do
        local key = item.key
        if not F.Trade.hidden(key) then
            local pos, h = positions[key], history[key]
            local price = pos and pos.exit
            if not price and vendor[key] then
                price = F.AH.vendorPrice(item.id, true)
            end
            price = price or F.Trade.freshCheapest(key) or h and h.scan and h.scan.low
            if U.finite(price) and price > 0 then
                sum = sum + price * (item.count or 1)
            end
        end
    end
    return sum
end

local function strategyTotals(days, purchased)
    local byId = {}
    if purchased then
        for _, row in ipairs(F.Analytics.strategies(days, nil, UI.characterScope)) do
            byId[row.id] = row
        end
        return byId
    end
    local function add(id, profit)
        if id and U.finite(profit) and profit > 0 then
            local row = byId[id] or { profit = 0, count = 0 }
            row.profit = row.profit + profit
            row.count = row.count + 1
            byId[id] = row
        end
    end
    for _, offer in ipairs(F.Deals.list or {}) do
        for deal in F.Deals.eachRoute(offer) do
            if not deal.review then
                add(F.Deals.routeOf(deal), deal.profit)
            end
        end
    end
    for _, candidate in ipairs(F.Bids.current()) do
        local offer = F.Bids.offer(candidate.key)
        add("bid", offer and offer.profit or candidate.profit)
    end
    if F.Scan.last then
        for _, recipe in ipairs(F.Crafting.profits()) do
            if recipe.learned ~= false and not recipe.missing then
                add("craft", recipe.profit)
            end
        end
    end
    for _, row in ipairs(UI.transferOffers()) do
        add("transfer", row.profit)
    end
    return byId
end

local function overviewPortfolio()
    local listed, onSale, undercut, waiting = 0, 0, 0, 0
    for _, a in ipairs(F.Trade.owned or {}) do
        if not a.sold then
            local amount = a.total or (a.price or 0) * (a.qty or 1)
            listed, onSale = listed + 1, onSale + amount
            if a.undercut or F.Trade.ownedStatus(a) == "undercut" then
                undercut, waiting = undercut + 1, waiting + amount
            end
        end
    end
    return { listed = listed, onSale = onSale, undercut = undercut, waiting = waiting }
end

function UI.refreshOverview(r, days, portfolio)
    local o = UI.overview
    if not o then
        return
    end
    o.last = { r, days }
    UI.analyticsScope:SetText(UI.scopeLabel())
    o.gold.lbl:SetText(
        UI.theme.caps(L(UI.characterScope and "Live auctions and gold on this character" or "Where your gold is"))
    )
    for _, card in ipairs(o.cards) do
        UI.theme.cardRules(card, card)
    end
    local rgb = UI.theme.rgb
    -- Where the money is: in the purse, on sale (not undercut), undercut, in the bags for sale.
    local purse = GetMoney and GetMoney() or 0
    portfolio = portfolio or overviewPortfolio()
    local values = { purse, portfolio.onSale - portfolio.waiting, portfolio.waiting, bagValue() }
    local total = values[1] + values[2] + values[3] + values[4]
    -- The parts 2 px apart, as the model's .stackbar.
    local parts = 0
    for i = 1, 4 do
        parts = parts + (values[i] > 0 and 1 or 0)
    end
    local gap = 2 * 1180 / 1440
    local x = 0
    local legendRoom = (o.gold:GetWidth() or 0) - 32
    if legendRoom < 400 then
        legendRoom = 878
    end
    local width = math.max(0, legendRoom - gap * math.max(0, parts - 1))
    for i, seg in ipairs(o.goldParts) do
        local w = total > 0 and width * values[i] / total or 0
        seg:ClearAllPoints()
        seg:SetPoint("TOPLEFT", o.goldTrack, "TOPLEFT", x, 2.88)
        seg:SetWidth(math.max(1, w))
        seg:SetShown(w >= 1)
        x = x + w + (values[i] > 0 and gap or 0)
        local key = o.goldKeys[i]
        key.amount, key.percent = values[i], total > 0 and 100 * values[i] / total or 0
        key.segment:SetShown(w >= 1)
        local slot = legendRoom / 4
        local room = slot - 26
        local label = key.label .. "  "
        local amount = overviewMoney(key.text, values[i], room - UI.textWidth(key.text, label))
        local line = label .. UI.C.white .. amount .. "|r"
        if UI.textWidth(key.text, line) > room then
            local short = { "Gold", "My auctions", "Undercuts", "For sale" }
            line = L(short[i]) .. "  " .. UI.C.white .. amount .. "|r"
        end
        key.text:SetText(line)
        -- Square, its 6 px gap, then the text: the width this key takes in the legend.
        key.width = 14 + (UI.textWidth(key.text, line) or room)
    end
    -- Equal gaps between the four keys across the bar's width, because fixed quarters left a wide
    -- hole after Gold and none after the long On the auction house line.
    local used = 0
    for _, key in ipairs(o.goldKeys) do
        used = used + key.width
    end
    local spacing = math.max(16, (legendRoom - used) / math.max(1, #o.goldKeys - 1))
    local cursor = 0
    for _, key in ipairs(o.goldKeys) do
        key.square:ClearAllPoints()
        key.square:SetPoint("TOPLEFT", o.goldTrack, "TOPLEFT", math.floor(cursor + 0.5), -27.1)
        cursor = cursor + key.width + spacing
    end
    local items = {}
    for _, item in ipairs(r.selectedItems or r.items or {}) do
        if item.sales > 0 then
            items[#items + 1] = item
            if #items == #o.items then
                break
            end
        end
    end
    local hour = r.selectedHour
    o.earnedCard.lbl:SetText(
        UI.theme.caps(hour and string.format(L("Sold at %02d:00–%02d:59"), hour, hour) or L("Earned by item"))
    )
    local top = 1
    for _, item in ipairs(items) do
        top = math.max(top, math.abs(item.profit))
    end
    for i, row in ipairs(o.items) do
        local item = items[i]
        row.item = item
        for _, k in ipairs({ "name", "bar", "fill", "value", "roi", "target" }) do
            row[k]:SetShown(item ~= nil)
        end
        if item then
            local name = nameOf(item.key, nil, item.name)
            row.name:SetText(U.linkName(name) or name or item.key)
            local w = (row.bar:GetWidth() or 0) * math.abs(item.profit) / top
            row.fill:SetWidth(math.max(1, w))
            row.fill:SetShown(item.profit ~= 0)
            local colour = item.profit < 0 and rgb.red or rgb.white
            row.fill:SetVertexColor(colour[1], colour[2], colour[3])
            row.value:SetTextColor(colour[1], colour[2], colour[3])
            row.value:SetText(overviewMoney(row.value, item.profit, 78))
            local roi = item.roi and string.format("%+.0f%%", item.roi * 100) or ""
            row.roi:SetText(UI.textWidth(row.roi, roi) <= 44 and roi or "")
        end
    end
    o.itemsEmpty:SetText(L(hour and "No items sold in this hour." or "Nothing sold in this period yet."))
    o.itemsEmpty:SetShown(#items == 0)
    local counts, best, most, sold = r.saleHours or {}, nil, 0, 0
    o.counts = counts
    for h = 0, 23 do
        local n = counts[h] or 0
        sold = sold + n
        if n > most then
            best, most = h, n
        end
    end
    o.hourReadout:SetText(
        hour and hourSummary(hour, counts[hour] or 0)
            or best and string.format(L("Best hour • %02d:00  ·  %d sold"), best, most)
            or ""
    )
    o.hourNote:SetPoint("RIGHT", o.hoursCard, "RIGHT", hour and -116 or -16, 0)
    o.hourNote:SetText(
        hour and string.format(L("All hours • %d sold"), sold)
            or best and L("Choose a bar to see items sold in that hour.")
            or ""
    )
    o.resetHour:SetShown(hour ~= nil)
    local pw, ph = o.plot:GetWidth() or 0, o.plot:GetHeight() or 0
    local hourGap = 3 * 1180 / 1440
    local slot = (pw + hourGap) / 24
    for h = 0, 23 do
        local bar = o.hourBars[h]
        local n = counts[h] or 0
        bar:ClearAllPoints()
        local share = most > 0 and n / most or 0
        bar:SetSize(math.max(1, slot - hourGap), math.max(2, ph * share))
        bar:SetPoint("BOTTOMLEFT", o.plot, "BOTTOMLEFT", h * slot, 0)
        local target = o.hours[h]
        target:SetPoint("TOPLEFT", o.plot, "TOPLEFT", h * slot - hourGap / 2, 0)
        target:SetSize(math.max(1, slot), math.max(1, ph))
        target:SetShown(most > 0)
        target.marker:SetShown(h == hour)
        local c = h == best and rgb.green or rgb.word
        bar:SetColorTexture(c[1], c[2], c[3], h == best and 1 or 0.35 + share * 0.6)
        bar:SetShown(most > 0)
    end
    for _, tick in ipairs(o.hourTicks) do
        tick.text:SetShown(most > 0)
        tick.text:ClearAllPoints()
        tick.text:SetPoint("TOP", o.plot, "BOTTOMLEFT", tick.hour * slot + (slot - hourGap) / 2, -4.1)
    end
    o.hoursEmpty:SetShown(most == 0)
    o.realized:SetEnabled(not o.purchased)
    o.projections:SetEnabled(o.purchased == true)
    local byId = strategyTotals(days, o.purchased)
    local card = o.strategyCard
    local left, right = card:GetLeft(), card:GetRight()
    local cw = left and right and right - left or card:GetWidth() or 0
    local ch = card:GetHeight() or 0
    local n = #o.strategies
    -- 19 px card inset, 24 px plot padding and a 22 px inter-column gap.
    local inset = (19 + 24 - 11) * 1180 / 1440
    local each = n > 0 and math.max(0, (cw > 0 and cw or 910) - 2 * inset) / n or 0
    local room = math.max(10, ch - 100)
    local high, low = 0, 0
    for _, col in ipairs(o.strategies) do
        local entry = byId[col.id] or {}
        col.profit, col.count = entry.profit or 0, entry.count or 0
        col.sold, col.qty = entry.sold or 0, entry.qty or 0
        high, low = math.max(high, col.profit), math.min(low, col.profit)
    end
    local span = math.max(1, high - low)
    local baseline = 35 - room * low / span
    o.zero:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", inset, baseline)
    o.zero:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -inset, baseline)
    o.zero:SetShown(low < 0)
    for i, col in ipairs(o.strategies) do
        local profit = col.profit
        local cx = inset + (i - 0.5) * each
        local fullWidth = 70 * 1180 / 1440
        local bw = math.max(8, math.min(fullWidth, each - 18))
        local bh = math.max(2, room * math.abs(profit) / span)
        -- The atlas includes three units of feathering at each end. Keep
        -- the bottom of the colour ramp fixed while scaling its height.
        local u, v, height, fringe
        if bh == 2 then
            u, v = 64 * (1 + (i - 1) % 3), 8 * math.floor((i - 1) / 3)
            height, fringe = 8, 3
        else
            u, v = 64 * ((i - 1) % 4), 72 + 92 * math.floor((i - 1) / 4)
            height, fringe = 92, 3 * bh / 86
        end
        col.bar:ClearAllPoints()
        col.bar:SetTexCoord(u / 256, (u + 64) / 256, v / 256, (v + height) / 256)
        col.bar:SetSize(64 * bw / fullWidth, bh + 2 * fringe)
        local colour = profit < 0 and rgb.red or rgb.white
        col.bar:SetVertexColor(colour[1], colour[2], colour[3])
        col.bar:SetPoint("BOTTOM", card, "BOTTOMLEFT", cx, baseline - (profit < 0 and bh or 0) - fringe)
        col.value:ClearAllPoints()
        col.value:SetPoint("BOTTOM", card, "BOTTOMLEFT", cx, baseline + (profit < 0 and 0 or bh) + 6)
        col.value:SetWidth(math.max(1, each - 4))
        col.value:SetTextColor(colour[1], colour[2], colour[3])
        col.value:SetText(col.id == "level" and not o.purchased and "—" or overviewMoney(col.value, profit, each - 6))
        col.target:SetPoint("BOTTOM", card, "BOTTOMLEFT", cx, 5)
        col.target:SetSize(math.max(1, each - 2), math.max(1, ch - 40))
        col.label:ClearAllPoints()
        col.label:SetPoint("TOP", card, "BOTTOMLEFT", cx, 35 - 6.56)
        col.label:SetWidth(math.max(1, each - 4))
    end
    o.calibration:SetText(UI.calibrationText and UI.calibrationText:GetText() or "")
end

-- KPI text that fits its block
-- `shown` gold in U.money's own look (its colour and letter, or the coin picture), no silver.
local function goldOnly(shown)
    local token = U.money(10000):match("^(%S+)") or "1g"
    local color, rest = token:match("^(|c%x%x%x%x%x%x%x%x)(.*)$")
    if color then
        return color .. rest:gsub("^1", shown, 1)
    end
    return (token:gsub("^1", shown, 1))
end

-- A sum shorter at each level, always with its coin: 1 as U.money (1234g 56s), 2 gold only
-- (1234g), 3 thousands (1.2kg) and millions (3.4Mg) once that is shorter.
function UI.compactMoney(copper, level)
    if not U.finite(copper) then
        return "?"
    end
    level = level or 1
    local sign, abs = copper < 0 and "-" or "", math.abs(copper)
    if level <= 1 or abs < 10000 then
        return U.money(copper)
    end
    local gold = math.floor(abs / 10000)
    if level == 2 or gold < 1000 then
        return sign .. goldOnly(tostring(gold))
    end
    local n, unit = gold / 1000, "k"
    if gold >= 1000000 then
        n, unit = gold / 1000000, "M"
    end
    local shown = n >= 100 and tostring(math.floor(n)) or string.format("%.1f", math.floor(n * 10) / 10)
    shown = shown:gsub("%.0$", "")
    return sign .. goldOnly(shown .. unit)
end

-- How wide `line` is drawn in `fs`'s font. The client measures it (GetUnboundedStringWidth on a
-- probe font string of ours); without that answer it is estimated from the letters.
function UI.textWidth(fs, line)
    local probe = UI.kpiProbe
    if probe and fs.GetFont and probe.SetFont then
        local font, size, flags = fs:GetFont()
        if font and size then
            probe:SetFont(font, size, flags)
        end
    end
    if probe and probe.GetUnboundedStringWidth then
        probe:SetText(line)
        local w = probe:GetUnboundedStringWidth()
        if type(w) == "number" and w > 0 then
            return w
        end
    end
    local size = 12
    if fs.GetFont then
        local _, s = fs:GetFont()
        size = tonumber(s) or size
    end
    local plain = tostring(line):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local icons = 0
    plain = plain:gsub("|T.-|t", function()
        icons = icons + 1
        return ""
    end)
    local letters = #plain:gsub("[\128-\191]", "")
    return letters * size * 0.5 + icons * size
end

-- Sets `fs` to the lines `build(level)` gives, each at the first level that fits `width` (times
-- `rows` for text allowed to wrap). When even the shortest is too wide, the font goes down a
-- point at a time to 8, unless `sameSize` keeps the font (lines that sit beside others of the same
-- size, cut at their last row instead). Returns the levels used, for a test.
local baseFonts = setmetatable({}, { __mode = "k" })
function UI.fitText(fs, build, width, rows, levels, sameSize)
    levels, rows = levels or 3, rows or 1
    if fs.GetFont and not baseFonts[fs] then
        local font, size, flags = fs:GetFont()
        if font and size then
            baseFonts[fs] = { font, size, flags }
        end
    end
    local base = baseFonts[fs]
    if base then
        fs:SetFont(base[1], base[2], base[3])
    end
    local built = {}
    for level = 1, levels do
        built[level] = build(level)
    end
    local out, used, tooWide = {}, {}, false
    for i = 1, #built[1] do
        local chosen
        for level = 1, levels do
            if UI.textWidth(fs, built[level][i]) <= width * rows then
                chosen = level
                break
            end
        end
        if not chosen then
            chosen, tooWide = levels, true
        end
        out[i], used[i] = built[chosen][i], chosen
    end
    fs.fitSize = base and base[2]
    if tooWide and base and not sameSize then
        local size = base[2]
        while size > 8 do
            size = size - 1
            fs:SetFont(base[1], size, base[3])
            fs.fitSize = size
            local fits = true
            for i = 1, #out do
                fits = fits and UI.textWidth(fs, out[i]) <= width * rows
            end
            if fits then
                break
            end
        end
    end
    fs:SetText(table.concat(out, "\n"))
    fs.fitLevels = used
    return used
end

local function percent(x)
    if not x then
        return "-"
    end
    local v = x * 100
    v = v >= 0 and math.floor(v + 0.5) or -math.floor(-v + 0.5)
    return string.format("%+d%%", v)
end

-- The four tiles over the page: what the period earned, what is listed now, how many of those
-- are undercut, and what the deals found are expected to bring (weighted by Sure).
function UI.analyticsTiles(r, portfolio)
    local row = UI.analyticsKpis
    if not row then
        return
    end
    row.place()
    local rgb, tiles = UI.theme.rgb, row.tiles
    portfolio = portfolio or overviewPortfolio()
    local onSale, listed = portfolio.onSale, portfolio.listed
    local under, waiting = portfolio.undercut, portfolio.waiting
    local totals = UI.dealTotals(F.Deals.list or {}, F.Engine.clock())
    local tile = tiles[1]
    local cut = math.floor((F.Market.CUT or 0.05) * 100 + 0.5)
    local spent = r.spent or 0
    local room = math.max(80, (tile:GetWidth() or 220) - UI.theme.metrics.tile.text - 9)
    tile.note = UI.characterScope and string.format(L("Spent %s across houses"), U.noteMoney(spent))
        or string.format(L("after the %d%% cut, on %s spent"), cut, U.noteMoney(spent))
    local note = tile.note
    if UI.textWidth(tile.sub, note) > room then
        local function caption(amount)
            return UI.characterScope and string.format(L("Spent %s"), amount)
                or string.format(L("%d%% cut • %s spent"), cut, amount)
        end
        note = caption(overviewMoney(tile.sub, spent, room - UI.textWidth(tile.sub, caption(""))))
    end
    tile:set(U.tileMoney(r.profit), r.profit < 0 and rgb.red or nil, note)
    tiles[2]:set(listed > 0 and U.tileMoney(onSale) or "-", nil, string.format(L("%d auctions"), listed))
    tiles[3]:set(
        tostring(under),
        nil,
        under == 0 and (listed == 0 and L("No active auctions") or L("No cheaper listings"))
            or string.format(L("Listed for %s"), U.noteMoney(waiting))
    )
    -- Match Deals. The tooltip keeps the losing candidates separate.
    local ev = math.floor(totals.positiveExpected + 0.5)
    tiles[4].note = UI.expectedNote(totals)
    tiles[4]:set(totals.known > 0 and U.tileMoney(ev) or "-", nil, UI.expectedCaption(totals, "weighted by Sure"))
end

local function bindMarketItem(row, key)
    local item = U.parseKey(key)
    UI.bindRowItem(row, key)
    row.icon:SetTexture(item and icon(item.id) or 134400)
    row.name:SetText(nameOf(key))
end

function UI.refreshAnalytics()
    local days = UI.analyticsDays or 7
    for n, b in pairs(UI.periodButtons) do
        b:SetEnabled(n ~= days)
    end
    local r = F.Analytics.results(days, nil, UI.characterScope, UI.overview.hour)
    local portfolio = overviewPortfolio()
    local W = UI.kpiWidth or 400
    UI.analyticsTiles(r, portfolio)
    if UI.calibrationText then
        local cal, n = F.Analytics.calibration(nil, UI.characterScope)
        UI.calibrationText:SetText(
            cal
                    and string.format(
                        L("Sure check: %d%% of %d posts sold within 2 days, Sure predicted %d%%"),
                        UI.pct(cal.observed),
                        cal.n,
                        UI.pct(cal.predicted)
                    )
                or string.format(L("Sure check: not enough posts yet (%d of %d)"), n or 0, F.Analytics.CALIBRATION_MIN)
        )
    end
    UI.refreshOverview(r, days, portfolio)
    -- The headline: what the period earned, in green or red.
    UI.fitText(UI.resultsHead, function(level)
        local function M(c)
            return UI.compactMoney(c, level)
        end
        local result = r.profit >= 0 and (UI.C.good .. L("Earned") .. " " .. M(r.profit) .. "|r")
            or (UI.C.bad .. L("Lost") .. " " .. M(-r.profit) .. "|r")
        if days == 1 then
            return { string.format(L("%s today"), result) }
        end
        return {
            string.format(L("%s in %d days (%s a day)"), result, days, M(math.floor(math.abs(r.perDay)))),
        }
    end, W)
    local realm = F.Analytics.realm(days)
    UI.fitText(UI.resultsText, function(level)
        local function M(c)
            return UI.compactMoney(c, level)
        end
        local lines = {
            string.format(L("Spent on purchases: %s (%d buys)"), M(r.spent), r.buys),
            string.format(
                L("Sold: %d times, %s of them with a profit"),
                r.sales,
                r.hitRate and UI.pctText(r.hitRate) or "-"
            ),
        }
        if r.roi then
            lines[#lines + 1] =
                string.format(L("Each 1g you spent brought back %s profit"), M(math.floor(r.roi * 10000 + 0.5)))
        end
        lines[#lines + 1] = string.format(
            L("Still to sell: %s at what it cost%s"),
            M(r.held),
            r.avgDays and string.format(L(", items sell in about %s"), UI.duration(r.avgDays * 86400)) or ""
        )
        if realm.chars > 1 then
            lines[#lines + 1] = string.format(
                L("All %d characters: %s gold (%s in the period)"),
                realm.chars,
                M(realm.gold),
                (realm.gold >= realm.before and "+" or "-") .. M(math.abs(realm.gold - realm.before))
            )
        end
        return lines
    end, W)
    local function names(list, level)
        local out = {}
        for _, item in ipairs(list) do
            out[#out + 1] = (U.linkName(nameOf(item.key, nil, item.name)) or nameOf(item.key, nil, item.name))
                .. " "
                .. UI.compactMoney(math.abs(item.profit), level)
        end
        return table.concat(out, ", ")
    end
    -- What to do now: the one thing that matters most.
    local function tip(level)
        if r.stale > 0 then
            -- The narrow column takes the long hint only while the sum is short.
            local hint = level < 3
                    and L("%s of stock unsold for 3+ days: repost it (Selling, Undercuts) or sell to a merchant.")
                or L("%s of stock unsold for 3+ days: repost it or sell to a merchant.")
            return string.format(hint, UI.compactMoney(r.stale, level))
        elseif r.sales == 0 and r.buys == 0 then
            return L("Open Deals > green Sure > Check price > Buy.")
        elseif r.profit < 0 then
            return L("You are losing money: buy only deals with a green Sure, and skip the red ones.")
        end
        return L("All good: keep buying deals with a green Sure and post them from Selling, My items.")
    end
    local pairsText = {
        best = {
            UI.C.good .. L("Earned most:") .. "|r",
            function(level)
                return { #r.best > 0 and names(r.best, level) or "-" }
            end,
        },
        worst = {
            UI.C.bad .. L("Lost most:") .. "|r",
            function(level)
                return { #r.worst > 0 and names(r.worst, level) or "-" }
            end,
        },
        todo = {
            UI.C.gold .. L("What to do:") .. "|r",
            function(level)
                return { tip(level) }
            end,
        },
    }
    -- Each value wraps to at most two lines beside its label (LABEL_W 96 + 4), in the font of the
    -- lines above it: a long list of names is cut at the second line rather than shrunk (Lost most
    -- read smaller than the rest).
    for id, pair in pairs(UI.resultsPairs) do
        pair.label:SetText(pairsText[id][1])
        UI.fitText(pair.value, pairsText[id][2], W - (UI.kpiLabelWidth or 84) - 4, 2, nil, true)
    end
    -- Chart.
    UI.chartTitle:SetText(
        days == 1 and L("Profit today, by hour") or string.format(L("Profit a day, last %d days"), days)
    )
    -- Today: a bar an hour (one bar for the whole day filled the chart); longer periods: a bar a day.
    local series = days == 1 and r.hours or r.days
    -- The zero line sits where the gains and losses of the period split the height, so the bars
    -- use all of it.
    local up, down = 0, 0
    for _, d in ipairs(series) do
        up, down = math.max(up, d.profit), math.max(down, -d.profit)
    end
    local height = (UI.chart.GetHeight and UI.chart:GetHeight() or 0)
    height = height > 20 and height or 140
    local range = math.max(1, up + down)
    local zeroY = math.floor(height * down / range + 0.5)
    UI.chartZero:ClearAllPoints()
    UI.chartZero:SetPoint("BOTTOMLEFT", UI.chart, "BOTTOMLEFT", 0, zeroY)
    UI.chartZero:SetPoint("BOTTOMRIGHT", UI.chart, "BOTTOMRIGHT", 0, zeroY)
    local chartWidth = (UI.chart.GetWidth and UI.chart:GetWidth() or 0)
    chartWidth = chartWidth > 20 and chartWidth or 300
    local width = math.floor(chartWidth / #series)
    for i, d in ipairs(series) do
        local bar = UI.bars[i]
        if not bar then
            bar = UI.chart:CreateTexture(nil, "ARTWORK")
            UI.theme.asset(bar, "chart-bar")
            UI.bars[i] = bar
        end
        local h = math.max(1, math.floor(math.abs(d.profit) / range * height))
        bar:ClearAllPoints()
        bar:SetWidth(math.max(2, width - 2))
        bar:SetHeight(h)
        if d.profit >= 0 then
            bar:SetVertexColor(UI.theme.rgb.green[1], UI.theme.rgb.green[2], UI.theme.rgb.green[3], 0.9)
            bar:SetTexCoord(0, 1, 0, 1)
            bar:SetPoint("BOTTOMLEFT", UI.chart, "BOTTOMLEFT", (i - 1) * width, zeroY)
        else
            bar:SetVertexColor(UI.theme.rgb.red[1], UI.theme.rgb.red[2], UI.theme.rgb.red[3], 0.9)
            bar:SetTexCoord(0, 1, 1, 0)
            bar:SetPoint("TOPLEFT", UI.chart, "BOTTOMLEFT", (i - 1) * width, zeroY)
        end
        bar:Show()
    end
    for i = #series + 1, #UI.bars do
        UI.bars[i]:Hide()
    end
    refreshMarket(days, r)
end

refreshMarket = function(days, results)
    for id, b in pairs(UI.viewButtons) do
        b:SetEnabled(id ~= UI.marketView)
    end
    if UI.marketView == "results" then
        UI.refreshResults(results or F.Analytics.results(days, nil, UI.characterScope))
        return
    elseif UI.marketView == "strategies" then
        UI.refreshStrategies(days)
        return
    end
    for i, label in ipairs(MARKET_HEADERS) do
        UI.marketTable.headers[i + 1]:SetText(L(label))
    end
    local m, working = F.Analytics.market()
    m = m or {}
    local timingView = UI.marketView == "cheapNow" or UI.marketView == "sellNow"
    -- The third column holds the lowest price today, or the best time on the timing lists.
    UI.marketTable.headers[3]:SetText(L(timingView and "Best time" or "Cheapest"))
    local list = UI.marketTable.sort(m[UI.marketView] or {}, function(e, column)
        if column == 1 then
            return nameOf(e.key)
        elseif column == 2 then
            return e.market
        elseif column == 3 then
            return timingView and e.timing and e.timing.now or e.cheap
        elseif column == 4 then
            return timingView and e.timing and e.timing.now or e.change
        end
        return e.perDay
    end)
    for i, row in ipairs(UI.marketTable.rows) do
        local e = list[i]
        if e then
            bindMarketItem(row, e.key)
            row.cols[1]:SetText(S.rowMoney(e.market))
            if timingView and e.timing then
                -- Timing views: when it is cheapest/dearest and how now compares.
                local s = UI.marketView == "cheapNow" and e.timing.high or e.timing.low
                row.cols[2]:SetText((UI.marketView == "cheapNow" and L("sell: ") or L("buy: ")) .. slotName(s))
                row.cols[3]:SetText(percent(e.timing.now - 1))
            else
                row.cols[2]:SetText(e.cheap and S.rowMoney(e.cheap) or "-")
                row.cols[3]:SetText(percent(e.change))
            end
            -- The list is ranked by the item's own sales; the figure shown is every page's.
            local h = F.Data.market(F.db, F.Engine.scope()).history[e.key]
            local sale = h and F.Deals.rateOf(e.key, h, e.market, F.Engine.clock())
            local perDay = sale and sale.known and sale.perDay or e.perDay
            row.cols[4]:SetText(UI.dailyCell(perDay, sale, true))
            row.selected:Hide()
            row:Show()
        else
            UI.bindRowItem(row)
            row:Hide()
        end
    end
    local empty = UI.marketTable.empty
    if #list == 0 then
        empty:SetText(
            working and L("Working out the market lists...")
                or L(
                    "No data yet. Market lists fill in after a few full scans; price moves need scans on two different days."
                )
        )
        empty:Show()
    else
        empty:Hide()
    end
    local about
    for _, v in ipairs(MARKET_VIEWS) do
        if v[1] == UI.marketView then
            about = L(v[3])
        end
    end
    local measured = UI.measure(
        UI.marketTable,
        UI.marketView .. F.Engine.scope(),
        "One each at usual price",
        function(row)
            return 1, row.market
        end
    )
    UI.marketText:SetText(
        measured or (about or "") .. "  " .. UI.C.dim .. string.format(L("(%d items watched)"), m.items or 0) .. "|r"
    )
end

-- My results: every item the period's journal names (Analytics.results), in the market table.
function UI.refreshResults(r)
    for i, label in ipairs(RESULT_HEADERS) do
        UI.marketTable.headers[i + 1]:SetText(L(label))
    end
    local list = UI.marketTable.sort(r.items or {}, function(e, column)
        if column == 1 then
            return nameOf(e.key, nil, e.name)
        elseif column == 2 then
            return e.profit
        elseif column == 3 then
            return e.earned
        elseif column == 4 then
            return e.sales
        end
        return e.roi or -math.huge
    end)
    for i, row in ipairs(UI.marketTable.rows) do
        local e = list[i]
        if e then
            bindMarketItem(row, e.key)
            row.cols[1]:SetText((e.profit < 0 and UI.C.bad .. "-" .. U.money(-e.profit) .. "|r") or U.money(e.profit))
            row.cols[2]:SetText(e.earned > 0 and U.money(e.earned) or "-")
            row.cols[3]:SetText(e.sales > 0 and tostring(e.sales) or "-")
            row.cols[4]:SetText(e.roi and percent(e.roi) or "-")
            row.selected:Hide()
            row:Show()
        else
            UI.bindRowItem(row)
            row:Hide()
        end
    end
    local empty = UI.marketTable.empty
    if #list == 0 then
        empty:SetText(L("No sales or losses in this period yet."))
        empty:Show()
    else
        empty:Hide()
    end
    local about
    for _, v in ipairs(MARKET_VIEWS) do
        if v[1] == "results" then
            about = L(v[3])
        end
    end
    local measured = UI.measure(UI.marketTable, "results", "Profit", function(row)
        return row.sales, row.profit
    end)
    UI.marketText:SetText(measured or about .. "  " .. UI.C.dim .. string.format(L("(%d items)"), #list) .. "|r")
end

-- By strategy: what each strategy's purchases of the period really earned (Analytics.strategies),
-- in the market table. A row a strategy; the line under it adds up the money still in stock.
function UI.refreshStrategies(days)
    for i, label in ipairs(STRATEGY_HEADERS) do
        UI.marketTable.headers[i + 1]:SetText(L(label))
    end
    local all = F.Analytics.strategies(days, nil, UI.characterScope)
    local list = UI.marketTable.sort(all, function(e, column)
        if column == 1 then
            return L(e.label)
        elseif column == 2 then
            return e.profit
        elseif column == 3 then
            return e.sold
        elseif column == 4 then
            return e.roi or -math.huge
        end
        return e.perDay or -math.huge
    end)
    for i, row in ipairs(UI.marketTable.rows) do
        local e = list[i]
        if e then
            UI.bindRowItem(row)
            row.icon:SetTexture(134400)
            row.name:SetText(L(e.label) .. " " .. UI.C.dim .. string.format(L("(%d lots)"), e.lots) .. "|r")
            row.cols[1]:SetText((e.profit < 0 and UI.C.bad .. "-" .. U.money(-e.profit) .. "|r") or U.money(e.profit))
            row.cols[2]:SetText(string.format("%d/%d", e.sold, e.qty))
            row.cols[3]:SetText(e.roi and percent(e.roi) or "-")
            row.cols[4]:SetText(e.perDay and percent(e.perDay) or "-")
            row.selected:Hide()
            row:Show()
        else
            UI.bindRowItem(row)
            row:Hide()
        end
    end
    local empty = UI.marketTable.empty
    if #list == 0 then
        empty:SetText(L("No purchases in this period yet."))
        empty:Show()
    else
        empty:Hide()
    end
    local held, lost, daysSum, n = 0, 0, 0, 0
    for _, e in ipairs(all) do
        held, lost = held + e.held, lost + e.lost
        if e.days then
            daysSum, n = daysSum + e.days, n + 1
        end
    end
    local measured = UI.measure(UI.marketTable, "strategies", "Profit", function(row)
        return row.sold, row.profit
    end)
    UI.marketText:SetText(
        measured
            or string.format(L("Still in unsold units: %s  •  deposits lost: %s"), U.money(held), U.money(lost))
                .. (
                    n > 0
                        and string.format(L("  •  a lot sells out in about %s"), UI.duration(daysSum / n * 86400))
                    or ""
                )
    )
end

-- Locals later UI files share.
S.slotName = slotName

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.percent = percent
