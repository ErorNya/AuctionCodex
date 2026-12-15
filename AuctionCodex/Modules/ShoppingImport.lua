-- Preview external lists without creating orders, widening saved rules, or
-- guessing at item variants. Only the player's final Import click writes rules.
local F = AuctionCodex
local U, S = F.Util, F.Shopping

local function trim(value)
    return (value:match("^%s*(.-)%s*$"))
end

local function whole(n)
    return U.finite(n) and n >= 1 and n <= 99999999999 and n == math.floor(n)
end

-- Auctionator text is in gold. Its API has already converted both bounds
-- to copper. nil means unset, false means malformed (never discard a floor).
local function bound(raw, term, field)
    local amount
    if term then
        amount = term[field]
        if (amount == nil or amount == 0) and raw and raw ~= "" and tonumber(raw) ~= 0 then
            return false
        end
    elseif raw and raw ~= "" then
        local gold = raw:gsub(",", ".")
        if not gold:match("^%d*%.?%d+$") then
            return false
        end
        amount = tonumber(gold) * 10000
    end
    if amount == nil or amount == 0 then
        return nil
    end
    if not U.finite(amount) then
        return false
    end
    local copper = math.floor(amount + 0.5)
    if not whole(copper) or math.abs(amount - copper) > 0.00001 then
        return false
    end
    return copper
end

-- Keep empty positions. Auctionator 359 also writes "#" for an unset tier.
local function parseQuery(text, viaAPI)
    local f = {}
    for value in (text .. ";"):gmatch("([^;]*);") do
        if #f >= 14 and trim(value) ~= "" then
            return { problem = "filters" }
        end
        f[#f + 1] = trim(value)
    end
    local quoted = f[1]:match('^"(.*)"$')
    local term = viaAPI and F.Compat.auctionatorTerm(text)
    if viaAPI and (not term or type(term.searchString) ~= "string") then
        return { problem = "invalid" }
    end
    local e = {
        name = term and term.searchString or quoted or f[1],
        exact = term and term.isExact or quoted ~= nil,
    }
    if e.name == "" or e.name:find('[|"%c]') or #e.name > 255 then
        e.problem = "invalid"
    end
    local id = e.name:match("^i:(%d+)$")
    if id then
        e.id, e.idOnly = tonumber(id), true
    end
    for i = 2, 13 do
        local v = f[i]
        if
            i ~= 9
            and i ~= 10
            and v
            and v ~= ""
            and not (i == 12 and v == "#")
            and not (i >= 3 and i <= 8 and tonumber(v) == 0)
        then
            e.problem = "filters"
        end
    end
    if
        term
        and (
            (term.categoryKey or "") ~= ""
            or term.minLevel
            or term.maxLevel
            or term.minItemLevel
            or term.maxItemLevel
            or term.minCraftedLevel
            or term.maxCraftedLevel
            or term.quality
            or term.tier
            or term.expansion
        )
    then
        e.problem = "filters"
    end
    local min, max = bound(f[9], term, "minPrice"), bound(f[10], term, "maxPrice")
    if min == false or max == false or not S.validRange(min, max) then
        e.problem = "range"
    else
        e.min, e.max = min, max
    end
    local qty = term and term.quantity or tonumber(f[14])
    if qty and qty ~= 0 then
        if whole(qty) then
            e.qty = qty
        else
            e.problem = "invalid"
        end
    elseif f[14] and f[14] ~= "" and tonumber(f[14]) ~= 0 then
        e.problem = "invalid"
    end
    return e
end

-- Build the name index once per preview, from names already in memory.
-- Never issue thousands of item-data requests to index the market.
local function indexNames()
    local names, scope = {}, F.Engine.scope()
    local function add(key, name)
        if type(name) ~= "string" or name == "" or not U.parseKey(key) then
            return
        end
        local folded = U.fold(name)
        names[folded] = names[folded] or {}
        names[folded][U.currentKey(key)] = name
    end
    local last = F.Scan.last
    if last and last.scope == scope then
        for key, g in pairs(last.groups or {}) do
            add(key, U.linkName(g.link))
        end
    end
    for key, h in pairs(F.Data.market(F.db, scope).history) do
        if type(h) == "table" then
            add(key, h.name or U.linkName(h.link))
        end
    end
    for key, rule in pairs(F.db.shopping or {}) do
        add(key, rule.name)
    end
    for id, endings in pairs(F.db.gearEndings or {}) do
        for suffix, name in pairs(endings) do
            add("g:" .. id .. ":#" .. suffix, name)
        end
    end
    return names
end

local function choices(e, names, results)
    local wanted, matches = U.fold(e.name), {}
    local function add(key, name)
        if not key or not name then
            return
        end
        local value = U.fold(name)
        if value == wanted or not e.exact and value:find(wanted, 1, true) then
            matches[U.currentKey(key)] = name
        end
    end
    for key, name in pairs(names[wanted] or {}) do
        add(key, name)
    end
    if results then
        for _, row in ipairs(results) do
            local key = U.key(row.kind, row.id, row.name)
            if row.kind == "gear" and whole(row.suffix) then
                key = "g:" .. row.id .. ":#" .. row.suffix
            end
            add(key, row.name)
        end
    else
        local name, link = U.itemInfo(e.name)
        local id = link and tonumber(link:match("item:(%d+)"))
        if id and name then
            add(F.AH.keyFor(id, link), U.linkName(link) or name)
        end
    end
    e.choices = {}
    for key, name in pairs(matches) do
        e.choices[#e.choices + 1] = { key = key, name = name }
    end
    table.sort(e.choices, function(a, b)
        return a.key < b.key
    end)
    local one = e.choices[1]
    if #e.choices == 1 and U.fold(one.name) == wanted then
        e.key, e.label = one.key, one.name
    end
end

local function check(preview, e, seen)
    if e.imported then
        return "imported"
    end
    if e.problem == "invalid" then
        return "skipped", "invalid"
    end
    if e.problem == "range" or not S.validRange(e.min, e.max) then
        return "skipped", "range"
    end
    if e.key and F.Shopping.blocked(e.key) then
        return "skipped", "ignored"
    end
    if e.problem then
        return "draft", e.problem
    end
    if not e.key then
        return "draft", e.choices and #e.choices > 0 and "choose" or "unknown"
    end
    if not e.max and not e.percent then
        return "draft", "price"
    end
    if preview.scope ~= F.Engine.scope() then
        return "draft", "house"
    end
    if S.saved(e.key) or S.entry(e.key) then
        return "conflict", "existing"
    end
    if seen[e.key] then
        local prior = seen[e.key]
        prior.state, prior.reason = "conflict", "duplicate"
        return "conflict", "duplicate"
    end
    seen[e.key] = e
    return "ready"
end

function S.review(preview)
    local seen = {}
    for _, e in ipairs(preview.rows) do
        e.state, e.reason = check(preview, e, seen)
    end
    local counts = { ready = 0, imported = 0, conflict = 0, draft = 0, skipped = preview.extra or 0 }
    for _, e in ipairs(preview.rows) do
        counts[e.state] = counts[e.state] + 1
    end
    preview.counts = counts
    return counts
end

function S.preview(text, listName)
    local p = { rows = {}, scope = F.Engine.scope(), extra = 0 }
    local names, bytes
    local function accept(raw, api)
        if #p.rows >= S.IMPORT_MAX then
            p.extra = p.extra + 1
            return
        end
        local e
        if type(raw) ~= "string" or raw == "" then
            e = { problem = "invalid" }
        elseif not api and raw:lower():find(";%s*id%s*=") then
            e = S.parseEntry(raw)
            if
                not e.id
                or raw:lower():find(";%s*qty%s*=") and not e.qty
                or raw:lower():find(";%s*s%s*=") and not e.suffix
            then
                e.problem = "invalid"
            end
        else
            e = parseQuery(raw, api)
        end
        e.raw = type(raw) == "string" and raw or ""
        if e.id and not whole(e.id) then
            e.problem = "invalid"
        end
        if e.problem ~= "invalid" then
            if e.id then
                e.key, e.label = S.importKey(e)
                if e.suffix and e.key and not U.numbered(e.key) then
                    e.problem = "invalid"
                end
            elseif e.name then
                names = names or indexNames()
                choices(e, names)
            end
        end
        p.rows[#p.rows + 1] = e
    end
    if listName then
        local items = F.Compat.auctionatorList(listName)
        if not items then
            p.error, p.extra = "api", 1
        end
        bytes = #listName
        for i, raw in ipairs(items or {}) do
            bytes = bytes + 1 + (type(raw) == "string" and #raw or 0)
            if bytes > S.IMPORT_CHARS or i > S.IMPORT_MAX then
                p.extra, p.error = #items - i + 1, "limit"
                break
            end
            accept(raw, true)
        end
    elseif type(text) ~= "string" or #text > S.IMPORT_CHARS then
        -- Never accept a cut-off price or quantity at the boundary.
        p.error, p.extra = "limit", 1
    else
        for line in text:gmatch("[^\r\n]+") do
            if line:find("^", 1, true) then
                local first = true
                for piece in (line .. "^"):gmatch("([^%^]*)%^") do
                    if first then
                        first = false
                    else
                        accept(piece)
                    end
                end
            else
                for piece in (line .. ","):gmatch("([^,]*),") do
                    local item = trim(piece)
                    accept(item:match("^i:%d+$") and item or "")
                end
            end
        end
        if p.extra > 0 then
            p.error = "limit"
        end
    end
    S.review(p)
    return p
end

function S.resolveDraft(p, e, done)
    if S.lookup or p.scope ~= F.Engine.scope() then
        return false
    end
    if e.id then
        S.find(tostring(e.id), function()
            e.key, e.label = S.importKey(e)
            S.review(p)
            done()
        end)
    elseif F.AH.isOpen() and F.AH.canBrowse() and e.name and e.name ~= "" then
        S.lookup = {
            text = e.name,
            importChoices = true,
            pages = 1,
            at = F.Engine.clock(),
            done = function(rows)
                if rows and p.scope == F.Engine.scope() then
                    choices(e, indexNames(), rows)
                end
                S.review(p)
                done()
            end,
        }
    else
        return false
    end
    return true
end

function S.applyPreview(p)
    S.review(p)
    for _, e in ipairs(p.rows) do
        if e.state == "ready" then
            e.imported = S.add(e.key, e.max, e.qty, e.label, nil, e.percent, e.min)
        end
    end
    return S.review(p)
end
