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

-- Looking an item up ------------------------------------------------------------------------------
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
        pcall(F.AH.browseMore)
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

-- entry = { max = copper per unit, qty = units wanted (nil: any), name }
-- `resell` (optional): the price the units are resold at (a buy out against an undercut, from
-- Selling -> Undercuts). Such an entry counts down as units are bought and goes when done.
function S.add(key, max, qty, name, resell)
    if not U.parseKey(key) or not U.finite(max) or max <= 0 then
        return false
    end
    list()[key] = {
        max = math.floor(max),
        qty = U.finite(qty) and qty > 0 and math.floor(qty) or nil,
        name = name,
        resell = U.finite(resell) and resell > 0 and math.floor(resell) or nil,
    }
    F.Engine.changed()
    return true
end

-- Units of the item were bought: a buy-out entry counts them down.
function S.bought(key, qty)
    local e = S.orders[key] or F.db and list()[key]
    if not e or not e.resell or not e.qty then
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
    if F.Deals.get(key) and F.Deals.get(key).mode == "shop" then
        F.Deals.remove(key)
    end
    F.Engine.changed()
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
    return S.orders[key] or F.db and list()[key]
end

-- The rule the player saved for the item, never a session order: what the list page shows and
-- removes (S.entry, order first, is what deals are evaluated with).
function S.saved(key)
    return F.db and list()[key] or nil
end

function S.maxPrice(key)
    local e = F.db and list()[key]
    return e and e.max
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

function S.block(key, name)
    blockedList()[key] = name or key
    F.Deals.remove(key)
    F.Engine.changed()
end

function S.unblock(key)
    blockedList()[key] = nil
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
        out[#out + 1] = { key = key, name = name }
    end
    table.sort(out, function(a, b)
        return tostring(a.name) < tostring(b.name)
    end)
    return out
end

-- A shopping deal from listings sorted cheapest first: every unit at or below the wanted price,
-- up to the wanted quantity and the budget. "Profit" is the saving against the wanted price.
function S.evaluate(rows, key, budget)
    local e = S.entry(key)
    if not e then
        return nil
    end
    local item = U.parseKey(key)
    local qty, cost, saving, used = 0, 0, 0, {}
    for _, r in ipairs(rows) do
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
    if e.resell then
        profit = F.Market.net(e.resell, qty) - cost
    end
    return {
        mode = "shop",
        qty = qty,
        cost = cost,
        exit = e.resell or e.max,
        profit = profit,
        roi = cost > 0 and profit / cost or 0,
        maxUnit = used[#used].unit,
        lots = used,
        resell = e.resell,
        wanted = e.qty,
    }
end
