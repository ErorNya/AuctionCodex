-- Found deals and their exact verification. A deal from the full scan is only a lead: before it
-- can be bought, an exact search reads the item's current listings and the deal is evaluated
-- again with them. Searches run one at a time; explicit batches may use the faster server gate.
local F = ForeverFlip
local U = F.Util
local D = {}
F.Deals = D

D.list = {} -- deals of the current scope, best first
D.byName = {} -- item IDs whose plain search got no answer: searched by name instead
-- Seconds a verification stays valid for buying. A lot's buyout never changes: one bought by someone
-- meanwhile only makes the purchase fail, for nothing. 2 minutes was shorter than checking a page of
-- gear deals (a browse by name, then each version), so the first ones went back to "check again".
D.FRESH = 300
-- Seconds a selected, checked deal holds background searches back, counted from its selection or
-- its check, whichever is later: long enough to press Buy, short enough that Check all never looks
-- stuck behind a deal the player only looked at (120 seconds did, in game; 15 seconds still
-- stopped Check all at every click on a row). Pointing at Buy holds it as long as it stays there.
D.SELECTED_HOLD = 3
-- New searches in a rolling minute at most; the server's throttle is the real pace.
D.PER_MINUTE = 200
-- Minimum gap for player requests, Check all and fast checks.
D.GAP = 0.2
-- Use the fast gap for the best candidates when the rolling minute has room.
-- Count all search starts, including clicks and batches, across browse rounds.
D.SNIPE_BURST = 20
D.SNIPE_GAP = 0.4
-- Total time spent waiting for sent replies across browse/versions/pages. Per-message
-- timeouts alone allow dozens of slow versions to monopolize the whole manual queue.
D.MAX_SEARCH_TIME = 30
-- Seconds without an answer before a search counts as unanswered: answers come within a second or
-- two, and WoW Forever never answers a search of an item nobody else sells. Check all's searches
-- give up sooner (they are sent once more at the end of the batch).
D.ANSWER_WAIT = 10
D.FAST_WAIT = 5
-- Check all on a deal page first asks for the lowest price of every item in one query (as the
-- sniper does, up to D.PRE_IDS items): an item nobody sells any more, or whose lowest price is at
-- or above what the deal sells for, is settled from that answer. Each of those waited for an
-- exact search the server never answers (WoW Forever), 35 deals took minutes. D.PRE_WAIT: seconds
-- the answer is waited for; without it every item gets its exact search as before.
D.PRE_IDS = 100
D.PRE_WAIT = 4
D.PRE_PAGES = 5
D.BULK_MIN = 40
D.BULK_LIVE = 10
D.BULK_RECOVERY = 40
-- The quick check: the deals listed are D.QUICK_AGE seconds old or more (a scan of an hour ago, the
-- auction house opened again) and nothing else is going on: the same one query for the lowest price
-- of every item takes out the deals nobody sells any more and those whose lowest price leaves no
-- profit. Check all removed them all at once the moment it was pressed; now they go first.
D.QUICK_AGE = 120
-- Checking the bags (Check all on My items): a full scan up to this old stands for the searches of
-- the items it did not see, and one item's search gets at most D.BAG_SEARCH_TIME seconds of waiting
-- (a gear item with many remembered versions nobody sells waited 5 s for each, up to 30 s).
D.BAG_SCAN_AGE = 2 * 3600
D.BAG_SEARCH_TIME = 12
-- A Check all that made no progress for D.STALL_GIVEUP seconds while nothing the player does holds
-- it (a full scan, a purchase, a post, another page) gives up its oldest item as "no answer" and
-- goes on: "Checking Bags: 14/15" stood for good in game. The trace says what held the item.
D.STALL_GIVEUP = 45
-- Trace (Log.trace): a Check all batch with no item finished for this many seconds is written down
-- with what every search and gate is doing, again each time as long as it stays stuck; a search
-- that took longer than D.SLOW_SEARCH seconds is kept among the slowest (Log.slow).
D.STALL_TRACE = 10
D.SLOW_SEARCH = 5
-- A deal check of gear reads only the item-key versions whose lowest price (any ending, a bid or
-- the player's own lot included) is at most D.VERSION_REACH times what the deal sells for: lots of
-- the others cannot change the deal, as a page past that price already ends a version's reading.
-- Every version waited ~0.65 s for the throttle: a gear row of 30 versions took 20 s of Check all.
-- A remembered list of D.VERSION_QUERY versions or more is priced first, all in one query, gear
-- or not. A remembered version sold out since gets no answer at all on WoW Forever: the last
-- vendor deals of Check all waited 13 s each on such a second version (10 items, 137 s), where the
-- price query costs one throttle wait (~0.7 s) and drops it.
D.VERSION_REACH = 1.2
D.VERSION_QUERY = 2
D.VERSION_WAIT = 3

local importedRate -- defined with the site rates below

local function clock()
    return F.Engine.clock()
end

local function settings()
    return F.db.settings
end

-- The money one deal may use (settings.spendShare of the money on hand); the crafting plan uses
-- the same.
function D.budget()
    local s = settings()
    return math.floor(F.Engine.wallet() * (s.spendShare or 0.8))
end

-- The money one item may hold in all, stock and new resale (settings.itemShare).
function D.itemBudget()
    return math.floor(F.Engine.wallet() * (settings().itemShare or 0.3))
end

-- One item may hold at most this share of the money (in stock plus the new purchase).
local function itemRoom(key)
    local p = F.Engine.char().positions[key]
    return math.max(0, D.itemBudget() - (p and p.cost or 0)), p and p.qty or 0
end

-- How far the scan estimate of sales is trusted for an item, from own results: stock bought a
-- day ago and not sold since halves it, three days quarter it.
function D.trust(key, now)
    local c = F.Engine.char()
    local named = c.stats[key] and c.stats[key].name or c.positions[key] and c.positions[key].name
    local rate = named and F.Trade.rate(named)
    local factor = rate and math.max(0.25, math.min(1, rate / 0.5)) or 1
    return factor * D.ownTrust(c, key, now)
end

function D.ownTrust(c, key, now)
    local p = c.positions[key]
    if not p or not p.since or p.qty <= 0 then
        return 1
    end
    local s = c.stats[key]
    if s and s.lastSale and s.lastSale >= p.since then
        return 1
    end
    local held = (now or clock()) - p.since
    if held > 3 * 86400 then
        return 0.25
    elseif held > 86400 then
        return 0.5
    end
    return 1
end

-- Price a resale may count on: the usual asking price, capped by what buyers really paid. An item
-- watched for an hour or more without one confirmed sale has none (nil, second value true): its
-- asking prices are not a price anyone pays.
local function resaleCap(market, history, cap)
    if cap and U.finite(market) then
        return math.min(market, cap)
    end
    if not cap and F.Market.watched(history) then
        return nil, true
    end
    return market or cap
end

function D.resaleCap(market, history)
    return resaleCap(market, history, F.Market.saleCap(history))
end

-- The day is the player's calendar day, as in Analytics: counted from UTC midnight, the limit came
-- back at 03:00 in Kyiv and a purchase at 02:30 counted toward the day before.
function D.medianSpent(now)
    now = now or clock()
    local from, to
    if F.Analytics and F.Analytics.dayStart then
        from, to = F.Analytics.dayStart(now)
    else
        from = math.floor(now / 86400) * 86400
        to = from + 86400
    end
    local spent = 0
    for _, e in ipairs(F.Engine.char().journal) do
        if e.kind == "buy" and e.strategy == "median" and (e.at or 0) >= from and (e.at or 0) < to then
            spent = spent + (e.amount or 0)
        end
    end
    return spent
end

-- Copper the resale below the median may still spend: the day's limit less today's
-- purchases, its share of the money on hand and, with `key`, the item's limit less the stock of it.
-- Never more than the ordinary budget (D.budget).
function D.medianRoom(key, now, slice)
    local s = settings()
    local wallet = F.Engine.wallet()
    -- One synchronous scan slice shares a journal total. Between frames purchases may settle.
    -- A live trade never supplies a slice and always reads the current journal.
    local spent = slice and slice.spent
    if not spent then
        spent = D.medianSpent(now)
        if slice then
            slice.spent = spent
        end
    end
    local room = math.min(
        D.budget(),
        math.floor((tonumber(s.medianDayGold) or 0) * 10000) - spent,
        math.floor(wallet * (tonumber(s.medianShare) or 0))
    )
    if key then
        local p = F.Engine.char().positions[key]
        room = math.min(room, math.floor((tonumber(s.medianItemGold) or 0) * 10000) - (p and p.cost or 0))
    end
    return math.max(0, room)
end

-- The market reset is off when its share of the gold or its day's gold is 0 (it has no switch).
function D.medianOff()
    local s = settings()
    return s.median == false or (tonumber(s.medianShare) or 0) <= 0 or (tonumber(s.medianDayGold) or 0) <= 0
end

local function evaluation(g, history, now, slice)
    local room, held = itemRoom(g.key)
    local saleCap = F.Market.saleCap(history)
    local cap, unsold = resaleCap(g.market, history, saleCap)
    local duration = F.Market.duration(g.key, nil, cap, slice)
    return {
        kind = g.kind,
        history = history,
        now = now or clock(),
        held = held,
        itemBudget = room,
        market = cap,
        saleCap = saleCap,
        noResale = unsold,
        trust = D.trust(g.key, now),
        rounds = F.Trade.rounds(g.key, now),
        depositVendor = F.AH.clientVendorPrice(g.id),
        deposit = F.AH.depositFn(g.id, g.kind, duration),
        duration = duration,
        settings = settings(),
        siteDemand = function(price)
            return D.siteDemand(g.key, history, price, now)
        end,
        siteSure = function(price, qty)
            return D.siteSure(g.key, price, qty, now)
        end,
    }
end

function D.evaluateMedian(g, history, now, ctx, slice)
    if D.medianOff() then
        return nil, "off"
    end
    if not ctx and F.Shopping.blocked(g.key) then
        return nil, "blocked"
    end
    ctx = ctx or evaluation(g, history, now, slice)
    if ctx.noResale then
        return nil, "not_selling"
    end
    -- Resale and median share the same lot, deposit and stock. Only resale uses the
    -- ordinary price cap. The median route uses Market.paidTop instead.
    ctx.market = nil
    ctx.budget = math.min(ctx.itemBudget, D.medianRoom(g.key, now, slice))
    if not ctx.buyRows then
        ctx.buyRows, ctx.excludedUnit = F.Sellers.buyRows(g.rows, g.kind, g.scope)
        ctx.allListings = g.rows
    end
    local median, why = F.Market.evaluateMedian(ctx.buyRows, ctx)
    F.Sellers.attach(median, ctx.buyRows, g.kind)
    return median, why
end

local function routeOf(d)
    return d.strategy == "median" and "median" or d.mode
end

D.routeOf = routeOf

function D.medianOf(d)
    return d and type(d.median) == "table" and d.median or nil
end

local function nextRoute(d, previous)
    if not previous then
        return d
    end
    if previous == d and d.alt then
        return d.alt
    end
    local reset = D.medianOf(d)
    if reset and (previous == d or previous == d.alt) then
        return reset
    end
    if d.others then
        if previous == d or previous == d.alt or previous == reset then
            return d.others[1]
        end
        for i, route in ipairs(d.others) do
            if previous == route then
                return d.others[i + 1]
            end
        end
    end
end

function D.eachRoute(d)
    return nextRoute, d
end

function D.route(d, mode)
    if not d or not mode or mode == "all" or routeOf(d) == mode then
        return d
    end
    if mode == "median" then
        return D.medianOf(d)
    end
    if d.alt and routeOf(d.alt) == mode then
        return d.alt
    end
    if d.others then
        for _, other in ipairs(d.others) do
            if routeOf(other) == mode then
                return other
            end
        end
    end
    return nil
end

local function extra(d, route)
    if route and route ~= d then
        d.others = d.others or {}
        d.others[#d.others + 1] = route
    end
end

local function compose(ordinary, shop, de, reset)
    local lead = shop and (shop.order or shop.transfer) and shop or ordinary or shop
    if de and (not lead or not de.keep and lead.mode ~= "shop" and de.profit > lead.profit) then
        lead = de
    end
    if not lead then
        return reset
    end
    if ordinary and ordinary ~= lead then
        extra(lead, ordinary)
        extra(lead, ordinary.alt)
        ordinary.alt = nil
    end
    extra(lead, shop)
    extra(lead, de)
    lead.median = reset
    return lead
end

local function finishRoute(d, g, vendor, now, rows, ctx)
    d.key, d.kind, d.id, d.link = g.key, g.kind, g.id, g.link
    d.market, d.vendor, d.found = g.market, vendor, now or clock()
    if d.mode == "flip" and ctx and not ctx.deposit and not ctx.depositVendor and not F.AH.vendorKnown(g.id) then
        d.pendingDeposit = ctx.duration
    end
    if d.mode == "vendor" then
        d.vendorHow = select(2, F.AH.vendorPrice(g.id))
    end
    if rows then
        F.Sellers.attach(d, rows, g.kind)
    end
end

function D.reviewIndex()
    return { vendor = {}, flip = {}, disenchant = {} }
end

local function clearReviews(reviews, key)
    local changed
    for _, rows in pairs(reviews) do
        if rows[key] then
            rows[key], changed = nil, true
        end
    end
    return changed
end

-- A small positive margin is a lead, never an automatic purchase. Keep the
-- leave-lots preference and the seller-filtered prefix even for a manual review.
local function vendorLead(reason, g, vendor, now, rows)
    if
        (reason ~= "unit" and reason ~= "total" and reason ~= "roi")
        or not vendor
        or F.AH.refusedByMerchant({ itemID = g.id })
    then
        return
    end
    local s = settings()
    local preview = F.Market.evaluate(rows, {
        kind = g.kind,
        vendor = vendor,
        vendorOnly = true,
        vendorBudget = math.huge,
        settings = {
            vendorMinProfit = reason == "unit" and 1 or s.vendorMinProfit,
            leaveLots = s.leaveLots,
            vendorMinDeal = 0,
            vendorMinROI = 0,
        },
    })
    if preview and preview.profit > 0 then
        finishRoute(preview, g, vendor, now, rows)
        return preview
    end
end

local function reviewVendor(reviews, reason, g, vendor, now, rows)
    local preview = vendorLead(reason, g, vendor, now, rows)
    reviews.vendor[g.key] = preview
    if preview then
        preview.review = reason
        preview.offer, preview.lots = nil, nil
    end
end

local function disenchantRoute(g, rows, vendor, now, ctx, slice)
    if g.kind ~= "gear" or not F.Disenchant.active() then
        return
    end
    local de, preview, missing = F.Disenchant.evaluate(rows, g.id, ctx.budget)
    local reviews = slice and slice.reviews
    if missing and slice and slice.waitGear then
        -- A cached vendor price says nothing about item level or quality.
        local keys = slice.waitGear[g.id]
        if not keys then
            keys = {}
            slice.waitGear[g.id] = keys
            F.AH.requestItem(g.id)
        end
        keys[g.key] = true
    end
    local offer = de or preview
    if offer then
        local keep = F.Disenchant.sellValue(g.id, g.kind, g.key, vendor, ctx.usual)
        if keep and U.finite(offer.exit) and keep >= offer.exit then
            offer.keep = keep
        end
    end
    if preview and reviews then
        finishRoute(preview, g, vendor, now, rows, ctx)
        preview.lots = nil
        reviews.disenchant = reviews.disenchant or {}
        reviews.disenchant[g.key] = preview
    end
    return de
end

function D.evaluate(g, vendor, history, now, slice)
    local reviews = slice and slice.reviews
    if reviews then
        slice.hadReview = clearReviews(reviews, g.key)
    end
    local why = slice and slice.why
    if why then
        why.vendor, why.resale = nil, nil
    end
    if F.Shopping.blocked(g.key) then
        return nil, "blocked"
    end
    local ctx = evaluation(g, history, now, slice)
    ctx.vendor, ctx.vendorBudget = vendor, F.Engine.wallet()
    ctx.budget = D.budget()
    -- Use the same price and posting limit as Sell.
    ctx.usual = F.Market.usual(history) or g.market
    ctx.limit, ctx.undercut = F.Trade.postLimit(ctx.usual), F.Trade.undercut
    local rows, excludedUnit = F.Sellers.buyRows(g.rows, g.kind, g.scope)
    if #rows == 0 and excludedUnit then
        return nil, "blocked", "blocked"
    end
    ctx.buyRows, ctx.allListings, ctx.excludedUnit = rows, g.rows, excludedUnit
    if why and vendor and excludedUnit and excludedUnit < vendor and rows[1] and rows[1].unit >= vendor then
        why.vendor = "blocked"
    end
    local deal, reason = F.Market.evaluate(rows, ctx, why)
    if reviews and why then
        if why.vendor then
            reviewVendor(reviews, why.vendor, g, vendor, now, rows)
        end
        if why.resale == "collecting" then
            local preview = F.Market.listingLead(rows, ctx)
            if preview then
                finishRoute(preview, g, vendor, now, rows, ctx)
                preview.lots = nil
                reviews.flip[g.key] = preview
            end
        end
    end
    local de = disenchantRoute(g, rows, vendor, now, ctx, slice)
    if slice and slice.reviewsOnly then
        return
    end
    if D.route(deal, "vendor") and F.AH.refusedByMerchant({ itemID = g.id }) then
        if deal.mode == "vendor" then
            deal = deal.alt
        else
            deal.alt = nil
        end
        reason = "refused"
    end
    local shop = F.Shopping.evaluate(rows, g.key, ctx.budget)
    local median, medianWhy = D.evaluateMedian(g, history, now, ctx, slice)
    local lead = compose(deal, shop, de, median)
    if not lead then
        return nil, reason, medianWhy
    end
    for route in D.eachRoute(lead) do
        finishRoute(route, g, vendor, now, route ~= median and rows or nil, ctx)
    end
    return lead, nil, medianWhy
end

local function regroup(d, flip, vendor, shop, de, reset)
    if d then
        d.alt, d.others = nil, nil
        if routeOf(d) ~= "median" then
            d.median = nil
        end
    end
    local lead = vendor or flip
    if flip and vendor then
        if flip.profit > vendor.profit then
            lead, flip.alt = flip, vendor
        else
            vendor.alt = flip
        end
    end
    return compose(lead, shop, de, reset)
end

local function priceDeposit(d, clientPrice, vendor, slice)
    if
        not d
        or d.vendor and not d.pendingDeposit
        or not U.finite(d.risk)
        or not U.finite(d.cost)
        or d.cost <= 0
        or not U.finite(d.qty)
        or not U.finite(d.profit)
    then
        return d
    end
    local market = F.Market
    local duration = d.pendingDeposit or market.duration(d.key, nil, d.market, slice)
    local deposit = F.AH.depositFn(d.id, d.kind, duration)
    local risk = market.depositRisk(d.kind, clientPrice, d.qty, deposit, duration)
    local extraRisk = risk - d.risk
    local pending = d.pendingDeposit
    d.vendor, d.pendingDeposit = vendor, nil
    if extraRisk <= 0 then
        return d, pending ~= nil
    end
    local op = F.Trade.op
    if op and op.key == d.key and op.route == routeOf(d) then
        F.Trade.cancel()
    end
    d.risk, d.profit, d.verified = risk, d.profit - extraRisk, nil
    d.roi = d.profit / d.cost
    if d.ev then
        d.ev = d.ev - extraRisk
    end
    if d.expected then
        d.expected = d.expected - extraRisk
    end
    local limits = market.thresholds(settings())
    if
        d.profit > 0
        and d.profit >= limits.minProfit
        and d.roi >= limits.minROI
        and not (d.strategy == "median" and d.ev and d.ev <= 0)
    then
        return d, true
    end
    return nil, true
end

function D.priceDeposits(key, clientPrice, vendor, last, slice)
    local reviews = last.reviews and last.reviews.flip
    if reviews and reviews[key] then
        reviews[key] = priceDeposit(reviews[key], clientPrice, vendor, slice)
        F.Engine.changed()
    end
    local d = D.get(key, "all")
    if not d then
        return
    end
    local oldFlip, oldReset = D.route(d, "flip"), D.route(d, "median")
    local flip, changed = priceDeposit(oldFlip, clientPrice, vendor, slice)
    local reset, resetChanged = priceDeposit(oldReset, clientPrice, vendor, slice)
    if changed or resetChanged then
        local lead = regroup(d, flip, D.route(d, "vendor"), D.route(d, "shop"), D.route(d, "disenchant"), reset)
        if lead then
            D.add(lead, last.scope)
        else
            D.remove(key)
        end
        return not flip and oldFlip or nil, not reset and oldReset or nil
    end
end

local function changeRoute(d, mode, replacement)
    local vendor, shop, de = D.route(d, "vendor"), D.route(d, "shop"), D.route(d, "disenchant")
    if mode == "vendor" then
        vendor = replacement
    elseif mode == "shop" then
        shop = replacement
    elseif mode == "disenchant" then
        de = replacement
    end
    return regroup(d, D.route(d, "flip"), vendor, shop, de, D.route(d, "median"))
end

function D.lateVendor(g, vendor, now, why, reviews)
    if F.Shopping.blocked(g.key) or F.AH.refusedByMerchant({ itemID = g.id }) then
        return nil, "blocked"
    end
    local rows, excluded = F.Sellers.buyRows(g.rows, g.kind, g.scope)
    if excluded and (not rows[1] or rows[1].unit >= vendor) then
        return nil, "blocked"
    end
    local deal, reason = F.Market.evaluate(rows, {
        kind = g.kind,
        settings = settings(),
        vendor = vendor,
        vendorOnly = true,
        vendorBudget = F.Engine.wallet(),
    }, why)
    if reviews then
        reviewVendor(reviews, why.vendor, g, vendor, now, rows)
    end
    if deal then
        finishRoute(deal, g, vendor, now, rows)
    end
    return deal, reason
end

function D.addVendor(old, vendor, scope)
    if scope == D.scope and F.Sellers.allowed(vendor, scope) then
        D.add(changeRoute(old, "vendor", vendor), scope)
    end
end

-- Revisit only the gear route. Item data can arrive after the scan or a newer exact check.
-- A saved scan can supply a review row, never a new purchase route.
function D.lateDisenchant(g, last, recovered)
    if not g or g.kind ~= "gear" or not g.rows[1] or F.Shopping.blocked(g.key) then
        return
    end
    local old = D.get(g.key, "all")
    if old and (old.verified or old.provisional or old.quick or D.route(old, "disenchant")) then
        return
    end
    local vendor = F.AH.vendorPrice(g.id)
    local rows = F.Sellers.buyRows(g.rows, g.kind, last.scope)
    local ctx = { budget = D.budget(), usual = D.usualOf(g.key) or g.market }
    local de = disenchantRoute(g, rows, vendor, last.at, ctx, last)
    local preview = last.reviews and last.reviews.disenchant and last.reviews.disenchant[g.key]
    if recovered then
        if preview then
            preview.recovered = true
        end
    elseif de then
        finishRoute(de, g, vendor, last.at, rows)
        D.add(changeRoute(old, "disenchant", de), last.scope)
    elseif preview then
        F.Engine.changed()
    end
end

local function dropRoute(index, mode)
    local lead = changeRoute(D.list[index], mode)
    if lead then
        D.list[index] = lead
    else
        table.remove(D.list, index)
    end
end

function D.removeShop(key, transfer)
    for i, d in ipairs(D.list) do
        if d.key == key then
            local shop = D.route(d, "shop")
            if shop and not shop.order and not shop.plan and (shop.transfer or false) == (transfer or false) then
                dropRoute(i, "shop")
            end
            return
        end
    end
end

function D.refused(id, mode)
    mode = mode or "vendor"
    local dropped = false
    local reviews = F.Scan.last and F.Scan.last.reviews
    for k, d in pairs(reviews and reviews[mode] or {}) do
        if d.id == id then
            reviews[mode][k], dropped = nil, true
        end
    end
    for i = #D.list, 1, -1 do
        local d = D.list[i]
        if d.id == id and D.route(d, mode) then
            dropRoute(i, mode)
            dropped = true
        end
    end
    if dropped then
        F.Engine.changed()
    end
end

-- A saved scan in a second house can predate a refusal learned elsewhere.
-- Keep any independent route, but do not revive the rejected one on login.
function D.restoreAllowed(d)
    if D.route(d, "vendor") and F.AH.refusedByMerchant(d) then
        d = changeRoute(d, "vendor")
    end
    if d and D.route(d, "disenchant") and F.Disenchant.refuses(d.id) then
        d = changeRoute(d, "disenchant")
    end
    return d
end

-- How sure a deal is to pay back at its Sells at price (0 to 1, Market.confidence), and the parts
-- of it: a vendor deal is sure (a merchant pays at once); a resale is reckoned from its sales.
D.SURE_KEEP = 30
D.sureCache = {}
function D.sure(d, now)
    if not d then
        return nil
    end
    if d.mode == "vendor" then
        return 1
    end
    if d.mode ~= "flip" or not U.finite(d.exit) then
        return nil
    end
    return D.sureAt(d.key, d.exit, now)
end

-- The units a deal leaves to sell: a resale's units plus those of it already held; otherwise the
-- units in the bags (at least one).
function D.sellQty(d, key)
    if d and d.mode == "flip" then
        local p = F.Engine.char().positions[d.key]
        return (d.qty or 1) + (p and p.qty or 0)
    end
    local ok, n = pcall(F.Trade.bagCount, key or (d and d.key))
    return math.max(1, ok and tonumber(n) or 1)
end

-- Sure of an item at a price: the chance a lot listed at that price sells within M.SURE_HOURS. One
-- number for an item and a price on every page, whatever the quantity: how many sell is Est./day's
-- to say. Kept
-- D.SURE_KEEP seconds; it changes with the sales data and with the lots of the last scan, which are
-- the queue in front of the price (Market.listedBelow). D.sureRange reads the same entry.
function D.sureAt(key, price, now)
    if not key or not U.finite(price) or price <= 0 then
        return nil
    end
    now = now or clock()
    local scope = F.Engine.scope()
    local h = F.Data.market(F.db, scope).history[key]
    local sales = h and h.sales
    local data = sales and (sales.pairs or 0) > 0 and sales or h and h.flow
    local daily = h and F.Market.dailySales(h, now)
    local at = data and data.at
    local watched = data and (data.watched or data.hours)
    local last = data and data.log and data.log[#data.log]
    local rounds = F.Trade.rounds(key, now)
    local cuts = sales and sales.cuts
    local war = F.Market.priceWar(h, now, rounds)
    local lots, lotsAt = h and h.lots, h and h.lotsAt
    local site = h and h.community
    local slots = D.sureCache[key]
    if
        not slots
        or slots.scope ~= scope
        or slots.site ~= site
        or slots.quote ~= (h and h.shared)
        or slots.data ~= data
        or slots.at ~= at
        or slots.watched ~= watched
        or slots.last ~= last
        or slots.cuts ~= cuts
        or slots.war ~= war
        or slots.lots ~= lots
        or slots.lotsAt ~= lotsAt
        or slots.dailyAt ~= (daily and daily.at)
        or slots.dailyUnits ~= (daily and daily.units)
        or slots.dailyDays ~= (daily and daily.days)
    then
        slots = {
            scope = scope,
            data = data,
            at = at,
            watched = watched,
            last = last,
            cuts = cuts,
            war = war,
            lots = lots,
            lotsAt = lotsAt,
            site = site,
            quote = h and h.shared,
            dailyAt = daily and daily.at,
            dailyUnits = daily and daily.units,
            dailyDays = daily and daily.days,
            prices = {},
        }
        D.sureCache[key] = slots
    end
    local c = slots.prices[price]
    if c and now >= c.at and now - c.at < D.SURE_KEEP then
        return c.sure, c.parts
    end
    -- The site's rate, when there is one, is the prior of the item's own sales (Market.confidence).
    local siteRate, siteAt, siteHours = importedRate(key, h, price, now)
    local prior = siteRate
    if siteAt and now - siteAt > 3 * 3600 and U.finite(at) and now - at <= 3 * 3600 then
        prior = nil
    end
    if daily and U.finite(daily.perDay) and daily.perDay > 0 then
        if U.finite(prior) and prior > 0 and U.finite(siteHours) and siteHours > 0 then
            prior = (prior * siteHours + daily.perDay * daily.hours) / (siteHours + daily.hours)
        else
            prior = daily.perDay
        end
    end
    local sure, parts = F.Market.confidence(h, price, 1, now, D.trust(key, now), nil, rounds, prior)
    if not U.finite(sure) and daily and daily.perDay > 0 then
        sure, parts = F.Market.rateConfidence(h, daily.perDay, daily.hours, price, 1, now, daily.at, D.trust(key, now))
        if parts then
            parts.daily = true
            parts.site = U.finite(siteRate) and siteAt or nil
        end
    end
    for old, entry in pairs(slots.prices) do
        if now < entry.at or now - entry.at >= D.SURE_KEEP then
            slots.prices[old] = nil
        end
    end
    slots.prices[price] = { at = now, sure = sure, parts = parts }
    return sure, parts
end

-- Sure with its 80% limits (Market.sureLimits), kept in the same entry as the Sure of that
-- price. Returns sure, low, high; nil when there is no Sure.
function D.sureRange(key, price, now)
    now = now or clock()
    local sure = D.sureAt(key, price, now)
    if not U.finite(sure) then
        return nil
    end
    local scope = F.Engine.scope()
    local h = F.Data.market(F.db, scope).history[key]
    local c = D.sureCache[key].prices[price]
    if c.low == nil then
        local _, low, high = F.Market.sureLimits(h, price, 1, now, D.trust(key, now), F.Trade.rounds(key, now))
        c.low, c.high = low or sure, high or sure
    end
    return sure, c.low, c.high
end

-- Est./day and Sure of a gear ending from the item's other endings, each at its own usual price:
-- { perDay (the endings' average), sure (their median), n (endings counted) }, or nil (not gear,
-- or no other ending with sales data). An approximation: the pages show it greyed with "~".
D.siblingCache = {}
D.PEER_SAMPLE = 200
local LOG_TWO = math.log(2)
local function collectPeer(bands, items, key, h, now)
    local usual = F.Market.usual(h)
    if not U.finite(usual) or usual <= 0 then
        return
    end
    local sale = F.Market.saleability(h, usual, now)
    if not sale.known or not U.finite(sale.perDay) or U.otherLanguage(key) then
        return
    end
    local sure = F.Market.confidence(h, usual, 1, now)
    local id = tonumber(key:match("^g:(%d+):"))
    if id then
        local siblings = items[id] or {}
        siblings[#siblings + 1] = { key = key, perDay = sale.perDay, sure = sure }
        items[id] = siblings
    end
    local band = math.floor(math.log(usual) / LOG_TWO + 0.5)
    for i = band - 1, band + 1 do
        local group = bands[i]
        if (not group or group.n < D.PEER_SAMPLE) and usual >= 2 ^ (i - 1) and usual <= 2 ^ (i + 1) then
            if not group then
                group = { perDay = 0, n = 0, peers = true }
                bands[i] = group
            end
            group.perDay = group.perDay + sale.perDay
            group.n = group.n + 1
            if U.finite(sure) then
                group[#group + 1] = sure
            end
        end
    end
end

local peers
local function readPeers(job)
    local limit = debugprofilestop and debugprofilestop() + F.Engine.workSlice(2)
    local keys = job.keys
    local stop = not limit and job.cursor + 300
    while job.cursor <= #keys do
        local key = keys[job.cursor]
        job.cursor = job.cursor + 1
        collectPeer(job.bands, job.items, key, job.history[key], job.at)
        if stop and job.cursor >= stop or limit and job.cursor % 16 == 0 and debugprofilestop() >= limit then
            return
        end
    end
    for i, group in pairs(job.bands) do
        table.sort(group)
        job.bands[i] = {
            perDay = group.perDay / group.n,
            sure = group[math.ceil(#group / 2)],
            n = group.n,
            peers = true,
        }
    end
    job.keys = nil
    D.siblingCache = {}
end

local function gearEstimates(now)
    now = now or clock()
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local stamp = F.Scan.last and F.Scan.last.at
    local shared = F.Share and F.Share.received and F.Share.received[1]
    local importing = F.Raw and F.Raw.job ~= nil
    if
        not peers
        or peers.history ~= history
        or peers.stamp ~= stamp
        or peers.shared ~= shared
        or peers.importing ~= importing
        or now < peers.at
        or not peers.keys and now - peers.at >= 600
    then
        local keys = {}
        for key in pairs(history) do
            if type(key) == "string" and key:sub(1, 2) == "g:" then
                keys[#keys + 1] = key
            end
        end
        peers = {
            history = history,
            stamp = stamp,
            shared = shared,
            importing = importing,
            at = now,
            keys = keys,
            cursor = 1,
            items = {},
            bands = {},
        }
        readPeers(peers)
    end
    if not peers.keys then
        return peers
    end
end

function D.siblingEstimate(key, now)
    if type(key) ~= "string" or key:sub(1, 2) ~= "g:" or not F.db then
        return nil
    end
    now = now or clock()
    local data = gearEstimates(now)
    if not data then
        return nil
    end
    local c = D.siblingCache[key]
    if c and now >= c.at and now - c.at < D.SURE_KEEP then
        return c.value or nil
    end
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    local perDay, n, sures = 0, 0, {}
    for _, entry in ipairs(data.items[item.id] or {}) do
        if entry.key ~= key then
            perDay, n = perDay + entry.perDay, n + 1
            if U.finite(entry.sure) then
                sures[#sures + 1] = entry.sure
            end
        end
    end
    local value
    if n > 0 then
        table.sort(sures)
        value = { perDay = perDay / n, sure = sures[math.ceil(#sures / 2)], n = n }
    else
        local price = F.Market.usual(data.history[key])
        value = U.finite(price) and price > 0 and data.bands[math.floor(math.log(price) / LOG_TWO + 0.5)] or false
    end
    D.siblingCache[key] = { at = now, value = value }
    return value or nil
end

function D.peerEstimate(price, now)
    local data = gearEstimates(now)
    return data and data.bands[math.floor(math.log(price) / LOG_TWO + 0.5)] or nil
end

-- Plain items and commodities: the cells of Market.peerCell over the house's history, built once
-- per scan. cells[type .. price band .. ":" .. listed band] = { sum, n } of Market.peerValue at
-- each item's usual price; own[key] = the item's own value, left out of its similar items.
local peerCells, peerOwn, peerCellsStamp, peerCellsOf
local function itemPeerCells(history)
    local last = F.Scan.last
    local stamp = last and last.at or 0
    if peerCellsOf ~= history or peerCellsStamp ~= stamp then
        peerCells, peerOwn, peerCellsStamp, peerCellsOf = {}, {}, stamp, history
        local M = F.Market
        for k, h in pairs(history) do
            local tag = type(k) == "string" and k:sub(1, 2)
            if tag == "c:" or tag == "i:" then
                local usual = M.usual(h)
                local d = U.finite(usual) and usual > 0 and M.lotDemand(h, usual)
                if d then
                    local band, listed = M.peerCell(h, usual)
                    local cell = tag .. band .. ":" .. listed
                    local c = peerCells[cell] or { sum = 0, n = 0 }
                    local v = M.peerValue(d.perDay)
                    c.sum, c.n = c.sum + v, c.n + 1
                    peerCells[cell], peerOwn[k] = c, v
                end
            end
        end
    end
    return peerCells, peerOwn
end

-- Units a day of the items similar to a plain item or commodity (Market.peerCell), at their usual
-- prices, and how many there are; nil for gear, without a usual price or with too few of them.
-- `history` defaults to the scope's.
function D.peerRate(key, h, history)
    local tag = type(key) == "string" and key:sub(1, 2)
    if (tag ~= "c:" and tag ~= "i:") or not F.db and not history then
        return nil
    end
    history = history or F.Data.market(F.db, F.Engine.scope()).history
    local band, listed = F.Market.peerCell(h, F.Market.usual(h))
    if not band then
        return nil
    end
    local cells, own = itemPeerCells(history)
    local sum, n = 0, 0
    for b = band - 1, band + 1 do
        for l = listed - 1, listed + 1 do
            local c = cells[tag .. b .. ":" .. l]
            if c then
                sum, n = sum + c.sum, n + c.n
            end
        end
    end
    if own[key] then
        sum, n = sum - own[key], n - 1
    end
    local rate = F.Market.peerRate(sum, n)
    return rate, rate and n or nil
end

-- A site estimate belongs to one exact item in one auction house. A stale
-- view can still hold the previous house's history while the UI switches.
-- Cross-house comparisons explicitly supply their destination history.
function importedRate(key, h, price, now, history, scope)
    if type(h) ~= "table" then
        return nil
    end
    scope = scope or F.Engine.scope()
    local market = F.db and F.db.markets[scope]
    history = history or market and market.history
    local q = market and market.history == history and F.Raw.siteQuote(scope, key, h, now)
    if q then
        local factor = U.finite(price) and price > q.m and q.m / price or 1
        if
            U.finite(q.perDay)
            and q.perDay >= 0
            and U.finite(q.sure)
            and q.sure >= 0
            and q.sure <= 1
            and U.finite(q.hours)
            and q.hours > 0
        then
            return q.perDay * factor, q.at, q.hours, q.sure * factor, q
        end
        -- A legacy pack can have a month of sales but too few recent hours.
        if not D.communityRate(h, price, now) then
            local daily = F.Market.dailySales(h, now, nil, true)
            if daily then
                return daily.perDay * factor, q.at, daily.hours, nil, q
            end
        end
    end
    local c = h.community
    if type(c) ~= "table" then
        return nil
    end
    if
        c.at ~= nil
        and (not history or history[key] ~= h or not market or history ~= market.history or market.siteAt ~= c.at)
    then
        return nil
    end
    return D.communityRate(h, price, now), c.at, c.h, nil, c
end

-- Keep the volume cap tied to measured listings. A display estimate alone cannot qualify a buy.
function D.siteDemand(key, h, price, now)
    now = now or clock()
    local rate, at, hours, _, source = importedRate(key, h, price, now)
    if not rate or not U.finite(hours) or hours <= 0 or not source then
        return nil
    end
    -- A month of daily records is useful for a displayed estimate and Sure,
    -- but it is not a recent listing-pair check that can qualify a purchase.
    if not U.finite(source.perDay) and not U.finite(source.s) then
        return nil
    end
    local sold = U.finite(source.s) and source.s * D.COMMUNITY_SHARE or rate * hours / 24
    return {
        pairs = hours >= 24 and 2 or 1,
        perDay = rate,
        sold = math.max(0, sold),
        hours = hours,
        at = at,
        site = true,
    }
end

-- Est./day of an item at `price` (Market.saleability), the one figure the Deals column, the deal
-- detail, Check Sure and the tooltip show. A plain item or commodity with lots watched leans on
-- similar items (D.peerRate, Market.withPeers) always: their weight fades as its own hours add up.
-- Above its usual price their rate counts less, in proportion, and it never goes past what the
-- item's own sales allow (their upper 80% limit). While the item's own sample is thin
-- (Market.quality not reliable), gear leans on its other endings or on gear of about its price
-- (D.siblingEstimate) instead of on none: one scan pair read 0 a day for gear whose kind sells
-- every day. The more hours its own lots were watched, the less the others count
-- (Market.withPrior). `history` (optional) is the scope's history.
function D.saleability(key, h, price, now, history)
    now = now or clock()
    local sale = F.Market.saleability(h, price, now)
    local own = sale.known and U.finite(sale.perDay) and F.Market.lotDemand(h, price)
    local peer, n
    if own then
        peer, n = D.peerRate(key, h, history)
    end
    if peer then
        -- Never past the upper 80% limit of the item's own sales: a commodity in a busy cell read
        -- 9 a day after 7 hours with none sold.
        local _, high = F.Market.rateRange(own.sold, own.hours)
        peer = math.min(peer * math.min(1, F.Market.usual(h) / price), high or peer)
        sale.perDay = F.Market.withPeers(own.sold, own.hours, peer)
        sale.prior, sale.priorN, sale.priorPeers = peer, n, true
    elseif sale.known and U.finite(sale.perDay) then
        local q = F.Market.quality(h, price, now)
        if not q.reliable then
            local other = D.siblingEstimate(key, now)
            local community, siteAt = importedRate(key, h, price, now, history)
            if other and U.finite(other.perDay) and other.perDay > 0 then
                sale.perDay = F.Market.withPrior(sale.perDay, sale.hours, other.perDay)
                sale.prior, sale.priorN, sale.priorPeers = other.perDay, other.n, other.peers
            elseif community and not (siteAt and now - siteAt > 3 * 3600 and not sale.stale) then
                -- Vanished listings also include cancellations. Use them only
                -- as a prior, bounded by the local sample's upper 80% limit.
                local observed = own or F.Market.demandAt(h, price)
                local _, high = F.Market.rateRange(observed.sold, observed.hours)
                community = math.min(community, high)
                sale.perDay = math.min(high, F.Market.withPrior(sale.perDay, sale.hours, community))
                sale.prior, sale.priorCommunity = community, true
                sale.siteAt = siteAt
                if siteAt then
                    -- Keep the local timestamp for the source-specific tooltip.
                    -- A combined value is only as current as its older input.
                    sale.age = math.max(sale.age or 0, now - siteAt)
                    sale.stale = sale.age > 3 * 3600
                end
            end
        end
    end
    return sale
end

-- Units a day the community's scans saw leave the item's listings (h.community = { s, h }: units
-- gone between scans in a row and the hours they covered, Raw.importCommunity). Half of them count:
-- a lot that vanished may have been cancelled or expired. Nil under 2 hours watched; never more
-- than at the usual price when asked for a dearer one.
D.COMMUNITY_SHARE, D.COMMUNITY_HOURS = 0.5, 2
function D.communityRate(h, price, now)
    local c = type(h) == "table" and h.community
    if type(c) ~= "table" or not U.finite(c.s) or not U.finite(c.h) or c.h < D.COMMUNITY_HOURS then
        return nil
    end
    now = now or clock()
    if c.at ~= nil and (not U.finite(c.at) or now - c.at > F.Share.MAX_AGE or c.at - now > F.Share.FUTURE) then
        return nil
    end
    local rate = c.s / c.h * 24 * D.COMMUNITY_SHARE
    local usual = F.Market.usual(h)
    if U.finite(usual) and U.finite(price) and price > usual and price > 0 then
        rate = rate * usual / price
    end
    return rate > 0 and rate or nil
end

-- A plain item or commodity with no sales figure of its own: the units a day of similar items
-- (D.peerRate), less above its usual price, read as a Sure over D.PEER_HOURS of watching. Many
-- deals showed "-" under Est./day and Sure; this fills them, greyed with "~" as an approximation.
D.PEER_HOURS = 24
D.itemPeerCache = {}
local function itemPeerEstimate(key, price, qty, now)
    local slots = D.itemPeerCache[key]
    local hit = slots and slots[price]
    if hit and now >= hit.at and now - hit.at < D.SURE_KEEP then
        return hit.value or nil
    end
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local rate, n = D.peerRate(key, h)
    local value = false
    if U.finite(rate) and rate > 0 then
        local usual = F.Market.usual(h)
        if U.finite(usual) and usual > 0 and price > usual then
            rate = rate * usual / price
        end
        local sure = F.Market.rateConfidence(h, rate, D.PEER_HOURS, price, qty, now, nil, D.trust(key, now))
        value = { perDay = rate, sure = sure, n = n, peers = true }
    end
    slots = slots or {}
    slots[price] = { at = now, value = value }
    D.itemPeerCache[key] = slots
    return value or nil
end

-- The last resort when no sale of the item or of similar items was measured: the falls of its
-- listed count (Market.listingFalls), the part of them that were sales taken from the commodities
-- of few listings whose units sold are known. Falls count expiries too, so the share stays at most
-- 1; with too few such commodities it is D.CHURN_SHARE. Built once a scan.
D.CHURN_SHARE, D.CHURN_SAMPLE, D.CHURN_LISTED = 0.5, 400, 50
D.churnCache = {}
local churnShare
function D.churnShare(history, now)
    local stamp = F.Scan.last and F.Scan.last.at or 0
    if churnShare and churnShare.history == history and churnShare.stamp == stamp then
        return churnShare.value
    end
    local sold, falls, n = 0, 0, 0
    for key, h in pairs(history) do
        if type(key) == "string" and key:sub(1, 2) == "c:" and type(h) == "table" then
            local scan = type(h.scan) == "table" and h.scan
            local listed = scan and type(scan.above) == "table" and scan.above[1]
            if U.finite(listed) and listed <= D.CHURN_LISTED then
                local fell, _, perDay = F.Market.listingFalls(h, now, 14)
                if fell and fell > 0 and perDay then
                    sold, falls, n = sold + perDay, falls + fell, n + 1
                    if n >= D.CHURN_SAMPLE then
                        break
                    end
                end
            end
        end
    end
    local value = n >= 20 and math.max(0.1, math.min(1, sold / falls)) or D.CHURN_SHARE
    churnShare = { history = history, stamp = stamp, value = value }
    D.churnCache = {}
    return value
end

function D.churnEstimate(key, price, qty, now)
    if not F.db or not U.finite(price) or price <= 0 then
        return nil
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local share = D.churnShare(history, now)
    local slots = D.churnCache[key]
    local hit = slots and slots[price]
    if hit and now >= hit.at and now - hit.at < D.SURE_KEEP then
        return hit.value or nil
    end
    local h = history[key]
    local fell, watched = F.Market.listingFalls(h, now, 14)
    local value = false
    if fell and fell > 0 then
        local rate = fell * share
        local usual = F.Market.usual(h)
        if U.finite(usual) and usual > 0 and price > usual then
            rate = rate * usual / price
        end
        local sure = F.Market.rateConfidence(h, rate, watched * 24, price, qty, now, nil, D.trust(key, now))
        value = { perDay = rate, sure = sure, n = watched, peers = true, churn = true }
    end
    slots = slots or {}
    slots[price] = { at = now, value = value }
    D.churnCache[key] = slots
    return value or nil
end

-- No sales figure of its own: gear reads the item's other endings, else gear of about `price`;
-- a plain item or commodity reads similar items (itemPeerEstimate). Without any of these, the
-- falls of its own listed count (D.churnEstimate).
function D.otherEstimate(key, price, qty, now)
    local other = D.siblingEstimate(key, now)
    local item = not other and U.parseKey(key)
    if not item or not U.finite(price) or price <= 0 then
        return other
    end
    now = now or clock()
    if item.kind == "gear" then
        other = D.peerEstimate(price, now)
    elseif F.db then
        other = itemPeerEstimate(key, price, math.max(1, qty or 1), now)
    end
    return other or D.churnEstimate(key, price, math.max(1, qty or 1), now)
end

-- Sure of `qty` units at `price` as every page shows it: the item's own (D.sureAt), else the
-- approximation of D.otherEstimate. Returns sure, approx.
function D.sureOf(key, price, qty, now)
    local sure = U.finite(price) and price > 0 and D.sureAt(key, price, now) or nil
    if U.finite(sure) then
        return sure, false
    end
    local site = D.siteSure(key, price, 1, now)
    if U.finite(site) then
        return site, true
    end
    local other = D.otherEstimate(key, price, qty, now)
    if other and U.finite(other.sure) then
        return other.sure, true
    end
    return nil, false
end

-- Sure from the site's community scans alone (Market.rateConfidence), for an item none of the
-- player's own scan pairs has measured yet: the rate Est./day falls back to (importedRate) over the
-- hours the community watched it. Nil without a current site rate.
-- Kept D.SURE_KEEP seconds a key and price, as D.sureAt: the pages ask for it on every refresh.
D.siteSureCache = setmetatable({}, { __mode = "k" })
function D.siteSure(key, price, qty, now)
    if not key or not U.finite(price) or price <= 0 then
        return nil
    end
    now = now or clock()
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local rate, siteAt, hours, forecast, source = importedRate(key, h, price, now)
    if not rate then
        return nil
    end
    local trust = D.trust(key, now)
    if forecast then
        forecast = forecast * F.Market.freshness(now - siteAt) * math.min(1, trust or 1)
        if (qty or 1) <= 1 then
            return forecast
        end
    end
    local slots = D.siteSureCache[source]
    if not slots then
        slots = {}
        D.siteSureCache[source] = slots
    end
    local hit = slots[price]
    if
        hit
        and hit.qty == qty
        and hit.rate == rate
        and hit.lots == h.lots
        and hit.trust == trust
        and now >= hit.at
        and now - hit.at < D.SURE_KEEP
    then
        return hit.sure
    end
    local sure = F.Market.rateConfidence(h, rate, hours, price, qty, now, siteAt, trust)
    if forecast then
        sure = math.min(sure or 0, forecast)
    end
    slots[price] = { at = now, qty = qty, rate = rate, lots = h.lots, trust = trust, sure = sure }
    return sure
end

-- Est./day and Sure of an item at another auction house than the one in use (Between houses sells
-- where it does not buy): that house's own sales first, its site rate when it has none. Returns
-- perDay, sure, site (true when the site's figure stands in); nil, nil without either.
function D.houseSales(scope, key, price, now)
    if not scope or not key or not U.finite(price) or price <= 0 then
        return nil
    end
    now = now or clock()
    local market = F.db.markets and F.db.markets[scope]
    local h = market and market.history and market.history[key]
    if type(h) ~= "table" then
        return nil
    end
    local sale = F.Market.saleability(h, price, now)
    local community, at, hours, forecast = importedRate(key, h, price, now, market.history, scope)
    local perDay = sale.known and U.finite(sale.perDay) and sale.perDay or nil
    local site = not perDay and community ~= nil
    perDay = perDay or community
    local sure = F.Market.confidence(h, price, 1, now, nil, nil, nil, community)
    if not U.finite(sure) and sale.daily then
        sure = F.Market.rateConfidence(h, perDay, sale.hours, price, 1, now, sale.at)
    end
    if not U.finite(sure) and community then
        sure = forecast and forecast * F.Market.freshness(now - at)
            or F.Market.rateConfidence(h, community, hours, price, 1, now, at)
        site = site or U.finite(sure)
    end
    return perDay, U.finite(sure) and sure or nil, site
end

-- Est./day as every page shows it: D.saleability, else D.otherEstimate (`sibling`: its count).
function D.rateOf(key, h, price, now, qty)
    now = now or clock()
    local e = D.saleability(key, h, price, now)
    if not e.known and U.finite(price) and price > 0 then
        local rate, siteAt = importedRate(key, h, price, now)
        if rate and siteAt then
            e.known, e.perDay, e.priorCommunity, e.at = true, rate, true, siteAt
            e.siteOnly, e.siteAt = true, siteAt
            e.age = math.max(0, now - siteAt)
            e.stale = e.age > 3 * 3600
        end
    end
    if not e.known then
        local other = D.otherEstimate(key, price, qty or 1, now)
        if other then
            e.known, e.perDay, e.sibling, e.peers = true, other.perDay, other.n, other.peers
            e.churn = other.churn
        end
    end
    return e
end

-- The usual price of an item (Market.usual of its history) and the history: the one reader of
-- Trade's floors and the pages. `history` defaults to the scope's.
function D.usualOf(key, history)
    history = history or F.Data.market(F.db, F.Engine.scope()).history
    local h = key and history[key]
    return h and F.Market.usual(h) or nil, h
end

-- The price an item sells for now: a fresh check (Check all, Trade.freshCheapest) before the
-- usual price. What Crafting and Disenchant value products and materials at.
function D.priceOf(key, history)
    local usual, h = D.usualOf(key, history)
    local live = key and F.Trade.freshCheapest(key)
    return live or usual, h
end

-- What one unit sells for, wherever a page counts money coming in (bids, merchant goods, craft
-- products, disenchanting materials): D.priceOf, never above what buyers paid (Market.saleCap),
-- as the tooltip's recommendation and Selling do.
function D.sellPriceOf(key, history)
    local price, h = D.priceOf(key, history)
    local cap = F.Market.saleCap(h)
    if price and cap and cap < price then
        price = cap
    end
    return price, h
end

-- How good the sales sample of an item is at `price` (Market.quality).
function D.qualityAt(key, price, now)
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    return F.Market.quality(h, price, now or clock())
end

-- A sell price of the player's own, checked ("Check Sure" on Deals -> Resale and Selling -> My
-- items): Sure, the units sold a day and the money at that price. Nothing is stored and the market
-- data stays as it is. `cost` is what the units cost (nil: unknown, no profit), `risk` the
-- deposits expected to be lost. `thin`: the sales seen are too few to judge the price, and the page says so.
function D.checkAt(key, price, qty, cost, risk, now)
    if not key or not U.finite(price) or price <= 0 then
        return nil
    end
    now = now or clock()
    qty = math.max(1, math.floor(qty or 1))
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local sure, parts = D.sureAt(key, price, now)
    local sale = D.rateOf(key, h, price, now, qty)
    local approx
    if not U.finite(sure) then
        sure, approx = D.sureOf(key, price, qty, now)
    end
    local out = { key = key, price = price, qty = qty, sure = sure, approx = approx, parts = parts, sale = sale }
    out.net = F.Market.net(price, qty)
    if U.finite(cost) then
        out.cost = cost
        out.profit = out.net - cost - (risk or 0)
        out.roi = cost > 0 and out.profit / cost or nil
    end
    out.thin = not U.finite(sure) or not sale.known or (sale.pairs or 0) < 2
    -- The sample behind the figures and their 80% limits.
    out.quality = D.qualityAt(key, price, now)
    if U.finite(sure) then
        local _, low, high = D.sureRange(key, price, now)
        out.sureLow, out.sureHigh = low, high
    end
    return out
end

-- The same check for a resale deal: its units, its cost and the deposits it already counts.
function D.checkDeal(d, price, now)
    if not d or d.mode ~= "flip" then
        return nil
    end
    local qty = d.qty or 1
    local risk = U.finite(d.exit) and math.max(0, F.Market.net(d.exit, qty) - d.cost - d.profit) or 0
    return D.checkAt(d.key, price, qty, d.cost, risk, now)
end

local function order(a, b)
    if (a.verified ~= nil) ~= (b.verified ~= nil) then
        return a.verified ~= nil
    end
    if a.profit ~= b.profit then
        return a.profit > b.profit
    end
    return a.key < b.key
end

function D.replace(deals, scope, unread)
    -- Keep deals verified a moment ago; the scan may be older than that check. Only within the
    -- same auction house: another house's lots are not on sale here.
    local sameHouse = scope == D.scope
    D.scope = scope
    local keep, now = {}, clock()
    for _, d in ipairs(D.list) do
        if
            sameHouse
            and (d.verified and now - d.verified < D.FRESH or unread and unread[d.id])
            and not F.Shopping.blocked(d.key)
            and F.Sellers.allRoutesAllowed(d, scope)
        then
            keep[d.key] = d
        end
    end
    D.list = {}
    D.listAt, D.quickDone = now, nil
    for _, d in ipairs(deals) do
        if not F.Shopping.blocked(d.key) and not U.otherLanguage(d.key) and F.Sellers.allRoutesAllowed(d, scope) then
            local old = keep[d.key]
            D.list[#D.list + 1] = old and old.verified and now - old.verified < D.FRESH and old or d
        end
        keep[d.key] = nil
    end
    for _, d in pairs(keep) do
        D.list[#D.list + 1] = d
    end
    table.sort(D.list, order)
    F.Engine.changed()
end

function D.add(deal, scope)
    if scope ~= D.scope or U.otherLanguage(deal.key) or not F.Sellers.allRoutesAllowed(deal, scope) then
        return
    end
    for route in D.eachRoute(deal) do
        if route.pendingDeposit then
            F.Scan.watchDeposit(route)
        end
    end
    -- Wallet changes and failed checks can change the rank of an existing row in place.
    -- Detect that during the key lookup. Otherwise only the incoming row needs moving.
    local old, previous, at, unsorted
    for i, d in ipairs(D.list) do
        if not old and d.key == deal.key then
            old = i
        elseif previous and order(d, previous) then
            unsorted = true
        else
            if not at and order(deal, d) then
                at = old and i - 1 or i
            end
            previous = d
        end
    end
    if unsorted then
        D.list[old or #D.list + 1] = deal
        table.sort(D.list, order)
    else
        if old then
            table.remove(D.list, old)
        end
        table.insert(D.list, at or #D.list + 1, deal)
    end
    F.Engine.changed()
    if deal.verified and not deal.review and not deal.limitsChanged and not deal.pendingDeposit then
        local screen = F.Engine.screen()
        if screen.shown and screen.section == "deals" then
            F.Engine.urgent = true -- next paint, without the input hold on background checks
        end
    end
end

-- A quick scan's find, listed at once (the player saw nothing until the whole house was read and
-- every candidate checked, minutes later): the deal its lowest price makes of one unit, the only
-- unit the browse vouches for. It is marked `quick` (Status: from quick scan) until its exact check
-- replaces or removes it; buying checks it first like any deal of a scan. A deal checked a moment
-- ago is kept.
local function foundDeal(key, price, now, anyEnding)
    local old = D.get(key)
    if old and old.verified and now - old.verified < D.FRESH then
        return nil
    end
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    local history = F.Data.market(F.db, D.scope).history[key]
    local g = {
        key = key,
        kind = item.kind,
        id = item.id,
        rows = { { unit = price, qty = 1 } },
        market = old and old.market or (history and history.scan and history.scan.market),
        link = old and old.link,
    }
    local ok, deal = pcall(D.evaluate, g, F.AH.vendorPrice(item.id), history, now)
    if not ok then
        F.Engine.report("Deals.evaluate: " .. tostring(deal))
    end
    if not ok or not deal then
        return nil
    end
    if anyEnding then
        -- The browse priced the item, not this ending: only a merchant pays every ending alike.
        deal = D.route(deal, "vendor")
        if not deal then
            return nil
        end
        deal.alt, deal.median, deal.others, deal.anyEnding = nil, nil, nil, true
        deal.key, deal.kind, deal.id, deal.link = key, item.kind, item.id, nil
    end
    for route in D.eachRoute(deal) do
        route.quick, route.found = true, now
    end
    return deal
end

-- Returns the key listed, or nil. `keys`: one key, or the keys of every ending of one piece of gear
-- the browse priced together. The browse gives one lowest price an item, whatever its ending: listed
-- under each ending, one cheap Giant Club made 13 identical rows (seen in game). One row then, and
-- an unchecked find of another ending of the item leaves the list. With `anyEnding` the price may
-- be any ending's, so no resale is listed: one ending's dear asking price read as "Sells at" 99g
-- for boots whose other versions go for 3g. The exact check lists it under the ending it finds.
function D.addFound(keys, price, now, anyEnding)
    if not D.scope or D.scope ~= F.Engine.scope() then
        return nil
    end
    now = now or clock()
    if type(keys) ~= "table" then
        keys = { keys }
    end
    local best, observed, excluded
    for _, key in ipairs(keys) do
        local blocked = F.Sellers.blockedPrice(key, price, D.scope)
        local deal = not blocked and foundDeal(key, price, now, anyEnding)
        excluded = excluded or blocked
        if deal and (not best or (deal.profit or 0) < (best.profit or 0)) then
            best = deal
        end
        if deal and blocked == false and (not observed or (deal.profit or 0) < (observed.profit or 0)) then
            observed = deal
        end
    end
    -- One browse price covers every ending. An unrelated ending with no
    -- observation at this price cannot reinstate the excluded one.
    if anyEnding and best and (excluded or F.Sellers.excludedEnding(best.id, price, D.scope)) then
        best = observed
    end
    if not best then
        return nil
    end
    if #keys > 1 or anyEnding then
        for i = #D.list, 1, -1 do
            local d = D.list[i]
            if d.quick and not d.verified and d.id == best.id and d.key ~= best.key then
                table.remove(D.list, i)
            end
        end
    end
    D.add(best, D.scope)
    return best.key
end

-- Whether a route of a listed deal still meets the player's limits (Market.thresholds `t`), as a
-- scan tests them while it builds the list. Other routes have rules of their own and pass.
function D.meetsLimits(route, t)
    local mode = route.mode
    if mode == "vendor" then
        local qty = route.qty or 0
        if qty <= 0 or not U.finite(route.cost) or not U.finite(route.vendor) then
            return true
        end
        local unit = route.cost / qty
        local gain = route.vendor - unit
        return gain >= math.max(1, t.vendorMinProfit)
            and gain * qty >= t.vendorMinDeal
            and (unit <= 0 or gain / unit >= t.vendorMinROI)
    elseif mode == "flip" or mode == "median" then
        if not U.finite(route.profit) or not U.finite(route.cost) or route.cost <= 0 then
            return true
        end
        return route.profit >= t.minProfit and route.profit / route.cost >= t.minROI
    end
    return true
end

-- A preset or a changed limit once the scan's lots are no longer in memory (a scan over five
-- minutes old, or one restored after /reload): its deals cannot be priced again, so the ones that
-- no longer meet the limits are held back, and held ones that meet them again come back. Held deals
-- belong to one scan of one house.
D.heldByLimits = { deals = {} }
function D.applyLimits()
    local last = F.Scan.last
    local held = D.heldByLimits
    if held.scope ~= D.scope or held.at ~= (last and last.at) then
        held.scope, held.at, held.deals = D.scope, last and last.at, {}
    end
    local t = F.Market.thresholds(settings())
    local function meets(d)
        for route in D.eachRoute(d) do
            if D.meetsLimits(route, t) then
                return true
            end
        end
        return false
    end
    local changed = false
    for i = #D.list, 1, -1 do
        local d = D.list[i]
        if not meets(d) then
            held.deals[d.key] = d
            table.remove(D.list, i)
            changed = true
        end
    end
    for key, d in pairs(held.deals) do
        if meets(d) and not D.get(key, "all") then
            held.deals[key] = nil
            D.add(d, D.scope)
            changed = true
        end
    end
    if changed then
        F.Engine.changed()
    end
    return changed
end

function D.remove(key)
    for i, d in ipairs(D.list) do
        if d.key == key then
            table.remove(D.list, i)
            F.Engine.changed()
            return
        end
    end
end

-- The deal of an item. A lot that pays both ways has one entry (the better route) with the other
-- as d.alt: `mode` asks for a route, else the route of the Deals page shown (D.view, set by the
-- UI), so selecting, checking and buying on the To vendor page act on the vendor deal. A lot
-- without that route returns its deal as it is.
D.view = nil
local function viewFilter(mode)
    if not mode and D.view == "all" then
        return F.Engine.screen().allRoute
    end
end

local function viewed(d, mode, filter)
    if filter then
        return filter(d, clock())
    end
    return D.route(d, mode or D.view)
end

local function lookup(key, mode, strict)
    if key then
        for _, d in ipairs(D.list) do
            if d.key == key then
                local route = viewed(d, mode, viewFilter(mode))
                if route or strict then
                    return route
                end
                return d
            end
        end
    end
end

function D.get(key, mode)
    return lookup(key, mode, false)
end

local function reviewRows(mode)
    local last = F.Scan.last
    if settings().reviewLeads == false or not last or not last.reviews or last.scope ~= F.Engine.scope() then
        return
    end
    if mode == "disenchant" and not F.Disenchant.active() then
        return
    end
    return last.reviews[mode]
end

-- Review rows are kept for manual inspection even when a profile hides them.
function D.profileAllows(d)
    if not settings().profileLimits or not d then
        return true
    end
    return D.meetsLimits(d, settings())
end

local function reviewAllowed(d)
    return d and d.review and not F.Shopping.blocked(d.key) and not U.otherLanguage(d.key) and F.Sellers.allowed(d)
end

-- One selection only. This never enters D.list, saved scans, Buy first, alerts
-- or Buy next. Replacing the underlying review invalidates its approval.
local function approvedVendor(key)
    local d = D.vendorApproval
    if not d or d.key ~= key then
        return
    end
    local rows, screen = reviewRows("vendor"), F.Engine.screen()
    local lead = rows and rows[key]
    if
        screen.section == "deals"
        and screen.filter == "vendor"
        and screen.selected == key
        and lead == d.approvedLead
        and reviewAllowed(lead)
        and lead.checkedAt
        and not lead.limitsChanged
        and not lead.provisional
        and d.verified
        and clock() - d.verified <= D.FRESH
        and F.AH.vendorPrice(d.id) == d.exit
    then
        return d
    end
    D.vendorApproval = nil
end

function D.forPurchase(key, mode)
    if mode == "browse" then
        local d = D.browseOffer
        if d and d.key == key and d.browseOrder.scope == F.Engine.scope() then
            return d
        end
        return nil
    end
    local d = lookup(key, mode, true)
    if not d and (mode or D.view) == "vendor" then
        return approvedVendor(key)
    end
    return d
end

function D.review(key, mode)
    if mode == "all" then
        -- All has no reviews of its own. Match the first visible strategy,
        -- in the same order used to build the table.
        if D.forPurchase(key, "all") then
            return nil
        end
        local filter = F.Engine.screen().allRoute
        for _, route in ipairs(D.REVIEW_MODES) do
            local rows = reviewRows(route)
            local lead = rows and rows[key]
            if reviewAllowed(lead) and D.profileAllows(lead) and (not filter or filter(lead, clock(), nil, true)) then
                return lead
            end
        end
        return nil
    end
    local rows = reviewRows(mode)
    local d = rows and rows[key]
    if reviewAllowed(d) and not D.forPurchase(key, mode) then
        return d
    end
end

-- The review leads of every strategy page, each item once: All lists what the Resale, To vendor and
-- Disenchant pages list, so its count is never below one of theirs (All read 6 beside To vendor 69).
-- `enabled(route)`: whether All shows that strategy (Settings -> Deals -> Strategies in All).
D.REVIEW_MODES = { "flip", "vendor", "disenchant" }
local function appendAllReviews(out, enabled)
    local listed, n = {}, 0
    for _, d in ipairs(D.list) do
        listed[d.key] = true
    end
    for _, mode in ipairs(D.REVIEW_MODES) do
        local rows = (not enabled or enabled(mode)) and reviewRows(mode)
        for k, d in pairs(rows or {}) do
            if not listed[k] and reviewAllowed(d) and D.profileAllows(d) then
                listed[k] = true
                n = n + 1
                if out then
                    out[#out + 1] = d
                end
            end
        end
    end
    return n
end

function D.appendReviews(mode, out, enabled)
    if mode == "all" then
        return appendAllReviews(out, enabled)
    end
    local rows = reviewRows(mode)
    if not rows or not next(rows) then
        return 0
    end
    local busy, n = {}, 0
    for _, d in ipairs(D.list) do
        if rows[d.key] and D.route(d, mode) then
            busy[d.key] = true
        end
    end
    for k, d in pairs(rows) do
        if not busy[k] and reviewAllowed(d) and D.profileAllows(d) then
            n = n + 1
            if out then
                out[#out + 1] = mode == "vendor" and approvedVendor(k) or d
            end
        end
    end
    return n
end

function D.visible(filter)
    local out = {}
    for _, d in ipairs(D.list) do
        -- Deals of the last scan stay listed until the next one; buying checks them first. A lot
        -- that pays both ways is listed on the Resale and the To vendor page, each with its route.
        local shown = D.route(d, filter)
        if shown and (filter == "all" or D.profileAllows(shown)) then
            out[#out + 1] = shown
        end
    end
    return out
end

-- Exact search
-- Foreground work is FIFO except for the latest explicit row selection. It
-- takes the next safe slot, never the reply to a search already on the wire.
local selection
D.requests = {}
D.queued = {} -- queued key -> request; batch setup remains linear even for a whole category
D.sent = {} -- successful or attempted new searches during the last rolling minute
D.infoSince = {} -- key -> since when its search waits for the item's auction house data
-- A search waits for an answer. A gear search between two of its steps (waitKey: its next version
-- is not sent yet) has nothing on the way: a purchase may go meanwhile.
function D.searching()
    return D.search ~= nil and not D.search.waitKey
end

-- A recent selection (D.SELECTED_HOLD), or the pointer on Buy: leave the connection for purchasing.
local function purchaseSelection(ui)
    if ui.section == "shop" then
        return F.Shopping.savedDeal(ui.selected)
    elseif ui.section == "deals" then
        return D.forPurchase(ui.selected, ui.simple and "all" or nil)
    end
end

local function selectedHold(ui)
    local selected = purchaseSelection(ui)
    if not selected then
        return false
    end
    if ui.buyHoverKey == ui.selected then
        return true
    end
    if not selected.verified then
        return false
    end
    return clock() - math.max(selected.verified, ui.selectedAt or 0) <= D.SELECTED_HOLD
end

-- The player is about to buy: a Buy click found the way busy (holdUntil), or a checked deal was
-- just selected on the Deals page. Every search that is not a click of the player waits then, the
-- searches of Check all and the next step of a gear search too, so the way frees within a second.
-- The search of the selected item itself never waits (`key`): the player is waiting for it, and
-- holding it behind its own selection stopped Check all for good (seen in game).
function D.buyHolding(key)
    if clock() < (D.holdUntil or 0) or F.Trade.run then
        return true
    end
    local ui = F.Engine.screen()
    if not ui.frame or not ui.shown then
        return false
    end
    if key ~= nil and key == ui.selected then
        return false
    end
    return selectedHold(ui)
end

-- The pages where the player posts and cancels: background searches rest there (D.holding), and
-- only their own checks run (D.batchPaused).
D.SELLING = { sell = true, auctions = true, undercuts = true }

-- Whether the player is at one of them with the pointer over the window, about to click. With the
-- pointer elsewhere the background work goes on there too.
function D.sellHolding()
    local ui = F.Engine.screen()
    return ui.frame and ui.shown and ui.pointer and D.SELLING[ui.section] or false
end

D.SELL_REST = 4
function D.batchPaused()
    local batch = D.batch
    if not batch or not batch.active then
        return false
    end
    local ui = F.Engine.screen()
    if ui.housePage or F.AH.nativeShown and F.AH.nativeShown() then
        batch.sellSection = nil
        return true
    end
    if not ui.frame or not ui.shown or not D.SELLING[ui.section] or D.SELLING[batch.scope] then
        batch.sellSection = nil
        return false
    end
    local now = GetTime and GetTime() or clock()
    if batch.sellSection ~= ui.section or F.Engine.interacting() or F.Trade.busy() or F.Trade.postingNow() then
        batch.sellSection, batch.resumeAt = ui.section, now + D.SELL_REST
    end
    return now < (batch.resumeAt or 0)
end

-- Whether the pointer is over the window with a checked deal selected: Buy stays ready instead of
-- turning to "queued" with every message of the sniper. Check all goes on (D.buyHolding).
function D.dealHolding()
    local ui = F.Engine.screen()
    if not (ui.frame and ui.shown and ui.pointer) then
        return false
    end
    local d = purchaseSelection(ui)
    return d ~= nil and d.verified ~= nil and clock() - d.verified <= D.FRESH
end

-- Background work (the sniper, automatic checks) waits while the player is about to buy or post:
-- a freshly checked deal is selected (D.SELECTED_HOLD seconds), or the Selling page is open. A purchase or
-- a post sent while the sniper's messages are in flight is often thrown away by the server, and
-- the throttle stays busy.
function D.holding()
    if D.dealHolding() then
        return true
    end
    -- A clicked full scan waits for the way (Scan.request).
    if F.Scan.wanted or F.Engine.interacting() then
        return true
    end
    if clock() < (D.holdUntil or 0) or F.Trade.run then
        return true -- a click found the way busy, or a Buy first run is on
    end
    local ui = F.Engine.screen()
    if not ui.frame or not ui.shown then
        return false
    end
    -- The Undercuts page too: its answers cancel auctions, and a cancel sent while a search of
    -- the sniper waited found the way busy (Answer next took three clicks in game).
    if ui.housePage or D.sellHolding() then
        return true
    end
    return selectedHold(ui)
end

-- What may be spent now: the money in the bags, and no more than what is left of this visit's
-- spending limit (Settings) when one is set. The Buy button, Buy next and Buy first shrink a
-- vendor deal to the same amount; T.overLimit stays the last guard of a purchase.
local function spendable()
    local budget = F.Engine.wallet()
    local limit = tonumber(settings().spendLimit) or 0
    if limit > 0 then
        budget = math.min(budget, limit * 10000 - (F.Engine.spent or 0))
    end
    return budget
end

-- A vendor deal is listed as the whole offer (d.offer: every unit on the shelf below the vendor
-- price, its cost and its lots); what can be bought now is the part the money covers, cheapest lots
-- first. The merchant pays for each unit at once, so there is nothing to wait for; an item row is a
-- bucket of identical auctions bought one by one and a part of it fits too. The buyable part lives
-- in d.qty, d.cost and d.lots (the money a click spends); d.offer.qty and d.offer.cost are what the
-- row shows, so an offer too dear for the purse is still read in full. d.short says none of it fits.
-- Every split starts from the offer's lots, so the deal grows back when the money does.
function D.fitWallet(d)
    if not d or d.mode ~= "vendor" then
        return d
    end
    local offer = d.offer
    if type(offer) ~= "table" then
        -- A deal found before the offer was kept (an entry of an older list): the deal is the offer.
        offer = { qty = d.qty or 0, cost = d.cost or 0, profit = d.profit, roi = d.roi, lots = d.lots }
        d.offer = offer
    end
    local lots = offer.lots or d.lots
    if type(lots) ~= "table" or not U.finite(d.exit) then
        return d
    end
    local budget, budgetSpent = spendable(), d.fitBudget
    if budgetSpent == budget then
        return d
    end
    -- Money left for this deal: everything when the offer costs no more than the purse
    -- (the offer itself stays the whole one on the shelf). The spending limit is in `spendable`.
    local user = budget >= (offer.cost or 0) and math.huge or budget
    local qty, cost, used = 0, 0, {}
    for _, l in ipairs(lots) do
        local unit = l.unit or 0
        local take = unit > 0 and math.min(l.qty or 1, math.floor((user - cost) / unit)) or 0
        if take < 1 then
            break
        end
        qty, cost = qty + take, cost + take * unit
        used[#used + 1] = { unit = unit, qty = take, auctionID = l.auctionID }
    end
    d.fitBudget = budget
    d.qty, d.cost, d.lots = qty, cost, used
    -- maxUnit is the priciest unit of the affordable part: a deal that pays for the lots it buys.
    d.maxUnit = used[#used] and used[#used].unit or nil
    d.profit = qty * d.exit - cost
    d.roi = cost > 0 and d.profit / cost or 0
    d.short = qty < 1
    return d
end

-- The best deal the player can buy now (Buy next key): checked deals first, then by profit.
function D.best(mode)
    local wallet = F.Engine.wallet()
    local filter = viewFilter(mode)
    for _, entry in ipairs(D.list) do
        local d = viewed(entry, mode, filter)
        if d then
            D.fitWallet(d)
            if d.cost <= wallet and not d.short and not F.Trade.overLimit(d.cost) then
                return d
            end
        end
    end
end

local function precise()
    return GetTime and GetTime() or clock()
end

local function deferred(batch, key)
    if batch and batch.live and (key and batch.live[key] or not key and next(batch.live)) then
        return true
    end
    if batch and batch.retryOnly then
        return false
    end
    local first = batch and (batch.nextFirst or batch.pre and batch.pre.first)
    return first and (not key or (batch.keySet[key] or 0) >= first and not (batch.promoted and batch.promoted[key]))
end

function D.pending(key)
    if D.search and (key and D.search.key == key or not key and D.search.source == "manual") then
        return true
    end
    if key and D.queued[key] or not key and #D.requests > 0 then
        return true
    end
    if deferred(D.batch, key) or key and D.batch and D.batch.active and D.batch.pending and D.batch.pending[key] then
        return true
    end
    -- Called every frame: no table is made for a missing queue (outside the auction house).
    local checks = F.Trade.checkQueue
    if checks then
        for _, queued in ipairs(checks) do
            if not key or queued == key then
                return true
            end
        end
    end
    -- Keep a dropped/timed-out background check visible as pending until its bounded retry
    -- runs; callers must distinguish it from a key that has never been checked.
    if D.backgroundRetry and (not key or D.backgroundRetry.key == key) then
        return true
    end
    return false
end

local function addCallback(r, callback, identity)
    if not callback then
        return
    end
    identity = identity or callback
    for _, cb in ipairs(r.callbacks) do
        if cb.identity == identity then
            return
        end
    end
    r.callbacks[#r.callbacks + 1] = { run = callback, identity = identity }
end

-- Pacing and priority are independent: a click can promote an already queued fast batch.
local function priority(r)
    return r.priority or (r.source ~= "manual" and 2 or r.fast and 1 or 0)
end

-- The player's own click (r.click: asked or promoted while Engine.interacting, half a second after a
-- button, a row or a key binding). Only such a request goes while a full scan waits for its answer:
-- the preparation on Buy hover and the frame step of Buy first ask with the same priority
-- without a click, and their searches kept the scan's answer from coming.
local function isClick(r)
    return r.click and priority(r) == 0 or false
end

function D.foreground()
    if D.search and priority(D.search) == 0 then
        return D.search, true
    end
    local first = D.requests[1]
    if first and priority(first) == 0 then
        return first, false
    end
end

function D.checkProgress(key)
    if not key then
        return nil, 0
    end
    local r = D.search and D.search.key == key and D.search or D.queued[key]
    if not r then
        return D.pending(key) and "queued" or nil, 0
    end
    local now = precise()
    local elapsed = math.max(0, math.floor(now - (r.selectedAt or r.createdAt or now)))
    if r ~= D.search then
        return "queued", elapsed
    end
    if r.phase == "browse" or r.phase == "prices" then
        return "browse", elapsed
    end
    local pages = (r.phase == "keys" and r.keyPages or r.pages) or 0
    if r.waitPage or pages > 0 then
        return "pages", elapsed, pages + (r.waitPage and 2 or 1)
    end
    if r.phase == "keys" and r.keys and #r.keys > 1 then
        return "versions", elapsed, r.keyIndex, #r.keys
    end
    return "checking...", elapsed
end

local function before(r, other, ahead)
    local p, q = priority(r), priority(other)
    return p < q or p == q and (r == selection or ahead and other ~= selection)
end

local function queueRequest(r, ahead)
    local pos = #D.requests + 1
    local last = D.requests[#D.requests]
    if last and before(r, last, ahead) then
        for i, queued in ipairs(D.requests) do
            if before(r, queued, ahead) then
                pos = i
                break
            end
        end
    end
    table.insert(D.requests, pos, r)
    D.queued[r.key] = r
end

-- Only unsent gear steps may be parked. Removing an on-the-wire request is not cancellation.
local function parkSearch()
    local s = D.search
    if s and s.waitKey then
        D.search = nil
        queueRequest(s, true)
        return true
    end
    return false
end

local function newRequest(key, callback, source, identity, fast, inspect)
    local item = inspect and { id = inspect.version.itemID, kind = "gear", name = "" } or U.parseKey(key)
    if not item then
        return nil
    end
    local now = precise()
    local r = { key = key, item = item, source = source or "manual", callbacks = {}, readyAt = now, fast = fast }
    r.createdAt, r.inspect = now, inspect
    r.priority = priority(r)
    r.dealPages = source == "auto" or source == "sniper"
    addCallback(r, callback, identity)
    return r
end

-- Waits that are only the normal pace of the queue: counted in the statistics, not traced each time.
local PACING = { another_search = true, gap = true }

-- Why request `r` is held back now (nil: it goes). The time of each reason adds up on the request
-- (r.held, seconds) and in the statistics (wait.<reason>.s); a change of reason is traced.
local function noteHeld(r, why, now)
    if r.heldWhy == why then
        return
    end
    if r.heldWhy and r.heldSince then
        local spent = now - r.heldSince
        r.held = r.held or {}
        r.held[r.heldWhy] = (r.held[r.heldWhy] or 0) + spent
        F.Log.stat("wait." .. r.heldWhy .. ".s", spent)
    end
    r.heldWhy, r.heldSince = why, why and now or nil
    if why and not PACING[why] then
        F.Log.trace("search.held", "%s %s", r.key, why)
    end
end

-- The reasons a request waited, longest first: "throttle 3.2s, full_scan 1.0s".
local function heldText(r)
    local list = {}
    for why, spent in pairs(r.held or {}) do
        list[#list + 1] = { why = why, spent = spent }
    end
    table.sort(list, function(a, b)
        return a.spent > b.spent
    end)
    local out = {}
    for i, h in ipairs(list) do
        if i > 4 then
            break
        end
        out[#out + 1] = string.format("%s %.1fs", h.why, h.spent)
    end
    return #out > 0 and table.concat(out, ", ") or "-"
end

-- The end of a request in the trace and the statistics: how long from asked to answered, from the
-- first message sent, what it waited for, its phase and versions.
local function traceEnd(r, rows, complete)
    if not F.Log.tracing() then
        return
    end
    local now = precise()
    noteHeld(r, nil, now)
    local total = now - (r.createdAt or now)
    local answer = r.sentAt and now - r.sentAt or 0
    local outcome = rows == nil and "failed" or complete and "complete" or "partial"
    local kind = priority(r) == 0 and "click" or priority(r) == 1 and "batch" or "background"
    F.Log.stat("search." .. kind .. ".s", total)
    F.Log.stat("search.answer.s", answer)
    local why = string.format(
        "%s, %s, %.1fs after sending, phase %s, versions %d, sent %d, waited: %s",
        outcome,
        kind,
        answer,
        tostring(r.phase or "plain"),
        r.keys and #r.keys or 0,
        r.attempts or 0,
        heldText(r)
    )
    F.Log.trace("search.end", "%s %.2fs %s, rows %d", r.key, total, why, rows and #rows or 0)
    local slow = kind == "batch" and answer or total
    if slow >= D.SLOW_SEARCH then
        F.Log.slow(slow * 1000, r.key, why)
    end
end

local sharedVerification
local function completeRequest(r, rows, complete)
    if not r or r.completed then
        return
    end
    r.completed = true
    if selection == r then
        selection = nil
        -- A failed check and a review row need to leave "checking..." as promptly
        -- as a verified deal, even during a background batch.
        if not D.clearing then
            F.Engine.urgent = true
        end
    end
    if not D.clearing then
        traceEnd(r, rows, complete)
    end
    -- Gear: the item-key versions searched, for callbacks that read each of them (bids). Kept
    -- apart from the arguments: callbacks such as D.verifyCallback take a 4th argument of their own.
    -- The keys the answer was read under: the exact key of a plain search answered under it, the
    -- versions of the search that answered a request from its sweep (r.readKeys).
    local previousVersions, previous = D.versions, sharedVerification
    D.versions = r.readKeys or r.keys
    sharedVerification = (r.readAt or r.callbacks and #r.callbacks > 1) and { key = r.key, rows = rows, at = r.readAt }
        or nil
    for _, cb in ipairs(r.callbacks or {}) do
        local ok, err = pcall(cb.run, r.key, rows, complete)
        if not ok then
            F.Engine.report(err)
        end
    end
    D.versions, sharedVerification = previousVersions, previous
end

local function batchHeld(r, paused)
    local batch = D.batch
    local owned = F.Trade.checkingOwned
    return priority(r) > 0
        and not (owned and owned[r.key])
        and batch
        and batch.keySet
        and batch.keySet[r.key]
        and (paused or paused == nil and D.batchPaused())
end

-- A batch from another page stays queued while Selling is open. Its paused head
-- must not hold this page's own checks behind it; retain FIFO among runnable work.
-- `clicks`: a full scan waits for its answer, only the player's clicks may go.
local function nextRequest(clicks)
    local paused
    for i, r in ipairs(D.requests) do
        if priority(r) == 0 then
            if not clicks or isClick(r) then
                return r, i
            end
        elseif clicks then
            break
        else
            if paused == nil then
                paused = D.batchPaused()
            end
            if not paused or not batchHeld(r, true) then
                return r, i
            end
        end
    end
end

-- A browse of ours that ended without its answer (dropped, timed out, stopped) may still be
-- answered, and that answer would be read as the answer to the next gear search. It is noted with
-- its item (F.AH.droppedBrowse): a search of the same item sends the same browse, so the late answer
-- is as good as its own (a dropped browse's retry was never complete before).
local function browseLeft(s)
    local left, now = F.AH.droppedBrowse, clock()
    if left and left.id ~= s.item.id and now - left.at < F.AH.FOREIGN_WAIT then
        -- Answers of two items may be on the way: the older one is foreign to both.
        F.AH.foreignAt = math.max(F.AH.foreignAt or 0, left.at)
    end
    F.AH.droppedBrowse = { id = s.item.id, at = now }
end

-- A browse sent now may get somebody else's answer: a browse of another addon, or of ours for
-- another item, a moment ago.
local function browseForeign(id)
    local left = F.AH.droppedBrowse
    if left and left.id ~= id and clock() - left.at < F.AH.FOREIGN_WAIT then
        return true
    end
    return F.AH.foreignRecent()
end

local function closePre()
    local pre = D.pre
    if pre and not pre.full and not pre.failed then
        F.AH.foreignAt = clock()
    end
    D.pre = nil
end

local nextGearKey -- below: the next version of a gear search
local keepVersions -- below: the versions of a gear search worth reading

-- Check all asks the versions' prices of the gear items waiting in one query, not one an item: each
-- query costs a turn of the server's throttle (half a second and more). An answer stands for
-- D.VERSION_FRESH seconds, for the versions it asked about.
D.VERSION_FRESH = 15
D.VERSION_KEYS = 40 -- versions in one query, few enough for one page of answer
D.versionSeen = {} -- id -> { at, scope, asked = { "level:suffix" }, prices }

local function versionName(k)
    return (k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0)
end

local function forgetBatchItem(id)
    local batch = D.batch
    if not id or not batch or not batch.active then
        return
    end
    if batch.versions then
        batch.versions[id] = nil
    end
    if batch.prices then
        batch.prices[id] = nil
    end
    D.versionSeen[id] = nil
    if batch.sweeps and batch.gearByID then
        for _, i in ipairs(batch.gearByID[id] or {}) do
            batch.sweeps[batch.keys[i]] = nil
        end
    end
end

-- The prices known for every one of `keys`, or nil.
local function seenPrices(id, keys)
    local batch = D.batch
    if not (batch and batch.active) then
        return nil
    end
    local found = batch.prices and batch.prices[id]
    if found and clock() - found.at < D.VERSION_FRESH and found.scope == F.Engine.scope() then
        local prices = found.prices
        for _, k in ipairs(keys) do
            if (k.itemSuffix or 0) == 0 or not prices[versionName(k)] then
                prices = nil
                break
            end
        end
        if prices then
            return prices
        end
    end
    local seen = D.versionSeen[id]
    if not seen or seen.scope ~= F.Engine.scope() or clock() - seen.at >= D.VERSION_FRESH then
        return nil
    end
    for _, k in ipairs(keys) do
        if not seen.asked[versionName(k)] then
            return nil
        end
    end
    return seen.prices
end

-- The keys to ask for request `r` and, in a Check all, for the gear waiting behind it. Returns the
-- keys and, by item ID, the versions among them.
local function versionQuery(r, keys)
    local query, asked = {}, {}
    local function add(id, list)
        asked[id] = asked[id] or {}
        for _, k in ipairs(list) do
            if not asked[id][versionName(k)] then
                asked[id][versionName(k)] = true
                query[#query + 1] = k
            end
        end
    end
    add(r.item.id, keys)
    local batch = D.batch
    local pos = batch and batch.active and batch.keySet and batch.keySet[r.key]
    if not pos then
        return query, asked
    end
    local last = batch.nextFirst and batch.nextFirst - 1 or batch.total
    for i = pos + 1, math.min(last, pos + D.VERSION_KEYS) do
        if #query + D.VERSION_QUERY > D.VERSION_KEYS then
            break
        end
        local item = batch.items[i]
        local list = item
            and item.kind ~= "commodity"
            and not (batch.promoted and batch.promoted[batch.keys[i]])
            and F.AH.cachedKeys(item)
        if list and #list >= D.VERSION_QUERY and #query + #list <= D.VERSION_KEYS and not seenPrices(item.id, list) then
            add(item.id, list)
        end
    end
    return query, asked
end

local function rememberVersions(s, rows)
    if s.foreign or not F.AH.browseFull() then
        return
    end
    local current, index = nil, {}
    for id, asked in pairs(s.asked or {}) do
        local prices = F.AH.versionPrices(id, rows, index)
        for name in pairs(prices) do
            if not asked[name] and (s.dealCheck or name:match(":0$")) then
                prices = {}
                break
            end
        end
        if id == s.item.id then
            current = prices
        end
        if next(prices) ~= nil then
            D.versionSeen[id] = { at = clock(), scope = F.Engine.scope(), asked = asked, prices = prices }
        end
    end
    return current
end

-- Why request `r` cannot be sent now, or nil. The order is the order the gates are asked in: the
-- throttle last (AH.ready lets one message through a stuck throttle).
local function refusal(r, now)
    if D.clearing then
        return "clearing"
    elseif D.search then
        return "another_search"
    -- The quick check gives way to the player's searches (it is asked again later).
    elseif D.pre and priority(r) > (D.pre.quick and 1 or 0) then
        return "pre_query"
    elseif (priority(r) > 0 or r.selectedAt and r ~= selection) and D.buyHolding(r.key) then
        return "buy_hold"
    elseif not F.AH.isOpen() then
        return "ah_closed"
    elseif F.Trade.busy() then
        return "trade_busy"
    elseif F.Trade.postingNow() then
        return "posting"
    elseif F.Sniper.inFlight() then
        return "sniper"
    elseif F.Shopping.lookup and F.Shopping.lookup.sent then
        return "lookup"
    -- A full scan waits for its answer: only the player's own clicks go meanwhile.
    elseif F.Scan.blocking() and not isClick(r) then
        return "full_scan"
    elseif batchHeld(r) then
        return "batch_paused"
    -- The game's own Buy or Sell page is shown: what it shows is not replaced.
    elseif priority(r) > 0 and F.AH.nativeShown and F.AH.nativeShown() then
        return "native_page"
    -- The server's throttle paces the searches (as in Auctionator). D.GAP only keeps answers
    -- that come inside the call from sending every queued search in one frame. D.snipe
    -- separately paces new browse candidates.
    elseif now - (D.lastRequest or -10) < ((priority(r) >= 2 and not r.fast) and 1 or D.GAP) then
        return "gap"
    elseif #D.sent >= D.PER_MINUTE then
        return "per_minute"
    elseif not F.AH.ready() then
        return "throttle"
    end
end

local function startRequest(r, index)
    local now = precise()
    while D.sent[1] and now - D.sent[1] >= 60 do
        table.remove(D.sent, 1)
    end
    local batch = D.batch
    local saved = batch and batch.sweeps and batch.sweeps[r.key]
    if saved and index and not D.search and not batchHeld(r) then
        batch.sweeps[r.key] = nil
        local age = clock() - saved.at
        if
            priority(r) == 1
            and r.dealCheck
            and not r.listings
            and not r.inspect
            and batch.pending[r.key]
            and saved.scope == F.Engine.scope()
            and age >= 0
            and age < D.VERSION_FRESH
        then
            batch.reused = (batch.reused or 0) + 1
            table.remove(D.requests, index)
            D.queued[r.key] = nil
            r.readKeys, r.readAt = saved.keys, saved.at
            completeRequest(r, saved.rows, true)
            return true
        end
    end
    local why = refusal(r, now)
    if why then
        noteHeld(r, why, now)
        return false
    end
    if D.pre then
        if not D.pre.quick and not D.pre.full then
            D.pre.interrupted = D.pre.batch and D.pre.batch.bulk and not D.pre.foreign
            D.pre.foreign = true
        end
        closePre()
        D.quickDone = nil
    end
    -- An item the client has no auction house data for yet: asked for, and the search waits up to
    -- two seconds for it (the server often ignores the search of such an item).
    -- Ordinary items (including recipes) can carry nonzero key levels too. Reuse the
    -- server's owned/browse key instead of first waiting for an ignored zero-level query.
    local cached, every
    if r.inspect then
        cached = { r.inspect.version }
    elseif r.item.kind ~= "commodity" and F.AH.cachedKeys then
        cached, every = F.AH.cachedKeys(r.item)
    end
    local plain = not (cached or r.item.kind == "gear" or D.byName[r.item.id])
    local byName = not plain and not cached and F.AH.canSearchGear()
    if
        not plain
        and not cached
        and r.fast
        and D.batch
        and D.batch.active
        and D.batch.bulk
        and browseForeign(r.item.id)
    then
        noteHeld(r, "foreign_browse", now)
        return false
    end
    if (cached or plain) and F.AH.keyInfoReady and not F.AH.keyInfoReady(r.item, cached and cached[1]) then
        -- Kept per item, not per request: an automatic check or a sniper candidate is a new request
        -- at every try, and its wait never ran out (nothing behind it was ever checked).
        local pendingInfo = priority(r) == 1 and batch and batch.infoAt and batch.infoAt[r.key]
        local since = D.infoSince[r.key] or pendingInfo or now
        D.infoSince[r.key] = since
        -- Some ordinary items (recipes and quest items included) have no
        -- zero-level key. Resolve the real key immediately if we know the name.
        if r == selection and plain and r.item.kind == "item" and F.AH.canSearchGear() and U.itemInfo(r.item.id) then
            byName = true
        elseif now - since < 2 then
            noteHeld(r, "item_info", now)
            return false
        end
    end
    D.infoSince[r.key] = nil
    noteHeld(r, nil, now)
    if index then
        table.remove(D.requests, index)
        D.queued[r.key] = nil
    end
    if r.waitKey then
        D.search, r.waitKey, r.at, r.budgetAt = r, nil, clock(), now
        if not pcall(F.AH.searchKey, r.keys[r.keyIndex], r.inspect) then
            D.search = nil
            completeRequest(r, nil, false)
        end
        F.Engine.changed()
        return true
    end
    -- Cached answers and dropped-message events may fire inside the API call.
    r.at, r.pages, r.budgetAt, r.readKeys = clock(), 0, now, nil
    r.waitPage, r.pruned, r.limited, r.ownSkipped, r.resent = nil, nil, nil, nil, nil
    r.sharedIDs, r.hasBids, r.reused, r.readAt = nil, nil, nil, nil
    D.search, D.lastRequest = r, now
    if r == selection and not r.sentAt then
        F.Engine.urgent = true
    end
    D.sent[#D.sent + 1] = now
    r.attempts = (r.attempts or 0) + 1
    r.sentAt = r.sentAt or now
    F.Log.trace(
        "search.start",
        "%s source %s, priority %d, try %d, queued %.2fs",
        r.key,
        tostring(r.source),
        priority(r),
        r.attempts,
        now - (r.createdAt or now)
    )
    local ok
    -- Gear, and items whose plain search got no answer, are searched by name: a browse lists their
    -- exact item keys, then each key is searched.
    if cached then
        -- Its versions are known from an earlier browse: they are searched straight away.
        r.phase, r.keys, r.keyIndex, r.found, r.foundIDs, r.allComplete = "keys", cached, 0, {}, {}, true
        r.cached = not (r.inspect or r.item.level or r.item.battlePetSpeciesID)
        r.every, r.shared = every and r.item.kind == "gear", {}
        -- Many versions: their prices first, in one query, and only the versions listed are read
        -- (a deal check: only those within its reach). A ring of 35 versions took 25 s of My
        -- auctions' Check prices, one version after another, all but one of them empty.
        if not r.inspect and #cached >= D.VERSION_QUERY and not (r.dealCheck and not D.get(r.key)) then
            local known = not r.listings and seenPrices(r.item.id, cached)
            if known then
                r.foreign = nil
                keepVersions(r, known)
            else
                r.phase, r.foreign = "prices", browseForeign(r.item.id)
                F.Sniper.yield()
                local query
                query, r.asked = versionQuery(r, cached)
                if pcall(F.AH.searchVersions, query) then
                    F.Engine.changed()
                    return true
                end
                r.phase = "keys"
            end
        end
        nextGearKey(r)
        F.Engine.changed()
        return true
    end
    if byName then
        -- Gear: a browse by name first (its item-key versions), then each version (see AH.lua).
        r.phase, r.keys, r.keyIndex, r.found, r.foundIDs, r.allComplete = "browse", nil, 0, {}, {}, true
        r.cached = nil
        -- A browse somebody else sent just before may answer in place of this one.
        r.foreign = browseForeign(r.item.id)
        F.Sniper.yield()
        ok = pcall(F.AH.gearBrowse, r.item)
    else
        r.phase = nil
        ok = pcall(F.AH.search, r.item)
    end
    if not ok and D.search == r then
        D.search = nil
        D.sent[#D.sent] = nil -- the API refused it: nothing was sent
        if r.fast or (r.attempts or 0) >= 3 then
            completeRequest(r, nil, false)
            F.Engine.changed()
            return true
        end
        if index then
            table.insert(D.requests, index, r)
            D.queued[r.key] = r
        end
        return false
    end
    F.Engine.changed()
    return true
end

-- Immediate API, retained for background work and callers that need a started/not-started answer.
function D.request(key, callback, source, fast)
    if D.pending() then
        return false
    end
    local r = newRequest(key, callback, source, nil, fast)
    return r and startRequest(r) or false
end

local function promote(batch, r)
    batch.promoted = batch.promoted or {}
    batch.promoted[r.key] = true
    if batch.live then
        batch.live[r.key] = nil
    end
    r.priority, r.source = math.min(priority(r), 1), "manual"
    batch.send(r.key, nil, nil, r)
end

-- Manual requests are accepted even while throttled or another search is in flight. A repeated
-- key shares that query; each distinct callback is retained and completed once.
-- `ahead`: before the other requests of its priority (a batch's second try of an item).
function D.enqueue(key, callback, identity, fast, ahead, inspect, purpose)
    local listings = purpose == true or purpose == "listings"
    local dealCheck = purpose == "batch"
    local dealPages = dealCheck or purpose == "verify" or purpose == "selection"
    if D.clearing or not F.AH.isOpen() then
        return false
    end
    local r
    if D.search and D.search.key == key then
        r = D.search
    else
        r = D.queued[key]
    end
    local background = D.backgroundRetry
    if background and background.key == key then
        D.backgroundRetry = nil
        if r then
            for _, cb in ipairs(background.callbacks) do
                addCallback(r, cb.run, cb.identity)
            end
        else
            r = background
        end
    end
    if not fast and D.batch and D.batch.active then
        local item = r and r.item or not inspect and U.parseKey(key)
        forgetBatchItem(item and item.id)
    end
    if r then
        r.priority = math.min(priority(r), fast and 1 or 0)
        if
            (listings and not r.listings and (r.pruned or r.limited))
            or (not dealCheck and (r.reused or r.dealCheck and r.pruned))
            or (not dealPages and r.dealPages and r.limited)
        then
            r.restartListings = true
        end
        r.listings = r.listings or listings
        r.source = "manual"
        r.fast = r.fast or fast
        r.dealCheck = r.dealCheck and dealCheck
        r.dealPages = r.dealPages and dealPages
        -- Only a single check asked by a click marks it (not Check all's, which a click starts too).
        r.click = r.click or not fast and F.Engine.interacting()
        addCallback(r, callback, identity)
    else
        r = newRequest(key, callback, "manual", identity, fast, inspect)
        if not r then
            return false
        end
        r.listings, r.dealCheck, r.dealPages = listings, dealCheck, dealPages
        r.click = not fast and F.Engine.interacting()
    end
    if purpose == "selection" then
        selection, r.selectedAt = r, precise()
    end
    if D.search == r then
        F.Engine.changed()
        return true
    end
    if D.queued[key] then
        for i, queued in ipairs(D.requests) do
            if queued == r then
                table.remove(D.requests, i)
                break
            end
        end
    end
    if D.search and before(r, D.search) then
        parkSearch()
    end
    local batch = D.batch
    if not fast and batch and batch.passive and batch.passive[key] then
        batch.passive[key]()
        promote(batch, r)
    elseif not fast and deferred(batch, key) then
        promote(batch, r)
    end
    queueRequest(r, ahead)
    if D.requests[1] == r and precise() >= r.readyAt then
        startRequest(r, 1)
    end
    F.Engine.changed()
    return true
end

-- A Buy row with an unknown ending needs the actual links. Keep its one
-- read in the normal manual queue under a non-tradable key, separate from
-- every deal, order, cached sweep and price verification.
function D.inspectVersion(version, callback, spec)
    local low, high = spec and spec.minLevel or 0, spec and spec.maxLevel or 0
    local key = "browse:" .. version.itemID .. ":" .. (version.itemLevel or 0) .. ":" .. (version.itemSuffix or 0)
    -- Different ranges can return different links for the very same key.
    local inspect = { version = version, minLevel = low, maxLevel = high }
    return D.enqueue(key .. ":" .. low .. ":" .. high, callback, nil, nil, nil, inspect)
end

local function finishSearch(rows, complete)
    local s = D.search
    D.search = nil
    if s.restartListings and not D.clearing and F.AH.isOpen() then
        s.restartListings, s.waitKey, s.waitPage, s.waited = nil, nil, nil, 0
        s.readyAt = precise()
        queueRequest(s, true)
    else
        completeRequest(s, rows, complete)
    end
    F.Engine.changed()
end

-- WoW Forever never answers a search of an item no other player sells. A search with no answer of
-- an item the player has listed, that the last full scan (up to D.ALONE_AGE old) saw no other
-- seller of and no check since saw one of, is that case: answered as "nobody else sells it", its
-- item-key versions kept. Before, each such check waited for nothing, forgot the versions (the next
-- check browsed again) and was sent a second time. Without a lot of the player's own the silence
-- proves nothing (a slow answer, a lot listed after the scan): deals were removed for it.
D.ALONE_AGE = 2 * 3600
local function onlyYours(key)
    local T = F.Trade
    if not T.alone(key, D.ALONE_AGE) then
        return false
    end
    local listed = false
    for _, a in ipairs(T.owned or {}) do
        if a.key == key and not a.sold then
            listed = true
            break
        end
    end
    -- Another seller seen after the scan: a deal checked since, or a price check since with lots.
    local last = F.Scan.last
    local since = last and last.at or 0
    local d = D.get(key)
    local check = T.prices and T.prices[key]
    return listed
        and not (d and (d.verified or 0) >= since)
        and not (check and (check.at or 0) >= since and type(check.rows) == "table" and #check.rows > 0)
end
D.onlyYours = onlyYours

-- An item the player has listed whose search went unanswered, and that the last full scan (of
-- any age) saw no other seller of. On WoW Forever that silence is the usual answer for "nobody else
-- sells it"; sending it once more in the same batch only doubled the wait (30 items: 6 minutes).
-- Such a key is reported once as "no answer" instead of retried. It is never taken as "cheapest".
local function silentOwn(key)
    if not F.Trade.alone(key, math.huge) then
        return false
    end
    for _, a in ipairs(F.Trade.owned or {}) do
        if a.key == key and not a.sold then
            return true
        end
    end
    return false
end

local function routeLimit(route, shopping)
    if route.mode == "shop" then
        return shopping and shopping.max or route.shopMax, true
    end
    return route.exit, false
end

local function dealExit(key, deal)
    local d = deal or D.get(key, "all")
    if not d then
        return
    end
    local shopping = F.Shopping.entry(key)
    local limit, inclusive = shopping and shopping.max, true
    for route in D.eachRoute(d) do
        local price, shop = routeLimit(route, shopping)
        if not U.finite(price) or price <= 0 then
            return
        end
        if not limit or price > limit then
            limit, inclusive = price, shop
        elseif shop and price == limit then
            inclusive = true
        end
    end
    return limit, inclusive
end

local function cheaper(a, b)
    return a.unit < b.unit
end

local function timeoutSearch(s)
    F.Log.trace(
        "search.timeout",
        "%s phase %s, version %d of %d, waited %.1fs",
        s.key,
        tostring(s.phase or "plain"),
        s.keyIndex or 0,
        s.keys and #s.keys or 0,
        s.waited or 0
    )
    if s.phase == "browse" or s.phase == "prices" then
        browseLeft(s) -- its late browse reply must not certify the next item
    end
    -- Gear: the lots of the versions answered so far are kept. They prove another seller, but the
    -- versions without an answer may hold cheaper lots: not a complete list.
    local found = s.phase == "keys" and #s.found > 0 and s.found
    if not found and not s.waitPage and not s.listings and onlyYours(s.key) then
        finishSearch({}, true)
        return
    end
    if s.cached then
        F.AH.forgetKeys(s.item.id)
    end
    if found then
        table.sort(found, cheaper)
        finishSearch(found, false)
        return
    end
    -- The server never answered (not dropped, not an error): a bag check takes it as nobody
    -- selling the item and does not send it again (startBatch).
    D.silentKey = s.key
    finishSearch(nil, false)
    D.silentKey = nil
end

-- The next item-key version of a gear search, or the end of it with every version's rows.
local function appendGear(s, rows, key)
    for _, row in ipairs(rows) do
        if not row.auctionID or not s.foundIDs[row.auctionID] then
            if row.auctionID then
                s.foundIDs[row.auctionID] = true
            end
            row.searchKey = key
            s.found[#s.found + 1] = row
        end
    end
end

local function versionCache(s, create)
    local batch, id = D.batch, s.item.id
    local siblings = batch and batch.active and batch.gearByID and batch.gearByID[id]
    if
        not (siblings and siblings[2] and s.dealCheck and priority(s) == 1 and batch.pending[s.key])
        or s.foreign
        or s.inspect
        or s.listings
        or s.restartListings
    then
        return
    end
    if create then
        batch.versions = batch.versions or {}
        batch.versions[id] = batch.versions[id] or {}
    end
    return batch.versions and batch.versions[id]
end

local function reuseVersion(s, key)
    local cache = versionCache(s)
    local name = versionName(key)
    local saved = cache and cache[name]
    if not saved then
        return false
    end
    local age = clock() - saved.at
    local latest = D.versionSeen[s.item.id]
    local pre = D.batch.prices and D.batch.prices[s.item.id]
    if
        saved.scope ~= F.Engine.scope()
        or age < 0
        or age >= D.VERSION_FRESH
        or latest and latest.at > saved.at
        or pre and pre.at > saved.at
    then
        cache[name] = nil
        return false
    end
    local rows = saved.byName[s.item.name]
    if not rows or not rows[1] then
        return false
    end
    appendGear(s, rows, key)
    s.readAt = math.min(s.readAt or saved.at, saved.at)
    s.reused, s.every = true, false
    D.batch.reused = (D.batch.reused or 0) + 1
    return true
end

function nextGearKey(s)
    s.keyIndex, s.keyPages, s.keyRows = s.keyIndex + 1, 0, nil
    local key = s.keys[s.keyIndex]
    while key and reuseVersion(s, key) do
        s.keyIndex = s.keyIndex + 1
        key = s.keys[s.keyIndex]
    end
    if not key then
        if #s.found == 0 and s.pruned and not s.ownSkipped then
            -- No version holds a lot within the deal's reach: the deal's lot is gone.
            finishSearch({}, s.allComplete)
            return
        end
        if #s.found == 0 and (s.cached or s.ownSkipped) and not (s.listings and s.allComplete and not s.ownSkipped) then
            -- None of the remembered versions is listed now: the ending may have moved to a new
            -- version. Unknown for now; the next check browses again. A version passed over for the
            -- player's own lot proves nothing without another seller's lot found elsewhere.
            if s.cached then
                F.AH.forgetKeys(s.item.id)
            end
            finishSearch(nil, false)
            return
        end
        table.sort(s.found, function(a, b)
            return a.unit < b.unit
        end)
        local shared = s.every and s.allComplete and s.shared
        if
            not shared
            and s.allComplete
            and s.dealCheck
            and not s.limited
            and not s.reused
            and not s.pruned
            and not s.ownSkipped
            and not s.item.level
            and s.item.name
            and s.item.name ~= ""
            and s.found[1]
        then
            shared = { [s.item.name] = s.found }
        end
        finishSearch(s.found, s.allComplete)
        if shared and not s.restartListings then
            D.shareSweep(s.item.id, s.key, shared, s.keys, s.readAt)
        end
        return
    end
    -- Yield between versions: the next frame can serve a new click or purchase first.
    s.phase, s.at, s.waitKey = "keys", clock(), true
    if
        priority(s) == 0
        and (not selection or selection == s)
        and (isClick(s) or not F.Scan.blocking())
        and not F.Trade.busy()
        and F.AH.ready()
    then
        s.waitKey, s.budgetAt = nil, precise()
        if not pcall(F.AH.searchKey, key, s.inspect) then
            finishSearch(nil, false)
        end
    end
end

-- One search went through every version of a gear item, each read to its end: the queued checks
-- of the item's other endings are answered from those lots at once, without a search of their
-- own (Check all searched the same versions again for every ending of one item). An ending with
-- no lot there waits for its own search: the versions remembered may be out of date. `keys`: the
-- versions searched, where the answered requests' callbacks read them (D.versions, bids).
function D.shareSweep(id, done, shared, keys, readAt)
    local answered = {}
    local batch = D.batch
    local function collect(key, rows, r)
        local copy = {}
        for i, row in ipairs(rows) do
            copy[i] = row
        end
        table.sort(copy, cheaper)
        if r then
            answered[#answered + 1] = { r = r, rows = copy }
        else
            batch.sweeps = batch.sweeps or {}
            batch.sweeps[key] = { rows = copy, keys = keys, at = readAt or clock(), scope = F.Engine.scope() }
        end
    end
    for i = #D.requests, 1, -1 do
        local r = D.requests[i]
        if
            r.item.kind == "gear"
            and r.item.id == id
            and not r.item.level
            and r.key ~= done
            and not r.selectedAt
            and not r.waitKey
            and not r.inspect
            and not r.listings
        then
            local rows = shared[r.item.name]
            if rows and rows[1] then
                if priority(r) == 1 and batch and batch.active and batch.pending and batch.pending[r.key] then
                    collect(r.key, rows)
                else
                    table.remove(D.requests, i)
                    D.queued[r.key] = nil
                    collect(r.key, rows, r)
                end
            end
        end
    end
    local siblings = batch and batch.nextFirst and batch.gearByID and batch.gearByID[id]
    for _, i in ipairs(siblings or {}) do
        local key = batch.keys[i]
        local rows = shared[batch.items[i].name]
        if rows and rows[1] and key ~= done and deferred(batch, key) then
            collect(key, rows)
        end
    end
    for i = #answered, 1, -1 do
        local a = answered[i]
        a.r.readKeys, a.r.readAt = keys, readAt
        completeRequest(a.r, a.rows, true)
    end
    if answered[1] then
        F.Engine.changed()
    end
    return #answered
end

-- Browse results while a gear search waits for its versions. Returns true when they were its.
-- A gear search keeps only the versions listed in the browse answer (WoW Forever never answers
-- the search of a version nobody sells); a deal check only those that may hold a lot the deal is
-- decided by (D.VERSION_REACH), from the lowest price of each version. Nothing kept: nobody sells
-- the item now (a deal check: the deal's lot is gone). No price read (a foreign or partial
-- answer): all stay.
function keepVersions(s, known, rows)
    if s.item.kind == "commodity" or s.foreign or not (known or F.AH.browseFull()) then
        return
    end
    local limit = math.huge
    if s.dealCheck then
        local exit = dealExit(s.key)
        if not exit then
            return
        end
        limit = exit * D.VERSION_REACH
    end
    local prices = known or F.AH.versionPrices(s.item.id, rows)
    if next(prices) == nil then
        return
    end
    local kept = {}
    for _, k in ipairs(s.keys) do
        local p = prices[(k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0)]
        if p and p <= limit then
            kept[#kept + 1] = k
        end
    end
    if #kept < #s.keys then
        F.Log.trace("search.versions", "%s %d of %d versions at or under %s", s.key, #kept, #s.keys, tostring(limit))
        s.keys, s.pruned, s.every = kept, true, false
    end
end

local function knownEmptyVersions(s, rejected)
    if not rejected or not rejected.unavailable or #rejected.unavailable ~= rejected.count or not s.asked then
        return false
    end
    for _, k in ipairs(rejected.unavailable) do
        if not s.asked[k.itemID] or not s.asked[k.itemID][versionName(k)] then
            return false
        end
    end
    return true
end

function D.onBrowse(rows, incomplete, rejected)
    local s = D.search
    if s and s.phase == "prices" then
        -- The answer to a deal check's query of its versions' prices: only the versions kept.
        s.phase = "keys"
        if not incomplete or rows and knownEmptyVersions(s, rejected) then
            keepVersions(s, rememberVersions(s, rows), rows)
        end
        nextGearKey(s)
        return true
    end
    if not s or s.phase ~= "browse" then
        return false
    end
    local bids = s.listings and rejected and rejected.bidOnly
    if incomplete and bids and #bids == rejected.count then
        s.hasBids = true
        for _, row in ipairs(bids) do
            F.AH.rememberKey(row.itemKey)
            if rows then
                rows[#rows + 1] = row
            end
        end
        incomplete = false
    end
    if incomplete then
        finishSearch(nil, false)
        return true
    end
    local keys, every = F.AH.gearKeys(s.item.id, s.item.name, rows)
    if not keys then
        if not s.foreign and s.pages < 3 and not F.Scan.blocking() and not F.AH.browseFull() then
            s.pages, s.at = s.pages + 1, clock()
            if pcall(F.AH.browseMore) then
                return true
            end
        end
        finishSearch(nil, false)
        return true
    end
    if #keys == 0 then
        -- A complete browse without the item: nobody sells it. Unknown after three pages, and
        -- unknown when somebody else sent a browse meanwhile (the answer may be theirs).
        if not s.foreign then
            finishSearch({}, true)
        else
            finishSearch(nil, false)
        end
        return true
    end
    s.keys, s.keyIndex = keys, 0
    s.every, s.shared = every and not s.foreign, {}
    if s.foreign then
        -- The versions may come from somebody else's browse: some may be missing, so the rows
        -- found cannot prove there is nothing cheaper.
        s.allComplete = false
    elseif not s.hasBids then
        keepVersions(s, nil, rows)
    end
    nextGearKey(s)
    return true
end

-- A query of Check all or of a gear search waits for its browse answer.
function D.browsing()
    local s = D.search
    return D.pre ~= nil or s ~= nil and (s.phase == "browse" or s.phase == "prices")
end

-- Somebody else sent a browse query (AH.hookBrowse): the answer a gear search waits for may be
-- theirs, so it can no longer prove that nobody sells the item.
function D.onForeignBrowse()
    local s = D.search
    if s and (s.phase == "browse" or s.phase == "prices") then
        s.foreign = true
    end
    if D.pre then
        D.pre.foreign = true
    end
end

local function morePre(pre)
    if
        D.foreground()
        or D.batchPaused()
        or F.Scan.blocking()
        or F.Trade.busy()
        or F.Trade.postingNow()
        or not F.AH.ready(true)
    then
        return
    end
    pre.more, pre.pages = nil, pre.pages + 1
    if not pcall(F.AH.browseMore) then
        pre.failed = true
    end
end

local function preWaiting(pre)
    if D.pre ~= pre or pre.full or pre.foreign or pre.failed or clock() - (pre.progressAt or pre.at) >= D.PRE_WAIT then
        return false
    end
    if pre.more then
        morePre(pre)
    end
    return D.pre == pre and not (pre.full or pre.foreign or pre.failed)
end

-- The answer of Check all's first query (D.PRE_IDS), page by page. Returns true when it was its.
local function usablePage(pre, invalid, rejected)
    if not invalid then
        return true
    end
    if not rejected or rejected.unknown then
        return false
    end
    if not pre.wide then
        for id in pairs(rejected.ids) do
            if not pre.idSet[id] then
                return false
            end
        end
    end
    return true
end

function D.onPreBrowse(rows, whole, incomplete, rejected)
    local pre = D.pre
    if not pre or pre.full or pre.failed then
        return false
    end
    if not usablePage(pre, incomplete, rejected) then
        pre.foreign, pre.reason = true, "unidentified row"
        return true
    end
    local previous = pre.count or 0
    local added = (rows and #rows or 0) + (rejected and rejected.count or 0)
    local full = F.AH.browseFull()
    if not rows or full and not whole then
        local snapshot, invalid, skipped = F.AH.browseResults()
        local count = #snapshot + (skipped and skipped.count or 0)
        if
            not usablePage(pre, invalid, skipped)
            or count < previous + added
            or #snapshot < #pre.rows + (rows and #rows or 0)
        then
            pre.failed, pre.reason = true, "invalid snapshot"
            return true
        end
        for i = #pre.rows + 1, #snapshot - (rows and #rows or 0) do
            F.AH.rememberKey(snapshot[i].itemKey)
        end
        pre.rows, pre.count, pre.rejected = snapshot, count, skipped
    elseif whole then
        pre.rows, pre.count, pre.rejected = rows, added, rejected
    else
        pre.count = previous + added
        for _, r in ipairs(rows) do
            pre.rows[#pre.rows + 1] = r
        end
    end
    pre.answered = true
    local limit = pre.wide and 100 or D.PRE_PAGES
    if pre.count < previous then
        pre.foreign, pre.reason = true, "truncated"
    elseif full then
        pre.full = true
    elseif pre.pages > 0 and pre.count == previous then
        return true
    elseif pre.foreign or pre.pages >= limit or F.Scan.blocking() then
        pre.failed = true
        pre.overflow = not pre.wide and not pre.foreign and pre.pages >= limit and pre.count > 0
    else
        if pre.batch and pre.batch.bulk then
            pre.progressAt = clock()
        end
        pre.more = true
        morePre(pre)
    end
    return true
end

-- A query of Check all is on the way: exact searches and the sniper wait for it (a few seconds).
function D.preFlight()
    return D.pre ~= nil
end

function D.onBrowseFailure()
    if D.pre then
        D.pre.failed, D.pre.reason = true, "browse failure"
        return true
    end
    local s = D.search
    if s and s.phase == "prices" then
        s.phase = "keys"
        nextGearKey(s) -- no prices: every version is searched
        return true
    end
    if not s or s.phase ~= "browse" then
        return false
    end
    finishSearch(nil, false)
    return true
end

local function sameKey(a, b)
    return type(a) == "table"
        and type(b) == "table"
        and a.itemID == b.itemID
        and (a.itemSuffix or 0) == (b.itemSuffix or 0)
        and (a.itemLevel or 0) == (b.itemLevel or 0)
        and (a.battlePetSpeciesID or 0) == (b.battlePetSpeciesID or 0)
end

-- An item-key version holds an auction of the player's own: WoW Forever never answers a search
-- that only the player's own lots match, so its silence is explained.
local function ownVersion(searchKey)
    for _, a in ipairs(F.Trade.owned or {}) do
        if not a.sold and sameKey(a.itemKey, searchKey) then
            return true
        end
    end
    return false
end

-- A whole answer of one commodity or item feeds the sales estimate (F.Scan.observeSearch). Not
-- gear: one ending is spread over several versions.
local function observe(key, kind, rows, searchKey)
    if kind == "gear" then
        return
    end
    local version = kind ~= "commodity" and type(searchKey) == "table" and searchKey
    version = version and (tostring(version.itemLevel) .. ":" .. tostring(version.itemSuffix)) or ""
    F.Scan.observeSearch(key, rows, F.Engine.scope(), version)
end

-- Search results arrived (commodity: itemID; item or gear: item key table).
local function requestPage(s, exact)
    if not F.AH.ready() then
        if not s.waitPage then
            s.at = clock()
        end
        s.waitPage = exact or true
        return
    end
    s.waitPage, s.at = nil, clock()
    if s.phase == "keys" then
        s.keyPages = s.keyPages + 1
    else
        s.pages = s.pages + 1
    end
    local ok, sent
    if exact then
        ok, sent = pcall(F.AH.moreKey, exact)
    else
        ok, sent = pcall(F.AH.more, s.item)
    end
    if (not ok or sent == false) and D.search == s then
        finishSearch(nil, false)
    end
end

function D.onResults(itemID, searchKey)
    if not F.AH.isOpen() then
        return
    end
    local s = D.search
    if s and s.item.id == itemID then
        -- Late events must not certify a selected listing via the passive
        -- learning path, or answer a version we have not sent yet.
        local itemEvent = type(searchKey) == "table"
        if
            s.waitKey
            or itemEvent == (s.item.kind == "commodity")
            or itemEvent and (searchKey.battlePetSpeciesID or 0) ~= (s.item.battlePetSpeciesID or 0)
            or s.selectedAt and s.phase and (s.phase ~= "keys" or not sameKey(searchKey, s.keys[s.keyIndex]))
        then
            return
        end
    end
    if s and s.phase == "keys" and s.item.id == itemID and sameKey(searchKey, s.keys[s.keyIndex]) then
        local ok, rows, complete, count, version = pcall(F.AH.rows, s.item, searchKey, true)
        -- Pages are counted in results (AH.rows), not in the rows kept: a page of only other
        -- endings' or the player's own lots is the page asked for all the same.
        count = ok and (count or #rows) or 0
        if ok and not complete and (s.waitPage or s.keyPages > 0) and count <= (s.keyRows or 0) then
            return -- the same rows again: wait for the page asked for (or the timeout)
        end
        s.keyRows = count
        -- A version with more listings than one page: up to 3 more pages, unless the cheapest
        -- page already reaches past the deal's price.
        local exit = not complete and s.dealPages and dealExit(s.key)
        local last = ok and rows[#rows]
        local enough = complete or (exit and last and last.unit > exit * D.VERSION_REACH)
        if ok and not enough and s.keyPages < ((s.listings or s.inspect) and 50 or 3) then
            requestPage(s, searchKey)
            return
        end
        s.waitPage = nil
        s.limited = s.limited or ok and not complete
        local wholeVersion = ok and complete
        complete = complete or enough
        -- Every ending's lots of this version: the version learns its ending's name (the next check
        -- searches only its own ending's versions), and other deals of the item can be answered
        -- from this sweep (D.shareSweep). A version not read to its end answers no other deal.
        local okNamed, named, all, mixed = pcall(F.AH.versionRows, searchKey, s.inspect, version, not wholeVersion)
        if s.inspect then
            finishSearch(okNamed and all or nil, okNamed and wholeVersion)
            return
        end
        local cache = versionCache(s, okNamed and wholeVersion)
        if cache then
            cache[versionName(searchKey)] = nil
        end
        if not okNamed or not wholeVersion then
            s.every = false
        elseif (named or mixed) and (s.every or cache) then
            local byName = cache and {}
            local readAt = clock()
            s.readAt = s.readAt or readAt
            for _, r in ipairs(all) do
                local name = named or U.keyName(U.linkName(r.link) or "")
                if name == "" or tonumber((r.link or ""):match("|Hitem:(%d+)")) ~= s.item.id then
                    s.every, byName = false, nil
                    break
                end
                r.searchKey = searchKey
                if byName then
                    local matches = byName[name] or {}
                    matches[#matches + 1] = r
                    byName[name] = matches
                end
                if s.every and (not r.auctionID or not s.sharedIDs or not s.sharedIDs[r.auctionID]) then
                    if r.auctionID and #s.keys > 1 then
                        s.sharedIDs = s.sharedIDs or {}
                        s.sharedIDs[r.auctionID] = true
                    end
                    local list = s.shared[name] or {}
                    list[#list + 1] = r
                    s.shared[name] = list
                end
            end
            if byName and next(byName) then
                cache[versionName(searchKey)] = { at = readAt, scope = F.Engine.scope(), byName = byName }
            end
        end
        if ok then
            appendGear(s, rows, searchKey)
            s.allComplete = s.allComplete and complete
        else
            s.allComplete = false
        end
        nextGearKey(s)
        return
    end
    if not s or s.item.id ~= itemID or s.phase then
        D.learn(itemID, searchKey)
        return
    end
    -- The answer comes under the item's exact key (it may carry an item level): read it there, not
    -- under the plain key of the request, which would find no rows.
    local exact = type(searchKey) == "table" and s.item.kind ~= "commodity" and searchKey or nil
    local ok, rows, complete, count = pcall(F.AH.rows, s.item, exact)
    if not ok then
        finishSearch(nil, false)
        return
    end
    -- Callbacks that read the answer themselves (bids) read it there too (D.versions).
    s.readKeys = exact and { exact } or nil
    -- Counted in results, as above: a page of only the player's own lots or of bids is a page too.
    count = count or #rows
    if not complete and (s.waitPage or s.pages > 0) and count <= (s.rows or 0) then
        return -- the same rows again: wait for the page asked for (or the timeout)
    end
    s.rows = count
    -- Enough when complete, or when the cheapest page already reaches past every deal price.
    local exit = not complete and s.dealPages and dealExit(s.key)
    local last = rows[#rows]
    local enough = complete or (exit and last and last.unit > exit * D.VERSION_REACH)
    if not enough and s.pages < (s.listings and 50 or 3) then
        requestPage(s, exact)
        return
    end
    s.waitPage = nil
    if complete then
        observe(s.key, s.item.kind, rows, exact)
    end
    finishSearch(rows, complete or enough)
end

-- The player searched an item in the game's own Buy tab: its listings are a fresh check of the item,
-- so a deal found in them can be bought at once, and a listed deal that is gone disappears.
function D.learn(itemID, searchKey)
    if not F.db or not F.db.settings.learnBrowsing or not D.scope or type(itemID) ~= "number" or not F.AH.isOpen() then
        return
    end
    forgetBatchItem(itemID)
    local kind = F.AH.kindOf(itemID)
    if not kind then
        return
    end
    local keys = {}
    if type(searchKey) == "table" and (searchKey.battlePetSpeciesID or 0) ~= 0 then
        keys[1] = F.AH.browseIdentity({ id = itemID, itemKey = searchKey })
    elseif kind == "gear" then
        local history = F.Data.market(F.db, D.scope).history
        keys = F.Sniper.gearFor(itemID, { scope = D.scope, history = history }) or keys
    else
        keys[1] = U.key(kind, itemID)
    end
    for _, key in ipairs(keys) do
        local ok, rows, complete = pcall(F.AH.rows, U.parseKey(key), searchKey)
        if ok and rows and #rows > 0 then
            if complete then
                observe(key, kind, rows, searchKey)
            end
            -- One gear ending is spread over several item-key versions: a search of one version
            -- is never a complete check of the ending (prices are still learned below).
            D.verifyCallback(key, rows, kind ~= "gear" and (complete or #rows >= 40))
        end
    end
end

function D.onDropped()
    local s = D.search
    if D.pre and not D.pre.full and not s then
        D.pre.foreign, D.pre.reason = true, "dropped"
    end
    if s then
        D.search = nil
        s.waitPage, s.restartListings = nil, nil
        if s.phase == "browse" or s.phase == "prices" then
            -- Its browse may still be answered: the next gear search of another item must not take
            -- that answer for its own; its own retry may.
            browseLeft(s)
        end
        s.readyAt = precise() + 2
        if (s.attempts or 0) >= 3 then
            completeRequest(s, nil, false)
        elseif s.source == "manual" then
            queueRequest(s, true)
        elseif s.source ~= "sniper" or settings().sniper or F.Sniper.quick then
            D.backgroundRetry = s
        else
            completeRequest(s, nil, false)
        end
        F.Engine.changed()
    end
end

function D.setSniper(enabled)
    settings().sniper = enabled and true or false
    if not enabled and not F.Sniper.quick then
        F.Sniper.reset() -- a quick scan under way goes on: it ends on its own (Sniper.endQuick)
    end
    local r = D.backgroundRetry
    if not enabled and not F.Sniper.quick and r and r.source == "sniper" then
        D.backgroundRetry = nil
        completeRequest(r, nil, false)
    end
    F.Engine.changed()
end

-- Work the Stop button ends: a check of a whole page, queued searches, the checks of own
-- auctions, a sale to a merchant, posting queues, a full scan waiting for its answer.
function D.busy()
    local batch = D.batch
    return (batch and batch.active)
        or #D.requests > 1
        or (F.Trade.checkQueue and #F.Trade.checkQueue > 0)
        or (F.Trade.sellingToVendor and F.Trade.sellingToVendor())
        or (F.Scan.job ~= nil)
        or false
end

-- Whether the Stop button has anything of its own to end: checks, a purchase, a merchant sale. A
-- full scan is left out: it runs for minutes on its own, and Check all during it means "check the
-- page" (the checks wait for the scan) rather than "throw the scan away". F.Deals.busy() still
-- counts the scan, so nothing else starts during one.
function D.stoppingWork()
    local batch = D.batch
    return (batch and batch.active)
        or #D.requests > 0
        or (F.Trade.checkQueue and #F.Trade.checkQueue > 0)
        or (F.Trade.sellingToVendor and F.Trade.sellingToVendor())
        or false
end

-- Stops all of it at once (the Stop button): queued and running searches are dropped (an answer
-- still on its way is ignored), the full scan is stopped, the sniper's round ends, a merchant sale
-- stops after what was sent, a Buy first run ends. Settings stay as they are.
function D.stopAll()
    D.clear()
    D.holdUntil = nil
    if F.Trade.checkQueue then
        F.Trade.checkQueue = {}
    end
    -- The own-auction checks still to send were only in that queue (the sent ones were answered by
    -- D.clear): My auctions must not wait for them as "checking" until the house is closed.
    F.Trade.checkingOwned = nil
    if F.Trade.stopVendor then
        F.Trade.stopVendor()
    end
    -- Its frame step would send the check of its next deal at once.
    if F.Trade.runStop then
        F.Trade.runStop()
    end
    if F.Scan.job then
        F.Scan.stop()
    end
    if F.Sniper.reset then
        F.Sniper.reset()
    end
    F.Engine.notify("stopped")
    F.Engine.changed()
end

-- Closing the house cancels queued work too, so reopening cannot replay old selections.
function D.clear()
    D.browseOffer = nil
    D.vendorApproval = nil
    D.sureCache = {}
    D.clearing = true
    local active, requests, background = D.search, D.requests, D.backgroundRetry
    closePre()
    D.quickDone = nil
    if active and (active.phase == "browse" or active.phase == "prices") then
        browseLeft(active) -- its answer may still come, as after a timeout
    end
    if active or requests[1] or background then
        F.Log.trace(
            "search.cancel",
            "%d queued, %s in flight, %s retry",
            #requests,
            active and active.key or "-",
            background and background.key or "-"
        )
    end
    D.search, D.requests, D.queued, D.backgroundRetry = nil, {}, {}, nil
    D.infoSince = {}
    completeRequest(active, nil, false)
    for _, r in ipairs(requests) do
        completeRequest(r, nil, false)
    end
    completeRequest(background, nil, false)
    D.batch = nil
    D.clearing = nil
    F.Engine.changed()
end

local function invalidateScanRows(key, id)
    local last = F.Scan.last
    if not last or last.scope ~= F.Engine.scope() then
        return
    end
    if last.restoreReviews then
        last.restoreReviews.checked[key] = true
    end
    if last.reviews and clearReviews(last.reviews, key) then
        F.Engine.changed()
    end
    local group = last.groups and last.groups[key]
    if last.profileGroups and last.profileGroups[key] then
        local old = last.profileGroups[key]
        last.profileGroups[key] = { key = key, kind = old.kind, id = old.id, rows = {} }
    end
    if group then
        last.checkedGroups = last.checkedGroups or {}
        last.checkedGroups[key] = { key = key, kind = group.kind, id = group.id, rows = {} }
        id = group.id
    end
    if not id and last.waitVendor and next(last.waitVendor) then
        id = U.parseKey(key).id
    end
    local waiting = last.waitVendor and last.waitVendor[id]
    if waiting then
        for i = #waiting, 1, -1 do
            if waiting[i].key == key then
                table.remove(waiting, i)
            end
        end
        if not waiting[1] then
            last.waitVendor[id] = nil
        end
    end
end

function D.canBulk(scope, count)
    return type(scope) == "string" and scope:sub(1, 6) == "deals:" and count >= D.BULK_MIN and F.AH.canSearchKeys()
end

local function rememberVerified(batch)
    batch.wasVerified = {}
    for _, d in ipairs(D.list) do
        if d.verified and batch.keySet[d.key] then
            batch.wasVerified[d] = d.verified
        end
    end
end

local function sharePending(batch)
    if D.search and deferred(batch, D.search.key) then
        promote(batch, D.search)
    end
    for _, r in ipairs(D.requests) do
        if deferred(batch, r.key) then
            promote(batch, r)
        end
    end
end

local function finishBatch(batch)
    local held = batch.heldKeys and #batch.heldKeys > 0
    batch.active = batch.done < batch.total or held or false
    if not batch.active then
        batch.items, batch.nextFirst, batch.pre, batch.gearByID, batch.prices = nil, nil, nil, nil, nil
        batch.versions = nil
        batch.wasVerified, batch.live, batch.leads, batch.sweeps, batch.infoAt = nil, nil, nil, nil, nil
        if not D.clearing then
            if batch.failed > 0 and not batch.bulk then
                D.reportUnanswered(batch)
            end
            if batch.bulk then
                D.quickDone, D.quickAt = nil, clock()
            end
            D.reportBatchTime(batch)
        end
    end
    F.Engine.changed()
end

local function sendBatch(batch, first)
    if (batch.verifyDeals or batch.screenPrices) and batch.total > 1 and D.startPre(batch, first) then
        return
    end
    local last = batch.total
    if (batch.verifyDeals or batch.screenPrices) and F.AH.canBrowse() and last >= first + D.PRE_IDS then
        last = first + D.PRE_IDS - 1
        batch.nextFirst = last + 1
        sharePending(batch)
    end
    for i = first, last do
        if D.batch ~= batch then
            break
        end
        batch.send(batch.keys[i])
    end
end

-- A click captures the complete current category before sending anything. Each accepted key has
-- one completion callback, including a vanished deal, a timeout, and a cancelled request.
-- `mode`: true = deal checks (a deal is kept, updated or dropped), false = price checks (Check
-- price), or a function(key, complete) that sends a page's own check and returns true when accepted.
local function checkFailed(key)
    if D.clearing then
        return
    end
    local d = D.get(key, "all")
    if d then
        for route in D.eachRoute(d) do
            route.verified, route.checkFailed = nil, true
        end
    end
    local reviews = F.Scan.last and F.Scan.last.reviews
    if reviews then
        for _, rows in pairs(reviews) do
            if rows[key] then
                rows[key].checkedAt, rows[key].checkFailed = nil, true
            end
        end
    end
    F.Engine.changed()
end

function D.startBatch(scope, keys, mode, bulk, liveLimit)
    local verifyDeals = mode == true
    if D.clearing or not F.AH.isOpen() or D.batch and D.batch.active then
        return false
    end
    local snapshot, seen, items = {}, {}, {}
    for _, key in ipairs(keys or {}) do
        local item = not seen[key] and U.parseKey(key)
        if item then
            snapshot[#snapshot + 1] = key
            seen[key] = #snapshot
            items[#snapshot] = item
        end
    end
    local last = F.Scan.last
    local current = last and last.scope == F.Engine.scope() and last.listed and clock() - (last.at or 0) <= 1200
    local batch = {
        scope = scope,
        screenPrices = mode == false
            and (scope == "crafting" or scope == "levelling" or scope == "journal")
            and #snapshot >= D.BULK_MIN
            and not current
            and F.AH.canSearchKeys(),
        bulk = verifyDeals and bulk == true and D.canBulk(scope, #snapshot),
        provisional = 0,
        verifyDeals = verifyDeals,
        keys = snapshot,
        items = items,
        total = #snapshot,
        done = 0,
        failed = 0,
        failedKeys = {},
        active = #snapshot > 0,
        keySet = seen,
    }
    local strategy = verifyDeals and type(scope) == "string" and scope:match("^deals:(.+)$")
    local reviews = strategy and reviewRows(strategy)
    if reviews and next(reviews) then
        batch.leads = {}
        for _, key in ipairs(snapshot) do
            batch.leads[key] = reviews[key]
        end
        for _, d in ipairs(D.list) do
            if batch.leads[d.key] and D.route(d, strategy) then
                batch.leads[d.key] = nil
            end
        end
    end
    if batch.bulk then
        batch.liveLimit, batch.live = liveLimit or 0, {}
        rememberVerified(batch)
        batch.settled = 0
    end
    D.batch = batch
    batch.startAt, batch.preciseAt = clock(), precise()
    F.Log.trace(
        "batch.start",
        "%s %d items, mode %s",
        tostring(scope),
        #snapshot,
        batch.bulk and "bulk" or type(mode) == "function" and "custom" or tostring(mode)
    )
    batch.pending = {}
    local ready, cursor, publishing = {}, 1, false
    batch.passive = {}
    local function publish(index, action)
        if batch.bulk then
            if action then
                action()
            end
            return
        end
        ready[index] = action or true
        if publishing or index ~= cursor then
            return
        end
        publishing = true
        while ready[cursor] and D.batch == batch and not D.clearing do
            local nextAction = ready[cursor]
            ready[cursor] = nil
            cursor = cursor + 1
            if nextAction ~= true then
                nextAction()
            end
        end
        publishing = false
    end
    local function send(key, settled, ahead, request, observedAt)
        if not request and not ahead and batch.promoted and batch.promoted[key] then
            return
        end
        local finished = false
        local function complete(_, rows, completeRows)
            if finished or D.clearing then
                return
            end
            finished = true
            if batch.pending[key] == complete then
                batch.pending[key] = nil
            end
            -- A price check is answered by the cheapest lots (the search is sorted by price); a
            -- deal check needs the whole list of the item.
            local success = settled ~= nil or rows ~= nil and (completeRows or (mode == false and #rows > 0))
            if settled == "price" then
                invalidateScanRows(key)
                D.remove(key) -- the lowest price is at or above what the deal sells for
            elseif verifyDeals then
                local ok, err = pcall(D.verifyCallback, key, rows, completeRows)
                if not ok then
                    F.Engine.report(err)
                    success = false
                end
            end
            if not success and verifyDeals then
                checkFailed(key)
            end
            batch.done = batch.done + 1
            if batch.bulk and success and not settled then
                if D.get(key, "all") or reviews and reviews[key] then
                    batch.exact = (batch.exact or 0) + 1
                else
                    batch.settled = batch.settled + 1
                end
            end
            F.Log.trace(
                "batch.item",
                "%s %d/%d %s%s",
                key,
                batch.done,
                batch.total,
                success and "ok" or "no answer",
                settled and (" settled " .. tostring(settled)) or ""
            )
            if not success then
                batch.failed = batch.failed + 1
                batch.failedKeys[#batch.failedKeys + 1] = key
                -- Silence on a bag check is the server's "nobody sells it": not sent again.
                if mode == false and rows == nil and ((scope == "sell" and D.silentKey == key) or silentOwn(key)) then
                    batch.noRetry = batch.noRetry or {}
                    batch.noRetry[key] = true
                end
            end
            -- A search without an answer is sent once more at once, ahead of the rest: the batch
            -- goes top to bottom as the page is sorted. Sent again at the end of the batch, it
            -- left a row above the one being checked showing its old scan status, as if skipped.
            if not success and not (batch.noRetry and batch.noRetry[key]) and D.batch == batch and not D.clearing then
                batch.noRetry = batch.noRetry or {}
                batch.noRetry[key] = true
                batch.retried = true
                batch.done, batch.failed = batch.done - 1, batch.failed - 1
                batch.failedKeys[#batch.failedKeys] = nil
                F.Log.trace("batch.retry", "%s sent again at once", key)
                batch.send(key, nil, true)
                F.Engine.changed()
                return
            end
            if batch.keySet[key] >= cursor then
                publish(batch.keySet[key])
            end
            if not publishing then
                finishBatch(batch)
            end
        end
        local function answer(action)
            local index = batch.keySet[key]
            if index == cursor then
                action()
            else
                batch.passive[key] = function()
                    ready[index], batch.passive[key] = nil, nil
                end
                publish(index, function()
                    batch.passive[key] = nil
                    action()
                end)
            end
        end
        batch.pending[key] = complete
        if request then
            addCallback(request, complete)
            return
        end
        -- Settled by Check all's first query (D.PRE_IDS): nobody sells the item, or its lowest price
        -- leaves the deal no profit.
        if settled and mode ~= false then
            answer(function()
                batch.settled = (batch.settled or 0) + 1
                complete(key, settled == "absent" and {} or nil, settled == "absent")
            end)
            return
        end
        -- A price check of an item a fresh full scan saw no lot of: nobody else sells it, and the
        -- server would not answer the search (WoW Forever). Checking the bags trusts a scan up to
        -- D.BAG_SCAN_AGE old: each such item waited for that silence, 36 items took minutes.
        if
            mode == false and (settled == "absent" or F.Scan.notListed(key, scope == "sell" and D.BAG_SCAN_AGE or nil))
        then
            local at = observedAt or F.Engine.clock()
            answer(function()
                local price = F.Trade.prices[key]
                if not price or (price.at or 0) < at then
                    F.Trade.prices[key] = { rows = {}, at = at }
                    F.Trade.noAnswer[key] = nil
                end
                if settled then
                    batch.settled = (batch.settled or 0) + 1
                end
                complete(key, {}, true)
            end)
            return
        end
        -- Check all on My auctions. An item of the player's that the last full scan (up to
        -- D.ALONE_AGE old) saw no other seller of, and no check since saw one of: its search would
        -- wait D.FAST_WAIT for an answer WoW Forever never sends. Answered at once as "only
        -- yours as of the scan" (asOf); the page says how old that is and a Search button sends a
        -- real search for one item. Only this page: Undercuts and buying always search.
        if mode == false and scope == "auctions" and onlyYours(key) then
            local lastScan = F.Scan.last
            local at = F.Engine.clock()
            answer(function()
                local price = F.Trade.prices[key]
                if not price or (price.at or 0) < at then
                    F.Trade.prices[key] = { rows = {}, at = at, asOf = lastScan and lastScan.at }
                end
                complete(key, {}, true)
            end)
            return
        end
        local accepted
        if type(mode) == "function" then
            accepted = mode(key, complete, ahead)
        elseif verifyDeals then
            local purpose = not (batch.leads and batch.leads[key]) and "batch" or nil
            accepted = D.enqueue(key, complete, complete, true, ahead, nil, purpose)
        else
            accepted = F.Trade.checkPrice(key, complete, true, ahead)
        end
        if not accepted then
            -- Refused right now: a full scan waiting for its answer holds every search that is
            -- not the player's own click, and the game's throttle holds one too. That is not an
            -- answer, so the key is not counted as failed (which told the player "no answer for:
            -- ..." for searches that were never sent): it waits for the batch's next pass, which
            -- goes as soon as the scan settles. A key already waiting is not queued twice.
            if F.Scan.blocking() and not (batch.heldSet and batch.heldSet[key]) then
                batch.heldSet = batch.heldSet or {}
                batch.heldSet[key] = true
                batch.heldKeys = batch.heldKeys or {}
                batch.heldKeys[#batch.heldKeys + 1] = key
                return
            end
            if F.Scan.blocking() then
                return -- already waiting: the next pass has it
            end
            complete(key, nil, false)
        end
    end
    batch.send = send
    local requested = {}
    for i, item in ipairs(batch.items) do
        if verifyDeals and item.kind == "gear" and not item.level then
            batch.gearByID = batch.gearByID or {}
            local siblings = batch.gearByID[item.id] or {}
            batch.gearByID[item.id] = siblings
            siblings[#siblings + 1] = i
        end
        if F.AH.keyInfoReady and not requested[item.id] then
            requested[item.id] = true
            local cached = item.kind ~= "commodity" and F.AH.cachedKeys and F.AH.cachedKeys(item, true)
            local ok, keyReady = pcall(F.AH.keyInfoReady, item, cached and cached[1])
            if ok and not keyReady then
                batch.infoAt = batch.infoAt or {}
                batch.infoAt[batch.keys[i]] = precise()
            end
        end
    end
    if batch.bulk then
        batch.nextFirst = 1
        sharePending(batch)
        D.batchRetry()
    else
        sendBatch(batch, 1)
    end
    F.Engine.changed()
    return batch.total
end

local function screening(batch, key)
    if batch.retryOnly then
        return batch.live[key] == "retry"
    end
    return not (batch.promoted and batch.promoted[key])
end

function D.startPre(batch, first)
    if D.pre and D.pre.quick then
        closePre()
        D.quickDone = nil
    end
    if D.pre or D.search or D.foreground() or browseForeign(nil) or F.Shopping.lookup then
        if batch.bulk then
            batch.nextFirst = first
            return true
        end
        return false
    end
    if not batch.bulk and not F.AH.canSearchKeys() then
        return false
    end
    if F.Scan.blocking() or F.Trade.busy() or F.Trade.postingNow() or D.batchPaused() then
        batch.nextFirst = first
        return true
    end
    local blocked = F.Sniper.inFlight() or not F.AH.ready()
    if blocked then
        batch.waitAt = batch.waitAt or clock()
        if clock() - batch.waitAt < (batch.bulk and F.AH.STUCK + 1 or D.PRE_WAIT) then
            batch.nextFirst = first
            return true
        end
        if not batch.bulk then
            return false
        end
    end
    batch.waitAt = nil
    local ids, idSet, last = {}, {}, batch.total
    local query, versions = {}, {}
    local wide = batch.wide
    local limit = batch.limit or D.PRE_IDS
    for i = first, last do
        local item = batch.items[i]
        local id = item.id
        if screening(batch, batch.keys[i]) then
            if batch.bulk and not wide then
                local k = F.AH.dealKey(item)
                local v = versionName(k)
                if not versions[id] or not versions[id][v] then
                    if #query >= limit then
                        last = i - 1
                        break
                    end
                    versions[id] = versions[id] or {}
                    versions[id][v] = true
                    query[#query + 1] = k
                end
            elseif not wide and not idSet[id] and #ids >= limit then
                last = i - 1
                break
            end
            if not idSet[id] then
                idSet[id] = true
                ids[#ids + 1] = id
            end
        end
    end
    if #ids == 0 then
        if batch.bulk then
            D.startLive(batch)
        end
        return true
    end
    F.Sniper.yield()
    local pre = { batch = batch, ids = ids, idSet = idSet, rows = {}, pages = 0, at = clock() }
    pre.first, pre.last, pre.house = first, last, F.Engine.scope()
    pre.wide = wide
    D.pre, batch.pre = pre, pre
    local sent
    if not blocked then
        if wide then
            sent = pcall(F.AH.browse)
        elseif batch.bulk then
            sent = pcall(F.AH.searchVersions, query)
        else
            sent = pcall(F.AH.searchKeys, ids)
        end
    end
    if not sent then
        if not batch.bulk then
            D.pre, batch.pre = nil, nil
            return false
        end
        pre.failed, pre.reason = true, blocked and "throttle" or "request refused"
    end
    -- An answer inside the call (D.onPreBrowse) may have finished it already.
    D.preStep(batch)
    return true
end

local function endingPrices(id)
    local keys = type(F.db.itemKeys) == "table" and F.db.itemKeys[id]
    if type(keys) == "table" and type(keys.list) == "table" then
        local base
        for _, v in ipairs(keys.list) do
            if type(v) ~= "table" or v.mixed then
                return false
            end
            local ending = U.endingName(id, v.s)
            if v.e and v.e ~= ending then
                return false
            end
            if v.n and v.n ~= "" and v.n ~= ending then
                base = base or U.keyName(U.itemInfo(id) or "")
                if v.n ~= base then
                    return false
                end
            end
        end
    end
    return {}
end

local function lowestOf(pre)
    local low, prices = {}, pre.batch and {} or nil
    local endings = pre.batch and pre.batch.bulk and {}
    local quantities = pre.batch and pre.batch.leads and {}
    if pre.wide then
        local selected = {}
        for _, r in ipairs(pre.rows) do
            if pre.idSet[r.id] then
                selected[#selected + 1] = r
            end
        end
        pre.rows = selected
    end
    for _, r in ipairs(pre.rows) do
        if type(r) ~= "table" or r.itemKey and type(r.itemKey) ~= "table" then
            return nil
        end
        local k = r.itemKey
        local id = k and k.itemID or r.id
        local price, qty = r.minPrice, r.totalQuantity or r.qty
        if not pre.idSet[id] or not U.finite(price) or price <= 0 or not U.finite(qty) or qty <= 0 then
            pre.reason = "unexpected row"
            return nil
        end
        low[id] = math.min(low[id] or price, price)
        if quantities then
            quantities[id] = (quantities[id] or 0) + qty
        end
        if endings and endings[id] ~= false then
            local suffix = k and k.itemSuffix
            local name = U.finite(suffix) and suffix > 0 and U.endingName(id, suffix)
            local byName = name and (endings[id] or endingPrices(id))
            if byName then
                byName[name] = math.min(byName[name] or price, price)
            end
            endings[id] = byName or false
        end
        if prices and k and U.finite(k.itemSuffix) and k.itemSuffix ~= 0 and U.finite(k.itemLevel) then
            local version = versionName(k)
            local seen = prices[id] or {}
            prices[id] = seen
            seen[version] = math.min(seen[version] or price, price)
        end
    end
    pre.prices, pre.endings, pre.quantities = prices, endings, quantities
    return low
end

-- The lowest price of the item is at or above what the deal sells for: no profit is left.
local function above(key, price, d)
    local limit, inclusive = dealExit(key, d)
    return limit and (price > limit or price == limit and not inclusive)
end

local function screenRoutes(d, price)
    local shopping = F.Shopping.entry(d.key)
    local keep, dropped = false, false
    for route in D.eachRoute(d) do
        local limit, inclusive = routeLimit(route, shopping)
        if not U.finite(limit) or limit <= 0 then
            return d
        end
        if price > limit or price == limit and not inclusive then
            dropped = true
        else
            if route.key ~= d.key then
                return d
            end
            keep = true
        end
    end
    if not dropped then
        return d
    end
    if not keep then
        return shopping and shopping.max and price <= shopping.max and d or nil
    end
    local surviving = {}
    for route in D.eachRoute(d) do
        local limit, inclusive = routeLimit(route, shopping)
        if price < limit or inclusive and price == limit then
            surviving[routeOf(route)] = route
        end
    end
    return regroup(d, surviving.flip, surviving.vendor, surviving.shop, surviving.disenchant, surviving.median)
end

function D.startLive(batch)
    local live = batch.live
    if not live or not next(live) then
        return
    end
    if not batch.wide and (batch.unresolved or 0) >= D.BULK_RECOVERY then
        batch.retryOnly, batch.wide, batch.nextFirst = true, true, 1
        batch.unresolved = 0
        F.Engine.changed()
        return
    end
    batch.live, batch.checkingLots = nil, true
    batch.listingStart = batch.done
    local current = {}
    for _, d in ipairs(D.list) do
        if live[d.key] then
            current[d.key] = d
        end
    end
    for _, key in ipairs(batch.keys) do
        if D.batch ~= batch or not batch.active then
            break
        end
        if live[key] then
            local d = current[key] or batch.leads and batch.leads[key]
            if not d then
                batch.done, batch.settled = batch.done + 1, batch.settled + 1
            elseif d.verified and d.verified >= batch.startAt and batch.wasVerified[d] ~= d.verified then
                batch.exact, batch.done = (batch.exact or 0) + 1, batch.done + 1
            else
                batch.send(key)
            end
        end
    end
    if D.batch == batch and batch.active then
        finishBatch(batch)
    end
end

local function uncertain(pre, low, item)
    if not low or pre.rejected and pre.rejected.ids[item.id] then
        return true
    end
    if not low[item.id] then
        return pre.wide or pre.rejected ~= nil or item.kind == "gear"
    end
    return false
end

local function screenReview(batch, pre, low, i, d, now)
    local item = batch.items[i]
    if uncertain(pre, low, item) then
        return "retry"
    end
    local price = low[item.id]
    if not price then
        invalidateScanRows(d.key, item.id)
        D.remove(d.key)
        return
    end
    if item.kind == "item" then
        return "exact"
    end
    local unit = price
    if item.kind == "gear" then
        local endings = pre.endings[item.id]
        unit = endings and endings[item.name]
        if not unit then
            return "exact"
        end
    end
    d.provisional, d.browseUnit, d.checkFailed, d.checkedAt = now, unit, nil, nil
    if d.mode == "vendor" and d.vendor and F.AH.vendorPrice(item.id) == d.vendor then
        local t = F.Market.thresholds(settings())
        local gain = d.vendor - unit
        local total = gain * pre.quantities[item.id]
        local belowUnit = gain < math.max(1, t.vendorMinProfit)
        if gain > 0 and (belowUnit or total < t.vendorMinDeal or gain / unit < t.vendorMinROI) then
            if item.kind == "gear" then
                local keys = F.AH.cachedKeys(item)
                local seen = pre.prices[item.id]
                for _, k in ipairs(keys or {}) do
                    if not seen or not seen[versionName(k)] then
                        return "exact"
                    end
                end
            end
            d.review = belowUnit and "unit" or total < t.vendorMinDeal and "total" or "roi"
            return "review"
        end
    end
    return true
end

local function bulkResults(batch, pre, low)
    local now, kept = clock(), 0
    local changedOrder, present = false, {}
    for _, d in ipairs(D.list) do
        local index = batch.keySet[d.key]
        if
            index
            and index >= pre.first
            and index <= pre.last
            and screening(batch, d.key)
            and not (batch.leads and batch.leads[d.key])
        then
            local item = batch.items[index]
            local retry = uncertain(pre, low, item)
            local price = not retry and low[item.id]
            local endings = price and item.kind == "gear" and not d.anyEnding and pre.endings[item.id]
            local unit = item.kind == "commodity" and price or endings and endings[item.name]
            price = unit or price
            if d.verified and d.verified >= batch.startAt and batch.wasVerified[d] ~= d.verified then
                batch.live[d.key] = nil
                batch.promoted = batch.promoted or {}
                batch.promoted[d.key] = true
                batch.done = batch.done + 1
                batch.exact = (batch.exact or 0) + 1
            else
                local previous = d
                if retry then
                    present[index] = "retry"
                elseif not price then
                    d = nil
                elseif item.kind == "gear" then
                    if endings and not unit or above(d.key, price, d) then
                        present[index] = "retry"
                        price, unit = nil, nil
                    end
                elseif item.kind ~= "item" then
                    d = screenRoutes(d, price)
                end
                if not d then
                    invalidateScanRows(previous.key, item.id)
                else
                    present[index] = present[index] or true
                    changedOrder = changedOrder or previous ~= d or d.verified ~= nil
                    for route in D.eachRoute(d) do
                        route.verified, route.provisional, route.tried = nil, price and now or nil, now
                        route.browseUnit, route.checkFailed = unit or nil, nil
                    end
                end
            end
        end
        if d then
            kept = kept + 1
            if D.list[kept] ~= d then
                D.list[kept] = d
            end
        end
    end
    for i = #D.list, kept + 1, -1 do
        D.list[i] = nil
    end
    if changedOrder then
        table.sort(D.list, order)
    end
    for i = pre.first, pre.last do
        local key = batch.keys[i]
        if screening(batch, key) then
            batch.live[key] = nil
            if batch.leads and batch.leads[key] then
                present[i] = screenReview(batch, pre, low, i, batch.leads[key], now)
            end
            if not present[i] then
                batch.settled = batch.settled + 1
                batch.done = batch.done + 1
            elseif present[i] == "retry" then
                batch.live[key] = "retry"
                batch.unresolved = (batch.unresolved or 0) + 1
            elseif present[i] == "exact" then
                batch.live[key] = true
            elseif batch.liveLimit > 0 and present[i] ~= "review" then
                batch.liveLimit = batch.liveLimit - 1
                batch.live[key] = true
            else
                batch.provisional = batch.provisional + 1
                batch.done = batch.done + 1
            end
        end
    end
    if not batch.retryOnly then
        batch.screened = pre.last
    end
    if not batch.nextFirst and next(batch.live) then
        D.startLive(batch)
    else
        finishBatch(batch)
    end
end

-- Called every frame while the first query waits: once it is answered (or D.PRE_WAIT passed),
-- each item is settled from it or gets its exact search.
function D.preStep(batch)
    local pre = batch.pre
    if not pre then
        return false
    end
    if preWaiting(pre) then
        return true
    end
    if D.pre == pre then
        closePre()
    end
    batch.pre = nil
    local low = pre.full and not pre.foreign and not pre.failed and pre.house == F.Engine.scope() and lowestOf(pre)
    batch.preAnswered = pre.answered or false
    if low and pre.prices then
        batch.prices = batch.prices or {}
        for id, prices in pairs(pre.prices) do
            if not (pre.rejected and pre.rejected.ids[id]) then
                batch.prices[id] = { prices = prices, at = pre.at, scope = pre.house }
            end
        end
    end
    local last = pre.last
    if last < batch.total then
        batch.nextFirst = last + 1
    end
    if batch.bulk then
        local rejected = pre.rejected
        F.Log.trace(
            "batch.browse",
            "%s %d ids, %d pages, %d usable rows, %d empty, %d malformed, %s",
            pre.wide and "house" or "keys",
            #pre.ids,
            pre.pages + 1,
            #pre.rows,
            rejected and rejected.empty or 0,
            rejected and rejected.count - rejected.empty or 0,
            pre.reason or (low and "complete" or pre.foreign and "foreign" or pre.failed and "failed" or "timeout")
        )
        if pre.interrupted or pre.overflow and #pre.ids > 1 then
            if pre.overflow then
                batch.limit = math.max(1, math.floor(#pre.ids / 2))
            end
            batch.nextFirst = pre.first
        elseif
            not pre.wide
            and batch.total - pre.first + 1 >= D.BULK_RECOVERY
            and (not low or not next(low))
            and pre.house == F.Engine.scope()
        then
            batch.wide, batch.nextFirst = true, pre.first
        else
            bulkResults(batch, pre, low)
        end
        return true
    end
    for i = pre.first, last do
        if D.batch ~= batch or not batch.active then
            return true
        end
        local key, item = batch.keys[i], batch.items[i]
        local settled
        if not uncertain(pre, low, item) then
            local price = low[item.id]
            if batch.screenPrices then
                if item.kind == "commodity" and not price and next(low) and not pre.rejected then
                    settled = "absent"
                end
            elseif not price then
                settled = "absent"
            elseif item.kind ~= "item" then
                -- Gear and commodities: the browse price is one unit's (an item stack's is not).
                if not (batch.leads and batch.leads[key]) and above(key, price) then
                    settled = "price"
                end
            end
        end
        batch.send(key, settled, nil, nil, pre.at)
    end
    F.Engine.changed()
    return true
end

-- Starts the quick check (D.QUICK_AGE) when it is due and nothing else waits; true when sent.
-- More than D.PRE_IDS items: the next query goes the next idle frame (D.quickDone: ids asked).
function D.quickCheck(now)
    if not D.quickDone and now - math.max(D.listAt or 0, D.quickAt or 0) < D.QUICK_AGE then
        return false
    end
    if
        D.pre
        or D.search
        or #D.list == 0
        or (D.batch and D.batch.active)
        or not F.AH.canSearchKeys()
        or browseForeign(nil)
        -- Peeked: the one message a stuck throttle lets through is not spent on background work.
        or not F.AH.ready(true)
        or F.Scan.blocking()
        or F.Trade.busy()
        or F.Sniper.inFlight()
        or (F.AH.nativeShown and F.AH.nativeShown())
    then
        return false
    end
    if not D.quickDone then
        D.quickDone = {}
    end
    local ids, idSet = {}, {}
    for _, d in ipairs(D.list) do
        local item = U.parseKey(d.key)
        if item and not idSet[item.id] and not D.quickDone[item.id] then
            idSet[item.id] = true
            ids[#ids + 1] = item.id
            if #ids >= D.PRE_IDS then
                break
            end
        end
    end
    if #ids == 0 then
        D.quickDone, D.quickAt = nil, now
        return false
    end
    for _, id in ipairs(ids) do
        D.quickDone[id] = true
    end
    F.Sniper.yield()
    local pre = { quick = true, ids = ids, idSet = idSet, rows = {}, pages = 0, at = now }
    D.pre = pre
    if not pcall(F.AH.searchKeys, ids) then
        D.pre, D.quickDone, D.quickAt = nil, nil, now
        return false
    end
    F.Log.trace("quick.check", "%d items asked", #ids)
    return true
end

-- Every frame while the quick check waits: once answered (or D.PRE_WAIT passed), the deals the
-- answer proves stale leave the list. An answer not whole, or another query's, removes nothing.
function D.quickStep()
    local pre = D.pre
    if not F.AH.isOpen() then
        D.pre, D.quickDone = nil, nil
        return
    end
    if preWaiting(pre) then
        return
    end
    closePre()
    local low = pre.full and not pre.foreign and not pre.failed and lowestOf(pre)
    if not low then
        D.quickDone, D.quickAt = nil, clock()
        F.Log.trace("quick.check", "no whole answer: nothing removed")
        return
    end
    local removed = 0
    for i = #D.list, 1, -1 do
        local d = D.list[i]
        local item = U.parseKey(d.key)
        local price = item and low[item.id]
        local fresh = (d.verified or 0) >= pre.at or (d.found or 0) >= pre.at
        local stale = false
        if item and pre.idSet[item.id] and not fresh and not uncertain(pre, low, item) then
            if not price then
                stale = true
            elseif item.kind ~= "item" then
                -- Gear and commodities: the browse price is one unit's (an item stack's is not).
                stale = above(d.key, price, d)
            end
        end
        if stale then
            invalidateScanRows(d.key, item.id)
            table.remove(D.list, i)
            removed = removed + 1
        end
    end
    F.Log.trace("quick.check", "%d items answered, %d deals removed", #pre.ids, removed)
    if removed > 0 then
        F.Log.add(
            "scan",
            string.format(
                F.Locale.text("Quick check: %d deals nobody sells any more or without profit removed."),
                removed
            )
        )
        F.Engine.changed()
    end
end

-- How long Check all took, in the log: the measure the 30 seconds are judged by in the game.
function D.reportBatchTime(batch)
    if batch.timeReported or not batch.startAt then
        return
    end
    batch.timeReported = true
    local seconds = clock() - batch.startAt
    local exact = batch.preciseAt and precise() - batch.preciseAt or seconds
    F.Log.stat("batch." .. tostring(batch.scope) .. ".s", exact)
    if batch.total > 0 then
        F.Log.stat("batch.perItem.s", exact / batch.total)
    end
    if batch.reused then
        F.Log.stat("batch.reused", batch.reused)
    end
    F.Log.trace(
        "batch.end",
        "%s %d items in %.1fs, settled %d, no answer %d, stalls %d, provisional %d, verified %d, fallback %d",
        tostring(batch.scope),
        batch.total,
        exact,
        batch.settled or 0,
        batch.failed or 0,
        batch.stalls or 0,
        batch.provisional or 0,
        batch.exact or 0,
        batch.unresolved or 0
    )
    D.lastBatch = {
        scope = batch.scope,
        total = batch.total,
        seconds = seconds,
        reused = batch.reused or 0,
        settled = batch.settled or 0,
        bulk = batch.bulk,
        provisional = batch.provisional or 0,
        exact = batch.exact or 0,
        failed = batch.failed,
    }
    if batch.bulk then
        F.Log.add(
            "scan",
            string.format(
                F.Locale.text(
                    "Check all: %d items in %d s (%d verified, %d price only, %d removed, %d without an answer)."
                ),
                batch.total,
                math.floor(seconds + 0.5),
                batch.exact or 0,
                batch.provisional,
                batch.settled or 0,
                batch.failed
            )
        )
        return
    end
    F.Log.add(
        "scan",
        string.format(
            F.Locale.text("Check all: %d items in %d s (%d settled by price checks, %d without an answer)."),
            batch.total,
            math.floor(seconds + 0.5),
            batch.settled or 0,
            batch.failed
        )
    )
end

function D.batchRetry()
    local batch = D.batch
    if D.pre and D.pre.quick then
        D.quickStep()
    elseif D.pre and (D.pre.batch ~= batch or not F.AH.isOpen()) then
        D.pre = nil -- its batch ended or was cancelled: nothing waits for the answer
    end
    if not batch or not batch.active or not F.AH.isOpen() then
        return
    end
    if batch.pre then
        D.preStep(batch)
        return
    end
    local first = batch.nextFirst
    if first and not next(batch.pending) then
        if D.search or D.foreground() then
            return
        end
        batch.nextFirst = nil
        sendBatch(batch, first)
        return
    end
    -- Held searches first: the player's Check all should start the moment the scan settles, not
    -- after the unanswered ones have been tried again.
    local held = batch.heldKeys
    if held and #held > 0 and not F.Scan.blocking() then
        batch.heldKeys, batch.heldSet = nil, nil
        for _, key in ipairs(held) do
            if D.batch ~= batch then
                return
            end
            batch.send(key)
        end
    end
end

-- The items still without an answer after the second try, named in the chat once. On WoW Forever
-- the server does not answer a search for an item nobody else sells.
function D.reportUnanswered(batch)
    local names = {}
    for _, key in ipairs(batch.failedKeys) do
        local item = U.parseKey(key)
        local name = item and (U.itemInfo(item.id) or item.name) or key
        names[#names + 1] = name
    end
    batch.unanswered = names
    F.Log.add(
        "scan",
        string.format(
            F.Locale.text(
                "no answer for: %s. Either nobody else sells them, or the server did not answer their search: the next check searches them by name."
            ),
            table.concat(names, ", ")
        )
    )
end

function D.batchProgress(scope)
    local batch = D.batch
    if not batch or scope and batch.scope ~= scope then
        return 0, 0, false, 0
    end
    return batch.done, batch.total, batch.active, batch.failed
end

-- A manual verification is queued; automatic deal checks only attempt an idle slot.
function D.browsePrice(request, rows, complete)
    local key = request.key
    local item = U.parseKey(key)
    if
        not item
        or not U.finite(request.qty)
        or request.qty < 1
        or request.qty % 1 ~= 0
        or request.scope ~= F.Engine.scope()
        or not (rows and complete)
    then
        return nil, "search_failed"
    end
    if F.Shopping.blocked(key) then
        return nil, "ignored"
    end
    local usable, excluded = F.Sellers.buyRows(rows, item.kind, request.scope)
    if request.auctionID then
        if item.kind == "commodity" or request.qty ~= 1 then
            return nil, "unavailable"
        end
        local chosen
        for _, row in ipairs(usable) do
            if row.auctionID == request.auctionID then
                chosen = row
                break
            end
        end
        if not chosen then
            return nil, excluded and "ignored" or "unavailable"
        end
        request.link, request.searchKey = chosen.link, chosen.searchKey
        usable = { chosen }
    end
    local remaining, maximum, total = request.qty, 0, 0
    for _, row in ipairs(usable) do
        if not U.finite(row.unit) or row.unit <= 0 or not U.finite(row.qty) or row.qty <= 0 then
            return nil, "search_failed"
        end
        local take = math.min(row.qty, remaining)
        maximum = math.max(maximum, row.unit)
        total = total + take * row.unit
        remaining = remaining - take
        if remaining == 0 then
            break
        end
    end
    -- A material run buys what is on sale when fewer units are listed than planned.
    if remaining > 0 and request.partial and remaining < request.qty then
        request.qty, remaining = request.qty - remaining, 0
    end
    if remaining > 0 then
        return nil, excluded and "ignored" or "unavailable"
    end
    if total > F.Engine.wallet() then
        return nil, "no_money"
    end
    if F.Trade.overLimit(total) or total > D.budget() then
        return nil, "spend_limit"
    end
    request.max = maximum
    local d = F.Shopping.evaluate(usable, key, total, request)
    if not d or d.qty ~= request.qty or d.cost ~= total or (item.kind ~= "commodity" and not d.lots[1].auctionID) then
        return nil, "unavailable"
    end
    d.id, d.kind, d.key, d.link = item.id, item.kind, key, usable[1].link or request.link
    d.browseOrder, d.verified, d.rows = request, clock(), rows
    F.Sellers.attach(d, usable, d.kind)
    d.sellerLots.scope = request.scope
    return d
end

function D.verify(key, callback, source)
    local batch = D.batch
    local purpose = source == "selection" and "selection" or "verify"
    if
        not callback
        and source ~= "auto"
        and batch
        and batch.verifyDeals
        and (batch.pending[key] or deferred(batch, key))
    then
        return D.enqueue(key, nil, nil, nil, nil, nil, purpose)
    end
    local done = function(k, rows, complete)
        if source ~= "auto" and not (rows and complete) then
            checkFailed(k)
        end
        D.verifyCallback(k, rows, complete, callback)
    end
    if source == "auto" then
        return D.request(key, done, source, true)
    end
    return D.enqueue(key, done, callback or D.verifyCallback, nil, nil, nil, purpose)
end

-- Explicit, one-use exception to the profit thresholds. The item must already
-- have a real price. Check it again and refuse any increase in cost or quantity.
function D.approveVendorReview(key)
    local lead, screen = D.review(key, "vendor"), F.Engine.screen()
    if
        not lead
        or not lead.checkedAt
        or lead.limitsChanged
        or lead.provisional
        or lead.profit <= 0
        or screen.section ~= "deals"
        or screen.filter ~= "vendor"
        or screen.selected ~= key
        or D.pending(key)
        or F.Trade.busy()
        or F.Trade.run
        or F.Scan.blocking()
    then
        return false
    end
    local scope = F.Engine.scope()
    F.Engine.input()
    return D.verify(key, function(_, _, rows)
        local current, ui = D.review(key, "vendor"), F.Engine.screen()
        if
            not rows
            or not current
            or scope ~= F.Engine.scope()
            or ui.section ~= "deals"
            or ui.filter ~= "vendor"
            or ui.selected ~= key
            or current.vendor ~= lead.vendor
            or current.qty ~= lead.qty
            or current.cost > lead.cost
            or current.maxUnit > lead.maxUnit
        then
            return
        end
        local usable = F.Sellers.buyRows(rows, current.kind, scope)
        local d = vendorLead(current.review, current, current.vendor, clock(), usable)
        if not d or d.cost ~= current.cost or d.qty ~= current.qty then
            return
        end
        D.fitWallet(d)
        if d.short or d.profit <= 0 or d.kind ~= "commodity" and not d.lots[1].auctionID then
            F.Engine.notify(d.short and "no_money" or "verify_first")
            return
        end
        d.verified, d.approvedLead = current.checkedAt, current
        D.vendorApproval = d
        F.Engine.urgent = true
        F.Engine.changed()
    end)
end

-- A purchase went through: the deal is evaluated again from the rows of its check, less what was
-- bought (the auction for gear and items, the cheapest units for commodities), and keeps the time of
-- its check, so it is checked again once that is too old. No search is sent, except after a bucket:
-- an item row of identical auctions loses only the one bought, and the others stay listed under
-- auction IDs not known yet, which a new search reads before the next purchase.
function D.afterPurchase(op)
    forgetBatchItem(op.id)
    if F.Scan.last then
        F.Scan.last.purchased = F.Scan.last.purchased or {}
        F.Scan.last.purchased[op.key] = true
        local reviews = F.Scan.last.reviews
        if reviews then
            clearReviews(reviews, op.key)
        end
    end
    local d = D.get(op.key, "all")
    if op.browseOrder then
        if D.browseOffer and D.browseOffer.browseOrder == op.browseOrder then
            D.browseOffer = nil
        end
        d = { rows = op.browseRows, verified = op.checkedAt }
        op.browseRows = nil
    end
    if not d or type(d.rows) ~= "table" then
        D.verify(op.key)
        return
    end
    local rows, left, bucket = {}, op.kind == "commodity" and (op.qty or 0) or 0, false
    for _, r in ipairs(d.rows) do
        if op.kind ~= "commodity" then
            if not (op.auctionID and r.auctionID == op.auctionID) then
                rows[#rows + 1] = r
            elseif (r.qty or 1) > (op.qty or 1) then
                local copy = U.copy(r)
                copy.qty, copy.auctionID = r.qty - (op.qty or 1), nil
                rows[#rows + 1] = copy
                bucket = true
            end
        elseif left >= (r.qty or 0) then
            left = left - (r.qty or 0)
        else
            local copy = U.copy(r)
            copy.qty = (r.qty or 0) - left
            left = 0
            rows[#rows + 1] = copy
        end
    end
    local verified = d.verified
    D.verifyCallback(op.key, rows, true)
    for route in D.eachRoute(D.get(op.key, "all")) do
        route.verified = not route.pendingDeposit and verified or nil
    end
    if bucket then
        D.verify(op.key)
    end
end

function D.verifyCallback(k, rows, complete, callback)
    if rows and complete then
        local shared = sharedVerification
        if shared and (shared.key ~= k or shared.rows ~= rows) then
            shared = nil
        end
        if shared and shared.evaluated then
            if callback then
                callback(shared.live, shared.reason, rows)
            end
            return
        end
        local scope, now = F.Engine.scope(), shared and shared.at or clock()
        F.Sellers.observeLow(k, rows, scope, now)
        F.Shopping.observe(k, rows, scope, now)
        local last = F.Scan.last
        local tracked = last
            and last.scope == scope
            and (last.groups and last.groups[k] or last.profileGroups and last.profileGroups[k])
        if not rows[1] then
            invalidateScanRows(k)
            if not callback then
                D.remove(k)
                return
            end
        end
        local d = D.get(k)
        local item = U.parseKey(k)
        local history = F.Data.market(F.db, scope).history[k]
        local g = {
            key = k,
            kind = item.kind,
            id = item.id,
            rows = rows,
            market = d and d.market or (history and history.scan and history.scan.market),
            link = d and d.link or (rows[1] and rows[1].link),
        }
        if tracked and rows[1] then
            -- A negative check supersedes the old scan too. Keep only the prefix evaluation
            -- uses (40 lots and the following price), so a wallet gain can reuse the newest rows.
            local checked = {
                key = g.key,
                kind = g.kind,
                id = g.id,
                market = g.market,
                link = g.link,
                rows = F.Sellers.prefix(rows, g.kind, 41),
            }
            if last.groups then
                last.checkedGroups = last.checkedGroups or {}
                last.checkedGroups[k] = checked
            end
            if last.profileGroups then
                last.profileGroups[k] = checked
            end
        end
        local reviews = last and last.scope == scope and last.reviews
        if last and last.scope == scope and last.restoreReviews then
            last.restoreReviews.checked[k] = true
        end
        local slice = reviews and { why = {}, reviews = reviews } or nil
        local live, reason = D.evaluate(g, F.AH.vendorPrice(item.id), history, now, slice)
        local changed = slice and slice.hadReview
        if reviews then
            for _, byKey in pairs(reviews) do
                if byKey[k] then
                    byKey[k].checkedAt, changed = now, true
                end
            end
        end
        if changed then
            F.Engine.changed()
        end
        if reviews and reviews.flip[k] and reviews.flip[k].pendingDeposit then
            F.Scan.watchDeposit(reviews.flip[k])
        end
        if live then
            for route in D.eachRoute(live) do
                route.verified, route.rows = not route.pendingDeposit and now or nil, rows
                if route.sellerLots then
                    route.sellerLots.scope = scope
                end
            end
            D.add(live, D.scope)
            D.alert(live)
        else
            D.remove(k)
        end
        if shared then
            shared.evaluated, shared.live, shared.reason = true, live, reason
        end
        if callback then
            callback(live, reason, rows)
        end
    elseif callback then
        callback(nil, "search_failed")
    end
end

-- What a stuck batch and the search queue are doing, as one trace line.
function D.stallState(batch)
    local s, head = D.search, D.requests[1]
    local checks = F.Trade.checkQueue
    local function yes(v)
        return tostring(v and true or false)
    end
    return string.format(
        "%s %d/%d (no answer %d, held for the scan %d, retried %s); search %s phase %s version %s/%s waitKey %s held %s waited %.1fs; queue %d head %s held %s; owned checks %d; pre %s, scan blocking %s, trade busy %s, posting %s, paused %s, native page %s",
        tostring(batch.scope),
        batch.done,
        batch.total,
        batch.failed or 0,
        batch.heldKeys and #batch.heldKeys or 0,
        yes(batch.retried),
        s and s.key or "-",
        s and tostring(s.phase or "plain") or "-",
        s and tostring(s.keyIndex or 0) or "-",
        s and s.keys and tostring(#s.keys) or "-",
        s and yes(s.waitKey) or "-",
        s and tostring(s.heldWhy or "-") or "-",
        s and (s.waited or 0) or 0,
        #D.requests,
        head and head.key or "-",
        head and tostring(head.heldWhy or "-") or "-",
        checks and #checks or 0,
        yes(D.pre),
        yes(F.Scan.blocking()),
        yes(F.Trade.busy()),
        yes(F.Trade.postingNow()),
        yes(D.batchPaused()),
        yes(F.AH.nativeShown and F.AH.nativeShown())
    )
end

-- A batch with no item finished for D.STALL_TRACE seconds is traced, every D.STALL_TRACE seconds.
-- The stalled batch's oldest unanswered item is given up (see D.STALL_GIVEUP): the search in
-- flight, a queued request, or a key whose answer was lost on the way. Returns what was done.
function D.unstick(batch)
    -- An item given up already waited D.STALL_GIVEUP: it is not tried a second time.
    batch.noRetry = batch.noRetry or {}
    local s = D.search
    if s and batch.pending[s.key] then
        batch.noRetry[s.key] = true
        F.Log.trace("batch.giveup", "%s in search, %s", s.key, heldText(s))
        if s.waitKey then
            D.search = nil
            completeRequest(s, nil, false)
        else
            timeoutSearch(s)
        end
        return "search"
    end
    for _, key in ipairs(batch.keys) do
        local done = batch.pending[key]
        if done then
            batch.noRetry[key] = true
            local r = D.queued[key]
            if r then
                for i, queued in ipairs(D.requests) do
                    if queued == r then
                        table.remove(D.requests, i)
                        break
                    end
                end
                D.queued[key] = nil
                F.Log.trace("batch.giveup", "%s queued, %s", key, heldText(r))
                completeRequest(r, nil, false)
            else
                F.Log.trace("batch.giveup", "%s lost: no search and not queued", key)
            end
            done(key, nil, false) -- nothing if the request's callback already answered it
            return r and "queued" or "lost"
        end
    end
    if (batch.heldKeys and #batch.heldKeys > 0) or batch.nextFirst then
        return nil -- sent from the next frame by D.batchRetry
    end
    -- Nothing is left to answer, yet the batch counts itself unfinished.
    F.Log.trace("batch.giveup", "%s %d/%d with nothing left to answer", tostring(batch.scope), batch.done, batch.total)
    batch.active = false
    D.reportBatchTime(batch)
    F.Engine.changed()
    return "count"
end

local function watchBatch()
    local batch = D.batch
    if not (batch and batch.active) then
        return
    end
    local t = precise()
    local paused = D.batchPaused()
    if paused then
        if not batch.pausedAt then
            batch.pausedAt = t
            F.Log.trace("batch.pause", "%s %d/%d", batch.scope, batch.done, batch.total)
        end
        batch.progressAt, batch.giveupAt = t, t
        return
    elseif batch.pausedAt then
        local held = t - batch.pausedAt
        batch.pausedAt = nil
        batch.pausedSeconds = (batch.pausedSeconds or 0) + held
        F.Log.stat("batch.paused.s", held)
        F.Log.trace("batch.resume", "%s after %.1fs", batch.scope, held)
    end
    if batch.lastDone ~= batch.done or batch.pre or F.Scan.blocking() or F.Trade.busy() or F.Trade.postingNow() then
        batch.giveupAt = t
    end
    batch.giveupAt = batch.giveupAt or t
    if t - batch.giveupAt >= D.STALL_GIVEUP and batch.pending then
        batch.giveupAt = t
        batch.givenUp = (batch.givenUp or 0) + 1
        D.unstick(batch)
    end
    if batch.lastDone ~= batch.done then
        batch.lastDone, batch.progressAt = batch.done, t
        return
    end
    batch.progressAt = batch.progressAt or t
    if t - batch.progressAt >= D.STALL_TRACE and t - (batch.stallAt or 0) >= D.STALL_TRACE then
        batch.stallAt = t
        batch.stalls = (batch.stalls or 0) + 1
        local ok, line = pcall(D.stallState, batch)
        F.Log.trace("batch.stall", "%.0fs without progress: %s", t - batch.progressAt, ok and line or tostring(line))
    end
end

-- Called every frame: timeouts, retries, and automatic verification of the best unverified deals.
function D.step()
    if peers and peers.keys then
        readPeers(peers)
        if not peers.keys then
            F.Engine.changed()
        end
    end
    D.batchRetry()
    watchBatch()
    local now = clock()
    local s = D.search
    if s then
        local t = precise()
        if not s.waitKey then
            s.waited = (s.waited or 0) + math.max(0, t - (s.budgetAt or t))
        end
        s.budgetAt = t
        local batch = D.batch
        local bag = batch and batch.active and batch.scope == "sell" and batch.keySet and batch.keySet[s.key]
        if (s.waited or 0) >= (bag and D.BAG_SEARCH_TIME or D.MAX_SEARCH_TIME) then
            timeoutSearch(s)
            s = nil
        end
    end
    -- A full scan waits for its answer: only the player's clicks go meanwhile. A gear search held
    -- between its versions by it gives way to a click.
    local blocking = F.Scan.blocking()
    local first = s and s.waitKey and nextRequest(blocking)
    if s and s.waitKey and first and (before(first, s) or batchHeld(s) or blocking and not isClick(s)) then
        parkSearch()
        s = nil
    end
    -- The throttle is asked last: with a stuck throttle AH.ready lets one message through, and a
    -- step then held back by another test wasted it (the Buy button never got one).
    if s and s.waitKey then
        local why
        if not (isClick(s) or not blocking) then
            why = "full_scan"
        elseif priority(s) ~= 0 and F.AH.nativeShown and F.AH.nativeShown() then
            why = "native_page"
        elseif batchHeld(s) then
            why = "batch_paused"
        elseif F.Trade.busy() then
            why = "trade_busy"
        elseif F.Trade.postingNow() then
            why = "posting"
        elseif priority(s) ~= 0 and D.buyHolding(s.key) then
            why = "buy_hold"
        elseif
            (s.source == "sniper" or s.source == "auto")
            and not F.Scan.wanted -- a clicked full scan waits for this check: it must end
            and (D.sellHolding() or D.dealHolding())
        then
            -- A gear check begun before the player opened a Selling page sends no more versions:
            -- each one closed the way to a Post or Cancel click for a moment, for ten seconds.
            why = "selling_page"
        elseif not F.AH.ready() then
            why = "throttle"
        end
        -- Time held here between versions is not counted against the search's budget (s.waited).
        noteHeld(s, why, precise())
        if not why then
            s.waitKey, s.at, s.budgetAt = nil, now, precise()
            if not pcall(F.AH.searchKey, s.keys[s.keyIndex], s.inspect) then
                finishSearch(nil, false)
            end
        end
    end
    s = D.search
    if
        s
        and s.waitPage
        and (not blocking or isClick(s))
        and not F.Trade.busy()
        and not F.Trade.postingNow()
        and not batchHeld(s)
        and (priority(s) == 0 or not (F.AH.nativeShown and F.AH.nativeShown()))
    then
        requestPage(s, type(s.waitPage) == "table" and s.waitPage or nil)
        s = D.search
    end
    if s and s.phase == "prices" and now - s.at > D.VERSION_WAIT then
        -- No answer to the versions' prices: every version is searched, as before.
        F.Log.trace("search.versions", "%s no price answer in %.1fs: every version", s.key, now - s.at)
        browseLeft(s)
        s.phase = "keys"
        nextGearKey(s)
        s = D.search
    end
    -- If the server ignores an item's zero-level key, let a click resolve
    -- its real key by name after the usual version wait. This never approves
    -- a purchase: a matching, complete live answer is still required.
    local resolve = s
        and s.item.kind == "item"
        and not s.byNameTried
        and (not s.phase or s.selectedAt and s.cached and #s.keys == 1)
        and F.AH.canSearchGear()
    local wait = s and (s.fast or s.selectedAt) and D.FAST_WAIT or D.ANSWER_WAIT
    if resolve and s.selectedAt then
        wait = D.VERSION_WAIT
    end
    if s and not s.waitKey and s.phase ~= "prices" and now - s.at > wait then
        -- Nobody else sells it (only yours): no retry by name, it is answered as such.
        local alone = onlyYours(s.key)
        if s.waitPage or (s.pages or 0) > 0 or (s.keyPages or 0) > 0 then
            finishSearch(nil, false)
        elseif s.phase == "keys" and not (alone and #s.found == 0) and ownVersion(s.keys[s.keyIndex]) then
            -- A version with the player's own lot gave no answer: the next one is searched, and the
            -- rows read so far are kept. Other endings are not answered from an unread version.
            s.ownSkipped, s.every = true, false
            nextGearKey(s)
        elseif s.phase == "keys" and s.keyIndex > 1 and not s.resent and not alone then
            -- One version without an answer, after others answered, is asked once more, the lots
            -- read kept. Ending the search there threw every version read away: a check sent again
            -- walked all 23 versions of a gear item from the first (Check all stood on one row for
            -- half a minute). A first version silent is more likely a remembered one gone stale.
            s.resent = true
            F.Log.trace(
                "search.resend",
                "%s version %d of %d: no answer in %.1fs, asked once more",
                s.key,
                s.keyIndex,
                #s.keys,
                now - s.at
            )
            s.keyPages, s.keyRows, s.waitKey, s.at = 0, nil, true, now
        elseif not alone and resolve then
            -- No answer to the plain search: tried again at once by name (a browse lists the
            -- item's exact keys, then each is searched), as gear is. Remembered for next time.
            if s.cached then
                F.AH.forgetKeys(s.item.id)
            end
            D.byName[s.item.id] = true
            s.byNameTried = true
            D.search = nil
            s.readyAt = precise()
            queueRequest(s, true)
        else
            timeoutSearch(s)
        end
    end
    if D.search or F.Trade.busy() or not F.AH.isOpen() then
        return
    end
    local r, index = nextRequest(blocking)
    if blocking and not r then
        return
    end
    if r then
        if precise() >= r.readyAt then
            startRequest(r, index)
        end
        return
    end
    -- Owned-auction checks enter this same FIFO before any new background work.
    if D.batch and (D.batch.nextFirst or D.batch.pre) or F.Trade.checkQueue and #F.Trade.checkQueue > 0 then
        return
    end
    -- The player is about to buy or post, or works in the game's own Buy or Sell page: background
    -- searches wait (D.holding).
    if D.holding() or (F.AH.nativeShown and F.AH.nativeShown()) then
        return
    end
    r = D.backgroundRetry
    if r then
        if
            r.source == "sniper" and not settings().sniper and not F.Sniper.quick
            or r.source == "auto" and not settings().autoVerify
        then
            D.backgroundRetry = nil
            completeRequest(r, nil, false)
        elseif precise() >= r.readyAt then
            D.backgroundRetry = nil
            if not startRequest(r) then
                D.backgroundRetry = r
            end
            return
        else
            return
        end
    end
    if F.Sniper.quick then
        D.snipe()
        return
    end
    if D.quickCheck(now) then
        return
    end
    -- Prefer a new browse lead to optional rechecks of the old list.
    local candidates = #F.Sniper.candidates > 0 and F.Sniper.active()
    if candidates and D.snipe() then
        return
    end
    if settings().autoVerify then
        for _, d in ipairs(D.list) do
            if (not d.verified or now - d.verified > D.FRESH) and now - (d.tried or 0) > 120 then
                if D.verify(d.key, nil, "auto") then
                    d.tried = now
                end
                return
            end
        end
    end
    if not candidates then
        D.snipe()
    end
end

-- Whether checking the item sends a browse (gear, and items found by name), which replaces the
-- list of any browse before it.
function D.needsBrowse(key)
    local item = U.parseKey(key)
    return item ~= nil and (item.kind == "gear" or D.byName[item.id] == true) and F.AH.canSearchGear() and true or false
end

-- Sniper: exact checks of candidates found by browse rounds. Without browse support, cycle through
-- hot items from the last full scan, with at most one search per second.
function D.snipe()
    local hot = F.Scan.hot
    if not (F.db.settings.sniper or F.Sniper.quick) or not D.scope then
        return false
    end
    -- The throttle is only looked at (AH.available): with a stuck throttle AH.ready lets one message
    -- through, and taking it here left none for the search itself, nor for the Buy button.
    if F.Sniper.active() then
        -- A quick scan checks its candidates once every page is read (Sniper.step).
        local quick = F.Sniper.quick
        if #F.Sniper.candidates == 0 or quick and (not quick.done or #F.Sniper.backlog > 0) then
            return false
        end
        local t = precise()
        local recent = D.sent[#D.sent - D.SNIPE_BURST + 1]
        local gap = recent and t - recent < 60 and D.SNIPE_GAP or D.GAP
        if t - (D.lastRequest or -10) < gap or not F.AH.available() then
            return false
        end
        local key = F.Sniper.next()
        if key and D.request(key, D.verifyCallback, "sniper", true) then
            D.snipes = (D.snipes or 0) + 1
            return true
        end
        if key then
            F.Sniper.putBack(key)
        end
        return false
    end
    if not hot or #hot == 0 then
        return false
    end
    if precise() - (D.lastRequest or -10) < 1 or not F.AH.available() then
        return false
    end
    D.snipeIndex = (D.snipeIndex or 0) % #hot + 1
    local key = hot[D.snipeIndex]
    local d = D.get(key)
    if d and d.verified and clock() - d.verified < D.FRESH then
        return false
    end
    if D.request(key, D.verifyCallback, "sniper") then
        D.snipes = (D.snipes or 0) + 1
        return true
    end
    return false
end

-- Sound, screen and chat notice for a deal that can be bought now. Once per item, again only
-- after 10 minutes or when the profit grew by a fifth.
D.alerted = {}
function D.alert(d)
    if d.review or d.limitsChanged or d.pendingDeposit then
        return false
    end
    local s = settings()
    -- A deal that can be bought now: the Advisor counts what the sniper and the checks find.
    if F.Advisor then
        F.Advisor.onFound(d)
    end
    if d.profit < s.alertMinProfit then
        return false
    end
    local last = D.alerted[d.key]
    if last and clock() - last.at < 600 and d.profit <= last.profit * 1.2 then
        return false
    end
    D.alerted[d.key] = { at = clock(), profit = d.profit }
    local L = F.Locale.text
    -- Commodities have no link: their key ("c:2772") reached the notice in place of a name.
    local item = U.parseKey(d.key)
    local name = d.link or d.name or item and U.itemInfo(item.id) or item and item.name
    if not name or name == "" then
        if item then
            F.AH.requestItem(item.id)
        end
        name = L("New deal")
    end
    local msg = string.format(
        L("Forever Flip: deal %s • profit %s (%s)"),
        name,
        U.money(d.profit),
        L(d.mode == "shop" and "shopping list" or F.STRATEGY[routeOf(d)] and F.STRATEGY[routeOf(d)].note or "resale")
    )
    F.Log.add("deal", msg, { private = not s.alerts })
    if s.alerts then
        if s.alertSound ~= false then
            F.Log.sound("deal")
            if FlashClientIcon then
                -- The flash only draws the eye: a failure must not stop the deal notice.
                pcall(FlashClientIcon)
            end
        end
        F.Engine.emit("dealNotice", name, d.profit, d.key)
    end
    return true
end

function D.progress()
    local total, done = 0, 0
    for _, d in ipairs(D.list) do
        total = total + 1
        if d.verified then
            done = done + 1
        end
    end
    return done, total
end
