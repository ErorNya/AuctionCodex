-- Levelling a crafting profession: which recipes to craft from the skill now to a target, what to
-- learn on the way and what to buy. P.plan is a calculation over the recipe table the addon ships
-- (F.Static.recipes) and the prices it is given; P.now fills those in from the game.
local F = ForeverFlip
local U = F.Util
local P = {}
F.Levelling = P

P.LINES = { 171, 164, 333, 202, 165, 197, 129 }
P.NAMES = {
    [129] = "First Aid",
    [164] = "Blacksmithing",
    [165] = "Leatherworking",
    [171] = "Alchemy",
    [197] = "Tailoring",
    [202] = "Engineering",
    [333] = "Enchanting",
}
P.MAX_SKILL = 300
P.ROUTES = { "cheapest", "balanced", "fastest" }

-- Profession ranks: trained at `skill` (and character `level`) to raise the cap from `cap`.
P.RANKS = {
    { name = "Journeyman", cap = 75, skill = 50, level = 10, cost = 500 },
    { name = "Expert", cap = 150, skill = 125, level = 20, cost = 5000 },
    { name = "Artisan", cap = 225, skill = 200, level = 35, cost = 50000 },
}
-- First Aid: Expert comes from a book, Artisan from a quest.
P.RANKS_BY_LINE = {
    [129] = {
        { name = "Journeyman", cap = 75, skill = 50, level = 0, cost = 500 },
        { name = "Expert", cap = 150, skill = 125, level = 0, cost = 10000, how = "book", item = 16084 },
        { name = "Artisan", cap = 225, skill = 225, level = 35, cost = 0, how = "quest" },
    },
}

local MAX_DEPTH = 3 -- how deep intermediates are crafted
-- Yellow recipes do not give a point every time: counts are planned to be enough 49 times in 50
-- (the average plus 2.054 spreads).
local SAFE_Z = 2.054
local BALANCED_CRAFT = 0.25 -- balanced: a craft also counts as this share of the cheapest point
local FAST_SAME = 0.05 -- fastest: counts of crafts this close are the same, gold decides
local OVER_LISTED = 2 -- buying more than is listed counts the extra at this many times the price

-- The recipe table
local unpacked, spellsOf = {}, {}

function P.recipe(line, spell)
    local key = line .. ":" .. spell
    if unpacked[key] then
        return unpacked[key]
    end
    local packed = F.Static.recipes[line] and F.Static.recipes[line][spell]
    if not packed then
        return nil
    end
    local f = {}
    for v in (packed .. ","):gmatch("([^,]*),") do
        f[#f + 1] = v
    end
    local yellow, grey, source = tonumber(f[2]), tonumber(f[3]), f[5]
    local r = {
        spell = spell,
        learn = tonumber(f[1]),
        yellow = yellow,
        green = math.floor((yellow + grey) / 2),
        grey = grey,
        skillUps = tonumber(f[4]),
        trainer = source == "T" or tonumber(source) ~= nil,
        unknown = source == "U", -- no source lists it: only once learned
        specialization = tonumber(source),
        cost = tonumber(f[6]),
        item = tonumber(f[7]) or 0,
        makes = tonumber(f[8]) or 1,
        reagents = {},
    }
    for i = 9, #f do
        local item, count = f[i]:match("^(%d+):(%d+)$")
        if item then
            r.reagents[#r.reagents + 1] = { tonumber(item), tonumber(count) }
        end
    end
    unpacked[key] = r
    return r
end

-- The recipe item teaching it: { items, A, H (cheapest vendor price of the side) }.
function P.pattern(line, spell)
    local packed = F.Static.patterns[line] and F.Static.patterns[line][spell]
    if not packed then
        return nil
    end
    local items, _, a, h = packed:match("^([^,]*),([^,]*),([^,]*),([^,]*),")
    local p = { items = {}, A = tonumber(a), H = tonumber(h) }
    for id in (items or ""):gmatch("%d+") do
        p.items[#p.items + 1] = tonumber(id)
    end
    return p
end

function P.spells(line)
    local list = spellsOf[line]
    if not list then
        list = {}
        for spell in pairs(F.Static.recipes[line] or {}) do
            list[#list + 1] = spell
        end
        table.sort(list)
        spellsOf[line] = list
    end
    return list
end

-- The chance one craft gives a point: always below yellow, then falling to none at grey.
function P.chance(r, skill)
    if skill >= r.grey then
        return 0
    end
    if skill < r.yellow or r.grey <= r.yellow then
        return 1
    end
    return (r.grey - skill) / (r.grey - r.yellow)
end

-- Asked once per item: the plan weighs the same materials at every skill point.
local function once(read)
    local seen = {}
    return function(item)
        local v = seen[item]
        if v == nil then
            v = read and read(item) or false
            seen[item] = v
        end
        return v or nil
    end
end

-- Among the recipes that give points: one with known prices before one without, orange and
-- yellow before green, then by the route's own measure.
local function pick(candidates, route)
    local anyKnown, anyBright = false, false
    for _, c in ipairs(candidates) do
        anyKnown = anyKnown or c.per ~= nil
    end
    for _, c in ipairs(candidates) do
        anyBright = anyBright or (c.per ~= nil) == anyKnown and not c.green
    end
    local class, cheapest = {}, nil
    for _, c in ipairs(candidates) do
        if (c.per ~= nil) == anyKnown and (not c.green or not anyBright) then
            class[#class + 1] = c
            if c.per and (not cheapest or c.per < cheapest) then
                cheapest = c.per
            end
        end
    end
    local craftValue = route == "balanced" and cheapest and BALANCED_CRAFT * cheapest or 0
    local function better(a, b)
        if anyKnown then
            if route == "fastest" and math.abs(a.crafts - b.crafts) > FAST_SAME * math.min(a.crafts, b.crafts) then
                return a.crafts < b.crafts
            end
            local x, y = a.per + a.crafts * craftValue, b.per + b.crafts * craftValue
            if x ~= y then
                return x < y
            end
        end
        if a.chance ~= b.chance then
            return a.chance > b.chance
        end
        return a.r.spell < b.r.spell
    end
    local best
    for _, c in ipairs(class) do
        if not best or better(c, best) then
            best = c
        end
    end
    return best, anyKnown
end

local function recipeCosts(o)
    local line = o.line
    local known, specs = o.known or {}, o.specializations or {}
    local price, vendorPrice = once(o.price), once(o.vendor)
    -- What the player already has is free until the plan has used it up.
    local owned, stock = {}, {}
    local function left(item)
        if owned[item] == nil then
            owned[item] = o.have and o.have(item) or 0
            stock[item] = owned[item]
        end
        return stock[item]
    end
    local recipes, makers, material = {}, {}, {}
    for _, spell in ipairs(P.spells(line)) do
        local r = P.recipe(line, spell)
        recipes[#recipes + 1] = r
        if r.item > 0 then
            makers[r.item] = makers[r.item] or {}
            table.insert(makers[r.item], r)
        end
        for _, reagent in ipairs(r.reagents) do
            material[reagent[1]] = true
        end
    end
    -- What a merchant pays for one craft's product; not for what the profession uses later.
    local function vendorBack(r)
        if not o.vendor or r.item <= 0 or material[r.item] then
            return 0
        end
        return (vendorPrice(r.item) or 0) * r.makes
    end
    local learned, patternPrices, listedCache = {}, {}, {}
    local choosing = true
    local function patternCost(r)
        if r.trainer or not o.patternPrice then
            return nil
        end
        if patternPrices[r.spell] == nil then
            patternPrices[r.spell] = o.patternPrice(r.spell) or false
        end
        return patternPrices[r.spell] or nil
    end
    local function learnCost(r)
        if r.trainer then
            return r.cost
        end
        return patternCost(r)
    end
    -- A recipe from an item counts like a trainer's when the item has a price; without one it is a
    -- last resort (`fallback`).
    local function available(r, skill, fallback)
        if known[r.spell] or learned[r.spell] then
            return true
        end
        if not r.learn or r.learn > skill then
            return false
        end
        if r.trainer then
            return not r.unknown and (not r.specialization or specs[r.specialization] == true)
        end
        return patternCost(r) ~= nil or fallback == true and not r.unknown
    end
    -- The price of one when `need` more are wanted: while choosing, what is past the listings
    -- counts dearer.
    local function bought(item, need)
        local p = price(item)
        if not p or not choosing or need <= 0 or not o.listed then
            return p
        end
        if listedCache[item] == nil then
            listedCache[item] = o.listed(item) or false
        end
        local listed = listedCache[item]
        local buy = need - math.max(0, left(item))
        if not listed or buy <= 0 then
            return p
        end
        local used = math.max(0, -left(item))
        local over = math.max(0, used + buy - listed) - math.max(0, used - listed)
        return p * (1 + (OVER_LISTED - 1) * over / need)
    end
    local memo
    -- The cost of one unit when `need` are wanted: buying, or crafting when cheaper (or the only
    -- way). What the player has is free only when it covers all of `need`.
    local function unitCost(item, skill, depth, seen, need)
        local key = item .. ":" .. need
        if memo[key] then
            return memo[key][1] or nil, memo[key][2]
        end
        local best, via = bought(item, need), nil
        if left(item) >= need then
            best = 0
        end
        if best ~= 0 and depth < MAX_DEPTH then
            for _, m in ipairs(makers[item] or {}) do
                if available(m, skill) and not seen[m.spell] then
                    seen[m.spell] = true
                    local total = 0
                    for _, reagent in ipairs(m.reagents) do
                        local c = unitCost(reagent[1], skill, depth + 1, seen, reagent[2] * need / m.makes)
                        if not c then
                            total = nil
                            break
                        end
                        total = total + c * reagent[2]
                    end
                    seen[m.spell] = nil
                    if total and (not best or total / m.makes < best) then
                        best, via = total / m.makes, m
                    end
                end
            end
        end
        memo[key] = { best or false, via }
        return best, via
    end
    local function craftCost(r, skill, perPoint)
        local total = 0
        for _, reagent in ipairs(r.reagents) do
            local need = reagent[2] * (perPoint or 1)
            local c = unitCost(reagent[1], skill, 1, { [r.spell] = true }, need)
            if c == 0 and perPoint and left(reagent[1]) < need then
                c = bought(reagent[1], need)
            end
            if not c then
                return nil
            end
            total = total + c * reagent[2]
        end
        return total
    end
    -- The base materials behind `count` of an item, added into `into`.
    local function expand(item, count, skill, depth, into)
        memo = {}
        local _, via = unitCost(item, skill, depth, {}, count)
        if via then
            local crafts = math.ceil(count / via.makes)
            for _, reagent in ipairs(via.reagents) do
                expand(reagent[1], reagent[2] * crafts, skill, depth + 1, into)
            end
            return via, crafts
        end
        into[item] = (into[item] or 0) + count
    end
    local function use(mats)
        for item, n in pairs(mats) do
            stock[item] = left(item) - n
        end
    end
    local function startStep()
        memo = {}
    end
    local function resetStock()
        choosing = false
        for item, n in pairs(owned) do
            stock[item] = n
        end
    end
    return {
        recipes = recipes,
        known = known,
        learned = learned,
        price = price,
        owned = owned,
        startStep = startStep,
        resetStock = resetStock,
        available = available,
        craftCost = craftCost,
        learnCost = learnCost,
        vendorBack = vendorBack,
        expand = expand,
        use = use,
    }
end

local function chooseRecipes(o, costs, target)
    local route = o.route or "cheapest"
    -- One point at a time: the recipe that costs the least for it (materials and learning), less
    -- what a merchant pays for the product. Auction sales of what is made are not counted: a route
    -- that "pays" by flooding the market costs gold in the end.
    local picks, skill, gap = {}, o.skill, nil
    while skill < target do
        costs.startStep()
        local best
        for pass = 1, 2 do
            local candidates = {}
            for _, r in ipairs(costs.recipes) do
                local chance = costs.available(r, skill, pass == 2) and P.chance(r, skill) or 0
                if chance > 0 then
                    local p = chance * r.skillUps
                    local c = costs.craftCost(r, skill, 1 / p)
                    local per
                    if c then
                        per = math.max(0, c - costs.vendorBack(r)) / p
                        if not (costs.known[r.spell] or costs.learned[r.spell]) then
                            per = per + (costs.learnCost(r) or 0) / math.max(1, math.min(r.grey, target) - skill)
                        end
                    end
                    candidates[#candidates + 1] =
                        { r = r, per = per, chance = chance, crafts = 1 / p, green = skill >= r.green }
                end
            end
            local priced
            best, priced = pick(candidates, route)
            if best and (priced or pass == 2) then
                break
            end
        end
        if not best then
            gap = skill
            break
        end
        local r = best.r
        if not costs.known[r.spell] then
            costs.learned[r.spell] = true
        end
        local p = best.chance * r.skillUps
        -- Crafts until the point comes: 1/p on average, with variance (1-p)/p^2.
        picks[#picks + 1] = { r = r, skill = skill, crafts = 1 / p, spread = math.max(0, 1 - p) / (p * p) }
        if o.have or o.listed then
            local mats = {}
            for _, reagent in ipairs(r.reagents) do
                costs.expand(reagent[1], reagent[2] / p, skill, 1, mats)
            end
            costs.use(mats)
        end
        skill = skill + 1
    end
    return picks, gap
end

-- The plan
-- o = { line, skill, target, maxSkill, level, route, badLuck (false: average counts),
--   known = { [spell] = true }, specializations = { [spell] = true },
--   price(item), vendor(item) (what a merchant pays), patternPrice(spell), have(item), listed(item) }
-- Returns { from, to, steps, materials = { [item] = count }, training, patternCost, vendorBack,
--   unknownPrices, unknownTraining, gap (the skill no recipe gets past) }.
function P.plan(o)
    local target = o.target or P.MAX_SKILL
    local costs = recipeCosts(o)
    local picks, gap = chooseRecipes(o, costs, target)
    -- Recount from the original stock at real prices once the route is fixed.
    costs.resetStock()
    local z = o.badLuck == false and 0 or SAFE_Z
    local plan = {
        from = o.skill,
        to = gap or target,
        gap = gap,
        steps = {},
        materials = {},
        unknownPrices = {},
        training = 0,
        patternCost = 0,
        vendorBack = 0,
        unknownTraining = false,
    }
    local ranks = P.RANKS_BY_LINE[o.line] or P.RANKS
    local function rankAt(s)
        for _, rank in ipairs(ranks) do
            if s == rank.cap and (not o.maxSkill or o.maxSkill <= rank.cap) then
                return rank
            end
        end
    end
    local average, exact, spread = {}, {}, {}
    local taught = {}
    local i = 1
    while i <= #picks do
        local first = picks[i]
        local rank = rankAt(first.skill)
        if rank then
            local cost = rank.cost
            if rank.how == "book" then
                local ah = costs.price(rank.item)
                cost = ah and ah < cost and ah or cost
            end
            plan.steps[#plan.steps + 1] = {
                kind = "rank",
                rank = rank,
                cost = cost,
                from = first.skill,
                to = first.skill,
                levelShort = o.level ~= nil and o.level < rank.level or nil,
            }
            plan.training = plan.training + cost
        end
        local r = first.r
        local step = { kind = "craft", spell = r.spell, recipe = r, from = first.skill, to = first.skill + 1 }
        local expected, variance = first.crafts, first.spread
        i = i + 1
        while i <= #picks and picks[i].r == r and not rankAt(picks[i].skill) do
            expected, variance = expected + picks[i].crafts, variance + picks[i].spread
            step.to = picks[i].skill + 1
            i = i + 1
        end
        step.crafts = math.ceil(expected - 1e-9)
        step.safe = math.ceil(step.crafts + z * math.sqrt(variance) - 1e-9)
        plan.vendorBack = plan.vendorBack + costs.vendorBack(r) * step.crafts
        if not costs.known[r.spell] and not taught[r.spell] then
            taught[r.spell] = true
            step.learn = { cost = costs.learnCost(r), pattern = not r.trainer or nil }
            if not step.learn.cost then
                plan.unknownTraining = true
            elseif step.learn.pattern then
                plan.patternCost = plan.patternCost + step.learn.cost
            else
                plan.training = plan.training + step.learn.cost
            end
        end
        local mats = {}
        for _, reagent in ipairs(r.reagents) do
            costs.expand(reagent[1], reagent[2] * step.crafts, step.from, 1, mats)
        end
        step.materials = {}
        for item, count in pairs(mats) do
            step.materials[#step.materials + 1] = { item, count }
        end
        table.sort(step.materials, function(a, b)
            return a[1] < b[1]
        end)
        step.costPerCraft = P.materialValue(step, costs.price)
        costs.use(mats)
        for item, n in pairs(mats) do
            local per = n / step.crafts
            average[item] = (average[item] or 0) + n
            exact[item] = (exact[item] or 0) + per * expected
            spread[item] = (spread[item] or 0) + per * per * variance
        end
        plan.steps[#plan.steps + 1] = step
    end
    -- What to buy: enough 49 times in 50, except for what the player already has enough of.
    for item, n in pairs(average) do
        local mine = costs.owned[item] or 0
        local safe = math.max(n, math.ceil(n + z * math.sqrt(spread[item]) - 1e-9))
        if mine >= exact[item] - 1e-9 then
            safe = math.min(safe, mine)
        end
        plan.materials[item] = safe
        if not costs.price(item) and safe > mine then
            plan.unknownPrices[item] = true
        end
    end
    return plan
end

function P.materialValue(step, price)
    local total = 0
    for _, reagent in ipairs(step.materials) do
        local unit = price(reagent[1])
        if not unit then
            return nil
        end
        total = total + unit * reagent[2]
    end
    return total / step.crafts
end

-- What the plan still needs bought, dearest first, and the gold in all.
function P.shopping(plan, have, price, listed)
    local list, total = {}, plan.training + plan.patternCost - plan.vendorBack
    local byItem = {}
    for item, need in pairs(plan.materials) do
        local got = math.min(need, have(item) or 0)
        local unit = price(item)
        local row = { item = item, need = need, have = got, buy = need - got, unit = unit }
        local n = listed and row.buy > 0 and listed(item)
        if n and row.buy > n then
            row.listed = n
        end
        row.cost = unit and row.buy * unit or nil
        total = total + (row.cost or 0)
        list[#list + 1] = row
        byItem[item] = row
    end
    local function unitOf(item)
        return byItem[item] and byItem[item].unit
    end
    for _, step in ipairs(plan.steps or {}) do
        if step.materials then
            step.costPerCraft = P.materialValue(step, unitOf)
        end
    end
    table.sort(list, function(a, b)
        if (a.cost or -1) ~= (b.cost or -1) then
            return (a.cost or -1) > (b.cost or -1)
        end
        return a.item < b.item
    end)
    return list, total, byItem
end

-- From the game
-- The character's skill and cap in a profession of the table, or nil when not learned.
function P.skillOf(line)
    for _, p in ipairs(F.Crafting.professions()) do
        if p.line == line then
            return p.rank, p.maxRank
        end
    end
end

-- Bags, bank and mail, as Crafting counts them.
function P.have(item)
    return F.Crafting.have(item)
end

function P.price(item)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    return (F.Crafting.buyCost(history, item))
end

-- Units listed at the last full scan; nil when a merchant is the source or nothing is known.
function P.listed(item)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local _, from = F.Crafting.buyCost(history, item)
    if from ~= "auction" then
        return nil
    end
    local kind = F.AH.kindOf(item)
    local h = kind and history[U.key(kind, item)]
    return h and h.units or nil
end

function P.now(line, skill, target, route)
    local rank, maxRank = P.skillOf(line)
    local known, specs = {}, {}
    for _, spell in ipairs(P.spells(line)) do
        if F.Compat.spellKnown(spell) == true then
            known[spell] = true
        end
        local s = P.recipe(line, spell).specialization
        if s and specs[s] == nil then
            specs[s] = F.Compat.spellKnown(s) == true
        end
    end
    local side = UnitFactionGroup and UnitFactionGroup("player") == "Horde" and "H" or "A"
    return P.plan({
        line = line,
        skill = skill or rank or 1,
        target = target or P.MAX_SKILL,
        maxSkill = rank and maxRank or nil,
        level = UnitLevel and UnitLevel("player") or nil,
        route = route,
        known = known,
        specializations = specs,
        price = P.price,
        vendor = function(item)
            return F.AH.vendorPrice(item)
        end,
        have = P.have,
        listed = P.listed,
        patternPrice = function(spell)
            local pattern = P.pattern(line, spell)
            if not pattern then
                return nil
            end
            local best = pattern[side]
            for _, item in ipairs(pattern.items) do
                local ah = P.price(item)
                if ah and (not best or ah < best) then
                    best = ah
                end
            end
            return best
        end,
    })
end
