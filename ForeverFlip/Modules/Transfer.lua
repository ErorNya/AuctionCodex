-- Between houses: buy at one auction house of the realm, carry, sell at the other. The two are the
-- faction's own house and the neutral one of the goblin towns ("out" and "back"). A trip is the
-- list taken for one direction: what to buy, how many, and the most to pay each. It buys nothing
-- by itself: its items become shopping deals at the house they are bought in, and the stock they
-- bring is kept out of Post next and Post all until the player stands at the house it was bought
-- for. Prices come from F.Advisor.houses (the player's own scans of both houses, or newer shared
-- ones).
local F = ForeverFlip
local T = {}
F.Transfer = T

T.MIN_GAIN = 0.25 -- return the sale must still bring: the neutral house has few buyers

-- The two houses of a direction as scopes: from, to. Nil on a client with one house per realm.
function T.houses(direction)
    local side = F.Engine.homeSide()
    if side ~= "Alliance" and side ~= "Horde" then
        return nil
    end
    local home = F.Engine.realm() .. "-" .. side
    local neutral = F.Engine.realm() .. "-Neutral"
    if direction == "back" then
        return neutral, home
    end
    return home, neutral
end

-- When the house was last scanned, by the player or in the shared data; nil when never.
function T.scannedAt(scope)
    local market = F.db.markets and F.db.markets[scope] or {}
    local live = F.Scan and F.Scan.last
    local at = math.max(
        market.last and market.last.at or 0,
        market.syncScanAt or 0,
        live and live.scope == scope and live.at or 0
    )
    return at > 0 and at or nil
end

-- The trip worth taking now: { lines = { { key, name, qty, max, sell, net, cost, profit,
-- slots } }, cost, profit, slots, from, to }, best first, within the money one
-- deal may use of the gold on hand and the free bag slots.
function T.plan(direction, budget, slots)
    local from, to = T.houses(direction)
    if not from then
        return nil
    end
    local s = F.db.settings
    budget = budget or math.floor(F.Engine.wallet() * (s.spendShare or 0.8))
    slots = slots or F.AH.freeBagSlots()
    local candidates = {}
    for _, row in ipairs(F.Advisor.houses()) do
        if row.from == from and row.to == to and row.fresh and row.gain >= T.MIN_GAIN and row.carryMost > 0 then
            candidates[#candidates + 1] = row
        end
    end
    local function worth(row)
        return row.profit * math.max(1, row.carry)
    end
    table.sort(candidates, function(a, b)
        local x, y = worth(a), worth(b)
        if x ~= y then
            return x > y
        end
        return a.key < b.key
    end)
    local plan = { lines = {}, cost = 0, profit = 0, slots = 0, from = from, to = to }
    local perItem = math.floor(budget * (s.itemShare or 0.3))
    for _, row in ipairs(candidates) do
        local stack = row.stack or 1
        local room = math.min(budget - plan.cost, perItem)
        local qty = math.min(math.max(1, row.carry), math.floor(room / row.buy), (slots - plan.slots) * stack)
        local proceeds = qty >= 1 and F.Advisor.tripNet(row, qty)
        local profit = proceeds and proceeds - row.buy * qty
        if profit and profit >= math.max(s.minProfit or 0, row.buy * qty * T.MIN_GAIN) then
            local net = proceeds / qty
            local line = {
                key = row.key,
                name = row.name,
                qty = qty,
                max = math.floor(net / (1 + T.MIN_GAIN)),
                sell = row.sell,
                net = net,
                cost = row.buy * qty,
                profit = profit,
                slots = math.ceil(qty / stack),
            }
            plan.lines[#plan.lines + 1] = line
            plan.cost = plan.cost + line.cost
            plan.profit = plan.profit + line.profit
            plan.slots = plan.slots + line.slots
        end
    end
    return plan
end

-- The trip under way
function T.trip()
    local trip = F.db and F.db.trip
    return type(trip) == "table" and type(trip.items) == "table" and trip or nil
end

local function carried()
    F.db.carried = type(F.db.carried) == "table" and F.db.carried or {}
    return F.db.carried
end

function T.start(direction)
    local plan = T.plan(direction)
    if not plan or #plan.lines == 0 then
        return false
    end
    local items = {}
    for _, line in ipairs(plan.lines) do
        items[line.key] = {
            name = line.name,
            qty = line.qty,
            bought = 0,
            max = line.max,
            sell = line.sell,
            net = line.net,
            profit = line.profit,
            cost = line.cost,
        }
    end
    F.db.trip = { direction = direction, from = plan.from, to = plan.to, at = F.Engine.clock(), items = items }
    F.Engine.changed()
    return true
end

-- Ends the trip: what was bought for it is ordinary stock again.
function T.cancel()
    local trip = T.trip()
    for key in pairs(trip and trip.items or {}) do
        F.Deals.removeShop(key, true)
    end
    F.db.trip = nil
    F.db.carried = nil
    F.Engine.changed()
end

-- The keys still to buy, when the open house is the one the trip buys at.
function T.wanted()
    local trip, out = T.trip(), {}
    if trip and F.Engine.scope() == trip.from then
        for key, e in pairs(trip.items) do
            if e.bought < e.qty then
                out[#out + 1] = key
            end
        end
        table.sort(out)
    end
    return out
end

-- The shopping entry of an item of the trip (F.Shopping.entry), at the buying house only.
function T.order(key)
    local trip = T.trip()
    local e = trip and trip.items[key]
    if not e or e.bought >= e.qty or F.Engine.scope() ~= trip.from then
        return nil
    end
    return {
        max = e.max,
        qty = e.qty - e.bought,
        name = e.name,
        resell = e.sell,
        net = e.net,
        transfer = true,
    }
end

function T.bought(key, qty, paid)
    local trip = T.trip()
    local e = trip and trip.items[key]
    if not e or F.Engine.scope() ~= trip.from then
        return
    end
    qty = qty or 1
    if F.Util.finite(paid) and paid >= 0 and e.cost and e.qty > 0 then
        e.unitCost = e.unitCost or e.cost / e.qty
        e.cost = e.cost + paid - e.unitCost * qty
        e.profit = math.floor(e.net * e.qty - e.cost + 0.5)
    end
    e.bought = e.bought + qty
    carried()[key] = trip.to
end

-- Stock bought for the other house, while the player is not there.
function T.carrying(key)
    local to = F.db and type(F.db.carried) == "table" and F.db.carried[key]
    if not to or to == F.Engine.scope() then
        return false
    end
    local p = F.Engine.char().positions[key]
    return p ~= nil and p.strategy == "transfer" and (p.qty or 0) > 0
end
