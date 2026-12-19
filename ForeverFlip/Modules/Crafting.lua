-- Crafting for profit. When a profession window opens, the recipes are read from the game
-- (C_TradeSkillUI.GetRecipeSchematic works on WoW Forever) and saved per character. At the auction
-- house each recipe is priced: materials at the cheapest of the usual auction price, a merchant's
-- price (remembered from merchant windows, estimated for common reagents) and making them with a
-- learned recipe; the product at its usual auction price after
-- the cut and the deposit, or the vendor price. Recipes are listed by profit with the product's
-- measured sales. Buy materials uses the plan’s quantities and price limits.
local F = ForeverFlip
local U = F.Util
local C = {}
F.Crafting = C

-- Returns the professions the character has learned.  The classic API exposes these through
-- GetProfessions/GetProfessionInfo; keep this separate from recipe learning because the latter
-- only knows about the profession window that is currently open.
function C.professions()
    if not GetProfessions or not GetProfessionInfo then
        return {}
    end
    local ok, p1, p2, p3, p4, p5, p6 = pcall(GetProfessions)
    if not ok then
        return {}
    end
    local out, seen = {}, {}
    -- A slot not learned (prof1, prof2, archaeology, fishing, cooking, first aid) is nil, so the
    -- list has holes: each slot is read by its index.
    local ids = { p1, p2, p3, p4, p5, p6 }
    for i = 1, 6 do
        local id = ids[i]
        if id and not seen[id] then
            local got, name, _, rank, maxRank, _, _, line = pcall(GetProfessionInfo, id)
            if got and type(name) == "string" and name ~= "" then
                out[#out + 1] = {
                    name = name,
                    rank = U.finite(rank) and rank or nil,
                    maxRank = U.finite(maxRank) and maxRank or nil,
                    line = U.finite(line) and line or nil, -- the profession's skill line (F.Levelling)
                }
                seen[id] = true
            end
        end
    end
    return out
end

local function recipes()
    local c = F.Engine.char()
    c.recipes = type(c.recipes) == "table" and c.recipes or {}
    return c.recipes
end

-- Reads every recipe of the open profession window: { name, out = itemID, n = units made,
-- learned = the character may craft it, r = { { itemID, count }, ... } }.
-- GetAllRecipeIDs lists the whole profession, known and unknown: C_TradeSkillUI.GetRecipeInfo
-- says which (its `learned` flag; the schematic has none). On WoW Forever it gave no flag, so the
-- spell book is asked as well whenever the page is drawn (a recipe's ID is its spell's; C.learnedMap).
-- No answer from either reads as "not known": a failure never hides a recipe the character can craft.
local function knowsSpell(id)
    return F.Compat.spellKnown(id)
end

local function learned(id)
    local T = C_TradeSkillUI
    if T and T.GetRecipeInfo then
        local ok, info = pcall(T.GetRecipeInfo, id)
        if ok and type(info) == "table" and type(info.learned) == "boolean" then
            return info.learned
        end
    end
    return nil -- the spell book is asked when the page is drawn (C.learnedMap), not saved
end

local function validID(id)
    return U.finite(id) and id > 0 and math.floor(id) == id
end

local function personal(T)
    for _, key in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
        if T[key] then
            local ok, external = pcall(T[key])
            if not ok or external then
                return false
            end
        end
    end
    return true
end

local function ingredients(s)
    if type(s.reagentSlotSchematics) ~= "table" then
        return
    end
    local r, slots = {}, {}
    for _, slot in ipairs(s.reagentSlotSchematics) do
        if type(slot) ~= "table" then
            return
        end
        if slot.required ~= false then
            local options = {}
            local required = validID(slot.quantityRequired) and slot.quantityRequired
                or validID(slot.quantityMin) and slot.quantityMin
                or 1
            for _, reagent in ipairs(type(slot.reagents) == "table" and slot.reagents or {}) do
                local id = type(reagent) == "table" and reagent.itemID
                local qty = type(reagent) == "table" and reagent.quantity or required
                if validID(id) and validID(qty) and qty > 0 then
                    options[#options + 1] = { id, qty }
                end
            end
            if #options == 0 then
                return
            end
            slots[#slots + 1] = { options = options, optional = slot.required == false }
            r[#r + 1] = options[1]
        end
    end
    return #r > 0 and r or nil, #slots > 0 and slots or nil
end

local function recipeSlots(r)
    if type(r.slots) == "table" and #r.slots > 0 then
        return r.slots
    end
    local out = {}
    for _, m in ipairs(r.r or {}) do
        out[#out + 1] = { options = { { m[1], m[2] or 1 } } }
    end
    return out
end

-- The character's profile for the site: class, level, faction and professions with their skill.
-- Saved on entering the world and whenever a profession window is read; Sync sends it as FFP1.
function C.saveProfile(now)
    if not F.db or not F.Engine or not F.Engine.owner then
        return
    end
    local c = F.Data.char(F.db, F.Engine.owner())
    local function ask(fn)
        if type(fn) ~= "function" then
            return nil
        end
        local answer = { pcall(fn, "player") }
        if answer[1] then
            return unpack(answer, 2)
        end
    end
    local _, class = ask(UnitClass)
    local level = ask(UnitLevel)
    local faction = ask(UnitFactionGroup)
    local profs = {}
    for _, p in ipairs(C.professions()) do
        if p.line and p.rank then
            profs[#profs + 1] = { line = p.line, rank = p.rank, max = p.maxRank }
        end
    end
    local old = type(c.profile) == "table" and c.profile or {}
    c.profile = {
        at = now or (F.Engine.clock and F.Engine.clock()) or time(),
        class = type(class) == "string" and class or old.class,
        level = U.finite(level) and level > 0 and level or old.level,
        faction = type(faction) == "string" and faction ~= "" and faction or old.faction,
        -- A client that answers no professions keeps the last list it gave.
        profs = #profs > 0 and profs or old.profs or {},
    }
    return c.profile
end

function C.learn()
    local T = C_TradeSkillUI
    if not F.db or not T or not T.GetRecipeSchematic or not personal(T) then
        return 0
    end
    if T.IsTradeSkillReady then
        local ready, loaded = pcall(T.IsTradeSkillReady)
        if not ready or not loaded then
            return 0, true
        end
    end
    local ok, ids = pcall(T.GetAllRecipeIDs or T.GetFilteredRecipeIDs)
    if not ok or type(ids) ~= "table" or #ids == 0 then
        return 0, true
    end
    local saved, n, loading = recipes(), 0, false
    for _, id in ipairs(ids) do
        if validID(id) then
            local got, s = pcall(T.GetRecipeSchematic, id, false)
            if not got or type(s) ~= "table" then
                loading = true
            elseif validID(s.outputItemID) then
                local r, slots = ingredients(s)
                if r then
                    saved[id] = {
                        name = type(s.name) == "string" and s.name or nil,
                        out = s.outputItemID,
                        n = validID(s.quantityMin) and s.quantityMin or 1,
                        nMax = validID(s.quantityMax) and s.quantityMax
                            or (validID(s.quantityMin) and s.quantityMin or 1),
                        learned = learned(id),
                        r = r,
                        slots = slots,
                    }
                    n = n + 1
                else
                    loading = true
                end
            end
        end
    end
    if n > 0 then
        C.kept = nil
        F.Engine.changed()
    end
    return n, loading
end

-- Prices merchants ask, remembered from merchant windows (per unit).
function C.rememberMerchantPrice(id, unit)
    C.kept = nil
    if F.db and U.finite(unit) and unit > 0 then
        F.db.merchantPrices = F.db.merchantPrices or {}
        F.db.merchantPrices[id] = math.floor(unit + 0.5)
    end
end

-- Whether each saved recipe is learned, asked of the spell book now: a recipe saved before the
-- flag existed, or learned since the profession window was last open, is answered without it. If
-- the spell book knows none of them, the IDs are not spells in this client and the saved flags
-- stand. { [id] = true | false | nil }; nil is "not known" and hides nothing.
function C.learnedMap()
    local live, any = {}, false
    for id in pairs(recipes()) do
        live[id] = knowsSpell(id)
        any = any or live[id] == true
    end
    local out = {}
    for id, r in pairs(recipes()) do
        if any and live[id] ~= nil then
            out[id] = live[id]
        else
            out[id] = r.learned
        end
    end
    return out
end

-- Whether a saved recipe is left out of the page: one the character has not learned, while the
-- setting asks for learned recipes only. Only a known "no" hides it.
function C.hidden(learnedFlag)
    return learnedFlag == false and (F.db.settings.hideUnlearned or false) and true or false
end

-- How many saved recipes the setting hides (the toggle says what it is doing).
function C.unlearnedCount(rows)
    if rows and C.kept and rows == C.kept.rows then
        return C.kept.unlearned
    end
    local n = 0
    for _, flag in pairs(C.learnedMap()) do
        if flag == false then
            n = n + 1
        end
    end
    return n
end

-- Whether every saved recipe is one the character has not learned, and there is at least one. The
-- page says so when a count of every recipe comes back as large as the unlearned one: a learned
-- recipe with no material price yet is still a row, so the count alone does not answer it.
function C.allUnlearned()
    local total, unlearned = 0, 0
    for _, flag in pairs(C.learnedMap()) do
        total = total + 1
        if flag == false then
            unlearned = unlearned + 1
        end
    end
    return total > 0 and total == unlearned
end

-- The auction price of an item: a fresh check (Check all on this page) before the scan's usual price.
-- Gear is kept under its name (F.AH.keyFor; nil until the game has loaded the item).
local function usual(history, id)
    return F.Deals.priceOf(F.AH.keyFor(id), history)
end

-- Each displayed recipe contributes its product and all options for its material slots, even
-- when the first unpriced slot stopped the cost calculation. Shared materials are checked once.
function C.keys(rows, firstOnly)
    local out, seen, saved = {}, {}, recipes()
    local function add(id)
        if id and not seen[id] then
            seen[id] = true
            local key = F.AH.keyFor(id)
            if key then
                out[#out + 1] = key
            end
        end
        return firstOnly and #out > 0
    end
    for _, row in ipairs(rows or C.profits()) do
        if add(row.out) then
            return out
        end
        local r = saved[row.id]
        if r and type(r.slots) == "table" and #r.slots > 0 then
            for _, slot in ipairs(r.slots) do
                for _, option in ipairs(slot.options or {}) do
                    if add(option[1]) then
                        return out
                    end
                end
            end
        else
            for _, mat in ipairs(r and r.r or row.reagents or {}) do
                if add(mat[1]) then
                    return out
                end
            end
        end
    end
    if not rows then
        table.sort(out)
    end
    return out
end

-- Reagents merchants sell (threads, vials, flux, rods, wood, dyes, spices, poisons). Before the
-- player has seen a merchant ask a price, it is estimated at C.VENDOR_MARKUP times what a merchant
-- pays for the item, and shown as an estimate.
C.VENDOR_REAGENTS = {}
for _, id in ipairs({
    2320,
    2321,
    4291,
    8343,
    14341, -- threads
    3371,
    3372,
    8925,
    18256, -- vials
    2880,
    3466,
    18567,
    6217,
    4470,
    11291,
    4399,
    4400,
    3857,
    10647,
    10648, -- flux, rods, wood, coal
    2324,
    2604,
    2605,
    4340,
    4341,
    4342,
    6260,
    6261,
    10290, -- dyes and bleach
    4289,
    2678,
    2692,
    3713,
    2665,
    159,
    1179,
    2596,
    17194,
    17196, -- cooking
    2928,
    2930,
    5173,
    8923,
    8924, -- poisons
}) do
    C.VENDOR_REAGENTS[id] = true
end
C.VENDOR_MARKUP = 4

-- What a merchant asks for one unit: the price seen, then the game's price of a profession supply
-- (F.Static.supplies), else for the other reagents merchants sell an estimate and true.
function C.merchantPrice(id)
    local seen = F.db.merchantPrices and F.db.merchantPrices[id]
    if seen then
        return seen, false
    end
    local listed = not F.AH.isRetail() and F.Static.supplies[id]
    if listed then
        return listed, false
    end
    if C.VENDOR_REAGENTS[id] then
        local sell = F.AH.vendorPrice(id)
        if sell and sell > 0 then
            return sell * C.VENDOR_MARKUP, true
        end
    end
    return nil
end

-- Cost of one unit bought: the cheaper of the auction house and a merchant, and where from
-- ("auction", "merchant" or "estimate").
function C.buyCost(history, id)
    local ah = usual(history, id) or F.Engine.auxPrice(id)
    local merchant, estimated = C.merchantPrice(id)
    if merchant and (not ah or merchant <= ah) then
        return merchant, estimated and "estimate" or "merchant"
    end
    return ah, ah and "auction" or nil
end

-- A material the character can make is priced by its own materials when that is cheaper, three steps
-- deep, so a material made of another made material (bar, then part, then the product) is costed
-- from what is bought. Recipes with a cooldown of a day or more are left out: they cannot supply a
-- run of crafts.
C.CRAFT_DEPTH = 3
C.COOLDOWN = {}
for _, id in ipairs({ 11479, 11480, 17187, 17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, 18560, 25146 }) do
    C.COOLDOWN[id] = true -- transmutes and Mooncloth
end

-- The learned recipes by what they make; built once for a pass over many materials.
function C.context()
    local learnedMap, by = C.learnedMap(), {}
    local ids = {}
    for id in pairs(recipes()) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local r = recipes()[id]
        if learnedMap[id] ~= false and not C.COOLDOWN[id] and r.out and r.r then
            by[r.out] = by[r.out] or {}
            table.insert(by[r.out], r)
        end
    end
    return { by = by }
end

local function priced(history, id, ctx, depth, seen)
    local cost, source = C.buyCost(history, id)
    local recipe
    if depth < C.CRAFT_DEPTH and ctx.by[id] and not seen[id] then
        seen[id] = true
        for _, r in ipairs(ctx.by[id]) do
            local total = 0
            for _, slot in ipairs(recipeSlots(r)) do
                local best
                for _, option in ipairs(slot.options or {}) do
                    local unit = not seen[option[1]] and priced(history, option[1], ctx, depth + 1, seen)
                    if unit and (not best or unit < best.unit) then
                        best = { unit = unit, qty = option[2] or 1 }
                    end
                end
                if not best then
                    total = nil
                    break
                end
                -- All alternatives in a slot represent the same required quantity.
                total = total + best.unit * best.qty
            end
            local each = total and total / math.max(1, r.n or 1)
            if each and (not cost or each < cost) then
                cost, source, recipe = each, "craft", r
            end
        end
        seen[id] = nil
    end
    return cost, source, recipe
end

-- Cost of one unit of a material: bought, or made from a learned recipe ("craft", and the recipe)
-- when that is cheaper. `product`: the item it goes into, which cannot be a material of its own.
function C.materialCost(history, id, ctx, product)
    return priced(history, id, ctx or C.context(), 0, product and { [product] = true } or {})
end

-- Pick the cheapest usable alternative in one schematic slot. A missing price keeps
-- the slot unresolved instead of silently choosing the first reagent.
local function chooseMaterials(history, r, ctx, product)
    local chosen, total = {}, 0
    for _, slot in ipairs(recipeSlots(r)) do
        local best
        for _, option in ipairs(slot.options or {}) do
            local unit = C.materialCost(history, option[1], ctx, product)
            if unit and (not best or unit < best.unit) then
                best = { id = option[1], qty = option[2] or 1, unit = unit }
            end
        end
        if not best then
            return nil
        end
        chosen[#chosen + 1] = best
        total = total + best.unit * best.qty
    end
    return chosen, total
end

-- Replaces each material that is cheaper to make by the materials to buy for it, less those of
-- these the bags, the bank and the mail hold (`needs` are net of stock already).
function C.expand(needs, history, ctx)
    ctx = ctx or C.context()
    local out, derived = {}, {}
    local function add(id, qty, depth, seen)
        local _, source, recipe = C.materialCost(history, id, ctx)
        if source ~= "craft" or depth >= C.CRAFT_DEPTH or seen[id] then
            out[id] = (out[id] or 0) + qty
            if depth > 0 and needs[id] == nil then
                derived[id] = true
            end
            return
        end
        seen[id] = true
        local times = math.ceil(qty / math.max(1, recipe.n or 1))
        local chosen = chooseMaterials(history, recipe, ctx, id)
        if not chosen then
            out[id] = (out[id] or 0) + qty
            seen[id] = nil
            return
        end
        for _, m in ipairs(chosen) do
            add(m.id, m.qty * times, depth + 1, seen)
        end
        seen[id] = nil
    end
    for id, qty in pairs(needs) do
        if qty > 0 then
            add(id, qty, 0, {})
        end
    end
    for id in pairs(derived) do
        out[id] = out[id] - C.have(id)
    end
    return out
end

-- Every saved recipe with a known cost, best profit first: { id, name, out, n, cost, value, profit,
-- perDay, route = "auction" | "vendor", missing = itemID of a material without a price }.
-- A recipe the character has not learned is left out when the setting says so: it cannot be
-- crafted, so its profit is no deal yet. C.profits(true) counts every recipe (what the row count
-- of the toggle shows).
function C.profits(countUnlearned)
    local now = F.Engine.clock()
    -- Item tooltips ask for these rows twice each, and the page on every redraw; with some hundreds of
    -- recipes one pass takes several milliseconds. The rows are kept while nothing changed (E.version),
    -- the prices are the same table and at most 5 seconds have passed (the spell book changes unseen).
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local hide = F.db.settings.hideUnlearned and true or false
    local want = not hide or countUnlearned and true or false
    local recipeCount = 0
    for _ in pairs(recipes()) do
        recipeCount = recipeCount + 1
    end
    local kept = C.kept
    if
        kept
        and kept.version == F.Engine.version
        and kept.history == history
        and kept.count == want
        and kept.hide == hide
        and kept.owner == F.Engine.owner()
        and kept.recipeCount == recipeCount
        and now - kept.at >= 0
        and now - kept.at < 5
    then
        return kept.rows
    end
    local rows, unlearned = C.computeProfits(countUnlearned, now, history)
    C.kept = {
        version = F.Engine.version,
        history = history,
        count = want,
        unlearned = unlearned,
        hide = hide,
        owner = F.Engine.owner(),
        recipeCount = recipeCount,
        at = now,
        rows = rows,
    }
    return rows
end

-- The best learned recipe that can use `id` as a material. The tooltip and Selling use this
-- value as the material's alternative exit, so both pages make the same choice when crafting is
-- worth more than selling the item. Keep the recipe row with the result because the tooltip also
-- needs its output to show the lower current auction price.
function C.materialRoutes(id, limit)
    if not id then
        return {}
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local rows = C.profits()
    C.materialCache = C.materialCache or {}
    local kept = C.materialCache[id]
    local function limited(list)
        if not limit or limit >= #list then
            return list
        end
        local out = {}
        for i = 1, math.max(0, limit) do
            out[i] = list[i]
        end
        return out
    end
    if kept and kept.rows == rows and kept.history == history and kept.version == F.Engine.version then
        return limited(kept.routes)
    end
    local unit = C.materialCost(history, id)
    if not U.finite(unit) then
        return {}
    end
    local list = {}
    for _, row in ipairs(C.profits()) do
        if row.learned and not row.missing then
            local value = F.Market.craftValue(row, id, unit)
            if value and value > 0 then
                list[#list + 1] = { value = value, name = row.name, row = row, unit = unit }
            end
        end
    end
    if #list > 1 then
        table.sort(list, function(a, b)
            return a.value > b.value
        end)
    end
    C.materialCache[id] = { rows = rows, history = history, version = F.Engine.version, routes = list }
    return limited(list)
end

function C.materialRoute(id)
    return C.materialRoutes(id, 1)[1]
end

function C.computeProfits(countUnlearned, now, history)
    local out = {}
    local learnedMap = C.learnedMap()
    local unlearned = 0
    local ctx = C.context()
    for id, r in pairs(recipes()) do
        if learnedMap[id] == false then
            unlearned = unlearned + 1
        end
        if countUnlearned or not C.hidden(learnedMap[id]) then
            local cost, missing = 0, nil
            local reagents = {}
            for _, slot in ipairs(recipeSlots(r)) do
                local best
                for _, option in ipairs(slot.options or {}) do
                    local unit = C.materialCost(history, option[1], ctx, r.out)
                    if unit and (not best or unit < best.unit) then
                        best = { id = option[1], qty = option[2] or 1, unit = unit }
                    end
                end
                if not best then
                    local fallback = slot.options and slot.options[1]
                    missing = fallback and fallback[1]
                    if fallback then
                        reagents[#reagents + 1] = { fallback[1], fallback[2] or 1 }
                    end
                    break
                end
                reagents[#reagents + 1] = { best.id, best.qty }
                cost = cost + best.unit * best.qty
            end
            local row = {
                id = id,
                name = r.name,
                out = r.out,
                n = r.n,
                nMax = r.nMax or r.n,
                missing = missing,
                reagents = reagents,
            }
            if not missing then
                local price, h = F.Deals.sellPriceOf(F.AH.keyFor(r.out), history)
                local vendor = F.AH.vendorPrice(r.out)
                local auction, perDay, deposit
                local key = F.AH.keyFor(r.out)
                if price then
                    local s = key and F.Deals.rateOf(key, h, price, now, r.n) or {}
                    perDay = s.known and s.perDay or nil
                    local kind = key and U.parseKey(key)
                    local left, _, paid = F.Market.auctionNet(r.out, kind and kind.kind, key, price, r.n)
                    auction, deposit = left, paid
                    -- Sure of selling one craft's products at the usual price (as Selling's).
                    row.sure, row.approx = F.Deals.sureOf(key, price, r.n, now)
                    -- Watched long enough and nobody bought one: its asking price earns nothing.
                    if perDay == 0 and (F.Market.watched(h) or F.Market.watched({ sales = h and h.flow })) then
                        auction, row.sure, row.neverSold = nil, nil, true
                    end
                end
                local vendorValue = vendor and vendor * r.n or nil
                if auction and (not vendorValue or auction > vendorValue) then
                    row.value, row.route = auction, "auction"
                elseif vendorValue then
                    row.value, row.route = vendorValue, "vendor"
                end
                -- The same rule as Selling's Best (Trade.sellWay): when both routes pass their
                -- thresholds, F.Market.routeVerdict decides, or leaves it open ("undecided").
                if auction and vendorValue then
                    local n = math.max(1, r.n or 1)
                    local routes = F.Market.sellRoutes({
                        cost = cost / n,
                        vendor = vendor,
                        post = price,
                        net = auction / n,
                        lost = deposit / n,
                    }, n, F.db.settings)
                    local quality = key and F.Deals.qualityAt(key, price, now)
                    local verdict = F.Market.routeVerdict(routes, {
                        sure = row.sure,
                        reliable = quality and quality.reliable,
                    }, F.db.settings)
                    if verdict then
                        row.route = verdict.way
                        row.value = verdict.way == "vendor" and vendorValue or auction
                    end
                end
                if row.route then
                    row.exit = row.route == "vendor" and vendor or price
                    row.risk = row.route == "vendor" and 0 or deposit
                end
                row.cost, row.perDay, row.key = math.floor(cost), perDay, key
                row.profit = row.value and row.value - row.cost or nil
            end
            row.learned = learnedMap[id] ~= false
            out[#out + 1] = row
        end
    end
    table.sort(out, function(a, b)
        local x, y = a.profit or -math.huge, b.profit or -math.huge
        if x ~= y then
            return x > y
        end
        return tostring(a.name) < tostring(b.name)
    end)
    return out, unlearned
end

-- A saved recipe was cast (a recipe's ID is its spell's). Materials the player holds as
-- positions (bought on the auction house) carry their cost to the product as a chain
-- (F.Data.convert); materials not held are not counted. Nothing when no material is held.
C.pending = C.pending or {}

function C.onCast(spellID)
    local r = spellID and recipes()[spellID]
    if type(r) ~= "table" or type(r.r) ~= "table" or not r.out then
        return nil
    end
    -- Retail can report the successful cast before the result and bag delta. Keep
    -- the plan pending until the result event identifies the actual yield.
    if F.AH.isRetail and F.AH.isRetail() then
        C.pending[spellID] = { at = F.Engine.clock() }
        return nil
    end
    local char = F.Engine.char()
    local inputs = {}
    for _, m in ipairs(r.r) do
        local key = F.AH.keyFor(m[1])
        if key and char.positions[key] then
            inputs[#inputs + 1] = { key = key, qty = m[2] or 1 }
        end
    end
    local out = F.AH.keyFor(r.out)
    if #inputs == 0 or not out then
        return nil
    end
    return F.Data.convert(char, "craft", inputs, { { key = out, name = r.name, qty = r.n or 1 } }, F.Engine.clock())
end

function C.onResult(spellID, quantity)
    local pending = C.pending and C.pending[spellID]
    if not pending then
        return nil
    end
    C.pending[spellID] = nil
    local r = recipes()[spellID]
    if type(r) ~= "table" then
        return nil
    end
    local char = F.Engine.char()
    local inputs = {}
    for _, m in ipairs(r.r or {}) do
        local key = F.AH.keyFor(m[1])
        if key and char.positions[key] then
            inputs[#inputs + 1] = { key = key, qty = m[2] or 1 }
        end
    end
    local out = F.AH.keyFor(r.out)
    if #inputs == 0 or not out then
        return nil
    end
    local qty = U.finite(quantity) and math.max(1, math.floor(quantity)) or r.n or 1
    return F.Data.convert(char, "craft", inputs, { { key = out, name = r.name, qty = qty } }, F.Engine.clock())
end

-- Units of an item the player already has, in the bags, the bank and the mail (the bank and the
-- mail as last seen); `bagsOnly`: in the bags.
function C.have(id, bagsOnly)
    local n = F.Compat.itemCount(id, not bagsOnly)
    local stock = not bagsOnly and F.db and F.Engine.char().stock
    return n + (stock and stock.mail and stock.mail[id] or 0)
end

-- How many crafts of a recipe are worth making now, and what to buy for them. Crafts are added one
-- at a time; each takes its materials cheapest first: the stock in the bags and the bank (valued
-- at the material's usual cost, though it is not bought), then the lots of a fresh check or of the
-- last full scan, then a merchant's price, else the usual price as an estimate. A craft is planned
-- while what it brings (Crafting.profits: the product after the cut and the deposit, or the
-- vendor) exceeds what its materials cost by C.PLAN_RETURN of it. The plan also ends at
--   * a day of the product's sales, less the product held (auction route; one craft to try when
--     the sales are not measured, none when nothing sells),
--   * the lots listed, the money on hand (settings.spendShare of it), or C.PLAN_MAX crafts.
-- Each material's price limit is the dearest unit the plan takes of it, so a shopping list entry
-- buys exactly the lots that keep the crafts paying.
-- { crafts, limit, perDay, value, cost, profit, materials = { { id, key, name, per, held, buy,
-- maxPrice, spend, estimated } } }, or nil and a reason ("missing", "unknown").
C.PLAN_RETURN = U.TUNING.planReturn
C.PLAN_MAX = 100
C.PLAN_DAYS = 1

local function lotsOf(key, id, history, ctx, product)
    local rows, estimated = {}, false
    local check = F.Trade.prices[key]
    local source = check and F.Engine.clock() - check.at <= 300 and check or F.Trade.scanPrice(key)
    for _, l in ipairs(source and source.rows or {}) do
        if U.finite(l.unit) and l.unit > 0 and (l.qty or 0) > 0 then
            rows[#rows + 1] = { unit = l.unit, qty = l.qty }
        end
    end
    local merchant, guessed = C.merchantPrice(id)
    if merchant then
        rows[#rows + 1] = { unit = merchant, qty = math.huge, guessed = guessed }
    end
    local own, costSource = C.materialCost(history, id, ctx, product)
    if costSource == "craft" then
        rows[#rows + 1] = { unit = own, qty = math.huge, make = true }
    end
    if #rows == 0 then
        local usualCost = C.buyCost(history, id)
        if usualCost then
            rows[1] = { unit = usualCost, qty = math.huge }
            estimated = true
        end
    end
    table.sort(rows, function(a, b)
        return a.unit < b.unit
    end)
    return rows, estimated
end

-- `opts.anySales`: no cap from the product's sales (how many could be made at a profit at all, the
-- page's Can make). `opts.force`: exactly `requested` crafts while lots last, profit and money
-- unchecked, for a player who chose to make more than pays (asked first on the page).
function C.plan(recipeID, row, requested, opts)
    opts = opts or {}
    local r = recipes()[recipeID]
    if not r then
        return nil, "unknown"
    end
    if not row or row.id ~= recipeID then
        row = nil
        for _, p in ipairs(C.profits(true)) do
            if p.id == recipeID then
                row = p
                break
            end
        end
    end
    if not row or row.missing or not row.value then
        return nil, "missing"
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local made = math.max(1, r.n or 1)
    requested = U.finite(requested) and math.floor(requested) or nil
    local plan = {
        crafts = 0,
        perDay = row.perDay,
        value = row.value,
        cost = 0,
        spend = 0,
        materials = {},
        requested = requested,
        output = 0,
    }
    -- How many crafts the sales take.
    local cap, capLimit = C.PLAN_MAX, "max"
    if opts.force and requested and requested > 0 then
        cap, capLimit = requested, "selected"
    elseif row.route == "auction" and not opts.anySales then
        if not row.perDay then
            cap, capLimit = 1, "unknown_sales"
        else
            local units = row.perDay * C.PLAN_DAYS - C.have(r.out)
            cap, capLimit = math.max(0, math.floor(units / made)), "sales"
            if cap > C.PLAN_MAX then
                cap, capLimit = C.PLAN_MAX, "max" -- a busy market still ends at C.PLAN_MAX crafts
            end
            if cap == 0 then
                capLimit = row.perDay * C.PLAN_DAYS >= made and "stock" or "no_sales"
            end
        end
    end
    if requested and requested > 0 and not opts.force then
        cap = math.min(cap, requested)
        if capLimit == "max" then
            capLimit = "selected"
        end
    end
    local money = F.Deals.budget()
    local ctx = C.context()
    local mats = {}
    local selected = (row and row.reagents) or nil
    if not selected or #selected == 0 then
        selected = {}
        for _, slot in ipairs(recipeSlots(r)) do
            local best
            for _, option in ipairs(slot.options or {}) do
                local unit = C.materialCost(history, option[1], ctx, r.out)
                if unit and (not best or unit < best.unit) then
                    best = { option[1], option[2] or 1, unit = unit }
                end
            end
            if best then
                selected[#selected + 1] = { best[1], best[2] }
            end
        end
    end
    for _, m in ipairs(selected) do
        local kind = F.AH.kindOf(m[1])
        local key = kind and U.key(kind, m[1]) or nil
        local lots, estimated = lotsOf(key or "", m[1], history, ctx, r.out)
        local buyable = kind ~= nil and kind ~= "gear"
        if not buyable then
            for i = #lots, 1, -1 do
                if not lots[i].make then
                    table.remove(lots, i) -- gear cannot be bought for a recipe, only made
                end
            end
        end
        local mat = {
            id = m[1],
            key = key,
            name = U.itemInfo(m[1]),
            per = m[2],
            held = C.have(m[1]),
            usedHeld = 0,
            buy = 0,
            make = 0,
            spend = 0,
            maxPrice = nil,
            estimated = estimated,
            usual = C.materialCost(history, m[1], ctx, r.out) or 0,
            lots = lots,
            lot = 1,
            taken = 0, -- units taken of the current lot
            buyable = buyable,
        }
        mats[#mats + 1] = mat
        plan.materials[#plan.materials + 1] = mat
    end
    local limit = capLimit
    while plan.crafts < cap do
        -- The cost of one more craft, without taking it yet.
        local cost, spend, ran = 0, 0, false
        local takes = {}
        for i, mat in ipairs(mats) do
            local need, fromHeld = mat.per, math.min(mat.per, math.max(0, mat.held - mat.usedHeld))
            need = need - fromHeld
            cost = cost + fromHeld * mat.usual
            local lot, taken, top = mat.lot, mat.taken, nil
            local buy, paid, make, guessed = 0, 0, 0, false
            while need > 0 do
                local l = mat.lots[lot]
                if not l then
                    ran = true
                    break
                end
                local n = math.min(need, l.qty - taken)
                if n <= 0 then
                    lot, taken = lot + 1, 0
                else
                    need, taken = need - n, taken + n
                    -- What is made costs the money of its own materials.
                    cost, spend = cost + n * l.unit, spend + n * l.unit
                    if l.make then
                        make = make + n
                    else
                        buy, paid, top = buy + n, paid + n * l.unit, l.unit
                        guessed = guessed or l.guessed
                    end
                end
            end
            takes[i] = {
                fromHeld = fromHeld,
                lot = lot,
                taken = taken,
                buy = buy,
                paid = paid,
                top = top,
                make = make,
                guessed = guessed,
            }
        end
        if ran then
            limit = "supply"
            break
        end
        if not opts.force and row.value - cost < row.value * C.PLAN_RETURN then
            limit = plan.crafts == 0 and "no_profit" or "price"
            break
        end
        if not opts.force and plan.spend + spend > money then
            limit = "money"
            break
        end
        plan.crafts = plan.crafts + 1
        plan.cost, plan.spend = plan.cost + cost, plan.spend + spend
        for i, mat in ipairs(mats) do
            local t = takes[i]
            mat.usedHeld, mat.lot, mat.taken = mat.usedHeld + t.fromHeld, t.lot, t.taken
            mat.buy, mat.spend = mat.buy + t.buy, mat.spend + t.paid
            mat.make, mat.guessed = mat.make + t.make, mat.guessed or t.guessed
            if t.top then
                mat.maxPrice = math.max(mat.maxPrice or 0, t.top)
            end
        end
    end
    for _, mat in ipairs(mats) do
        mat.lots, mat.lot, mat.taken = nil, nil, nil
    end
    plan.limit = limit
    plan.profit = plan.crafts * row.value - plan.cost
    plan.output = plan.crafts * made
    return plan
end

-- What a plan (C.plan) buys, in order: { key, id, name, qty, max } for each material, the materials of
-- what it makes taking the place of the made ones (C.expand, down to C.CRAFT_DEPTH). One entry a key.
function C.materialOrder(plan)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local wanted, order, made = {}, {}, {}
    local function want(key, id, max, qty, name, total)
        local w = wanted[key]
        if not w then
            w = { key = key, id = id, max = 0, qty = 0 }
            wanted[key], order[#order + 1] = w, w
        end
        w.max, w.qty, w.name = math.max(w.max, max), w.qty + qty, w.name or name
        w.total = (w.total or 0) + (total or max * qty)
    end
    for _, mat in ipairs(plan and plan.materials or {}) do
        if mat.buy > 0 and mat.key and mat.maxPrice then
            want(mat.key, mat.id, mat.maxPrice, mat.buy, mat.name, mat.spend)
        end
        if mat.make > 0 then
            made[mat.id] = mat.make
        end
    end
    local parts = C.expand(made, history)
    local ids = {}
    for id in pairs(parts) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local kind = F.AH.kindOf(id)
        local unit = C.buyCost(history, id)
        if kind and kind ~= "gear" and unit and parts[id] > 0 then
            want(U.key(kind, id), id, unit, parts[id], U.itemInfo(id))
        end
    end
    return order
end

-- The dearest the materials of one craft may cost while it still pays (C.PLAN_RETURN of what the
-- product brings stays as profit): the page's Up to beside the cheapest cost.
function C.breakEven(row)
    if not row or not U.finite(row.value) or row.value <= 0 then
        return nil
    end
    return math.floor(row.value * (1 - C.PLAN_RETURN))
end

-- Products that can be made at a profit from the lots, merchants and stock there are now, whatever
-- the product sells a day (C.plan with anySales). Kept a few seconds a recipe: the page asks on
-- every redraw for each row in view.
C.canMakeCache = {}
function C.canMake(row, now)
    if not row or row.missing or not row.value then
        return nil
    end
    now = now or F.Engine.clock()
    local hit = C.canMakeCache[row.id]
    if hit and hit.row == row and now - hit.at < 5 then
        return hit.n
    end
    local plan = C.plan(row.id, row, nil, { anySales = true })
    local n = plan and plan.output or nil
    C.canMakeCache[row.id] = { row = row, at = now, n = n }
    return n
end

-- Puts the materials of the plan (C.plan) on the shopping list: each the units to buy, at the
-- price limit that keeps the crafts paying. Returns the entries added and the plan. With `count`,
-- the materials of that many crafts at their usual cost, less what the bags and the bank hold.
function C.shopMaterials(recipeID, count)
    local r = recipes()[recipeID]
    if not r then
        return 0
    end
    if not count then
        local plan, why = C.plan(recipeID)
        if not plan then
            return 0, nil, why
        end
        local added = 0
        local first
        for _, w in ipairs(C.materialOrder(plan)) do
            if F.Shopping.widen(w.key, w.max, w.qty, w.name) then
                first = first or w.key
                added = added + 1
            end
        end
        return added, plan, nil, first
    end
    local needs = {}
    local selected = {}
    for _, slot in ipairs(recipeSlots(r)) do
        local option = slot.options and slot.options[1]
        if option then
            selected[#selected + 1] = option
        end
    end
    for _, m in ipairs(selected) do
        needs[m[1]] = (needs[m[1]] or 0) + m[2] * count - C.have(m[1])
    end
    return C.shopNeeds(needs)
end

-- Puts materials on the shopping list, each at its usual cost (what is cheaper to make is replaced
-- by its materials, C.expand): needs[itemID] = units to buy. Returns
-- how many entries the list took and the first key to show.
function C.shopNeeds(needs)
    local added = 0
    local first
    for _, w in ipairs(C.needOrder(needs)) do
        -- An entry already there is widened, its quantity not added to: an entry never counts
        -- down as units are bought (F.Shopping.bought), so each click would grow it by a day of
        -- materials.
        if F.Shopping.widen(w.key, w.max, w.qty, w.name) then
            first = first or w.key
            added = added + 1
        end
    end
    return added, first
end

-- needs[itemID] = units to buy, as { key, id, name, qty, max } in item order, what is cheaper to make
-- replaced by its materials (C.expand), each at its usual cost; gear and unpriced items left out.
function C.needOrder(needs)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    needs = C.expand(needs, history)
    local ids, out = {}, {}
    for id in pairs(needs) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local kind = F.AH.kindOf(id)
        local unit = C.buyCost(history, id)
        if kind and kind ~= "gear" and unit and needs[id] > 0 then
            out[#out + 1] = { key = U.key(kind, id), id = id, name = U.itemInfo(id), qty = needs[id], max = unit }
        end
    end
    return out
end
