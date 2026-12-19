ForeverFlip = ForeverFlip or {}
local F = ForeverFlip
F.version = "3.6.0-beta.4"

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

-- Display name. The addon folder and the sharing protocol use ForeverFlip.
U.name = "Forever Flip"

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
    if type(issecretvalue) ~= "function" then
        return false
    end
    local ok, secret = pcall(issecretvalue, v)
    return not ok or secret == true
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
-- Built once per template: the mailbox matches every mail against five subjects on each inbox
-- update and each paced take.
local globalPatterns = {}
function U.globalPattern(template)
    if type(template) ~= "string" then
        return nil
    end
    local pattern = globalPatterns[template]
    if not pattern then
        local s = template:gsub("%%s", "\1"):gsub("[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0"):gsub("\1", "(.+)")
        pattern = "^" .. s .. "$"
        globalPatterns[template] = pattern
    end
    return pattern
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
    local species = rest and rest:match("^p(%d+)$")
    if species then
        item.battlePetSpeciesID = tonumber(species)
    end
    if kind == "gear" then
        local level, variant = rest:match("^@(%d+):(.+)$")
        if level then
            item.level = tonumber(level)
            rest = variant
        end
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
function U.stepDown(price)
    if not U.finite(price) or price <= 0 then
        return 0
    end
    local s = U.priceGrid
    return math.floor(price / s) * s
end

function U.stepUp(price)
    if not U.finite(price) or price <= 0 then
        return 0
    end
    local s = U.priceGrid
    return math.ceil(price / s) * s
end

-- The highest legal price strictly below `price`.
function U.below(price)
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

function U.shortMoney(copper)
    local whole = math.floor(math.abs(copper) + 0.5)
    local sign = copper < 0 and "-" or ""
    if whole < 100 then
        return sign .. whole .. "c"
    end
    local gold = whole >= 10000
    local scale = gold and 10000 or 100
    local fraction = string.format(gold and "%04d" or "%02d", whole % scale):gsub("0+$", "")
    return sign .. math.floor(whole / scale) .. (fraction ~= "" and "." .. fraction or "") .. (gold and "g" or "s")
end

local function formatMoney(copper, icons, secondary, exact)
    if not U.finite(copper) then
        return "?"
    end
    if moneyStyle() == "short" then
        return U.shortMoney(copper)
    end
    local shown = {}
    local all = parts(copper)
    if not exact and #all > 2 then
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
    return formatMoney(copper, U.largeMoneyIcons or COIN, nil, true)
end

function U.exactMoney(copper, row)
    return formatMoney(copper, (row and U.rowMoneyIcons or U.moneyIcons) or COIN, row and "|cffb2b2b2" or nil, true)
end

-- Money without colour codes or coins, for edit boxes and text ("1g 20s 5c").
function U.plainMoney(copper)
    if not U.finite(copper) then
        return "?"
    end
    if moneyStyle() == "short" then
        return U.shortMoney(copper)
    end
    local shown = {}
    for i, p in ipairs(parts(copper)) do
        shown[i] = p[2] .. p[1]
    end
    return (copper < 0 and "-" or "") .. table.concat(shown, " ")
end

function U.tradeMoney(copper)
    if not U.finite(copper) or moneyStyle() == "short" then
        return U.plainMoney(copper)
    end
    local shown = {}
    for _, part in ipairs(parts(copper)) do
        if part[2] ~= 0 or copper == 0 then
            shown[#shown + 1] = part[2] .. part[1]
        end
    end
    return (copper < 0 and "-" or "") .. table.concat(shown, " ")
end

local COPPER = { g = 10000, s = 100, c = 1 }
local SMALLER = { g = "s", s = "c" }

-- Parses "1g 20s 5c", "20s", "1.5g" or a bare number of silver. A number after the last coin is
-- the next smaller coin: "5g 50" and "1g50" are 5g 50s and 1g 50s (the 50 was dropped, and a post
-- typed as 5g 50 went up at 5 gold). No price is negative: "-5g" is nil, not 5 gold.
function U.parseMoney(text, strict)
    if type(text) ~= "string" then
        return nil
    end
    text = text:lower():gsub(",", ".")
    if text:find("-", 1, true) then
        return nil
    end
    local total, last, rest = 0, nil, 1
    for before, amount, unit, after in text:gmatch("()([%d%.]+)%s*([gsc])()") do
        if strict and (text:sub(rest, before - 1):find("%S") or last and COPPER[unit] >= COPPER[last]) then
            return nil
        end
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
    elseif not last or strict and text:sub(rest):find("%S") then
        return nil
    end
    if not U.finite(total) or strict and math.abs(math.floor(total + 0.5) - total) > 0.00001 then
        return nil
    end
    return math.floor(total + 0.5)
end

-- table.concat(list, sep) for long texts (a full scan's lines). Lua 5.1's table.concat copies each
-- byte about log2(size / 512) times: joining 11 MB of scan lines left over 100 MB of throwaway
-- strings for the collector. One `..` over many strings builds its result in one go: joining 64 at
-- a time, a slice of 4096 lines is copied twice.
local function cat64(
    a1,
    a2,
    a3,
    a4,
    a5,
    a6,
    a7,
    a8,
    a9,
    a10,
    a11,
    a12,
    a13,
    a14,
    a15,
    a16,
    a17,
    a18,
    a19,
    a20,
    a21,
    a22,
    a23,
    a24,
    a25,
    a26,
    a27,
    a28,
    a29,
    a30,
    a31,
    a32,
    a33,
    a34,
    a35,
    a36,
    a37,
    a38,
    a39,
    a40,
    a41,
    a42,
    a43,
    a44,
    a45,
    a46,
    a47,
    a48,
    a49,
    a50,
    a51,
    a52,
    a53,
    a54,
    a55,
    a56,
    a57,
    a58,
    a59,
    a60,
    a61,
    a62,
    a63,
    a64
)
    return a1
        .. a2
        .. a3
        .. a4
        .. a5
        .. a6
        .. a7
        .. a8
        .. a9
        .. a10
        .. a11
        .. a12
        .. a13
        .. a14
        .. a15
        .. a16
        .. a17
        .. a18
        .. a19
        .. a20
        .. a21
        .. a22
        .. a23
        .. a24
        .. a25
        .. a26
        .. a27
        .. a28
        .. a29
        .. a30
        .. a31
        .. a32
        .. a33
        .. a34
        .. a35
        .. a36
        .. a37
        .. a38
        .. a39
        .. a40
        .. a41
        .. a42
        .. a43
        .. a44
        .. a45
        .. a46
        .. a47
        .. a48
        .. a49
        .. a50
        .. a51
        .. a52
        .. a53
        .. a54
        .. a55
        .. a56
        .. a57
        .. a58
        .. a59
        .. a60
        .. a61
        .. a62
        .. a63
        .. a64
end
-- 64 items, each followed by the separator.
local function catSep64(
    s,
    a1,
    a2,
    a3,
    a4,
    a5,
    a6,
    a7,
    a8,
    a9,
    a10,
    a11,
    a12,
    a13,
    a14,
    a15,
    a16,
    a17,
    a18,
    a19,
    a20,
    a21,
    a22,
    a23,
    a24,
    a25,
    a26,
    a27,
    a28,
    a29,
    a30,
    a31,
    a32,
    a33,
    a34,
    a35,
    a36,
    a37,
    a38,
    a39,
    a40,
    a41,
    a42,
    a43,
    a44,
    a45,
    a46,
    a47,
    a48,
    a49,
    a50,
    a51,
    a52,
    a53,
    a54,
    a55,
    a56,
    a57,
    a58,
    a59,
    a60,
    a61,
    a62,
    a63,
    a64
)
    return a1
        .. s
        .. a2
        .. s
        .. a3
        .. s
        .. a4
        .. s
        .. a5
        .. s
        .. a6
        .. s
        .. a7
        .. s
        .. a8
        .. s
        .. a9
        .. s
        .. a10
        .. s
        .. a11
        .. s
        .. a12
        .. s
        .. a13
        .. s
        .. a14
        .. s
        .. a15
        .. s
        .. a16
        .. s
        .. a17
        .. s
        .. a18
        .. s
        .. a19
        .. s
        .. a20
        .. s
        .. a21
        .. s
        .. a22
        .. s
        .. a23
        .. s
        .. a24
        .. s
        .. a25
        .. s
        .. a26
        .. s
        .. a27
        .. s
        .. a28
        .. s
        .. a29
        .. s
        .. a30
        .. s
        .. a31
        .. s
        .. a32
        .. s
        .. a33
        .. s
        .. a34
        .. s
        .. a35
        .. s
        .. a36
        .. s
        .. a37
        .. s
        .. a38
        .. s
        .. a39
        .. s
        .. a40
        .. s
        .. a41
        .. s
        .. a42
        .. s
        .. a43
        .. s
        .. a44
        .. s
        .. a45
        .. s
        .. a46
        .. s
        .. a47
        .. s
        .. a48
        .. s
        .. a49
        .. s
        .. a50
        .. s
        .. a51
        .. s
        .. a52
        .. s
        .. a53
        .. s
        .. a54
        .. s
        .. a55
        .. s
        .. a56
        .. s
        .. a57
        .. s
        .. a58
        .. s
        .. a59
        .. s
        .. a60
        .. s
        .. a61
        .. s
        .. a62
        .. s
        .. a63
        .. s
        .. a64
        .. s
end
-- Kept between calls: a list grown for each slice of a scan was garbage of its own.
local joinParts = {}
function U.concat(list, sep)
    local n = #list
    if n <= 1 then
        return n == 1 and tostring(list[1]) or ""
    end
    sep = sep or ""
    local fragments, k = joinParts, 0
    -- Every full group but the last one ends with the separator; the last items are listed one by one.
    local last = n - (n % 64 == 0 and 64 or n % 64)
    for i = 1, last, 64 do
        k = k + 1
        fragments[k] = catSep64(sep, unpack(list, i, i + 63))
    end
    for i = last + 1, n do
        k = k + 1
        fragments[k] = list[i]
        if i < n and sep ~= "" then
            k = k + 1
            fragments[k] = sep
        end
    end
    while k > 1 do
        local full = k + (64 - k % 64) % 64
        for i = k + 1, full do
            fragments[i] = ""
        end
        local m = 0
        for i = 1, full, 64 do
            m = m + 1
            fragments[m] = cat64(unpack(fragments, i, i + 63))
        end
        for i = m + 1, full do
            fragments[i] = nil
        end
        k = m
    end
    local text = fragments[1]
    fragments[1] = nil
    return tostring(text)
end

-- Daily price records (h.days) keep the day's prices (m, min) and, per source, those of shared
-- scans (cm, cmin) and of the player's own (lm, lmin). Most records have one source, whose prices
-- are then the record's own. Such a record is saved without that pair and with a number in the
-- list position (1: shared, 2: own, 3: both): a shared record has four named keys, and the
-- client gives it four slots instead of eight (D.fitSave packs them at logout). Read the source
-- prices through these, and open a record before changing its m or min.
local SOURCE = { cm = 1, cmin = 1, lm = 2, lmin = 2 }
local function packed(d, bit)
    local flag = d[1]
    return flag == bit or flag == 3
end
function U.dayField(d, field)
    local v = d[field]
    if v == nil then
        local bit = SOURCE[field]
        if bit and packed(d, bit) then
            return (field == "cm" or field == "lm") and d.m or d.min
        end
    end
    return v
end
function U.dayShared(d)
    return d.cm ~= nil or d.cmin ~= nil or packed(d, 1)
end
function U.dayCm(d)
    return U.dayField(d, "cm")
end
function U.dayCmin(d)
    return U.dayField(d, "cmin")
end
function U.dayLm(d)
    return U.dayField(d, "lm")
end
function U.dayLmin(d)
    return U.dayField(d, "lmin")
end
function U.dayOpen(d)
    local flag = d[1]
    if flag == 1 or flag == 2 or flag == 3 then
        d[1] = nil
        if flag ~= 2 then
            if d.cm == nil then
                d.cm = d.m
            end
            if d.cmin == nil then
                d.cmin = d.min
            end
        end
        if flag ~= 1 then
            if d.lm == nil then
                d.lm = d.m
            end
            if d.lmin == nil then
                d.lmin = d.min
            end
        end
    end
    return d
end
function U.dayPack(d)
    if d[1] ~= nil then
        return
    end
    local flag = 0
    if d.cm ~= nil and d.cm == d.m and d.cmin == d.min then
        flag = 1
    end
    if d.lm ~= nil and d.lm == d.m and d.lmin == d.min then
        flag = flag + 2
    end
    if flag > 0 then
        if flag ~= 2 then
            d.cm, d.cmin = nil, nil
        end
        if flag ~= 1 then
            d.lm, d.lmin = nil, nil
        end
        d[1] = flag
    end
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
