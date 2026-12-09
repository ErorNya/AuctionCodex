-- Full scans as they came from the server, for the Auction Codex Sync helper. With the setting on,
-- every auction of a full scan is kept in scan order (which is the order the auctions were created),
-- one line per auction, and the last scans are saved in AuctionCodexRaw. The helper uploads them to
-- the community data repository, where they are archived unchanged and summarised for everyone.
--
-- Line format (decimal numbers, empty when unknown):
--   itemID,count,buyout,minBid,bid,timeLeftBand,own,kind,name
-- buyout is for the whole stack; timeLeftBand is 0 (< 30 min) to 3 (> 12 h); own is 1 for the
-- player's own auction when the server tells; kind is c (commodity), i (item) or g (gear), empty
-- while the game has not loaded the item; name is the full item name, for gear only.
local F = AuctionCodex
local U = F.Util
local R = {}
F.Raw = R

R.FORMAT = "FFR1"
-- Full scans kept for the helper until it uploaded them (each one is several megabytes, and the game
-- writes them only at /reload or logout): 45 minutes of scans every 15 minutes. Eight of them were
-- 62 of a 114 MB saved file, read at every login and written at every logout.
R.KEEP = 3

-- Checksum of a scan ("seal"): the helper and the data repository recompute it and refuse a scan
-- whose lines were changed after the game read them. sync/ffscan.py computes the same numbers.
local P = 2147483647
local byte = string.byte
-- Four bytes a step, one remainder per step: h stays below P (2^31), and 31^4 * 2^31 plus the bytes
-- stays below 2^53, so the double holds every step exactly and the result is the byte-by-byte one.
-- Every line of a full scan (up to 290 000) is hashed while it is read: byte by byte it was a third
-- of the reading time.
function R.hash(text)
    local h, n, k = 0, #text, 1
    while k + 3 <= n do
        local a, b, c, d = byte(text, k, k + 3)
        h = ((((h * 31 + a) * 31 + b) * 31 + c) * 31 + d) % P
        k = k + 4
    end
    while k <= n do
        h = (h * 31 + byte(text, k)) % P
        k = k + 1
    end
    return h
end

function R.chain(seal, text)
    return (seal * 1000003 + R.hash(text) + 1) % P
end

-- a * b % P, exact: the plain product of two numbers below P does not fit a double.
local function mulmod(a, b)
    return ((a * math.floor(b / 65536)) % P * 65536 + a * (b % 65536)) % P
end
local unchain -- 1 / 1000003 modulo P
local function inverse()
    if not unchain then
        local result, base, power = 1, 1000003, P - 2
        while power > 0 do
            if power % 2 == 1 then
                result = mulmod(result, base)
            end
            base, power = mulmod(base, base), math.floor(power / 2)
        end
        unchain = result
    end
    return unchain
end

-- Kept scans of the realm names `from` are renamed to `to` (D.rehome). The seal ends with the
-- scope, so that last step is taken back and made again; a seal that did not match stays wrong.
function R.rehome(from, to)
    local moved = false
    local scans = type(AuctionCodexRaw) == "table" and AuctionCodexRaw.scans
    for _, s in ipairs(type(scans) == "table" and scans or {}) do
        local new = type(s) == "table" and F.Data.renamed(s.scope, from, to)
        if new then
            if s.seal and s.at and s.count then
                local tail = "|" .. s.at .. "|" .. s.count
                local rows = mulmod((s.seal - R.hash(s.scope .. tail) - 1) % P, inverse())
                s.seal = R.chain(rows, new .. tail)
            end
            s.scope, s.realm, moved = new, new:match("^(.*)%-[^%-]+$"), true
        end
    end
    return moved
end

function R.active()
    return F.db and F.db.settings.rawScans or false
end

-- Lines are joined a slice at a time while the scan is read: joining all lines of a large scan
-- (290 000 auctions, 8 MB) at its end made one long frame of its own.
R.SLICE = 5000

-- Appends one line; a full slice of lines becomes one text (j.rawParts).
local function add(j, line)
    local raw = j.raw
    raw[#raw + 1] = line
    j.rawSeal = R.chain(j.rawSeal or 0, line)
    if #raw >= R.SLICE then
        j.rawParts = j.rawParts or {}
        j.rawParts[#j.rawParts + 1] = table.concat(raw, "\n")
        j.rawLines = (j.rawLines or 0) + #raw
        j.raw = {}
    end
end

-- One auction of the scan being read; called for every row, in scan order, before item data loads.
-- `r`: its fields (F.AH.replicateRaw, read once with the row the scan reads), nil when the row could
-- not be read.
local KIND = { commodity = "c", item = "i", gear = "g" }
function R.capture(j, r)
    if not j.raw then
        return
    end
    if not r then
        add(j, "")
        return
    end
    local kind = F.AH.kindOf(r.id)
    local name = ""
    if r.link and kind == "gear" then
        name = (U.linkName(r.link) or ""):gsub("[,\n]", " ")
    end
    local line = r.id
        .. ","
        .. (r.count or "")
        .. ","
        .. (r.buyout or "")
        .. ","
        .. (r.minBid or "")
        .. ","
        .. (r.bid or "")
        .. ","
        .. (r.band or "")
        .. ","
        .. (r.own and "1" or "0")
        .. ","
        .. (KIND[kind] or "")
        .. ","
        .. name
    add(j, line)
end

-- Scans the helper has uploaded (it lists them in the AuctionCodex_Shared addon): "scope@time".
function R.uploaded()
    local data = AuctionCodexShared
    return type(data) == "table" and type(data.uploaded) == "table" and data.uploaded or {}
end

-- The newest Auction Codex release of the player's channel (stable or beta, as chosen in the helper),
-- written by the helper: the addon has no internet of its own. {version, beta, page} when it is
-- newer than this build, else nil.
-- Data.lua is read once, at login: the answer is kept for the table it came from.
local checked, newer
function R.update()
    local data = AuctionCodexShared
    local latest = type(data) == "table" and type(data.latest) == "table" and data.latest or nil
    if latest ~= checked then
        checked, newer = latest, latest and U.versionNewer(latest.version, F.version) and latest or nil
    end
    return newer
end

-- The update in words, coloured; nil when there is none.
function R.updateText()
    local latest = R.update()
    if not latest then
        return nil
    end
    local L = F.Locale.text
    return "|cff40ff40"
        .. string.format(
            L("Auction Codex %s is out (you have %s): update it with the Auction Codex Sync helper."),
            U.brand(latest.version) .. (latest.beta and L(" (beta)") or ""),
            U.brand(F.version)
        )
        .. "|r"
end

-- Once at login: an update is said in the chat, so it is seen without opening any window.
function R.announceUpdate()
    local text = R.updateText()
    if text then
        F.Log.add("info", text, { chat = true })
    end
end

-- The scan is processed: its lines become one saved entry.
function R.finish(j)
    if not j.raw then
        return
    end
    local realm, faction = j.scope:match("^(.*)%-([^%-]+)$")
    -- The slices joined while reading, and the lines after the last of them.
    local parts, count = j.rawParts or {}, (j.rawLines or 0) + #j.raw
    if #j.raw > 0 then
        parts[#parts + 1] = table.concat(j.raw, "\n")
    end
    AuctionCodexRaw = type(AuctionCodexRaw) == "table" and AuctionCodexRaw or {}
    AuctionCodexRaw.format = R.FORMAT
    AuctionCodexRaw.scans = type(AuctionCodexRaw.scans) == "table" and AuctionCodexRaw.scans or {}
    table.insert(AuctionCodexRaw.scans, 1, {
        scope = j.scope,
        realm = realm,
        faction = faction,
        at = j.finishAt,
        count = count,
        addon = F.version,
        seal = R.chain(j.rawSeal or 0, j.scope .. "|" .. j.finishAt .. "|" .. count),
        rows = table.concat(parts, "\n"),
    })
    local sent = R.uploaded()
    for i = #AuctionCodexRaw.scans, 2, -1 do
        local s = AuctionCodexRaw.scans[i]
        if type(s) == "table" and sent[tostring(s.scope) .. "@" .. tostring(s.at)] then
            table.remove(AuctionCodexRaw.scans, i)
        end
    end
    while #AuctionCodexRaw.scans > R.KEEP do
        table.remove(AuctionCodexRaw.scans)
    end
    j.raw, j.rawSeal, j.rawParts, j.rawLines = nil, nil, nil, nil
end

-- True while a house's sales statistics wait to be rebuilt from the kept scans (Scan.planRebuild).
local function rebuildWaits()
    for _, m in pairs(F.db and type(F.db.markets) == "table" and F.db.markets or {}) do
        if not F.Data.statsCurrent(m) then
            return true
        end
    end
    return false
end

-- Scans the helper reports shared are dropped at login, not only after the next full scan: each
-- holds several megabytes, and the Sharing page counted them as still waiting for the helper. Those
-- over R.KEEP (saved by an earlier version) go too, once no rebuild is waiting to read them.
function R.prune()
    local scans = type(AuctionCodexRaw) == "table" and AuctionCodexRaw.scans
    if type(scans) ~= "table" then
        return 0
    end
    local sent, dropped = R.uploaded(), 0
    for i = #scans, 1, -1 do
        local s = scans[i]
        if type(s) == "table" and sent[tostring(s.scope) .. "@" .. tostring(s.at)] then
            table.remove(scans, i)
            dropped = dropped + 1
        end
    end
    while #scans > R.KEEP and not rebuildWaits() do
        table.remove(scans) -- the newest are first
        dropped = dropped + 1
    end
    return dropped
end

-- What the helper reports shared: how many scans, and when the newest of them was taken.
function R.sharedSummary()
    local count, newest = 0, nil
    for ident in pairs(R.uploaded()) do
        count = count + 1
        local at = tonumber(tostring(ident):match("@(%d+)$"))
        if at and (not newest or at > newest) then
            newest = at
        end
    end
    return count, newest
end

function R.saved()
    local scans = type(AuctionCodexRaw) == "table" and AuctionCodexRaw.scans
    return type(scans) == "table" and scans or {}
end

-- Community data written by the helper into the AuctionCodex_Shared addon: { generated, scans =
-- { "FF1|..." }, status = { [scope] = { checked_at, published_at, uploaders, reason } } }, merged like scans
-- shared in game. Returns the number of scans merged. R.community keeps, per auction house, how many
-- scans came, how many were merged and how many were the player's own, with the data repository's
-- status, so the Share tab can tell "downloaded" from "published" and say why there is no price.
-- At login it runs a slice a frame (R.startImport): all at once it froze the game for three seconds
-- at every login and /reload, nearly all of it reading the scans' text.
-- `over()`: the frame's time is spent; `rest()`: go on next frame. Without them it runs through.
local function import(over, rest)
    local data = AuctionCodexShared
    if type(data) ~= "table" or type(data.scans) ~= "table" or not F.db or not F.db.settings.shareReceive then
        return 0
    end
    -- The player's own scans come back among them once uploaded: they are no community price, but
    -- they fill the player's own history where it has no such day (the merge keeps the prices it
    -- has). The helper's list tells them apart; the merge alone knows only the last scan read here.
    local sent = R.uploaded()
    local merged = 0
    local scopes = {}
    local function house(scope)
        scopes[scope] = scopes[scope] or { scans = 0, merged = 0, own = 0, newest = 0 }
        return scopes[scope]
    end
    local series = {} -- scope -> { { at, units = { key = n } } }, for the community's sales
    local function merge(snap, from, how)
        local ctx, why = F.Share.mergeBegin(snap, from, how)
        if not ctx then
            return nil, why
        end
        R.merging = ctx -- a logout here forgets this scan again (R.stopImport)
        while not F.Share.mergeSome(ctx, over) do
            rest()
        end
        R.merging = nil
        return F.Share.mergeEnd(ctx)
    end
    for _, text in ipairs(data.scans) do
        local reading = F.Share.decodeBegin(text)
        if reading then
            while not F.Share.decodeSome(reading, over) do
                rest()
            end
        end
        local snap = reading and reading.snap
        local info = snap and house(tostring(snap.scope))
        if info then
            info.scans = info.scans + 1
            info.newest = math.max(info.newest, tonumber(snap.at) or 0)
            local units = {}
            for _, it in ipairs(snap.items or {}) do
                if it.key and U.finite(it.n) then
                    units[it.key] = it.n
                end
            end
            local list = series[tostring(snap.scope)] or {}
            series[tostring(snap.scope)] = list
            list[#list + 1] = { at = tonumber(snap.at) or 0, units = units }
        end
        if snap and sent[tostring(snap.scope) .. "@" .. tostring(snap.at)] then
            info.own = info.own + 1
            -- The player's own scan: merged as the player's prices when the history does not hold
            -- it (after Reset all data, on another computer), skipped when it does (Share.hold).
            -- Never a community price.
            if merge(snap, "own", "own") then
                info.restored = (info.restored or 0) + 1
            end
        elseif snap then
            local ok, why = merge(snap, "community", "community")
            if ok then
                merged = merged + 1
                info.merged = info.merged + 1
            end
            -- T31: a scan of the house that Sync brought counts as fresh data, as a full scan
            -- does, once it is in the history: merged now, or at an earlier login ("duplicate").
            -- A scan refused (too old, another realm, damaged) or a Sync run that brought no new
            -- scan moves nothing.
            if ok or why == "duplicate" then
                local market = F.Data.market(F.db, snap.scope)
                market.syncScanAt = math.max(market.syncScanAt or 0, snap.at)
            end
        end
    end
    if type(data.status) == "table" then
        for scope, status in pairs(data.status) do
            if type(status) == "table" then
                local info = house(tostring(scope))
                info.publishedAt = tonumber(status.published_at)
                info.checkedAt = tonumber(status.checked_at)
                -- Players whose scans of the house were published: a reason to share one's own.
                info.sharers = tonumber(status.uploaders)
                info.reason = type(status.reason) == "string" and status.reason or nil
            end
        end
    end
    for scope, list in pairs(series) do
        -- Only houses the player already has: the data holds other realms too.
        local market = F.db.markets[scope]
        if type(market) == "table" and type(market.history) == "table" then
            R.communitySales(market.history, list)
        end
    end
    -- Blizzard's data (AuctionCodex_Official) brings a day of sales already counted, in place of
    -- the figure the scans above would give.
    for scope, text in pairs(type(data.sales) == "table" and data.sales or {}) do
        local market = F.db.markets[scope]
        if type(market) == "table" and type(market.history) == "table" and type(text) == "string" then
            R.officialSales(market.history, text, over, rest)
        end
    end
    R.community = { generated = data.generated, scans = #data.scans, merged = merged, scopes = scopes }
    return merged
end

function R.importCommunity()
    return import()
end

R.BUDGET = 4 -- milliseconds of a frame the import takes
R.RECORDS = 400 -- records a frame without the profiler

function R.startImport()
    local count, start, ms = 0, nil, 0
    local function over()
        count = count + 1
        if debugprofilestop then
            return count % 16 == 0 and debugprofilestop() - start >= ms
        end
        return count >= R.RECORDS
    end
    local job = coroutine.create(function()
        import(over, coroutine.yield)
    end)
    R.job = {
        resume = function()
            count, start, ms = 0, debugprofilestop and debugprofilestop(), F.Engine.workSlice(R.BUDGET, 3)
            local ok, err = coroutine.resume(job)
            if not ok or coroutine.status(job) == "dead" then
                R.job, R.merging = nil, nil
                F.Engine.changed()
            end
            if not ok then
                error(err, 0)
            end
        end,
    }
end

-- Every frame while the import runs.
function R.step()
    if R.job then
        R.job.resume()
    end
end

-- Logout in the middle: the scan half merged is not held as merged, so the next login takes it.
function R.stopImport()
    local ctx = R.merging
    if ctx and F.db and F.db.sharedSeen then
        F.db.sharedSeen[ctx.snap.scope .. "@" .. ctx.snap.at] = nil
    end
    R.job, R.merging = nil, nil
end

-- The community's sales of each item (h.community = { s, h }): units listed fewer in a scan than in
-- the one before, when the two are at most R.PAIR_GAP apart, summed with the hours between them.
-- Many players' scans of one house watch it every few minutes, where one player's own scans see it
-- only while that player stands at the auction house. Rebuilt from the scans Sync brought each time.
R.PAIR_GAP = 2 * 3600
function R.communitySales(history, list)
    table.sort(list, function(a, b)
        return a.at < b.at
    end)
    local sold, hours = {}, {}
    for i = 2, #list do
        local a, b = list[i - 1], list[i]
        local dt = b.at - a.at
        if dt >= 120 and dt <= R.PAIR_GAP then
            for key, n in pairs(a.units) do
                local after = b.units[key] or 0
                sold[key] = (sold[key] or 0) + math.max(0, n - after)
                hours[key] = (hours[key] or 0) + dt / 3600
            end
        end
    end
    for key, entry in pairs(history) do
        -- Rebuilt, not added to: an item no pair of these scans watched loses an older import's
        -- figure. Only items seen selling are kept: the saved file has a limit (Data.fitSave).
        if type(entry) == "table" then
            local h, s = hours[key], sold[key] or 0
            entry.community = h and s > 0 and { s = s, h = math.floor(h * 10 + 0.5) / 10 } or nil
        end
    end
end

-- Sales counted outside the game from Blizzard's hourly snapshots: "key,units gone,tenths of an
-- hour watched;..." in base 36, the keys escaped as in a shared scan. Items not listed there were
-- not seen selling.
function R.officialSales(history, text, over, rest)
    local sales = {}
    for record in text:gmatch("[^;]+") do
        local key, sold, tenths = record:match("^([^,]+),(%w+),(%w+)$")
        sold, tenths = sold and tonumber(sold, 36), tenths and tonumber(tenths, 36)
        if U.finite(sold) and U.finite(tenths) and sold > 0 and tenths > 0 then
            key = key:gsub("%%(%x%x)", function(h)
                return string.char(tonumber(h, 16))
            end)
            sales[key] = { s = sold, h = tenths / 10 }
        end
        if over and over() then
            rest()
        end
    end
    for key, entry in pairs(history) do
        if type(entry) == "table" then
            entry.community = sales[key]
        end
    end
end

-- When Blizzard's data of a house is in the shared data: its time, or nil.
function R.official(scope)
    local data = AuctionCodexShared
    local at = type(data) == "table" and type(data.official) == "table" and data.official[scope]
    return U.finite(at) and at or nil
end

-- Reading the raw scans back (T32: the derived sales statistics are rebuilt from them) -----------
-- The raw scans of one auction house, oldest first: a scan saved twice (same time) once, scans of
-- other houses never, entries without rows or time left out.
function R.scansFor(scope)
    local out, seen = {}, {}
    for _, s in ipairs(R.saved()) do
        if
            type(s) == "table"
            and s.scope == scope
            and U.finite(s.at)
            and type(s.rows) == "string"
            and not seen[s.at]
        then
            seen[s.at] = true
            out[#out + 1] = s
        end
    end
    table.sort(out, function(a, b)
        return a.at < b.at
    end)
    return out
end

-- One raw line as { id, count, buyout, band, own, kind, name }; nil for a row the game could not
-- read (an empty line). kind is nil while the item was not loaded (its rows say nothing then).
function R.parse(line)
    local id, count, buyout, band, own, kind, name =
        line:match("^(%d+),(%d*),(%d*),[^,]*,[^,]*,(%d*),(%d?),(%a?),(.*)$")
    id = tonumber(id)
    if not id then
        return nil
    end
    local kinds = { c = "commodity", i = "item", g = "gear" }
    return {
        id = id,
        count = tonumber(count) or 0,
        buyout = tonumber(buyout) or 0,
        band = tonumber(band),
        own = own == "1",
        kind = kinds[kind],
        name = name ~= "" and name or nil,
    }
end

-- Calls fn(unit, count) for every lot of item `id` in a raw scan's text that is the market's: with a
-- buyout, not the player's own. `name` (optional, lower case): only gear of that name.
local function eachLot(text, id, name, fn)
    local prefix = tostring(id) .. ","
    local function take(start)
        local stop = text:find("\n", start, true)
        local r = R.parse(text:sub(start, (stop or #text + 1) - 1))
        if
            r
            and r.id == id
            and not r.own
            and r.count > 0
            and r.buyout > 0
            and (not name or not r.name or string.lower(r.name) == name)
        then
            fn(math.floor(r.buyout / r.count + 0.5), r.count)
        end
    end
    if text:sub(1, #prefix) == prefix then
        take(1)
    end
    local pos = 1
    while true do
        local at = text:find("\n" .. prefix, pos, true)
        if not at then
            break
        end
        take(at + 1)
        pos = at + 1
    end
end

-- T07: the cheapest unit price of item `id` in each raw full scan of `scope`, oldest first:
-- { { at, unit, n = units listed }, ... }.
function R.pricePoints(scope, id, name)
    local out = {}
    for _, scan in ipairs(R.scansFor(scope)) do
        local best, units = nil, 0
        eachLot(scan.rows, id, name, function(unit, count)
            best = best and math.min(best, unit) or unit
            units = units + count
        end)
        if best then
            out[#out + 1] = { at = scan.at, unit = best, n = units }
        end
    end
    return out
end

-- The lots of one item in the newest kept full scan of the house: { { unit, qty } }, and the time
-- of that scan.
function R.lots(scope, id, name)
    local newest
    for _, scan in ipairs(R.scansFor(scope)) do
        if not newest or scan.at > newest.at then
            newest = scan
        end
    end
    if not newest then
        return {}, nil
    end
    local out = {}
    eachLot(newest.rows, id, name, function(unit, count)
        out[#out + 1] = { unit = unit, qty = count }
    end)
    return out, newest.at
end

-- A reader over the lines of a raw scan: R.readLines(reader, done, fn) calls fn(line) for each
-- line until done() says the frame's budget is spent; true once every line was read.
function R.reader(scan)
    return { text = scan.rows, pos = 1, lines = 0 }
end

function R.readLines(reader, done, fn)
    local text = reader.text
    local n = #text
    while reader.pos <= n do
        local stop = text:find("\n", reader.pos, true)
        local line = text:sub(reader.pos, (stop or n + 1) - 1)
        reader.pos = (stop or n) + 1
        reader.lines = reader.lines + 1
        fn(line)
        if done() then
            return reader.pos > n
        end
    end
    return true
end
