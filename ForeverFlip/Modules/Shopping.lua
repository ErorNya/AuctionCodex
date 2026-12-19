-- Shopping list and ignored items. A shopping entry is an item the player wants at or below a
-- price ("Linen Cloth up to 30c"); any lot at or below it becomes a "shop" deal, found by the full
-- scan, the sniper and the player's own searches like any other deal. Ignored items never become
-- deals and are skipped by the sniper and Post all.
local F = ForeverFlip
local U = F.Util
local S = {}
F.Shopping = S

local function list()
    F.db.shopping = type(F.db.shopping) == "table" and F.db.shopping or {}
    return F.db.shopping
end

-- The ignore list: key -> item name (db.ignored; the game's blocked actions are db.blockedActions).
local function blockedList()
    F.db.ignored = type(F.db.ignored) == "table" and F.db.ignored or {}
    return F.db.ignored
end

-- Looking an item up
-- The game turns a name into an item only for items it has seen this session (in the bags, mostly):
-- "Rugged Leather" typed by a player without one was unknown. Such a name is searched on the auction
-- house, whose answer names every item listed, in the client's own language.
S.LOOKUP_TIMEOUT = 8 -- seconds
S.LOOKUP_PAGES = 3
S.lookup = nil -- { text or id, done, at, sent, answered, pages }

local function finish(key, name, message)
    local p = S.lookup
    S.lookup = nil
    if p then
        p.done(key, name, message)
    end
end

-- The key of an item known by its ID; nil while the auction house does not know its kind yet.
local function byID(id, link)
    link = link or select(2, U.itemInfo(id))
    local key = F.AH.keyFor(id, link)
    if key then
        return key, U.linkName(link) or U.itemInfo(id) or ("item:" .. id)
    end
end

-- Finds the item of a link, an item ID or a name: done(key, name), or done(nil, nil, message).
-- At once when the game knows it, else after the auction house has answered (S.step).
function S.find(text, done)
    text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
    S.lookup = nil
    if text == "" then
        return done(nil, nil, "unknown_item")
    end
    local id, link = tonumber(text:match("item:(%d+)")), nil
    if id then
        link = text:find("|h", 1, true) and text or nil
    elseif text:match("^%d+$") then
        id = tonumber(text)
    else
        link = select(2, U.itemInfo(text))
        id = link and tonumber(link:match("item:(%d+)"))
    end
    if id then
        local key, name = byID(id, link)
        if key then
            return done(key, name)
        end
        S.lookup = { id = id, link = link, done = done, at = F.Engine.clock() }
    elseif F.AH.isOpen() and F.AH.canBrowse() then
        S.lookup = { text = text, done = done, at = F.Engine.clock(), pages = 1 }
    else
        done(nil, nil, "unknown_item")
    end
end

-- The browse answer to a lookup: the item of that name, or the only one containing it.
local function read(p)
    local wanted = U.fold(p.text)
    local rows, unnamed = F.AH.browseNames()
    if p.importChoices then
        if unnamed then
            return
        end
        if not F.AH.browseFull() then
            if p.pages >= S.LOOKUP_PAGES then
                return finish(nil, nil, "incomplete")
            end
            p.pages, p.answered, p.at = p.pages + 1, false, F.Engine.clock()
            F.Engine.try("AH.browseMore", F.AH.browseMore)
            return
        end
        return finish(rows)
    end
    local names, first, count = {}, nil, 0
    for _, r in ipairs(rows) do
        local name = U.fold(r.name)
        if name == wanted then
            return finish(U.key(r.kind, r.id, r.name), r.name)
        end
        if name:find(wanted, 1, true) and not names[name] then
            names[name], count = true, count + 1
            first = first or r
            if count <= 4 then
                names[count] = r.name
            end
        end
    end
    if unnamed then
        return -- names still on their way from the server
    end
    if not F.AH.browseFull() and p.pages < S.LOOKUP_PAGES then
        p.pages, p.answered, p.at = p.pages + 1, false, F.Engine.clock()
        F.Engine.try("AH.browseMore", F.AH.browseMore)
    elseif count == 1 then
        finish(U.key(first.kind, first.id, first.name), first.name)
    elseif count > 1 then
        finish(
            nil,
            nil,
            string.format(F.Locale.text("Several items match: %s. Type the full name."), table.concat(names, ", "))
        )
    else
        finish(nil, nil, "not_listed")
    end
end

-- Every frame: sends the waiting lookup when the way is free, and gives up after a while.
function S.step()
    S.stepImport()
    local p = S.lookup
    if not p then
        return
    end
    if F.Engine.clock() - p.at > S.LOOKUP_TIMEOUT then
        return finish(nil, nil, "unknown_item")
    end
    if p.id then
        local key, name = byID(p.id, p.link)
        if key then
            finish(key, name)
        end
    elseif not p.sent then
        if F.Deals.browsing() or F.Scan.blocking() or F.Trade.busy() or not F.AH.ready() then
            return
        end
        F.Sniper.yield()
        p.sent, p.at = true, F.Engine.clock()
        if not pcall(F.AH.nameBrowse, p.text) then
            finish(nil, nil, "unknown_item")
        end
    elseif p.answered then
        read(p)
    end
end

-- AUCTION_HOUSE_BROWSE_RESULTS_*: true when the answer was the lookup's.
function S.onBrowse()
    local p = S.lookup
    if not p or not p.sent then
        return false
    end
    p.answered = true
    read(p)
    return true
end

function S.onBrowseFailure()
    local p = S.lookup
    if not p or not p.sent then
        return false
    end
    finish(nil, nil, "unknown_item")
    return true
end

-- entry = { max = copper per unit, or percent = of the item's normal price, qty = units wanted
-- (nil: any), name }
-- Optional min is an inclusive price per unit in copper. Older entries have no lower bound.
-- `resell` (optional): the price the units are resold at (a buy out against an undercut, from
-- Selling -> Undercuts). Such an entry counts down as units are bought and goes when done.
S.PERCENT_MAX = 1000

-- "80%" -> nil, 80; "1g 50s" -> 15000; nil when it is neither.
function S.parseMax(text)
    local percent = tostring(text or ""):match("^%s*(%d+)%s*%%%s*$")
    if percent then
        percent = tonumber(percent)
        if percent >= 1 and percent <= S.PERCENT_MAX then
            return nil, percent
        end
        return nil
    end
    local max = U.parseMoney(text)
    return max and max > 0 and max or nil
end

-- What the entry buys up to, each, today: a percentage follows the normal price at this auction
-- house, and buys nothing while there is none.
function S.maxOf(e, key)
    if not e.percent then
        return e.max
    end
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local usual = h and F.Market.usual(h)
    return U.finite(usual) and math.floor(usual * e.percent / 100) or 0
end

local function resolved(key, e)
    if not e or not e.percent then
        return e
    end
    return { min = e.min, max = S.maxOf(e, key), percent = e.percent, qty = e.qty, name = e.name, plan = e.plan }
end

-- Purchase planner: when a saved entry may be bought. e.plan = { from, to (hours of the day, the
-- window wraps past midnight when from > to), best (only in the item's cheapest part of the day,
-- Market.timing), budget (copper for the whole entry), spent, perDay (buys a day), day, today }.
-- Nothing is bought by itself: outside its plan an entry makes no deal and no alert, and its row
-- says when it will.
local function hourOf(now)
    local t = date("*t", now)
    return t and t.hour or 0
end

function S.cleanPlan(plan)
    if type(plan) ~= "table" then
        return nil
    end
    local function hour(v)
        v = tonumber(v)
        return v and v >= 0 and v <= 23 and math.floor(v) or nil
    end
    local out = {
        from = hour(plan.from),
        to = hour(plan.to),
        best = plan.best == true or nil,
        budget = U.finite(plan.budget) and plan.budget > 0 and math.floor(plan.budget) or nil,
        spent = U.finite(plan.spent) and plan.spent > 0 and math.floor(plan.spent) or nil,
        perDay = U.finite(plan.perDay) and plan.perDay >= 1 and math.floor(plan.perDay) or nil,
        day = plan.day,
        today = plan.today,
    }
    if not out.from or not out.to or out.from == out.to then
        out.from, out.to = nil, nil
    end
    if not (out.from or out.best or out.budget or out.perDay) then
        return nil
    end
    return out
end

function S.setPlan(key, plan)
    local e = list()[key]
    if not e then
        return false
    end
    local old = e.plan
    plan = S.cleanPlan(plan)
    if plan and old then
        plan.spent, plan.day, plan.today = old.spent, old.day, old.today
    end
    e.plan = plan
    F.Engine.changed()
    return true
end

-- Why the entry waits now, or nil when it may be bought: "hours" (and the hour it opens), "best"
-- (and the part of the day, 1 night .. 4 evening), "budget", "today" (the day's buys are made).
function S.waiting(key, now, e)
    e = e or S.saved(key)
    local p = e and e.plan
    if type(p) ~= "table" then
        return nil
    end
    now = now or F.Engine.clock()
    if p.budget and (p.spent or 0) >= p.budget then
        return "budget"
    end
    if p.perDay and p.day == math.floor(now / 86400) and (p.today or 0) >= p.perDay then
        return "today"
    end
    if p.from and p.to then
        local h = hourOf(now)
        local inside
        if p.from < p.to then
            inside = h >= p.from and h < p.to
        else
            inside = h >= p.from or h < p.to
        end
        if not inside then
            return "hours", p.from
        end
    end
    if p.best then
        local h = F.db and F.Data.market(F.db, F.Engine.scope()).history[key]
        local t = h and F.Market.timing(h, now)
        if t and t.ready and t.low and t.low.p then
            local _, part = F.Market.slot(now)
            if part ~= t.low.p then
                return "best", t.low.p
            end
        end
    end
    return nil
end

-- The units the plan still lets the entry buy, at most `qty`: what is left of its budget at its
-- price limit.
local function plannedQty(e, max, qty)
    local p = e and e.plan
    if type(p) ~= "table" or not p.budget or not U.finite(max) or max <= 0 then
        return qty
    end
    local left = math.floor((p.budget - (p.spent or 0)) / max)
    return qty and math.min(qty, left) or left
end

function S.validRange(min, max)
    return min == nil
        or U.finite(min)
            and min >= 1
            and min <= 99999999999
            and min == math.floor(min)
            and (max == nil or U.finite(max) and min <= max)
end

function S.inRange(unit, min, max)
    return U.finite(unit) and U.finite(max) and unit <= max and (min == nil or U.finite(min) and unit >= min)
end

function S.add(key, max, qty, name, resell, percent, min)
    percent = U.finite(percent) and percent >= 1 and math.min(math.floor(percent), S.PERCENT_MAX) or nil
    if not U.parseKey(key) or not percent and (not U.finite(max) or max <= 0) then
        return false
    end
    -- Editing the maximum alone (including from the price book) keeps a saved floor.
    local old = list()[key]
    if min == nil and type(old) == "table" then
        min = old.min
    end
    if not S.validRange(min, max) then
        return false
    end
    list()[key] = {
        min = min,
        max = not percent and math.floor(max) or nil,
        percent = percent,
        qty = U.finite(qty) and qty > 0 and math.floor(qty) or nil,
        name = name,
        resell = U.finite(resell) and resell > 0 and math.floor(resell) or nil,
        -- An edit of the price or quantity keeps the entry's purchase plan.
        plan = type(old) == "table" and old.plan or nil,
    }
    F.Engine.changed()
    return true
end

-- Units of the item were bought: a buy-out entry counts them down. `strategy`: the purchase's; only
-- one made for a trip between houses counts toward the trip.
function S.bought(key, qty, strategy, op)
    -- Only a purchase from My list uses up a personal target. A later edit of the
    -- same item, or a purchase for another route, must leave that target intact.
    if op and op.shoppingRule then
        local e = S.saved(key)
        local p = e == op.shoppingRule and e.plan
        if p then
            -- The plan counts its money and its buys of the day.
            p.spent = (p.spent or 0) + (U.finite(op.cost) and op.cost or 0)
            local today = math.floor(F.Engine.clock() / 86400)
            if p.day ~= today then
                p.day, p.today = today, 0
            end
            p.today = (p.today or 0) + 1
        end
        if e == op.shoppingRule and e.qty then
            e.qty = e.qty - qty
            if e.qty <= 0 then
                S.remove(key)
            end
        end
        return
    end
    if strategy == "transfer" then
        local trip = op and F.Transfer.trip()
        local item = trip and trip.items[key]
        if op and (not item or item.max ~= op.shopMax or item.sell ~= op.resell) then
            return
        end
        return F.Transfer.bought(key, qty, op and op.cost)
    end
    if strategy then
        return
    end
    local e = S.orders[key] or F.db and list()[key]
    if not e or not e.resell or not e.qty then
        return
    end
    if op and ((S.orders[key] == e) ~= (op.order == true) or e.max ~= op.shopMax or e.resell ~= op.resell) then
        return
    end
    e.qty = e.qty - (qty or 1)
    if e.qty <= 0 then
        if S.orders[key] == e then
            S.orders[key] = nil
        else
            S.remove(key)
        end
    end
end

function S.remove(key)
    list()[key] = nil
    S.checked[key] = nil
    F.Deals.removeShop(key)
    F.Engine.changed()
end

-- Every saved rule of this house at once (the page's Remove all, asked first). Orders from Selling,
-- trips and site plans are not the player's list and stay.
function S.removeAll()
    local n = 0
    for _, key in ipairs(S.keys()) do
        S.remove(key)
        n = n + 1
    end
    return n
end

-- Session-only purchase intents from Selling/Undercuts never overwrite saved shopping rules.
S.orders = {}
function S.orderEntry(key)
    return S.orders[key]
end
function S.order(key, max, qty, name, resell)
    if not U.parseKey(key) or not U.finite(max) or max <= 0 or not U.finite(qty) or qty < 1 then
        return false
    end
    S.orders[key] = { max = math.floor(max), qty = math.floor(qty), name = name, resell = resell, origin = "undercuts" }
    return true
end
function S.entry(key)
    -- The player's own rule comes before a site plan's row (F.Plans) for the same item.
    if S.orders[key] then
        return S.orders[key]
    end
    if not F.db then
        return nil
    end
    local transfer = F.Transfer.order(key)
    if transfer then
        return transfer
    end
    local own = list()[key]
    if own and own.plan then
        -- A planned entry outside its hours, best time, budget or day's buys is no deal now.
        if S.waiting(key, nil, own) then
            return nil
        end
        local e = resolved(key, own)
        local qty = plannedQty(own, e.max, e.qty)
        if qty and qty < 1 then
            return nil
        end
        if qty ~= e.qty then
            e = { min = e.min, max = e.max, percent = e.percent, qty = qty, name = e.name, plan = e.plan }
        end
        return e
    end
    return resolved(key, own) or F.Plans.order(key) or nil
end

-- The rule the player saved for the item, never a session order: what the list page shows and
-- removes (S.entry, order first, is what deals are evaluated with).
function S.saved(key)
    return F.db and list()[key] or nil
end

function S.maxPrice(key)
    local e = F.db and list()[key]
    return e and S.maxOf(e, key)
end

-- A saved shopping rule can coexist with an order from Selling or a trip.
-- The list may only offer the route it actually shows.
function S.savedDeal(key)
    local d = F.Deals.forPurchase(key, "shop")
    if d and not (d.order or d.plan or d.transfer) and S.saved(key) and S.rangeAllows(d) then
        return d
    end
end

-- A completed check supersedes today's scan even if nothing was in range.
-- Keep just the lowest unit price, including an explicit empty market.
S.checked = {}
function S.observe(key, rows, scope, now)
    if F.db.shopping and F.db.shopping[key] then
        S.checked[key] = { at = now, scope = scope, unit = rows[1] and rows[1].unit }
    end
end

function S.cheapest(key, history, now)
    local checked = S.checked[key]
    local h = history[key]
    if
        checked
        and checked.scope == F.Engine.scope()
        and now - checked.at <= 300
        and (not h or (h.lotsAt or 0) <= checked.at)
    then
        return checked.unit, true
    end
    local last = h and h.days and h.days[#h.days]
    return last and last.d == math.floor(now / 86400) and last.min or nil
end

-- Index the compact profession book once, decoding only the recipes the
-- player is comparing. The live profession window overrides the book.
local book
local function recipesByProduct()
    if not book then
        book = {}
        if not F.AH.isRetail() then
            for line, spells in pairs(F.Static.recipes) do
                for spell, packed in pairs(spells) do
                    local id = tonumber(packed:match("^[^,]*,[^,]*,[^,]*,[^,]*,[^,]*,[^,]*,(%d+),"))
                    if id and id > 0 then
                        book[id] = book[id] or {}
                        book[id][spell] = line
                    end
                end
            end
        end
    end
    return book
end

function S.sourceContext()
    local saved, by = F.Engine.char().recipes or {}, {}
    for spell, r in pairs(saved) do
        if r.out and r.r then
            by[r.out] = by[r.out] or {}
            by[r.out][spell] = r
        end
    end
    return { saved = saved, by = by, now = F.Engine.clock(), units = {} }
end

local function material(id, history, ctx)
    if ctx.units[id] then
        return ctx.units[id]
    end
    local key = F.AH.keyFor(id)
    local price = key and S.cheapest(key, history, ctx.now)
    local vendor = F.Crafting.merchantPrice(id)
    if not price then
        price = F.Crafting.buyCost(history, id)
    elseif vendor then
        price = math.min(price, vendor)
    end
    ctx.units[id] = { key = key, price = price }
    return ctx.units[id]
end

-- Compare the materials of one recipe run, divided by its yield. Always
-- show this option, even if buying the finished item costs less.
function S.sources(key, history, ctx)
    local item = U.parseKey(key)
    local result = {}
    if not item then
        return result
    end
    local id = item.id
    result.merchant, result.estimated = F.Crafting.merchantPrice(id)
    history = history or F.Data.market(F.db, F.Engine.scope()).history
    ctx = ctx or S.sourceContext()
    local function compare(spell, n, reagents)
        if #reagents == 0 then
            return
        end
        local cost, parts = 0, {}
        for i, m in ipairs(reagents) do
            local unit = material(m[1], history, ctx)
            parts[i] = { id = m[1], qty = m[2], key = unit.key, price = unit.price }
            cost = cost and unit.price and cost + unit.price * m[2]
        end
        local each = cost and cost / n
        if
            not result.recipe
            or (each or math.huge) < (result.craft or math.huge)
            or each == result.craft and spell < result.recipe.spell
        then
            result.craft, result.parts = each, parts
            result.recipe = { spell = spell, out = id, n = n, r = reagents }
        end
    end
    for spell, r in pairs(ctx.by[id] or {}) do
        compare(spell, math.max(1, r.n or 1), r.r)
    end
    for spell, line in pairs(recipesByProduct()[id] or {}) do
        if not ctx.saved[spell] then
            local r = F.Levelling.recipe(line, spell)
            compare(spell, math.max(1, r.makes), r.reagents)
        end
    end
    return result
end

-- Add whole batches for the selected quantity. Keep existing price rules
-- and the finished item so the player can still compare both options.
function S.shopIngredients(key)
    local e = S.saved(key)
    local source = e and S.sources(key)
    if not source or not source.craft then
        return
    end
    local batches = math.ceil((e.qty or 1) / source.recipe.n)
    local first
    for _, part in ipairs(source.parts) do
        local need = batches * part.qty - F.Crafting.have(part.id)
        if need > 0 and part.key and not S.blocked(part.key) then
            local old = S.saved(part.key)
            if not old then
                S.add(part.key, part.price, need, (U.itemInfo(part.id)))
            elseif old.qty and not old.resell then
                old.qty = math.max(old.qty, need)
            end
            first = first or part.key
        end
    end
    if first then
        F.Engine.changed()
    end
    return first
end

function S.keys()
    local out = {}
    if not F.db then
        return out
    end
    for key in pairs(list()) do
        out[#out + 1] = key
    end
    table.sort(out)
    return out
end

-- Keep a removed shopping rule separate from active rules and orders.
-- The old ignored map remains readable by previous addon versions.
local function origins()
    if type(F.db.hiddenShopping) ~= "table" then
        F.db.hiddenShopping = {}
    end
    return F.db.hiddenShopping
end

function S.block(key, name, origin)
    if not blockedList()[key] or type(origin) == "table" then
        origins()[key] = origin
    end
    blockedList()[key] = name or key
    S.revision = (S.revision or 0) + 1
    F.Deals.remove(key)
    F.Engine.changed()
end

function S.unblock(key, restore)
    local rule = origins()[key]
    if restore and S.blocked(key) and type(rule) == "table" and not S.saved(key) then
        S.add(key, rule.max, rule.qty, rule.name, rule.resell, rule.percent, rule.min)
    end
    origins()[key] = nil
    blockedList()[key] = nil
    S.revision = (S.revision or 0) + 1
    F.Engine.changed()
end

function S.blocked(key)
    return F.db ~= nil and key ~= nil and blockedList()[key] ~= nil
end

function S.blockedKeys()
    local out = {}
    if not F.db then
        return out
    end
    for key, name in pairs(blockedList()) do
        out[#out + 1] = { key = key, name = name, origin = origins()[key] }
    end
    table.sort(out, function(a, b)
        return tostring(a.name) < tostring(b.name)
    end)
    return out
end

-- The list as text
-- One line: "Forever Flip^Linen Cloth;id=2589;max=80%;qty=20^...". The same format as Goldwright's
-- shopping lists: several lines and lists are all read into the one list here. max in plain digits
-- is copper; s = a gear ending's number, so a list names the same gear in another client language.
S.IMPORT_CHARS = 100000
S.IMPORT_MAX = 500

local function clean(text)
    return (tostring(text or ""):gsub("[%^;|`%c]", " "):match("^%s*(.-)%s*$"))
end

function S.export()
    local parts = { "ForeverFlip" }
    for _, key in ipairs(S.keys()) do
        local e, item = list()[key], U.parseKey(key)
        if item then
            local name = clean(e.name or U.itemInfo(item.id) or ("item:" .. item.id))
            local fields = { name, "id=" .. item.id }
            if item.suffix then
                fields[#fields + 1] = "s=" .. item.suffix
            end
            if e.min then
                fields[#fields + 1] = "min=" .. e.min
            end
            fields[#fields + 1] = "max=" .. (e.percent and e.percent .. "%" or e.max)
            if e.qty then
                fields[#fields + 1] = "qty=" .. e.qty
            end
            parts[#parts + 1] = table.concat(fields, ";")
        end
    end
    return table.concat(parts, "^")
end

local function whole(v)
    local n = v:match("^%d+$") and #v <= 11 and tonumber(v)
    return n and n >= 1 and n or nil
end

function S.parseEntry(piece)
    local e, first = {}, true
    for field in (piece .. ";"):gmatch("([^;]*);") do
        if first then
            first = false
            e.name = clean(field:sub(1, 100):gsub('^%s*"(.*)"%s*$', "%1"))
        else
            local k, v = field:match("^%s*(%a+)%s*=%s*(.-)%s*$")
            k = k and k:lower()
            if k == "id" then
                e.id = whole(v)
            elseif k == "s" then
                e.suffix = tonumber(v:match("^%d+$"))
            elseif k == "qty" then
                e.qty = whole(v)
            elseif k == "min" then
                local min = whole(v)
                if e.min or not min then
                    e.problem = "range"
                end
                e.min = min
            elseif k == "max" then
                if e.max or e.percent then
                    e.problem = "range"
                end
                if v:match("^%d+$") then
                    e.max = whole(v)
                else
                    e.max, e.percent = S.parseMax(v)
                end
                if v ~= "" and not e.max and not e.percent then
                    e.problem = "range"
                end
            end
        end
    end
    if not S.validRange(e.min, e.max) then
        e.problem = "range"
    end
    return e
end

-- Puts a material on the list, widening an entry already there (the player's own, another recipe's):
-- its "any quantity", a larger quantity, a higher price and a price kept as a percentage stay.
function S.widen(key, max, qty, name)
    local e = type(F.db.shopping) == "table" and F.db.shopping[key]
    local percent
    if type(e) == "table" then
        max = math.max(max, U.finite(e.max) and e.max or 0)
        qty = U.finite(e.qty) and math.max(e.qty, qty) or nil
        name = name or e.name
        percent = e.percent
    end
    return S.add(key, max, qty, name, nil, percent)
end

-- Entries whose item's kind the game has not told yet wait here (S.stepImport).
S.importing = nil

function S.importKey(e)
    local kind = F.AH.kindOf(e.id)
    if not kind then
        return false
    end
    -- The client's own name wins, so a pasted list cannot show one item and buy another.
    local name = U.itemInfo(e.id)
    local key
    if kind == "gear" then
        if e.suffix then
            key = "g:" .. e.id .. ":#" .. e.suffix
            name = U.endingName(e.id, e.suffix) or e.name
        else
            if not e.idOnly then
                name = e.name ~= "" and e.name or name
            end
            if not name or name == "" then
                return false
            end
            key = U.key(kind, e.id, name)
        end
    else
        key = U.key(kind, e.id)
        if not name then
            return false
        end
    end
    return key, name
end

local function addImported(e)
    local key, name = S.importKey(e)
    if not key then
        return false
    end
    local old = S.saved(key)
    if
        S.blocked(key)
        or old
            and (old.percent ~= e.percent or old.max and (not e.max or e.max > old.max) or old.min and (not e.min or e.min < old.min) or old.resell)
    then
        return true
    end
    if old and old.qty then
        e.qty = math.min(old.qty, e.qty or old.qty)
    end
    S.add(key, e.max, e.qty, name, nil, e.percent, e.min)
    return true
end

-- Returns how many entries were taken and how many lines had no item ID or price.
function S.import(text)
    if type(text) ~= "string" or #text > S.IMPORT_CHARS then
        return 0, 1
    end
    local taken, skipped, waiting = 0, 0, {}
    for line in text:gmatch("[^\r\n]+") do
        local first = true
        for piece in (line .. "^"):gmatch("([^%^]*)%^") do
            if first then
                first = false -- the list's name
            elseif taken < S.IMPORT_MAX then
                local e = S.parseEntry(piece)
                if e.id and not e.problem and (e.max or e.percent) then
                    taken = taken + 1
                    if not addImported(e) then
                        waiting[#waiting + 1] = e
                    end
                else
                    skipped = skipped + 1
                end
            end
        end
    end
    if #waiting > 0 then
        S.importing = { list = waiting, at = F.Engine.clock() }
    end
    return taken, skipped
end

function S.stepImport()
    local job = S.importing
    if not job then
        return
    end
    local left = {}
    for _, e in ipairs(job.list) do
        if not addImported(e) then
            left[#left + 1] = e
        end
    end
    job.list = left
    if #left == 0 or F.Engine.clock() - job.at > S.LOOKUP_TIMEOUT then
        S.importing = nil
        if #left > 0 then
            local note = F.Locale.text("%d items of the pasted list are unknown to the game and were left out.")
            F.Engine.notify(string.format(note, #left))
        end
    end
end

-- Login: which wanted items the data of the last day already shows at or below their price.
S.CHECK_NAMED = 3
function S.loginCheck()
    if not F.db then
        return nil
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local today = math.floor(F.Engine.clock() / 86400)
    local hits = {}
    for _, key in ipairs(S.keys()) do
        local h = history[key]
        local last = h and h.days and h.days[#h.days]
        local max = S.maxOf(list()[key], key)
        if last and today - (last.d or 0) <= 1 and S.inRange(last.min, list()[key].min, max) then
            hits[#hits + 1] = list()[key].name or U.itemInfo((U.parseKey(key) or {}).id or 0) or key
        end
    end
    if #hits == 0 then
        return nil
    end
    local named = {}
    for i = 1, math.min(S.CHECK_NAMED, #hits) do
        named[i] = hits[i]
    end
    local text = F.Locale.text("Shopping list: %d wanted items were at or below your price in the latest data (%s).")
    return string.format(text, #hits, table.concat(named, ", ") .. (#hits > #named and ", …" or ""))
end

-- A shopping deal from listings sorted cheapest first: every unit in the wanted price range,
-- up to the wanted quantity and the budget. "Profit" is the saving against the wanted price.
function S.evaluate(rows, key, budget, request)
    local e = request or S.entry(key)
    if not e or not S.validRange(e.min, e.max) then
        return nil
    end
    local item = U.parseKey(key)
    local first = 1
    if e.min then
        -- Only an item auction has a selectable ID. The server always fills a
        -- commodity order with the cheapest units, even below a wanted floor.
        while rows[first] and rows[first].unit < e.min do
            if item and item.kind == "commodity" then
                return nil
            end
            first = first + 1
        end
    end
    local qty, cost, saving, used = 0, 0, 0, {}
    for i = first, #rows do
        local r = rows[i]
        if r.unit > e.max then
            break
        end
        local take = r.qty
        if e.qty then
            take = math.min(take, e.qty - qty)
        end
        if cost + take * r.unit > budget then
            take = math.floor((budget - cost) / r.unit)
        end
        if take < 1 then
            break
        end
        qty, cost, saving = qty + take, cost + take * r.unit, saving + take * (e.max - r.unit)
        used[#used + 1] = { unit = r.unit, qty = take, auctionID = r.auctionID }
        if item and item.kind ~= "commodity" or (e.qty and qty >= e.qty) then
            break -- items and gear: one auction per purchase
        end
    end
    if qty < 1 then
        return nil
    end
    local profit = saving
    if e.transfer then
        profit = e.net * qty - cost -- the other house's cut and deposit
    elseif e.resell then
        profit = F.Market.net(e.resell, qty) - cost
    end
    return {
        mode = "shop",
        shopMin = e.min,
        shopMax = e.max,
        order = request ~= nil or S.orders[key] == e or nil,
        plan = e.plan,
        planMode = e.planMode,
        firstRow = first > 1 and first or nil,
        qty = qty,
        cost = cost,
        exit = e.resell or e.max,
        profit = profit,
        roi = cost > 0 and profit / cost or 0,
        maxUnit = used[#used].unit,
        lots = used,
        resell = e.resell,
        transfer = e.transfer,
        wanted = e.qty,
    }
end

-- Recheck saved ranges at the click, at the server quote and again before
-- confirmation. Session orders and independent resale routes have their own limits.
function S.rangeAllows(d, unit, total)
    if S.blocked(d.key) then
        return false
    end
    if (d.route or d.mode) ~= "shop" then
        return true
    end
    local e = d.browseOrder or S.entry(d.key)
    if
        not e
        or ((d.browseOrder or S.orders[d.key]) == e) ~= (d.order == true)
        or e.transfer ~= d.transfer
        or e.plan ~= d.plan
        or e.planMode ~= d.planMode
        or e.resell ~= d.resell
        or e.min ~= d.shopMin
        or e.max ~= d.shopMax
        or not S.validRange(e.min, e.max)
        or not U.finite(d.qty)
        or d.qty < 1
        or e.qty and d.qty > e.qty
    then
        return false
    end
    for _, lot in ipairs(d.lots or {}) do
        if not S.inRange(lot.unit, e.min, e.max) then
            return false
        end
    end
    if total ~= nil then
        -- A changed multi-unit total can hide a new cheap stack behind an
        -- in-range average. A fresh exact search must establish every price.
        if not S.inRange(unit, e.min, e.max) or e.min and d.qty > 1 and total ~= d.cost then
            return false
        end
    end
    local cost = total or d.cost
    return U.finite(cost) and S.inRange(cost / d.qty, e.min, e.max)
end
