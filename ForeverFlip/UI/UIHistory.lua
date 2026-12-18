-- Both window styles share the same elapsed time, sample precedence and price scale.
local F = ForeverFlip
local UI, U = F.UI, F.Util
local function L(s)
    return F.Locale.text(s)
end

-- Recipe and levelling rows describe a product by ID. Resolve it only on
-- demand so refreshing the plan does not request item data for every step.
function F.historyClick(row, mouse)
    if mouse ~= "RightButton" then
        return false
    end
    local key = rawget(row, "key") or rawget(row, "fastKey") or rawget(row, "stockKey")
    local id = rawget(row, "historyID")
    if not key and id and id > 0 then
        key = F.AH.keyFor(id)
    end
    if key then
        UI.showHistory(key, rawget(row, "link"))
    end
    return true
end

function F.moveHistory(w, bookWidth)
    w:EnableMouse(true)
    w:SetMovable(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    w:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)
    -- Classic docks the order book outside the frame. Modern includes it in the window.
    if bookWidth then
        w:SetClampRectInsets(0, bookWidth + 2, 0, 0)
    end
    w:SetClampedToScreen(true)
end

-- Reuse the same ring buffers and local-over-site precedence as the Buy chart.
-- Keep empty slots on the axis and build a display copy, never writing to history.
function F.historyBuckets(key, h, scans, now, range, originalHistory)
    local source = originalHistory or h
    local site = F.Raw.siteQuote(F.Engine.scope(), key, source, now)
    -- Imported daily lows are only a fallback. They must never displace a market
    -- price from a scan or price pack, or count as a normal price or confirmed sale.
    local external = {}
    local points, unit, first, last = F.Market.rangePrices(h, now, range, site)
    local slots, days = {}, {}
    local function bucket(slot)
        if U.finite(slot) and slot >= first and slot <= last then
            slots[slot] = slots[slot] or { d = slot }
            return slots[slot]
        end
    end
    local function addLow(slot, value)
        if U.finite(value) and value > 0 then
            local d = bucket(slot)
            if d then
                d.min = math.min(d.min or value, value)
            end
        end
    end
    if unit == 86400 then
        for _, day in ipairs(h and h.days or {}) do
            local d = not day.auctionator and bucket(day.d)
            if d then
                addLow(day.d, day.min)
                if U.finite(day.s) and day.s > 0 then
                    d.s = day.s
                end
            end
        end
    end
    for _, point in ipairs(points) do
        if point.auctionator then
            external[point.d] = point.v
        else
            local d = bucket(point.d)
            d.m, d.site = point.v, point.site
        end
    end
    -- Older saves can have a latest scan but no ring entry yet.
    local own = source and source.scan
    if own and not own.recovered and U.finite(own.at) and own.at <= now then
        local slot = math.floor(own.at / unit)
        addLow(slot, own.low)
        local d = U.finite(own.market) and own.market > 0 and bucket(slot)
        if d and (not d.m or d.site) then
            d.m, d.site = own.market, nil
        end
    end
    if site and site.at <= now then
        local d = bucket(math.floor(site.at / unit))
        if d then
            d.m = d.m or site.m
            addLow(d.d, site.min)
        end
    end
    for _, scan in ipairs(scans) do
        if U.finite(scan.at) and scan.at <= now then
            addLow(math.floor(scan.at / unit), scan.unit)
        end
    end
    for slot, price in pairs(external) do
        if not slots[slot] and U.finite(price) and price > 0 then
            local d = bucket(slot)
            if d then
                d.min, d.auctionator = price, true
            end
        end
    end
    local top, most = 0, 0
    for slot = first, last do
        local d = slots[slot]
        if d then
            top = math.max(top, d.m or 0, d.min or 0)
            most = math.max(most, d.s or 0)
            days[#days + 1] = d
        end
    end
    return days, slots, unit, first, last - first + 1, top, most
end

function F.historyBars(w, slots, unit, first, count, top, most)
    local step = UI.CHART.width / count
    local width = math.floor((step - 3) / 2)
    local function draw(t, x, size, height, sold)
        t:ClearAllPoints()
        t:SetPoint(sold and "TOPLEFT" or "BOTTOMLEFT", w, "BOTTOMLEFT", x, sold and 104 or 110)
        t:SetSize(size, math.max(1, height))
        t:Show()
    end
    for i, bar in ipairs(w.bars) do
        local slot = first + i - 1
        local x = UI.CHART.x + (i - 0.5) * step
        local d = slots[slot]
        bar.price:Hide()
        bar.cheap:Hide()
        bar.sold:Hide()
        if d then
            local size = d.m and d.min and width or 2 * width + 1
            if d.m then
                draw(bar.price, x - width, size, 88 * d.m / top)
            end
            if d.min then
                if not UI.classic then
                    bar.cheap:SetColorTexture(d.auctionator and 0.8 or 0.25, d.auctionator and 0.55 or 0.75, 1, 0.8)
                end
                draw(bar.cheap, d.m and x + 1 or x - width, size, 88 * d.min / top)
            end
            if d.s then
                draw(bar.sold, x - width, 2 * width + 1, 40 * d.s / most, true)
            end
        end
        -- End on the current hour/day. Dates represent UTC calendar days, hours local time.
        if i <= count and (count == 7 or (count - i) % 3 == 0) then
            bar.label:ClearAllPoints()
            bar.label:SetPoint("TOP", w, "BOTTOMLEFT", math.min(x, UI.CHART.x + UI.CHART.width - 10), 52)
            bar.label:SetText(date and date(unit == 3600 and "%H:%M" or "!%d.%m", slot * unit) or tostring(slot))
        else
            bar.label:SetText("")
        end
    end
end

-- As on the Buy chart, compare the selected range's observed prices, never the
-- interpolated curve or the repeating weekday pattern used for the posting forecast.
function F.observedTimes(series)
    local usual = #series.usual > 0
    local points = usual and series.usual or series.cheap
    local imported = #points == 0 and series.auctionator
    if imported then
        points = series.auctionator
    end
    if #points == 0 then
        return ""
    end
    local function observed(point)
        local unit = series.unit
        local at = math.floor(point.t / unit) * unit
        local when = date(unit == 3600 and "%d.%m %H:%M" or "!%d.%m", at)
        return when .. "  ·  " .. U.exactMoney(point.v)
    end
    -- With only lows available, compare lows to lows and say which series was used.
    local source = usual and "" or (imported and "Auctionator" or L("Cheapest")) .. "  ·  "
    if #points == 1 then
        return source .. L("Only one price") .. "  ·  " .. observed(points[1])
    end
    local low, high = points[1], points[1]
    for i = 2, #points do
        -- Prefer the latest of tied observations, as in the modern interface.
        if points[i].v <= low.v then
            low = points[i]
        end
        if points[i].v >= high.v then
            high = points[i]
        end
    end
    if high.v == low.v then
        return source .. L("Same price") .. "  ·  " .. U.exactMoney(low.v)
    end
    return L("Best time to buy")
        .. "  ·  "
        .. source
        .. L("Observed low")
        .. "  ·  "
        .. observed(low)
        .. "\n"
        .. L("Best time to sell")
        .. "  ·  "
        .. source
        .. L("Observed high")
        .. "  ·  "
        .. observed(high)
end

-- The bars have no hourly sales data. Keep the demand estimate explicitly daily.
function F.historySummary(key, h, now, series, top, imported)
    if series.empty then
        return ""
    end
    if imported and series.auctionator and #series.usual == 0 and #series.cheap == 0 then
        return L("Auctionator daily lows. Sales and demand are unknown.")
    end
    local legend = series.unit == 3600 and L("Hourly prices • yellow: usual • blue: cheapest")
        or L("Yellow: usual • blue: low • green: units sold per day")
    local sale = h and F.Market.saleCap(h) and F.Deals.sellPriceOf(key)
    local usual = F.Market.usual(h)
    local s = usual and F.Deals.rateOf(key, h, usual, now) or {}
    local parts = {}
    if usual then
        parts[#parts + 1] = string.format(L("Usual %s"), U.money(usual))
    end
    if sale then
        parts[#parts + 1] = string.format(L("Sells at %s"), U.money(sale))
    end
    if s.known then
        local source = UI.rateSource(s)
        local rate = UI.dailyCell(s.perDay, s, true)
        parts[#parts + 1] = (source and "(" .. source .. ") " or "") .. string.format(L("%s a day"), rate)
    end
    local scale = string.format(L("Chart high %s"), U.money(top))
    -- Keep the scale on the legend line so the longest source labels and coin
    -- textures have the entire second line in either font.
    return legend .. " • " .. scale .. "\n" .. table.concat(parts, " • ")
end

function F.historyCurve(frame, series, px, py, chartTexture)
    local c = UI.CHART
    -- Monotone cubic interpolation through the actual prices. Start a new curve at
    -- missing observations, even if a few raw scans happened inside the gap.
    local slopes, unit = {}, series.unit or 86400
    for i = 1, #series.usual - 1 do
        local a, b = series.usual[i], series.usual[i + 1]
        local dt = b.t - a.t
        if
            dt > 0
            and math.floor(b.t / unit) == math.floor(a.t / unit) + 1
            and F.Market.seriesJoined(series, a.t, b.t)
        then
            slopes[i] = (b.v - a.v) / dt
        end
    end
    local function tangent(i)
        local before, after = slopes[i - 1], slopes[i]
        if not before or not after then
            return before or after
        end
        return before * after > 0 and 2 * before * after / (before + after) or 0
    end
    for index, p in ipairs(series.usual) do
        local x, y = px(p.t), py(p.v)
        if slopes[index - 1] then
            local prev = series.usual[index - 1]
            local x0, y0 = px(prev.t), py(prev.v)
            local dt, dv = p.t - prev.t, p.v - prev.v
            local start, finish = tangent(index - 1) * dt, tangent(index) * dt
            local b, c3 = 3 * dv - 2 * start - finish, start + finish - 2 * dv
            local steps = math.max(1, math.ceil(math.max(x - x0, math.abs(y - y0)) / 1.5))
            for i = 1, steps - 1 do
                local f = i / steps
                local v = prev.v + f * (start + f * (b + f * c3))
                chartTexture(frame, x0 + (x - x0) * f, py(v), 2, 2, 1, 0.82, 0, 0.9)
            end
        end
        chartTexture(frame, x - 1, y - 1, c.dot + 1, c.dot + 1, 1, 0.82, 0, 1, true)
    end
end

-- A day's usual price and its low share the same timestamp. Use both cursor
-- coordinates and only the dots actually drawn (raw scans may be sampled).
function F.hoverHistory(frame, x, y)
    local dots = rawget(frame, "dots")
    if not dots then
        return
    end
    local best, distance
    for _, dot in ipairs(dots) do
        local dx, dy = dot.x - x, y and dot.y - y or 0
        local d = dx * dx + dy * dy
        if not distance or d <= distance then
            best, distance = dot, d
        end
    end
    if not best or rawget(frame, "hovered") == best then
        return
    end
    frame.hovered = best
    frame.cross:ClearAllPoints()
    frame.cross:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", best.x, 0)
    frame.cross:Show()
    local p, unit = best.point, frame.series.unit
    local when = U.stamp(p.t)
    if not best.scan and unit and date then
        when = date(unit == 3600 and "%H:%M" or "!%d.%m", math.floor(p.t / unit) * unit)
    end
    local units = p.n and ", " .. string.format(L("%d listed"), p.n) or ""
    frame.read:SetText(best.label .. "  " .. when .. "  " .. U.exactMoney(p.v) .. units)
end

function F.trackHistory(frame)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", function(self)
        self:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition()
            local scale = self:GetEffectiveScale() or 1
            F.hoverHistory(self, x / scale - (self:GetLeft() or 0), y / scale - (self:GetBottom() or 0))
        end)
    end)
    frame:SetScript("OnLeave", function(self)
        self:SetScript("OnUpdate", nil)
        self.hovered = nil
        self.cross:Hide()
        self.read:SetText("")
    end)
end

function F.drawHistoryChart(w, series, chartTexture)
    local frame, c = w.chart, UI.CHART
    for _, t in ipairs(frame.textures) do
        t:Hide()
    end
    frame.used = 0
    frame.series, frame.dots, frame.hovered = nil, {}, nil
    frame.cross:Hide()
    frame.read:SetText("")
    frame.legend:SetText(
        UI.historyLegend and UI.historyLegend(series)
            or series.auctionator and L("Purple dots show Auctionator daily lows. Yellow and blue show FF prices.")
            or L("Yellow: usual price • blue: cheapest • green: normal range • grey: no data")
    )
    if series.empty then
        frame.empty:SetText(L("No prices in this range."))
        frame.empty:Show()
        frame.high:SetText("")
        frame.low:SetText("")
        return frame.used
    end
    frame.empty:Hide()
    frame.series = series
    local lowest, highest, median = F.Market.normalRange(series.usual)
    local low, high = F.Market.chartScale(
        series.low,
        series.high,
        median or series.usual[#series.usual] and series.usual[#series.usual].v
    )
    frame.high:SetText(U.money(high))
    frame.low:SetText(U.money(low))
    local span = math.max(1, series.to - series.from)
    local function px(t)
        return (t - series.from) / span * (c.width - c.dot)
    end
    local function py(v)
        -- Keep the labels and the hover readout clear of the line.
        return 15 + (v - low) / (high - low) * (c.height - c.dot - 30)
    end
    if lowest then
        chartTexture(frame, 0, py(lowest), c.width, py(highest) - py(lowest), 0.4, 0.7, 0.4, 0.15)
    end
    for _, g in ipairs(series.gaps) do
        chartTexture(frame, px(g.from), 0, px(g.to) - px(g.from), c.height, 0.5, 0.5, 0.5, 0.25)
    end
    F.historyCurve(frame, series, px, py, chartTexture)
    local function mark(p, label, scan)
        local x, y = px(p.t) + 1, py(p.v) + 1
        frame.dots[#frame.dots + 1] = { x = x, y = y, point = p, label = label, scan = scan }
        return x, y
    end
    local usual = "|cffffd100" .. L("Usual price") .. "|r"
    local cheap = "|cff40bfff" .. L("Cheapest") .. "|r"
    for _, p in ipairs(series.usual) do
        mark(p, usual)
    end
    for _, p in ipairs(series.auctionator or {}) do
        local x, y = mark(p, "Auctionator")
        chartTexture(frame, x - 2, y - 2, 4, 4, 0.8, 0.55, 1, 1, true)
    end
    local function blue(p, scan)
        local x, y = mark(p, cheap, scan)
        chartTexture(frame, x - 2, y - 2, 5, 5, 0.25, 0.75, 1, 1, true)
    end
    for _, p in ipairs(series.cheap) do
        blue(p)
    end
    -- Prefer the scan's exact time and listed quantity at overlapping points.
    local scans = series.scans
    local every = math.max(1, math.ceil(#scans / 300))
    for i = 1, #scans, every do
        blue(scans[i], true)
    end
    return frame.used
end
