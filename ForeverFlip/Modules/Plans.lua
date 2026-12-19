-- Plans from the Forever Flip site. Sync writes the player's active plans into the
-- ForeverFlip_Shared addon (Plans.lua, the global ForeverFlipPlans), and nothing here saves them:
-- unlinking Sync from the site empties the file and the plans are gone at the next /reload.
-- A plan row is { item = item ID, action = "buy_and_sell" or "buy_and_vendor", quantity, max, target }:
-- its item becomes a shopping entry up to `max` (Shopping.entry, after the player's own rules) until
-- `quantity` units were bought for the plan, and a "buy_and_sell" row keeps Selling's floor at the
-- break-even of `max` (Trade.floorFor). Every journal entry of a plan item carries the plan's id
-- (Data.log), so the site can tell what each plan cost and brought.
local F = ForeverFlip
local U = F.Util
local P = {}
F.Plans = P

local builtFrom, index -- the ForeverFlipPlans table indexed: scope -> item ID -> { plan, row }
local boughtOf -- "plan:item" -> units bought for the plan, from every character's journal

local function source()
    local t = _G.ForeverFlipPlans
    return type(t) == "table" and type(t.plans) == "table" and t or nil
end

-- The journal changed (a purchase for a plan): what is left to buy is counted again.
function P.changed()
    boughtOf = nil
end

-- The site's plans at one auction house (its scope, as F.Engine.scope gives it), or all of them.
function P.list(scope)
    local out, t = {}, source()
    for _, p in ipairs(t and t.plans or {}) do
        if
            type(p) == "table"
            and type(p.items) == "table"
            and type(p.scope) == "string"
            and (scope == nil or F.Engine.siteScope(p.scope) == scope)
        then
            out[#out + 1] = p
        end
    end
    return out
end

local function plans()
    local t = source()
    if t ~= builtFrom or not index then
        builtFrom, index, boughtOf = t, {}, nil
        for _, p in ipairs(P.list()) do
            local scope = F.Engine.siteScope(p.scope)
            local byItem = index[scope] or {}
            index[scope] = byItem
            for _, row in ipairs(p.items) do
                local id = type(row) == "table" and tonumber(row.item)
                if id and not byItem[id] then
                    byItem[id] = { plan = p, row = row }
                end
            end
        end
    end
    return index
end

-- The plan and its row for an item at a scope (the player's auction house when nil), or nil.
function P.find(key, scope)
    scope = scope or F.Engine and F.Engine.scope()
    local byItem = scope and plans()[scope]
    local item = byItem and U.parseKey(key)
    local hit = item and byItem[item.id]
    if hit then
        return hit.plan, hit.row
    end
    return nil
end

-- Units bought for a plan's item by every character of the account (the journal keeps 500 entries
-- each, so a very old plan can count fewer).
function P.bought(planID, itemID)
    if not boughtOf then
        boughtOf = {}
        local chars = F.db and type(F.db.chars) == "table" and F.db.chars or {}
        for _, c in pairs(chars) do
            local journal = type(c) == "table" and type(c.journal) == "table" and c.journal or {}
            for _, e in ipairs(journal) do
                local item = e.kind == "buy" and e.plan and U.parseKey(e.key)
                if item then
                    local k = e.plan .. ":" .. item.id
                    boughtOf[k] = (boughtOf[k] or 0) + (tonumber(e.qty) or 1)
                end
            end
        end
    end
    return boughtOf[tostring(planID) .. ":" .. tostring(itemID)] or 0
end

-- Units still to buy for a row (nil: the plan names no quantity).
function P.left(plan, row)
    local want = tonumber(row.quantity)
    if not want or want <= 0 then
        return nil
    end
    return math.max(0, want - P.bought(plan.id, tonumber(row.item)))
end

-- The shopping entry of a plan item (Shopping.entry): its price limit and what is left to buy; a
-- "buy_and_sell" row values the units at its target, as a buy out to resell does.
function P.order(key)
    local plan, row = P.find(key)
    local max = row and tonumber(row.max)
    if not max or max <= 0 then
        return nil
    end
    local left = P.left(plan, row)
    if left and left < 1 then
        return nil
    end
    local target = row.action == "buy_and_sell" and tonumber(row.target) or nil
    return {
        max = math.floor(max),
        qty = left,
        resell = target and target > 0 and math.floor(target) or nil,
        plan = plan.id,
        planMode = row.action == "buy_and_vendor" and "vendor" or row.action == "buy_and_sell" and "flip" or nil,
        planTitle = plan.title,
    }
end

-- What the site's journal says the account still holds at an auction house (the player's when
-- nil): { item, held, cost, expired } a row, Sync's `sells` in ForeverFlipPlans. Every synced
-- character's stock, which this character's own records cannot see.
function P.held(scope)
    scope = scope or F.Engine.scope()
    local t, out = source(), {}
    for _, row in ipairs(t and type(t.sells) == "table" and t.sells or {}) do
        local item = type(row) == "table" and tonumber(row.item)
        local held = item and tonumber(row.held)
        if held and held > 0 and type(row.scope) == "string" and F.Engine.siteScope(row.scope) == scope then
            out[#out + 1] = {
                item = item,
                held = math.floor(held),
                cost = math.max(0, tonumber(row.cost) or 0),
                expired = math.max(0, tonumber(row.expired) or 0),
            }
        end
    end
    return out
end

-- What a plan says about selling an item: the floor (break-even of its buy price) and the target,
-- or nil for an item no plan resells.
function P.sell(key)
    local plan, row = P.find(key)
    if not row or row.action ~= "buy_and_sell" then
        return nil
    end
    local max, target = tonumber(row.max), tonumber(row.target)
    return {
        plan = plan,
        floor = max and max > 0 and F.Market.breakEven(max, 1) or nil,
        target = target and target > 0 and math.floor(target) or nil,
    }
end
