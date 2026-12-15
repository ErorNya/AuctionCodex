AuctionCodex = AuctionCodex or {}
local F = AuctionCodex
F.version = "3.6.0-beta.1"

-- The ways stock is bought and sold, in the one order every page lists them (Deals, Journal and
-- profit, the Selling note). `id` is the saved name (positions, lots, the log: old names kept, so
-- "flip" is Resale and "median" is Market reset), `label` the page's name, `note` the word on
-- Selling -> My items, `page` the Deals page that buys it (nil: made by the player's own work).
-- In the model's order (Deals' tabs, the Journal's chips, Profit by strategy): Resale, Market reset,
-- Bids, To vendor, Between houses, Disenchant, Crafting, Levelling.
F.STRATEGIES = {
    { id = "flip", label = "Resale", note = "resale", page = "deals:flip" },
    { id = "median", label = "Market reset", note = "market reset", page = "deals:median" },
    { id = "bid", label = "Bids", note = "bid", page = "bids" },
    { id = "vendor", label = "To vendor", note = "vendor deal", page = "deals:vendor" },
    { id = "transfer", label = "Between houses", note = "between houses", page = "transfer" },
    { id = "disenchant", label = "Disenchant", note = "disenchant", page = "deals:disenchant" },
    { id = "craft", label = "Crafting", note = "crafting", page = "crafting" },
    { id = "level", label = "Levelling", note = "levelling", page = "levelling" },
}
F.STRATEGY = {}
for i, st in ipairs(F.STRATEGIES) do
    st.order = i
    F.STRATEGY[st.id] = st
end
local U = {}
F.Util = U

-- What the player sees as the add-on's name. The folder, the saved variables and the commands keep
-- the old Auction Codex, so nothing saved is lost.
U.name = "Auction Codex"

-- The fixed judgements of the addon, in one place. They are not settings (the player never sees
-- them), but each is a choice about money that could be one: change them here, never in a module.
--   routeGain, routeSure, routeFair: when held stock goes to a vendor instead of the auction house
--     (Market.routeVerdict);
--   keepDays: how long stock bought for the auction house keeps that way (Trade.boughtWay);
--   planReturn: the least return a crafting plan buys materials for (Crafting.plan);
--   gapShare: Analytics counts a lot as cheap under this share of the market price;
--   trendMove: Analytics counts a price as rising or falling past this change.
U.TUNING = {
    routeGain = 0.1,
    routeSure = 0.5,
    routeFair = 0.5,
    keepDays = 14,
    planReturn = 0.05,
    gapShare = 0.95,
    trendMove = 0.05,
}

-- True when the client hides the value from addons (a "secret" value: chat text on newer clients).
-- Such a value cannot be read, compared or indexed without an error.
function U.secret(v)
    return issecretvalue ~= nil and issecretvalue(v) == true
end

-- "3.1.0" or "3.1.0-beta.2" as {major, minor, patch, stage, n}: alpha < beta < rc < the release.
-- nil when the text is not a version.
local STAGES = { alpha = 0, beta = 1, rc = 2, [""] = 3 }
function U.parseVersion(text)
    local a, b, c, rest = tostring(text or ""):match("^v?(%d+)%.(%d+)%.(%d+)(.*)$")
    if not a then
        return nil
    end
    local stage, n = "", 0
    if rest ~= "" then
        local s, num = rest:match("^%-(%a+)%.?(%d+)$")
        if not s or not STAGES[s] then
            return nil
        end
        stage, n = s, tonumber(num)
    end
    return { tonumber(a), tonumber(b), tonumber(c), STAGES[stage], n }
end

-- The version as players see it, from 3.4 on: 3.4.0 is "0x34", up to "0x99". A beta ends in "b":
-- 3.5.0-beta.1 is "0x35b", the next one "0x35b2". The numbers stay underneath: updaters compare them.
function U.brand(version)
    local major, minor, patch, rest = tostring(version):match("^(%d)%.(%d)%.(%d+)(.*)$")
    if not major or major * 10 + minor < 34 then
        return tostring(version)
    end
    local beta = rest:match("^%-beta%.(%d+)$")
    if beta then
        rest = beta == "1" and "b" or "b" .. beta
    end
    return "0x" .. major .. minor .. (patch ~= "0" and "." .. patch or "") .. rest
end

-- True when version `a` is newer than version `b` (false when either is not a version).
function U.versionNewer(a, b)
    local x, y = U.parseVersion(a), U.parseVersion(b)
    if not x or not y then
        return false
    end
    for i = 1, 5 do
        if x[i] ~= y[i] then
            return x[i] > y[i]
        end
    end
    return false
end

-- A copy of `list` in the order of `rank` ({ [key] = row }, as Engine.screen().order gives it):
-- what the player sees top to bottom first, the rest after it in the list's own order.
-- `keyOf(entry)` gives an entry's key (entry.key when not given). Nil rank: the list as it is.
function U.inOrder(list, rank, keyOf)
    local out = {}
    for i, e in ipairs(list or {}) do
        out[i] = e
    end
    if type(rank) ~= "table" then
        return out
    end
    local pos, rows = {}, {}
    for i, e in ipairs(out) do
        local key
        if keyOf then
            key = keyOf(e)
        elseif type(e) == "table" then
            key = e.key
        else
            key = e
        end
        pos[e], rows[e] = i, key ~= nil and rank[key] or nil
    end
    table.sort(out, function(a, b)
        local ra, rb = rows[a], rows[b]
        if ra and rb and ra ~= rb then
            return ra < rb
        end
        if (ra == nil) ~= (rb == nil) then
            return ra ~= nil
        end
        return pos[a] < pos[b]
    end)
    return out
end

-- A secret number (a value the game keeps from addons, as some tooltip values in an instance on
-- WoW Forever) cannot even be compared: it is no number the addon can use.
function U.finite(n)
    return type(n) == "number" and not U.secret(n) and n == n and n ~= math.huge and n ~= -math.huge
end

function U.clamp(n, lo, hi)
    return math.max(lo, math.min(hi, n))
end

-- A Lua pattern for one of the game's message templates ("You won an auction for %s"): the %s
-- becomes a capture, everything else matches literally. nil when the template is missing.
function U.globalPattern(template)
    if type(template) ~= "string" then
        return nil
    end
    local s = template:gsub("%%s", "\1"):gsub("[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0"):gsub("\1", "(.+)")
    return "^" .. s .. "$"
end

-- Gear keys keep the client's spelling outside ASCII. A locale-dependent string.lower
-- can change individual bytes of UTF-8 names in the Windows simulator.
function U.keyName(text)
    if not text:find("[\128-\255]") then
        return string.lower(text)
    end
    return (text:gsub("[A-Z]", string.lower))
end

-- Lower case for comparing names, including accented and Cyrillic capitals.
function U.fold(text)
    text = U.keyName(text or "")
    text = text:gsub("\195([\128-\150\152-\158])", function(c)
        return "\195" .. string.char(c:byte() + 32)
    end)
    text = text:gsub("\208([\128-\143])", function(c)
        return "\209" .. string.char(c:byte() + 16)
    end)
    text = text:gsub("\210\144", "\210\145")
    text = text:gsub("\208([\144-\175])", function(c)
        local b = c:byte()
        return b < 160 and "\208" .. string.char(b + 32) or "\209" .. string.char(b - 32)
    end)
    return text
end

-- Which ending number goes with a name of this client's language: F.db.gearEndings[id][n] = name
-- (lower case), the pairs in use; F.db.gearPending the pairs learned since D.adoptEndings last ran.
-- The reverse (name -> number) is built per item when first asked.
local reverse, reverseOf = {}, nil
local function numbersOf(id)
    local all = F.db and F.db.gearEndings
    if type(all) ~= "table" then
        return nil
    end
    if reverseOf ~= all then
        reverse, reverseOf = {}, all
    end
    local r = reverse[id]
    if r == nil then
        r = {}
        local endings = type(all[id]) == "table" and all[id] or {}
        for n, name in pairs(endings) do
            r[name] = n
        end
        -- Sync lowercases Unicode. Keep exact names and skip ambiguous aliases.
        local aliases = {}
        for n, name in pairs(endings) do
            if name:find("[\128-\255]") then
                local folded = U.fold(name)
                if not r[folded] then
                    aliases[folded] = aliases[folded] == nil and n or false
                end
            end
        end
        for name, n in pairs(aliases) do
            if n then
                r[name] = n
            end
        end
        reverse[id] = r
    end
    return r
end

function U.endingNumber(id, name)
    local r = numbersOf(id)
    return r and r[name]
end

function U.endingName(id, number)
    local all = F.db and F.db.gearEndings
    local e = type(all) == "table" and all[id]
    return type(e) == "table" and e[number] or nil
end

-- After D.adoptEndings changed the pairs.
function U.endingsChanged()
    reverseOf = nil
end

-- The ending number an item link tells: one of its bonus IDs is in the table of endings
-- (F.Static.suffixOf); a link with none that carries the item's plain name has no ending (0).
function U.endingFromLink(id, link)
    local body = type(link) == "string" and link:match("item:([%-%d:]+)")
    if not body then
        return nil
    end
    local fields, n = {}, 0
    for field in (body .. ":"):gmatch("([^:]*):") do
        n = n + 1
        fields[n] = field
    end
    local table_ = F.Static and F.Static.suffixOf
    for i = 14, 13 + (tonumber(fields[13]) or 0) do
        local number = table_ and table_[tonumber(fields[i]) or 0]
        if number then
            return number
        end
    end
    local name, base = U.linkName(link), U.itemInfo(id)
    if name and base and U.keyName(name) == U.keyName(base) then
        return 0
    end
    return nil
end

function U.learnEnding(id, number, name)
    if not F.db or not number or type(name) ~= "string" or name == "" then
        return
    end
    name = U.keyName(name)
    if U.endingNumber(id, name) then
        return
    end
    F.db.gearPending = type(F.db.gearPending) == "table" and F.db.gearPending or {}
    F.db.gearPending[id] = F.db.gearPending[id] or {}
    F.db.gearPending[id][number] = name
end

-- Item keys are strings:
--   "c:<itemID>"          commodity (stackable goods, bought by quantity)
--   "i:<itemID>"          plain item (bags, recipes, ...), one auction per purchase
--   "g:<itemID>:#<n>"     gear: on WoW Forever one item ID has several endings ("of the Wolf");
--                         <n> is the game's number of the ending (itemSuffix, 0 for none), the same
--                         in every client language.
--   "g:<itemID>:<name>"   gear whose ending number is not known yet: the full name in lower case.
--                         It moves to the numbered key once the number is learned (D.adoptEndings).
function U.key(kind, id, name)
    if kind == "commodity" then
        return "c:" .. id
    elseif kind == "gear" then
        name = U.keyName(name or "")
        local number = U.endingNumber(id, name)
        return "g:" .. id .. ":" .. (number and "#" .. number or name)
    end
    return "i:" .. id
end

-- A numbered gear key, whatever this client knows of its name.
function U.numbered(key)
    return type(key) == "string" and key:find("^g:%d+:#%d+$") ~= nil
end

-- A key written by name (a shared scan, an old string) as this client writes it now.
function U.currentKey(key)
    local id, name = tostring(key):match("^g:(%d+):([^#].*)$")
    if id then
        return U.key("gear", tonumber(id), name)
    end
    return key
end

function U.parseKey(key)
    if type(key) ~= "string" then
        return nil
    end
    local tag, id, rest = key:match("^(%a):(%d+):?(.*)$")
    id = tonumber(id)
    if not id then
        return nil
    end
    local kind = tag == "c" and "commodity" or tag == "g" and "gear" or tag == "i" and "item" or nil
    if not kind then
        return nil
    end
    local item = { kind = kind, id = id }
    if kind == "gear" then
        local number = tonumber(rest:match("^#(%d+)$"))
        item.suffix = number
        -- A numbered key whose name this client has not seen yet matches no lot: "".
        if number then
            item.name = U.endingName(id, number) or ""
        else
            item.name = rest
        end
    end
    return item
end

-- A gear key carries the item's name in the client's language. Entries written under another one (a
-- scan on an English client, a shared scan from a player's) match no lot here: their finds were all
-- gone at their check (65 of 72 checks of one Check all). Told by the script: Cyrillic and CJK clients
-- name every item in it, the others never do.
local FAR_SCRIPT = "[\208-\211\227-\237]"
local FAR_LOCALES = { ruRU = true, koKR = true, zhCN = true, zhTW = true }
function U.otherLanguage(key)
    local id, name = tostring(key):match("^g:(%d+):(.+)$")
    if not name then
        return false
    end
    local number = tonumber(name:match("^#(%d+)$"))
    if number then
        -- Not named in this client's language yet: nothing here can match it either.
        return U.endingName(tonumber(id), number) == nil
    end
    return (name:find(FAR_SCRIPT) ~= nil) ~= (FAR_LOCALES[GetLocale and GetLocale() or "enUS"] == true)
end

-- A day and time as the lists show them.
function U.stamp(at)
    return date and date("%d.%m %H:%M", at) or tostring(at)
end

function U.linkName(link)
    return type(link) == "string" and link:match("|h%[(.-)%]|h") or nil
end

-- WoW Forever lists every price to the copper, gear and single items too: until mid-November 2026
-- it refused a copper buyout on them, since then most of them have one (78,145 of 119,769 gear
-- buyouts in a full scan of 8 December). Retail takes whole silver only (told by its version,
-- AH.readPriceStep): its server drops a copper price without an answer.
U.priceGrid = 1
function U.stepDown(price, kind)
    if not U.finite(price) or price <= 0 then
        return 0
    end
    local s = U.priceGrid
    return math.floor(price / s) * s
end

function U.stepUp(price, kind)
    if not U.finite(price) or price <= 0 then
        return 0
    end
    local s = U.priceGrid
    return math.ceil(price / s) * s
end

-- The highest legal price strictly below `price`.
function U.below(price, kind)
    local s = U.priceGrid
    return math.max(0, (math.ceil(price / s) - 1) * s)
end

-- Money as shown: digits with gold, silver and copper coins (as the game shows money). Without
-- the coin textures (U.coins = false) the letters g, s and c in their colours. Keep the coin below cap height so the amount stays prominent.
U.coins = true
local COIN = {
    g = "|TInterface\\MoneyFrame\\UI-GoldIcon:9:9:1:0|t",
    s = "|TInterface\\MoneyFrame\\UI-SilverIcon:9:9:1:0|t",
    c = "|TInterface\\MoneyFrame\\UI-CopperIcon:9:9:1:0|t",
}
local LETTER = { g = "|cffffd100%dg|r", s = "|cffc7c7cf%ds|r", c = "|cffeda55f%dc|r" }

local function parts(copper)
    copper = math.floor(math.abs(copper) + 0.5)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local out = {}
    if g > 0 then
        out[#out + 1] = { "g", g }
    end
    if s > 0 or g > 0 then
        out[#out + 1] = { "s", s }
    end
    out[#out + 1] = { "c", c }
    return out
end

local function moneyStyle()
    return F.db and F.db.settings and F.db.settings.moneyStyle
end

local function formatMoney(copper, icons, secondary)
    if not U.finite(copper) then
        return "?"
    end
    local shown = {}
    local all = parts(copper)
    if moneyStyle() == "short" then
        local unit = all[1][1]
        local scale = unit == "g" and 10000 or unit == "s" and 100 or 1
        return string.format("%.2f", copper / scale):gsub("%.?0+$", "") .. unit
    end
    if #all > 2 then
        all[3] = nil -- gold and silver: the copper is left out
    end
    for i, p in ipairs(all) do
        -- A smaller coin after a larger one keeps two digits (1g 05s, 26s 00c), so the columns of
        -- a table line up and 26s 0c is not read as 26s 0 gold.
        local n = i > 1 and string.format("%02d", p[2]) or tostring(p[2])
        if U.coins and (moneyStyle() or "coins") == "coins" then
            if secondary and i > 1 then
                n = secondary .. n .. "|r"
            end
            shown[i] = n .. icons[p[1]]
        else
            shown[i] = string.format(LETTER[p[1]]:gsub("%%d", "%%s"), n)
        end
    end
    return (copper < 0 and "-" or "") .. table.concat(shown, " ")
end

function U.money(copper)
    return formatMoney(copper, U.moneyIcons or COIN)
end

-- Neutral table cells use a softer figure for the smaller denomination.
-- Keep prices embedded in coloured text and editable values separate.
function U.tableMoney(copper, inline)
    -- The Merchant lists prices beside the item name on the text baseline.
    local icons = not inline and U.rowMoneyIcons or U.moneyIcons
    return formatMoney(copper, icons or COIN, "|cffb2b2b2")
end

-- A summary value uses the same units and rounding as the table. The
-- larger type needs its own 0.86-em coin rather than the 11px row coin.
function U.tileMoney(copper)
    return formatMoney(copper, U.tileMoneyIcons or COIN, U.finite(copper) and copper >= 0 and "|cffb2b2b2" or nil)
end

-- Keep the same denomination, signs and money preferences at every size.
function U.noteMoney(copper)
    return formatMoney(copper, U.noteMoneyIcons or COIN)
end

function U.insightMoney(copper)
    return formatMoney(copper, U.insightMoneyIcons or COIN, "|cffb2b2b2")
end

function U.largeMoney(copper)
    return formatMoney(copper, U.largeMoneyIcons or COIN)
end

-- The whole wallet, copper included, as the concept's balance shows it (10g 82s 90c).
function U.wallet(copper)
    local icons = U.largeMoneyIcons or COIN
    if not U.finite(copper) then
        return "?"
    end
    local shown = {}
    for i, p in ipairs(parts(copper)) do
        local n = i > 1 and string.format("%02d", p[2]) or tostring(p[2])
        shown[i] = U.coins and (moneyStyle() or "coins") == "coins" and (n .. icons[p[1]])
            or string.format(LETTER[p[1]]:gsub("%%d", "%%s"), n)
    end
    return table.concat(shown, " ")
end

-- Money without colour codes or coins, for edit boxes and text ("1g 20s 5c").
function U.plainMoney(copper)
    if not U.finite(copper) then
        return "?"
    end
    local shown = {}
    for i, p in ipairs(parts(copper)) do
        shown[i] = p[2] .. p[1]
    end
    return (copper < 0 and "-" or "") .. table.concat(shown, " ")
end

local COPPER = { g = 10000, s = 100, c = 1 }
local SMALLER = { g = "s", s = "c" }

-- Parses "1g 20s 5c", "20s", "1.5g" or a bare number of silver. A number after the last coin is
-- the next smaller coin: "5g 50" and "1g50" are 5g 50s and 1g 50s (the 50 was dropped, and a post
-- typed as 5g 50 went up at 5 gold). No price is negative: "-5g" is nil, not 5 gold.
function U.parseMoney(text)
    if type(text) ~= "string" then
        return nil
    end
    text = text:lower():gsub(",", ".")
    if text:find("-", 1, true) then
        return nil
    end
    local total, last, rest = 0, nil, 1
    for amount, unit, after in text:gmatch("([%d%.]+)%s*([gsc])()") do
        local n = tonumber(amount)
        if not n then
            return nil
        end
        total = total + n * COPPER[unit]
        last, rest = unit, after
    end
    local tail = text:match("^%s*([%d%.]+)%s*$", rest)
    if tail then
        local n, unit = tonumber(tail), "s" -- a bare number alone is silver
        if last then
            unit = SMALLER[last] -- after copper there is no smaller coin
        end
        if not n or not unit then
            return nil
        end
        total = total + n * COPPER[unit]
    elseif not last then
        return nil
    end
    return math.floor(total + 0.5)
end

function U.copy(t)
    if type(t) ~= "table" then
        return t
    end
    local out = {}
    for k, v in pairs(t) do
        out[k] = U.copy(v)
    end
    return out
end

-- GetItemInfo moved to C_Item on the WoW Forever client; the global may be missing.
-- The call itself is the capability adapter's (Compat.itemInfo).
function U.itemInfo(id)
    return F.Compat.itemInfo(id)
end
