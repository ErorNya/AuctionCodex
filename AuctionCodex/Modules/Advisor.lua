-- Advisor: what to do next with the money, the stock and the time (the Advisor pages).
--
-- Measured on a save of WoW Forever (one house, three full scans in 75 minutes): the cheap lots of a
-- full scan were gone within the hour, new ones came at 15-22 gold an hour, nearly all the profit of
-- a small character came from selling its own loot, and half its money sat in stock that did not
-- sell. So the Advisor ranks by gold per gold per day (turnover), measures what the sniper finds,
-- reviews the stock against the market, says what to gather, compares the houses, names who
-- undercuts the player, and keeps the stock of every character.
--
-- A service: it reads the other services and the saved data, never the UI and never the auction
-- house API (the rows it reads come from AH through Trade and Deals). Nothing here buys, posts or
-- cancels: every action stays a click of the player's.
local F = AuctionCodex
local U = F.Util
local A = {}
F.Advisor = A

local function clock()
    return F.Engine.clock()
end

local function char(owner)
    return F.Data.char(F.db, owner or F.Engine.owner())
end

local function historyOf(scope)
    return F.Data.market(F.db, scope or F.Engine.scope()).history
end

-- The pages are drawn up to four times a second while something changes. Houses compares every item
-- of every scanned house of the realm, Warehouse prices every item of every character: their lists
-- are kept for A.CACHE_SECONDS per auction house, and a new snapshot or scan of the bags clears
-- Warehouse's (Architecture: nothing heavy in a single frame).
A.CACHE_SECONDS = 30
local cache = {}
A.cache = cache
local function cached(name, fn, seconds)
    local scope, now = F.Engine.scope(), clock()
    local c = cache[name]
    if c and c.scope == scope and now - c.at < (seconds or A.CACHE_SECONDS) then
        return unpack(c.result)
    end
    local result = { fn() }
    cache[name] = { scope = scope, at = now, result = result }
    return unpack(result)
end

local function nameOf(key, id)
    local item = U.parseKey(key)
    id = id or (item and item.id)
    local name = id and U.itemInfo(id)
    if name then
        return name
    end
    if id then
        F.AH.requestItem(id)
    end
    if item and item.name and item.name ~= "" then
        return item.name
    end
    return id and ("item:" .. id) or key
end

-- Usual price and Est./day (at the usual price) of an item, and its history; nil without a price.
function A.estimate(key, history)
    history = history or historyOf()
    local h = key and history[key]
    local usual = h and not U.otherLanguage(key) and F.Market.usual(h)
    if not U.finite(usual) or usual <= 0 then
        return nil
    end
    local sale = F.Deals.saleability(key, h, usual, clock(), 1, history)
    local perDay = sale.known and U.finite(sale.perDay) and sale.perDay or nil
    return usual, perDay, h
end

-- Money ---------------------------------------------------------------------------------------------
-- Gold on hand and the cost of the stock held. A small purse grows by turning its money over, a
-- large one runs out of resale before it runs out of gold (one scan held 31.7 gold of resale), so
-- the mode says which work pays: start (under 50 gold), grow (under 250), scale.
A.START, A.GROW = 50 * 10000, 250 * 10000
-- Bought from the shopping list or to disenchant: for the player's own use, not to sell.
function A.ownUse(p)
    return p.mode == "shop" or p.mode == "disenchant"
end

function A.capital()
    local cash = F.Engine.wallet()
    local stock = 0
    for _, p in pairs(char().positions) do
        if not A.ownUse(p) then
            stock = stock + (U.finite(p.cost) and p.cost or 0)
        end
    end
    local total = cash + stock
    return { cash = cash, stock = stock, total = total, stockShare = total > 0 and stock / total or 0 }
end

function A.mode(total)
    total = total or A.capital().total
    if total < A.START then
        return "start"
    elseif total < A.GROW then
        return "grow"
    end
    return "scale"
end

-- What a deal is expected to bring: a resale's profit weighed by its chance to sell
-- (Market.evaluate's `expected`); a merchant always pays.
function A.gain(d)
    if d.mode ~= "vendor" and U.finite(d.expected) then
        return d.expected
    end
    return d.profit
end

-- Turnover: what a deal brings per gold put in, per day the gold is away. A vendor deal comes back
-- at once (an hour is counted); a resale as fast as the market takes its units.
function A.turnover(d)
    if type(d) ~= "table" or not U.finite(d.profit) or not U.finite(d.cost) or d.cost <= 0 then
        return nil
    end
    local days
    if d.mode == "vendor" then
        days = 0
    else
        local per = d.perDay
        if not U.finite(per) or per <= 0 then
            return nil
        end
        days = math.max(1, d.qty or 1) / per
    end
    return A.gain(d) / d.cost / math.max(days, 1 / 24), days
end

-- The deals found now, fastest money first (at most n).
function A.fastDeals(n)
    local out = {}
    for _, d in ipairs(F.Deals.list or {}) do
        local t, days = A.turnover(d)
        if t and d.profit > 0 and A.gain(d) > 0 then
            out[#out + 1] = { deal = d, turnover = t, days = days, gain = A.gain(d) }
        end
    end
    table.sort(out, function(a, b)
        if a.turnover ~= b.turnover then
            return a.turnover > b.turnover
        end
        return a.deal.key < b.deal.key
    end)
    for i = #out, (n or 5) + 1, -1 do
        out[i] = nil
    end
    return out
end

-- The item's own record: money it has lost the character so far (sales less cost and deposits),
-- with the units sold and bought; nil unless it lost at least A.LOSS.
A.LOSS = 100
function A.record(key)
    local s = char().stats[key]
    if s and U.finite(s.profit) and s.profit <= -A.LOSS then
        return -s.profit, s.sold or 0, s.bought or 0
    end
end

-- What to buy with the gold on hand: the deals with the most expected money per gold per day, as
-- many as the gold covers. Items that lost money before are left out.
function A.basket()
    local out = { money = F.Engine.wallet(), cost = 0, gain = 0, deals = {} }
    for _, f in ipairs(A.fastDeals(math.huge)) do
        local d = f.deal
        if not A.record(d.key) and out.cost + d.cost <= out.money then
            out.cost, out.gain = out.cost + d.cost, out.gain + f.gain
            out.deals[#out.deals + 1] = f
        end
    end
    return out
end

-- The stock held, against the market -----------------------------------------------------------------
-- Each position: what it cost, where it sells now (the price My items would post, Trade.quote; the
-- market's own price when the player's minimum is above it), the money it brings or loses there, the days the market needs to take it, and a
-- verdict: sell_now (sells below its cost and slowly, or nothing of it sold for days), vendor (a
-- merchant pays more), slow (over a week to sell), wait (below cost, but it sells fast), hold.
A.STALE_DAYS, A.SLOW_DAYS = 3, 7
function A.review(p, key, now)
    now = now or clock()
    local item = U.parseKey(key)
    local qty = math.max(1, p.qty or 1)
    local unit = (p.cost or 0) / qty
    local usual, perDay, h = A.estimate(key)
    -- One price for an item on every page, with the player's rules and the expected lost deposits.
    local q = F.Trade.quote(key, item and item.id)
    local exit, net, floored
    if q and not q.guess then
        if q.belowFloor then
            exit, net, floored = q.marketPost, q.marketNet, true
        else
            exit, net = q.post, q.net
        end
    end
    net = U.finite(net) and net > 0 and net or nil
    local vendor = item and F.AH.vendorPrice(item.id) or nil
    local days = U.finite(perDay) and perDay > 0 and qty / perDay or nil
    local age = math.max(0, (now - (p.since or now)) / 86400)
    local verdict
    if U.finite(vendor) and vendor > 0 and (not net or vendor >= net) then
        verdict = "vendor"
    elseif not net then
        verdict = age >= A.STALE_DAYS and "sell_now" or "wait"
    elseif not days then
        verdict = age >= A.STALE_DAYS and "sell_now" or "wait"
    elseif net < unit and days > 2 then
        verdict = "sell_now"
    elseif days > A.SLOW_DAYS then
        verdict = "slow"
    elseif net < unit then
        verdict = "wait"
    else
        verdict = "hold"
    end
    return {
        key = key,
        name = p.name or nameOf(key),
        qty = qty,
        cost = p.cost or 0,
        unit = unit,
        exit = exit,
        floored = floored,
        net = net,
        result = net and math.floor((net - unit) * qty) or nil,
        perDay = perDay,
        days = days,
        age = age,
        usual = usual,
        long = h and h.lp or nil,
        vendor = vendor,
        verdict = verdict,
    }
end

function A.positions(now)
    local out = {}
    for key, p in pairs(char().positions) do
        if type(p) == "table" and (p.qty or 0) > 0 and not A.ownUse(p) then
            out[#out + 1] = A.review(p, key, now)
        end
    end
    table.sort(out, function(a, b)
        if a.cost ~= b.cost then
            return a.cost > b.cost
        end
        return a.key < b.key
    end)
    return out
end

-- The sniper's catch -------------------------------------------------------------------------------
-- F.db.sniperStats = { since, seconds (sniper running), found, foundProfit, bought, boughtProfit }:
-- what became buyable, what of it the player bought, while the sniper ran. Its gold an hour is the
-- money this house offers to a fast buyer; the share bought tells how much of it the player takes.
function A.stats()
    local s = F.db.sniperStats
    if type(s) ~= "table" then
        s = { since = clock(), seconds = 0, found = 0, foundProfit = 0, bought = 0, boughtProfit = 0 }
        F.db.sniperStats = s
    end
    return s
end

-- Forgets what was measured, so the figures start again.
function A.resetSniper()
    F.db.sniperStats = nil
    A.foundAt, A.boughtOf, A.foundCount = {}, {}, 0
    cache.plan = nil
end

A.FOUND_AGAIN = 600 -- the same item found again within 10 minutes is the same lot
A.foundAt, A.boughtOf = {}, {}
function A.onFound(d)
    -- Only while the sniper runs: its gold an hour is divided by the time it ran.
    if type(d) ~= "table" or not d.key or not U.finite(d.profit) or d.profit <= 0 or not F.Sniper.active() then
        return
    end
    local now = clock()
    if A.foundAt[d.key] and now - A.foundAt[d.key] < A.FOUND_AGAIN then
        return
    end
    A.foundAt[d.key] = now
    A.foundCount = (A.foundCount or 0) + 1
    if A.foundCount >= 500 then
        -- The sniper finds thousands of items in a long session: lots older than FOUND_AGAIN go.
        A.foundCount = 0
        for key, at in pairs(A.foundAt) do
            if now - at >= A.FOUND_AGAIN then
                A.foundAt[key], A.boughtOf[key] = nil, nil
            end
        end
    end
    local s = A.stats()
    s.found, s.foundProfit = s.found + 1, s.foundProfit + math.floor(d.profit)
end

function A.onBought(op)
    -- Only what was counted as found: a craft material or an older deal is not the sniper's catch.
    local at = type(op) == "table" and op.key and A.foundAt[op.key]
    if not at or clock() - at >= A.FOUND_AGAIN then
        return
    end
    local s = A.stats()
    -- Gear is bought a lot a click: one find counts once, so bought never passes found.
    if A.boughtOf[op.key] ~= at then
        A.boughtOf[op.key] = at
        s.bought = s.bought + 1
    end
    if U.finite(op.exit) and U.finite(op.cost) and U.finite(op.qty) then
        local profit = op.mode == "vendor" and op.exit * op.qty - op.cost or F.Market.net(op.exit, op.qty) - op.cost
        s.boughtProfit = s.boughtProfit + math.max(0, math.floor(profit))
    end
end

-- Gold an hour found and bought while the sniper ran; nil before 10 minutes of it.
function A.sniperRate()
    local s = A.stats()
    if s.seconds < 600 then
        return nil, s
    end
    local hours = s.seconds / 3600
    return s.foundProfit / hours, s, s.boughtProfit / hours, s.found > 0 and s.bought / s.found or nil
end

-- Time at the auction house, by day (char().activity[day] = seconds): with the day's profit of the
-- journal it gives the gold an hour at the auction house.
A.KEEP_DAYS = 30
function A.tick(elapsed)
    if not F.db or not U.finite(elapsed) or elapsed <= 0 or elapsed > 5 then
        return
    end
    if F.AH.isOpen() then
        local c = char()
        c.activity = type(c.activity) == "table" and c.activity or {}
        local day = math.floor(clock() / 86400)
        if not c.activity[day] then
            -- A new day: days older than A.KEEP_DAYS go (pruned here, not by the page that reads them).
            for old in pairs(c.activity) do
                if old < day - A.KEEP_DAYS then
                    c.activity[old] = nil
                end
            end
        end
        c.activity[day] = (c.activity[day] or 0) + elapsed
        if F.Sniper.active() then
            local s = A.stats()
            s.seconds = s.seconds + elapsed
        end
    end
    if A.bagsDirty and clock() - A.bagsDirty >= 2 then
        A.bagsDirty = nil
        A.snapshot(false)
    end
end

function A.goldPerHour(days)
    days = days or 7
    local c = char()
    local today = math.floor(clock() / 86400)
    local seconds, profit = 0, 0
    for day = today - days + 1, today do
        seconds = seconds + ((c.activity and c.activity[day]) or 0)
        local d = c.daily and c.daily[day]
        profit = profit + (type(d) == "table" and d.profit or 0)
    end
    if seconds < 600 then
        return nil, seconds, profit
    end
    return profit / (seconds / 3600), seconds, profit
end

-- Selling prices that learn ----------------------------------------------------------------------------
-- Posts of an item that nearly all sold (90% of at least 5) were priced lower than buyers would
-- pay: the next goes up to 10% above the cheapest other seller, never above the usual price.
A.ADAPT_RATE, A.ADAPT_POSTS, A.ADAPT_UP = 0.9, 5, 0.1
function A.adaptivePrice(item, price, cheapest, usual)
    if type(item) ~= "table" or not U.finite(price) or not U.finite(cheapest) or cheapest <= 0 then
        return nil
    end
    local name = item.name or (item.link and U.linkName(item.link)) or (item.id and U.itemInfo(item.id))
    local rate, r = F.Trade.rate(name)
    if not rate or not r or (r.sold + r.failed) < A.ADAPT_POSTS or rate < A.ADAPT_RATE then
        return nil
    end
    local up = cheapest * (1 + A.ADAPT_UP)
    if U.finite(usual) and usual > 0 then
        up = math.min(up, usual)
    end
    up = U.stepDown(up, item.kind)
    if not U.finite(up) or up <= price then
        return nil
    end
    return up
end

-- What to gather ---------------------------------------------------------------------------------------
-- The common materials of each gathering profession. The market takes some in thousands a day and
-- others in a few dozen: in one save iron ore sold 149 a day, the heavy stone of the same veins
-- 3,872. Rows: price, Est./day, the gold a day the market takes, what the bags hold.
A.GATHER = {
    mining = {
        2770,
        2771,
        2775,
        2772,
        2776,
        3858,
        7911,
        10620,
        11370,
        2835,
        2836,
        2838,
        7912,
        12365,
        774,
        818,
        1210,
        1705,
        1206,
        1529,
        3864,
        7909,
        7910,
        12361,
        12799,
        12800,
    },
    herbalism = {
        2447,
        765,
        2449,
        785,
        2450,
        2452,
        2453,
        3820,
        3355,
        3369,
        3356,
        3357,
        3818,
        3821,
        3358,
        3819,
        4625,
        8831,
        8836,
        8838,
        8839,
        8845,
        8846,
        13463,
        13464,
        13465,
        13466,
        13467,
        13468,
    },
    skinning = { 2934, 2318, 783, 2319, 4232, 4234, 4235, 4304, 8169, 8170, 8171, 15417, 15412, 15414, 15408 },
    cloth = { 2589, 2592, 4306, 4338, 14047, 14256 },
}
A.GATHER_ORDER = { "mining", "herbalism", "skinning", "cloth" }

function A.gathering(group)
    local history = historyOf()
    local out = {}
    for _, id in ipairs(A.GATHER[group] or {}) do
        local key = F.AH.keyFor(id) or U.key("commodity", id)
        local usual, perDay, h = A.estimate(key, history)
        if usual then
            out[#out + 1] = {
                key = key,
                id = id,
                name = nameOf(key, id),
                usual = usual,
                perDay = perDay,
                market = perDay and usual * perDay or nil,
                have = F.Compat.itemCount(id, true),
                long = h and h.lp or nil,
            }
        end
    end
    table.sort(out, function(a, b)
        local x, y = a.market or -1, b.market or -1
        if x ~= y then
            return x > y
        end
        return a.id < b.id
    end)
    return out
end

-- Recipes of the character made of the group's materials: the product's value after the cut against
-- the materials at their usual price. Smelting in that save gave -17% to +5% for 13 of 16 recipes:
-- selling the ore was as good or better.
function A.processing(group)
    local wanted = {}
    for _, id in ipairs(A.GATHER[group] or {}) do
        wanted[id] = true
    end
    local history = historyOf()
    local out = {}
    for _, r in pairs(char().recipes or {}) do
        if type(r) == "table" and type(r.r) == "table" and r.out then
            local uses, mats, ok = false, 0, true
            for _, m in ipairs(r.r) do
                uses = uses or wanted[m[1]] == true
                local usual = A.estimate(F.AH.keyFor(m[1]) or U.key("commodity", m[1]), history)
                if not usual then
                    ok = false
                    break
                end
                mats = mats + usual * (m[2] or 1)
            end
            local outKey = F.AH.keyFor(r.out) or U.key("commodity", r.out)
            local product = ok and uses and A.estimate(outKey, history)
            if product and mats > 0 then
                local item = U.parseKey(outKey)
                local value = F.Market.unitNet(r.out, item.kind, outKey, product) * math.max(1, r.n or 1)
                out[#out + 1] = { name = r.name, value = value, mats = mats, gain = (value - mats) / mats }
            end
        end
    end
    table.sort(out, function(a, b)
        return a.gain > b.gain
    end)
    return out
end

-- Other auction houses ----------------------------------------------------------------------------
-- The houses of the realm the player has scanned (a faction house and the neutral one can be
-- reached by one character): an item cheap in one and selling in the other, after the cut of the
-- house it is sold in (5%, a neutral one 15%). Nothing is moved by itself: the player buys, carries
-- and posts.
A.HOUSE_GAIN, A.HOUSE_PER_DAY = 0.2, 1
A.HOUSE_FRESH = 86400 -- a buy price seen longer ago may be gone: listed last, shown grey
-- Sales from shared scans alone count here only with half a day watched and several units gone,
-- and never for gear: one lot of it cancelled reads as a sale, at whatever price it asked (two
-- hours of data offered a trip worth 255 gold from one such lot).
A.HOUSE_SHARED_HOURS, A.HOUSE_SHARED_SOLD = 12, 5
local function sharedRate(key, h, usual)
    local c = type(h) == "table" and h.community
    if key:sub(1, 2) == "g:" or type(c) ~= "table" then
        return nil
    end
    if (c.h or 0) < A.HOUSE_SHARED_HOURS or (c.s or 0) < A.HOUSE_SHARED_SOLD then
        return nil
    end
    return F.Deals.communityRate(h, usual)
end
-- A shared scan of the house newer than the player's own, or nil.
local function newerShared(h)
    local shared = type(h) == "table" and type(h.shared) == "table" and h.shared or nil
    if shared and U.finite(shared.at) and shared.at > (type(h.scan) == "table" and h.scan.at or 0) then
        return shared
    end
end
local function lowOf(h)
    if type(h) ~= "table" then
        return nil
    end
    local shared = newerShared(h)
    if shared and U.finite(shared.min) and shared.min > 0 then
        return shared.min, shared.at
    end
    local low = type(h.scan) == "table" and h.scan.low or nil
    local at = U.finite(low) and h.scan.at or nil
    if not U.finite(low) and type(h.days) == "table" and h.days[#h.days] then
        local day = h.days[#h.days]
        low, at = day.min, U.finite(day.d) and day.d * 86400 or nil
    end
    if U.finite(low) and low > 0 then
        return low, at
    end
end

function A.houses()
    return cached("houses", A.compareHouses)
end

-- A neutral house asks five times the deposit of a faction's (15% cut besides). The game tells
-- the deposit of the house in use only, so another house's is scaled from it.
A.NEUTRAL_DEPOSIT = 5
local function depositAt(scope, item, key, price)
    local deposit = F.Market.unitDeposit(item.id, item.kind, nil, key, price)
    local there, here = scope:match("%-Neutral$") ~= nil, F.Engine.house == "Neutral"
    if there == here then
        return deposit
    end
    return there and deposit * A.NEUTRAL_DEPOSIT or deposit / A.NEUTRAL_DEPOSIT
end

function A.compareHouses()
    local here = F.Engine.scope()
    local realm = F.Engine.realm()
    local scopes = {}
    for scope in pairs(F.db.markets or {}) do
        if type(scope) == "string" and scope:sub(1, #realm + 1) == realm .. "-" then
            scopes[#scopes + 1] = scope
        end
    end
    table.sort(scopes)
    local out = {}
    local now = clock()
    for _, from in ipairs(scopes) do
        local fromHistory = historyOf(from)
        for _, to in ipairs(scopes) do
            if to ~= from then
                local toHistory, cut = historyOf(to), F.Engine.cutFor(to)
                for key, h in pairs(fromHistory) do
                    local buy, at = lowOf(h)
                    local usual, perDay
                    if buy and toHistory[key] then
                        usual, perDay = A.estimate(key, toHistory)
                        -- A house the player never scanned twice: the shared scans' sales.
                        if usual and not perDay then
                            perDay = sharedRate(key, toHistory[key], usual)
                        end
                    end
                    if usual and perDay and perDay >= A.HOUSE_PER_DAY then
                        local item = U.parseKey(key)
                        local sell = usual * (1 - cut) - depositAt(to, item, key, usual)
                        local gain = (sell - buy) / buy
                        if gain >= A.HOUSE_GAIN then
                            local shared = newerShared(toHistory[key])
                            local listed = shared and shared.n or toHistory[key].units
                            local carry, most = F.Market.carry(perDay, listed)
                            local stack = item.kind ~= "gear" and select(8, U.itemInfo(item.id)) or 1
                            stack = math.max(1, tonumber(stack) or 1)
                            out[#out + 1] = {
                                key = key,
                                name = nameOf(key),
                                carry = carry,
                                carryMost = most,
                                slots = math.ceil(most / stack),
                                stack = stack,
                                listed = listed,
                                from = from,
                                to = to,
                                buy = buy,
                                sell = usual,
                                gain = gain,
                                profit = sell - buy,
                                perDay = perDay,
                                here = from == here,
                                at = at,
                                fresh = U.finite(at) and now - at <= A.HOUSE_FRESH or false,
                            }
                        end
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.fresh ~= b.fresh then
            return a.fresh
        end
        local x, y = a.profit * math.min(a.perDay, 10), b.profit * math.min(b.perDay, 10)
        if x ~= y then
            return x > y
        end
        return a.key < b.key
    end)
    return out, #scopes
end

-- Who undercuts the player ---------------------------------------------------------------------------
-- Full scans name no seller on WoW Forever; an exact search names the seller of each lot. Every
-- price check of an item the player sells (Trade.checkPrice) tells who is the cheapest now and
-- whether that is under the player's last price: F.db.rivals[scope][name] = { cheapest,
-- items = { key = the lot last counted }, hits = { times undercut }, at }.
A.RIVAL_WEEK = 7 * 86400 -- older undercuts no longer count
A.SELLER_SECONDS = 3600 -- how long a price check says who is cheapest
A.sellerOf = {} -- scope|key -> { name, at }: the cheapest other seller at the last check

local function recentHits(r)
    local n, since = 0, clock() - A.RIVAL_WEEK
    for _, at in ipairs(type(r.hits) == "table" and r.hits or {}) do
        if at >= since then
            n = n + 1
        end
    end
    return n
end

function A.noteRival(key, rows)
    local first = type(rows) == "table" and rows[1]
    local name = first and first.owner
    local scope = F.Engine.scope()
    local here = scope .. "|" .. tostring(key)
    A.sellerOf[here] = nil
    if type(name) ~= "string" or name == "" or F.AH.isPlayer(name) then
        return
    end
    A.sellerOf[here] = { name = name, at = clock() }
    F.db.rivals = type(F.db.rivals) == "table" and F.db.rivals or {}
    local house = F.db.rivals[scope] or {}
    F.db.rivals[scope] = house
    local r = house[name] or { cheapest = 0, items = {} }
    house[name] = r
    r.at = clock()
    local mine = F.db.lastPosted and F.db.lastPosted[key]
    -- One lot against one price of the player's counts once, however often it is checked.
    local lot = tostring(first.auctionID or first.unit) .. "@" .. tostring(mine)
    if r.items[key] ~= lot then
        r.items[key] = lot
        r.last = key
        r.cheapest = r.cheapest + 1
        if U.finite(mine) and U.finite(first.unit) and first.unit < mine then
            local hits, since = {}, clock() - A.RIVAL_WEEK
            for _, at in ipairs(type(r.hits) == "table" and r.hits or {}) do
                if at >= since and #hits < 49 then
                    hits[#hits + 1] = at
                end
            end
            table.insert(hits, 1, clock())
            r.hits = hits
        end
    end
    A.pruneRivals(house)
end

-- A seller not seen for A.RIVAL_DAYS is forgotten: every price check may name a new one, and the
-- saved file has a limit. Run at most once an hour.
A.RIVAL_DAYS = 30
function A.pruneRivals(house, now)
    now = now or clock()
    if A.prunedAt and now - A.prunedAt < 3600 then
        return
    end
    A.prunedAt = now
    for name, r in pairs(house) do
        if type(r) ~= "table" or not U.finite(r.at) or now - r.at > A.RIVAL_DAYS * 86400 then
            house[name] = nil
        end
    end
end

-- A seller who undercut the player 5 times or more in the last 7 days is one
-- not to fight: each repost costs a deposit and the price only goes down.
A.FIGHT_LIMIT = 5
function A.rivals()
    local out = {}
    for name, r in pairs((F.db.rivals or {})[F.Engine.scope()] or {}) do
        local keys = {}
        for key in pairs(r.items or {}) do
            keys[#keys + 1] = key
        end
        -- The item they were last seen cheapest on comes first.
        table.sort(keys, function(a, b)
            if (a == r.last) ~= (b == r.last) then
                return a == r.last
            end
            return a < b
        end)
        local under = recentHits(r)
        out[#out + 1] = {
            name = name,
            under = under,
            cheapest = r.cheapest or 0,
            items = #keys,
            keys = keys,
            at = r.at,
            avoid = under >= A.FIGHT_LIMIT,
        }
    end
    table.sort(out, function(a, b)
        if a.under ~= b.under then
            return a.under > b.under
        end
        if a.cheapest ~= b.cheapest then
            return a.cheapest > b.cheapest
        end
        return a.name < b.name
    end)
    return out
end

-- The seller not worth fighting who is the cheapest of the item now, for the posting pages:
-- name and undercuts of the week, or nil.
function A.rivalOn(key)
    local scope = F.Engine.scope()
    local s = A.sellerOf[scope .. "|" .. tostring(key)]
    if not s or clock() - s.at > A.SELLER_SECONDS then
        return nil
    end
    local r = ((F.db.rivals or {})[scope] or {})[s.name]
    local under = r and recentHits(r) or 0
    if under >= A.FIGHT_LIMIT then
        return s.name, under
    end
end

-- Stock of every character -------------------------------------------------------------------------
-- What is not bound in the bags (and the bank while it is open) of each character, and what waited in
-- its mailbox when last open, by item ID: char().stock = { bags, bank, mail, at }.
local function readBags(list)
    local out = {}
    for _, bag in ipairs(list) do
        for slot = 1, F.Compat.bagSlots(bag) do
            local info = F.Compat.bagItem(bag, slot)
            -- Bound things (the Hearthstone, quest items, worn gear) can never be sold.
            if type(info) == "table" and info.itemID and not info.isBound then
                out[info.itemID] = (out[info.itemID] or 0) + (info.stackCount or 1)
            end
        end
    end
    return out
end

function A.bagsChanged()
    -- With the bank open it is read at once: what moved out of it would else count twice.
    if A.bankOpen then
        A.snapshot(true)
        return
    end
    A.bagsDirty = A.bagsDirty or clock()
end

-- BANKFRAME_OPENED and BANKFRAME_CLOSED: the bank can be read only in between.
function A.bank(open)
    A.bankOpen = open
    if open then
        A.snapshot(true)
    end
end

function A.snapshot(bank)
    if not F.db then
        return
    end
    local c = char()
    c.stock = type(c.stock) == "table" and c.stock or {}
    c.stock.bags = readBags(F.Compat.bagIndexes())
    if bank then
        c.stock.bank = readBags(F.Compat.bankIndexes())
    end
    c.stock.at = clock()
    cache.warehouse = nil
end

-- MAIL_INBOX_UPDATE: the mailbox can be read only while it is open.
function A.mailbox()
    if not F.db then
        return
    end
    local c = char()
    c.stock = type(c.stock) == "table" and c.stock or {}
    c.stock.mail = F.Mail.stock()
    cache.warehouse = nil
end

-- Every item held by any character of the realm: { id, name, owners = { name = units }, total, value }.
function A.warehouse()
    return cached("warehouse", A.countWarehouse)
end

function A.countWarehouse()
    local realm = F.Engine.realmName() -- owners carry no " (HC)", unlike auction houses
    local history = historyOf()
    local items = {}
    for owner, c in pairs(F.db.chars or {}) do
        if type(owner) == "string" and owner:sub(1, #realm + 1) == realm .. "-" and type(c.stock) == "table" then
            local who = owner:sub(#realm + 2)
            for _, place in ipairs({ "bags", "bank", "mail" }) do
                for id, n in pairs(c.stock[place] or {}) do
                    local e = items[id] or { id = id, owners = {}, total = 0 }
                    items[id] = e
                    e.owners[who] = (e.owners[who] or 0) + n
                    e.total = e.total + n
                end
            end
        end
    end
    local out = {}
    for id, e in pairs(items) do
        e.key = F.AH.keyFor(id) or U.key("commodity", id)
        e.name = nameOf(e.key, id)
        local usual = A.estimate(e.key, history)
        e.value = usual and usual * e.total or nil
        out[#out + 1] = e
    end
    table.sort(out, function(a, b)
        local x, y = a.value or -1, b.value or -1
        if x ~= y then
            return x > y
        end
        return a.id < b.id
    end)
    return out
end

-- Merchants with limited stock (Merchant.learnLimited): what a visit brings on the auction house.
function A.limited()
    local history = historyOf()
    local out = {}
    for id, e in pairs(F.db.limited or {}) do
        local key = F.AH.keyFor(id) or U.key("commodity", id)
        local usual, perDay = A.estimate(key, history)
        local item = U.parseKey(key)
        local each = usual and F.Market.unitNet(id, item.kind, key, usual) - (e.price or 0) or nil
        out[#out + 1] = {
            id = id,
            key = key,
            name = e.name or nameOf(key, id),
            npc = e.npc,
            zone = e.zone,
            price = e.price,
            full = e.full,
            avail = e.avail,
            at = e.at,
            each = each,
            visit = each and each * math.max(1, e.full or 1) or nil,
            perDay = perDay,
        }
    end
    table.sort(out, function(a, b)
        local x, y = a.visit or -math.huge, b.visit or -math.huge
        if x ~= y then
            return x > y
        end
        return a.id < b.id
    end)
    return out
end

-- Crafts queued ----------------------------------------------------------------------------------------
-- char().craftQueue[recipeID] = crafts still to make; a cast of the recipe takes one off.
function A.queueCraft(recipeID, n)
    local c = char()
    c.craftQueue = type(c.craftQueue) == "table" and c.craftQueue or {}
    local left = (c.craftQueue[recipeID] or 0) + math.max(1, math.floor(n or 1))
    c.craftQueue[recipeID] = left
    cache.plan = nil
    F.Engine.changed()
    return left
end

function A.crafted(recipeID)
    local q = char().craftQueue
    if type(q) == "table" and q[recipeID] then
        q[recipeID] = q[recipeID] > 1 and q[recipeID] - 1 or nil
        cache.plan = nil
        F.Engine.changed()
    end
end

function A.clearQueue()
    char().craftQueue = nil
    cache.plan = nil
    F.Engine.changed()
end

-- The queue with the materials still missing: { id, name, left, missing = { { id, need } } }.
function A.queue()
    local out = {}
    local recipes = char().recipes or {}
    for id, left in pairs(char().craftQueue or {}) do
        local r = recipes[id]
        if type(r) == "table" then
            out[#out + 1] = { id = id, name = r.name, left = left, missing = {} }
        end
    end
    table.sort(out, function(a, b)
        if tostring(a.name) ~= tostring(b.name) then
            return tostring(a.name) < tostring(b.name)
        end
        return a.id < b.id
    end)
    -- The stock is shared: what one recipe takes of a material is not there for the next.
    local spare = {}
    for _, q in ipairs(out) do
        for _, m in ipairs(recipes[q.id].r or {}) do
            local id, need = m[1], (m[2] or 1) * q.left
            spare[id] = spare[id] or F.Crafting.have(id)
            local used = math.min(need, spare[id])
            spare[id] = spare[id] - used
            if need > used then
                q.missing[#q.missing + 1] = { id = id, need = need - used }
            end
        end
    end
    return out
end

function A.shopQueue()
    local needs = {}
    for _, q in ipairs(A.queue()) do
        for _, m in ipairs(q.missing) do
            needs[m.id] = (needs[m.id] or 0) + m.need
        end
    end
    return F.Crafting.shopNeeds(needs)
end

-- What one craft brings against its materials, at the usual prices; nil when one is not known.
function A.craftValue(r, history)
    if type(r) ~= "table" or type(r.r) ~= "table" or not r.out then
        return nil
    end
    local mats = 0
    for _, m in ipairs(r.r) do
        local usual = A.estimate(F.AH.keyFor(m[1]) or U.key("commodity", m[1]), history)
        if not usual then
            return nil
        end
        mats = mats + usual * (m[2] or 1)
    end
    local key = F.AH.keyFor(r.out) or U.key("commodity", r.out)
    local product = A.estimate(key, history)
    if not product then
        return nil
    end
    return F.Market.unitNet(r.out, U.parseKey(key).kind, key, product) * math.max(1, r.n or 1) - mats
end

A.GOOD_DAY = 1.07 -- as Analytics' "Sell now"

-- The plan: what to do now, best gold a minute first ---------------------------------------------------
-- { id, gold (copper, nil when not known), minutes, count, items = { { name, gold, count } } }.
-- Gold is what doing it gains: the profit of a purchase; for posting and losing stock, what the
-- auction house pays above a merchant; for junk, what the merchant pays less what it cost.
-- Minutes are rough: a purchase or a post is a few seconds, a merchant sale is one click.
function A.plan()
    local out = {}
    local function add(id, gold, minutes, count, items)
        if (count or 0) > 0 then
            items = items or {}
            table.sort(items, function(a, b)
                local x, y = a.gold or -1, b.gold or -1
                if x ~= y then
                    return x > y
                end
                return tostring(a.name) < tostring(b.name)
            end)
            out[#out + 1] = { id = id, gold = gold, minutes = math.max(0.5, minutes), count = count, items = items }
        end
    end
    local deals, dealGold, bought = 0, 0, {}
    for _, d in ipairs(F.Deals.list or {}) do
        if U.finite(d.profit) and d.profit > 0 and (d.qty or 0) > 0 then
            local gain = math.max(0, A.gain(d))
            deals, dealGold = deals + 1, dealGold + gain
            bought[#bought + 1] = { name = d.name or nameOf(d.key), gold = gain }
        end
    end
    add("buy", dealGold, deals * 0.2, deals, bought)
    local post, postGold, posts = 0, nil, {}
    local counts = {} -- the bags read once, not once per item
    for _, b in ipairs(F.AH.bagItems()) do
        counts[b.key] = (counts[b.key] or 0) + b.count
    end
    -- What loses value has its own line: not counted under posting too.
    local positions = A.positions()
    local losingKey = {}
    for _, r in ipairs(positions) do
        losingKey[r.key] = r.verdict == "sell_now" or nil
    end
    local toPost = F.Trade.toPostAll(true)
    for _, b in ipairs(toPost) do
        if not losingKey[b.key] then
            local q = F.Trade.quote(b.key, b.id)
            post = post + 1
            local gain
            if q and U.finite(q.net) then
                local rule = F.Trade.rule(b.key)
                local units = math.max(0, (counts[b.key] or 0) - (rule and rule.keep or 0))
                gain = math.max(0, q.net - (U.finite(q.vendor) and q.vendor or 0)) * units
                postGold = (postGold or 0) + gain
            end
            posts[#posts + 1] = { name = nameOf(b.key, b.id), gold = gain }
        end
    end
    add("post", postGold, post * 0.15, post, posts)
    local junk, junkGold, junkOf, junkItems = 0, 0, {}, {}
    local held, costed = char().positions, {}
    for _, v in ipairs(F.Trade.vendorSellList()) do
        local gain = v.price or 0
        local p = held[v.key]
        if p and p.mode == "vendor" and (p.qty or 0) > 0 then
            -- Bought to sell to a merchant: only what is above its cost is gained.
            local units = math.min(v.count or 0, p.qty - (costed[v.key] or 0))
            costed[v.key] = (costed[v.key] or 0) + units
            gain = math.max(0, gain - (p.cost or 0) / p.qty * units)
        end
        junk, junkGold = junk + 1, junkGold + gain
        local item = junkOf[v.key]
        if not item then
            item = { name = nameOf(v.key, v.id), gold = 0 }
            junkOf[v.key] = item
            junkItems[#junkItems + 1] = item
        end
        item.gold = item.gold + gain
    end
    add("vendor", junkGold, 0.5, junk, junkItems)
    local under, lots, underGold = 0, {}, nil
    local list = F.Trade.undercutList()
    local advice = {}
    if list[1] then
        for _, plan in ipairs(F.Trade.fightPlans()) do
            advice[plan.auction.auctionID] = plan
        end
    end
    for _, a in ipairs(list) do
        under = under + 1
        -- What the advised way out is expected to bring above leaving the auction where it is.
        local plan = advice[a.auctionID]
        local best, wait = plan and plan.best, plan and plan.wait
        local gain
        if plan and plan.verdict == "wait" then
            gain = 0
        elseif best and U.finite(best.ev) and wait and U.finite(wait.ev) then
            gain = math.max(0, best.ev - wait.ev)
        end
        if gain then
            underGold = (underGold or 0) + gain
        end
        lots[#lots + 1] = {
            name = nameOf(a.key, a.id),
            gold = gain,
            count = a.qty,
            note = plan and plan.verdict == "wait" and F.Locale.text("wait") or nil,
        }
    end
    add("undercut", underGold, under * 0.2, under, lots)
    local cut, cutGold, losing = 0, 0, {}
    for _, r in ipairs(positions) do
        if r.verdict == "sell_now" then
            local gain = math.max(0, (r.net or 0) - (r.vendor or 0)) * r.qty
            cut, cutGold = cut + 1, cutGold + gain
            losing[#losing + 1] = { name = r.name, gold = gain }
        end
    end
    add("liquidate", cutGold, cut * 0.3, cut, losing)
    local queued, crafts, craftGold = 0, {}, nil
    local recipes, prices = char().recipes or {}, historyOf()
    for _, q in ipairs(A.queue()) do
        queued = queued + q.left
        local value = A.craftValue(recipes[q.id], prices)
        local gain = value and math.max(0, value) * q.left or nil
        if gain then
            craftGold = (craftGold or 0) + gain
        end
        crafts[#crafts + 1] = { name = q.name, gold = gain, count = q.left }
    end
    add("craft", craftGold, queued * 0.05, queued, crafts)
    -- Items that usually sell dearer at this time of the week (the scans' own pattern). No gold of
    -- its own: they are already counted under posting.
    local good, history = {}, historyOf()
    for _, b in ipairs(toPost) do
        local h = history[b.key]
        local t = h and F.Market.timing(h, clock())
        if t and t.ready and t.now >= A.GOOD_DAY and t.spread >= 0.08 then
            good[#good + 1] = { name = nameOf(b.key, b.id), note = "+" .. math.floor((t.now - 1) * 100 + 0.5) .. "%" }
        end
    end
    add("goodday", nil, #good * 0.15, #good, good)
    if not F.db.settings.sniper then
        -- What the player really took of its finds, not everything it saw.
        local _, _, taken = A.sniperRate()
        add("sniper", taken and taken > 0 and taken / 3 or nil, 20, 1)
    end
    table.sort(out, function(a, b)
        local x, y = (a.gold or -1) / a.minutes, (b.gold or -1) / b.minutes
        if x ~= y then
            return x > y
        end
        return a.id < b.id
    end)
    return out
end

-- The plan as the page shows it: it reads the bags and prices every item in them, so it is not
-- built again with each redraw.
A.PLAN_SECONDS = 2
function A.shownPlan()
    return cached("plan", A.plan, A.PLAN_SECONDS)
end

-- A hardcore realm (its scope carries " (HC)").
function A.hardcore()
    return tostring(F.Engine.scope()):find("%(HC%)") ~= nil
end

-- Holidays in the next two weeks (Compat.holidays): demand for their items rises before them.
function A.holidays()
    return cached("holidays", function()
        return F.Compat.holidays(14)
    end)
end

-- Since the last logout ----------------------------------------------------------------------------
-- What sold and came back while the character was away, in the chat tab. The journal learns of it
-- only from the mail, so the report waits for the mailbox to close (A.report).
function A.login()
    if A.reported or not F.db then
        return
    end
    A.reported = true
    F.Compat.openCalendar()
    local since = char().lastSeen
    A.since = U.finite(since) and since or nil
end

-- MAIL_CLOSED: said once, after the first mailbox visit that booked something.
function A.report()
    local since = A.since
    if not since or not F.db then
        return
    end
    local c = char()
    local sold, money, expired = 0, 0, 0
    for _, e in ipairs(c.journal or {}) do
        if (e.at or 0) > since then
            if e.kind == "sell" then
                sold, money = sold + (e.qty or 0), money + (e.amount or 0)
            elseif e.kind == "expired" then
                expired = expired + 1
            end
        end
    end
    local text = A.reportText(sold, money, expired)
    if text then
        A.since = nil
        F.Log.add("info", text)
    end
    return text
end

-- One chat line for what a mailbox visit booked: MAIL_SHOW marks the journal's end, MAIL_CLOSED
-- says what came after it.
local mailMark
function A.mailOpened()
    local journal = F.db and char().journal
    mailMark = journal and (journal[#journal] or true) or nil
end

function A.mailClosed()
    local mark = mailMark
    mailMark = nil
    if not mark then
        return nil
    end
    local sold, money, bought, back = 0, 0, 0, 0
    local journal = char().journal
    for i = #journal, 1, -1 do
        local e = journal[i]
        if e == mark then
            break
        end
        if e.kind == "sell" then
            sold, money = sold + (e.qty or 0), money + (e.amount or 0)
        elseif e.kind == "buy" then
            bought = bought + (e.qty or 0)
        elseif e.kind == "expired" or e.kind == "cancel" or e.kind == "return" then
            back = back + 1
        end
    end
    if sold == 0 and bought == 0 and back == 0 then
        return nil
    end
    local text = F.Locale.text("Mail: %d sold for %s, %d bought, %d auctions came back.")
    return string.format(text, sold, U.money(money), bought, back)
end

function A.reportText(sold, money, expired)
    if sold == 0 and expired == 0 then
        return nil
    end
    local L = F.Locale.text
    return string.format(
        L("While you were away: %d sold for %s, %d auctions came back."),
        sold,
        U.money(money),
        expired
    )
end

function A.logout()
    if F.db then
        char().lastSeen = clock()
        A.snapshot(false)
    end
end
