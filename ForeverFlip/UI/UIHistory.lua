-- Both window styles share the same elapsed time, sample precedence and price scale.
local F = ForeverFlip
local UI, U = F.UI, F.Util
local function L(s)
    return F.Locale.text(s)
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
    if own and not own.recovered and U.finite(own.at) and own.at <= now and U.finite(own.market) and own.market > 0 then
        local d = bucket(math.floor(own.at / unit))
        if d and (not d.m or d.site) then
            d.m, d.site = own.market, nil
        end
    end
    if site and site.at <= now then
        local d = bucket(math.floor(site.at / unit))
        if d then
            d.m = d.m or site.m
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
