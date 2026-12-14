-- Buy uses the three levels of Forever's Camelot/Blizzard_AuctionData.lua.
-- A branch can span multiple item classes (notably Containers and Quivers).
local F = AuctionCodex
local UI = F.UI

local function filter(classID, subClassID, inventoryType)
    return { classID = classID, subClassID = subClassID, inventoryType = inventoryType }
end

local function group(name, classID, id, slot)
    return { title = F.Locale.text(name), sub = { filter(classID, id, slot) } }
end

local function category(name, classID, children)
    local sub = {}
    if classID == 12 or classID == 15 then
        sub[1] = filter(classID)
    end
    for _, child in ipairs(children) do
        for _, entry in ipairs(child.sub) do
            sub[#sub + 1] = entry
        end
    end
    if classID == 9 then
        -- Camelot displays Book last but builds the Recipes filters with Book first.
        table.insert(sub, 1, table.remove(sub))
    end
    return { title = F.Locale.text(name), class = classID, sub = sub, children = children }
end

local function branch(name, children)
    return category(name, nil, children)
end

local function armor(name, id)
    local row = group(name, 4, id)
    local chest = group("Chest", 4, id, 5)
    row.children = {
        group("Head", 4, id, 1),
        group("Shoulder", 4, id, 3),
        chest,
        group("Waist", 4, id, 6),
        group("Legs", 4, id, 7),
        group("Feet", 4, id, 8),
        group("Wrist", 4, id, 9),
        group("Hands", 4, id, 10),
        group("Relic", 4, id, 28),
    }
    for _, child in ipairs(row.children) do
        row.sub[#row.sub + 1] = child.sub[1]
    end
    -- Camelot adds robes to Chest after creating all nine slot filters.
    chest.sub[2] = filter(4, id, 20)
    row.sub[#row.sub + 1] = chest.sub[2]
    return row
end

-- Blizzard_AuctionHouseUI loads on demand. Match by numeric filters rather than
-- translated names, and never write to the client's shared AuctionCategories.
local function copyFilters(filters)
    local result = {}
    for i, entry in ipairs(filters) do
        result[i] = filter(entry.classID, entry.subClassID, entry.inventoryType)
    end
    return result
end

local function useClientFilters(row, native)
    local children = native.subCategories or {}
    if not row.children then
        row.sub = copyFilters(native.filters)
        return
    end
    if #children ~= #row.children then
        return
    end
    local matches = {}
    for i, child in ipairs(row.children) do
        local expected = child.sub[1]
        for _, candidate in ipairs(children) do
            local first = candidate.filters and candidate.filters[1]
            if
                first
                and first.classID == expected.classID
                and first.subClassID == expected.subClassID
                and first.inventoryType == expected.inventoryType
            then
                matches[i] = candidate
                break
            end
        end
        if not matches[i] then
            return
        end
    end
    row.sub = copyFilters(native.filters)
    for i, candidate in ipairs(matches) do
        useClientFilters(row.children[i], candidate)
    end
end

function UI.browseCategories()
    local rows = {
        category("Weapons", 2, {
            branch("One-Handed", {
                group("One-Handed Axes", 2, 0),
                group("One-Handed Maces", 2, 4),
                group("One-Handed Swords", 2, 7),
                group("Daggers", 2, 15),
                group("Fist Weapons", 2, 13),
                group("Wands", 2, 19),
            }),
            branch("Two-Handed", {
                group("Two-Handed Axes", 2, 1),
                group("Two-Handed Maces", 2, 5),
                group("Two-Handed Swords", 2, 8),
                group("Polearms", 2, 6),
                group("Staves", 2, 10),
            }),
            branch("Ranged", {
                group("Bows", 2, 2),
                group("Crossbows", 2, 18),
                group("Guns", 2, 3),
                group("Thrown", 2, 16),
            }),
            branch("Miscellaneous", {
                group("Fishing Pole", 2, 20),
                group("Other", 2, 14),
            }),
        }),
        category("Armor", 4, {
            armor("Plate", 4),
            armor("Mail", 3),
            armor("Leather", 2),
            armor("Cloth", 1),
            branch("Relic", {
                group("Idols", 4, 8),
                group("Librams", 4, 7),
                group("Totems", 4, 9),
            }),
            branch("Miscellaneous", {
                group("Neck", 4, 0, 2),
                group("Cloak", 4, 1, 16),
                group("Finger", 4, 0, 11),
                group("Trinket", 4, 0, 12),
                group("Held In Off-hand", 4, 0, 23),
                group("Shields", 4, 6),
                group("Shirt", 4, 0, 4),
            }),
        }),
        category("Containers", 1, {
            branch("Regular Bags", {
                group("Bag", 1, 0),
                group("Soul Bag", 1, 1),
            }),
            branch("Ammo", {
                group("Quiver", 11, 2),
                group("Ammo Pouch", 11, 3),
            }),
            branch("Trade Bags", {
                group("Herb Bag", 1, 2),
                group("Enchanting Bag", 1, 3),
                group("Engineering Bag", 1, 4),
                group("Mining Bag", 1, 6),
                group("Leatherworking Bag", 1, 7),
                group("Tackle Box", 1, 9),
                group("Cooking Bag", 1, 10),
                group("Reagent Bag", 1, 11),
            }),
        }),
        category("Consumables", 0, {
            group("Explosives", 0, 0),
            group("Potions", 0, 1),
            group("Elixirs", 0, 2),
            group("Flasks", 0, 3),
            group("Scrolls", 0, 4),
            group("Food & Drink", 0, 5),
            group("Bandages", 0, 7),
            branch("Item Enhancements", {
                group("Item Enhancement", 0, 6),
                group("Item Enhancement (Temporary)", 0, 15),
            }),
            group("Draughts", 0, 13),
            group("Devices", 0, 14),
            group("Other", 0, 8),
        }),
        category("Trade Goods", 7, {
            group("Parts", 7, 1),
            group("Cloth", 7, 5),
            group("Leather", 7, 6),
            group("Metal & Stone", 7, 7),
            group("Cooking", 7, 8),
            group("Herb", 7, 9),
            group("Enchanting", 7, 12),
            group("Elemental", 7, 10),
            group("Other", 7, 11),
        }),
        category("Ammo", 6, {
            group("Arrow", 6, 2),
            group("Bullet", 6, 3),
        }),
        category("Recipes", 9, {
            group("Leatherworking", 9, 1),
            group("Tailoring", 9, 2),
            group("Engineering", 9, 3),
            group("Blacksmithing", 9, 4),
            group("Cooking", 9, 5),
            group("Alchemy", 9, 6),
            group("First Aid", 9, 7),
            group("Enchanting", 9, 8),
            group("Book", 9, 0),
        }),
        category("Quest Items", 12, {}),
        category("Miscellaneous", 15, {
            group("Junk", 15, 0),
            group("Reagent", 15, 1),
            group("Pet", 15, 2),
            group("Holiday", 15, 3),
            group("Other", 15, 4),
            group("Mount", 15, 5),
        }),
    }
    for _, native in ipairs(_G.AuctionCategories or {}) do
        local first = native.filters and native.filters[1]
        for _, row in ipairs(rows) do
            if first and first.classID == row.class then
                useClientFilters(row, native)
                break
            end
        end
    end
    return rows
end
