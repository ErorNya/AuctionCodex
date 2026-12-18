-- Capability adapters: what this client offers (C.caps) and the calls that differ between clients,
-- in one place. The documented C_* function is asked first; a bare deprecated global only when its
-- namespace is missing (the client installs those only while `loadDeprecationFallbacks` is on).
-- WoW Forever (Interface 16001) is the verified target; Retail (12.x) is supported by the same
-- checks: what differs is asked of the API (C.caps), never of a version number. Compat never calls C_AuctionHouse:
-- it only reports whether its functions exist; AH.lua is the only file that calls them.
local F = ForeverFlip
local U = F.Util
local C = {}
F.Compat = C

-- The server allows one full scan per 15 minutes and 20 seconds on WoW Forever (see Scan.lua).
C.REPLICATE_COOLDOWN = 920

-- The bare deprecated globals are used only when their namespace is missing: a client with the
-- namespace answers from it or not at all (CLAUDE.md, documented C_* APIs).
local function documented(namespace, name, bare)
    if type(namespace) == "table" then
        return namespace[name] or bare
    end
    return bare
end
C.documented = documented

local function has(ns, ...)
    if type(ns) ~= "table" then
        return false
    end
    for i = 1, select("#", ...) do
        if ns[select(i, ...)] == nil then
            return false
        end
    end
    return true
end

-- Each capability is read when asked, so a client (or a test) that changes a namespace later is
-- answered as it is now.
local CHECKS = {
    -- The whole auction house in one list (C_AuctionHouse.ReplicateItems and its readers).
    fullScan = function()
        return has(C_AuctionHouse, "ReplicateItems", "GetNumReplicateItems", "GetReplicateItemInfo")
    end,
    -- Commodity searches and purchases (quote and confirm).
    commodities = function()
        return has(C_AuctionHouse, "SendSearchQuery", "GetCommoditySearchResultInfo", "StartCommoditiesPurchase")
    end,
    -- Seconds between full scans the server allows; nil without a full scan.
    replicateCooldown = function()
        return has(C_AuctionHouse, "ReplicateItems") and C.REPLICATE_COOLDOWN or nil
    end,
    spellBook = function()
        return has(C_SpellBook, "IsSpellKnown")
    end,
    item = function()
        return type(C_Item) == "table"
    end,
    container = function()
        return has(C_Container, "GetContainerNumSlots", "GetContainerItemInfo")
    end,
    tradeSkill = function()
        return has(C_TradeSkillUI, "GetAllRecipeIDs", "GetRecipeSchematic")
    end,
    merchantFrame = function()
        return has(C_MerchantFrame, "GetItemInfo")
    end,
    addonMessages = function()
        return has(C_ChatInfo, "SendAddonMessage")
    end,
    -- The WoW Forever client: its experience presets (Classic / Enhanced) exist on no other client.
    forever = function()
        return (Enum and Enum.ForeverExperiencePreset ~= nil) or has(C_GameRules, "GetForeverExperiencePreset")
    end,
    -- Alliance, Horde and the neutral goblin houses each keep their own auctions (WoW Forever).
    -- Without it (Retail) one auction house serves both factions of the realm: the server's house.
    factionHouses = function()
        return C.caps.forever
    end,
    -- Secret values (Retail 12): some answers, a tooltip's item in combat among them, cannot be read.
    secrets = function()
        return type(issecretvalue) == "function"
    end,
}
C.caps = setmetatable({}, {
    __index = function(_, name)
        local check = CHECKS[name]
        if check then
            return check()
        end
    end,
})

-- Whether `v` is a secret value the addon may not read (only clients with secret values have any).
function C.secret(v)
    if type(issecretvalue) ~= "function" then
        return false
    end
    local ok, s = pcall(issecretvalue, v)
    return not ok or s == true
end

-- A diagnostic reading only. A missing or unreadable flag is unknown.
function C.combatLockdown()
    if type(InCombatLockdown) == "function" then
        local ok, active = pcall(InCombatLockdown)
        if ok and not C.secret(active) and type(active) == "boolean" then
            return active
        end
    end
end

-- Auctionator
local function auctionatorLoaded()
    if type(Auctionator) ~= "table" then
        return false
    end
    local loaded = documented(C_AddOns, "IsAddOnLoaded", IsAddOnLoaded)
    if not loaded then
        return true
    end
    local ok, ready = pcall(loaded, "Auctionator")
    return ok and ready
end

-- Auctionator 359 unpacks only the active realm into Database.db. Avoid other
-- realms, disabled databases and the neutral house, which has no distinct key.
local function auctionatorPrices(item, side, hardcore)
    local a = Auctionator
    if not a.Constants.IsForever or (side ~= "Alliance" and side ~= "Horde") then
        return
    end
    if
        a.Config
        and a.Config.Options
        and a.Config.Options.NO_PRICE_DATABASE
        and a.Config.Get(a.Config.Options.NO_PRICE_DATABASE)
    then
        return
    end
    local realm = a.Variables.GetConnectedRealmRoot()
    local root = realm:match("^(.+) " .. side .. "$")
    if not root or root == "?" or (root == "HC") ~= hardcore then
        return
    end
    if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then
        -- Auctionator 359 names regional houses by ruleset, without the region.
        -- Do not let an active table for another ruleset cross into this house.
        local rules, active = Enum.GameRule, C_GameRules.IsGameRuleActive
        local pvp, rp = active(rules.PvPRuleset), active(rules.RPRuleset)
        if type(pvp) ~= "boolean" or type(rp) ~= "boolean" or active(rules.HardcoreRuleset) ~= hardcore then
            return
        end
        local expected = pvp and rp and "RPPvP" or pvp and "PvP" or rp and "RP" or hardcore and "HC" or "PvE"
        if root ~= expected or F.Engine.realmName() == "?" then
            return
        end
    elseif not C.connectedRealms()[C.realmKey(root)] then
        return
    end
    local db = AUCTIONATOR_PRICE_DATABASE[realm]
    if type(db) ~= "table" or db.version ~= 2 or db.serialized or a.Database.db ~= db then
        return
    end
    local key = tostring(item.id)
    if item.kind == "gear" then
        -- Our numbers are itemSuffix IDs. Auctionator uses its own indexes.
        -- The base ID pools all endings and is unsafe even for plain gear.
        if not item.suffix or item.suffix == 0 then
            return
        end
        local label
        for bonus, index in pairs(a.Utilities.SuffixBonusIDs) do
            if F.Static.suffixOf[bonus] == item.suffix then
                if label and label ~= index then
                    return
                end
                label = index
            end
        end
        if not label then
            return
        end
        key = "gr:" .. key .. ":" .. label
    end
    return db[key], a.Constants.SCAN_DAY_0
end

function C.auctionatorPrices(item, side, hardcore)
    if item and auctionatorLoaded() then
        local ok, entry, epoch = pcall(auctionatorPrices, item, side, hardcore)
        if ok and type(entry) == "table" and U.finite(epoch) then
            return entry, epoch
        end
    end
end

local function shoppingAPI()
    local api = auctionatorLoaded() and type(Auctionator.API) == "table" and Auctionator.API.v1
    if
        type(api) == "table"
        and type(api.GetShoppingListItems) == "function"
        and type(api.ConvertFromSearchString) == "function"
    then
        return api
    end
end

function C.auctionatorLists()
    local names = {}
    if shoppingAPI() and type(AUCTIONATOR_SHOPPING_LISTS) == "table" then
        for _, list in ipairs(AUCTIONATOR_SHOPPING_LISTS) do
            if type(list) == "table" and type(list.name) == "string" and not list.isTemporary then
                names[#names + 1] = list.name
            end
        end
    end
    return names
end

function C.auctionatorList(name)
    local api = shoppingAPI()
    if api then
        local ok, items = pcall(api.GetShoppingListItems, "ForeverFlip", name)
        if ok and type(items) == "table" then
            return items
        end
    end
end

function C.auctionatorTerm(query)
    local api = shoppingAPI()
    if api then
        local ok, term = pcall(api.ConvertFromSearchString, "ForeverFlip", query)
        if ok and type(term) == "table" then
            return term
        end
    end
end

-- Realms
-- A realm name as the game compares them: no spaces or hyphens, case ignored ("Argent Dawn" and
-- "ArgentDawn" are one realm).
function C.realmKey(name)
    if type(name) ~= "string" then
        return nil
    end
    return (name:gsub("[%s%-']", ""):lower())
end

-- The realms connected to the player's: they share one auction house. Keys as C.realmKey, the
-- player's own realm included; just the own realm without the connected-realm list.
function C.connectedRealms()
    local set = {}
    local own = C.realmKey(GetRealmName and GetRealmName())
    if own then
        set[own] = true
    end
    if type(GetAutoCompleteRealms) == "function" then
        local ok, list = pcall(GetAutoCompleteRealms)
        if ok and type(list) == "table" then
            for _, name in ipairs(list) do
                local key = C.realmKey(name)
                if key then
                    set[key] = true
                end
            end
        end
    end
    return set
end

-- Spells
-- Whether the character knows spell `id`: true, false, or nil when no answer (Crafting: a recipe's
-- ID is its spell's). No answer reads as "not known" to the callers.
function C.spellKnown(id)
    local S = C_SpellBook
    local known = S and S.IsSpellKnown
    if not known and not S then
        known = IsSpellKnown -- the deprecated fallback, only without the namespace
    end
    if not known then
        return nil
    end
    local ok, learned = pcall(known, id)
    if ok and type(learned) == "boolean" then
        return learned
    end
    return nil
end

-- Whether the player's own spell book holds spell `id` (Disenchant): true or false.
function C.playerSpell(id)
    -- C_SpellBook first: the bare IsPlayerSpell/IsSpellKnown are the deprecated fallbacks the client
    -- installs only while `loadDeprecationFallbacks` is on, and they mean the same thing.
    local known = C_SpellBook and C_SpellBook.IsSpellKnown
    if known then
        local ok, learned = pcall(known, id, Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player)
        return ok and learned or false
    end
    if IsPlayerSpell then
        local ok, learned = pcall(IsPlayerSpell, id)
        if ok and learned then
            return true
        end
    end
    if IsSpellKnown then
        local ok, learned = pcall(IsSpellKnown, id)
        return ok and learned or false
    end
    return false
end

-- Item links
-- The game's Shift-click calls ChatFrameUtil.InsertLink; ChatEdit_InsertLink is a deprecated alias
-- of it on WoW Forever and Retail, so a hook on the alias never hears of a click.
function C.insertLink(link)
    local util = ChatFrameUtil
    if util and util.InsertLink then
        return util.InsertLink(link)
    end
    return ChatEdit_InsertLink and ChatEdit_InsertLink(link) or false
end

-- Whether a chat line is being typed: a Shift-click then belongs to it.
function C.typingChat()
    local util = ChatFrameUtil
    local active = util and util.GetActiveWindow or ChatEdit_GetActiveWindow
    return active ~= nil and active() ~= nil
end

function C.onInsertLink(fn)
    if not hooksecurefunc then
        return
    end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil, "InsertLink", fn)
    elseif ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", fn)
    end
end

-- Items
-- A spell's icon, or nil.
function C.spellTexture(spell)
    local get = documented(C_Spell, "GetSpellTexture", GetSpellTexture)
    if get then
        return get(spell)
    end
end

-- A spell's name in the client's language, or nil.
function C.spellName(spell)
    if C_Spell then
        return C_Spell.GetSpellName and C_Spell.GetSpellName(spell) or nil
    end
    return GetSpellInfo and GetSpellInfo(spell) or nil
end

-- The names of the other add-ons that are loaded, for the bug report.
function C.loadedAddons()
    local count = documented(C_AddOns, "GetNumAddOns", GetNumAddOns)
    local info = documented(C_AddOns, "GetAddOnInfo", GetAddOnInfo)
    local loaded = documented(C_AddOns, "IsAddOnLoaded", IsAddOnLoaded)
    local out = {}
    if not (count and info and loaded) then
        return out
    end
    for i = 1, count() do
        local name = info(i)
        if name and name ~= "ForeverFlip" and not name:find("^Blizzard_") and loaded(i) then
            out[#out + 1] = name
        end
    end
    return out
end

-- GetItemInfo moved to C_Item on the WoW Forever client; the global may be missing. The last three
-- (subclass, bind type, expansion) are Retail's: the expansion decides what an item disenchants into.
-- On WoW Forever a recipe's or manual's tooltip hands out the link of the item it makes, through
-- GetItem and at times the data's hyperlink, while the tooltip data's id is the recipe the player
-- points at; without this check the recipe showed the crafted item's prices (issue #15).
function C.tooltipLink(tooltip, data)
    local _, link = tooltip:GetItem()
    local secret = C.secret
    if secret(link) then
        return nil
    end
    local want = type(data) == "table" and data.id or nil
    if secret(want) or type(want) ~= "number" then
        return type(link) == "string" and link or nil
    end
    if type(link) == "string" and tonumber(link:match("item:(%d+)")) == want then
        return link
    end
    local hyperlink = data.hyperlink
    if not secret(hyperlink) and type(hyperlink) == "string" and tonumber(hyperlink:match("item:(%d+)")) == want then
        return hyperlink
    end
    local _, known = C.itemInfo(want)
    return type(known) == "string" and known or "item:" .. want
end

function C.itemInfo(id)
    local get = documented(C_Item, "GetItemInfo", GetItemInfo)
    if not get then
        return nil
    end
    local ok, name, link, quality, level, minLevel, itemType, subType, stack, equip, texture, sellPrice, classID, subclassID, bind, expansion =
        pcall(get, id)
    if not ok then
        return nil
    end
    return name,
        link,
        quality,
        level,
        minLevel,
        itemType,
        subType,
        stack,
        equip,
        texture,
        sellPrice,
        classID,
        subclassID,
        bind,
        expansion
end

-- True for a cosmetic item (an appearance for the collection, item level 1): it looks like a weapon
-- or armor piece but cannot be disenchanted. False when unknown or the client has no such check.
function C.cosmetic(id)
    local check = C_Item and C_Item.IsCosmeticItem
    if not check or not id then
        return false
    end
    local ok, yes = pcall(check, id)
    return ok and yes == true
end

-- Units of an item the player has: in the bags, and with `bank` the bank too (as last seen); 0
-- when unknown.
function C.itemCount(id, bank)
    -- The documented form takes the item as ItemInfo (an ID is accepted); the bare GetItemCount is
    -- its deprecated fallback, kept for a client that does not have C_Item.
    local count = documented(C_Item, "GetItemCount", GetItemCount)
    if not count then
        return 0
    end
    local ok, n = pcall(count, id, bank)
    return ok and U.finite(n) and n or 0
end

function C.itemIcon(id)
    if C_Item and C_Item.GetItemIconByID then
        return C_Item.GetItemIconByID(id)
    end
    return 134400
end

local ACCOUNT_BINDS = { [7] = true, [8] = true, [9] = true } -- heirloom and warband binds

-- Gear bound to the account (heirlooms, warband pieces) goes to an alt instead of a merchant. A
-- "warband until equipped" piece stops being one once worn, so with its bag slot (loc) the piece
-- itself is asked; the item type answers only without one.
function C.accountBound(id, loc)
    if C_Item.IsItemBindToAccount and C_Item.IsItemBindToAccount(id) then
        return true
    end
    local bind = select(14, U.itemInfo(id))
    if loc and C_Item.IsBoundToAccountUntilEquip then
        local ok, untilEquip = pcall(C_Item.IsBoundToAccountUntilEquip, loc)
        if ok then
            return untilEquip == true or (bind ~= 9 and ACCOUNT_BINDS[bind] == true)
        end
    end
    if C_Item.IsItemBindToAccountUntilEquip and C_Item.IsItemBindToAccountUntilEquip(id) then
        return true
    end
    return ACCOUNT_BINDS[bind] == true
end

function C.itemStats(link)
    local read = C_Item and C_Item.GetItemStats
    if read then
        local ok, stats = pcall(read, link)
        if ok and type(stats) == "table" then
            return stats
        end
    end
end

-- A failed instant lookup leaves the category unknown. Browse can try the full item data later.
function C.itemClass(id)
    local read = C_Item and C_Item.GetItemInfoInstant
    if read then
        local ok, _, _, _, equip, _, class, sub = pcall(read, id)
        if ok then
            return class, sub, equip, true
        end
    end
end

function C.inventoryType(id)
    local read = C_Item and C_Item.GetItemInventoryTypeByID
    if read then
        local ok, slot = pcall(read, id)
        if ok and U.finite(slot) then
            return slot
        end
    end
end

function C.itemExists(id)
    local exists = C_Item and C_Item.DoesItemExistByID
    if exists then
        local ok, yes = pcall(exists, id)
        return ok and yes
    end
end

-- nil means the client cannot answer. Only a definite cache miss should delay a scan row.
function C.itemCached(id)
    local cached = C_Item and C_Item.IsItemDataCachedByID
    if cached then
        local ok, yes = pcall(cached, id)
        if ok then
            return not not yes
        end
    end
end

function C.requestItem(id)
    if C_Item and C_Item.RequestLoadItemDataByID then
        -- If the game refuses the request, the item stays unnamed until the next scan.
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
end

-- Bags
-- Slots of bag `bag` (0 without the container API) and the item in a slot (ContainerItemInfo or nil).
function C.bagSlots(bag)
    if not C_Container then
        return 0
    end
    return C_Container.GetContainerNumSlots(bag) or 0
end

function C.bagItem(bag, slot)
    return C_Container and C_Container.GetContainerItemInfo(bag, slot)
end

function C.currentGuid(bag, slot, info, location)
    if not location and ItemLocation and ItemLocation.CreateFromBagAndSlot then
        local ok, value = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
        if ok then
            location = value
        end
    end
    if C_Item and C_Item.GetItemGUID and location then
        local ok, value = pcall(C_Item.GetItemGUID, location)
        if ok and type(value) == "string" and value ~= "" then
            return value
        end
    end
    if info and type(info.itemGUID) == "string" and info.itemGUID ~= "" then
        return info.itemGUID
    end
end

-- Free slots of the general bags (bags 0-4 of bag family 0) for a mail item or a merchant purchase.
-- A quiver, ammo pouch, soul bag or herb bag holds only its own kind of item: counted as room, the
-- game refused the take or the purchase with the other bags full. A client that tells no family
-- counts every bag.
function C.freeBagSlots()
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

-- The bags a character carries: the backpack, bags 1-4 and the reagent bag where the client has one
-- (Enum.BagIndex.ReagentBag, 5 on WoW Forever).
function C.bagIndexes()
    local list = { 0, 1, 2, 3, 4 }
    local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    if reagent and reagent > 4 then
        list[#list + 1] = reagent
    end
    return list
end

-- The bank's containers, readable while it is open. WoW Forever and Retail number them by
-- Enum.BagIndex: the bank's own slots are Characterbanktab (-2), its bags CharacterBankTab_1-9
-- (6-14); -1 is the keyring there and 5 the reagent bag. An older client without that enum keeps
-- the classic layout: BANK_CONTAINER (-1) and the bags after the carried ones. The warband bank
-- (Accountbanktab) is left out: it is not one character's.
function C.bankIndexes()
    local index = Enum and Enum.BagIndex
    if index and index.CharacterBankTab_1 then
        local list = {}
        if index.Characterbanktab then
            list[1] = index.Characterbanktab
        end
        for b = index.CharacterBankTab_1, index.CharacterBankTab_9 or index.CharacterBankTab_1 + 8 do
            list[#list + 1] = b
        end
        return list
    end
    local list = { BANK_CONTAINER or -1 }
    local first = (NUM_BAG_SLOTS or 4) + 1
    for b = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do
        list[#list + 1] = b
    end
    return list
end

-- Uses the item in a slot: sells it while a merchant is open.
function C.useBagItem(bag, slot)
    F.Log.devTrace("bag.use", "bag %s slot %s", tostring(bag), tostring(slot))
    C_Container.UseContainerItem(bag, slot)
end

-- fn(bag, slot) after every use of a bag item, the player's right-click too. A post-hook: the call
-- itself is the game's own.
function C.onUseBagItem(fn)
    if not hooksecurefunc or not C_Container or not C_Container.UseContainerItem then
        return false
    end
    hooksecurefunc(C_Container, "UseContainerItem", fn)
    return true
end

-- Whether the game's own tooltip of the item has a sell price: true, false, or nil when the client
-- cannot say. Asked only of a loaded item: an unloaded one's tooltip has no price either.
function C.tooltipSellLine(id)
    if not C_TooltipInfo or not C_TooltipInfo.GetItemByID then
        return nil
    end
    local ok, found = pcall(function()
        local data = C_TooltipInfo.GetItemByID(id)
        if not data or not data.lines or #data.lines == 0 then
            return nil
        end
        for _, line in ipairs(data.lines) do
            if type(line.price) == "number" then
                return true
            end
        end
        return false
    end)
    if ok then
        return found
    end
end

-- Calendar
-- The game's calendar loads its events after OpenCalendar; nothing without C_Calendar.
function C.openCalendar()
    if C_Calendar and C_Calendar.OpenCalendar then
        -- Only asks the game to load its calendar: a failure leaves the holiday check without it, nothing more.
        pcall(C_Calendar.OpenCalendar)
    end
end

-- Holidays of the next `days` days: { { title, day = days from today } }, each title once. Month
-- offsets count from the month the calendar shows (GetMonthInfo(0)), which is not changed here.
function C.holidays(days)
    local cal = C_Calendar
    if not cal or not cal.GetNumDayEvents or not cal.GetDayEvent or not cal.GetMonthInfo or not date then
        return {}
    end
    local ok, shown = pcall(cal.GetMonthInfo, 0)
    if not ok or type(shown) ~= "table" or not shown.month or not shown.year then
        return {}
    end
    local out, seen = {}, {}
    local now = time and time() or 0
    for i = 0, (days or 14) do
        local t = date("*t", now + i * 86400)
        local offset = (t.year - shown.year) * 12 + (t.month - shown.month)
        local okCount, n = pcall(cal.GetNumDayEvents, offset, t.day)
        for e = 1, (okCount and n or 0) do
            local okEvent, ev = pcall(cal.GetDayEvent, offset, t.day, e)
            local title = okEvent and type(ev) == "table" and ev.title
            if C.secret(title) or (title ~= nil and type(title) ~= "string") then
                title = nil
            end
            if title and ev.calendarType == "HOLIDAY" and not seen[title] then
                seen[title] = true
                out[#out + 1] = { title = title, day = i }
            end
        end
    end
    return out
end

-- Merchants
-- Forever Flip's own merchant window reads the merchant through these. The goods and buyback
-- calls have no C_ form on this client (C_MerchantFrame has only item info, junk and buyback ids),
-- so the plain functions are used.

-- One of the merchant's goods for our window: name, icon, price and stack, or nil.
function C.merchantGoods(i)
    local info
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, value = pcall(C_MerchantFrame.GetItemInfo, i)
        info = ok and value or nil
    end
    if type(info) ~= "table" then
        local name, price, stack, available, purchasable, extended = C.merchantItem(i)
        if not name then
            return nil
        end
        info = {
            name = name,
            price = price,
            stackCount = stack,
            numAvailable = available,
            isPurchasable = purchasable,
            hasExtendedCost = extended,
        }
    end
    return {
        name = info.name,
        texture = info.texture,
        price = info.price or 0,
        stack = info.stackCount or 1,
        available = info.numAvailable or -1,
        purchasable = info.isPurchasable ~= false,
        usable = info.isUsable ~= false,
        extended = info.hasExtendedCost and true or false,
        link = GetMerchantItemLink and GetMerchantItemLink(i) or nil,
    }
end

function C.merchantCount()
    return GetMerchantNumItems and GetMerchantNumItems() or 0
end

-- Buys `qty` of the merchant's item `i`: a direct click of the player's only.
function C.merchantBuy(i, qty)
    if BuyMerchantItem then
        BuyMerchantItem(i, qty)
        return true
    end
    return false
end

function C.buybackCount()
    return GetNumBuybackItems and GetNumBuybackItems() or 0
end

-- One item the player sold here and can buy back: name, icon, price, count and link.
function C.buybackGoods(i)
    if not GetBuybackItemInfo then
        return nil
    end
    local name, texture, price, quantity = GetBuybackItemInfo(i)
    if not name then
        return nil
    end
    return {
        name = name,
        texture = texture,
        price = price or 0,
        stack = quantity or 1,
        link = GetBuybackItemLink and GetBuybackItemLink(i) or nil,
    }
end

function C.buyback(i)
    if BuybackItem then
        BuybackItem(i)
        return true
    end
    return false
end

-- The cost to repair all gear here, or nil where this merchant does not repair.
function C.repairCost()
    if not (CanMerchantRepair and CanMerchantRepair()) or not GetRepairAllCost then
        return nil
    end
    local cost, needed = GetRepairAllCost()
    return needed and cost or 0
end

function C.repairAll()
    if RepairAllItems then
        RepairAllItems(false)
        return true
    end
    return false
end

-- Ends the talk with the merchant, as its own window's close button does.
function C.closeMerchant()
    if CloseMerchant then
        CloseMerchant()
    end
end

-- Merchant item info: C_MerchantFrame on modern clients (the global may be missing, as GetItemInfo
-- is on WoW Forever), the old global otherwise.
function C.merchantItem(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, info = pcall(C_MerchantFrame.GetItemInfo, i)
        if not ok or type(info) ~= "table" then
            return nil
        end
        return info.name, info.price, info.stackCount, info.numAvailable, info.isPurchasable, info.hasExtendedCost
    end
    ---@diagnostic disable-next-line: deprecated
    if GetMerchantItemInfo then
        ---@diagnostic disable-next-line: deprecated
        local ok, name, _, price, quantity, available, purchasable, _, extended = pcall(GetMerchantItemInfo, i)
        if ok then
            return name, price, quantity, available, purchasable, extended
        end
    end
end
