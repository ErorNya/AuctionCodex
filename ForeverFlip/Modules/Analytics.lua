-- Analytics for speculation: own results (profit per day, return, hit rate, turnover) and the
-- market seen by the full scans (liquid items, gaps below the usual price, price moves).
local F = ForeverFlip
local U = F.Util
local A = {}
F.Analytics = A

local DAY = 86400

-- Positions bought for the player's own use: shopping-list items (crafting materials) and gear
-- bought to disenchant. Post next bought never offers them and only a sale takes a position out,
-- so once used they would stay "stock" for good.
local OWN_USE = { shop = true, disenchant = true }

local function char()
    return F.Engine.char()
end

-- nil means the player, true every character here, a full owner key one character.
-- Split at the final dash: a different realm may start with this realm's name.
local function onRealm(owner, realm)
    return type(owner) == "string" and owner:match("^(.*)%-[^%-]+$") == realm
end

function A.characters(scope)
    if not scope then
        local owner = F.Engine.owner()
        return { { owner = owner, name = owner:match("[^%-]+$"), data = char() } }
    end
    local realm, out = F.Engine.realmName(), {}
    for owner, c in pairs(F.db.chars or {}) do
        if (scope == true or scope == owner) and onRealm(owner, realm) and type(c) == "table" then
            out[#out + 1] = { owner = owner, name = owner:match("[^%-]+$"), data = c }
        end
    end
    table.sort(out, function(a, b)
        return a.owner < b.owner
    end)
    return out
end

-- Never run repairs or build missing caches on another character's saved tables.
function A.lots(c, scope)
    if not scope then
        return F.Data.lots(c)
    end
    if type(c.lots) == "table" and c.lotsJoined == 1 then
        return c.lots
    end
    return F.Data.lots({ journal = c.journal, lots = U.copy(c.lots), lotSeq = c.lotSeq })
end

-- Footers use the same stock valuation as the player's trade summary. They do
-- not need to rebuild and sort item charts on every scroll of the Journal.
function A.summary(days, scope)
    if not scope then
        return F.Trade.summary(days)
    end
    local total = { spent = 0, earned = 0, profit = 0, sales = 0, buys = 0, held = 0 }
    for _, who in ipairs(A.characters(scope)) do
        local row = F.Trade.summary(days, who.data)
        for field in pairs(total) do
            total[field] = total[field] + row[field]
        end
    end
    return total
end

-- Journal kinds of a post that came back: `amount` is the deposit (and cancel fee) lost.
local LOSS = { expired = true, cancel = true, ["return"] = true }

-- The start of the local calendar day holding `now` (the player's midnight, not UTC's) and the
-- start of the next one. date("*t") gives the local clock; the hours, minutes and seconds past
-- midnight are taken off. The next day starts at the midnight before the noon 36 hours later, so a
-- 23- or 25-hour day (summer time) still ends at the next local midnight.
local function midnight(now)
    local t = date("*t", now)
    return now - ((t.hour or 0) * 3600 + (t.min or 0) * 60 + (t.sec or 0))
end

function A.dayStart(now)
    now = math.floor(now or F.Engine.clock())
    local start = midnight(now)
    return start, midnight(start + 36 * 3600)
end

-- Adds one journal entry to a day's totals, as Data's daily records do (Data.addDay).
local function addEntry(d, e)
    if e.kind == "buy" then
        d.spent, d.buys = d.spent + (e.amount or 0), d.buys + 1
    elseif e.kind == "sell" or e.kind == "vendor" then
        local profit = e.profit or 0
        d.earned, d.profit, d.sales = d.earned + (e.amount or 0), d.profit + profit, d.sales + 1
        d.cost = d.cost + ((e.amount or 0) - profit)
        d.wins = d.wins + (profit > 0 and 1 or 0)
        if e.kind == "vendor" then
            d.vendor = d.vendor + profit
        else
            d.auction = d.auction + profit
        end
    elseif LOSS[e.kind] and U.finite(e.profit) then
        d.profit = d.profit + e.profit
    end
end

-- Own results over `days` days: totals, per-day profit, return, hit rate and the best and worst
-- items. Profit is booked when a sale is recorded (cost of the units sold is subtracted), and when
-- a deposit or fee is lost with none of the item in stock.
-- `days` 1 is Today: the local calendar day so far (from local midnight), worked out from the
-- journal. The daily records are kept by UTC day, which for a player away from UTC starts hours
-- off; 7 and 30 days still use them (they outlive the 500-entry journal).
local function recordItem(byItem, e, sale, profit)
    local item = byItem[e.key]
    if not item then
        item = { key = e.key, name = e.name, profit = 0, sales = 0, earned = 0 }
        byItem[e.key] = item
    end
    item.profit, item.sales = item.profit + profit, item.sales + (sale and (e.qty or 1) or 0)
    item.earned = item.earned + (sale and (e.amount or 0) or 0)
end

local function rankItems(byItem)
    local items = {}
    for _, item in pairs(byItem) do
        items[#items + 1] = item
    end
    table.sort(items, function(a, b)
        if a.profit ~= b.profit then
            return a.profit > b.profit
        end
        return a.key < b.key
    end)
    -- Every item of the period, best first (Analytics, My results); its return is the profit
    -- against what the units sold had cost, nil without a sale.
    for _, item in ipairs(items) do
        local cost = item.earned - item.profit
        item.roi = item.sales > 0 and cost > 0 and item.profit / cost or nil
    end
    return items
end

function A.results(days, now, scope, hourFilter)
    days = days or 7
    now = now or F.Engine.clock()
    local characters = A.characters(scope)
    local today = math.floor(now / DAY)
    local r = {
        days = {},
        spent = 0,
        earned = 0,
        profit = 0,
        cost = 0,
        sales = 0,
        wins = 0,
        buys = 0,
        vendor = 0,
        auction = 0,
    }
    for i = 1, days do
        r.days[i] = { day = today - days + i, profit = 0, earned = 0, spent = 0 }
    end
    -- Which day of the period a journal entry belongs to (nil: outside it).
    local function dayIndex(e)
        return math.floor((e.at or 0) / DAY) - (today - days)
    end
    if days == 1 then
        local start, stop = A.dayStart(now)
        r.since = start
        dayIndex = function(e)
            local at = e.at or 0
            return at >= start and at < stop and 1 or nil
        end
        -- Today's chart is by the hour: 24 buckets from local midnight (a 25-hour day puts its
        -- last hour into the 24th).
        r.hours = {}
        for h = 1, 24 do
            r.hours[h] = {
                hour = h - 1,
                profit = 0,
                earned = 0,
                spent = 0,
                sales = 0,
                buys = 0,
                cost = 0,
                wins = 0,
                vendor = 0,
                auction = 0,
            }
        end
        for _, who in ipairs(characters) do
            for _, e in ipairs(who.data.journal or {}) do
                if dayIndex(e) then
                    addEntry(r, e)
                    local h = math.min(24, math.max(1, math.floor(((e.at or 0) - start) / 3600) + 1))
                    addEntry(r.hours[h], e)
                end
            end
        end
        r.days[1].profit, r.days[1].earned, r.days[1].spent = r.profit, r.earned, r.spent
    end
    -- Totals from the daily records (they outlive the 500-entry journal); the best and worst items
    -- from the journal, which is all that names them.
    local byItem, selected = {}, hourFilter and {}
    r.saleHours = {}
    for hour = 0, 23 do
        r.saleHours[hour] = 0
    end
    for _, who in ipairs(characters) do
        local c = who.data
        local daily = days == 1 and {} or scope and F.Data.readDaily(c) or F.Data.daily(c)
        for _, d in ipairs(r.days) do
            local t = daily[d.day]
            if t then
                local spent, earned, profit = t.spent or 0, t.earned or 0, t.profit or 0
                r.spent, r.buys = r.spent + spent, r.buys + (t.buys or 0)
                r.earned, r.profit, r.sales = r.earned + earned, r.profit + profit, r.sales + (t.sales or 0)
                r.cost, r.wins = r.cost + (t.cost or 0), r.wins + (t.wins or 0)
                r.vendor, r.auction = r.vendor + (t.vendor or 0), r.auction + (t.auction or 0)
                d.profit, d.earned, d.spent = d.profit + profit, d.earned + earned, d.spent + spent
            end
        end
        -- Units sold on the auction house per hour of the local day (0-23), for the chart of when
        -- things sell.
        for _, e in ipairs(c.journal or {}) do
            local index = dayIndex(e)
            local d = index and r.days[index]
            if d then
                local sale = e.kind == "sell" or e.kind == "vendor"
                local hour
                if e.kind == "sell" and e.at and date then
                    hour = tonumber(date("%H", e.at))
                    if hour and r.saleHours[hour] then
                        r.saleHours[hour] = r.saleHours[hour] + (e.qty or 1)
                    end
                end
                local profit = sale and (e.profit or 0) or nil
                if LOSS[e.kind] and e.key and U.finite(e.profit) then
                    -- A deposit or fee lost while none of the item was held left its profit at once
                    -- (Data.addCost) and the entry carries that as its profit; one lost on stock joined
                    -- the stock's cost and counts with the sale.
                    profit = e.profit
                end
                if profit and e.key then
                    recordItem(byItem, e, sale, profit)
                    if selected and hour == hourFilter then
                        recordItem(selected, e, sale, profit)
                    end
                end
            end
        end
    end
    r.roi = r.cost > 0 and r.profit / r.cost or nil
    r.hitRate = r.sales > 0 and r.wins / r.sales or nil
    r.perDay = r.profit / days
    local items = rankItems(byItem)
    r.items = items
    if selected then
        r.selectedItems, r.selectedHour = rankItems(selected), hourFilter
    end
    r.best, r.worst = {}, {}
    for i = 1, math.min(3, #items) do
        if items[i].profit > 0 then
            r.best[#r.best + 1] = items[i]
        end
    end
    for i = #items, math.max(1, #items - 2), -1 do
        if items[i].profit < 0 then
            r.worst[#r.worst + 1] = items[i]
        end
    end
    -- Money in stock and how long sold items took to sell (from the item statistics).
    local held, stale, daysSum, sold = 0, 0, 0, 0
    for _, who in ipairs(characters) do
        local c = who.data
        for key, p in pairs(c.positions or {}) do
            if not OWN_USE[p.mode] then
                held = held + (p.cost or 0)
                local s = c.stats and c.stats[key]
                if p.since and now - p.since > 3 * DAY and not (s and s.lastSale and s.lastSale >= p.since) then
                    stale = stale + (p.cost or 0)
                end
            end
        end
        for _, s in pairs(c.stats or {}) do
            daysSum, sold = daysSum + (s.days or 0), sold + (s.sold or 0)
        end
    end
    r.held, r.stale = held, stale
    r.avgDays = sold > 0 and daysSum / sold or nil
    -- Turnover: money returned by sales per day against the money in stock.
    r.turnover = held > 0 and (r.earned / days) / held or nil
    return r
end

-- The way a lot came and is dealt (F.STRATEGIES ids), as the Journal and the strategy results name
-- it: "craft" or "disenchant" (the products of a chain, T21, or stock bought to disenchant), "bid"
-- (won with a bid), "median" (a market reset), "vendor" (bought for a merchant) or "flip" (bought
-- for resale; also purchases made elsewhere).
function A.lotKind(lot)
    if lot.chain then
        local first = lot.events and lot.events[1]
        return first and first.source == "disenchant" and "disenchant" or "craft"
    end
    if lot.bid then
        return "bid"
    end
    if lot.strategy == "median" or lot.strategy == "transfer" or lot.strategy == "level" then
        return lot.strategy
    end
    if lot.mode == "disenchant" then
        return "disenchant"
    end
    return lot.mode == "vendor" and "vendor" or "flip"
end

-- What each way of trading really earned with the lots bought in the last `days` days (1: today
-- from local midnight): money spent, units sold of those bought, money back after the cut, deposits
-- lost, the profit of the units that are gone (what they brought, less what they cost and the
-- deposits), the money still in unsold units, and how long a lot took to sell out. The pages'
-- Profit and Sure are forecasts; this is what the purchases of each strategy turned into.
-- Shopping-list purchases (own use) are left out. A list in F.STRATEGIES order, strategies with a
-- purchase only: { id, label, lots, qty, sold, spent, received, lost, profit, held, roi, days,
-- perDay (return a day on the money of the units gone) }.
function A.strategies(days, now, scope)
    days = days or 7
    now = now or F.Engine.clock()
    -- Match the overview's calendar buckets, including the local midnight for Today.
    local stop = (math.floor(now / DAY) + 1) * DAY
    local since = stop - days * DAY
    if days == 1 then
        since, stop = A.dayStart(now)
    end
    local by = {}
    for _, who in ipairs(A.characters(scope)) do
        for _, lot in ipairs(A.lots(who.data, scope)) do
            local at = lot.at or 0
            if at >= since and at < stop and lot.mode ~= "shop" and (lot.qty or 0) > 0 then
                local id = A.lotKind(lot)
                local s = by[id]
                if not s then
                    s = { id = id, lots = 0, qty = 0, sold = 0, spent = 0, received = 0, lost = 0, used = 0, held = 0 }
                    s.closedDays, s.closed = 0, 0
                    by[id] = s
                end
                local qty, left = lot.qty, math.max(0, lot.left or 0)
                -- Round the removed share once per lot as in Data.takePosition. Keep the
                -- remaining copper with the stock before combining different owners.
                local cost = lot.cost or 0
                local used = math.floor(cost * (qty - left) / qty + 0.5)
                s.lots, s.qty, s.sold = s.lots + 1, s.qty + qty, s.sold + (lot.sold or 0)
                s.spent = s.spent + cost
                -- Units made into other items took their share of the cost along.
                s.received = s.received + (lot.received or 0) + (lot.convertedCost or 0)
                s.lost = s.lost + (lot.lost or 0)
                s.used = s.used + used
                s.held = s.held + (cost - used)
                if left <= 0 and lot.soldAt and lot.at then
                    s.closedDays, s.closed = s.closedDays + math.max(0, lot.soldAt - lot.at) / DAY, s.closed + 1
                end
            end
        end
    end
    local out = {}
    for _, st in ipairs(F.STRATEGIES) do
        local s = by[st.id]
        if s then
            s.label = st.label
            s.profit = s.received - s.used - s.lost
            s.roi = s.used > 0 and s.profit / s.used or nil
            s.days = s.closed > 0 and s.closedDays / s.closed or nil
            -- The return on the money a day it was tied up (at least a day: a lot sold in an hour
            -- does not earn its return 24 times over).
            s.perDay = s.roi and s.days and s.roi / math.max(1, s.days) or nil
            s.closedDays, s.closed = nil, nil
            out[#out + 1] = s
        end
    end
    return out
end

-- The market of the current auction house from the saved scan history.
--   liquid:   most units gone per day near the usual price
--   gaps:     today's cheapest far below the usual price, weighted by how much sells
--   falling:  usual price dropped most against the 5-day average (possible buys)
--   rising:   usual price rose most (possible sells of own stock)
-- A large history is worked out a slice per frame (A.step): 20 000 items took about 150 ms in one
-- go. Meanwhile the page shows the previous result (or "working out"); a small one is done at once.
local cache, building
A.SYNC = 200

-- `lastAt`: the time of the last complete full scan, which every item it listed carries as
-- h.scan.at (Market.recordFlow); nil when there is none to tell.
local function rowOf(key, h, b)
    local market = type(h) == "table" and type(h.scan) == "table" and h.scan.market
    if U.finite(market) and market > 0 and not U.otherLanguage(key) then
        b.items = b.items + 1
        -- Count retained history, but only held stock can rank without a current listing.
        local listed = not b.lastAt or h.scan.at == b.lastAt
        if not listed and b.positions[key] == nil then
            return
        end
        local now = b.now
        local s = F.Market.saleability(h, market, now)
        local days = type(h.days) == "table" and h.days or {}
        local today = days[#days]
        -- The last daily record is an earlier day's while no scan has listed the item today.
        local cheap = today and today.d == math.floor(now / DAY) and today.min or nil
        local sum, n = 0, 0
        for i = math.max(1, #days - 5), #days - 1 do
            if U.finite(days[i].m) then
                sum, n = sum + days[i].m, n + 1
            end
        end
        local avg = n > 0 and sum / n or nil
        local timing = F.Market.timing(h, now)
        local r = {
            timing = timing.ready and timing or nil,
            key = key,
            market = market,
            cheap = cheap,
            perDay = s.known and s.perDay or nil,
            units = h.units,
            change = avg and avg > 0 and (market - avg) / avg or nil,
            listed = listed,
        }
        if cheap and cheap < market * U.TUNING.gapShare then
            r.gap = market * U.TUNING.gapShare - cheap
            r.score = r.gap * math.min(r.perDay or 0, 10)
        end
        return r
    end
end

-- A bounded worst-first heap keeps only the fifty rows the page can show. Sorting the whole
-- history in six different ways used to make the final, unsliced build step the most expensive.
local VIEWS = { "liquid", "gaps", "falling", "rising", "cheapNow", "sellNow" }
local function better(a, b)
    return a.value > b.value or a.value == b.value and a.row.key < b.row.key
end

local function ranked(heap, row, value)
    if not value then
        return
    end
    if #heap < 50 then
        local entry = { row = row, value = value }
        local i = #heap + 1
        heap[i] = entry
        while i > 1 do
            local parent = math.floor(i / 2)
            if not better(heap[parent], entry) then
                break
            end
            heap[i], heap[parent] = heap[parent], entry
            i = parent
        end
    else
        -- Reuse the displaced entry. Most rows never enter a full heap.
        local worst = heap[1]
        if not (value > worst.value or value == worst.value and row.key < worst.row.key) then
            return
        end
        worst.row, worst.value = row, value
        local i = 1
        while i * 2 <= #heap do
            local child = i * 2
            if child < #heap and better(heap[child], heap[child + 1]) then
                child = child + 1
            end
            if not better(heap[i], heap[child]) then
                break
            end
            heap[i], heap[child] = heap[child], heap[i]
            i = child
        end
    end
end

local function collect(b, r)
    -- An item the last full scan did not list (bought out, no longer sold) keeps its last figures
    -- in the history for 14 days (F.Scan.stale): it is nothing to buy now and no current price
    -- move. Selling own stock needs no other seller.
    if r.listed then
        ranked(b.top.liquid, r, r.perDay and r.perDay > 0 and r.perDay)
        ranked(b.top.gaps, r, r.score and r.score > 0 and r.score)
        ranked(b.top.falling, r, r.change and r.change < -U.TUNING.trendMove and -r.change)
        ranked(b.top.rising, r, r.change and r.change > U.TUNING.trendMove and r.change)
        ranked(b.top.cheapNow, r, r.timing and r.timing.now <= 0.93 and (r.perDay or 0) >= 0.5 and -r.timing.now)
    end
    ranked(b.top.sellNow, r, r.timing and r.timing.now >= 1.07 and b.positions[r.key] ~= nil and r.timing.now)
end

local function summarize(b)
    local result = { stamp = b.stamp, scope = b.scope, items = b.items }
    for _, view in ipairs(VIEWS) do
        local heap, rows = b.top[view], {}
        table.sort(heap, better)
        for i, entry in ipairs(heap) do
            rows[i] = entry.row
        end
        result[view] = rows
    end
    return result
end

-- Works on the result being built until `done()`; true when it is ready.
function A.build(done)
    local b = building
    if not b then
        return true
    end
    local history = F.Data.market(F.db, b.scope).history
    while b.i <= #b.keys do
        local key = b.keys[b.i]
        b.i = b.i + 1
        local row = rowOf(key, history[key], b)
        if row then
            collect(b, row)
        end
        if done and done() then
            return false
        end
    end
    building = nil
    cache = summarize(b)
    F.Engine.changed()
    return true
end

-- Use more of an idle frame while keeping scan and player work responsive.
function A.step()
    if building and F.Share and F.Share.budget then
        local busy = F.Scan.busy() or F.Sniper.quick or #F.Sniper.backlog > 0
        A.build(F.Share.budget(busy and 4 or 8, busy and 300 or 600))
    end
end

-- The market lists; nil while the first result is worked out (the second value is then true).
function A.market(now)
    now = now or F.Engine.clock()
    local scope = F.Engine.scope()
    local last = F.Scan.last
    local stamp = scope .. ":" .. tostring(last and last.at) .. ":" .. math.floor(now / 60)
    if cache and cache.stamp == stamp then
        return cache
    end
    if not building or building.stamp ~= stamp then
        local keys = {}
        for key in pairs(F.Data.market(F.db, scope).history) do
            keys[#keys + 1] = key
        end
        local top = {}
        for _, view in ipairs(VIEWS) do
            top[view] = {}
        end
        building = {
            stamp = stamp,
            scope = scope,
            keys = keys,
            i = 1,
            items = 0,
            top = top,
            now = now,
            positions = char().positions,
            -- A partial scan left items out that are still listed.
            lastAt = last and last.scope == scope and not last.partial and last.at or nil,
        }
    end
    if #building.keys <= A.SYNC then
        A.build()
        return cache
    end
    local old = cache and cache.scope == scope and cache or nil
    return old, true
end

-- Lifetime rows. Weight time by units and sale rate by posts, never by character.
function A.itemStats(scope)
    if not scope then
        return F.Trade.itemStats()
    end
    local byItem, rows = {}, {}
    for _, who in ipairs(A.characters(scope)) do
        local c = who.data
        for _, s in ipairs(F.Trade.itemStats(c)) do
            local row = byItem[s.key]
            if not row then
                row = {
                    key = s.key,
                    name = s.name,
                    bought = 0,
                    stock = 0,
                    sold = 0,
                    profit = 0,
                    time = 0,
                    posts = 0,
                    wins = 0,
                }
                byItem[s.key] = row
                rows[#rows + 1] = row
            end
            row.bought, row.stock = row.bought + s.bought, row.stock + s.stock
            row.sold, row.profit = row.sold + s.sold, row.profit + s.profit
            row.stale = row.stale or s.stale
            row.time = row.time + (s.avgDays or 0) * s.sold
            local rate = c.rates and c.rates[string.lower(s.name)]
            if rate then
                row.posts = row.posts + (rate.sold or 0) + (rate.failed or 0)
                row.wins = row.wins + (rate.sold or 0)
            end
        end
    end
    for _, row in ipairs(rows) do
        row.days = row.sold > 0 and row.bought > 0 and row.time > 0 and row.time / row.sold or nil
        row.rate = row.posts >= 3 and row.wins / row.posts or nil
    end
    table.sort(rows, function(a, b)
        if a.stale ~= b.stale then
            return a.stale
        end
        if a.profit ~= b.profit then
            return a.profit > b.profit
        end
        return a.key < b.key
    end)
    return rows
end

local function quote(value)
    return '"' .. tostring(value or ""):gsub('"', '""') .. '"'
end

function A.house(e)
    return e.scope and e.scope:match("%-([^%-]+)$") or "Unknown"
end

-- A sale invoice may have no known house. Do not assign it to the house open now.
function A.csv(scope, house)
    local lines = {
        "date,kind,item,quantity,amount_copper,profit_copper,character,house,first_local,last_local,coverage,timezone",
    }
    local events = {}
    for _, who in ipairs(A.characters(scope)) do
        local journal = who.data.journal or {}
        who.coverage = #journal >= 500 and "last_500" or "retained"
        for i, e in ipairs(journal) do
            if not house or A.house(e) == house then
                local at = e.at or 0
                who.first = math.min(who.first or at, at)
                who.last = math.max(who.last or at, at)
                events[#events + 1] = { e = e, at = at, who = who, i = i }
            end
        end
    end
    table.sort(events, function(a, b)
        if a.at ~= b.at then
            return a.at < b.at
        end
        if a.who.owner ~= b.who.owner then
            return a.who.owner < b.who.owner
        end
        return a.i < b.i
    end)
    for _, event in ipairs(events) do
        local e, who = event.e, event.who
        lines[#lines + 1] = string.format(
            "%s,%s,%s,%d,%d,%s,%s,%s,%s,%s,%s,local",
            date("%Y-%m-%d %H:%M", e.at or 0),
            tostring(e.kind),
            quote(e.name or e.key),
            e.qty or 0,
            math.floor(e.amount or 0),
            e.profit and tostring(math.floor(e.profit)) or "",
            quote(who.owner),
            quote(A.house(e)),
            date("%Y-%m-%d %H:%M", who.first),
            date("%Y-%m-%d %H:%M", who.last),
            who.coverage
        )
    end
    return table.concat(lines, "\n")
end

-- Gold of each character, one value per day (kept 60 days).
function A.recordGold(now)
    if not F.db then
        return
    end
    now = now or F.Engine.clock()
    F.db.gold = type(F.db.gold) == "table" and F.db.gold or {}
    local owner = F.Engine.owner()
    local days = type(F.db.gold[owner]) == "table" and F.db.gold[owner] or {}
    F.db.gold[owner] = days
    local day = math.floor(now / DAY)
    days[day] = F.Engine.wallet()
    for d in pairs(days) do
        if d < day - 60 then
            days[d] = nil
        end
    end
end

-- Characters of this realm: gold now and `back` days ago, stock at cost.
function A.realm(back, now)
    now = now or F.Engine.clock()
    local realm = F.Engine.realmName()
    local today = math.floor(now / DAY)
    local out = { gold = 0, before = 0, stock = 0, chars = 0 }
    for owner, days in pairs(F.db.gold or {}) do
        if onRealm(owner, realm) and type(days) == "table" then
            local latest, latestDay, past, pastDay
            for d, v in pairs(days) do
                if not latestDay or d > latestDay then
                    latest, latestDay = v, d
                end
                if d <= today - back and (not pastDay or d > pastDay) then
                    past, pastDay = v, d
                end
            end
            out.chars = out.chars + 1
            out.gold = out.gold + (latest or 0)
            out.before = out.before + (past or latest or 0)
        end
    end
    for owner, c in pairs(F.db.chars or {}) do
        if onRealm(owner, realm) and type(c) == "table" then
            if not (F.db.gold and F.db.gold[owner]) then
                out.chars = out.chars + 1
            end
            for _, p in pairs(c.positions or {}) do
                if not OWN_USE[p.mode] then
                    out.stock = out.stock + (p.cost or 0)
                end
            end
        end
    end
    return out
end

-- T32: Sure against what happened. Every post the journal holds with its Sure (Trade.post keeps it)
-- whose horizon (M.SURE_HOURS) has passed is a record: did sales of the item, booked by invoice,
-- reach the posted units within it? Sales of the item count for each post they follow, so posts of
-- one item close together share them. Returns M.calibration's result plus `predicted` and
-- `observed` (means over the records), or nil with fewer than A.CALIBRATION_MIN records.
A.CALIBRATION_MIN = 10
function A.calibration(now, scope)
    now = now or F.Engine.clock()
    local horizon = F.Market.SURE_HOURS * 3600
    local records = {}
    for _, who in ipairs(A.characters(scope)) do
        local journal = who.data.journal or {}
        for i, e in ipairs(journal) do
            if e.kind == "post" and U.finite(e.sure) and U.finite(e.at) and now - e.at >= horizon then
                local sold = 0
                for j = i + 1, #journal do
                    local s = journal[j]
                    if U.finite(s.at) and s.at > e.at + horizon then
                        break
                    end
                    if s.kind == "sell" and s.key == e.key then
                        sold = sold + (s.qty or 0)
                    end
                end
                records[#records + 1] = { p = e.sure, ok = sold >= (e.sureOne and 1 or e.qty or 1) }
            end
        end
    end
    if #records < A.CALIBRATION_MIN then
        return nil, #records
    end
    local out = F.Market.calibration(records)
    local predicted, observed = 0, 0
    for _, r in ipairs(records) do
        predicted, observed = predicted + r.p, observed + (r.ok and 1 or 0)
    end
    out.predicted, out.observed = predicted / #records, observed / #records
    return out, #records
end

function A.invalidate()
    -- The previous result stays on screen until the new one is ready (A.market).
    if cache then
        cache.stamp = nil
    end
    building = nil
end
