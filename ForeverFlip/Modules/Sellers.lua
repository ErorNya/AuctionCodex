-- Realm-qualified sellers are local to one auction house. Never filter the input
-- to sales tracking, the advisor, history, sharing or the sell-price calculation.
local F = ForeverFlip
local U = F.Util
local S = {}
F.Sellers = S

local function fold(name)
    return (U.fold(name):gsub("І", "і"):gsub("Ї", "ї"):gsub("Ґ", "ґ"):gsub("Є", "є"):gsub("Ё", "ё"))
end

local function compute(name, realmName)
    if name:find("[|%c]") then
        return
    end
    name = name:match("^%s*(.-)%s*$"):gsub("%s+", " ")
    local who, realm = name:match("^([^%-]+)%-(.+)$")
    who, realm = who or name, realm or realmName
    if
        who == ""
        or who == "?"
        or who == "Unknown"
        or who == UNKNOWNOBJECT
        or who == UNKNOWN
        or not realm
        or realm == ""
        or realm == "?"
    then
        return
    end
    return fold(who) .. "-" .. F.Compat.realmKey(fold(realm)), who .. "-" .. realm
end

-- Every row of a full scan asks for its seller (a dozen string copies each): the answers are kept
-- for the realm they were made on. A few thousand sellers; started over past IDENTITY_KEEP.
local IDENTITY_KEEP = 20000
local keys, displays, cached, keptRealm = {}, {}, 0, nil
local function identity(name)
    if type(name) ~= "string" then
        return
    end
    local realmName = F.Engine.realmName()
    if U.secret(name) then
        return compute(name, realmName) -- a value the client hides is no table key
    end
    if realmName ~= keptRealm or cached >= IDENTITY_KEEP then
        keys, displays, cached, keptRealm = {}, {}, 0, realmName
    end
    local key = keys[name]
    if key == nil then
        local display
        key, display = compute(name, realmName)
        keys[name], displays[name], cached = key or false, display or false, cached + 1
        return key, display
    end
    if key then
        return key, displays[name]
    end
end

local function scopeList(scope)
    local all = F.db and F.db.ignoredSellers
    if type(all) == "table" and next(all) then
        local list = all[scope or F.Engine.scope()]
        return type(list) == "table" and list or nil
    end
end

function S.names()
    local names = {}
    for _, name in pairs(scopeList() or {}) do
        names[#names + 1] = name
    end
    table.sort(names)
    return names
end

function S.ignored(name)
    local list = scopeList()
    return list and list[identity(name)] ~= nil or false
end

-- A bucket is indivisible by owner. An empty or incomplete owner list cannot
-- prove that every seller in it has been ignored.
local function owners(r, visit)
    local names = r.owners
    if type(names) == "table" and next(names) then
        local n = 0
        for index, name in pairs(names) do
            n = n + 1
            if type(index) ~= "number" or index > #names then
                visit(nil)
            end
            visit(name)
        end
        if n ~= #names then
            visit(nil)
        end
    else
        visit(r.owner)
    end
end

local function status(row, list)
    if not row.owners then
        local key = identity(row.owner)
        if not key then
            return "unknown"
        end
        return list and list[key] and "blocked" or "known"
    end
    local excluded, known, unknown = 0, 0, false
    local first, mixed
    owners(row, function(name)
        local key = identity(name)
        if not key then
            unknown = true
        else
            known = known + 1
            first = first or key
            if first ~= key then
                mixed = true
            end
            if list and list[key] then
                excluded = excluded + 1
            end
        end
    end)
    if unknown or known == 0 then
        return "unknown"
    end
    if excluded == known then
        return "blocked"
    end
    return mixed and "mixed" or "known"
end

function S.status(row, scope)
    return status(row, scopeList(scope))
end

-- Equal-price commodity rows can be pooled by the server, including lots that
-- appeared separately in a full scan. The server chooses whose units are sold.
local function bucket(rows, first, last)
    if first == last then
        return rows[first]
    end
    local names, seen = {}, {}
    local function collect(name)
        name = name or false
        if not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    for i = first, last do
        owners(rows[i], collect)
    end
    return { owners = names }
end

local function groupEnd(rows, i, pooled)
    local j = i
    if pooled then
        while rows[j + 1] and rows[j + 1].unit == rows[i].unit do
            j = j + 1
        end
    end
    return j
end

-- A retained prefix can end in the middle of one price. Commodities pool
-- that price. For individual auctions only the anonymous browse pools it.
local function includeTail(row, kind, pooled)
    if kind == "commodity" then
        row.owners = pooled.owners
    else
        row.priceOwners = pooled
    end
end

function S.prefix(rows, kind, limit)
    local copy = {}
    for i = 1, math.min(limit, #rows) do
        copy[i] = rows[i]
    end
    if rows[limit + 1] and rows[limit + 1].unit == rows[limit].unit then
        local row = {}
        for key, value in pairs(rows[limit]) do
            row[key] = value
        end
        includeTail(row, kind, bucket(rows, limit, groupEnd(rows, limit, true)))
        copy[limit] = row
    end
    return copy
end

-- During an unsorted full scan the most expensive retained price can only
-- fall. Keep one set of omitted sellers at that boundary, without extra lots.
function S.overflow(g, unit, owner, qty)
    if unit ~= g.tailUnit then
        g.tailUnit, g.tailOwners, g.tailQty = unit, {}, 0
    end
    g.tailOwners[owner or false] = true
    if g.kind == "commodity" then
        g.tailQty = g.tailQty + qty
    end
end

function S.finishRows(g)
    local row = g.rows[#g.rows]
    if row and row.unit == g.tailUnit then
        local names = { row.owner or false }
        for name in pairs(g.tailOwners) do
            names[#names + 1] = name
        end
        includeTail(row, g.kind, { owners = names })
        if g.kind == "commodity" then
            row.qty = row.qty + g.tailQty
        end
    end
    g.tailUnit, g.tailOwners, g.tailQty = nil, nil, nil
end

function S.buyRows(rows, kind, scope)
    local list = scopeList(scope)
    if not list then
        return rows
    end
    -- The rows themselves while no price was left out: a copy for every item of a scan was garbage.
    local result, lowest, i = nil, nil, 1
    while i <= #rows do
        local j = groupEnd(rows, i, kind == "commodity")
        if status(bucket(rows, i, j), list) == "blocked" then
            lowest = lowest or rows[i].unit
            if not result then
                result = {}
                for n = 1, i - 1 do
                    result[n] = rows[n]
                end
            end
            -- A commodity order always starts at the cheapest unit and
            -- cannot jump over even one excluded price level.
            if kind == "commodity" then
                break
            end
        elseif result then
            for n = i, j do
                result[#result + 1] = rows[n]
            end
        end
        i = j + 1
    end
    return result or rows, lowest
end

-- Exact searches can run before a full scan, after /reload, or after the scan's
-- rows have been released. Keep only a wholly excluded low for the same five
-- minutes as the scan rows. Never attach these observations to saved deals.
local excludedLows, pruneAt = {}, 0
function S.observeLow(key, rows, scope, at)
    if scope ~= F.Engine.scope() then
        return
    end
    local list = scopeList(scope)
    local lows = excludedLows[scope]
    if not list and not lows then
        return
    end
    if at >= pruneAt then
        for _, observed in pairs(excludedLows) do
            for k, low in pairs(observed) do
                if at - low.at > 300 then
                    observed[k] = nil
                end
            end
        end
        pruneAt = at + 300
    end
    if lows then
        lows[key] = nil
    end
    if list and rows[1] then
        local row = bucket(rows, 1, groupEnd(rows, 1, true))
        if status(row, list) == "blocked" then
            lows = lows or {}
            excludedLows[scope] = lows
            lows[key] = { unit = rows[1].unit, row = row, at = at }
        end
    end
end

-- A browse row carries no owners. True means every seller observed at the
-- price was excluded. False means there was another or an unknown owner.
-- Nil means we have no observation of this price for this exact variant.
function S.blockedPrice(key, price, scope)
    local last, list = F.Scan.last, scopeList(scope)
    if not list or type(price) ~= "number" then
        return nil
    end
    local low = excludedLows[scope] and excludedLows[scope][key]
    if
        low
        and low.unit == price
        and F.Engine.clock() - low.at <= 300
        and (not last or last.scope ~= scope or low.at >= (last.at or 0))
    then
        return status(low.row, list) == "blocked"
    end
    if not last or last.scope ~= scope or F.Engine.clock() - (last.at or 0) > 300 then
        return nil
    end
    local g = last.checkedGroups and last.checkedGroups[key] or last.groups and last.groups[key]
    local found
    for _, row in ipairs(g and g.rows or {}) do
        if row.unit > price then
            break
        end
        if row.unit == price then
            if status(row.priceOwners or row, list) ~= "blocked" then
                return false
            end
            found = true
        end
    end
    return found
end

-- A known ending may be on the sniper's recheck cooldown and therefore
-- missing from the current candidates, even though its price still counts.
function S.excludedEnding(id, price, scope)
    if scopeList(scope) then
        for _, key in ipairs(F.Sniper.gearFor(id) or {}) do
            if S.blockedPrice(key, price, scope) then
                return true
            end
        end
    end
    return false
end

local function excludedFind(deal, scope)
    if deal.quick and not deal.verified then
        local known = S.blockedPrice(deal.key, deal.maxUnit, scope)
        return known or known == nil and deal.anyEnding and S.excludedEnding(deal.id, deal.maxUnit, scope)
    end
end

-- Market returns newly built lots. Retain owner information for the exact
-- prefix used by this route, including the rest of a vendor offer.
function S.attach(deal, rows, kind)
    if not deal then
        return
    end
    local lots = deal.offer and deal.offer.lots or deal.lots or {}
    local out, i = {}, deal.firstRow or 1
    local last = i + #lots - 1
    while i <= last and i <= #rows do
        local j = groupEnd(rows, i, kind == "commodity")
        local r = bucket(rows, i, j)
        out[#out + 1] = { owner = r.owner, owners = r.owners }
        i = j + 1
    end
    deal.sellerLots = out
end

function S.allowed(deal, scope)
    local verifiedScope = deal.sellerLots and deal.sellerLots.scope
    if verifiedScope and verifiedScope ~= (scope or F.Engine.scope()) then
        return false
    end
    local list = scopeList(scope)
    if list then
        if deal.recovered and next(list) then
            return false
        end
        for _, row in ipairs(deal.sellerLots or {}) do
            if status(row, list) == "blocked" then
                return false
            end
        end
    end
    return true
end

function S.allRoutesAllowed(d, scope)
    for route in F.Deals.eachRoute(d) do
        if not S.allowed(route, scope) then
            return false
        end
    end
    return true
end

function S.details(deal)
    local names, seen, unsure = {}, {}, false
    local list = scopeList()
    local function collect(name)
        local key, display = identity(name)
        if key and not seen[key] then
            seen[key] = true
            names[#names + 1] = display
        end
    end
    for _, row in ipairs(deal.sellerLots or {}) do
        owners(row, collect)
        unsure = unsure or status(row, list) ~= "known"
    end
    table.sort(names)
    return names, unsure or #names == 0
end

-- My Bids can name a previously anonymous auction after the check. Update
-- only our own row copies. Never extend the lifetime of a verified price.
local function bidOwners(rows, lots, seen)
    for i, row in ipairs(rows or {}) do
        local id = lots[i] and lots[i].auctionID
        if id and seen[id] then
            local seller = F.Bids.sellerFor(id, row)
            if seller ~= row then
                row.owner, row.owners = seller.owner, seller.owners
            end
        end
    end
end

local function updateRoute(d, seen)
    if d and d.sellerLots then
        bidOwners(d.sellerLots, d.offer and d.offer.lots or d.lots or {}, seen)
    end
end

local function refreshDeals(scope, seen)
    -- Re-evaluate only affected deals. A new search is still required before
    -- purchase. Preserve the full price ladder even if the first seller changed.
    local deals, retry = F.Deals.scope == scope and F.Deals.list or {}, {}
    for i = #deals, 1, -1 do
        local d = deals[i]
        if seen and d.kind ~= "commodity" and d.rows then
            bidOwners(d.rows, d.rows, seen)
            for route in F.Deals.eachRoute(d) do
                updateRoute(route, seen)
            end
        end
        if not seen and excludedFind(d, scope) then
            table.remove(deals, i)
        elseif not S.allRoutesAllowed(d, scope) then
            retry[#retry + 1] = table.remove(deals, i)
        end
    end
    local last = F.Scan.last
    for _, d in ipairs(retry) do
        local g = last and last.scope == scope and last.groups and last.groups[d.key]
        if d.rows then
            g = d
            S.observeLow(d.key, d.rows, scope, d.verified or F.Engine.clock())
        end
        if g then
            local history = F.Data.market(F.db, scope).history[d.key]
            local deal = F.Deals.evaluate(g, F.AH.vendorPrice(d.id), history, F.Engine.clock())
            if deal then
                F.Deals.add(deal, scope)
            end
        end
    end
end

function S.onBids(scope, seen)
    if next(seen) and F.Deals.scope == scope then
        refreshDeals(scope, seen)
    end
end

function S.set(name, ignore, scope)
    local key, display = identity(name)
    if not key or not F.db or scope and scope ~= F.Engine.scope() then
        return false
    end
    scope = F.Engine.scope()
    if type(F.db.ignoredSellers) ~= "table" then
        F.db.ignoredSellers = {}
    end
    local list = scopeList(scope) or {}
    list[key] = ignore and display or nil
    F.db.ignoredSellers[scope] = next(list) and list or nil
    S.revision = (S.revision or 0) + 1
    local op = F.Trade.op
    if op and not S.allowed(op, scope) then
        F.Trade.cancel()
    end
    F.Sniper.judged = {}
    local last = F.Scan.last
    if not ignore and last and last.groups and last.scope == scope and not F.Scan.job then
        F.Scan.repricing = { last = last }
    end
    refreshDeals(scope)
    for k, offer in pairs(F.Bids.offers) do
        if (not offer.scope or offer.scope == scope) and S.status(offer, scope) == "blocked" then
            F.Bids.offers[k] = nil
        end
    end
    F.Engine.changed()
    return true
end
