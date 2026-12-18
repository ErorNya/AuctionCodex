-- Forever Flip window: item tooltips and the post price reasons.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local slotName = S.slotName

local QUOTE_WHY = {
    undercut = "one step below the cheapest seller %s",
    normal = "normal price: the cheapest seller %s asks too much",
    estimate = "usual price; the AH check gives the exact one",
    sales = "what buyers really paid lately; asking prices above it rarely sell",
    median = "bought for a market reset: the median price",
    last = "your last price",
    aux = "auxForever's usual price",
    history = "the item's older market price",
    similar = "the usual price of other versions of the item",
    cost = "guess: your cost plus 25%",
    vendor = "guess: 1.5 x the vendor price",
    adaptive = "above the cheapest seller %s: your posts of it nearly always sell",
}
-- "Why <price>: <reason>", grey: the one argument for a sell price, on the tooltip and the Resale
-- panel alike. how: Market.postPrice's reason ("undercut", "sales", "usual"; "normal" and
-- "estimate" read as "usual"); cheapest: the lot undercut; h: the item's history.
function UI.priceWhy(price, how, cheapest, h)
    if not U.finite(price) then
        return nil
    end
    local usual, cap = F.Market.usual(h), F.Market.saleCap(h)
    local text
    if how == "undercut" and U.finite(cheapest) then
        text =
            string.format(L("Why %s: just under the next lot still on sale (%s)."), U.money(price), U.money(cheapest))
    elseif how == "sales" and cap and U.finite(usual) and cap < usual then
        text = string.format(
            L("Why %s: what buyers really paid lately reaches %s; the median asking price %s rarely sells."),
            U.money(price),
            U.money(cap),
            U.money(usual)
        )
    elseif how == "adaptive" and U.finite(cheapest) then
        text = string.format(
            L("Why %s: your posts of it nearly always sell, so it goes above the cheapest seller (%s)."),
            U.money(price),
            U.money(cheapest)
        )
    elseif how == "long" and U.finite(h and h.lp) then
        text = string.format(
            L("Why %s: the market is at a peak; a price near its 30-day price %s is surer to sell."),
            U.money(price),
            U.money(h.lp)
        )
    elseif how == "sales" and cap then
        text = string.format(L("Why %s: what buyers really paid lately reaches %s."), U.money(price), U.money(cap))
    elseif (how == "usual" or how == "normal" or how == "estimate") and U.finite(usual) then
        text = string.format(L("Why %s: just under the usual price (%s)."), U.money(price), U.money(usual))
    end
    return text and (UI.C.dim .. text .. "|r") or nil
end
UI.common.priceWhy = UI.priceWhy

-- One way to say where a post price (F.Trade.quote) comes from, on the tooltip and the Sell page.
function UI.quoteWhy(q)
    if q.belowFloor then
        return string.format(L("the market %s is below your minimum"), U.money(q.market))
    end
    -- The normal price also stands when nobody else sells the item: there is no seller to name.
    if q.why == "normal" and not q.cheapest then
        return L("normal price: nobody else sells it now")
    end
    local text = L(QUOTE_WHY[q.why] or QUOTE_WHY.estimate)
    if text:find("%%s") then
        return string.format(text, U.money(q.cheapest))
    end
    return text
end

-- Money with a sign, green when it gains and red when it loses.
function UI.signed(copper)
    if copper >= 0 then
        return UI.C.good .. "+" .. U.money(copper) .. "|r"
    end
    return UI.C.bad .. U.money(copper) .. "|r"
end
UI.common.signed = UI.signed

-- Item tooltips: what Forever Flip knows about the item, for the auction house shown in the header.
-- Each line says where its number comes from, so nothing reads as more certain than it is:
--   prices        usual price (and its age), cheapest seen today, units listed at the last scan
--   sales         units sold per day and the median price of sales seen, once measured
--   yours         stock you bought (and what it cost), your auctions on sale now
--   selling one   the vendor price (the client's Sell Price), the auction house after the cut
--                 and the deposits of the tries it takes to sell, and which pays more
local function tipLine(tooltip, left, right, r, g, b)
    UI.tipPair(tooltip, left, right, r or 0.6, g or 0.6, b or 0.6)
end

local function ownSelling(key)
    local units, price = 0, nil
    for _, a in ipairs(F.Trade.owned or {}) do
        if a.key == key and not a.sold then
            units = units + (a.qty or 1)
            if a.price then
                price = price and math.min(price, a.price) or a.price -- the price of one unit
            end
        end
    end
    return units, price
end

-- Forever Flip's tooltip block is replaced by a short warning once the house's scan data
-- are a day old. Fresh data come either way, and either is enough: a complete full scan in the
-- game (scannedAt; older saved data: peak.at) or a scan of the house brought by the Sync helper
-- (syncScanAt, Raw.importCommunity). Sync is optional. Prices, Sure, Est/day, analytics and advice
-- all come from those data. The game's own lines and other addons' lines are left alone.
UI.STALE_AFTER = 24 * 3600

-- The time of the newest scan data of this house, by whichever way they came; nil when none.
function UI.scanDataAt()
    local market = F.Data.market(F.db, F.Engine.scope())
    local own = market.scannedAt or (type(market.peak) == "table" and market.peak.at)
    local sync = market.syncScanAt
    if U.finite(own) and (not U.finite(sync) or own >= sync) then
        return own
    end
    return U.finite(sync) and sync or nil
end

-- nil while the data are fresh; otherwise their time (false when there are none).
-- The second result limits cached tooltip lines to the remaining fresh time.
function UI.staleData(now)
    local at = UI.scanDataAt()
    if not at then
        return false
    end
    if now - at >= UI.STALE_AFTER then
        return at
    end
    return nil, at + UI.STALE_AFTER
end

-- The model's 440px tooltip has 420px for text. Let the client lay out the
-- original item lines, and size only our own decoration inside this budget.
UI.TIP_WIDTH_MAX = 420
UI.TIP_PAIR_GAP = 40 -- TextRight follows TextLeft in SharedTooltipTemplates.xml
UI.TIP_END = string.rep("=", 19) .. " X " .. string.rep("=", 18)

-- A stand-in tooltip that only records AddLine and AddDoubleLine, to be replayed on the real one.
function UI.tipRecorder()
    local r = { calls = {} }
    function r.AddLine(self, ...)
        self.calls[#self.calls + 1] = { "AddLine", n = select("#", ...), ... }
    end
    function r.AddDoubleLine(self, ...)
        self.calls[#self.calls + 1] = { "AddDoubleLine", n = select("#", ...), ... }
    end
    return r
end

local function meter()
    if not UI.tipMeter then
        local frame = CreateFrame("Frame")
        frame:Hide()
        UI.tipMeter = frame:CreateFontString(nil, "OVERLAY", "GameTooltipText")
    end
    return UI.tipMeter
end

-- Some hidden FontStrings measure an entire texture escape, including its
-- file name and atlas coordinates. Only pass visible glyphs to the meter.
-- Coin, sparkline and rule escapes all specify height first, then width.
local function visibleWidth(text)
    local pixels = 0
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:gsub("|T([^|]*)|t", function(spec)
        local height, width, x = spec:match("^[^:]*:(%d+):(%d+):?(%-?%d*)")
        width, height = tonumber(width) or 0, tonumber(height) or 0
        local size = width > 0 and width or height > 0 and height or UI.tipFontSize or 12
        pixels = pixels + size + math.max(0, tonumber(x) or 0)
        return ""
    end)
    local fs = meter()
    if text == "" then
        return pixels
    end
    fs:SetText(text)
    local width = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()
    if not U.finite(width) or width <= 0 then
        width = fs.GetStringWidth and fs:GetStringWidth()
    end
    if U.finite(width) and width > 0 then
        return width + pixels
    end
end

function UI.tipTextWidth(text)
    if F.Compat.secret(text) then
        return nil
    end
    local ok, width = pcall(visibleWidth, tostring(text or ""))
    if ok and U.finite(width) then
        return width
    end
end

-- Read only the font for the meter and (optionally) the short-rule skew.
-- The client can restrict these calls in an instance. Never infer the
-- target width from a native line or the previously displayed tooltip.
local function lineOf(tooltip, i)
    local name = tooltip.GetName and tooltip:GetName()
    if type(name) == "string" and not F.Compat.secret(name) then
        return _G[name .. "TextLeft" .. i]
    end
end
local function useFontOf(tooltip)
    local line = lineOf(tooltip, 2)
    if not (line and line.GetFont) then
        return
    end
    local font, size, flags = line:GetFont()
    if
        type(font) ~= "string"
        or F.Compat.secret(font)
        or F.Compat.secret(flags)
        or not U.finite(size)
        or size <= 0
        or size > 96
    then
        return
    end
    local id = font .. ":" .. size .. ":" .. tostring(flags or "")
    if UI.tipFont ~= id and meter():SetFont(font, size, flags) ~= false then
        UI.tipFont, UI.tipFontSize = id, size
    end
end

local function lastWidth(tooltip)
    local n = tooltip.NumLines and tooltip:NumLines()
    if not U.finite(n) or n < 1 then
        return nil
    end
    local line = lineOf(tooltip, n)
    local width = line and line.GetStringWidth and line:GetStringWidth()
    if U.finite(width) and width > 0 and width <= UI.TIP_WIDTH_MAX then
        return width
    end
end

-- How much wider than the header, against the meter, the game draws the X line in the tooltip's
-- font: learned from each tooltip drawn (the widths read back through the widget API) and kept
-- per font between sessions. 0 until a tooltip was drawn.
UI.TIP_SKEW_MAX = 20
function UI.tipSkew()
    local skews = F.db and F.db.tipSkew
    local v = type(skews) == "table" and skews[UI.tipFont or ""]
    return U.finite(v) and math.abs(v) <= UI.TIP_SKEW_MAX and v or 0
end
function UI.learnTipSkew(seen)
    if not (F.db and U.finite(seen)) or math.abs(seen) > UI.TIP_SKEW_MAX then
        return
    end
    if type(F.db.tipSkew) ~= "table" then
        F.db.tipSkew = {}
    end
    local font = UI.tipFont or ""
    local old = F.db.tipSkew[font]
    -- Smoothed: one tooltip's rounding does not move the next one's rule.
    F.db.tipSkew[font] = U.finite(old) and math.abs(old) <= UI.TIP_SKEW_MAX and old * 0.7 + seen * 0.3 or seen
end

-- The model's tooltip colours (.gtip): the header, the recommendation and the X in its text gold,
-- the section names in its info blue, the house in its faction's colour. UI.C.gold is the window's
-- violet, which made the tooltip's block purple.
local TIP_GOLD, TIP_HEAD = "|cffE6B84D", "|cff8CACE0"
local TIP_HOUSE = { E5534B = "E0443A", E8B64C = "D6B04A", ["9784FF"] = "4A7CF0" }

-- Bars of the last 14 daily prices in one line of inline textures; nil under three days.
local SPARK_H, SPARK_W = 12, 4
function UI.tipSpark(points)
    if type(points) ~= "table" or #points < 3 then
        return nil
    end
    local from = math.max(1, #points - 13)
    local low, high = math.huge, 0
    for i = from, #points do
        low, high = math.min(low, points[i].v), math.max(high, points[i].v)
    end
    local out = {}
    for i = from, #points do
        local share = high > low and (points[i].v - low) / (high - low) or 0.5
        local h = math.max(2, math.floor(2 + share * (SPARK_H - 2) + 0.5))
        out[#out + 1] = string.format(
            "|TInterface\\Buttons\\WHITE8X8:%d:%d:0:%d:8:8:0:8:0:8:165:163:255|t",
            h,
            SPARK_W,
            math.floor((h - SPARK_H) / 2)
        )
    end
    -- A 2 px gap between the bars: a texture of the tooltip's own black.
    return table.concat(out, "|TInterface\\Buttons\\WHITE8X8:1:2:0:0:8:8:0:8:0:8:0:0:0|t")
end

-- A double line cannot wrap in GameTooltip. The letter count in UI.tipPair
-- catches verbose notes, but shorter translations can still be wide in a
-- different font. Reflow them without changing the saved prices or advice.
local function fitLines(calls, layout)
    local widest = 0
    for i, c in ipairs(calls) do
        local pair = c[1] == "AddDoubleLine"
        if pair or not c[6] then
            local width = UI.tipTextWidth(c[2]) or 0
            if pair and c[3] and c[3] ~= "" then
                width = width + UI.TIP_PAIR_GAP + (UI.tipTextWidth(c[3]) or 0)
            end
            if width > UI.TIP_WIDTH_MAX then
                layout.wrap[i] = true
            end
            widest = math.max(widest, math.min(width, UI.TIP_WIDTH_MAX))
        end
    end
    return widest
end

-- Rule widths are already expressed in pixels. Fitting them to a guessed
-- number of '=' glyphs magnified any inaccurate or missing font measurement.
local function flank(width, plain)
    local half = math.max(0, math.floor((width - plain) * 0.5))
    return half > 0 and UI.theme.tipRule(half) or "", plain + 2 * half
end

local function fitBlock(calls, house, colour, showHeading)
    local layout = {
        calls = calls,
        house = house,
        colour = colour,
        font = UI.tipFont,
        showHeading = showHeading,
        wrap = {},
    }
    local width = fitLines(calls, layout)
    if showHeading then
        UI.fitTipRules(layout, width)
    end
    return layout
end

function UI.fitTipRules(layout, width)
    local house, colour = layout.house, layout.colour
    local caption = UI.theme.caps(house)
    local heading = TIP_GOLD
        .. " FOREVER FLIP:|r |cff"
        .. (TIP_HOUSE[colour or ""] or colour or "ffffff")
        .. caption
        .. "|r "
    local title, foot = UI.tipTextWidth(heading), UI.tipTextWidth(" X ")
    if not title or not foot then
        local side = UI.C.rule .. string.rep("=", 11) .. "|r"
        layout.head, layout.bottom = side .. heading .. side, UI.C.rule .. UI.TIP_END .. "|r"
        layout.wrapRules = true
    elseif title > UI.TIP_WIDTH_MAX or foot > UI.TIP_WIDTH_MAX then
        layout.head, layout.bottom = heading, TIP_GOLD .. " X |r"
        layout.wrapRules = true
    else
        local skew = UI.tipSkew()
        width = math.min(UI.TIP_WIDTH_MAX, math.max(width, title + 36))
        local topRule, headWidth = flank(width, title)
        local bottomRule, footWidth = flank(math.min(UI.TIP_WIDTH_MAX, width - skew), foot)
        layout.head = topRule .. heading .. topRule
        layout.bottom = bottomRule .. TIP_GOLD .. " X |r" .. bottomRule
        layout.fit = { head = headWidth, foot = footWidth, skew = skew }
    end
end

local function writeLine(tooltip, c, wrap)
    if not wrap then
        tooltip[c[1]](tooltip, unpack(c, 2, c.n + 1))
    elseif c[1] == "AddDoubleLine" then
        local text = c[2]
        if c[3] and c[3] ~= "" then
            text = text .. "  " .. UI.C.white .. c[3] .. "|r"
        end
        tooltip:AddLine(text, c[4], c[5], c[6], true)
    else
        tooltip:AddLine(c[2], c[3], c[4], c[5], true)
    end
end

-- The item cache normally reuses the recorded lines during cooldown redraws.
-- After it expires, the same contents should retain precisely the same rules.
local function sameLines(previous, calls)
    if previous == calls then
        return true
    end
    if #previous ~= #calls then
        return false
    end
    for i, c in ipairs(calls) do
        local p = previous[i]
        if p[1] ~= c[1] or p[2] ~= c[2] or p[3] ~= c[3] or p[6] ~= c[6] then
            return false
        end
    end
    return true
end

function UI.tipBlock(tooltip, calls, house, colour)
    -- A restricted tooltip raises on NumLines and GetName: the block then keeps the last font.
    pcall(useFontOf, tooltip)
    local heading = not (F.db and F.db.settings.tooltipHeading == false)
    local layout = UI.tipRules
    local fresh = not layout
        or layout.font ~= UI.tipFont
        or layout.house ~= house
        or layout.colour ~= colour
        or layout.showHeading ~= heading
        or not sameLines(layout.calls, calls)
    if fresh then
        layout = fitBlock(calls, house, colour, heading)
        UI.tipRules, UI.tipFit = layout, layout.fit
    else
        layout.calls = calls
    end
    local fit = fresh and layout.fit
    local drawnHead
    if layout.head then
        tooltip:AddLine(layout.head, 1, 1, 1, layout.wrapRules or false)
        if fit then
            local ok, w = pcall(lastWidth, tooltip)
            if ok then
                drawnHead = w
            end
        end
    end
    for i, c in ipairs(calls) do
        writeLine(tooltip, c, layout.wrap[i])
    end
    if layout.bottom then
        tooltip:AddLine(layout.bottom, 1, 1, 1, layout.wrapRules or false)
    end
    if drawnHead then
        local ok, drawnFoot = pcall(lastWidth, tooltip)
        if ok and drawnFoot then
            UI.learnTipSkew((drawnFoot - fit.foot) - (drawnHead - fit.head))
            if not UI.tipTraced or math.abs(fit.skew - UI.tipTraced) >= 2 then
                UI.tipTraced, UI.tipNote =
                    fit.skew,
                    string.format(
                        "font %s: header %.1f drawn %.1f, X line %.1f drawn %.1f, skew %.1f",
                        tostring(UI.tipFont),
                        fit.head,
                        drawnHead,
                        fit.foot,
                        drawnFoot,
                        fit.skew
                    )
                F.Log.trace("tooltip.rules", "%s", UI.tipNote)
            end
        end
    end
    UI.tipShow(tooltip, true)
end

local function staleWarning(tooltip, at, imported)
    local orange = function(text)
        tooltip:AddLine("  " .. text, 1, 0.6, 0.3, true)
    end
    tooltip:AddLine(TIP_GOLD .. "Forever Flip|r  " .. UI.C.warn .. L("data out of date, not shown") .. "|r")
    orange(
        at and string.format(L("Last auction scan data: %s."), UI.age(at))
            or L("No auction scan data of this house yet.")
    )
    orange(L("Run a Full scan, or Forever Flip Sync and then /reload."))
    -- This local price is independent of scan freshness. No FF advice or
    -- sales estimates should accompany it while the house has no fresh scan.
    if imported then
        tipLine(tooltip, "  " .. L("Auctionator median low"), U.money(imported.reference), 0.85, 0.85, 0.85)
    end
    if UI.theme then
        F.Engine.try("theme.tooltip", UI.theme.tooltip, tooltip, true)
    end
end

-- Per-item expiry alone leaves every item ever inspected in memory. Keep a
-- bounded batch for the current market and player, retiring it in O(1).
local function itemCache(name)
    UI[name] = {}
    local scope, owner, stamp, version, count
    return function(key)
        local market, player, at = F.Engine.scope(), F.Engine.owner(), UI.scanDataAt()
        if
            scope ~= market
            or owner ~= player
            or stamp ~= at
            or version ~= F.Engine.version
            or (count >= 128 and not UI[name][key])
        then
            UI[name], count = {}, 0
            scope, owner, stamp, version = market, player, at, F.Engine.version
        end
        local entry = UI[name][key]
        if not entry then
            entry = {}
            UI[name][key], count = entry, count + 1
        end
        return entry
    end
end

UI.CHAIN_KEEP = 300
local chainEntry = itemCache("chainCache")

-- The lowest price of an item on this house now: the newer of the cheapest of today's full scan and
-- the quick scan or sniper browse (Sniper.low, which reads the whole house in a minute). Returns
-- price, time, own (the lowest may be the player's own lot); nil when neither has one.
function UI.lowestFor(history, key, id, now, deal)
    local price, at, own
    local h = key and history[key]
    if type(h) == "table" then
        local today = h.days and h.days[#h.days]
        if today and today.d == math.floor(now / 86400) and U.finite(today.min) and today.min > 0 then
            local market = F.Data.market(F.db, F.Engine.scope())
            price, at = today.min, type(h.scan) == "table" and h.scan.at or market.scannedAt
        end
    end
    local kind = id and F.AH.kindOf(id)
    local low = kind and kind ~= "gear" and F.Sniper.low(id)
    if low and U.finite(low.price) and low.price > 0 and (not U.finite(at) or low.at >= at) then
        price, at = low.price, low.at
        -- The game says only that you have a lot among them: "yours" is said when it is that cheap.
        for _, a in ipairs(low.own and F.Trade.owned or {}) do
            own = own or a.id == id and not a.sold and a.price ~= nil and a.price <= price
        end
    end
    local function checked(rows, checkedAt)
        if
            not rows
            or not U.finite(checkedAt)
            or checkedAt > now
            or now - checkedAt > 300
            or U.finite(at) and at > checkedAt
        then
            return
        end
        local first = rows[1]
        if not first then
            price, at, own = nil, checkedAt, nil
        elseif U.finite(first.unit) and first.unit > 0 then
            price, at, own = first.unit, checkedAt, first.own
        end
    end
    local latest = key and F.Trade.prices[key]
    if latest then
        checked(latest.rows, latest.at)
    end
    if deal and deal.key == key then
        checked(deal.rows, deal.verified)
    end
    return price, at, own
end

-- The lowest price of a plain (not gear) item by its ID alone.
local function lowestOf(history, id, now)
    local kind = F.AH.kindOf(id)
    if not kind or kind == "gear" then
        return nil
    end
    return UI.lowestFor(history, U.key(kind, id), id, now)
end

-- The recipes the item is a material of (learned, every material priced), best first: { value,
-- name, low } per unit of the item; low counts the product at its lowest auction house price now
-- instead of its usual one (nil when it has none). At most `limit` of them.
function UI.craftRoutes(id, limit, now)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local unit = F.Crafting.materialCost(history, id)
    now = now or F.Engine.clock()
    local list = {}
    for _, row in ipairs(F.Crafting.profits()) do
        if row.learned and not row.missing then
            local value = F.Market.craftValue(row, id, unit)
            if value and value > 0 then
                local lowValue
                local low = row.out and lowestOf(history, row.out, now)
                if low then
                    local atLow = { value = F.Market.net(low, row.n or 1), cost = row.cost, reagents = row.reagents }
                    lowValue = F.Market.craftValue(atLow, id, unit)
                end
                list[#list + 1] = { value = value, name = row.name, low = lowValue }
            end
        end
    end
    if #list > 1 then
        table.sort(list, function(a, b)
            return a.value > b.value
        end)
    end
    for i = #list, (limit or #list) + 1, -1 do
        list[i] = nil
    end
    return list
end

-- The best recipe the item is a material of: { value, name }, or nil.
function UI.craftRoute(id)
    return UI.craftRoutes(id, 1)[1]
end

-- What disenchanting one brings with each material at its lowest auction house price now (after
-- the cut); nil when it cannot be disenchanted or a likely material has no lowest price.
function UI.disenchantLow(id, now)
    local _, _, quality, level, _, _, _, _, _, _, _, classID = U.itemInfo(id)
    local outcomes = F.Disenchant.outcomes(quality, level, classID)
    if not outcomes then
        return nil
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local total = 0
    for _, o in ipairs(outcomes) do
        local price = lowestOf(history, o[1], now)
        if price then
            total = total + F.Market.net(price, 1) * o[2]
        elseif o[2] >= 0.1 then
            return nil
        end
    end
    return math.floor(total)
end

function UI.chainFor(key, id, advice, now, qty, crafts)
    local c = chainEntry(key)
    local net = advice and (advice.belowFloor and advice.marketNet or advice.net)
    local vendor, post, disenchant = advice and advice.vendor, advice and advice.post, advice and advice.disenchant
    local craft = crafts and crafts[1]
    qty = qty or F.Deals.sellQty(nil, key)
    if
        c.at
        and now >= c.at
        and now - c.at < UI.CHAIN_KEEP
        and c.net == net
        and c.qty == qty
        and c.post == post
        and c.vendor == vendor
        and c.disenchant == disenchant
        and (not crafts or (c.craft == (craft and craft.value) and c.name == (craft and craft.name)))
    then
        return c.chain
    end
    if not crafts then
        craft = UI.craftRoute(id)
    end
    -- The one Sure of the item: the units to sell at the price to post (Deals.sellQty), as the
    -- Demand line, the deal line and Selling -> My items.
    local sure
    if U.finite(post) then
        sure = F.Deals.sureAt(key, post, now)
    end
    -- A minimum above the market only lifts the price posted: the route is judged at the market
    -- (as Market.sellRoutes and the Best column), or a vendor item would read as an auction one.
    local chain = F.Market.chainRoutes({
        auction = net,
        sure = sure,
        post = post,
        vendor = vendor,
        disenchant = disenchant,
        craft = craft,
    })
    c.at, c.net, c.qty, c.chain = now, net, qty, chain
    c.post, c.vendor, c.disenchant = post, vendor, disenchant
    c.craft, c.name = craft and craft.value, craft and craft.name
    return chain
end

local CHAIN_LABELS = {
    auction = "Auction house, after the cut",
    vendor = "Vendor",
    disenchant = "Disenchant (materials)",
    craft = "Craft",
}

local function chainLabel(r)
    local label = L(CHAIN_LABELS[r.route])
    if r.route == "craft" and r.name then
        label = label .. ": " .. r.name
    elseif r.route == "auction" then
        local sure = U.finite(r.sure) and string.format(L("Sure %d%%"), UI.pct(r.sure))
        if U.finite(r.post) then
            -- The price to post and, on the right, what it brings after the cut.
            label = string.format(L("Auction house at %s, after the cut"), U.money(r.post))
        end
        label = label .. " (" .. (sure or L("Sure unknown")) .. ")"
    end
    return label
end

-- The market reference of an item (F.Market.marketReference): its prices of the last 14 days
-- from the player's own scans and from shared (community) scans, apart, with the cheapest of the
-- last own scan. Only the open house's history is read. Kept per item until the house's scan data,
-- the item's last scans or the day change, or UI.REFERENCE_KEEP seconds pass (the age of the last
-- scan decides whether its cheapest says anything of now).
UI.REFERENCE_KEEP = 300
local referenceEntry = itemCache("referenceCache")

function UI.referenceFor(key, h, now)
    local c = referenceEntry(key)
    local day = math.floor(now / 86400)
    local scan = type(h) == "table" and type(h.scan) == "table" and h.scan.at
    local shared = type(h) == "table" and type(h.shared) == "table" and h.shared.at
    if
        c.at
        and now >= c.at
        and now - c.at < UI.REFERENCE_KEEP
        and c.day == day
        and c.scan == scan
        and c.shared == shared
    then
        return c.ref
    end
    local ref = F.Market.marketReference(h, now)
    c.at, c.day, c.scan, c.shared, c.ref = now, day, scan, shared, ref
    return ref
end

local function refPercent(x)
    local p = UI.pct(math.abs(x))
    return (x < 0 and "-" or "+") .. p .. "%"
end

local function sourceText(s)
    if (s.n or 0) == 0 then
        return s.seen and string.format(L("no daily prices yet, seen %s"), UI.age(s.seen)) or L("no data")
    end
    return string.format(
        L("median %s • mean %s • %d d • seen %s"),
        U.money(s.median),
        U.money(s.mean),
        s.n,
        s.seen and UI.age(s.seen) or "-"
    )
end

local UNDER_REASONS = {
    no_current = "Undervalued check: no own scan with a price of the item",
    old_scan = "Undervalued check: your last scan of the item is too old",
    no_reliable = "Undervalued check: no reliable sales data",
}

-- The reference as lines { left, right, r, g, b } (colour of the left text; nil = grey).
function UI.referenceRows(ref)
    local rows = {}
    local function add(left, right, r, g, b)
        rows[#rows + 1] = { left = left, right = right or "", r = r, g = g, b = b }
    end
    local c = ref.current
    if c then
        local right = U.money(c.price)
        if c.units then
            right = right .. " • " .. string.format(L("%d listed"), c.units)
        end
        add(string.format(L("Cheapest in your last scan (%s)"), UI.age(c.at)), right, 0.85, 0.85, 0.85)
        if c.vsMedian then
            add(L("against the 14-day median / mean"), refPercent(c.vsMedian) .. " / " .. refPercent(c.vsMean))
        end
    end
    add(L("Your scans"), sourceText(ref.own))
    add(F.Raw.official(F.Engine.scope()) and "Blizzard" or L("Community"), sourceText(ref.community))
    add(L("External: not available (Undermine Exchange has no documented API for WoW Forever)"), "")
    local parts = {}
    for _, t in ipairs(ref.trends) do
        parts[#parts + 1] = string.format(L("%d d %s (%d)"), t.span, t.change and refPercent(t.change) or "-", t.n or 0)
    end
    add(L("Trend (days with a price)"), table.concat(parts, " • "))
    if ref.disagree then
        add(
            string.format(L("Your scans and the community differ by %d%%: the median is uncertain"), UI.pct(ref.gap)),
            "",
            1,
            0.6,
            0.25
        )
    end
    local u = ref.under
    if u.flagged then
        add(string.format(L("%d%% below the 14-day median (information only)"), UI.pct(1 - u.ratio)), "", 0.25, 1, 0.25)
    elseif u.reason == "few_days" then
        add(string.format(L("Undervalued check: needs %d days of prices, has %d"), u.need, u.days), "")
    elseif UNDER_REASONS[u.reason] then
        add(L(UNDER_REASONS[u.reason]), "")
    end
    return rows
end

local function joinMoney(values)
    local parts = {}
    for _, v in ipairs(values) do
        parts[#parts + 1] = U.money(math.floor(v + 0.5))
    end
    return table.concat(parts, " " .. L("or") .. " ")
end

-- A route in a few words: "Auction at 5g", "Vendor at 75c", "Craft: Smelt Silver".
local function shortLabel(r)
    if r.route == "auction" and U.finite(r.post) then
        return string.format(L("Auction at %s"), U.money(r.post))
    elseif r.route == "vendor" and U.finite(r.value) then
        return string.format(L("Vendor at %s"), U.money(math.floor(r.value + 0.5)))
    end
    return chainLabel(r)
end

-- The recommendation: the best route of the production chain, and the routes within 3% of it
-- ("A or B": either is as good; then the item is a close call and the reason is shown).
local function recommendation(chain)
    local best = chain and chain.routes[1]
    if not best or best.unlikely then
        -- Only the auction house is left, and it is unlikely to sell: nothing to recommend.
        return nil, nil, best and best.route, best
    end
    local names = { shortLabel(best) }
    for i = 2, #chain.routes do
        local r = chain.routes[i]
        if r.value >= best.value * 0.97 then
            names[#names + 1] = shortLabel(r)
        end
    end
    return table.concat(names, " " .. L("or") .. " "), best.value, best.route, best, #names > 1
end

-- The newest sale of the item in the character's journal (its last 500 entries).
local function lastSale(key)
    local journal = F.Engine.char().journal
    for i = #journal, 1, -1 do
        local e = journal[i]
        if e.kind == "sell" and e.key == key and (e.qty or 0) > 0 and (e.amount or 0) > 0 then
            return e
        end
    end
end

-- The client's Sell Price line is for the whole stack.
local SELL_PRICE_LINE = 11 -- Enum.TooltipDataLineType.SellPrice
local function stackOf(data, id)
    -- A row of My items shows the units it holds, as the bag's own tooltip of the stack does.
    if U.finite(UI.tooltipCount) and UI.tooltipCount > 1 then
        return math.floor(UI.tooltipCount)
    end
    if type(data) ~= "table" or type(data.lines) ~= "table" then
        return 1
    end
    local kind = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.SellPrice or SELL_PRICE_LINE
    for _, l in ipairs(data.lines) do
        -- In an instance the Sell Price line's price may be secret: the stack then counts as one item.
        if
            type(l) == "table"
            and not F.Compat.secret(l.type)
            and l.type == kind
            and U.finite(l.price)
            and l.price > 0
        then
            local unit = F.AH.clientVendorPrice(id) or select(11, U.itemInfo(id))
            if U.finite(unit) and unit > 0 then
                return math.max(1, math.floor(l.price / unit + 0.5))
            end
        end
    end
    return 1
end

-- Bind types the auction house never takes: bind on pickup, quest, heirloom, warband.
local NEVER_AUCTIONED = { [1] = true, [4] = true, [7] = true, [8] = true }

-- A bind-on-equip piece can be traded until the player wears this copy.
local function boundCopy(data)
    if type(data) ~= "table" or type(data.lines) ~= "table" then
        return false
    end
    for _, l in ipairs(data.lines) do
        local text = type(l) == "table" and l.leftText
        if
            type(text) == "string"
            and not F.Compat.secret(text)
            and text ~= ""
            and (text == ITEM_SOULBOUND or text == ITEM_ACCOUNTBOUND or text == ITEM_BNETACCOUNTBOUND)
        then
            return true
        end
    end
    return false
end

function UI.neverAuctioned(data, id)
    return NEVER_AUCTIONED[select(14, U.itemInfo(id))] or boundCopy(data)
end

-- Item tooltip, in this order (each part only when it has something to say):
--   header       FOREVER FLIP: the house the prices are for
--   Selling      vendor, lowest and median auction prices, craft and disenchant values (and what
--                they bring at the lowest prices now), the best and worst time to buy, and the
--                recommendation (the production chain's best route), then a deal on the list now
--   Demand       the last scan, sales a day, purchases seen, Sure at the post price
--   References   community data, the 14-day median / mean, trends
--   situational  your stock and auctions
function UI.listingTooltip(tooltip, view)
    local entry = view.listing
    local t = UI.tipRecorder()
    local function line(name, value)
        if value then
            tipLine(t, "  " .. L(name), value, 0.85, 0.85, 0.85)
        end
    end
    if entry.through then
        line("Price each", U.exactMoney(entry.price))
        line("Available", tostring(entry.count))
        line("Up to", tostring(entry.through))
        line("Running total", U.exactMoney(entry.values[4]))
    elseif entry.lot then
        line("Seller", entry[4])
        line("Time left", entry[5])
        line("Available", tostring(entry.count))
        if entry.bid then
            line("Current bid", U.exactMoney(entry.bid.current))
            line("Next bid", U.exactMoney(entry.bid.bid))
        end
        line("Buyout", entry.price and U.exactMoney(entry.price) or L("Bid only"))
        t:AddLine(UI.C.dim .. L("Each bid or buyout is for one auction.") .. "|r")
    else
        line("Price", entry.price > 0 and U.exactMoney(entry.price) or L("Bid only"))
        line("Available", tostring(entry.count))
    end
    if view.qty and view.cost and entry.through then
        t:AddLine(TIP_HEAD .. L("Your order") .. "|r")
        line("Quantity", tostring(view.qty))
        line("Avg each", UI.averageCost(view, U.exactMoney))
        line(view.quoted and "Final total" or "Estimated total", U.exactMoney(view.cost))
    end
    UI.tipBlock(tooltip, t.calls, UI.houseName())
end

local function offerLines(view, section, line)
    section(view.mode == "vendor" and "To vendor" or "Deals")
    line("Avg each", UI.averageCost(view, U.exactMoney))
    line("Total", U.exactMoney(view.cost), string.format(L("%d units"), view.qty))
    if view.review then
        line("Status", L("Review only"))
    elseif view.quoted then
        line("Final total", U.exactMoney(view.buyCost), string.format(L("%d units"), view.buyQty))
        line("Final average", UI.averageCost({ qty = view.buyQty, cost = view.buyCost }, U.exactMoney))
    elseif view.buyQty == 0 then
        line("Available to buy", string.format(L("%d units"), 0))
    elseif view.buyQty and (view.qty ~= view.buyQty or view.cost ~= view.buyCost) then
        line("Available to buy", U.exactMoney(view.buyCost), string.format(L("%d units"), view.buyQty))
    end
end

UI.TIP_KEEP = 2
function UI.common.tooltipWriters(tooltip, heading)
    local function section(title)
        tooltip:AddLine(heading .. L(title) .. "|r")
    end
    local function grey(s)
        return UI.C.dim .. s .. "|r"
    end
    -- The name on the left, everything about it on the right (a note in grey before the value).
    local function line(label, right, note)
        right = right or ""
        if note and note ~= "" then
            right = grey("(" .. note .. ")") .. (right ~= "" and ("  " .. right) or "")
        end
        tipLine(tooltip, "  " .. L(label), right, 0.85, 0.85, 0.85)
    end
    return section, grey, line
end

function UI.common.tipTrend(tooltip, h, now, ref, grey, line)
    -- The usual price against the long 30-day one (Market.longTrend), once it is a week old.
    local trend, ratio, long = F.Market.longTrend(h, now)
    if trend then
        line("30-day price", U.money(long) .. "  " .. grey(refPercent(ratio - 1)))
    end
    if trend == "peak" then
        tipLine(
            tooltip,
            "  "
                .. string.format(
                    L("%d%% above its 30-day price: a peak, buying to resell is riskier"),
                    UI.pct(ratio - 1)
                ),
            "",
            1,
            0.6,
            0.25
        )
    elseif trend == "dip" then
        tipLine(
            tooltip,
            "  "
                .. string.format(
                    L("%d%% below its 30-day price: a dip, cheap to buy, sell without hurry"),
                    UI.pct(1 - ratio)
                ),
            "",
            0.25,
            1,
            0.25
        )
    end
    if ref.disagree then
        tipLine(
            tooltip,
            "  "
                .. string.format(
                    L("Your scans and the community differ by %d%%: the median is uncertain"),
                    UI.pct(ref.gap)
                ),
            "",
            1,
            0.6,
            0.25
        )
    end
    if ref.under.flagged then
        tipLine(
            tooltip,
            "  " .. string.format(L("%d%% below the 14-day median (information only)"), UI.pct(1 - ref.under.ratio)),
            "",
            0.25,
            1,
            0.25
        )
    end
end

function UI.common.tipGearDemand(key, now, market, at, section, line)
    -- Gear with no scan data of its own (one ending nobody sells now): Est./day and Sure of its
    -- other endings, else of gear of about the same price, as My items shows them (~).
    local item = U.parseKey(key)
    local other = item and item.kind == "gear" and F.Deals.siblingEstimate(key, now)
    if not other and item and item.kind == "gear" and U.finite(at) and at > 0 then
        other = F.Deals.peerEstimate(at, now)
    end
    if other then
        section("Demand")
        line("Your last scan", U.finite(market.scannedAt) and UI.age(market.scannedAt) or L("none yet"))
        local from = other.peers and string.format(L("%d gear items of about this price"), other.n or 0)
            or string.format(L("%d other versions"), other.n or 0)
        line("Estimated sales / day", "~" .. UI.perDayText(other.perDay or 0), from)
        if U.finite(at) then
            line(
                "Sure",
                string.format(
                    L("Sells at %s - %s"),
                    U.money(at),
                    U.finite(other.sure) and (L("Sure") .. " ~" .. UI.pct(other.sure) .. "%") or L("Sure unknown")
                ),
                from
            )
        end
    end
end

function UI.common.tipStock(tooltip, section, sale, position, onSale, onSalePrice)
    if (position and position.qty > 0) or onSale > 0 or sale then
        section("Yours")
        if sale then
            tipLine(
                tooltip,
                "  " .. L("Your last sale"),
                UI.C.dim
                    .. "("
                    .. UI.age(sale.at)
                    .. ", "
                    .. L("after the cut")
                    .. ")|r  "
                    .. string.format(L("%s each"), U.money(math.floor(sale.amount / sale.qty))),
                0.5,
                0.8,
                1
            )
        end
        if position and position.qty > 0 then
            tipLine(
                tooltip,
                "  " .. L("You hold"),
                string.format(L("%d, paid %s each"), position.qty, U.money(math.floor(position.cost / position.qty)))
                    .. (
                        (position.lost or 0) > 0
                            and (" " .. string.format(L("(%s lost on reposts)"), U.money(position.lost)))
                        or ""
                    ),
                0.5,
                0.8,
                1
            )
        end
        if onSale > 0 then
            tipLine(
                tooltip,
                "  " .. L("On sale by you"),
                string.format(L("%d at %s"), onSale, onSalePrice and U.money(math.floor(onSalePrice)) or "?"),
                0.5,
                0.8,
                1
            )
        end
    end
end

function UI.tooltipLines(tooltip, data)
    if not F.db or not F.db.settings.tooltipPrices or not tooltip.GetItem then
        return
    end
    local prefs = F.db.settings
    if prefs.tooltipShift and not (IsShiftKeyDown and IsShiftKeyDown()) then
        return
    end
    -- Retail 12 hides some tooltips' items (in combat, among others): a secret link cannot be read.
    local link = F.Compat.tooltipLink(tooltip, data)
    if type(link) ~= "string" then
        return
    end
    local id = tonumber(link:match("item:(%d+)"))
    local key = id and F.AH.keyFor(id, link)
    local row, view = UI.rowTip, nil
    if
        row
        and row.id == id
        and tooltip == GameTooltip
        and (not tooltip.GetOwner or tooltip:GetOwner() == row.owner)
    then
        key = row.key
        view = rawget(row.owner, "dealView")
        if view and view.listing and view.key == key then
            UI.listingTooltip(tooltip, view)
            return
        end
        if view and (not view.deal or view.deal.key ~= key) then
            view = nil
        end
    end
    if not key then
        return
    end
    -- Different bag slots can have the same item link but different counts or binding.
    local stack = prefs.tooltipSelling ~= false and stackOf(data, id) or 1
    local worn = boundCopy(data)
    local scope, owner = F.Engine.scope(), F.Engine.owner()
    local sameHouse = not F.Deals.scope or F.Deals.scope == scope
    view = sameHouse and view or nil
    local deal = view and view.deal or sameHouse and F.Deals.get(key, "all") or nil
    local version = F.Engine.version
    local moment = GetTime and GetTime() or F.Engine.clock()
    local kept = UI.tipCache
    if
        kept
        and kept.link == link
        and kept.key == key
        and kept.stack == stack
        and kept.worn == worn
        and kept.scope == scope
        and kept.owner == owner
        and kept.version == version
        and kept.view == view
        and kept.deal == deal
        and kept.moneyStyle == prefs.moneyStyle
        and kept.check == F.Trade.prices[key]
        and kept.language == F.Locale.current
        and kept.accent == prefs.accent
        and moment - kept.at < UI.TIP_KEEP
        and moment >= kept.at
        and F.Engine.clock() < kept.expires
    then
        UI.tipBlock(tooltip, kept.calls, kept.house, kept.colour)
        return
    end
    UI.tipCache = nil
    local market = F.Data.market(F.db, scope)
    local h = market.history[key]
    if type(h) ~= "table" then
        h = nil
    end
    local position = F.Engine.char().positions[key]
    local onSale, onSalePrice = ownSelling(key)
    local usual, usualAt, sharer = F.Market.usual(h)
    -- The same sum as the Sell page and its Best column (F.Trade.quote).
    local quote = F.Trade.quote(key, id)
    local advice = quote and quote.best and quote or nil
    local lastSold = lastSale(key)
    local now = F.Engine.clock()
    local stale, expires = UI.staleData(now)
    local imported = prefs.tooltipSelling ~= false and (not usual or stale ~= nil) and UI.localHistory(key, h, now)
    if not view and not imported and not usual and not position and onSale == 0 and not advice and not lastSold then
        return
    end
    if
        stale ~= nil
        and not (
            view
            and view.verified
            and view.verified <= now
            and now - view.verified <= F.Deals.FRESH
            and U.finite(view.cost)
            and (view.qty or 0) > 0
        )
    then
        staleWarning(tooltip, stale or nil, imported)
        return
    end
    local bound = worn or UI.neverAuctioned(nil, id)
    -- The lines are collected first and written by UI.tipBlock, between rules sized to them.
    local target = tooltip
    tooltip = UI.tipRecorder()
    local section, grey, line = UI.common.tooltipWriters(tooltip, TIP_HEAD)
    local house, colour = UI.houseName()
    if stale ~= nil then
        offerLines(view, section, line)
        UI.tipBlock(target, tooltip.calls, house, colour)
        staleWarning(target, stale or nil, imported)
        return
    end

    if prefs.tooltipSelling ~= false then
        section("Selling")
        local vendor, vendorHow = advice and advice.vendor, advice and advice.vendorHow
        -- The item data prices some items no merchant buys (Retail's unread Fated Fortune Card, or one
        -- a merchant was seen refusing): AH.vendorPrice says so, and the tooltip with it.
        local noMerchant = false
        if not vendor then
            local how
            vendor, how = F.AH.vendorPrice(id, true)
            noMerchant = not vendor and how == "seen"
            vendorHow = vendorHow or how
        end
        if noMerchant then
            line("Vendor price", L("not bought by merchants"))
        elseif vendor then
            -- The client's item data is what merchants pay (AH.vendorPrice); a note only when a merchant
            -- was seen paying another price for it.
            local client = vendorHow == "seen" and F.AH.clientVendorPrice(id)
            -- For the whole stack, as the game's Sell Price line.
            local notes = {}
            if stack > 1 then
                notes[#notes + 1] = string.format("%d x %s", stack, U.money(vendor))
            end
            if client and client ~= vendor then
                notes[#notes + 1] = string.format(L("a merchant paid this; item data says %s"), U.money(client))
            end
            line("Vendor price", U.money(vendor * stack), #notes > 0 and table.concat(notes, ", ") or nil)
        end
        if imported then
            line("Auctionator median low", U.money(imported.reference))
        end
        local low, lowAt, lowOwn = UI.lowestFor(market.history, key, id, now, deal)
        if low then
            line("Lowest AH price", U.exactMoney(low), UI.age(lowAt) .. (lowOwn and (", " .. L("yours")) or ""))
        end
        if usual then
            -- Keep the price in the right column, even with a long source
            -- name or localized timestamp. Never wrap both into the label.
            line("Median AH price", U.money(usual), UI.age(usualAt))
            if sharer then
                local source = F.Raw.siteQuote(scope, key, h, now) and L("Site")
                    or sharer == "community" and L("Community")
                    or sharer
                tooltip:AddLine("    " .. grey(L("shared by") .. " " .. source), 1, 1, 1, true)
            end
            if stack > 1 then
                line("Whole stack", U.money(usual * stack), string.format("%d x %s", stack, U.money(usual)))
            end
            -- What buyers really paid, when it is well under the asking prices: a resale on Deals
            -- counts on this one (Deals.resaleCap), not on the median.
            local cap = F.Market.saleCap(h)
            if cap and cap < usual * 0.9 then
                line("Sales reach", U.money(cap), L("buyers paid less than asked"))
            end
        elseif advice and advice.why == "similar" and U.finite(advice.post) then
            -- No price of its own: the one its other versions sell at, as the Sell page suggests.
            line("Median AH price", U.money(advice.post), L("other versions"))
        end
    end
    if prefs.tooltipWarnings ~= false then
        for _, warning in ipairs(UI.warningLines(h, now)) do
            tipLine(tooltip, "  " .. warning, "", 1, 0.6, 0.25)
        end
    end
    local crafts = UI.craftRoutes(id, 3, now)
    if #crafts > 0 then
        local values, lows, lower = {}, {}, false
        for _, c in ipairs(crafts) do
            values[#values + 1] = c.value
            if c.low then
                lows[#lows + 1] = c.low
                lower = lower or c.low < c.value
            end
        end
        line("Craft", joinMoney(values), #crafts == 1 and crafts[1].name or nil)
        if lower then
            tipLine(tooltip, "    " .. grey(L("AH lower price")), joinMoney(lows))
        end
    end
    local de = advice and advice.disenchant
    if de then
        line("Disenchant", U.money(de))
        local deLow = UI.disenchantLow(id, now)
        if deLow and deLow < de then
            tipLine(tooltip, "    " .. grey(L("AH lower price")), U.money(deLow))
        end
    end
    local timing = h and F.Market.timing(h, now)
    if prefs.tooltipTimes ~= false and timing and timing.ready and timing.spread >= 0.05 then
        tooltip:AddLine(" ")
        line("Best time for buy", slotName(timing.low))
        line("Worst time for buy", slotName(timing.high) .. string.format(" (+%d%%)", UI.pct(timing.spread)))
    end
    -- The deal list is the last open house's (as ForeverFlipAPI.GetDeal): once a neutral house
    -- closes, its deals are not on sale at the faction house the prices above come from.
    -- One recommendation, with its reason. A resale on Deals sets the auction price: once its lots
    -- are bought, its exit is what the Sell page will suggest (both Market.postPrice).
    local flip
    if view then
        flip = deal.mode == "flip" and not deal.review and deal or nil
    else
        flip = F.Deals.route(deal, "flip") or F.Deals.route(deal, "median")
    end
    -- Stock already in the bags is priced as the Sell page posts it: the deal's price holds only
    -- once its lots are bought, which its own line says.
    local ok, bags = pcall(F.Trade.bagCount, key)
    if not view and ok and (tonumber(bags) or 0) > 0 then
        flip = nil
    end
    local chainAdvice, why = advice, nil
    if flip and U.finite(flip.exit) then
        local at = F.Market.advice(id, key, h, flip.exit)
        if at and advice then
            chainAdvice = setmetatable({ net = at.auction, post = flip.exit, belowFloor = false }, { __index = advice })
        end
        why = UI.exitWhy(flip, h)
    elseif advice and advice.post then
        if advice.belowFloor then
            why = UI.C.dim .. UI.quoteWhy(advice) .. "|r"
        else
            why = UI.priceWhy(advice.post, advice.why, advice.cheapest, h)
                or (advice.why and UI.C.dim .. UI.quoteWhy(advice) .. "|r")
        end
    end
    local sellQty = F.Deals.sellQty(flip, key)
    local best, _, bestRoute, bestEntry, close = recommendation(UI.chainFor(key, id, chainAdvice, now, sellQty, crafts))
    if view and U.finite(view.cost) and (view.qty or 0) > 0 then
        offerLines(view, section, line)
        if view.exit > 0 then
            line("Sells at", U.exactMoney(view.exit), view.preview and L("Check Sure") or nil)
        end
        if view.mode == "flip" and view.perDay then
            line("Estimated sales / day", view.perDay, view.rateSource)
            if view.siteDemand then
                tipLine(tooltip, " ", grey(UI.siteDemandNote()))
            end
        end
        if not view.review and (view.mode == "vendor" or view.mode == "flip") then
            line("Sure", view.approx and view.sure and ("~" .. UI.pct(view.sure) .. "%") or UI.sureText(view.sure))
            if view.mode == "flip" then
                local sure, parts = F.Deals.sureAt(key, view.exit, now)
                local war = UI.warNote(sure, parts)
                if war then
                    tooltip:AddLine("  " .. UI.C.warn .. war .. "|r")
                end
            end
        end
    elseif deal and U.finite(deal.cost) and (deal.qty or 0) > 0 then
        -- The price of one unit of the lots the deal buys: its count and profit are on the row, and
        -- the one Sure is under Demand.
        local each = math.floor(deal.cost / deal.qty + 0.5)
        local dearest = U.finite(deal.maxUnit) and deal.maxUnit > each and deal.maxUnit or nil
        tipLine(
            tooltip,
            "  " .. L("Deal lots, price each"),
            U.money(each) .. (dearest and " " .. grey(string.format(L("(dearest %s)"), U.money(dearest))) or ""),
            0.25,
            1,
            0.25
        )
    end
    if not view and prefs.tooltipRecommendation ~= false and best then
        -- "Auction at 5g"; the reason only when another route pays nearly as much.
        tipLine(tooltip, "  " .. L("Recommendation"), TIP_GOLD .. best .. "|r", 0.9, 0.72, 0.3)
        if close and bestRoute == "auction" and why then
            tooltip:AddLine("    " .. why, 1, 1, 1, true)
        end
    elseif not view and prefs.tooltipRecommendation ~= false and bestEntry and bestEntry.unlikely then
        tipLine(tooltip, "  " .. L("Recommendation"), TIP_GOLD .. L("hold, nothing sells now") .. "|r", 0.9, 0.72, 0.3)
        tooltip:AddLine(
            "    "
                .. grey(
                    string.format(
                        L("At %s the auction house is unlikely to sell (Sure %d%%): wait for buyers or a lower price."),
                        U.money(bestEntry.post or 0),
                        UI.pct(bestEntry.sure or 0)
                    )
                ),
            1,
            1,
            1,
            true
        )
    end
    if h and not bound and prefs.tooltipDemand ~= false then
        section("Demand")
        line("Your last scan", U.finite(market.scannedAt) and UI.age(market.scannedAt) or L("none yet"))
        local at = view and view.exit or chainAdvice and chainAdvice.net and chainAdvice.post or usual
        if at and not view then
            local s = F.Deals.rateOf(key, h, at, now, sellQty)
            -- The sample behind Est./day and Sure; below the thresholds the reason, not a number.
            local q = F.Market.quality(h, at, now)
            -- The same number as the Deals column (UI.perDayText); "~" and the reason while it rests
            -- on too few scans.
            if s.sibling then
                local from = s.peers and L("%d gear items of about this price") or L("%d other versions")
                line("Estimated sales / day", "~" .. UI.perDayText(s.perDay), string.format(from, s.sibling))
            elseif s.known then
                line("Estimated sales / day", UI.perDayText(s.perDay, q, s), UI.rateSource(s))
                if s.siteAt then
                    tipLine(tooltip, " ", grey(UI.siteDemandNote()))
                end
                if not q.reliable then
                    tipLine(tooltip, " ", grey(UI.qualityReason(q)))
                end
            else
                line("Estimated sales / day", L("not measured yet (needs two scans)"))
            end
            local e = F.Market.saleEvidence(h, math.floor(at * 0.85))
            line(
                "Recent sales",
                e and string.format(L("%d (%d units)"), e.buys, math.floor(e.units + 0.5)) or L("none seen")
            )
            -- The one Sure of the item at the recommended price (Deals.sureAt).
            local sure, approx = F.Deals.sureOf(key, at, sellQty, now)
            local text = L("Sure unknown")
            if sure then
                text = L("Sure") .. " " .. (approx and ("~" .. UI.pct(sure) .. "%") or UI.sureText(sure))
            end
            line("Sure", string.format(L("Sells at %s - %s"), U.money(at), text))
            local _, parts = F.Deals.sureAt(key, at, now)
            local war = UI.warNote(sure, parts)
            if war then
                tooltip:AddLine("  " .. UI.C.warn .. war .. "|r")
            end
        elseif view and view.mode == "flip" and at and at > 0 then
            local evidence = F.Market.saleEvidence(h, math.floor(at * 0.85))
            line(
                "Recent sales",
                evidence and string.format(L("%d (%d units)"), evidence.buys, math.floor(evidence.units + 0.5))
                    or L("none seen")
            )
        end
    end
    local ref = h and not bound and UI.referenceFor(key, h, now)
    if ref and prefs.tooltipReferences ~= false then
        section("References")
        local c = ref.community
        line(
            "Community data",
            (c.n or 0) > 0 and string.format(L("median %s • %d d"), U.money(c.median), c.n) or L("no data")
        )
        local all = ref.combined
        if (all.n or 0) > 0 then
            line("14-day median / mean", U.money(all.median) .. " / " .. U.money(all.mean))
        end
        local parts = {}
        for _, t in ipairs(ref.trends) do
            parts[#parts + 1] = t.change and refPercent(t.change) or "-"
        end
        line("Trend 3d / 7d / 14d", table.concat(parts, " / "))
    end
    if h and not bound and prefs.tooltipChart ~= false then
        -- The model's sparkline under the trend: the last 14 days' prices as small bars, drawn with
        -- the game's plain white texture tinted the model's violet, bottom-aligned on the line.
        local spark = UI.tipSpark((F.Market.rangePrices(h, now, "month")))
        if spark then
            tipLine(tooltip, " ", spark, 1, 1, 1)
        end
    end
    if ref then
        UI.common.tipTrend(tooltip, h, now, ref, grey, line)
    end
    if not h and not bound and prefs.tooltipDemand ~= false then
        UI.common.tipGearDemand(
            key,
            now,
            market,
            chainAdvice and chainAdvice.post or advice and advice.post,
            section,
            line
        )
    end
    if prefs.tooltipStock ~= false then
        UI.common.tipStock(tooltip, section, lastSold, position, onSale, onSalePrice)
    end
    UI.tipCache = {
        key = key,
        link = link,
        stack = stack,
        worn = worn,
        scope = scope,
        owner = owner,
        version = version,
        view = view,
        deal = deal,
        moneyStyle = prefs.moneyStyle,
        check = F.Trade.prices[key],
        language = F.Locale.current,
        accent = prefs.accent,
        at = moment,
        expires = expires,
        calls = tooltip.calls,
        house = house,
        colour = colour,
    }
    UI.tipBlock(target, tooltip.calls, house, colour)
end

-- The market warnings of an item (F.Market.warnings) as lines of a tooltip.
function UI.warningLines(h, now)
    local w, lines = F.Market.warnings(h, now), {}
    if w.flood then
        lines[#lines + 1] = string.format(L("Flooded: %d listed, usually %d"), w.flood.units, w.flood.usual)
    end
    if w.crowd then
        lines[#lines + 1] = string.format(L("%d sellers, usually %d: expect undercuts"), w.crowd.sellers, w.crowd.usual)
    end
    if w.drop then
        lines[#lines + 1] =
            string.format(L("Price fell %d%% since the scan before"), UI.pct(1 - w.drop.now / w.drop.was))
    end
    return lines
end

function UI.tooltips()
    if UI.tooltipHooked then
        return
    end
    UI.tooltipHooked = true
    local function safe(tooltip, data)
        local ok, err = pcall(UI.tooltipLines, tooltip, data)
        if not ok and F.Engine.report then
            F.Engine.report("tooltip: " .. tostring(err))
        end
    end
    if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if tooltip == GameTooltip or tooltip == ItemRefTooltip then
                safe(tooltip, data)
            end
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetItem", safe)
    end
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.joinMoney = joinMoney
UI.common.lastSale = lastSale
UI.common.lowestOf = lowestOf
UI.common.ownSelling = ownSelling
UI.common.refPercent = refPercent
UI.common.stackOf = stackOf
UI.common.tipLine = tipLine
UI.common.recommendation = recommendation
