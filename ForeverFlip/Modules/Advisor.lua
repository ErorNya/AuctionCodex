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
local F = ForeverFlip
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
local function cached(name, fn)
    local scope, now = F.Engine.scope(), clock()
    local c = cache[name]
    if c and c.scope == scope and now - c.at < A.CACHE_SECONDS then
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
    return item and item.name or key
end

-- Usual price and Est./day (at the usual price) of an item, and its history; nil without a price.
function A.estimate(key, history)
    history = history or historyOf()
    local h = key and history[key]
    local usual = h and F.Market.usual(h)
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
function A.capital()
    local cash = F.Engine.wallet()
    local stock = 0
    for _, p in pairs(char().positions) do
        stock = stock + (U.finite(p.cost) and p.cost or 0)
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
    return d.profit / d.cost / math.max(days, 1 / 24), days
end

-- The deals found now, fastest money first (at most n).
function A.fastDeals(n)
    local out = {}
    for _, d in ipairs(F.Deals.list or {}) do
        local t, days = A.turnover(d)
        if t and d.profit > 0 then
            out[#out + 1] = { deal = d, turnover = t, days = days }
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

-- The stock held, against the market -----------------------------------------------------------------
-- Each position: what it cost, where it sells now (one step under the cheapest lot, never above the
-- usual price), the money it brings or loses there, the days the market needs to take it, and a
-- verdict: sell_now (sells below its cost and slowly, or nothing of it sold for days), vendor (a
-- merchant pays more), slow (over a week to sell), wait (below cost, but it sells fast), hold.
A.STALE_DAYS, A.SLOW_DAYS = 3, 7
function A.review(p, key, now)
    now = now or clock()
    local item = U.parseKey(key)
    local qty = math.max(1, p.qty or 1)
    local unit = (p.cost or 0) / qty
    local usual, perDay, h = A.estimate(key)
    local cheapest = F.Trade.freshCheapest(key) or (h and type(h.scan) == "table" and h.scan.low) or nil
    local exit
    if U.finite(cheapest) and cheapest > 0 then
        exit = U.below(cheapest, item and item.kind)
    end
    if U.finite(usual) and (not exit or exit > usual) then
        exit = U.stepDown(usual, item and item.kind)
    end
    local net = U.finite(exit) and exit > 0 and F.Market.net(exit, 1) or nil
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
        if type(p) == "table" and (p.qty or 0) > 0 then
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

A.FOUND_AGAIN = 600 -- the same item found again within 10 minutes is the same lot
A.foundAt = {}
function A.onFound(d)
    if type(d) ~= "table" or not d.key or not U.finite(d.profit) or d.profit <= 0 then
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
                A.foundAt[key] = nil
            end
        end
    end
    local s = A.stats()
    s.found, s.foundProfit = s.found + 1, s.foundProfit + math.floor(d.profit)
end

function A.onBought(op)
    if type(op) ~= "table" then
        return
    end
    local s = A.stats()
    s.bought = s.bought + 1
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
            local product = ok and uses and A.estimate(F.AH.keyFor(r.out) or U.key("commodity", r.out), history)
            if product and mats > 0 then
                local value = F.Market.net(product, math.max(1, r.n or 1))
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
function A.cutOf(scope)
    local cut = F.db.cuts and F.db.cuts[scope]
    if U.finite(cut) and cut > 0 then
        return cut
    end
    return tostring(scope):find("Neutral") and 0.15 or 0.05
end

local function lowOf(h)
    if type(h) ~= "table" then
        return nil
    end
    local low = type(h.scan) == "table" and h.scan.low or nil
    if not U.finite(low) and type(h.days) == "table" and h.days[#h.days] then
        low = h.days[#h.days].min
    end
    return U.finite(low) and low > 0 and low or nil
end

function A.houses()
    return cached("houses", A.compareHouses)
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
    for _, from in ipairs(scopes) do
        local fromHistory = historyOf(from)
        for _, to in ipairs(scopes) do
            if to ~= from then
                local toHistory, cut = historyOf(to), A.cutOf(to)
                for key, h in pairs(fromHistory) do
                    local buy = lowOf(h)
                    local usual, perDay
                    if buy and toHistory[key] then
                        usual, perDay = A.estimate(key, toHistory)
                    end
                    if usual and perDay and perDay >= A.HOUSE_PER_DAY then
                        local sell = usual * (1 - cut)
                        local gain = (sell - buy) / buy
                        if gain >= A.HOUSE_GAIN then
                            out[#out + 1] = {
                                key = key,
                                name = nameOf(key),
                                from = from,
                                to = to,
                                buy = buy,
                                sell = usual,
                                gain = gain,
                                profit = sell - buy,
                                perDay = perDay,
                                here = from == here,
                            }
                        end
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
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
-- whether that is under the player's last price: F.db.rivals[scope][name] = { under, cheapest,
-- items = { key = true }, at }.
function A.noteRival(key, rows)
    local first = type(rows) == "table" and rows[1]
    local name = first and first.owner
    if type(name) ~= "string" or name == "" or F.AH.isPlayer(name) then
        return
    end
    local scope = F.Engine.scope()
    F.db.rivals = type(F.db.rivals) == "table" and F.db.rivals or {}
    local house = F.db.rivals[scope] or {}
    F.db.rivals[scope] = house
    local r = house[name] or { under = 0, cheapest = 0, items = {} }
    house[name] = r
    r.cheapest, r.at = r.cheapest + 1, clock()
    r.items[key] = true
    local mine = F.db.lastPosted and F.db.lastPosted[key]
    if U.finite(mine) and U.finite(first.unit) and first.unit < mine then
        r.under = r.under + 1
        r.lastUnder = clock()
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

-- A seller who undercut the player 5 times or more, on average within a day of watching, is one
-- not to fight: each repost costs a deposit and the price only goes down.
A.FIGHT_LIMIT = 5
function A.rivals()
    local out = {}
    for name, r in pairs((F.db.rivals or {})[F.Engine.scope()] or {}) do
        local items = 0
        for _ in pairs(r.items or {}) do
            items = items + 1
        end
        out[#out + 1] = {
            name = name,
            under = r.under or 0,
            cheapest = r.cheapest or 0,
            items = items,
            at = r.at,
            avoid = (r.under or 0) >= A.FIGHT_LIMIT,
        }
    end
    table.sort(out, function(a, b)
        if a.under ~= b.under then
            return a.under > b.under
        end
        return a.name < b.name
    end)
    return out
end

-- Stock of every character -------------------------------------------------------------------------
-- The bags (and the bank while it is open) of each character, by item ID: char().stock = { bags,
-- bank, at }. Another character's stock stops a buy of what is already held elsewhere.
local function readBags(list)
    local out = {}
    for _, bag in ipairs(list) do
        for slot = 1, F.Compat.bagSlots(bag) do
            local info = F.Compat.bagItem(bag, slot)
            if type(info) == "table" and info.itemID then
                out[info.itemID] = (out[info.itemID] or 0) + (info.stackCount or 1)
            end
        end
    end
    return out
end

function A.bagsChanged()
    A.bagsDirty = A.bagsDirty or clock()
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

-- Every item held by any character of the realm: { id, name, owners = { name = units }, total, value }.
function A.warehouse()
    return cached("warehouse", A.countWarehouse)
end

function A.countWarehouse()
    local realm = F.Engine.realm()
    local history = historyOf()
    local items = {}
    for owner, c in pairs(F.db.chars or {}) do
        if type(owner) == "string" and owner:sub(1, #realm + 1) == realm .. "-" and type(c.stock) == "table" then
            local who = owner:sub(#realm + 2)
            for _, place in ipairs({ "bags", "bank" }) do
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

-- Units of an item held by the realm's other characters.
function A.heldElsewhere(id)
    local realm, me = F.Engine.realm(), F.Engine.owner()
    local n = 0
    for owner, c in pairs(F.db.chars or {}) do
        if owner ~= me and type(owner) == "string" and owner:sub(1, #realm + 1) == realm .. "-" then
            local s = type(c.stock) == "table" and c.stock or {}
            n = n + ((s.bags or {})[id] or 0) + ((s.bank or {})[id] or 0)
        end
    end
    return n
end

-- Merchants with limited stock (Merchant.learnLimited): what a visit brings on the auction house.
function A.limited()
    local history = historyOf()
    local out = {}
    for id, e in pairs(F.db.limited or {}) do
        local key = F.AH.keyFor(id) or U.key("commodity", id)
        local usual, perDay = A.estimate(key, history)
        local each = usual and F.Market.net(usual, 1) - (e.price or 0) or nil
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
    F.Engine.changed()
    return left
end

function A.crafted(recipeID)
    local q = char().craftQueue
    if type(q) == "table" and q[recipeID] then
        q[recipeID] = q[recipeID] > 1 and q[recipeID] - 1 or nil
        F.Engine.changed()
    end
end

function A.clearQueue()
    char().craftQueue = nil
    F.Engine.changed()
end

-- The queue with the materials still missing: { id, name, left, missing = { { id, need } } }.
function A.queue()
    local out = {}
    local recipes = char().recipes or {}
    for id, left in pairs(char().craftQueue or {}) do
        local r = recipes[id]
        if type(r) == "table" then
            local missing = {}
            for _, m in ipairs(r.r or {}) do
                local need = (m[2] or 1) * left - F.Crafting.have(m[1])
                if need > 0 then
                    missing[#missing + 1] = { id = m[1], need = need }
                end
            end
            out[#out + 1] = { id = id, name = r.name, left = left, missing = missing }
        end
    end
    table.sort(out, function(a, b)
        return tostring(a.name) < tostring(b.name)
    end)
    return out
end

function A.shopQueue()
    local added = 0
    for _, q in ipairs(A.queue()) do
        added = added + (F.Crafting.shopMaterials(q.id, q.left) or 0)
    end
    return added
end

-- The plan: what to do now, best gold a minute first ---------------------------------------------------
-- { id, gold (copper, nil when not known), minutes, count }. Minutes are rough: a purchase or a post
-- is a few seconds, a merchant sale is one click.
function A.plan()
    local out = {}
    local function add(id, gold, minutes, count)
        if (count or 0) > 0 then
            out[#out + 1] = { id = id, gold = gold, minutes = math.max(0.5, minutes), count = count }
        end
    end
    local deals, dealGold = 0, 0
    for _, d in ipairs(F.Deals.list or {}) do
        if U.finite(d.profit) and d.profit > 0 and (d.qty or 0) > 0 then
            deals, dealGold = deals + 1, dealGold + d.profit
        end
    end
    add("buy", dealGold, deals * 0.2, deals)
    local post, postGold = 0, 0
    for _, b in ipairs(F.Trade.toPostAll(true)) do
        local q = F.Trade.quote(b.key, b.id)
        post = post + 1
        if q and U.finite(q.net) then
            postGold = postGold + q.net * F.Trade.bagCount(b.key)
        end
    end
    add("post", postGold, post * 0.15, post)
    local junk, junkGold = 0, 0
    for _, v in ipairs(F.Trade.vendorSellList()) do
        junk, junkGold = junk + 1, junkGold + (v.price or 0)
    end
    add("vendor", junkGold, 0.5, junk)
    local under = #F.Trade.undercutList()
    add("undercut", nil, under * 0.2, under)
    local cut, cutGold = 0, 0
    for _, r in ipairs(A.positions()) do
        if r.verdict == "sell_now" then
            cut, cutGold = cut + 1, cutGold + math.max(0, (r.net or 0) * r.qty)
        end
    end
    add("liquidate", cutGold, cut * 0.3, cut)
    local queued = 0
    for _, q in ipairs(A.queue()) do
        queued = queued + q.left
    end
    add("craft", nil, queued * 0.05, queued)
    if not F.db.settings.sniper then
        local rate = A.sniperRate()
        add("sniper", rate and rate / 3 or nil, 20, 1)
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

-- A hardcore realm (its scope carries " (HC)").
function A.hardcore()
    return tostring(F.Engine.scope()):find("%(HC%)") ~= nil
end

-- Holidays in the next two weeks (Compat.holidays): demand for their items rises before them.
function A.holidays()
    return F.Compat.holidays(14)
end

-- Since the last logout ----------------------------------------------------------------------------
-- At login: what sold, expired and went to merchants while the character was away, in the chat tab.
function A.login()
    if A.reported or not F.db then
        return
    end
    A.reported = true
    F.Compat.openCalendar()
    local c = char()
    local since = c.lastSeen
    if not U.finite(since) then
        return
    end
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
        F.Log.add("info", text)
    end
    return text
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
