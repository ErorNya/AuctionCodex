-- The only file that talks to the game's auction house API. Tests replace F.AH with a fake.
-- Facts used here were seen in game on WoW Forever:
--  * an item search row is a bucket of identical auctions; its price is for one item and PlaceBid
--    buys one auction;
--  * gear links have an empty suffix field and one ending is split over several item-key
--    versions; gear is told apart by its full name (the link text carries the ending);
--  * a sell search (SendSellSearchQuery) is never answered (seen by ForeverForge Auction), so gear
--    is searched in two steps: a browse by name gives its item-key versions, then each version is
--    searched (SendSearchQuery);
--  * the throttle check can stay "not ready" for good after a message the server never answered;
--  * commodities are bought with a quote (StartCommoditiesPurchase) and a confirmation;
--  * the server pays less than the client's item data says for some items (recipes listed at 2s
--    sell for 1s 50c; a wand went from 15s to 1c in a patch, seen by ForeverForge): what a merchant
--    really paid is read from the buyback list (F.Merchant.learnBuyback).
local F = ForeverFlip
local U = F.Util
local A = {}
F.AH = A

local AH = C_AuctionHouse

local function plainKey(id)
    return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }
end

local function petKey(id, species)
    return "i:" .. tostring(id) .. ":p" .. tostring(species)
end

local function levelKey(id, level, name)
    return "g:" .. tostring(id) .. ":@" .. tostring(level) .. ":" .. U.keyName(name or "")
end

-- kinds: the auction house's own answer (item-key info). guesses: a bag item's kind worked out
-- before that answer (kindOfBagItem), used only until the answer comes. Kept as if it were the
-- answer, a wrong guess moved the item to another key once the auction house listed it.
local kinds, guesses = {}, {}
-- "commodity", "gear" or "item"; nil while the game has not loaded the item.
function A.kindOf(id)
    if kinds[id] then
        return kinds[id]
    end
    local ok, info = pcall(AH.GetItemKeyInfo, plainKey(id))
    if not ok or type(info) ~= "table" then
        A.requestItem(id)
        return guesses[id]
    end
    local kind = info.isCommodity and "commodity" or info.isEquipment and "gear" or "item"
    kinds[id], guesses[id] = kind, nil
    return kind
end

-- Gear whose links carry an ending its own name lacks ("Northern Shortsword of Healing"): told by
-- the first link read with a name this session, or by the endings of versions searched before.
local endings = {}
local function otherName(name, base)
    return type(name) == "string" and name ~= "" and name ~= base
end
local function hasEndings(id, base)
    if endings[id] then
        return true
    end
    base = U.keyName(base)
    local e = F.db and type(F.db.itemKeys) == "table" and F.db.itemKeys[id]
    for _, v in ipairs(type(e) == "table" and type(e.list) == "table" and e.list or {}) do
        if otherName(v.e, base) or otherName(v.n, base) then
            return true
        end
    end
    return false
end

-- Whether a result lot is the item asked for: gear by its ending. A key whose name is not known
-- here ("") matches no lot.
local function sameEnding(item, link, name)
    return item.kind ~= "gear" or item.name ~= "" and (name or U.keyName(U.linkName(link) or "")) == item.name
end

-- "id:name" of the links already read for their ending's number: a full scan has some 120,000 gear
-- lots, and a number learned this session is only known to U.endingNumber after the next login.
local readEndings = {}

function A.keyFor(id, link, cache, name)
    local kind = A.kindOf(id)
    if not kind then
        return nil
    end
    if cache then
        if not cache[kind] then
            cache[kind] = {}
        end
        cache = cache[kind]
    end
    local known = cache and cache[id]
    if kind == "gear" then
        name = name or U.linkName(link)
        if name and name ~= "" then
            if known and known[name] then
                return known[name], kind
            end
            if endings[id] == nil then
                local base = U.itemInfo(id)
                if base then
                    endings[id] = U.keyName(name) ~= U.keyName(base)
                end
            end
            local lower = U.keyName(name)
            local read = id .. ":" .. lower
            if not readEndings[read] and not U.endingNumber(id, lower) then
                U.learnEnding(id, U.endingFromLink(id, link), name)
                -- Without the item's own name "no ending" cannot be told yet: read again then.
                readEndings[read] = U.itemInfo(id) ~= nil or nil
            end
            local key = U.key(kind, id, name)
            if cache and kinds[id] and endings[id] ~= nil then
                known = known or {}
                known[name] = key
                cache[id] = known
            end
            return key, kind
        end
        -- The game hands out links with an empty name ("[]") while the item is not loaded (own
        -- auctions, in game): the item's own name then, and its data is asked for. Not for gear
        -- with endings: its own name names no lot, so the key stays unknown and the read is tried
        -- again (Trade.onOwned) until the link carries the ending.
        name = U.itemInfo(id)
        if not name or name == "" or hasEndings(id, name) then
            A.requestItem(id)
            return nil
        end
        return U.key(kind, id, name), kind
    end
    if not known then
        known = U.key(kind, id)
        if cache and kinds[id] then
            cache[id] = known
        end
    end
    return known, kind
end

-- Equipment the player's class can never wear or wield (WoW classic proficiencies). Armor up to its
-- type the class learns later (mail, plate at 40) counts as wearable; cloaks, rings, necks,
-- trinkets, off-hand items and other "miscellaneous" equipment fit every class.
local WEAPONS = {
    WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 },
    PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
    HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 },
    ROGUE = { 2, 3, 4, 7, 13, 15, 16, 18 },
    PRIEST = { 4, 10, 15, 19 },
    SHAMAN = { 0, 1, 4, 5, 10, 13, 15 },
    MAGE = { 7, 10, 15, 19 },
    WARLOCK = { 7, 10, 15, 19 },
    DRUID = { 4, 5, 10, 13, 15 },
}
local ARMOR = {
    WARRIOR = { 1, 2, 3, 4, 6 },
    PALADIN = { 1, 2, 3, 4, 6, 7 },
    HUNTER = { 1, 2, 3 },
    ROGUE = { 1, 2 },
    PRIEST = { 1 },
    SHAMAN = { 1, 2, 3, 6, 9 },
    MAGE = { 1 },
    WARLOCK = { 1 },
    DRUID = { 1, 2, 8 },
}
local EVERYONE = {
    INVTYPE_CLOAK = true,
    INVTYPE_HOLDABLE = true,
    INVTYPE_FINGER = true,
    INVTYPE_NECK = true,
    INVTYPE_TRINKET = true,
    INVTYPE_BODY = true,
    INVTYPE_TABARD = true,
}

local function has(list, value)
    for _, v in ipairs(list or {}) do
        if v == value then
            return true
        end
    end
    return false
end

-- Retail (Midnight) proficiencies. Every class wears the armor below its own, so only heavier
-- armor is out; relics are gone. Ranged weapons stay allowed where unsure: a piece left out is only
-- not sold, a wrong one would be.
local RETAIL_WEAPONS = {
    WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 },
    PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
    DEATHKNIGHT = { 0, 1, 4, 5, 6, 7, 8 },
    HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 18 },
    ROGUE = { 0, 2, 3, 4, 7, 13, 15, 16, 18 },
    PRIEST = { 4, 10, 15, 19 },
    SHAMAN = { 0, 1, 4, 5, 10, 13, 15 },
    MAGE = { 7, 10, 15, 19 },
    WARLOCK = { 7, 10, 15, 19 },
    MONK = { 0, 4, 6, 7, 10, 13 },
    DRUID = { 4, 5, 6, 10, 13, 15 },
    DEMONHUNTER = { 0, 7, 9, 13, 15 },
    EVOKER = { 0, 1, 4, 5, 7, 8, 10, 13, 15 },
}
local RETAIL_ARMOR = {
    WARRIOR = { 1, 2, 3, 4, 6 },
    PALADIN = { 1, 2, 3, 4, 6 },
    DEATHKNIGHT = { 1, 2, 3, 4 },
    HUNTER = { 1, 2, 3 },
    SHAMAN = { 1, 2, 3, 6 },
    EVOKER = { 1, 2, 3 },
    ROGUE = { 1, 2 },
    MONK = { 1, 2 },
    DRUID = { 1, 2 },
    DEMONHUNTER = { 1, 2 },
    PRIEST = { 1 },
    MAGE = { 1 },
    WARLOCK = { 1 },
}
-- Main stats any specialization of the class uses: a respec makes the others' gear wearable.
local MAIN_STATS = {
    WARRIOR = { "STRENGTH" },
    PALADIN = { "STRENGTH", "INTELLECT" },
    DEATHKNIGHT = { "STRENGTH" },
    HUNTER = { "AGILITY" },
    ROGUE = { "AGILITY" },
    DEMONHUNTER = { "AGILITY" },
    MONK = { "AGILITY", "INTELLECT" },
    DRUID = { "AGILITY", "INTELLECT" },
    SHAMAN = { "AGILITY", "INTELLECT" },
    EVOKER = { "INTELLECT" },
    PRIEST = { "INTELLECT" },
    MAGE = { "INTELLECT" },
    WARLOCK = { "INTELLECT" },
}
local ACCOUNT_BINDS = { [7] = true, [8] = true, [9] = true } -- heirloom and warband binds

-- Gear bound to the account (heirlooms, warband pieces) goes to an alt instead of a merchant. A
-- "warband until equipped" piece stops being one once worn, so with its bag slot (loc) the piece
-- itself is asked; the item type answers only without one.
local function accountBound(id, loc)
    if C_Item and C_Item.IsItemBindToAccount and C_Item.IsItemBindToAccount(id) then
        return true
    end
    local bind = select(14, U.itemInfo(id))
    if loc and C_Item and C_Item.IsBoundToAccountUntilEquip then
        local ok, untilEquip = pcall(C_Item.IsBoundToAccountUntilEquip, loc)
        if ok then
            return untilEquip == true or (bind ~= 9 and ACCOUNT_BINDS[bind] == true)
        end
    end
    if C_Item and C_Item.IsItemBindToAccountUntilEquip and C_Item.IsItemBindToAccountUntilEquip(id) then
        return true
    end
    return ACCOUNT_BINDS[bind] == true
end

-- false when the piece carries a main stat some specialization of the class uses, or none at all;
-- true only when every main stat on it is one no specialization of the class uses.
local function wrongMainStat(link, class)
    local read = C_Item and C_Item.GetItemStats or (not C_Item and GetItemStats)
    local wanted = MAIN_STATS[class]
    if not link or not read or not wanted then
        return false
    end
    local ok, stats = pcall(read, link)
    if not ok or type(stats) ~= "table" then
        return false
    end
    local any = false
    for name in pairs(stats) do
        local main = false
        for _, stat in ipairs({ "STRENGTH", "AGILITY", "INTELLECT" }) do
            if string.find(name, stat, 1, true) then
                main = true
                for _, w in ipairs(wanted) do
                    if w == stat then
                        return false
                    end
                end
            end
        end
        any = any or main
    end
    return any
end

-- true: equipment the class can never use; false: usable (or not equipment); nil: unknown. On
-- Retail a piece whose main stat no specialization of the class uses counts too (link needed), and
-- gear bound to the account never does: an alt can wear it. loc: the piece's ItemLocation, if known.
function A.unusableGear(id, link, loc)
    local info = C_Item and C_Item.GetItemInfoInstant
    if not info then
        return nil
    end
    local _, _, _, equipLoc, _, classID, subclassID = info(id)
    if not equipLoc or equipLoc == "" or equipLoc == "INVTYPE_BAG" then
        return false
    end
    if accountBound(id, loc) then
        return false
    end
    local class = UnitClass and select(2, UnitClass("player"))
    local retail = A.isRetail()
    local weapons, armor = WEAPONS, ARMOR
    if retail then
        weapons, armor = RETAIL_WEAPONS, RETAIL_ARMOR
    end
    if not class or not weapons[class] then
        return nil
    end
    if retail and wrongMainStat(link, class) then
        return true
    end
    if EVERYONE[equipLoc] then
        return false
    end
    if classID == 2 then
        if subclassID == 14 or subclassID == 20 then
            return false -- miscellaneous weapons, fishing poles
        end
        return not has(weapons[class], subclassID)
    elseif classID == 4 then
        if subclassID == 0 or (retail and subclassID == 5) then
            return false -- miscellaneous and cosmetic
        end
        return not has(armor[class], subclassID)
    end
    return false
end

-- Item data requests. At a fixed 40 a second the 16 000 items of a busy house took seven minutes
-- to load after a full scan. Now up to A.ITEM_BATCH go every 0.1 seconds while fewer than
-- A.ITEM_IN_FLIGHT are unanswered: each ITEM_DATA_LOAD_RESULT (A.itemArrived) frees a place, so
-- the pace follows how fast the game answers. A request unanswered for 5 seconds frees its place
-- and may be sent again. The queue is read from a head index: taking the first of many entries off
-- the list moved all the others each time.
A.ITEM_BATCH = 100
A.ITEM_MS = 4 -- and no longer than this a frame: after a full scan a batch took 68 ms
A.ITEM_IN_FLIGHT = 400
A.ITEM_QUEUE = 20000
local queue, head, tail, queued, nextPump, sentAt = {}, 1, 0, {}, 0, {}
local inFlight = 0
function A.itemArrived(id)
    if sentAt[id] then
        sentAt[id] = nil
        inFlight = math.max(0, inFlight - 1)
    end
end
-- Requests unanswered for 5 seconds no longer hold a place (only looked for when all are taken).
local function dropLost(now)
    for id, at in pairs(sentAt) do
        if now - at >= 5 then
            sentAt[id] = nil
            inFlight = math.max(0, inFlight - 1)
        end
    end
end
function A.requestItem(id)
    if queued[id] or tail - head + 1 >= A.ITEM_QUEUE then
        return
    end
    local t = GetTime and GetTime() or 0
    if sentAt[id] and t - sentAt[id] < 5 then
        return -- asked for a moment ago: its answer is on the way
    end
    if C_Item and C_Item.IsItemDataCachedByID and C_Item.IsItemDataCachedByID(id) then
        return
    end
    queued[id] = true
    tail = tail + 1
    queue[tail] = id
end
function A.pump(now)
    if now < nextPump then
        return
    end
    nextPump = now + 0.1
    if inFlight >= A.ITEM_IN_FLIGHT then
        dropLost(now)
    end
    local start = debugprofilestop and debugprofilestop()
    for sent = 1, A.ITEM_BATCH do
        if start and sent > 1 and debugprofilestop() - start >= A.ITEM_MS then
            return
        end
        if head > tail then
            head, tail = 1, 0
            return
        end
        if inFlight >= A.ITEM_IN_FLIGHT then
            return
        end
        local id = queue[head]
        queue[head], head = nil, head + 1
        queued[id] = nil
        if not sentAt[id] then
            inFlight = inFlight + 1
        end
        sentAt[id] = now
        if C_Item and C_Item.RequestLoadItemDataByID then
            pcall(C_Item.RequestLoadItemDataByID, id)
        end
    end
end

-- The client's vendor sell price, remembered between sessions. Uncached items are only queued for
-- loading: GetItemInfo on an uncached item sends a server query of its own.
function A.clientVendorPrice(id)
    local saved = F.db and F.db.vendor
    local name, _, _, _, _, _, _, _, _, _, price = U.itemInfo(id)
    if not name then
        price = nil
    end
    if price == nil then
        if saved and saved[id] ~= nil then
            return saved[id] > 0 and saved[id] or nil
        end
        A.requestItem(id)
        return nil
    end
    if saved then
        saved[id] = price
    end
    return price > 0 and price or nil
end

-- Items the item data prices but no merchant buys, whatever the client says. Retail's unread Fated
-- Fortune Card (194829) shows a 23g sell price and is refused: it goes to the auction house. So is
-- Blinding Powder (5530) on WoW Forever, priced 1s 25c (seen in game 8 December).
A.NO_MERCHANT = { [194829] = true, [5530] = true }
-- Bound items a merchant is the only use for: Sell all takes them although they are bound. The
-- read Fated Fortune Cards (a card from 194829 once flipped): soulbound, a merchant pays for them.
A.VENDOR_JUNK = {}
for id = 199114, 199170 do
    if id ~= 199115 and id ~= 199122 and id ~= 199128 then
        A.VENDOR_JUNK[id] = true
    end
end
function A.vendorJunk(id)
    return A.VENDOR_JUNK[id] == true
end

-- WoW Forever's item data prices some items no merchant buys, while the game's own tooltip gives
-- them no sell price (Blinding Powder: GetItemInfo 125, no price in the tooltip; Linen Cloth: 13 in
-- both; seen in game 8 December). So a missing line means no merchant takes it. Believed only once
-- the client has shown such a line this session, and never against a price a merchant really paid.
A.sellLines = {} -- id -> true (has a price line), or when it was found missing
A.sellLineWorks = false
A.SELL_LINE_AGAIN = 60
function A.noSellLine(id)
    if not id then
        return false
    end
    local seen = F.db and F.db.vendorSeen and F.db.vendorSeen[id]
    if type(seen) == "table" and U.finite(seen.p) and seen.p > 0 then
        return false
    end
    local was, now = A.sellLines[id], F.Engine.clock()
    if was == true then
        return false
    end
    if was and now - was < A.SELL_LINE_AGAIN then
        return true
    end
    local name, _, _, _, _, _, _, _, _, _, price = U.itemInfo(id)
    if not name or not price or price <= 0 then
        return false
    end
    local has = F.Compat.tooltipSellLine(id)
    if has then
        A.sellLines[id], A.sellLineWorks = true, true
    elseif has == false and A.sellLineWorks then
        A.sellLines[id] = now
        return true
    end
    return false
end

-- What a merchant pays for one, and how it is known:
--  "client"   the client's item data (the game's own "Sell Price" line): what merchants pay. Of 115
--             items sold by hand and read back from the buyback list (17 November), 113 were paid
--             exactly this, and the other two were worn gear, which pays less for its wear;
--  "seen"     a merchant paid a different price for a non-gear item (buyback list): the server's
--             own price, used from then on. Gear keeps the client's price (a lower price seen is
--             wear), unless the client has none;
--  "estimate" the client's price less the safety margin (setting vendorMargin, percent, 0 by
--             default), for deals.
-- nil when the vendor does not buy the item or its data has not loaded. A refused item is nil
-- everywhere: the tooltip and the Sell page went on advising "Vendor" for it when only the lists
-- asked about the refusal.
function A.vendorPrice(id, raw)
    if A.NO_MERCHANT[id] or A.refusedItems()[id] then
        return nil, "seen"
    end
    local seen = F.db and F.db.vendorSeen and F.db.vendorSeen[id]
    local price = A.clientVendorPrice(id)
    if type(seen) == "table" and U.finite(seen.p) and (not price or (seen.p ~= price and A.kindOf(id) ~= "gear")) then
        if seen.p <= 0 then
            return nil, "seen"
        end
        return seen.p, "seen"
    end
    if not price then
        return nil
    end
    if A.noSellLine(id) then
        return nil, "seen"
    end
    local margin = not raw and F.db and tonumber(F.db.settings.vendorMargin) or 0
    if margin > 0 then
        return math.max(1, math.floor(price * (1 - math.min(90, margin) / 100))), "estimate"
    end
    return price, "client"
end

-- True when the vendor price is known, also when it is zero (the vendor does not buy the item).
function A.vendorKnown(id)
    local saved = F.db and F.db.vendor
    if saved and saved[id] ~= nil then
        return true
    end
    return U.itemInfo(id) ~= nil
end

function A.isOpen()
    return AuctionHouseFrame and AuctionHouseFrame:IsShown() or false
end

-- Closes the auction house, as the game's close button does (Forever Flip's window has its own).
function A.close()
    if C_AuctionHouse and C_AuctionHouse.CloseAuctionHouse then
        pcall(C_AuctionHouse.CloseAuctionHouse)
    end
end

-- Is the server ready for the next auction house message? The client can get stuck on "not ready"
-- after a message the server never answered, and then nothing would ever be sent again until the
-- auction house is closed: after A.STUCK seconds of "not ready", watched without a break, one
-- message goes through (the worst it does is get dropped, which is handled). peek: only watch.
A.STUCK = 5
local notReadySince, lastCheck
function A.ready(peek)
    if not AH then
        return false
    end
    if not AH.IsThrottledMessageSystemReady then
        return true
    end
    local t = GetTime and GetTime() or time()
    local gap = lastCheck and t - lastCheck or math.huge
    lastCheck = t
    local ok, ready = pcall(AH.IsThrottledMessageSystemReady)
    if not ok or type(ready) ~= "boolean" or U.secret(ready) then
        notReadySince = nil
        return false
    end
    if ready then
        notReadySince = nil
        return true
    end
    if gap > 1 or gap < 0 then
        notReadySince = nil
    end
    notReadySince = notReadySince or t
    -- Retail exposes a server readiness signal with stricter ownership and backoff
    -- semantics. Sending through a locally forced allowance can consume another
    -- addon's request and turns a temporary unavailable API into a false "not found".
    -- Forever keeps its historical stuck-client recovery below.
    if A.isRetail and A.isRetail() then
        return false
    end
    if not peek and t - notReadySince >= A.STUCK then
        notReadySince = t
        A.forced = (A.forced or 0) + 1
        return true
    end
    return false
end

-- Observe whether a click could send, including the existing stuck-client recovery.
-- Painting a button must not spend that allowance before its click can use it.
function A.available()
    if A.ready(true) then
        return true
    end
    local t = GetTime and GetTime() or time()
    return notReadySince ~= nil and t - notReadySince >= A.STUCK
end

-- AUCTION_HOUSE_THROTTLED_SYSTEM_READY, or the auction house closed.
function A.throttleReset()
    notReadySince, lastCheck = nil, nil
end

-- Is this owner the player? Owner lists name the player "player" (TSM normalises it the same way),
-- or give the name, with the realm for a connected realm. Names are not unique on WoW Forever, so
-- a name with another realm is somebody else. The names are worked out once (A.refreshPlayer, at
-- each scan and when the auction house opens): this runs for every row of a full scan.
local myName, myFullName
local mySurnamed
-- Whether prices may carry copper (U.priceGrid). A client without the call is WoW
-- Forever's kind, which takes copper. Retail (interface 100000 and up) lists whole silver only even
-- when SupportsCopperValues() does not say false: its server dropped a post of 299 copper without
-- an answer, and every price on its market is whole silver.
A.RETAIL_INTERFACE = 100000
function A.isRetail()
    local interface = GetBuildInfo and select(4, GetBuildInfo())
    return type(interface) == "number" and interface >= A.RETAIL_INTERFACE, interface
end
function A.readPriceStep()
    local ok, copper = pcall(function()
        return AH.SupportsCopperValues()
    end)
    local retail, interface = A.isRetail()
    U.priceGrid = ((ok and copper == false) or retail) and 100 or 1
    F.Log.devTrace(
        "post.step",
        "price step %d (SupportsCopperValues %s %s, interface %s)",
        U.priceGrid,
        tostring(ok),
        tostring(copper),
        tostring(interface)
    )
end

function A.refreshPlayer()
    local name, surname
    if UnitName then
        name, surname = UnitName("player")
    end
    myName = name
    -- WoW Forever's characters have surnames, and sellers are named with them.
    local consts = Constants and Constants.CharacterNameSeparatorConsts
    local gap = consts and consts.CHARACTERNAME_SURNAME_SEPARATOR or " "
    mySurnamed = name and surname and surname ~= "" and (name .. gap .. surname) or nil
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName())
        or (GetRealmName and (GetRealmName() or ""):gsub("[%s%-]", ""))
    myFullName = myName and realm and realm ~= "" and (myName .. "-" .. realm) or nil
end
function A.isPlayer(owner)
    if not owner or owner == "" then
        return false
    end
    if not myName then
        A.refreshPlayer()
    end
    return owner == "player" or owner == myName or owner == myFullName or owner == mySurnamed
end

-- Full scan
function A.replicate()
    A.replicating = true -- our own call: the ReplicateItems hook ignores it
    F.Log.devTrace("ah.fullscan")
    local ok, err = pcall(AH.ReplicateItems)
    A.replicating = false
    if not ok then
        error(err, 0)
    end
end
function A.replicateCount()
    return AH.GetNumReplicateItems() or 0
end
-- A short mark of the replicated list: its size and a few auctions (first, middle, last). A new
-- answer of the same size is told apart from the list of the previous scan by it.
function A.replicateMark()
    local n = A.replicateCount()
    if n <= 0 then
        return "0"
    end
    local parts = { tostring(n) }
    for _, i in ipairs({ 0, math.floor(n / 2), n - 1 }) do
        local ok, _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, id = pcall(AH.GetReplicateItemInfo, i)
        parts[#parts + 1] = ok and (tostring(id) .. "x" .. tostring(count) .. "@" .. tostring(buyout)) or "?"
    end
    return table.concat(parts, ":")
end
-- One auction of the full scan: buyout is for the whole stack. With `raw`, also every field as the
-- server sent it (second result), read before the game has loaded the item too.
-- The raw fields are one table, filled again for each row: they are read once, as the row is read
-- (F.Raw.capture turns them into a line at once), and a new table for each of 290 000 rows was work
-- for the garbage collector.
local rawFields = {}
local function replicateRead(i, raw, reuse, links)
    local _, _, count, _, _, _, _, minBid, increment, buyout, bidAmount, _, _, owner, _, _, id, complete =
        AH.GetReplicateItemInfo(i)
    if not id then
        return nil
    end
    local band, link
    if complete or raw then
        if AH.GetReplicateItemTimeLeft then
            local ok, left = pcall(AH.GetReplicateItemTimeLeft, i)
            band = ok and U.finite(left) and math.max(0, math.min(3, left - 1)) or nil
        end
        -- Only a confirmed ordinary item or commodity shares its group link. Gear
        -- needs each lot's ending, and guesses can still turn out to be gear.
        local kind = links and complete and kinds[id]
        if kind == "commodity" or kind == "item" then
            link = links[id]
        end
        if not link and AH.GetReplicateItemLink then
            link = AH.GetReplicateItemLink(i)
        end
    end
    local row = reuse or {}
    row.id, row.complete = id, complete and true or false
    if complete then
        row.count, row.buyout = count or 1, buyout or 0
        row.owner, row.band, row.link = owner, band, link
        row.minBid = (bidAmount or 0) > 0 and bidAmount + (increment or 0) or minBid
    end
    if not raw then
        return row
    end
    local fields = rawFields
    fields.id, fields.count, fields.buyout, fields.minBid = id, count, buyout, minBid
    fields.bid, fields.band, fields.own, fields.link = bidAmount, band, A.isPlayer(owner), link
    return row, fields
end
-- The item and link of one auction of the full scan, for the gear key probe (/ff probe).
function A.replicateLink(i)
    local id = select(17, AH.GetReplicateItemInfo(i))
    return id, id and AH.GetReplicateItemLink and AH.GetReplicateItemLink(i) or nil
end
function A.replicateRow(i, reuse, links)
    return (replicateRead(i, false, reuse, links))
end

-- Every field of a full-scan auction, also before the game has loaded the item (raw scans), and the
-- auction as A.replicateRow reads it, from one read. The fields table is filled again by the next
-- call: use it before reading another row: read for each separately, every row of a scan
-- (up to 290 000) asked the client six times.
function A.replicateRaw(i, reuse, links)
    local row, raw = replicateRead(i, true, reuse, links)
    return raw, row
end

-- The full scan tells how long each auction has left: sales can be tracked lot by lot.
function A.canTrackLots()
    return AH.GetReplicateItemTimeLeft ~= nil
end

-- Exact search
local SORTS = nil
local function sorts()
    SORTS = SORTS or { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
    return SORTS
end
-- A.ownSearch marks Forever Flip's own item searches for the hooks (A.hookBrowse): only searches
-- nobody here sent are the player's.
local function ownSearch(fn, ...)
    A.ownSearch = true
    local ok, err = pcall(fn, ...)
    A.ownSearch = false
    if not ok then
        error(err, 0)
    end
end
function A.search(item)
    A.noteItemSearch(plainKey(item.id))
    if item.kind == "gear" and AH.SendSellSearchQuery then
        ownSearch(AH.SendSellSearchQuery, plainKey(item.id), sorts(), true)
    else
        ownSearch(AH.SendSearchQuery, plainKey(item.id), sorts(), true)
    end
end

-- Browse rows of the current answer whose item-key versions were learned (A.browseAnswer). Every
-- browse sent, ours or another addon's (the hook), replaces the results: reading starts over.
local learnedRows = 0
A.browseSerial = 0 -- a new browse replaces the answer, requesting another page does not

-- Sends a browse query of Forever Flip's own, marked for the hooks like ownSearch above.
local function ownBrowse(fn, ...)
    learnedRows = 0
    A.ownBrowse = true
    local ok, err = pcall(fn, ...)
    A.ownBrowse = false
    if not ok then
        error(err, 0)
    end
end

-- Gear in two steps (see the top of the file). Step 1: a browse by the item's own name (without
-- the ending), which lists its item-key versions.
function A.canSearchGear()
    return A.canBrowse()
end
function A.gearBrowse(item)
    local name = U.itemInfo(item.id)
    ownBrowse(AH.SendBrowseQuery, {
        searchString = name or item.name or "",
        sorts = sorts(),
        filters = {},
        itemClassFilters = {},
    })
end

-- The server sells an auction of gear or an item only from the last item search: once another item
-- was searched (Check all, the game's Buy tab, another addon), a purchase of the earlier one is
-- dropped without an answer (seen in game). Every item search is noted, whoever sends it.
function A.noteItemSearch(itemKey)
    if type(itemKey) == "table" and itemKey.itemID then
        A.lastItemSearch = {
            id = itemKey.itemID,
            level = itemKey.itemLevel or 0,
            suffix = itemKey.itemSuffix or 0,
            species = itemKey.battlePetSpeciesID or 0,
            at = F.Engine.clock(),
        }
    end
end
function A.searchedLast(id, key)
    local s = A.lastItemSearch
    if not s or s.id ~= id then
        return s == nil
    end
    if key and ((s.species or 0) ~= 0 or key:match("^[ig]:%d+:[@p]%d+")) then
        local item = U.parseKey(key)
        return item
            and (item.battlePetSpeciesID or 0) == s.species
            and (not item.level or item.level == s.level and s.suffix == 0)
    end
    return true
end

-- Browse queries Forever Flip did not send (the game's Buy tab, another addon) replace the results:
-- a gear search waiting for its own answer is told (Deals.onForeignBrowse).
--
-- A search Forever Flip did not send while its own page is hidden is the player's, in the game's Buy
-- tab: background work (the sniper, automatic checks) gives way to it (A.playerUse). The hooks only
-- listen (hooksecurefunc); nothing of the game's call is changed.
function A.hookBrowse()
    if A.browseHooked or not hooksecurefunc or not AH.SendBrowseQuery then
        return
    end
    A.browseHooked = true
    local function player()
        if A.ownBrowse or A.ownSearch then
            return
        end
        if F.Engine.screen().covers then
            return -- Forever Flip's page is shown, not the Buy tab: another addon searched
        end
        A.playerAt = F.Engine.clock()
        if F.Sniper and F.Sniper.onPlayerQuery then
            F.Sniper.onPlayerQuery()
        end
    end
    for _, name in ipairs({ "SendSearchQuery", "SendSellSearchQuery" }) do
        if AH[name] then
            hooksecurefunc(AH, name, function(itemKey)
                A.noteItemSearch(itemKey)
                if name == "SendSearchQuery" then
                    player()
                end
            end)
        end
    end
    for _, name in ipairs({ "SendBrowseQuery", "SearchForItemKeys" }) do
        if AH[name] then
            hooksecurefunc(AH, name, function()
                A.browseSerial = A.browseSerial + 1
                learnedRows = 0
                if not A.ownBrowse then
                    A.foreignAt = F.Engine.clock()
                    F.Deals.onForeignBrowse()
                    player()
                end
            end)
        end
    end
    -- The Buy tab's favorites list: Forever Flip never asks for it.
    if AH.SearchForFavorites then
        hooksecurefunc(AH, "SearchForFavorites", function()
            A.browseSerial = A.browseSerial + 1
            learnedRows = 0
            A.foreignAt = F.Engine.clock()
            F.Deals.onForeignBrowse()
            player()
        end)
    end
end
-- Every auction request sent, Forever Flip's, the game's or another addon's: how many, and who made
-- the last A.REQUESTS_KEPT. Scan asks the count to tell whether a server error can only be about its
-- full scan (S.onError); the bug report lists the callers. The hooks only listen.
A.REQUEST_NAMES = {
    "SendBrowseQuery",
    "SearchForItemKeys",
    "SearchForFavorites",
    "SendSearchQuery",
    "SendSellSearchQuery",
    "RequestMoreBrowseResults",
    "RequestMoreItemSearchResults",
    "RequestMoreCommoditySearchResults",
    "RefreshItemSearchResults",
    "RefreshCommoditySearchResults",
    "QueryOwnedAuctions",
    "QueryBids",
    "StartCommoditiesPurchase",
    "ConfirmCommoditiesPurchase",
    "PlaceBid",
    "PostItem",
    "PostCommodity",
    "ConfirmPostItem",
    "ConfirmPostCommodity",
    "CancelAuction",
}
A.REQUESTS_KEPT = 40
A.requestLog = {}
A.requests = 0

-- The addon the call came from: the first one in the stack that is not this one, else this one.
local function caller()
    if not debugstack then
        return "?"
    end
    local found = "?"
    for name in tostring(debugstack(2, 8, 0)):gmatch("AddOns[/\\]([^/\\]+)") do
        if name ~= "ForeverFlip" then
            return name
        end
        found = name
    end
    return found
end

function A.requestCount()
    return A.requests
end

function A.hookRequests()
    if A.requestsHooked or not hooksecurefunc then
        return
    end
    A.requestsHooked = true
    for _, name in ipairs(A.REQUEST_NAMES) do
        if AH[name] then
            hooksecurefunc(AH, name, function()
                A.requests = A.requests + 1
                table.insert(A.requestLog, 1, { at = F.Engine.clock(), name = name, by = caller() })
                A.requestLog[A.REQUESTS_KEPT + 1] = nil
            end)
        end
    end
end

-- True when somebody else sent a browse a moment ago: its answer may still be on the way, and would
-- arrive after (and be read as) the answer to a browse sent now.
A.FOREIGN_WAIT = 10
function A.foreignRecent()
    return A.foreignAt ~= nil and F.Engine.clock() - A.foreignAt < A.FOREIGN_WAIT
end

-- Item-key versions, learned from owned auctions and browse answers (ours or other addons) and
-- kept between sessions: F.db.itemKeys[id] = { at = time, list = { { l = level, s = suffix,
-- n = lower-case name or nil }, ... } }. A check of gear then searches its versions straight away
-- (one search per version of the ending) instead of a browse by name first and every version of
-- every ending after it: a gear check took 17 searches for an item listed in 16 endings, and the
-- browse filled the game's own Buy tab with that item (seen in game). As Auctionator does, the
-- item-key info is in the client's cache before a version is searched.
A.KEYS_FRESH = 6 * 3600
A.KEYS_MAX = 60
-- Every item browsed gets an entry: those not seen for two weeks are forgotten, once a session.
A.KEYS_KEEP = 14 * 86400
local keysPruned = false
local function pruneKeys()
    keysPruned = true
    local now = F.Engine.clock()
    for id, e in pairs(F.db.itemKeys) do
        if type(e) ~= "table" or not U.finite(e.at) or now - e.at > A.KEYS_KEEP then
            F.db.itemKeys[id] = nil
        end
    end
end
function A.rememberKey(key, link, owned)
    local id = type(key) == "table" and key.itemID
    if not F.db or not U.finite(id) or id <= 0 or kinds[id] == "commodity" or (key.battlePetSpeciesID or 0) ~= 0 then
        return
    end
    local info = select(2, pcall(AH.GetItemKeyInfo, key))
    if type(info) == "table" then
        kinds[id] = info.isCommodity and "commodity" or info.isEquipment and "gear" or "item"
        guesses[id] = nil
    end
    if kinds[id] == "commodity" then
        return
    end
    -- One owned gear version does not describe every version of the same ending.
    -- Its complete candidate list still comes from browsing, as before.
    if owned and kinds[id] ~= "item" then
        return
    end
    F.db.itemKeys = type(F.db.itemKeys) == "table" and F.db.itemKeys or {}
    if not keysPruned then
        pruneKeys()
    end
    local e = F.db.itemKeys[id]
    if type(e) ~= "table" or type(e.list) ~= "table" then
        e = { list = {} }
        F.db.itemKeys[id] = e
    end
    e.at = F.Engine.clock()
    local name = U.linkName(link) or (type(info) == "table" and info.itemName)
    name = type(name) == "string" and U.keyName(name) or nil
    local level, suffix = key.itemLevel or 0, key.itemSuffix or 0
    for _, v in ipairs(e.list) do
        if v.l == level and v.s == suffix then
            v.n = name or v.n
            return
        end
    end
    if #e.list < A.KEYS_MAX then
        e.list[#e.list + 1] = { l = level, s = suffix, n = name }
    end
end

local function knownVersion(id, v)
    if v.mixed then
        return nil
    end
    local ending = v.s and v.s ~= 0 and U.endingName(id, v.s) or nil
    if v.e and ending and v.e ~= ending then
        return nil
    end
    return v.e or ending
end

-- The versions to search for `item` (gear: those named like its ending when the names are known,
-- else every version of the item), or nil when none were learned lately: a browse then.
function A.cachedKeys(item, firstOnly)
    -- A level or a pet species in the shopping key already identifies the
    -- requested version. The cache for an entire item ID cannot replace it.
    if item.level or item.battlePetSpeciesID then
        local key = plainKey(item.id)
        key.itemLevel = item.level or 0
        key.battlePetSpeciesID = item.battlePetSpeciesID or 0
        return { key }, false
    end
    local all = F.db and type(F.db.itemKeys) == "table" and F.db.itemKeys[item.id]
    if type(all) ~= "table" or type(all.list) ~= "table" or #all.list == 0 then
        return nil
    end
    if F.Engine.clock() - (all.at or 0) > A.KEYS_FRESH then
        return nil
    end
    -- A version whose ending is not known yet may be this one: it is searched too. Only versions
    -- known to carry another ending are left out. Returns the keys, and true when they are every
    -- version of the item (their rows then answer every ending of it at once).
    local versions, named = {}, false
    if item.name and item.name ~= "" then
        for _, v in ipairs(all.list) do
            local ending = knownVersion(item.id, v)
            local own = v.n == item.name or ending == item.name
            if own or not ending then
                versions[#versions + 1] = v
                named = named or own
                if firstOnly and (named or versions[1] == all.list[1]) then
                    break
                end
            end
        end
    end
    local list = named and versions or all.list
    for i = 1, firstOnly and 1 or #list do
        local v = list[i]
        versions[i] = { itemID = item.id, itemLevel = v.l or 0, itemSuffix = v.s or 0, battlePetSpeciesID = 0 }
    end
    if firstOnly then
        return { versions[1] }
    end
    return versions, #versions == #all.list
end

local function itemSellers(row)
    local seller = F.Bids.sellerFor(row.auctionID, row)
    local names = type(seller.owners) == "table" and seller.owners or nil
    return seller.owner or names and names[1] or nil, names
end

local function readItems(searchKey, item, collect)
    local count = AH.GetNumItemSearchResults(searchKey) or 0
    local rows, version = {}, collect and { rows = {} } or nil
    for i = 1, count do
        local r = AH.GetItemSearchResultInfo(searchKey, i)
        local name
        if version and r then
            name = U.keyName(U.linkName(r.itemLink) or "")
            if name == "" or version.name and version.name ~= name then
                version.mixed = true
            elseif not version.name then
                version.name, version.link = name, r.itemLink
            end
        end
        if
            r
            and (r.buyoutAmount or 0) > 0
            and (r.quantity or 0) > 0
            and not r.containsOwnerItem
            and not r.containsAccountItem
        then
            local keep = item and sameEnding(item, r.itemLink, name)
            if keep or version then
                local owner, names = itemSellers(r)
                local row = {
                    unit = r.buyoutAmount,
                    qty = r.quantity,
                    auctionID = r.auctionID,
                    link = r.itemLink,
                    searchKey = searchKey,
                    owner = owner,
                    owners = names,
                    band = r.timeLeft,
                }
                if keep then
                    rows[#rows + 1] = row
                end
                if version then
                    version.rows[#version.rows + 1] = row
                end
            end
        end
    end
    return rows, count, version
end

-- Every other player's lot of one item-key version, whatever its ending, and the ending's name
-- (lower case; one version is one ending). The name is remembered for the version, so the next
-- check of the item searches only the versions of its own ending.
function A.versionRows(searchKey, inspect, version, partial)
    version = version or select(3, readItems(searchKey, nil, true))
    local rows, name, link, mixed = version.rows, version.name, version.link, version.mixed
    -- A level-limited sample cannot establish the only ending of a version.
    if
        partial
        or (searchKey.battlePetSpeciesID or 0) ~= 0
        or inspect and (inspect.minLevel > 0 or inspect.maxLevel > 0)
    then
        return nil, rows, mixed
    end
    if link or mixed then
        if not mixed and (searchKey.itemSuffix or 0) ~= 0 then
            U.learnEnding(searchKey.itemID, searchKey.itemSuffix, name)
        end
        if not mixed then
            A.rememberKey(searchKey, link)
        end
        local e = F.db and type(F.db.itemKeys) == "table" and F.db.itemKeys[searchKey.itemID]
        for _, v in ipairs(type(e) == "table" and type(e.list) == "table" and e.list or {}) do
            if v.l == (searchKey.itemLevel or 0) and v.s == (searchKey.itemSuffix or 0) then
                if mixed then
                    v.mixed, v.e = true, nil
                elseif not v.mixed then
                    v.e = name
                end
            end
        end
        if not mixed then
            return name, rows
        end
    end
    return nil, rows, mixed
end

function A.forgetKeys(id)
    if F.db and type(F.db.itemKeys) == "table" then
        F.db.itemKeys[id] = nil
    end
end

-- The client knows the item's auction house data: a search of it is answered. Without it the
-- server often ignores the search (Auctionator waits for it too); the data is asked for.
function A.keyInfoReady(item, key)
    local ok, info = pcall(AH.GetItemKeyInfo, key or plainKey(item.id))
    if ok and type(info) == "table" then
        return true
    end
    A.requestItem(item.id)
    return false
end

-- The game's own Buy, Sell or Auctions page is shown: the player works there, and a search sent
-- now would replace what that page shows. Background searches wait meanwhile.
--
-- That check alone was not enough: it looks only at the moment a query is sent. A query sent a
-- moment before the player opened the Buy tab took the player's own browse answer for its own and
-- asked for its next pages, and nothing knew the player had searched. Now the player's searches are
-- heard too (A.hookBrowse): for A.PLAYER_IDLE seconds after one, background work waits, unless
-- Forever Flip's own page is shown or the game's pages read as left. Pages are only read through the
-- widget API (IsShown); nothing is called on or written into them.
A.PLAYER_IDLE = 60
local PURCHASE = { "ItemBuyFrame", "CommoditiesBuyFrame", "BuyDialog" }
local SELL = { "ItemSellFrame", "CommoditiesSellFrame" }
local function page(name)
    local p = rawget(AuctionHouseFrame, name)
    if type(p) == "table" and p.IsShown then
        return p
    end
end
local function anyShown(names)
    for _, name in ipairs(names) do
        local p = page(name)
        if p and p:IsShown() then
            return true
        end
    end
    return false
end
-- Why the player's use of the game's own pages holds background work, or nil: "purchase" (an item
-- or commodity purchase page or its confirmation), "buy" (the Buy tab's list, or a search of the
-- player's within A.PLAYER_IDLE seconds), "sell" (the game's Sell page).
function A.playerUse()
    local f = AuctionHouseFrame
    if not f or not f.IsShown or not f:IsShown() then
        return nil
    end
    -- Forever Flip's page stands over the game's window, which stays shown under it with the page
    -- the player last left: none of its pages is in view, whatever IsShown says.
    if F.Engine.screen().covers then
        return nil
    end
    if anyShown(PURCHASE) then
        return "purchase"
    end
    local browse = page("BrowseResultsFrame")
    -- The Buy tab behind the simple window is only a backdrop until the player searches there.
    local searched = A.playerAt and F.Engine.clock() - A.playerAt < A.PLAYER_IDLE
    if browse and browse:IsShown() and (searched or not F.Engine.screen().simple) then
        return "buy"
    end
    if anyShown(SELL) then
        return "sell"
    end
    if A.playerAt and F.Engine.clock() - A.playerAt < A.PLAYER_IDLE then
        if F.Engine.screen().covers then
            return nil -- back on Forever Flip's page
        end
        if browse then
            return nil -- the Buy tab reads as hidden: the player left it
        end
        return "buy"
    end
    return nil
end
function A.nativeShown()
    return A.playerUse() ~= nil
end

-- The item-key versions of `id` in the browse results so far. With `name` (an ending), versions
-- known to carry another ending are left out; the second result is true when none was.
function A.gearKeys(id, name, results)
    if not A.browseFull() then
        return nil
    end
    local out, skipped = {}, false
    local known = {}
    local e = name and F.db and type(F.db.itemKeys) == "table" and F.db.itemKeys[id]
    for _, v in ipairs(type(e) == "table" and type(e.list) == "table" and e.list or {}) do
        known[(v.l or 0) .. ":" .. (v.s or 0)] = knownVersion(id, v)
    end
    if not results then
        local ok, all = pcall(AH.GetBrowseResults)
        if not ok or type(all) ~= "table" then
            return nil
        end
        results = all
    end
    for _, r in ipairs(results) do
        local k = type(r) == "table" and r.itemKey
        if type(k) ~= "table" or not U.finite(k.itemID) or k.itemID <= 0 then
            return nil
        end
        if k.itemID == id then
            local n = known[(k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0)]
            if n == nil or n == name then
                out[#out + 1] = k
            else
                skipped = true
            end
        end
    end
    return out, not skipped
end
-- Step 2: one exact version, and its next page.
function A.searchKey(key, inspect)
    A.noteItemSearch(key)
    if inspect and (inspect.minLevel > 0 or inspect.maxLevel > 0) then
        ownSearch(AH.SendSearchQuery, key, sorts(), true, inspect.minLevel, inspect.maxLevel)
        return
    end
    ownSearch(AH.SendSearchQuery, key, sorts(), true)
end
function A.moreKey(key)
    return AH.RequestMoreItemSearchResults(key)
end
function A.more(item)
    if item.kind == "commodity" then
        return AH.RequestMoreCommoditySearchResults(item.id)
    else
        return AH.RequestMoreItemSearchResults(plainKey(item.id))
    end
end
-- The time-left band (M.BAND_MIN) of a commodity result, which tells seconds.
local function bandOf(seconds)
    if not U.finite(seconds) then
        return nil
    end
    return seconds >= 43200 and 3 or seconds >= 7200 and 2 or seconds >= 1800 and 1 or 0
end

-- Quantity below excludes the player's units. If the bucket also names the
-- player, those units cannot make a blocked seller eligible. Never change
-- the client's list or guess the other owners of an incomplete bucket.
local function commodityOwners(row)
    local names = type(row.owners) == "table" and row.owners or nil
    if not names or (row.numOwnerItems or 0) <= 0 then
        return names
    end
    local count, others = 0, {}
    for _ in pairs(names) do
        count = count + 1
    end
    if count ~= #names then
        return names
    end
    for i = 1, count do
        if not A.isPlayer(names[i]) then
            others[#others + 1] = names[i] or false
        end
    end
    return others
end

-- Listings of other players, cheapest first: {unit, qty, auctionID, band}. Returns rows, complete, and
-- the number of results the answer holds so far, those left out included (the player's own lots,
-- bids, other endings): a next page of only those adds no row, yet it is the page asked for.
function A.rows(item, searchKey, collect)
    local rows, complete, count, version = {}, false, 0, nil
    if item.kind == "commodity" then
        complete = AH.HasFullCommoditySearchResults(item.id)
        count = AH.GetNumCommoditySearchResults(item.id) or 0
        for i = 1, count do
            local r = AH.GetCommoditySearchResultInfo(item.id, i)
            local qty = r and (r.quantity - (r.numOwnerItems or 0)) or 0
            if r and qty > 0 and (r.unitPrice or 0) > 0 then
                -- The seller's name (the first of the lot's owners), for the Advisor's rivals.
                local names = commodityOwners(r)
                rows[#rows + 1] = {
                    unit = r.unitPrice,
                    qty = qty,
                    auctionID = r.auctionID,
                    owner = names and names[1] or nil,
                    owners = names,
                    band = bandOf(r.timeLeftSeconds),
                }
            end
        end
    else
        local key = type(searchKey) == "table" and searchKey or plainKey(item.id)
        complete = AH.HasFullItemSearchResults(key)
        rows, count, version = readItems(key, item, collect)
    end
    table.sort(rows, function(a, b)
        return a.unit < b.unit
    end)
    return rows, complete, count, version
end

-- Browse and key queries: the lowest price of many items at once (fast sniper)
function A.canBrowse()
    return AH.SendBrowseQuery ~= nil and AH.GetBrowseResults ~= nil and AH.HasFullBrowseResults ~= nil
end
function A.canSearchKeys()
    return A.canBrowse() and type(AH.SearchForItemKeys) == "function"
end
function A.browse()
    ownBrowse(AH.SendBrowseQuery, { searchString = "", sorts = sorts(), filters = {}, itemClassFilters = {} })
end
-- A search by name, as the game's Buy tab sends it (the shopping list's lookup).
function A.nameBrowse(text)
    ownBrowse(AH.SendBrowseQuery, { searchString = text, sorts = sorts(), filters = {}, itemClassFilters = {} })
end
local browseQuality =
    { [0] = "PoorQuality", "CommonQuality", "UncommonQuality", "RareQuality", "EpicQuality", "LegendaryQuality" }
local function browseNumber(n)
    return U.finite(n) and n >= 0 and n == math.floor(n)
end

-- A Buy bucket may contain different qualities. Only the lot's actual
-- link can disqualify it, never the default version for the same item ID.
function A.matchesVariant(link, spec)
    if not (spec.rarities or spec.minLevel or spec.maxLevel) then
        return true
    end
    local _, _, quality, _, required = U.itemInfo(link)
    if spec.rarities and browseNumber(quality) and not spec.rarities[quality] then
        return false
    end
    if browseNumber(required) and required > 0 then
        return required >= (spec.minLevel or 0) and (not spec.maxLevel or required <= spec.maxLevel)
    end
    return true
end

-- Only player searches take the Buy tab's filters. Never retry a rejected query without them.
local function sendPlayerBrowse(text, spec)
    local filters, classes = {}, {}
    local function add(name)
        local value = Enum.AuctionHouseFilter and Enum.AuctionHouseFilter[name]
        if not browseNumber(value) then
            return false
        end
        filters[#filters + 1] = value
        return true
    end
    if spec.usable and not add("UsableOnly") or spec.uncollected and not add("UncollectedOnly") then
        return false
    end
    if spec.rarities then
        local before = #filters
        for quality = 0, 5 do
            if spec.rarities[quality] and not add(browseQuality[quality]) then
                return false
            end
        end
        if #filters == before then
            return false -- no quality selected: an empty filters array would match everything
        end
    end
    local low, high = spec.minLevel or 0, spec.maxLevel or 0
    if not browseNumber(low) or not browseNumber(high) or high > 0 and low > high then
        return false
    end
    if spec.sub then
        classes = spec.sub
        if #classes == 0 then
            return false
        end
    elseif spec.class ~= nil then
        classes[1] = { classID = spec.class }
    end
    for _, c in ipairs(classes) do
        if
            not browseNumber(c.classID)
            or c.subClassID ~= nil and not browseNumber(c.subClassID)
            or c.inventoryType ~= nil and not browseNumber(c.inventoryType)
        then
            return false
        end
    end
    return AH.SendBrowseQuery({
        searchString = text,
        sorts = sorts(),
        filters = filters,
        itemClassFilters = classes,
        minLevel = spec.minLevel,
        maxLevel = spec.maxLevel,
    })
end
-- Leave ownBrowse unset so background work gives way as it does to the game's Buy tab. The
-- documented API returns nothing on success. A synchronous refusal can also be explicit.
function A.playerBrowse(text, spec)
    local ok, result = pcall(sendPlayerBrowse, text, spec or {})
    return ok and not U.secret(result) and result ~= false
end

-- A category can include multiple subclasses and slots. Any one complete match suffices.
local function matchCategory(id, spec, class, sub)
    if not U.finite(class) then
        return nil
    end
    if not spec.sub then
        return class == spec.class
    end
    local inventory, unknown
    for _, c in ipairs(spec.sub) do
        if class == c.classID then
            if c.subClassID ~= nil and not U.finite(sub) then
                unknown = true
            elseif c.subClassID == nil or sub == c.subClassID then
                if c.inventoryType == nil then
                    return true
                end
                if inventory == nil then
                    local ok, slot = pcall(C_Item and C_Item.GetItemInventoryTypeByID, id)
                    inventory = ok and U.finite(slot) and slot or false
                end
                if not inventory then
                    unknown = true
                elseif inventory == c.inventoryType then
                    return true
                end
            end
        end
    end
    if unknown then
        return nil
    end
    return false
end

-- The same immutable classification is used for sidebar counts and live rows.
-- Do not trigger an item-data download just to draw a category count.
function A.browseClass(id)
    if C_Item and C_Item.GetItemInfoInstant then
        local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
        if U.finite(class) and U.finite(sub) then
            return class, sub
        end
        if U.finite(class) then
            return class
        end
    end
    if not (C_Item and C_Item.IsItemDataCachedByID) or C_Item.IsItemDataCachedByID(id) then
        local class, sub = select(12, U.itemInfo(id))
        return class, sub
    end
end

local function localBrowse(id, spec)
    -- Check the inexpensive category first, before loading names and links for unrelated rows.
    local checkClass = spec.class ~= nil or spec.sub
    if checkClass and C_Item and C_Item.GetItemInfoInstant then
        local ok, _, _, _, _, _, class, sub = pcall(C_Item.GetItemInfoInstant, id)
        if ok then
            local match = matchCategory(id, spec, class, sub)
            if match == false then
                return false
            end
            checkClass = match == nil -- try the full item data if the instant lookup was incomplete
        end
    end
    local low, high = spec.minLevel or 0, spec.maxLevel or 0
    local level = low > 0 or high > 0
    if level or spec.rarities or checkClass then
        -- Avoid GetItemInfo's own server request for every uncached row in a full scan.
        if C_Item and C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id) then
            A.requestItem(id)
            return nil
        end
        local _, _, quality, _, required, _, _, _, _, _, _, class, sub = U.itemInfo(id)
        if level and not U.finite(required) or spec.rarities and not U.finite(quality) then
            A.requestItem(id)
            return nil
        end
        if level and (required < low or high > 0 and required > high) then
            return false
        end
        if spec.rarities and not spec.rarities[quality] then
            return false
        end
        if checkClass then
            local match = matchCategory(id, spec, class, sub)
            if match == nil then
                A.requestItem(id)
            end
            if not match then
                return match
            end
        end
    end
    if spec.usable then
        -- IsUsableItem checks activation, including mana, not eligibility for this character.
        local usable = C_PlayerInfo and C_PlayerInfo.CanUseItem and C_PlayerInfo.CanUseItem(id)
        if U.secret(usable) or type(usable) ~= "boolean" then
            return nil
        elseif not usable then
            return false
        end
    end
    -- Only the house can check collection status across every item type.
    if spec.uncollected then
        return nil
    end
    return true
end

-- Camelot filters on the required character level. itemLevel on the key is
-- a version identifier, and different versions can share a name and item ID.
local function browseRequiredLevel(id, key)
    if not key or key.itemID ~= id or (key.battlePetSpeciesID or 0) ~= 0 then
        return
    end
    if AH.GetItemKeyRequiredLevel then
        local ok, level = pcall(AH.GetItemKeyRequiredLevel, key)
        if ok and browseNumber(level) and level > 0 then
            return level
        end
        return -- zero, hidden and unavailable levels do not contradict a server result
    end
    if C_Item and C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id) then
        return
    end
    local sample
    if AH.GetItemKeySampleLink then
        local ok, link = pcall(AH.GetItemKeySampleLink, key)
        if not ok or U.secret(link) then
            return
        end
        if link then
            if type(link) ~= "string" or tonumber(link:match("|Hitem:(%d+)")) ~= id then
                return
            end
            sample = link
        end
    end
    -- Older clients may only resolve GetItemInfo by ID. Never substitute
    -- the base record for a levelled or suffixed key without a matching link.
    if not sample and ((key.itemSuffix or 0) ~= 0 or (key.itemLevel or 0) ~= 0) then
        return
    end
    local _, base, _, itemLevel, required = U.itemInfo(id)
    if U.secret(base) then
        return
    end
    if sample and sample ~= base then
        required = select(5, U.itemInfo(sample))
    elseif
        (key.itemSuffix or 0) ~= 0
        or (key.itemLevel or 0) ~= 0 and (not browseNumber(itemLevel) or key.itemLevel ~= itemLevel)
    then
        return
    end
    if browseNumber(required) and required > 0 then
        return required
    end
end

-- A bucket of equipment or pets may span several qualities. Only a
-- confirmed commodity has a single quality independent of the active filter.
local function commodityQuality(id, key)
    if not key or not U.finite(key.itemID) or key.itemID ~= id or not AH.GetItemKeyInfo then
        return
    end
    if U.secret(key.battlePetSpeciesID) or (key.battlePetSpeciesID or 0) ~= 0 then
        return
    end
    -- liveBrowse is protected by its callers. Never derive the quality
    -- from the base ID or ask the client to restrict it to the new filter.
    local info = AH.GetItemKeyInfo(key, false)
    if type(info) ~= "table" or U.secret(info) or not U.finite(info.itemID) or info.itemID ~= id then
        return
    end
    if
        U.secret(info.isCommodity)
        or info.isCommodity ~= true
        or U.secret(info.isEquipment)
        or info.isEquipment
        or U.secret(info.isPet)
        or info.isPet
        or U.secret(info.battlePetSpeciesID)
        or (info.battlePetSpeciesID or 0) ~= 0
    then
        return
    end
    if browseNumber(info.quality) and info.quality <= 5 then
        return info.quality
    end
end

local function liveBrowse(id, spec, key)
    local category = true
    if spec.sub or spec.class ~= nil then
        local class, sub = A.browseClass(id)
        category = matchCategory(id, spec, class, sub)
        if category == false then
            return false
        end
    end
    local low, high = spec.minLevel or 0, spec.maxLevel or 0
    if key and (low > 0 or high > 0) then
        local required = browseRequiredLevel(id, key)
        if not required then
            category = nil
        elseif required < low or high > 0 and required > high then
            return false
        end
    end
    if spec.rarities then
        local quality = commodityQuality(id, key)
        if not quality then
            return nil
        end
        if not spec.rarities[quality] then
            return false
        end
    end
    return category
end

-- A category click reuses the spec table. Its subcategories and rarity choices are
-- immutable, so keep just the fields which can identify an earlier answer.
function A.browseSpec(spec)
    return {
        class = spec.class,
        sub = spec.sub,
        minLevel = spec.minLevel,
        maxLevel = spec.maxLevel,
        rarities = spec.rarities,
    }
end

-- UPDATED carries no request ID. Keep the new request open only for an
-- unambiguous old reply. A broad first page may still have matches to append.
function A.displacedBrowse(rows, before, now)
    if not before or #rows == 0 then
        return false
    end
    if
        before.class == now.class
        and before.sub == now.sub
        and before.minLevel == now.minLevel
        and before.maxLevel == now.maxLevel
        and before.rarities == now.rarities
    then
        return false
    end
    for _, row in ipairs(rows) do
        local ok, current = pcall(liveBrowse, row.id, now, row.itemKey)
        if not ok or current ~= false then
            return false
        end
        local known, previous = pcall(liveBrowse, row.id, before, row.itemKey)
        if not known or not previous then
            return false
        end
    end
    return A.browseFull()
end

-- Check versions before aggregation. Groups may contain several versions,
-- so only immutable categories can be checked again without a key.
function A.matchesBrowse(id, spec, live, key)
    if not spec or not next(spec) then
        return true
    end
    if spec.rarities and not next(spec.rarities) then
        return false
    end
    if live then
        local ok, matches = pcall(liveBrowse, id, spec, key)
        return not ok or matches ~= false
    end
    local ok, matches = pcall(localBrowse, id, spec)
    if ok then
        return matches
    end
    return nil
end
-- The browse results as { id, name, kind, suffix }, and true while a row's name has not arrived yet.
function A.browseNames()
    local out, unnamed = {}, false
    local ok, results = pcall(AH.GetBrowseResults)
    for _, r in ipairs(ok and type(results) == "table" and results or {}) do
        local key = type(r) == "table" and r.itemKey
        if key then
            local got, info = pcall(AH.GetItemKeyInfo, key)
            if got and type(info) == "table" and info.itemName and info.itemName ~= "" then
                local kind = info.isCommodity and "commodity" or info.isEquipment and "gear" or "item"
                out[#out + 1] = { id = key.itemID, name = info.itemName, kind = kind, suffix = key.itemSuffix }
            else
                unnamed = true
            end
        end
    end
    return out, unnamed
end
function A.browseMore()
    AH.RequestMoreBrowseResults()
end
function A.browseFull()
    return AH.HasFullBrowseResults()
end
function A.searchKeys(ids)
    local keys = {}
    for i, id in ipairs(ids) do
        keys[i] = plainKey(id)
    end
    ownBrowse(AH.SearchForItemKeys, keys, sorts())
end
function A.dealKey(item)
    if item.kind ~= "gear" or not item.suffix or item.suffix <= 0 then
        return plainKey(item.id)
    end
    local cached = type(F.db.itemKeys) == "table" and F.db.itemKeys[item.id]
    local level
    if type(cached) == "table" and type(cached.list) == "table" then
        for _, v in ipairs(cached.list) do
            if type(v) == "table" and v.s == item.suffix and U.finite(v.l) and v.l > 0 then
                level = v.l
                if v.e == item.name or v.n == item.name then
                    break
                end
            end
        end
    end
    if not level then
        level = select(4, U.itemInfo(item.id))
    end
    if not U.finite(level) or level <= 0 then
        return plainKey(item.id)
    end
    return { itemID = item.id, itemLevel = level, itemSuffix = item.suffix, battlePetSpeciesID = 0 }
end
-- One query for the lowest price of each item-key version of a gear item (its answer is a browse
-- answer: A.versionPrices reads it).
function A.searchVersions(keys)
    ownBrowse(AH.SearchForItemKeys, keys, sorts())
end
-- The lowest price of each version of item `id` in the browse results: "level:suffix" -> copper.
-- It may be a bid, another ending's lot or the player's own: never above the lots of the version.
function A.versionPrices(id, results, index)
    index = index or {}
    if not index.prices then
        index.prices = {}
        if not results then
            local ok, all = pcall(AH.GetBrowseResults)
            results = ok and type(all) == "table" and all or {}
        end
        for _, r in ipairs(results) do
            local k = type(r) == "table" and r.itemKey
            if type(k) ~= "table" or not U.finite(k.itemID) or not U.finite(r.minPrice) or r.minPrice <= 0 then
                index.prices = {}
                break
            end
            local prices = index.prices[k.itemID] or {}
            index.prices[k.itemID] = prices
            local v = (k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0)
            prices[v] = math.min(prices[v] or math.huge, r.minPrice)
        end
    end
    return index.prices[id] or {}
end
-- Keep the server key by reference. Only the player's Buy tab needs to resolve
-- the individual gear versions. Quick scans still read each page just once.
-- The lowest price of an item may
-- be a bid, or the price of the player's own lot (containsOwnerItem: the item has one listed).
function A.browseRows(results)
    local out, rejected = {}, nil
    for _, r in ipairs(type(results) == "table" and results or {}) do
        if
            type(r) == "table"
            and type(r.itemKey) == "table"
            and U.finite(r.itemKey.itemID)
            and r.itemKey.itemID > 0
            and U.finite(r.minPrice)
            and r.minPrice > 0
            and U.finite(r.totalQuantity)
            and r.totalQuantity > 0
        then
            out[#out + 1] = {
                id = r.itemKey.itemID,
                itemKey = r.itemKey,
                minPrice = r.minPrice,
                qty = r.totalQuantity,
                containsOwnerItem = r.containsOwnerItem,
            }
        else
            local key = type(r) == "table" and r.itemKey
            local id = type(key) == "table" and key.itemID
            rejected = rejected or { ids = {}, count = 0, empty = 0 }
            rejected.count = rejected.count + 1
            if U.finite(id) and id > 0 then
                rejected.ids[id] = true
                if r.totalQuantity == 0 or r.minPrice == 0 then
                    rejected.empty = rejected.empty + 1
                end
                if r.minPrice == 0 and U.finite(r.totalQuantity) and r.totalQuantity > 0 then
                    rejected.bidOnly = rejected.bidOnly or {}
                    table.insert(rejected.bidOnly, { id = id, itemKey = key, minPrice = 0, qty = r.totalQuantity })
                end
                if r.totalQuantity == 0 and r.minPrice == 0 then
                    rejected.unavailable = rejected.unavailable or {}
                    rejected.unavailable[#rejected.unavailable + 1] = key
                end
            else
                rejected.unknown = true
            end
        end
    end
    return out, rejected
end

-- A sample link or an exact version name can identify gear. A plain name
-- alone cannot identify a random ending. Keep such a row inspectable, with
-- no order key, until the player asks for the lots of this exact version.
function A.browseIdentity(row)
    local id, key = row.id, row.itemKey
    local kind = A.kindOf(id)
    if not kind then
        return
    end
    if key and U.finite(key.battlePetSpeciesID) and key.battlePetSpeciesID > 0 then
        -- Species is part of the auction identity. An item ID alone can represent
        -- several battle pets, so never merge those rows into i:<id>.
        return petKey(id, key.battlePetSpeciesID), nil
    end
    if kind ~= "gear" or not key then
        return A.keyFor(id), nil
    end
    local base = U.itemInfo(id)
    if not base or base == "" then
        A.requestItem(id)
        return
    end
    local level, suffix = key.itemLevel or 0, key.itemSuffix or 0
    local lower = U.keyName(base)
    local sample
    if AH.GetItemKeySampleLink then
        local ok, link = pcall(AH.GetItemKeySampleLink, key)
        if ok and not U.secret(link) and type(link) == "string" and tonumber(link:match("|Hitem:(%d+)")) == id then
            sample = link
        end
    end
    local title = U.linkName(sample)
    if
        A.isRetail
        and A.isRetail()
        and suffix == 0
        and U.finite(level)
        and level > 0
        and (not title or title == "" or U.keyName(title) == lower)
    then
        return levelKey(id, level, base), sample, base
    end
    if title and title ~= "" and U.keyName(title) ~= lower then
        return U.key(kind, id, title), sample, title
    end
    local known = F.db and type(F.db.itemKeys) == "table" and F.db.itemKeys[id]
    for _, v in ipairs(type(known) == "table" and type(known.list) == "table" and known.list or {}) do
        if v.l == level and v.s == suffix and type(v.e) == "string" and v.e ~= "" then
            return U.key(kind, id, v.e), nil, v.e == lower and base or v.e
        end
    end
    local ok, info = pcall(AH.GetItemKeyInfo, key)
    local full = ok and type(info) == "table" and info.itemName
    if not U.secret(full) and type(full) == "string" and full ~= "" and U.keyName(full) ~= lower then
        return U.key(kind, id, full), nil, full
    end
    local learned = suffix ~= 0 and U.endingName(id, suffix)
    if learned and learned ~= "" then
        return U.key(kind, id, learned), nil, learned
    end
    -- On a fresh login, zero can be the aggregate key of several endings.
    -- A real link or a learned plain ending distinguishes plain equipment.
    if
        suffix == 0
        and (title == base or endings[id] == false or U.endingName(id, 0) == lower)
        and not hasEndings(id, base)
    then
        return U.key(kind, id, base), title == base and sample or nil, base
    end
    return nil, nil, base
end

-- Every result row so far (A.browseRows).
function A.browseResults()
    local ok, results = pcall(AH.GetBrowseResults)
    if not ok or type(results) ~= "table" then
        return {}, true
    end
    local rows, rejected = A.browseRows(results)
    return rows, #rows ~= #results or #results == 0 and next(results) ~= nil, rejected
end

-- One browse answer event, read once: the rows it brought (A.browseRows), their item-key versions
-- learned. ADDED carries only the rows it added (its payload, addedBrowseResults); UPDATED is a
-- new list, read whole. Reading the whole list on every page, twice (keys, then the sniper),
-- copied up to 8,000 rows per page of a whole-house browse: the quick scan froze the game.
-- Returns the rows and true when they are the whole list (UPDATED, or no payload).
function A.browseAnswer(updated, added)
    local new, whole
    if not updated and type(added) == "table" then
        new = added
        learnedRows = learnedRows + #added
    else
        local ok, results = pcall(AH.GetBrowseResults)
        if not ok or type(results) ~= "table" then
            learnedRows = 0
            return nil
        end
        if updated or #results < learnedRows then
            learnedRows = 0
        end
        whole = learnedRows == 0
        if whole then
            new = results
        else
            new = {}
            for i = learnedRows + 1, #results do
                new[#new + 1] = results[i]
            end
        end
        learnedRows = #results
    end
    local rows, rejected = A.browseRows(new)
    if F.db then
        for _, r in ipairs(new) do
            local key = type(r) == "table" and r.itemKey
            if
                type(key) == "table"
                and (
                    not rejected
                    or U.finite(r.minPrice) and r.minPrice > 0 and U.finite(r.totalQuantity) and r.totalQuantity > 0
                    or r.minPrice == nil and r.totalQuantity == nil and not F.Deals.browsing()
                )
            then
                A.rememberKey(key)
            end
        end
    end
    return rows, whole, #rows ~= #new or #new == 0 and next(new) ~= nil, rejected
end

-- Auctions of an exact item search that take a bid: { auctionID, bid = next bid, qty }.
function A.bidRows(item, searchKey)
    local out = {}
    if item.kind == "commodity" then
        return out
    end
    local key = type(searchKey) == "table" and searchKey or plainKey(item.id)
    for i = 1, (AH.GetNumItemSearchResults(key) or 0) do
        local r = AH.GetItemSearchResultInfo(key, i)
        if
            r
            and U.finite(r.auctionID)
            and r.auctionID > 0
            and U.finite(r.minBid)
            and r.minBid > 0
            and not r.containsOwnerItem
            and not r.containsAccountItem
            and sameEnding(item, r.itemLink)
        then
            local current = U.finite(r.bidAmount) and r.bidAmount > 0 and r.bidAmount or nil
            local increment = U.finite(r.bidIncrement) and math.max(1, r.bidIncrement) or 1
            local nextBid = math.max(r.minBid, current and current + increment or 0)
            local buyout = U.finite(r.buyoutAmount) and r.buyoutAmount > 0 and r.buyoutAmount or nil
            local leading = r.bidder == true or (r.bidder and UnitGUID and r.bidder == UnitGUID("player"))
            if not leading and (not buyout or nextBid < buyout) then
                local owner, owners = itemSellers(r)
                out[#out + 1] = {
                    auctionID = r.auctionID,
                    bid = nextBid,
                    current = current or r.minBid,
                    available = U.finite(r.quantity) and r.quantity > 0 and r.quantity or 1,
                    buyout = buyout,
                    band = r.timeLeft,
                    link = r.itemLink,
                    qty = 1,
                    searchKey = key,
                    owners = owners,
                    owner = owner,
                }
            end
        end
    end
    return out
end

function A.listingAvailable(deal)
    local order = deal.browseOrder
    if not order or not order.auctionID then
        return true
    end
    local item = U.parseKey(deal.key)
    local ok, rows, complete = pcall(A.rows, item, order.searchKey)
    if ok and complete then
        for _, row in ipairs(rows) do
            if row.auctionID == order.auctionID then
                return row.unit == deal.cost and row.link == order.link and F.Sellers.status(row) ~= "blocked"
            end
        end
    end
    return false
end

function A.bid(auctionID, amount)
    F.Log.devTrace("ah.bid", "auction %s for %s", tostring(auctionID), tostring(amount))
    AH.PlaceBid(auctionID, amount)
end

-- The auctions the player has bid on (the game's own Bids list): asked for with A.queryBids, read
-- on BIDS_UPDATED. Each: { auctionID, id, link, minBid (the next bid the house takes), bid (the
-- highest bid now), buyout, band (time left: 0 under 30 min, 1 up to 2 h, 2 up to 12 h, 3 more),
-- leading (the highest bid is the player's) }. nil where the client has no such list.
function A.queryBids()
    if AH.QueryBids then
        return AH.QueryBids({}, {}) ~= false
    end
end
function A.bids()
    if not AH.GetNumBids or not AH.GetBidInfo then
        return nil
    end
    local me = UnitGUID and UnitGUID("player")
    local out = {}
    for i = 1, (AH.GetNumBids() or 0) do
        local b = AH.GetBidInfo(i)
        if b and b.auctionID then
            -- nil when the server does not name the highest bidder (Bids.onLive decides then);
            -- false when it names another player.
            local leading
            if b.bidder ~= nil and me ~= nil then
                leading = b.bidder == me
            end
            out[#out + 1] = {
                auctionID = b.auctionID,
                id = b.itemKey and b.itemKey.itemID,
                link = b.itemLink,
                minBid = b.minBid,
                bid = b.bidAmount,
                buyout = (b.buyoutAmount or 0) > 0 and b.buyoutAmount or nil,
                band = b.timeLeft,
                owner = b.owner,
                owners = type(b.owners) == "table" and b.owners or nil,
                leading = leading,
            }
        end
    end
    return out
end

-- Buying (each call comes from a click)
function A.quote(id, qty)
    F.Log.devTrace("ah.quote", "item %s x%s", tostring(id), tostring(qty))
    AH.StartCommoditiesPurchase(id, qty)
end
function A.confirm(id, qty)
    F.Log.devTrace("ah.confirm", "item %s x%s", tostring(id), tostring(qty))
    AH.ConfirmCommoditiesPurchase(id, qty)
end
function A.cancelQuote()
    F.Log.devTrace("ah.cancelQuote")
    if AH.CancelCommoditiesPurchase then
        AH.CancelCommoditiesPurchase()
    end
end
function A.buyItem(auctionID, price)
    F.Log.devTrace("ah.buy", "auction %s for %s", tostring(auctionID), tostring(price))
    AH.PlaceBid(auctionID, price)
end

-- Selling
-- The kind of a bag item when the auction house has not told it yet (A.kindOf asks for the item
-- key's info, which the game only has for items it has seen on the auction house): the game's own
-- Sell window asks the item location whether it is a commodity, and gear is a weapon or armour
-- (the item classes the auction house keys by level and ending). Bags and quivers are equipped
-- too, but are no gear: counted as gear, they changed key once the auction house answered.
local function kindOfBagItem(id, loc)
    if not AH.GetItemCommodityStatus or not Enum or not Enum.ItemCommodityStatus then
        return nil
    end
    ---@diagnostic disable-next-line: param-type-mismatch
    local ok, status = pcall(AH.GetItemCommodityStatus, loc)
    if not ok then
        return nil
    end
    if status == Enum.ItemCommodityStatus.Commodity then
        return "commodity"
    elseif status == Enum.ItemCommodityStatus.Item then
        local classID = C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
        return (classID == 2 or classID == 4) and "gear" or "item"
    end
end

-- Bags 0-4, and the reagent bag (herbs, ore, cloth) when the client has one.
local function bagList()
    return F.Compat.bagIndexes()
end

-- Free slots of the general bags (bags 0-4 of bag family 0) for a mail item or a merchant purchase.
-- A quiver, ammo pouch, soul bag or herb bag holds only its own kind of item: counted as room, the
-- game refused the take or the purchase with the other bags full. A client that tells no family
-- counts every bag.
function A.freeBagSlots()
    local get = C_Container and C_Container.GetContainerNumFreeSlots
    if not get then
        return 0
    end
    local free = 0
    for bag = 0, 4 do
        local n, family = get(bag)
        if U.finite(n) and n > 0 and (family == nil or family == 0) then
            free = free + n
        end
    end
    return free
end

-- /ff bags: why bag items are not on the Sell page. { { link, reason } }, reason one of "bound",
-- "not_sellable" (the auction house refuses it), "unknown_kind".
function A.bagReport()
    local out = {}
    if not C_Container or not ItemLocation then
        return out
    end
    for _, bag in ipairs(bagList()) do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
                ---@diagnostic disable-next-line: param-type-mismatch
                local valid = not AH.IsSellItemValid or AH.IsSellItemValid(loc, false)
                local reason
                if info.isBound then
                    reason = "bound"
                elseif not valid then
                    reason = "not_sellable"
                elseif not A.keyFor(info.itemID, info.hyperlink) and not kindOfBagItem(info.itemID, loc) then
                    reason = "unknown_kind"
                end
                if reason then
                    out[#out + 1] = { link = info.hyperlink or ("item " .. info.itemID), reason = reason }
                end
            end
        end
    end
    return out
end

-- Older saved refusals are booleans. New ones include the client and the
-- exact reason, so similarly named items never inherit the exclusion.
function A.exclusionEvidence(id, reason)
    local version, build
    if GetBuildInfo then
        version, build = GetBuildInfo()
    end
    return {
        id = id,
        reason = reason,
        version = version,
        build = build,
        at = F.Engine.clock(),
    }
end

-- Items a merchant took back. Selling is the only way to learn them: item data
-- gives a sell price for consumables such as poisons that can be made but not sold, so a merchant
-- deal on those looked as sure as any. Saved (db.refused): one sale is proof, and a reload must not
-- offer the item again. /ff refused clear forgets them.
function A.refusedItems()
    return F.db and F.db.refused or {}
end

-- Whether the client may know that a merchant will not buy the item: it was proved refused, its
-- tooltip has no sell price, or the bag entry carries the game's own "hasNoValue" flag. False:
-- nothing says so.
function A.refusedByMerchant(info)
    local id = info and (info.id or info.itemID)
    if (id and (A.NO_MERCHANT[id] or A.refusedItems()[id] or A.noSellLine(id))) or (info and info.hasNoValue) then
        return true
    end
    return false
end

-- Whether a merchant may take this bag item: the sell price says what the item is worth where it
-- can be sold (a poison's price is what one costs), not that a merchant buys it. So an item is left
-- out only on evidence: proved refused, or flagged by the game. Selling it teaches the first.
function A.accepts(item)
    return not A.refusedByMerchant(item)
end

-- A merchant was sent one and the slot still holds it: it does not buy the item. Its deals go and it
-- is not offered again. True the first time.
function A.noteRefused(id)
    local refused = A.refusedItems()
    if not id or refused[id] then
        return
    end
    refused[id] = A.exclusionEvidence(id, "merchant_refused")
    if F.Deals and F.Deals.refused then
        F.Deals.refused(id)
    end
    F.Engine.changed()
    return true
end

-- The bags are read once per frame: a page refresh asks for them several times (counts, queues,
-- rows). Each caller gets its own copies, since callers change the entries.
local bagFrame, bagCache
function A.invalidateBags()
    bagCache, bagFrame = nil, nil
end

function A.bagItems()
    local t = GetTime and GetTime()
    if not t or t ~= bagFrame or not bagCache then
        bagCache, bagFrame = A.readBags(), t
    end
    local out = {}
    for i, b in ipairs(bagCache) do
        local copy = {}
        for k, v in pairs(b) do
            copy[k] = v
        end
        out[i] = copy
    end
    return out
end

-- Merchant sales must not depend on the auction house's posting validation/cache.
function A.merchantItems()
    return A.readBags(true)
end

function A.readBags(merchant)
    local out = {}
    if not C_Container or not ItemLocation then
        return out
    end
    for _, bag in ipairs(bagList()) do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and (merchant or not info.isBound) then
                local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
                ---@diagnostic disable-next-line: param-type-mismatch
                local valid = merchant or not AH.IsSellItemValid or AH.IsSellItemValid(loc, false)
                local sellable = F.db and F.db.sellable
                if not merchant and valid and sellable then
                    sellable[info.itemID] = true
                elseif not valid and F.Scan.busy() then
                    -- During a full Forever scan the client temporarily reports every bag
                    -- item as invalid while its item data is being hydrated. Keep the row for
                    -- that explicit state only. A cached true from an earlier frame is never
                    -- enough to post a now-invalid item.
                    valid = true
                end
                local key, kind = A.keyFor(info.itemID, info.hyperlink)
                if valid and not key then
                    -- Bound items the auction house never sees (read Fated Fortune Cards) have no
                    -- item key info and no commodity status: a merchant is their only use, and an
                    -- unknown kind left them out of Sell all.
                    kind = A.vendorJunk(info.itemID) and "item" or kindOfBagItem(info.itemID, loc)
                    if kind then
                        guesses[info.itemID] = kind
                        key = A.keyFor(info.itemID, info.hyperlink)
                    end
                end
                if valid and key then
                    local guid = info.itemGUID
                    if not guid and C_Item and C_Item.GetItemGUID then
                        local ok, value = pcall(C_Item.GetItemGUID, loc)
                        if ok and type(value) == "string" and value ~= "" then
                            guid = value
                        end
                    end
                    out[#out + 1] = {
                        bag = bag,
                        slot = slot,
                        loc = loc,
                        id = info.itemID,
                        link = info.hyperlink,
                        guid = guid,
                        count = info.stackCount or 1,
                        -- Selling and posting merge matching commodity stacks into one row. Keep
                        -- the count of this source slot for the final identity check.
                        slotCount = info.stackCount or 1,
                        key = key,
                        kind = kind,
                        locked = info.isLocked,
                        bound = info.isBound,
                        -- The game's own flag: the item has no value (a merchant would not buy it).
                        hasNoValue = info.hasNoValue,
                    }
                end
            end
        end
    end
    return out
end
-- The posting API accepts matching items across bag stacks. A bag row's count describes only
-- its own slot; the client decides how many units its location can post together.
function A.postCount(item, items)
    local matching, total = 0, 0
    for _, b in ipairs(items or A.bagItems()) do
        if b.key == item.key and not b.bound and (item.kind ~= "gear" or b.link == item.link) then
            total = total + b.count
            if not b.locked then
                matching = matching + b.count
            end
        end
    end
    if item.locked or item.bound or matching == 0 then
        return 0, total
    end
    if not AH.GetAvailablePostCount then
        return item.kind == "commodity" and matching or math.min(item.count or 0, matching), total
    end
    local ok, available = pcall(AH.GetAvailablePostCount, item.loc)
    if not ok or not U.finite(available) or available <= 0 then
        return 0, total
    end
    return math.min(math.floor(available), matching), total
end

-- Re-read the source immediately before PostItem/ConfirmPostItem.  A row captured by the
-- Selling page is only a snapshot.  A bag move, split or another addon can put a different
-- item in that slot between the snapshot and the protected API call.  Never let a stale
-- ItemLocation select that replacement.
--
-- The comparison deliberately includes the full link and stack count.  The link carries the
-- random suffix/item level for gear on clients that expose it.  `keyFor` is checked as an
-- additional guard because a link can arrive with a late/empty name.  IsSellItemValid is called
-- again at this action boundary when the client provides it.
function A.postItemReady(item)
    if type(item) ~= "table" or not item.bag or not item.slot or not item.id or not item.key then
        return false, "values"
    end
    local info = C_Container and C_Container.GetContainerItemInfo(item.bag, item.slot)
    if not info or info.itemID ~= item.id then
        return false, "bag_changed"
    end
    local expectedCount = item.slotCount or item.count
    if expectedCount ~= nil and (info.stackCount or 1) ~= expectedCount then
        return false, "bag_changed"
    end
    if item.link ~= info.hyperlink then
        return false, "bag_changed"
    end
    if (info.isLocked == true) ~= (item.locked == true) or (info.isBound == true) ~= (item.bound == true) then
        return false, "bag_changed"
    end
    local loc = ItemLocation
        and ItemLocation.CreateFromBagAndSlot
        and ItemLocation:CreateFromBagAndSlot(item.bag, item.slot)
    if not loc then
        return false, "bag_changed"
    end
    local currentGuid = info.itemGUID
    if not currentGuid and C_Item and C_Item.GetItemGUID then
        local ok, value = pcall(C_Item.GetItemGUID, loc)
        if ok and type(value) == "string" and value ~= "" then
            currentGuid = value
        end
    end
    if item.guid and item.guid ~= currentGuid then
        return false, "bag_changed"
    end
    local current = A.keyFor(info.itemID, info.hyperlink)
    if not current or current ~= item.key then
        return false, "bag_changed"
    end
    if AH.IsSellItemValid then
        local ok, valid = pcall(AH.IsSellItemValid, loc, false)
        if not ok or not valid then
            return false, "post_refused"
        end
    end
    item.loc = loc
    return true
end

-- The game refuses some auction house calls from addons while one of its restrictions is on:
-- PostItem, PostCommodity, CancelAuction, PlaceBid and StartCommoditiesPurchase are marked
-- HasRestrictions, and the server answers "That action is currently restricted". Returns the
-- active restriction (Combat, Encounter, ChallengeMode, PvPMatch or Map), or nil. The second
-- result distinguishes a successful check from an unknown state in post diagnostics.
local RESTRICTIONS = { "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map" }
function A.restricted()
    local R = C_RestrictedActions
    local types = Enum and Enum.AddOnRestrictionType
    if not (R and R.IsAddOnRestrictionActive and types) then
        return nil
    end
    local checked = true
    for _, name in ipairs(RESTRICTIONS) do
        local t = types[name]
        if t ~= nil then
            local ok, active = pcall(R.IsAddOnRestrictionActive, t)
            if not ok or F.Compat.secret(active) then
                checked = false
            elseif active then
                return name, true
            elseif active == nil then
                checked = false
            end
        else
            checked = false
        end
    end
    return nil, checked
end

-- Returns true when the game asks for a confirmation (call again with confirm = true).
function A.post(item, qty, price, duration, confirm)
    F.Log.devTrace(
        "post.send",
        "%s %s x%s at %s, duration %s%s",
        tostring(item.kind),
        tostring(item.key),
        tostring(qty),
        tostring(price),
        tostring(duration),
        confirm and ", confirmed" or ""
    )
    local commodity = item.kind == "commodity"
    local method = commodity and "PostCommodity" or "PostItem"
    local fn = AH[confirm and "Confirm" .. method or method]
    if type(fn) ~= "function" then
        return nil, "post_unavailable"
    end
    if commodity then
        return fn(item.loc, duration, qty, price)
    end
    return fn(item.loc, duration, qty, nil, price)
end

-- Deposit of a stack of n units as the game charges it, for deal evaluation. Commodities ask the
-- game directly (twice per item, auction house and session); items need a bag location, so the
-- deposit per unit learned from the last post of the item is used. nil: the caller estimates from
-- the vendor price. A neutral house may charge other deposits: its values are kept apart.
local depositRates = {}
-- A read that failed is not kept for the session: the game may answer only at the auction house
-- or once the item's data has loaded. It is asked again when the auction house has opened since,
-- else after A.DEPOSIT_RETRY seconds.
A.DEPOSIT_RETRY = 60
-- Forgets the deposits asked for this session (tests, or a patch that changed them).
function A.resetDeposits()
    depositRates = {}
    F.Market.resetUnitDeposits()
end
-- The deposits per unit learned for an item, by duration: deposits[id][duration], and a neutral
-- house's in deposits[id].neutral[duration].
local function learnedDeposits(id, create)
    local all = F.db and F.db.deposits
    local t = type(all) == "table" and all[id]
    if create and type(t) ~= "table" then
        F.db.deposits = type(all) == "table" and all or {}
        t = {}
        F.db.deposits[id] = t
    end
    if type(t) == "table" and F.Engine.house == "Neutral" then
        if create and type(t.neutral) ~= "table" then
            t.neutral = {}
        end
        t = t.neutral
    end
    return type(t) == "table" and t or nil
end
function A.depositFn(id, kind, duration)
    if kind == "commodity" and AH.CalculateCommodityDeposit then
        -- Realm and faction stay the same for a session: the house tells the scope apart.
        local cacheKey = tostring(F.Engine.house) .. ":" .. id .. ":" .. duration
        local rate = depositRates[cacheKey]
        local now, open = F.Engine.clock(), A.isOpen()
        if rate == nil or rate.failed and (open and not rate.open or now - rate.failed >= A.DEPOSIT_RETRY) then
            local ok1, one = pcall(AH.CalculateCommodityDeposit, id, duration, 1)
            local ok20, twenty = pcall(AH.CalculateCommodityDeposit, id, duration, 20)
            if ok1 and ok20 and U.finite(one) and U.finite(twenty) and one > 0 then
                rate = { one = one, unit = twenty / 20 }
            else
                rate = { failed = now, open = open }
            end
            depositRates[cacheKey] = rate
        end
        if not rate.failed then
            return function(qty)
                return math.max(rate.one, math.floor(rate.unit * qty + 0.5))
            end
        end
        return nil
    end
    local learned = learnedDeposits(id)
    local unit = learned and learned[duration]
    if U.finite(unit) and unit > 0 then
        return function(qty)
            return unit * qty
        end
    end
    return nil
end

-- Remembers the deposit per unit of an item about to be posted (the game knows it for a bag item).
function A.learnDeposit(item, duration)
    if not F.db or item.kind == "commodity" or not AH.CalculateItemDeposit or not item.loc then
        return
    end
    local ok, unit = pcall(AH.CalculateItemDeposit, item.loc, duration, 1)
    if ok and U.finite(unit) and unit > 0 then
        learnedDeposits(item.id, true)[duration] = unit
    end
end

-- Seconds left on the current commodity quote, or nil when the game does not tell.
function A.quoteRemaining()
    if AH.GetQuoteDurationRemaining then
        local ok, s = pcall(AH.GetQuoteDurationRemaining)
        if ok and U.finite(s) then
            return s
        end
    end
end

-- Own auctions
function A.queryOwned()
    if AH.QueryOwnedAuctions then
        return AH.QueryOwnedAuctions({}) ~= false
    end
end
function A.cancel(auctionID)
    F.Log.devTrace("ah.cancel", "auction %s", tostring(auctionID))
    return AH.CancelAuction(auctionID)
end
function A.cancelCost(auctionID)
    if AH.GetCancelCost then
        local ok, cost = pcall(AH.GetCancelCost, auctionID)
        if ok then
            return cost
        end
    end
end
function A.owned()
    local count = AH.GetNumOwnedAuctions and AH.GetNumOwnedAuctions()
    local out, complete = {}, type(count) == "number"
    for i = 1, count or 0 do
        local a = AH.GetOwnedAuctionInfo(i)
        if a and a.itemKey and a.auctionID then
            A.rememberKey(a.itemKey, a.itemLink, true)
            -- A listed auction reports the price of one unit; a sold one reports the whole sale
            -- (as Auctionator reads it). Kept apart: price is always one unit, total the lot.
            local qty = a.quantity or 1
            local sold = a.status == 1
            local buyout = a.buyoutAmount or a.bidAmount
            local total = buyout and (sold and buyout or buyout * qty)
            out[#out + 1] = {
                auctionID = a.auctionID,
                id = a.itemKey.itemID,
                itemKey = U.copy(a.itemKey),
                link = a.itemLink,
                qty = qty,
                price = buyout and (sold and math.floor(buyout / math.max(qty, 1) + 0.5) or buyout),
                total = total,
                bid = a.bidAmount or a.minBid,
                hasBuyout = (a.buyoutAmount or 0) > 0,
                sold = sold,
                timeLeft = a.timeLeftSeconds,
            }
        else
            complete = false
        end
    end
    return out, complete
end
