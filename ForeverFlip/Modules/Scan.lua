-- Full scan: ReplicateItems returns every auction of the house (often 200 000 and more) once
-- per 15 minutes. The rows are read in small steps per frame, grouped per item key, and every
-- item is evaluated for a vendor deal and a resale from the scan data. Found deals are then
-- verified one by one with an exact search (F.Deals).
local F = ForeverFlip
local U = F.Util
local M = F.Market
local S = {}
F.Scan = S

-- The server allows one full scan per 15 minutes, counted from each call, answered or not: a call
-- sooner is not answered and starts the 15 minutes again. In game, retries a minute after an
-- unanswered call kept the scan away (04:08, 04:14, 04:23 unanswered, 04:38 read), and a call
-- exactly 15:00 after the last one was not answered while 15:02 was. Hence 15 minutes and 20 seconds.
S.COOLDOWN = F.Compat.REPLICATE_COOLDOWN
S.ROWS = 40 -- cheapest auctions kept per item
S.RECOVER = 30 -- seconds without any item's data arriving before the rows still waiting are given up
S.RECOVER_MAX = 300 -- the longest the deferred rows are waited for, however slowly the data arrives
-- A few rows left (S.RECOVER_FEW or fewer) are given up after S.RECOVER_FEW_IDLE seconds without
-- news: on Retail every full scan ended with about 30 rows whose item data never came, and the
-- progress stood at 271810 / 271839 for the whole S.RECOVER. Such rows count as unread.
S.RECOVER_FEW = 100
S.RECOVER_FEW_IDLE = 5
S.PREFETCH = 400 -- item ids queued for loading per frame while the answer of a full scan is awaited
-- Milliseconds a frame for reading the full scan's list: 6 read 200 000 auctions in about a
-- minute at 60 frames a second; 12 halves that, the frame rate dropping only while the list is read.
-- While the player clicks or a price check is waited for, READ_SOFT_MS (a purchase: 2).
S.READ_MS = 12
S.READ_SOFT_MS = 6
S.MISSING_AGE = 900 -- seconds a failed item data load is believed (the item does not exist)
S.DAYS = 14 -- daily records kept per item (price, cheapest, units listed and sold)
-- Seconds to wait for the server's answer to a full scan. Since WoW Forever launched the answer
-- can take minutes (ForeverForge waits 2, auxForever 0.8.2 waits 10), and it grows when the server
-- is busy: in game 2, then 4, then over 5 minutes in a row, and the scan given up at 5 minutes was
-- followed by seven hours of calls left unanswered. 10 minutes, then the next try once the window
-- counted from that call passed (S.cooldown), never sooner.
S.ANSWER_WAIT = 600
-- After each call left unanswered in a row the next waits 5 more minutes (up to 30 in all), so a
-- slow or busy server is not called again while its own wait runs; an answer resets it.
S.MISS_STEP = 300
S.MISS_MAX = 1800
-- Only complete lists are read. A list still growing at the end of the wait gets more time, up to
-- S.GROW_WAIT from the call; a part left at the end is not used at all (scan_partial): its missing
-- lots read as bought, and its items as gone from the house.
S.GROW_WAIT = 900

local function clock()
    return F.Engine.clock()
end

-- Time budget for one frame: milliseconds with the profiler, else a fixed amount of work.
-- `every`: the clock is read after that many steps (10 by default: a row is cheap). The end of a
-- scan reads it after each item, whose sales comparison and evaluation can take far longer than a
-- row: ten such items made one long frame. `soft`: the cap while the player clicks (E.workSlice).
local function budget(ms, fallback, every, soft)
    ms = F.Engine.workSlice(ms, soft)
    every = every or 10
    local start = debugprofilestop and debugprofilestop()
    local n = 0
    return function()
        n = n + 1
        if start then
            return n % every == 0 and debugprofilestop() - start >= ms
        end
        return n >= fallback
    end
end

function S.window()
    local misses = math.max(0, tonumber(F.db.scanMisses) or 0)
    return math.min(S.MISS_MAX, S.COOLDOWN + misses * S.MISS_STEP)
end

function S.cooldown()
    return math.max(0, S.window() - (clock() - (F.db.lastScan or 0)))
end

function S.busy()
    return S.job ~= nil
end

-- Does the scan hold back searches and posts? While it waits for the server's answer: letting the
-- sniper go on during the wait was tried, and in game the answer then did not come at all
-- (auxForever holds its sniper back for the same reason). Reading the answer is local work.
function S.blocking()
    return S.job ~= nil and S.job.state == "waiting"
end

-- The scan log: the last 20 requests and how each ended (shown by /ff diag).
function S.log(outcome, count)
    local p = F.db.scanPending
    F.db.scanLog = type(F.db.scanLog) == "table" and F.db.scanLog or {}
    table.insert(F.db.scanLog, 1, {
        at = p and p.at or clock(),
        ended = clock(),
        outcome = outcome,
        count = count or F.AH.replicateCount(),
        other = p and p.other or nil,
    })
    while #F.db.scanLog > 20 do
        table.remove(F.db.scanLog)
    end
end

-- The request is over (read, given up or thrown away): nothing to wait for after a reopen.
local function settle(outcome, count)
    if F.db.scanPending then
        S.log(outcome, count)
    end
    F.db.scanPending = nil
    -- Calls left unanswered in a row lengthen the wait before the next (S.window).
    if outcome == "no answer" then
        F.db.scanMisses = (tonumber(F.db.scanMisses) or 0) + 1
    elseif outcome == "read" or outcome == "empty list" then
        F.db.scanMisses = nil
    end
end

local function remember(j)
    F.db.scanPending = {
        at = j.at,
        scope = j.scope,
        base = j.base,
        baseMark = j.baseMark,
        other = j.other,
        queued = j.queued,
    }
end

local function startBlocker()
    if S.rebuild then
        return "rebuilding"
    end
    if S.job then
        return "busy"
    end
    if not F.AH.isOpen() then
        return "closed"
    end
    -- A client without the full scan API (C_AuctionHouse.ReplicateItems) says so instead of failing.
    if not F.Compat.caps.fullScan then
        return "unavailable"
    end
    if S.cooldown() > 0 then
        return "cooldown"
    end
    if F.Trade.busy() or F.Trade.postingNow() or F.Deals.searching() or F.Deals.preFlight() or F.Sniper.inFlight() then
        return "busy"
    end
end

-- Would S.start send now? The same checks without sending anything and without spending the
-- stuck-throttle allowance (AH.available only watches), so the Full scan button can be greyed out
-- while a press would only fail (cooldown, a purchase or search in flight, server busy). The
-- click still runs S.start, which checks again.
function S.canStart()
    local blocker = startBlocker()
    if blocker then
        return false, blocker
    end
    if F.AH.available and not F.AH.available() then
        return false, "throttled"
    end
    return true
end

-- Whether only background work stands between a click and the full scan: a check or a round of the
-- sniper, or an automatic check. With the sniper on, something of it is nearly always in flight.
function S.behindBackground()
    local ok, why = S.canStart()
    if ok or why ~= "busy" and why ~= "throttled" or S.job or F.Trade.busy() or F.Trade.postingNow() then
        return false
    end
    local search = F.Deals.search
    if search then
        return search.source == "sniper" or search.source == "auto"
    end
    if F.Deals.pre then
        return F.Deals.pre.quick == true
    end
    return F.Sniper.inFlight() or why == "throttled" and F.db.settings.sniper and true or false
end

S.WANT = 20 -- seconds a clicked full scan waits for the background work in flight

-- The Full scan button: sent at once, or as soon as the background work in flight ends. Meanwhile
-- nothing new of it starts (Deals.holding).
function S.request()
    if S.wanted then
        return false, "scan_queued"
    end
    local ok, why = S.start()
    if ok or (why ~= "busy" and why ~= "throttled") or not S.behindBackground() then
        return ok, why
    end
    S.wanted = clock() + S.WANT
    F.Log.trace("scan.queue", "%s", why)
    F.Engine.changed()
    return false, "scan_queued"
end

local function sendWanted()
    if not F.AH.isOpen() or S.job or S.cooldown() > 0 then
        S.wanted = nil
    elseif clock() > S.wanted then
        S.wanted = nil
        F.Engine.notify("busy") -- the click is not dropped without a word
    elseif S.canStart() then
        local queued = math.max(0, clock() - (S.wanted - S.WANT))
        S.wanted = nil
        local ok, why = S.start(queued)
        if not ok then
            F.Engine.notify(why)
        end
    else
        return
    end
    F.Engine.changed()
end

function S.start(queued)
    local blocker = startBlocker()
    if blocker then
        return false, blocker
    end
    -- Not a peek: a throttle stuck on "not ready" is released after a few seconds (AH.ready).
    if not F.AH.ready() then
        return false, "throttled"
    end
    -- The job exists before the request: the answer event may come during the call itself.
    local base = F.AH.replicateCount()
    S.job = {
        state = "waiting",
        at = clock(),
        queued = queued or 0,
        scope = F.Engine.scope(),
        base = base,
        baseMark = F.AH.replicateMark(base),
        last = -1,
    }
    local before, pending = F.db.lastScan, F.db.scanPending
    F.db.lastScan = clock()
    S.refused = nil
    S.job.requests = F.AH.requestCount()
    remember(S.job)
    F.Log.trace("scan.request", "queued %d s", S.job.queued)
    local ok = pcall(F.AH.replicate)
    if not ok then
        F.db.lastScan = before -- nothing reached the server
        F.db.scanPending = pending
        S.job = nil
        return false, "error"
    end
    F.Engine.changed()
    return true
end

-- The auction house opened again (also after /reload): a request sent before, not answered or not
-- read yet, is waited for again. An answer that came meanwhile is in the client's list.
function S.resume(scope)
    local p = F.db.scanPending
    if S.job or type(p) ~= "table" then
        return false
    end
    local age = clock() - (p.at or 0)
    if p.scope ~= scope or age > S.ANSWER_WAIT + (p.answered and 600 or 0) or age < 0 then
        if p.scope ~= scope then
            -- Its answer can still come while this house is open: that list is not this house's.
            S.foreign = { scope = p.scope, at = p.at }
        end
        settle(p.answered and "closed while reading" or "closed while waiting")
        return false
    end
    S.job = {
        state = "waiting",
        at = p.at,
        queued = tonumber(p.queued) or 0,
        readAt = tonumber(p.readAt),
        -- An answer that already arrived is in the client: its wait counts from the reopening.
        -- Counted from the call, such a request (kept 10 minutes longer above) was given up on the
        -- first frame.
        waitFrom = p.answered and clock() or nil,
        scope = scope,
        base = p.base,
        -- An answer that already arrived is read at once (any list differs from this mark).
        baseMark = p.answered and "resumed" or p.baseMark,
        last = -1,
        other = p.other,
        resumed = true,
    }
    F.Engine.notify("scan_resumed")
    return true
end

-- WoW Forever does not always send REPLICATE_ITEM_LIST_UPDATE (seen in game): the scan is
-- also taken once the number of replicated auctions changed and stopped growing for a second.
-- The server sends the list in parts (1024, 2048, 24576 ... auctions), with pauses between them
-- that can last seconds: reading after one quiet second read a part (in game: 1024 of 300 000).
-- The answer is taken once the list differs from the one before the request and has not changed
-- for S.SETTLE seconds; a list far smaller than the house's last full scan waits longer (S.SHORT
-- quiet seconds, or the end of the wait).
S.SETTLE = 5
S.SHORT = 60
-- An answer of 0 auctions is taken as a refusal only after it stays empty this long (S.onReplicate).
S.EMPTY_WAIT = 60

-- The size of a complete list of this house: the largest complete scan of the last day (saved as
-- `peak`), else the last scan of the last day. Measuring against the last scan alone let partial
-- answers pass once one had been taken (in game: 28 672, 30 720, 73 728 of about 250 000 auctions,
-- read one after the other). An older scan is no measure: a house that shrank to under half of it
-- meanwhile would have every later list rejected as a part, and none read again.
S.PEAK_AGE = 86400
-- The largest complete list of the last day, or nil.
function S.freshPeak(market)
    local peak = market.peak
    if type(peak) == "table" and U.finite(peak.total) and clock() - (peak.at or 0) <= S.PEAK_AGE then
        return peak.total
    end
end
-- A whole number of the server's 1024-auction parts: the answer is certainly not complete.
function S.isPart(n)
    -- The 1024-row paging pattern is a Forever server behaviour. Retail can return a
    -- complete list whose size happens to be divisible by 1024, so never reject it from
    -- that coincidence. Retail completeness is reported by its own API/event state.
    if F.AH.isRetail and F.AH.isRetail() then
        return false
    end
    return U.finite(n) and n > 0 and n % S.PART == 0
end
function S.reference(scope)
    local market = F.Data.market(F.db, scope)
    local best = S.freshPeak(market) or 0
    local last = S.last and S.last.scope == scope and S.last or market.last
    local total = type(last) == "table" and not last.partial and last.total or nil
    if U.finite(total) and total > best and clock() - (last.at or 0) <= S.PEAK_AGE then
        best = total
    end
    return best
end

-- A part of the answer: a list far smaller than a complete one of this house, or one whose size is
-- a whole number of the server's 1024-auction parts. In game every part read so far was such a
-- multiple (36 864, 54 272, 64 512, 88 064, 122 880, 185 344) while complete lists were not
-- (188 401); a complete list lands on a multiple once in 1024 scans and then is not read at all (the
-- next scan is).
-- A house changes little between two scans 15 minutes apart: a list under 75% of the last complete
-- scan of the last 3 hours is a part (in game 185 980 of 283 783 stopped for a minute and was read
-- as a smaller house). With no complete scan that recent (after a break the house may have changed
-- more), a list under half of the largest of the day is.
S.PART = 1024
S.SHORT_SHARE = 0.75
S.RECENT = 3 * 3600
S.STALE_SHARE = 0.5
function S.isShort(scope, n)
    if not U.finite(n) or n <= 0 then
        return false
    end
    if S.isPart(n) then
        return true
    end
    local market = F.Data.market(F.db, scope)
    local last = S.last and S.last.scope == scope and S.last or market.last
    if
        type(last) == "table"
        and not last.partial
        and U.finite(last.total)
        and last.total > 0
        and clock() - (last.at or 0) <= S.RECENT
    then
        return n < last.total * S.SHORT_SHARE
    end
    local ref = S.reference(scope)
    return ref > 0 and n < ref * S.STALE_SHARE
end

local function polled(j, now)
    if now - (j.polled or 0) < 1 then
        return false
    end
    j.polled = now
    local n = F.AH.replicateCount()
    local mark = F.AH.replicateMark(n)
    if mark ~= j.lastMark then
        j.quietSince = now
    end
    j.last, j.lastMark = n, mark
    if n <= 0 or mark == j.baseMark then
        return false
    end
    -- Only a list other than the one before the call counts as seen: the last scan's list, still
    -- in the client, made every unanswered call look like a list that kept changing (no miss
    -- counted, so the wait before the next call never grew).
    j.seen = math.max(j.seen or 0, n)
    local quiet = now - (j.quietSince or now)
    if quiet < S.SETTLE then
        return false
    end
    -- A part is never read, however long it stays the same: the rest is waited for (S.step ends
    -- the wait and drops it). A house that really shrinks does so a little between two scans.
    return not S.isShort(j.scope, n)
end

local function beginReading(j, total)
    j.readAt = j.readAt or clock()
    if F.db.scanPending then
        F.db.scanPending.answered = true
        F.db.scanPending.readAt = j.readAt
    end
    j.state, j.total, j.index = "reading", total, 0
    F.Log.trace("scan.read", "%d auctions after %d s", total, j.readAt - (j.at or j.readAt))
    j.groups, j.order, j.deferred, j.materials = {}, {}, {}, 0
    j.row, j.keys, j.ownerTags, j.links = {}, {}, {}, {}
    j.prefetchSeen, j.prefetchKey = nil, nil
    j.read, j.skipped, j.own = 0, 0, 0
    -- Units of the player's own lots per item key; items with a row waiting for item data (ingest).
    j.ownUnits, j.held = {}, {}
    F.AH.refreshPlayer()
    -- Every caller holds a part back (S.isShort): what is read here is the whole list.
    j.lots = F.AH.canTrackLots()
    j.raw = F.Raw.active() and {} or nil
end

-- Automatic full scan: as soon as the 15-minute cooldown ends while the auction house is open
-- and nothing else talks to it. Regular scans are what measures sales for resale. The throttle is
-- only watched here (AH.available): S.start spends the one allowance of a throttle stuck on "not
-- ready" (AH.ready), and spending it here first left S.start "throttled" every time.
function S.auto()
    if
        F.db.settings.autoScan
        and not S.job
        and not S.rebuild
        and F.AH.isOpen()
        and S.cooldown() <= 0
        and not F.Trade.busy()
        and not F.Trade.postingNow()
        and not F.Deals.holding()
        and not F.Deals.pending()
        and not F.Deals.searching()
        and not (F.Sniper and F.Sniper.query)
        and F.AH.available()
    then
        S.start()
    end
end

-- The auction house closed: the scan stops, but its request stays remembered (S.resume). A list
-- already read is finished all the same: that is local work, and its request is settled already
-- (beginFinish), so nothing would read it again.
function S.stop()
    if S.wanted then
        S.wanted = nil
        F.Engine.notify("scan_cancelled")
    end
    local j = S.job
    if not j or j.state == "finishing" then
        return
    end
    F.Engine.notify(j.state == "waiting" and "scan_paused" or "scan_paused_reading")
    S.job = nil
end

-- AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED right after our own request: the server threw the request
-- away, so nothing will answer it. The next try is allowed in 10 seconds.
function S.onDropped()
    local j = S.job
    if j and j.state == "waiting" and not j.other and clock() - (j.at or 0) <= 3 then
        -- The event has no request id. Keep the operation evidence for diagnostics
        -- and allow a retry without treating a foreign drop as a confirmed answer.
        S.ambiguous = { at = clock(), scope = j.scope, token = j.at }
        -- Keep the wait alive until an owned response or the normal timeout. A
        -- foreign request can have caused this event.
        F.Engine.notify("scan_ambiguous")
    end
end

-- AUCTION_HOUSE_SHOW_ERROR: "internal auction error" within S.REFUSE_WAIT seconds of our request,
-- with nothing else sent since, is the server refusing the scan: waiting ten minutes for it would
-- only hold everything else back. The error names no request, so anything less certain is left to
-- the normal wait. The server's 15 minutes still count from the call. A list that comes all the same
-- is read (S.onReplicate).
S.REFUSE_WAIT = 10
function S.onError(code)
    local j = S.job
    local codes = Enum and Enum.AuctionHouseError
    if not (j and codes and codes.DatabaseError and code == codes.DatabaseError) then
        return
    end
    if j.state ~= "waiting" or j.other or j.resumed or (j.seen or 0) > 0 then
        return
    end
    if clock() - (j.at or 0) > S.REFUSE_WAIT or j.requests ~= F.AH.requestCount() then
        return
    end
    S.job = nil
    S.refused = clock()
    settle("refused by the server", 0)
    F.Engine.notify("scan_refused")
end

-- Another addon called ReplicateItems (Core: E.hookReplicate). The answer comes later, and the
-- event may never come: the scan waits for the number of auctions to change and settle.
function S.onOtherScan()
    if not F.AH.isOpen() then
        return
    end
    -- Each call starts the server's 15 minutes again, also one made while a scan of ours runs: our
    -- next call waits for the window counted from this one.
    local previous = F.db.lastScan or 0
    F.db.lastScan = math.max(previous, clock())
    -- A call inside the window counted from the call before is not answered: no wait for it, which
    -- would hold searches back for 10 minutes. An answer that comes all the same is read (S.onReplicate).
    if S.job or clock() - previous < S.COOLDOWN then
        return
    end
    S.job = {
        state = "waiting",
        at = clock(),
        scope = F.Engine.scope(),
        base = F.AH.replicateCount(),
        baseMark = F.AH.replicateMark(base),
        last = -1,
        other = true,
    }
    remember(S.job)
    F.Engine.notify("scan_other")
end

function S.onReplicate()
    local j = S.job
    local total = F.AH.replicateCount()
    if not j then
        -- Another addon (Auctionator, TSM, ...) asked for a full scan: use it too. The
        -- server allows one per 15 minutes for the account, so ours waits for the next window.
        -- A late event for the scan just read (it was taken by polling) is not a new scan.
        local last = S.last
        if last and last.total == total and clock() - (S.finishedAt or 0) < 300 then
            return
        end
        -- A late answer to a request made at another house (S.resume): the account's window
        -- counted from that call lets no other answer come before its end.
        local foreign = S.foreign
        if foreign and foreign.scope ~= F.Engine.scope() and clock() - (foreign.at or 0) <= S.GROW_WAIT then
            return
        end
        if F.AH.isOpen() and U.finite(total) and total > 0 then
            F.db.lastScan = clock()
            if S.isShort(F.Engine.scope(), total) then
                -- A part of another addon's scan: the rest is waited for like our own.
                S.job = {
                    state = "waiting",
                    at = clock(),
                    scope = F.Engine.scope(),
                    baseMark = -1,
                    last = total,
                    seen = total,
                    other = true,
                }
                remember(S.job)
            else
                S.job = { state = "waiting", at = clock(), scope = F.Engine.scope() }
                beginReading(S.job, total)
            end
            -- The late list of a scan the server seemed to refuse is our own.
            if not (S.refused and clock() - S.refused <= S.GROW_WAIT) then
                F.Engine.notify("scan_other")
            end
        end
        return
    end
    if j.state ~= "waiting" then
        return
    end
    if U.finite(total) and total > 0 and S.isShort(j.scope, total) then
        -- The event also comes for a part of the answer: the polling waits for the rest.
        return
    end
    if not U.finite(total) or total <= 0 then
        -- In game the server first clears the list (an event with 0 auctions) and sends the
        -- auctions 10-15 seconds later: giving up here reported "empty list" and then read the real
        -- answer as another addon's scan. The wait goes on; S.step gives up after S.EMPTY_WAIT.
        j.emptyAt = j.emptyAt or clock()
        return
    end
    beginReading(j, total)
end

-- Row i of the list (F.AH.replicateRow); nil when it cannot be read.
local function readRow(i, reuse, links)
    local ok, r = pcall(F.AH.replicateRow, i, reuse, links)
    return ok and r or nil
end

-- Rows waiting for item data are kept per item, in scan order (j.waitBy[id], j.waitIds): an
-- item's rows are read again only once its data has arrived, and only from the first row still
-- waiting. Reading every waiting row again on each pass cost a full pass over the API for
-- 210 000 rows of 150 items (most rows are commodities), took 30 seconds or more a pass in a busy
-- city and reached the end of the wait with most of the list unread.
local function defer(j, i, id)
    j.deferred[#j.deferred + 1] = i
    if not id then
        return
    end
    j.waitBy = j.waitBy or {}
    j.waitIds = j.waitIds or {}
    local list = j.waitBy[id]
    if not list then
        list = { pos = 1 }
        j.waitBy[id] = list
        j.waitIds[#j.waitIds + 1] = id
    end
    list[#list + 1] = i
    j.waitLeft = (j.waitLeft or 0) + 1
end

-- Items whose data the game failed to load (ITEM_DATA_LOAD_RESULT with success false, S.itemFailed)
-- and that C_Item.DoesItemExistByID does not know either: auctions of items the server no longer
-- has. Their rows never become readable, and waiting for them held the end of every scan back by
-- S.RECOVER seconds. Such rows are given up at once and their items count as unread (never sold).
-- Neither sign alone is trusted: a load may fail once, and DoesItemExistByID says false for an
-- item that is merely not cached yet. A successful load later clears the mark (S.itemLoaded).
S.missing = {}
function S.itemFailed(id)
    if type(id) == "number" then
        S.missing[id] = clock()
    end
end
local function missingItem(id)
    local at = id and S.missing[id]
    if not at then
        return false
    end
    if clock() - at > S.MISSING_AGE then
        S.missing[id] = nil
        return false
    end
    return not F.Compat.itemExists(id)
end
-- A row of an item the server does not have: counted as skipped, its item as unread.
local function giveUp(j, id, rows)
    j.skipped = j.skipped + rows
    j.missing = j.missing or {}
    j.missing[id] = true
end

-- While the answer of a full scan is awaited (2 to 10 minutes), the data of the items this house
-- listed before is asked for, a slice of S.PREFETCH ids a frame. Rows of uncached items wait for
-- their data during reading; most of it is now in the client when the list arrives. These are item
-- data requests (F.AH.requestItem, paced by F.AH.pump), not auction house messages: the auction
-- house throttle is not touched, and cached items are not asked for again.
local function prefetch(j)
    if j.prefetched then
        return
    end
    local history = F.Data.market(F.db, j.scope).history
    local seen = j.prefetchSeen or {}
    local key = j.prefetchKey
    if key and history[key] == nil then
        key = nil
    end
    local done = budget(2, S.PREFETCH)
    for _ = 1, S.PREFETCH do
        key = next(history, key)
        if key == nil then
            j.prefetched, j.prefetchSeen, j.prefetchKey = true, nil, nil
            return
        end
        local id = type(key) == "string" and tonumber(key:match("^[gci]:(%d+)"))
        if id and not seen[id] then
            seen[id] = true
            F.AH.requestItem(id)
        end
        if done() then
            break
        end
    end
    j.prefetchSeen, j.prefetchKey = seen, key
end

-- True when the game holds the item's data (else it is asked for, paced by F.AH.requestItem).
local function dataLoaded(id)
    if F.Compat.itemCached(id) == false then
        F.AH.requestItem(id)
        return false
    end
    return true
end

-- One row of the list as read (readRow; nil when it could not be read); false when it has to wait
-- for item data (read again later, S.step).
-- `held`: items with a row waiting in this pass. Their later rows wait too: an item's lots must be
-- read in scan order (lot tracking compares them in that order), and a row read before an earlier
-- one of its item made a lot look partly sold.
local function ingest(j, r, held, mine, name)
    if not r then
        j.skipped = j.skipped + 1
        j.unreadable = (j.unreadable or 0) + 1
        return true
    end
    if not r.complete then
        if missingItem(r.id) then
            giveUp(j, r.id, 1)
            return true
        end
        F.AH.requestItem(r.id)
        held[r.id] = true
        return false
    end
    if held[r.id] then
        return false
    end
    if not j.named and r.owner and r.owner ~= "" then
        j.named = true -- the list names the sellers: the player's own lots are told apart
    end
    if mine == nil then
        mine = F.AH.isPlayer(r.owner)
    end
    local bid = (r.minBid or 0) > 0 and r.band and r.band <= 1 and not mine
    local buyout = r.buyout > 0 and r.count > 0
    if not bid and not buyout then
        return true
    end
    local key, kind = F.AH.keyFor(r.id, r.link, j.keys, name)
    if bid and key then
        F.Bids.consider(j, key, kind, r)
    end
    if not buyout then
        return true
    end
    if not key then
        held[r.id] = true
        return false
    end
    if mine then
        j.own = j.own + 1
        j.ownUnits[key] = (j.ownUnits[key] or 0) + r.count
        return true
    end
    local g = j.groups[key]
    if not g then
        g = { key = key, kind = kind, id = r.id, link = r.link, rows = {}, buckets = {}, units = 0 }
        j.groups[key] = g
        j.order[#j.order + 1] = key
        -- Record this scan's material prices before valuing gear, even if the server sent
        -- weapons first. Only swap the group keys, preserving each item's lot order.
        if F.Disenchant.isMaterial(r.id) then
            j.materials = j.materials + 1
            j.order[j.materials], j.order[#j.order] = key, j.order[j.materials]
        end
        if kind ~= "gear" and j.links and r.link and r.link ~= "" then
            j.links[r.id] = r.link
        end
    end
    local unit = r.buyout / r.count
    M.bucketAdd(g.buckets, unit, r.count)
    if j.lots and r.band then
        -- Scan order is creation order: the sequence is what lot-by-lot sales tracking compares.
        local seq = g.seq or {}
        g.seq = seq
        if #seq < 3 * M.LOTS then
            seq[#seq + 1] = math.floor(unit + 0.5)
            seq[#seq + 1] = r.count
            seq[#seq + 1] = r.band
            g.owners = g.owners or {}
            g.owners[#g.owners + 1] = M.ownerTag(r.owner, j.ownerTags)
        end
    end
    g.units = g.units + r.count
    local rows = g.rows
    if #rows < S.ROWS then
        rows[#rows + 1] = { unit = unit, qty = r.count, owner = r.owner }
    else
        if not g.worst then
            local w, at = -1, nil
            for n, v in ipairs(rows) do
                if v.unit > w then
                    w, at = v.unit, n
                end
            end
            g.worst, g.worstUnit = at, w
        end
        if unit < g.worstUnit then
            local row = rows[g.worst]
            F.Sellers.overflow(g, row.unit, row.owner, row.qty)
            row.unit, row.qty, row.owner = unit, r.count, r.owner
            g.worst = nil
        elseif unit == g.worstUnit then
            F.Sellers.overflow(g, unit, r.owner, r.count)
        end
    end
    j.read = j.read + 1
    return true
end

local function cheaper(a, b)
    return a.unit < b.unit
end

local function vendorResult(stats, deal, reason, why)
    stats.belowVendor = stats.belowVendor + 1
    local reasons = stats.vendorReasons
    if not reasons then
        return
    end
    if F.Deals.route(deal, "vendor") then
        stats.vendorDeals = stats.vendorDeals + 1
    else
        local code = why.vendor or (reason == "blocked" and "blocked" or "other")
        reasons[code] = (reasons[code] or 0) + 1
    end
end

local function countReset(stats, reset, change)
    stats.resetDeals = math.max(0, (stats.resetDeals or 0) + change)
    if reset.weak then
        stats.resetWeak = math.max(0, (stats.resetWeak or 0) + change)
    end
    if (reset.perDay or 0) <= 0 then
        stats.resetNoSales = math.max(0, (stats.resetNoSales or 0) + change)
    end
    if not U.finite(reset.sure) then
        stats.resetNoSure = math.max(0, (stats.resetNoSure or 0) + change)
    elseif reset.sure < M.SURE_UNLIKELY then
        stats.resetLowSure = math.max(0, (stats.resetLowSure or 0) + change)
    end
end

local function resaleResult(stats, deal, reason, why)
    if F.Deals.route(deal, "flip") then
        stats.resaleDeals = stats.resaleDeals + 1
    else
        local code = why.resale or (reason == "blocked" and "blocked" or "other")
        stats.resaleReasons[code] = (stats.resaleReasons[code] or 0) + 1
    end
    local reset = F.Deals.route(deal, "median")
    if reset then
        countReset(stats, reset, 1)
    end
end

-- Return a vendor price and whether item data is known for this scan. Gear endings
-- share item IDs, so cache definitive lookups for the duration of this scan.
local function scanVendor(j, id)
    local margin = tonumber(F.db and F.db.settings and F.db.settings.vendorMargin) or 0
    if j.vendorMargin ~= margin then
        -- Settings can be changed while a large finish is split over frames. Do not
        -- reuse a price calculated with a previous vendor margin.
        j.vendorMargin = margin
        j.vendorPrices, j.vendorKnown = {}, {}
    end
    local prices, known = j.vendorPrices, j.vendorKnown
    if prices and prices[id] ~= nil then
        if j.stats then
            j.stats.vendorCacheHits = (j.stats.vendorCacheHits or 0) + 1
        end
        local value = prices[id]
        return value ~= false and value or nil, true
    end
    if j.stats then
        j.stats.vendorLookups = (j.stats.vendorLookups or 0) + 1
    end
    local value = F.AH.vendorPrice(id)
    if value then
        if prices then
            prices[id] = value
        end
        if known then
            known[id] = true
        end
        return value, true
    end
    local isKnown = F.AH.vendorKnown(id)
    if known then
        known[id] = isKnown == true
    end
    if isKnown and prices then
        prices[id] = false
    end
    return nil, isKnown == true
end

local function finish(j, done)
    if j.rawWait and not F.Raw.sealRecovered(j, budget(4, 4, 1)) then
        return false
    end
    if j.rawParts then
        F.Raw.pack(j)
        if done() then
            return false
        end
    end
    local market = F.Data.market(F.db, j.scope)
    local history = market.history
    local now = j.finishAt
    local deals, stats = j.deals, j.stats
    local slice = { why = {}, reviews = j.reviews, waitGear = j.waitGear }
    while j.cursor <= #j.order do
        local key = j.order[j.cursor]
        j.cursor = j.cursor + 1
        local g = j.groups[key]
        if #g.rows > 1 then
            table.sort(g.rows, cheaper)
        end
        if g.tailOwners then
            F.Sellers.finishRows(g)
        end
        local complete = not (j.unread and j.unread[g.id])
        local value = complete and M.bucketValue(g.buckets) or nil
        local h = history[key]
        -- Every item of the house gets a history, a single lot too: most gear is listed one at a
        -- time, and without one it had no price, no sales and no Sure of its own (an empty
        -- tooltip). A rarely traded item keeps no daily records (below), and S.stale forgets it
        -- after 14 days unseen.
        if complete and not h and g.units >= 1 then
            h = {}
            history[key] = h
        end
        local day, low = math.floor(now / 86400), g.rows[1] and g.rows[1].unit
        local soldToday = 0
        if complete and h then
            -- Lots first: when they cover the whole item, the flow counts only confirmed sales.
            local confirmed
            if j.lots then
                soldToday, confirmed = S.trackLots(h, g.seq or {}, now, g.owners, key, j.scope, slice)
            end
            M.recordFlow(h, g.buckets, value, now, confirmed)
            -- The cheapest unit of this scan, the market reference's "now" (own lots left out).
            h.scan.low = low
            h.units = g.units
            -- Weekly pattern only for items traded often enough to have one.
            if g.units >= 10 or h.t then
                M.recordTiming(h, value, now, g.units)
            end
            h.days = type(h.days) == "table" and h.days or {}
            if not h.days[1] and (h.hits or 0) <= 0 and g.units < 10 then
                h.days = nil -- a rarely traded item: no daily history kept
            end
        end
        if complete and h and h.days then
            -- How many sellers the scan named, for the "more sellers than usual" warning.
            local sellers, named = 0, {}
            for _, o in ipairs(g.owners or {}) do
                if o > 0 and not named[o] then
                    named[o], sellers = true, sellers + 1
                end
            end
            sellers = sellers > 0 and sellers or nil
            local last = h.days[#h.days]
            if last and last.d == day then
                U.dayOpen(last)
                if low and (not last.min or low < last.min) then
                    last.min = low
                end
                last.m = value or last.m
                last.n = g.units
                last.o = sellers
                F.Data.addDaySales(last, soldToday)
                -- The day's prices from own scans alone (shared scans write cm/cmin).
                if low and (not last.lmin or low < last.lmin) then
                    last.lmin = low
                end
                last.lm = value or last.lm
            else
                h.days[#h.days + 1] =
                    { d = day, min = low, m = value, n = g.units, o = sellers, s = soldToday, lm = value, lmin = low }
                M.trimDays(h, S.DAYS)
            end
            -- The chart's 24 hours and 30 days, one price each (Market.ringPut).
            local price = value or low
            -- One extra hour supplies the baseline for the 24-hour change.
            h.hr = M.ringPut(h.hr, math.floor(now / 3600), price, M.HOURS_KEPT + 1)
            h.mo = M.ringPut(h.mo, day, price, M.MONTH_KEPT)
        end
        -- Price checks keep rows for five minutes. The history already holds the packed lots.
        g.market, g.buckets, g.seq, g.owners = value, nil, nil, nil
        j.listed[key] = g.units or 1
        stats.items = stats.items + 1
        local vendor, vendorKnown = scanVendor(j, g.id)
        if vendor then
            stats.vendorKnown = stats.vendorKnown + 1
        elseif g.rows[1] and not vendorKnown then
            local waiting = {
                key = g.key,
                scope = j.scope,
                kind = g.kind,
                id = g.id,
                link = g.link,
                market = value,
                rows = g.rows,
            }
            j.waitVendor[g.id] = j.waitVendor[g.id] or {}
            table.insert(j.waitVendor[g.id], waiting)
        end
        g.scope = j.scope
        slice.reviews = complete and j.reviews or nil
        local deal, reason, medianWhy = F.Deals.evaluate(g, vendor, h, now, slice)
        if vendor and low and low < vendor then
            vendorResult(stats, deal, reason, slice.why)
        end
        resaleResult(stats, deal, reason, slice.why)
        if g.kind == "gear" and (slice.why.resale == "not_selling" or slice.why.resale == "thin") then
            stats.slowGear = (stats.slowGear or 0) + 1
        end
        if medianWhy and medianWhy ~= "off" then
            stats.medianReasons = stats.medianReasons or {}
            stats.medianReasons[medianWhy] = (stats.medianReasons[medianWhy] or 0) + 1
        end
        if h and M.saleability(h, value, now).known then
            stats.salesReady = (stats.salesReady or 0) + 1
        end
        -- Sales measured from one pair of scans only: resale buys at most 2 of them until a second.
        if h and type(h.sales) == "table" and (h.sales.pairs or 0) == 1 then
            stats.onePair = (stats.onePair or 0) + 1
        end
        if deal then
            deals[#deals + 1] = deal
        elseif reason == "collecting" then
            stats.collecting = stats.collecting + 1
        end
        if not deal and reason then
            stats.reasons = stats.reasons or {}
            stats.reasons[reason] = (stats.reasons[reason] or 0) + 1
        end
        local cheap = g.rows[1] and g.rows[1].unit
        -- Keep only potential opportunities after the live listing cache expires.
        -- This index is never used for posting or for a verified purchase.
        if
            complete
            and (
                deal
                or j.reviews.vendor[key]
                or j.reviews.flip[key]
                or j.reviews.disenchant[key]
                or cheap and (vendor and cheap < vendor or value and cheap < value or not vendorKnown)
            )
        then
            j.profileGroups[key] = g
        end
        local near = deal ~= nil
            or (cheap and vendor and cheap < vendor * 1.25)
            or (cheap and value and cheap < value * 0.7 and g.units >= 3)
        if complete and h then
            h.hits = (h.hits or 0) * 0.9 + (near and 1 or 0)
        end
        if near then
            S.hotInsert(j.hot, { key = key, score = (h and h.hits or 1) + (deal and 5 or 0) })
        end
        if done() then
            return false
        end
    end
    if not j.tidyKeys then
        -- One pass over the whole history, a slice per frame: items that vanished from the house
        -- since the last scan (all their lots are gone), and items not seen for 14 days (forgotten,
        -- so the saved file does not grow forever). The keys are taken first, so nothing added
        -- meanwhile upsets the walk.
        local previous = S.last and S.last.scope == j.scope and S.last or market.last
        j.sweep = j.lots
            and not (
                (j.unreadable or 0) > j.total * 0.005
                or (type(previous) == "table" and (previous.total or 0) > 0 and j.total < previous.total * 0.6)
                or S.isShort(j.scope, j.total)
            )
        j.tidyKeys, j.tidyAt = {}, 1
        for key in pairs(history) do
            if not j.groups[key] then
                j.tidyKeys[#j.tidyKeys + 1] = key
            end
        end
        if done() then
            return false
        end
    end
    local keys = j.tidyKeys
    while j.tidyAt <= #keys do
        local key = keys[j.tidyAt]
        j.tidyAt = j.tidyAt + 1
        local h = history[key]
        if
            type(h) == "table"
            and j.sweep
            and (h.lots or h.pending)
            and not j.groups[key]
            and (h.lotsAt or h.pendingAt or now) < now
        then
            -- Not when rows could not be read at all, or the scan is far smaller than the house's
            -- last one (a partial answer): then a missing item proves nothing.
            local item = U.parseKey(key)
            if not (item and j.unread and j.unread[item.id]) then
                local sold = S.trackLots(h, {}, now, {}, key, j.scope, slice)
                local today = h.days and h.days[#h.days]
                if sold > 0 and today and today.d == math.floor(now / 86400) then
                    F.Data.addDaySales(today, sold)
                end
                h.lots, h.lotsAt = nil, nil
                if h.pending then
                    h.lotsAt = h.pendingAt -- kept for the suspects only, until the next scan
                end
            end
        end
        if h ~= nil and S.stale(h, now) then
            history[key] = nil
        end
        if done() then
            return false
        end
    end
    return F.Bids.rank(j, history, done) ~= nil
end

-- Is the character `owner` one of the realm of `scope`? Owners are "<realm>-<character>", scopes
-- "<realm>[ (HC)]-<faction>", and realm names may hold "-".
local function ofRealm(owner, scope)
    local realm = (tostring(scope):match("^(.*)%-[^%-]*$") or ""):gsub(" %(HC%)$", "")
    return type(owner) == "string" and realm ~= "" and owner:sub(1, #realm + 1) == realm .. "-"
end

-- Compares an item's lots with those of the previous scan and records the sales; keeps this scan's
-- lots for the next comparison. Two steps protect every figure built on sales (sold per day, sale
-- prices, the flow, the daily history and what is shared) from reposts: a lot that got smaller is
-- sold at once; a lot that vanished whole is a suspect (h.pending) and sold only when the next scan
-- shows no new lot of its price and count (M.confirmGone). Returns the units sold, and the confirmed
-- sales by price when the lots cover the whole item (nil otherwise).
-- Units of `key` the player's characters bought on the auction house `scope` (the scan's) after
-- `since` and up to `now`: their purchases took lots too, and are no demand of the market. A purchase
-- at another house or realm took none of these lots. A purchase booked without its house (older
-- versions) counts for the characters of this realm.
function S.ownBought(key, since, now, scope, slice)
    local units = 0
    if not F.db or type(F.db.chars) ~= "table" or not key then
        return units
    end
    scope = scope or F.Engine.scope()
    local bought
    if slice then
        if not slice.bought or slice.untilAt ~= now or slice.scope ~= scope then
            slice.bought, slice.untilAt, slice.scope = {}, now, scope
        end
        if slice.bought[since] then
            return slice.bought[since][key] or 0
        end
        bought = {}
        slice.bought[since] = bought
    end
    for owner, c in pairs(F.db.chars) do
        local journal = type(c) == "table" and c.journal
        for i = #(journal or {}), 1, -1 do
            local e = journal[i]
            if type(e) == "table" and (e.at or 0) <= since then
                break
            end
            if
                type(e) == "table"
                and e.kind == "buy"
                and (e.key == key or bought and type(e.key) == "string")
                and not e.merchant
                and (e.at or 0) <= now
                and (e.scope == scope or e.scope == nil and ofRealm(owner, scope))
            then
                if bought then
                    bought[e.key] = (bought[e.key] or 0) + (e.qty or 0)
                else
                    units = units + (e.qty or 0)
                end
            end
        end
    end
    return bought and bought[key] or units
end

-- Takes `units` out of a sale map ({ [price] = units }), cheapest first (purchases take the
-- cheapest lots); returns what is left to take.
local function takeCheapest(map, units)
    local prices = {}
    for price in pairs(map) do
        prices[#prices + 1] = price
    end
    table.sort(prices)
    for _, price in ipairs(prices) do
        if units <= 0 then
            break
        end
        local take = math.min(units, map[price])
        map[price], units = map[price] - take, units - take
        if map[price] <= 0 then
            map[price] = nil
        end
    end
    return units
end

-- Lots that vanished whole, less the player's own purchases (cheapest first).
local function takeOwnFromGone(gone, units)
    if units <= 0 or not gone[1] then
        return gone, units
    end
    local lots = {}
    for i = 1, #gone - 2, 3 do
        lots[#lots + 1] = { gone[i], gone[i + 1], gone[i + 2] }
    end
    table.sort(lots, function(a, b)
        return a[1] < b[1]
    end)
    local out = {}
    for _, lot in ipairs(lots) do
        local take = math.min(units, lot[2])
        units = units - take
        if lot[2] - take > 0 then
            out[#out + 1], out[#out + 2], out[#out + 3] = lot[1], lot[2] - take, lot[3]
        end
    end
    return out, units
end

-- `scope`: the house of the scan (the current one when left out).
function S.trackLots(h, seq, now, owners, key, scope, slice)
    local sold, byPrice, confirmed, fresh, sellers, gone, complete = 0, {}, {}, nil, nil, nil, false
    local undercuts = 0
    local dt = now - (h.lotsAt or 0)
    local compared = h.lots and dt >= 300 and dt <= 3 * 3600
    owners = owners or {}
    local packed = #seq > 0 and M.packLots(seq) or nil
    local tags = packed and M.packOwners(owners) or nil
    if compared and packed == h.lots and tags == h.lotOwners and #seq <= 3 * M.LOTS then
        complete = #seq < 3 * M.LOTS
        fresh = {}
    elseif compared then
        local prev = M.unpackLots(h.lots)
        local _, all, reposted
        _, all, gone, reposted, sellers, undercuts = M.trackSales(prev, seq, dt, M.unpackOwners(h.lotOwners), owners)
        for i = 1, #gone - 2, 3 do
            all[gone[i]] = all[gone[i]] - gone[i + 1]
        end
        for price, units in pairs(all) do
            if units > 0 then
                byPrice[price] = units
            end
        end
        -- The player's own purchases since the last scan are no market demand: they come out of
        -- the lots that vanished first (bought whole), then of the lots bought in part.
        if gone[1] or next(byPrice) then
            local own = S.ownBought(key, h.lotsAt or 0, now, scope, slice)
            if own > 0 then
                gone, own = takeOwnFromGone(gone, own)
                if own > 0 then
                    takeCheapest(byPrice, own)
                end
            end
        end
        fresh = reposted
        complete = #prev < 3 * M.LOTS and #seq < 3 * M.LOTS
    end
    if h.pending then
        if now - (h.pendingAt or 0) <= M.CONFIRM_WITHIN and now > (h.pendingAt or now) then
            if not compared then
                fresh, sellers = M.lotKeys(seq), M.lotSellers(owners)
            end
            M.confirmGone(M.unpackPending(h.pending), fresh, confirmed, sellers)
        end
        h.pending, h.pendingAt = nil, nil
    end
    for price, units in pairs(confirmed) do
        byPrice[price] = (byPrice[price] or 0) + units
    end
    if gone and gone[1] then
        h.pending, h.pendingAt = M.packPending(gone), now
    end
    if compared or next(byPrice) then
        sold = M.recordSales(h, byPrice, compared and dt or 0, now, confirmed, undercuts)
    end
    if packed then
        h.lots, h.lotsAt = packed, now
    end
    h.lotOwners = tags
    return sold, complete and byPrice or nil
end

-- Sales seen between two searches of an item (M.lookSales): checks, own-auction searches, the
-- sniper's and the player's own in the Buy tab. Counted only while full scans leave a gap: within
-- 3 hours of a scan of the item the next scan can compare with that one and would count the same
-- sales again. The looks are kept for the session: S.looks[scope .. key] = { at, version, rows }.
S.LOOK_MIN, S.LOOK_MAX = 300, 3 * 3600
S.looks = {}
function S.observeSearch(key, rows, scope, version)
    if not F.db or not scope or not key or not F.AH.canTrackLots() then
        return nil
    end
    local now = F.Engine.clock()
    local id = scope .. "\031" .. key
    local prev = S.looks[id]
    if prev and prev.version == version and now - prev.at < S.LOOK_MIN then
        return nil -- too soon to tell anything: the older look stays the base
    end
    local seen = {}
    for i, r in ipairs(rows) do
        seen[i] = { unit = r.unit, qty = r.qty, band = r.band }
    end
    S.looks[id] = { at = now, version = version, rows = seen }
    local dt = prev and now - prev.at
    if not prev or prev.version ~= version or dt > S.LOOK_MAX then
        return nil
    end
    local h = F.Data.market(F.db, scope).history[key]
    if not h or h.lotsAt and now - h.lotsAt <= S.LOOK_MAX then
        return nil
    end
    local byPrice = M.lookSales(prev.rows, seen, dt)
    if not byPrice then
        return nil
    end
    takeCheapest(byPrice, S.ownBought(key, prev.at, now, scope))
    -- Weighed as whole lots that vanished: one of them may have been cancelled.
    return M.recordSales(h, byPrice, dt, now, byPrice)
end

-- Did the last scan leave rows of the item unread (their item data never loaded)? Its count of
-- the item then says nothing.
local function unread(last, key)
    if not (last.unread and next(last.unread)) then
        return false
    end
    local item = U.parseKey(key)
    return item ~= nil and last.unread[item.id] == true
end

-- Units of an item in a recent full scan (up to 20 minutes old) of this auction house; nil when
-- there is no such scan, or it could not read the item's rows.
-- `maxAge` (optional): how old the scan may be, 20 minutes by default.
function S.listedUnits(key, maxAge)
    local last = S.last
    if
        not last
        or not last.listed
        or last.scope ~= F.Engine.scope()
        or F.Engine.clock() - (last.at or 0) > (maxAge or 1200)
        or unread(last, key)
    then
        return nil
    end
    return last.listed[key] or 0
end

-- True when a recent full scan (up to 20 minutes old) of this auction house saw no lot of the item
-- from another player: nobody sells it, whether or not an exact search answers.
-- `maxAge` (optional): how old the scan may be. With it, a complete scan restored from the saved
-- data (after a reload: no list of what it saw) counts too: the item's history carries the time of
-- the last scan that saw it (h.scan.at), so an item whose history is not of that scan was not seen.
function S.notListed(key, maxAge)
    local last = S.last
    if not last or last.scope ~= F.Engine.scope() or F.Engine.clock() - (last.at or 0) > (maxAge or 1200) then
        return false
    end
    local checked = F.Trade.prices[key]
    if checked and (checked.at or 0) >= (last.at or 0) and checked.rows and checked.rows[1] then
        return false
    end
    if last.listed then
        return not last.listed[key] and not unread(last, key)
    end
    if not maxAge or last.partial or unread(last, key) then
        return false
    end
    local h = F.Data.market(F.db, last.scope).history[key]
    return not (type(h) == "table" and type(h.scan) == "table" and h.scan.at == last.at)
end

local function beginFinish(j, now)
    j.state, j.cursor, j.finishAt = "finishing", 1, now
    j.row, j.keys, j.ownerTags, j.held, j.links = nil, nil, nil, nil, nil
    j.waitBy, j.waitIds, j.deferred = nil, nil, nil
    -- Items the server does not have count as unread: their lots are not booked as sold.
    if j.missing then
        j.unread = j.unread or {}
        for id in pairs(j.missing) do
            j.unread[id] = true
        end
    end
    j.deals, j.waitVendor, j.hot, j.listed, j.waitGear = {}, {}, {}, {}, {}
    -- One full scan can contain many gear endings with the same item ID.  Vendor
    -- pricing asks the item API and can inspect the merchant tooltip, so doing it
    -- once per ending needlessly stretches the finishing phase.  The cache is
    -- scoped to this job and is rebuilt for every scan, keeping settings and item
    -- data changes from leaking into later scans.
    j.vendorPrices, j.vendorKnown = {}, {}
    j.reviews = F.Deals.reviewIndex()
    j.profileGroups = {}
    j.stats = {
        items = 0,
        vendorKnown = 0,
        vendorLookups = 0,
        vendorCacheHits = 0,
        belowVendor = 0,
        collecting = 0,
        salesReady = 0,
        reasons = {},
        vendorDeals = 0,
        vendorReasons = {},
        resaleDeals = 0,
        resaleReasons = {},
        resetDeals = 0,
        depositDrops = 0,
        resetWeak = 0,
        resetNoSales = 0,
        resetNoSure = 0,
        resetLowSure = 0,
    }
    -- The history is written from here on: the request is over, so nothing reads the list again
    -- (S.resume after a reload) and books its sales a second time.
    settle("read", j.total)
end

-- Units of the player's own auctions per item key when the scan was read (S.last.ownUnits): the
-- lots the scan named as the player's, or, when it names no sellers, the player's auction list of
-- that moment (lots posted later are not in the scan's counts).
local function ownUnitsAt(j)
    if j.named then
        return j.ownUnits
    end
    local units = {}
    for _, a in ipairs(F.Trade.owned or {}) do
        if a.key and not a.sold then
            units[a.key] = (units[a.key] or 0) + (a.qty or 1)
        end
    end
    return units
end

-- A money gain can make leads affordable without another server scan. Reuse only the short-lived
-- local rows, in slices; live-verified results and items already bought from this scan stay intact.
local function scheduleReprice(last, settingsChanged, forceOld)
    local listed = {}
    for _, d in ipairs(F.Deals.list) do
        listed[d.key] = d
    end
    local previous = S.repricing
    S.repricing = {
        last = last,
        listed = listed,
        settingsChanged = settingsChanged or previous and previous.last == last and previous.settingsChanged,
        forceOld = forceOld or previous and previous.last == last and previous.forceOld,
    }
end

function S.onSettings(keepVendor, forceOld)
    local last = S.last
    if F.Trade.op and F.Trade.op.route and not (keepVendor and F.Trade.op.route == "vendor") then
        F.Trade.cancel()
    end
    local loaded = not S.job
        and last
        and last.scope == F.Engine.scope()
        and (last.groups or forceOld and last.profileGroups)
    local fresh = loaded and clock() - last.at <= 300
    for _, d in ipairs(F.Deals.list) do
        for route in F.Deals.eachRoute(d) do
            if not (keepVendor and route.mode == "vendor") then
                route.verified = nil
                route.limitsChanged = true
            end
        end
    end
    if last and last.reviews then
        for _, rows in pairs(last.reviews) do
            for _, d in pairs(rows) do
                if not (keepVendor and d.mode == "vendor") then
                    d.limitsChanged = true
                end
            end
        end
    end
    F.Engine.changed()
    if not loaded or not fresh and not forceOld then
        F.Deals.applyLimits()
    end
    if fresh or forceOld and loaded then
        -- Preset changes must immediately update the visible Deals table from
        -- the loaded scan.  No new auction-house scan is needed.
        scheduleReprice(last, true, forceOld)
    elseif S.job and S.job.state == "finishing" then
        S.job.limitsChanged = true
    end
end

function S.onMoney()
    local last = S.last
    if not last or not last.groups then
        return
    end
    local wallet, previous = F.Engine.wallet(), last.wallet
    last.wallet = wallet
    if S.job or not previous or wallet <= previous or clock() - last.at > 300 then
        return
    end
    scheduleReprice(last)
end

local function reprice()
    local work = S.repricing
    if not work then
        return
    end
    local last = work.last
    local groups = work.forceOld and last.profileGroups or last.groups
    if
        last ~= S.last
        or not groups
        or last.scope ~= F.Engine.scope()
        or not work.forceOld and clock() - last.at > 300
    then
        S.repricing = nil
        return
    end
    local history = F.Data.market(F.db, last.scope).history
    local done = budget(2, 100)
    local slice = { why = {} }
    while true do
        local key, group = next(groups, work.cursor)
        if not key then
            S.repricing = nil
            if last.reviews then
                F.Engine.changed()
            end
            return
        end
        work.cursor = key
        local listed = work.listed and work.listed[key]
        local checked = last.checkedGroups and last.checkedGroups[key]
        if
            not (last.purchased and last.purchased[key]) and (checked or not (last.unread and last.unread[group.id]))
        then
            group = checked or group
            local prices = listed
            local vendor = F.Deals.route(listed, "vendor")
            if vendor and vendor.verified and vendor.rows then
                prices = vendor
            end
            if work.settingsChanged and prices and prices.rows and (not checked or prices.verified) then
                group = {
                    key = key,
                    id = group.id,
                    kind = group.kind,
                    scope = last.scope,
                    market = group.market,
                    link = prices.link,
                    rows = prices.rows,
                }
            end
            slice.reviews = last.reviews
            local deal = group.rows[1]
                and F.Deals.evaluate(group, F.AH.vendorPrice(group.id), history[key], last.at, slice)
            if deal or listed then
                local live = F.Deals.get(key, "all")
                if
                    not live
                    or not (live.verified or live.quick or live.provisional) and live.found == last.at
                    or work.settingsChanged and live == listed and not (live.quick or live.provisional)
                then
                    if deal then
                        local old = F.Deals.route(live, "vendor")
                        local vendorRoute = F.Deals.route(deal, "vendor")
                        if
                            old
                            and old.verified
                            and vendorRoute
                            and group.rows == old.rows
                            and vendorRoute.cost == old.cost
                            and vendorRoute.qty == old.qty
                        then
                            vendorRoute.verified, vendorRoute.rows = old.verified, old.rows
                        end
                        F.Deals.add(deal, last.scope)
                    elseif live then
                        F.Deals.remove(key)
                    end
                end
            end
        end
        if done() then
            return
        end
    end
end

-- Called every frame while a scan runs.
-- One frame of the recovery: the items whose data arrived have their waiting rows read, in scan
-- order, under the frame's budget. Returns true once no row waits. Each item that gets all its
-- rows read moves the end of the wait on (S.RECOVER after it, at most S.RECOVER_MAX in all).
local function recover(j, now)
    if not j.waitIds and not j.recoverRows then
        -- A job that kept only the list of rows (made before the rows were kept per item): group
        -- it once, in the same bounded slices as the normal recovery.  Older saved jobs can hold
        -- hundreds of thousands of row indexes, so doing this conversion in one frame would undo
        -- the recovery budget before it even starts.
        j.recoverRows, j.recoverRowAt = j.deferred or {}, 1
        j.deferred, j.waitLeft = {}, 0
    end
    -- `defer` creates waitIds as soon as the first incomplete row is seen. Keep converting the
    -- legacy list until its cursor reaches the end even in that case.
    if j.recoverRows then
        local rows, done = j.recoverRows, budget(4, 200)
        while j.recoverRowAt <= #rows do
            local i = rows[j.recoverRowAt]
            j.recoverRowAt = j.recoverRowAt + 1
            local r = readRow(i, j.row)
            if r and r.id then
                defer(j, i, r.id)
            else
                j.skipped = j.skipped + 1
            end
            if done() then
                return false
            end
        end
        j.recoverRows, j.recoverRowAt = nil, nil
        j.waitIds = j.waitIds or {}
    end
    local ids = j.waitIds
    local done = budget(4, 200)
    local n = #ids
    for _ = 1, n do
        j.waitCursor = (j.waitCursor or 0) % n + 1
        local id = ids[j.waitCursor]
        local list = j.waitBy[id]
        if list and list.pos <= #list and missingItem(id) then
            -- The server does not have the item: its waiting rows are given up at once.
            local rows = #list - list.pos + 1
            giveUp(j, id, rows)
            j.waitLeft = j.waitLeft - rows
            list.pos = #list + 1
            j.waitBy[id] = nil
            F.Engine.changed()
        elseif list and list.pos <= #list and dataLoaded(id) then
            local held = {}
            local before = list.pos
            while list.pos <= #list do
                local index = list[list.pos]
                local row, mine, name
                if j.rawWait then
                    local ok, fields, recovered = pcall(F.AH.replicateRaw, index, j.row, j.links)
                    if ok and fields then
                        row = recovered
                        if row and row.id == id and row.complete then
                            mine, name = fields.own, F.Raw.recover(j, index, fields)
                        end
                    end
                else
                    row = readRow(index, j.row, j.links)
                end
                if not row or row.id ~= id then
                    giveUp(j, id, 1)
                elseif not ingest(j, row, held, mine, name) then
                    break -- this row still waits; the item's later rows wait behind it
                end
                list.pos = list.pos + 1
                j.waitLeft = j.waitLeft - 1
                j.recoverNews = now
                if list.pos <= #list and done() then
                    j.recoverUntil = math.min(j.recoverCap or math.huge, now + S.RECOVER)
                    F.Engine.changed()
                    return false
                end
            end
            if list.pos > #list then
                j.waitBy[id] = nil
                j.recoverUntil = math.min(j.recoverCap or math.huge, now + S.RECOVER)
            end
            if list.pos ~= before then
                F.Engine.changed()
            end
        end
        if (j.waitLeft or 0) <= 0 then
            j.deferred = {}
            return true
        end
        if done() then
            return false
        end
    end
    return (j.waitLeft or 0) <= 0
end

-- Rebuild of the derived sales statistics
-- When a house's statistics were built by older formulas (F.Data.STATS_VERSION), the raw full scans
-- still kept for it (ForeverFlipRaw, F.Raw.scansFor) are replayed, oldest first, through the same
-- lot comparison as a live scan (S.trackLots, M.recordFlow) into separate tables per item; once the
-- replay of the house is complete they replace the old ones (F.Data.commitStats), which are kept
-- for a week (F.Data.rollbackStats). The observations are only read: prices, listed units, days,
-- the raw scans and every journal stay as they are. A slice per frame; full scans wait for it.
-- What a replay cannot see: sellers (raw lines carry none, so a lot of an unknown seller posted
-- again at a new price counts as a repost, M.trackSales) and scans the helper already uploaded.
S.REBUILD_MS = 4

function S.rebuilding()
    return S.rebuild ~= nil
end

-- Houses whose statistics are older than the formulas; called once, on the first frame with data.
function S.planRebuild(now)
    S.rebuildChecked = true
    if not F.db or type(F.db.markets) ~= "table" then
        return
    end
    F.Data.dropStatsBackups(F.db, now)
    local scopes = {}
    for scope, m in pairs(F.db.markets) do
        if type(m) == "table" and not F.Data.statsCurrent(m) then
            if F.Raw.scansFor(scope)[1] then
                scopes[#scopes + 1] = scope
            else
                -- Nothing to replay: the tables stay as they are (not marked legacy: the house has
                -- no rebuilt item to tell them from).
                m.statsVersion = F.Data.STATS_VERSION
            end
        end
    end
    table.sort(scopes)
    if scopes[1] then
        S.rebuild = { scopes = scopes, at = 0 }
    end
end

local function nextHouse(job)
    job.at = job.at + 1
    local scope = job.scopes[job.at]
    if not scope then
        S.rebuild = nil
        return
    end
    local market = F.Data.market(F.db, scope)
    job.scope, job.market = scope, market
    job.scans, job.scanAt = F.Raw.scansFor(scope), 0
    job.shadows, job.scan, job.lines = {}, nil, 0
    job.scannedAt = market.scannedAt
end

-- The rows of one raw scan, grouped per item like a live scan reads them (S.ingest): the player's
-- own lots, bid-only lots and items the history does not know are left out.
local function readRaw(job, line)
    local s = job.scan
    s.lines = s.lines + 1
    local r = F.Raw.parse(line)
    if not r then
        s.unreadable = s.unreadable + 1
        return
    end
    if not r.kind or (r.kind == "gear" and not r.name) then
        s.unread[r.id] = true
        return
    end
    if r.own or r.buyout <= 0 or r.count <= 0 then
        return
    end
    local key = U.key(r.kind, r.id, r.name)
    if type(job.market.history[key]) ~= "table" then
        return
    end
    local g = s.groups[key]
    if not g then
        g = { id = r.id, seq = {}, owners = {}, buckets = {}, units = 0 }
        s.groups[key] = g
        s.order[#s.order + 1] = key
    end
    local unit = r.buyout / r.count
    M.bucketAdd(g.buckets, unit, r.count)
    if r.band and #g.seq < 3 * M.LOTS then
        local seq = g.seq
        seq[#seq + 1] = math.floor(unit + 0.5)
        seq[#seq + 1] = r.count
        seq[#seq + 1] = r.band
        g.owners[#g.owners + 1] = 0
    end
    g.units = g.units + r.count
end

local function shadowOf(job, key)
    local w = job.shadows[key]
    if not w then
        w = { daySold = {} }
        job.shadows[key] = w
    end
    return w
end

local function noteSold(w, at, sold)
    if sold and sold > 0 then
        local day = math.floor(at / 86400)
        w.daySold[day] = (w.daySold[day] or 0) + sold
    end
end

-- One slice of the rebuild. `done` (optional): the frame's budget, as S.step's.
function S.rebuildStep(done)
    local job = S.rebuild
    if not job or not F.db then
        return
    end
    done = done or budget(S.REBUILD_MS, 2000)
    local ok, err = pcall(function()
        if not job.scope then
            nextHouse(job)
            return
        end
        local s = job.scan
        if not s then
            job.scanAt = job.scanAt + 1
            local raw = job.scans[job.scanAt]
            if not raw then
                -- Replayed: replace the old tables, unless a live scan of the house finished
                -- meanwhile (its sales went into the old ones): then the house starts over.
                if job.market.scannedAt ~= job.scannedAt then
                    job.at = job.at - 1
                else
                    F.Data.commitStats(job.market, job.shadows, clock(), {
                        at = clock(),
                        scans = #job.scans,
                        from = job.scans[1] and job.scans[1].at or nil,
                        to = job.scans[#job.scans] and job.scans[#job.scans].at or nil,
                    })
                end
                job.scope = nil
                return
            end
            job.scan = {
                at = raw.at,
                reader = F.Raw.reader(raw),
                groups = {},
                order = {},
                unread = {},
                unreadable = 0,
                lines = 0,
                state = "read",
                cursor = 1,
            }
            return
        end
        if s.state == "read" then
            if F.Raw.readLines(s.reader, done, function(line)
                readRaw(job, line)
            end) then
                s.state, s.reader = "apply", nil
            end
            return
        end
        local slice = {}
        if s.state == "apply" then
            while s.cursor <= #s.order do
                local key = s.order[s.cursor]
                s.cursor = s.cursor + 1
                local g = s.groups[key]
                if not s.unread[g.id] then
                    local w = shadowOf(job, key)
                    local sold, confirmed = S.trackLots(w, g.seq, s.at, g.owners, key, job.scope, slice)
                    M.recordFlow(w, g.buckets, M.bucketValue(g.buckets), s.at, confirmed)
                    noteSold(w, s.at, sold)
                end
                if done() then
                    return
                end
            end
            -- Items that left the house, as S.finish's sweep: not after a scan with unreadable
            -- rows, nor one far smaller than the scan before it (a part of the answer).
            s.sweep = s.unreadable <= s.lines * 0.005 and not (job.lines > 0 and s.lines < job.lines * 0.6)
            s.state, s.keys, s.cursor = "sweep", {}, 1
            for key in pairs(job.shadows) do
                s.keys[#s.keys + 1] = key
            end
            return
        end
        while s.sweep and s.cursor <= #s.keys do
            local key = s.keys[s.cursor]
            s.cursor = s.cursor + 1
            local w = job.shadows[key]
            local item = U.parseKey(key)
            if
                not s.groups[key]
                and (w.lots or w.pending)
                and (w.lotsAt or w.pendingAt or s.at) < s.at
                and not (item and s.unread[item.id])
            then
                noteSold(w, s.at, S.trackLots(w, {}, s.at, {}, key, job.scope, slice))
                w.lots, w.lotsAt = nil, nil
                if w.pending then
                    w.lotsAt = w.pendingAt
                end
            end
            if done() then
                return
            end
        end
        job.lines, job.scan = s.lines, nil
    end)
    if not ok then
        -- The old tables stay as they are; the next login tries again.
        if job.market then
            job.market.statsError = tostring(err)
        end
        F.Engine.report("Scan.rebuild: " .. tostring(err))
        job.scope, job.scan = nil, nil
    end
end

local beforeScan

local function depositRejection(last, d, reset)
    local stats = last.stats
    if not stats or not d or d.found ~= last.at or d.limitsChanged or d.quick or d.rows then
        return
    end
    local reasons
    if reset then
        countReset(stats, d, -1)
        stats.medianReasons = stats.medianReasons or {}
        reasons = stats.medianReasons
    else
        stats.resaleDeals = math.max(0, (stats.resaleDeals or 0) - 1)
        reasons = stats.resaleReasons
    end
    if reasons then
        reasons.deposit = (reasons.deposit or 0) + 1
    end
    stats.depositDrops = (stats.depositDrops or 0) + 1
end

local function rememberDeposit(last, d)
    if d and d.id and (not d.vendor or d.pendingDeposit) and d.risk then
        last.pendingDeposits = last.pendingDeposits or {}
        local keys = last.pendingDeposits[d.id]
        if not keys then
            keys = {}
            last.pendingDeposits[d.id] = keys
        end
        keys[d.key] = true
    end
end

function S.watchDeposit(d)
    local scope = F.Engine.scope()
    if S.last and S.last.scope == scope then
        rememberDeposit(S.last, d)
    else
        if not beforeScan or beforeScan.scope ~= scope then
            beforeScan = { scope = scope }
        end
        rememberDeposit(beforeScan, d)
    end
end

local function trackDeposits(last)
    beforeScan = nil
    for _, d in ipairs(F.Deals.list) do
        rememberDeposit(last, F.Deals.route(d, "flip"))
        rememberDeposit(last, F.Deals.route(d, "median"))
    end
    for _, d in pairs(last.reviews and last.reviews.flip or {}) do
        rememberDeposit(last, d)
    end
    if last.pendingDeposits then
        local prices = last.checkDeposits or {}
        for id in pairs(last.pendingDeposits) do
            prices[id] = true
        end
        last.checkDeposits = prices
    end
end

local function checkDeposits(last)
    local prices, done, slice = last.checkDeposits, budget(1, 25), {}
    for id in pairs(prices) do
        prices[id] = nil
        S.itemLoaded(id, slice)
        if done() then
            return
        end
    end
    last.checkDeposits = nil
end

local function savedReview(last, key, h, slice)
    local scan = type(h) == "table" and h.scan
    if
        type(scan) ~= "table"
        or scan.at ~= last.at
        or h.lotsAt ~= last.at
        or type(h.lots) ~= "string"
        or not U.finite(scan.low)
        or scan.low <= 0
        or last.restoreReviews.checked[key]
        or last.purchased and last.purchased[key]
        or last.ownUnits[key]
        or F.Shopping.blocked(key)
    then
        return
    end
    local item = U.parseKey(key)
    if not item or last.restoreReviews.gearOnly and item.kind ~= "gear" then
        return
    end
    local raw = F.db.vendor[item.id]
    if not U.finite(raw) or last.unread and last.unread[item.id] or U.otherLanguage(key) then
        return
    end
    local de = item.kind == "gear" and F.Disenchant.active() and (F.Disenchant.value(item.id) or 0) > scan.low
    if
        not de
        and (
            last.restoreReviews.gearOnly
            or raw <= scan.low and (not U.finite(scan.market) or scan.market <= scan.low or M.watched(h))
        )
    then
        return
    end
    local seq, rows, units = M.unpackLots(h.lots), {}, 0
    for i = 1, #seq, 3 do
        local unit, qty = seq[i], seq[i + 1]
        if not U.finite(unit) or unit <= 0 or not U.finite(qty) or qty <= 0 then
            return
        end
        units = units + qty
        rows[#rows + 1] = { unit = unit, qty = qty }
    end
    if units ~= h.units or not rows[1] then
        return
    end
    table.sort(rows, cheaper)
    if rows[1].unit ~= scan.low or S.ownBought(key, last.at, slice.now, last.scope, slice) > 0 then
        return
    end
    local g = { key = key, id = item.id, kind = item.kind, market = scan.market, rows = rows, scope = last.scope }
    if last.restoreReviews.gearOnly then
        F.Deals.lateDisenchant(g, last, true)
        return
    end
    F.Deals.evaluate(g, F.AH.vendorPrice(item.id), h, last.at, slice)
    for _, rowsByKey in pairs(slice.reviews) do
        if rowsByKey[key] then
            rowsByKey[key].recovered = true
        end
    end
end

local function restoreReviews(last)
    local work = last.restoreReviews
    if
        last.scope ~= F.Engine.scope()
        or clock() - last.at > S.LOOK_MAX
        or (F.Sellers.revision or 0) ~= work.sellers
    then
        last.restoreReviews = nil
        return
    end
    local history = F.Data.market(F.db, last.scope).history
    if work.cursor and not history[work.cursor] then
        last.restoreReviews = nil
        return
    end
    local done = budget(1, 200, 4)
    local slice = { reviewsOnly = true, reviews = last.reviews, why = {}, now = clock() }
    while true do
        local key, h = next(history, work.cursor)
        if not key then
            last.restoreReviews = nil
            F.Engine.changed()
            return
        end
        work.cursor = key
        savedReview(last, key, h, slice)
        if done() then
            return
        end
    end
end

function S.step()
    if S.wanted then
        sendWanted()
    end
    if not S.rebuildChecked and F.db then
        S.planRebuild(clock())
    end
    if S.rebuild and not S.job then
        S.rebuildStep()
    end
    local last = S.last
    if last and clock() - (last.at or 0) > 300 then
        -- Both posting-price reuse and money-gain repricing expire after five minutes.
        last.groups, last.checkedGroups, last.waitGear = nil, nil, nil
        if S.repricing and not S.repricing.forceOld then
            S.repricing = nil
        end
    end
    local j = S.job
    if not j then
        if last and last.checkDeposits and last.scope == F.Engine.scope() then
            checkDeposits(last)
        elseif last and last.restoreReviews then
            restoreReviews(last)
        end
        reprice()
        return
    end
    S.repricing = nil
    if j.state ~= "finishing" and (j.scope ~= F.Engine.scope() or not F.AH.isOpen()) then
        S.stop()
        return
    end
    local now = clock()
    if j.state == "waiting" and now ~= j.painted then
        j.painted = now -- the seconds on the status line, and the end of the quiet minute
        F.Engine.changed()
    end
    if j.state == "waiting" then
        prefetch(j)
        local growing = j.quietSince and now - j.quietSince < S.SHORT and (j.seen or 0) > 0
        local waited = now - (j.waitFrom or j.at)
        if polled(j, now) then
            beginReading(j, j.last)
        elseif j.emptyAt and (j.seen or 0) == 0 and F.AH.replicateCount() <= 0 and now - j.emptyAt > S.EMPTY_WAIT then
            -- The list stayed empty: the server really refused the call.
            S.job = nil
            settle("empty list", 0)
            F.Engine.notify("scan_empty")
        elseif waited > S.ANSWER_WAIT and growing and waited <= S.GROW_WAIT then
            return -- the list still grows: the rest is on its way
        elseif waited > S.ANSWER_WAIT and (j.seen or 0) > 0 and S.isShort(j.scope, j.last or j.seen) then
            -- Only a part came: not used. The deals and sales of the last complete scan stay.
            S.job = nil
            F.db.lastScan = math.max(F.db.lastScan or 0, j.at)
            settle("partial, not used", j.last or j.seen)
            F.Engine.notify("scan_partial")
        elseif waited > S.ANSWER_WAIT then
            -- No answer: the next try waits the whole window counted from this call (or from a later
            -- call of another addon, S.onOtherScan). Trying sooner starts the server's 15 minutes
            -- again and keeps the answer away. Whether the server sent nothing or a list that kept
            -- changing tells the two cases apart.
            S.job = nil
            F.db.lastScan = math.max(F.db.lastScan or 0, j.at)
            local seen = j.seen or 0
            settle(seen > 0 and "list kept changing" or "no answer", seen)
            F.Engine.notify(seen > 0 and "scan_unsettled" or "scan_timeout")
        end
        return
    end
    if j.state == "reading" then
        local done = budget(S.READ_MS, 800, nil, S.READ_SOFT_MS)
        while j.index < j.total do
            local i = j.index
            j.index = i + 1
            local r, mine, name
            if j.raw then
                -- The raw line and the row from one read of the auction (F.AH.replicateRaw).
                local ok, fields, row = pcall(F.AH.replicateRaw, i, j.row, j.links)
                if ok and fields then
                    F.Raw.capture(j, fields, true)
                    r, mine, name = row, fields.own, fields.name
                else
                    F.Raw.capture(j, nil)
                end
            else
                r = readRow(i, j.row, j.links)
            end
            if not ingest(j, r, j.held, mine, name) then
                defer(j, i, r and r.id)
            end
            if done() then
                return
            end
        end
        j.state, j.recoverUntil, j.recoverCap = "recovering", now + S.RECOVER, now + S.RECOVER_MAX
        j.recoverNews = now
        return
    end
    if j.state == "recovering" then
        if recover(j, now) then
            beginFinish(j, now)
        elseif
            now >= j.recoverUntil
            or now >= (j.recoverCap or j.recoverUntil)
            or (j.waitLeft or 0) <= S.RECOVER_FEW and now - (j.recoverNews or now) >= S.RECOVER_FEW_IDLE
        then
            -- Nothing arrived for S.RECOVER seconds (S.RECOVER_FEW_IDLE when only a few rows are
            -- left, or S.RECOVER_MAX passed): the rest is unread.
            j.skipped = j.skipped + j.waitLeft
            j.state, j.unreadIndex, j.unread, j.unreadSample = "unread", 1, {}, {}
        end
        return
    end
    if j.state == "unread" then
        -- Missing rows must not count as sales. Even this final pass is bounded for a large
        -- scan whose item information never loaded.
        local done = budget(4, 200)
        while j.unreadIndex <= #j.waitIds do
            local id = j.waitIds[j.unreadIndex]
            j.unreadIndex = j.unreadIndex + 1
            if j.waitBy[id] then
                j.unread[id] = true
                if #j.unreadSample < 20 then
                    j.unreadSample[#j.unreadSample + 1] = tostring(id)
                end
            end
            if done() then
                return
            end
        end
        F.Log.trace(
            "scan.unread",
            "%d rows unread after %.0f s waiting, items %s",
            j.waitLeft,
            now - ((j.recoverCap or now) - S.RECOVER_MAX),
            table.concat(j.unreadSample, " ")
        )
        beginFinish(j, now)
        return
    end
    if j.state == "finishing" then
        if not finish(j, budget(6, 300, 1)) then
            return
        end
        -- The largest complete list of the last day: a smaller one never lowers it (each part
        -- read as complete lowered the bar for the next, 185 344 down to 36 864 in game).
        local market = F.Data.market(F.db, j.scope)
        -- When this house last had a complete full scan: item tooltips go quiet a day later.
        market.scannedAt = j.finishAt
        -- Held: the helper brings this scan back once uploaded, and it is not merged again.
        F.Share.hold(j.scope, j.finishAt)
        if j.total >= (S.freshPeak(market) or 0) then
            market.peak = { total = j.total, at = j.finishAt }
        end
        local readAt = j.readAt or j.finishAt
        j.stats.timing = {
            queue = j.queued or 0,
            answer = math.max(0, readAt - (j.at or readAt)),
            read = math.max(0, j.finishAt - readAt),
            evaluate = math.max(0, clock() - j.finishAt),
        }
        for phase, seconds in pairs(j.stats.timing) do
            F.Log.stat("scan." .. phase .. ".s", seconds)
        end
        S.last = {
            at = j.finishAt,
            wallet = F.Engine.wallet(),
            scope = j.scope,
            total = j.total,
            read = j.read,
            skipped = j.skipped,
            own = j.own,
            stats = j.stats,
            waitVendor = j.waitVendor,
            waitGear = j.waitGear,
            checkDeposits = j.loadedPrices,
            reviews = j.reviews,
            -- Units of every item listed in the scan, by key (kept in memory only).
            listed = j.listed,
            -- Items whose rows could not be read: `listed` tells nothing about them.
            unread = j.unread,
            -- Every item's cheapest lots, for 5 minutes: they stand for a price search of an item
            -- to post (T.scanPrice).
            groups = j.groups,
            profileGroups = j.profileGroups,
            -- The scan named the sellers: the player's own lots, if any, were told apart and left
            -- out of `listed`.
            ownersKnown = j.named == true,
            ownUnits = ownUnitsAt(j),
        }
        S.job, S.finishedAt = nil, clock()
        -- Each end step is timed: one that stalls the game is named in the trace (slowaction).
        F.Log.action("scan.end.raw", F.Raw.finish, j)
        S.setHot(j.hot)
        if F.Analytics then
            F.Analytics.invalidate()
        end
        F.Log.action("scan.end.deals", F.Deals.replace, j.deals, j.scope, j.unread)
        trackDeposits(S.last)
        if j.limitsChanged then
            scheduleReprice(S.last, true, true)
        end
        F.Log.action("scan.end.bids", F.Bids.finish, j, F.Data.market(F.db, j.scope).history)
        -- The scan is put into the saved data on logout and when another house opens (S.save), not
        -- here: the game writes saved data only then, and copying it is the costliest end step.
        F.Engine.notify("scan_done")
        if F.Trade.afterScan then
            local ok, err = pcall(F.Log.action, "scan.end.trade", F.Trade.afterScan)
            if not ok then
                F.Engine.report("scan.end.trade: " .. tostring(err))
            end
        end
        F.Log.action("scan.end.share", F.Share.afterScan)
        -- Finished after its house closed (S.stop) and another one opened meanwhile, which then
        -- could not restore its own scan (S.restore waits for a running job): it does so now.
        if F.AH.isOpen() and j.scope ~= F.Engine.scope() then
            S.restore(F.Engine.scope())
        end
    end
end

-- The last scan, its deals and the items waiting for a vendor price are saved, so a /reload or a
-- new login shows them until the next full scan. Their prices are checked again before buying.
local POOL = 6000
-- The sniper's list: items most often near a deal, best first.
S.HOT = 150
local function hotBefore(a, b)
    if a.score ~= b.score then
        return a.score > b.score
    end
    return a.key < b.key
end

-- Keeps the best HOT entries sorted while a scan is evaluated (no sort of every item at the end).
function S.hotInsert(list, entry)
    local n = #list
    if n >= S.HOT and not hotBefore(entry, list[n]) then
        return
    end
    local lo, hi = 1, n + 1
    while lo < hi do
        local mid = math.floor((lo + hi) / 2)
        if hotBefore(entry, list[mid]) then
            hi = mid
        else
            lo = mid + 1
        end
    end
    table.insert(list, lo, entry)
    if #list > S.HOT then
        list[#list] = nil
    end
end

function S.setHot(list)
    table.sort(list, hotBefore)
    S.hot = {}
    for i = 1, math.min(S.HOT, #list) do
        S.hot[i] = list[i].key
    end
end

local function saveRoute(route)
    local copy = {}
    for key, value in pairs(route) do
        if key == "alt" or key == "median" and type(value) == "table" then
            copy[key] = saveRoute(value)
        elseif key == "others" then
            copy.others = {}
            for i, other in ipairs(value) do
                copy.others[i] = saveRoute(other)
            end
        elseif key ~= "rows" and key ~= "provisional" and key ~= "browseUnit" then
            copy[key] = U.copy(value)
        end
    end
    return copy
end

function S.save()
    local last = S.last
    if not last or not F.db then
        return
    end
    local pool = {}
    for _, list in pairs(last.waitVendor or {}) do
        for _, g in ipairs(list) do
            if #pool < POOL then
                pool[#pool + 1] = {
                    key = g.key,
                    kind = g.kind,
                    id = g.id,
                    link = g.link,
                    market = g.market,
                    rows = F.Sellers.prefix(g.rows, g.kind, 3),
                }
            end
        end
    end
    local deals = {}
    for _, d in ipairs(F.Deals.list) do
        deals[#deals + 1] = saveRoute(d)
    end
    F.Data.market(F.db, last.scope).last = {
        at = last.at,
        total = last.total,
        partial = last.partial,
        read = last.read,
        skipped = last.skipped,
        unread = last.unread,
        own = last.own,
        ownersKnown = last.ownersKnown,
        ownUnits = last.ownUnits,
        stats = U.copy(last.stats),
        reviews = U.copy(last.reviews),
        deals = deals,
        pool = pool,
        hot = S.hot,
    }
end

local function recoverDealPrice(history, saved, deal, now)
    local key, at = deal.key, saved.at
    local h = history[key]
    if
        h and h.scan
        or saved.partial
        or deal.quick
        or deal.anyEnding
        or not U.finite(at)
        or at <= 0
        or at > now
        or now - at > 14 * 86400
        or not U.finite(deal.found)
        or deal.found < at
        or deal.found > now
        or not U.finite(deal.market)
        or deal.market <= 0
    then
        return
    end
    local item = U.parseKey(key)
    if
        not item
        or item.id ~= deal.id
        or item.kind ~= deal.kind
        or saved.unread and saved.unread[item.id]
        or U.otherLanguage(key)
    then
        return
    end
    h = h or {}
    h.scan = { at = at, market = deal.market, recovered = true }
    history[key] = h
end

function S.restore(scope)
    if S.job or not F.db or (S.last and S.last.scope == scope) then
        return false
    end
    if S.last then
        -- Another house was open before (a faction house, then a neutral one): its scan, deals
        -- and sniper list must not stay on screen here.
        S.save()
        S.last, S.hot = nil, {}
        F.Deals.replace({}, scope)
    end
    local market = F.Data.market(F.db, scope)
    local saved = market.last
    if type(saved) ~= "table" or type(saved.stats) ~= "table" then
        return false
    end
    local waitVendor = {}
    for _, g in ipairs(saved.pool or {}) do
        g.scope = scope
        waitVendor[g.id] = waitVendor[g.id] or {}
        table.insert(waitVendor[g.id], g)
    end
    if saved.stats.salesReady == nil then
        local ready = 0
        for _, h in pairs(market.history) do
            if
                type(h) == "table"
                and type(h.scan) == "table"
                and h.scan.at == saved.at
                and M.saleability(h, h.scan.market, saved.at).known
            then
                ready = ready + 1
            end
        end
        saved.stats.salesReady = ready
    end
    local reviews = type(saved.reviews) == "table"
        and type(saved.reviews.flip) == "table"
        and type(saved.reviews.vendor) == "table"
        and saved.reviews
    local gearOnly = reviews and type(reviews.disenchant) ~= "table" and F.Disenchant.active()
    if reviews and type(reviews.disenchant) ~= "table" then
        reviews.disenchant = {}
    end
    for _, byKey in pairs(reviews or {}) do
        for key, lead in pairs(byKey) do
            lead.checkedAt = nil
            if not F.Deals.restoreAllowed(lead) then
                byKey[key] = nil
            end
        end
    end
    S.last = {
        at = saved.at,
        scope = scope,
        total = saved.total or 0,
        partial = saved.partial,
        read = saved.read or 0,
        skipped = saved.skipped or 0,
        unread = type(saved.unread) == "table" and saved.unread or nil,
        own = saved.own or 0,
        ownersKnown = saved.ownersKnown == true,
        ownUnits = type(saved.ownUnits) == "table" and saved.ownUnits or {},
        stats = saved.stats,
        reviews = reviews or F.Deals.reviewIndex(),
        waitVendor = waitVendor,
    }
    if
        (not reviews or gearOnly)
        and not saved.partial
        and U.finite(saved.at)
        and saved.at <= clock()
        and clock() - saved.at <= S.LOOK_MAX
        and F.db.settings.reviewLeads ~= false
        and #F.Sellers.names() == 0
    then
        S.last.restoreReviews = { checked = {}, sellers = F.Sellers.revision or 0, gearOnly = gearOnly }
    end
    S.hot = type(saved.hot) == "table" and saved.hot or {}
    local deals, now = {}, clock()
    for _, d in ipairs(saved.deals or {}) do
        recoverDealPrice(market.history, S.last, d, now)
        -- A check from an earlier session says nothing about the lots now.
        for route in F.Deals.eachRoute(d) do
            route.verified, route.tried, route.provisional, route.rows = nil, nil, nil, nil
        end
        deals[#deals + 1] = F.Deals.restoreAllowed(d)
    end
    F.Deals.replace(deals, scope)
    trackDeposits(S.last)
    return true
end

-- An item not seen in a full scan (or a shared one) for 14 days is forgotten.
function S.stale(h, now)
    local seen = type(h) == "table"
            and math.max(h.scan and h.scan.at or 0, type(h.shared) == "table" and h.shared.at or 0)
        or 0
    -- A shared snapshot can contain only historical days when its latest scan did not see the
    -- item. Retain those observations for their normal lifetime without claiming a current price.
    local days = type(h) == "table" and type(h.days) == "table" and h.days
    local day = days and days[#days]
    if type(day) == "table" and U.finite(day.d) then
        seen = math.max(seen, day.d * 86400)
    end
    return now - seen > 14 * 86400
end

-- Item data arrived: an item of the last scan without a known vendor price may be a vendor deal.
function S.itemLoaded(id, slice)
    S.missing[id] = nil
    local job = S.job
    if job and (job.waitVendor and job.waitVendor[id] or job.waitGear and job.waitGear[id]) then
        job.loadedPrices = job.loadedPrices or {}
        job.loadedPrices[id] = true
    end
    local last = S.last
    if
        beforeScan
        and beforeScan.pendingDeposits
        and beforeScan.pendingDeposits[id]
        and beforeScan.scope == F.Engine.scope()
    then
        last = beforeScan
    end
    local list = last and last.waitVendor and last.waitVendor[id]
    local gear = last and last.waitGear and last.waitGear[id]
    local pending = last and last.pendingDeposits and last.pendingDeposits[id]
    if not (list or pending or gear) or last.scope ~= F.Engine.scope() then
        return
    end
    if last.checkDeposits then
        last.checkDeposits[id] = nil
    end
    local vendor = F.AH.vendorPrice(id)
    local clientPrice = F.AH.clientVendorPrice(id)
    local known = clientPrice or F.AH.vendorKnown(id)
    if not vendor and not known then
        return
    end
    if pending and known then
        last.pendingDeposits[id] = nil
        for key in pairs(pending) do
            if not (last.purchased and last.purchased[key]) then
                local flip, reset = F.Deals.priceDeposits(key, clientPrice, vendor, last, slice)
                if flip then
                    depositRejection(last, flip, false)
                end
                if reset then
                    depositRejection(last, reset, true)
                end
            end
        end
    end
    if gear and last.groups and U.itemInfo(id) then
        last.waitGear[id] = nil
        for key in pairs(gear) do
            if not (last.purchased and last.purchased[key] or last.unread and last.unread[id]) then
                local g = last.checkedGroups and last.checkedGroups[key] or last.groups[key]
                F.Deals.lateDisenchant(g, last)
            end
        end
    end
    if not list then
        return
    end
    last.waitVendor[id] = nil
    if not vendor then
        return
    end
    last.stats.vendorKnown = last.stats.vendorKnown + #list
    for _, waiting in ipairs(list) do
        local key = waiting.key
        local original = last.groups and last.groups[key]
        local g = last.checkedGroups and last.checkedGroups[key]
            or original and original.rows[1] == waiting.rows[1] and original
            or waiting
        if g.rows[1] and g.rows[1].unit < vendor and not (last.purchased and last.purchased[key]) then
            local why = {}
            local deal, reason = F.Deals.lateVendor(g, vendor, last.at, why, last.reviews)
            vendorResult(last.stats, deal, reason, why)
            local old = F.Deals.get(key, "all")
            if deal and not (old and (old.verified or old.provisional or old.quick)) then
                F.Deals.addVendor(old, deal, last.scope)
            end
        end
    end
end

-- Progress for the status bar: text key, done, total.
function S.progress()
    local j = S.job
    if not j then
        return nil
    end
    if j.state == "waiting" then
        return "scan_waiting", math.floor(clock() - (j.waitFrom or j.at)), S.ANSWER_WAIT
    elseif j.state == "reading" then
        return "scan_reading", j.index, j.total
    elseif j.state == "recovering" or j.state == "unread" then
        return "scan_recovering", j.total - (j.waitLeft or #j.deferred), j.total
    end
    return "scan_finishing", j.cursor - 1, #j.order
end
