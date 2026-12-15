-- Written by tools/icons/render.mjs: the cell of each line icon in Media/Codex-icons.tga, counted
-- from 0, left to right and top to bottom, 8 cells of 64 px a row.
AuctionCodex.UI.ICONS = {
    ["arrow-down"] = 0,
    ["arrow-up"] = 1,
    ["calendar-days"] = 2,
    ["chart-no-axes-column-increasing"] = 3,
    ["check"] = 4,
    ["chevron-down"] = 5,
    ["chevron-left"] = 6,
    ["chevron-right"] = 7,
    ["chevron-up"] = 8,
    ["circle"] = 9,
    ["clock"] = 10,
    ["coins"] = 11,
    ["crosshair"] = 12,
    ["dot"] = 13,
    ["eye-off"] = 14,
    ["gavel"] = 15,
    ["hammer"] = 16,
    ["house"] = 17,
    ["layers"] = 18,
    ["layout-grid"] = 19,
    ["lightbulb"] = 20,
    ["minus"] = 21,
    ["package"] = 22,
    ["refresh-cw"] = 23,
    ["scan-search"] = 24,
    ["search"] = 25,
    ["settings"] = 26,
    ["shopping-bag"] = 27,
    ["shopping-cart"] = 28,
    ["sparkles"] = 29,
    ["star"] = 30,
    ["store"] = 31,
    ["tag"] = 32,
    ["target"] = 33,
    ["trending-up"] = 34,
    ["upload"] = 35,
    ["x"] = 36,
    ["coin-gold"] = 37,
    ["coin-silver"] = 38,
    ["coin-copper"] = 39,
    ["wallet"] = 40,
    ["list"] = 41,
    ["split"] = 42,
    ["time-buy"] = 43,
    ["time-sell"] = 44,
    ["swing"] = 45,
    ["expert"] = 46,
    ["down"] = 47,
    ["route"] = 48,
    ["sprout"] = 49,
    ["swords"] = 50,
    ["book"] = 51,
    ["filter"] = 52,
    ["favorite"] = 53,
    ["ascending"] = 54,
    ["descending"] = 55,
    ["slot"] = 56,
}

-- Pick the nearest prefiltered mask for the physical width of a control.
local masks = {
    [12] = { 29, 46 },
    [14] = { 46, 46 },
    [16] = { 44, 26 },
    [20] = { 42, 2 },
    [22] = { 2, 40 },
    [36] = { 2, 2 },
}
local coins = {
    [90] = { 39, 2 },
    [113] = { 50, 2 },
    [117] = { 42, 37 },
    [124] = { 39, 16 },
    [145] = { 2, 39 },
    [165] = { 20, 39 },
}

function AuctionCodex.UI.iconPixels(n, width, drop)
    local x, y = n % 8 * 64, math.floor(n / 8) * 64
    if n >= 37 and n <= 39 then
        local slot = drop and coins[width * 10 + drop]
        if slot then
            return x + slot[1], y + slot[2], width
        end
        return x + 2, y + 2, 32
    end
    local size = width > 25 and 36 or math.max(12, math.min(22, math.floor(width / 2 + 0.5) * 2))
    if size == 18 then
        return 66 + n % 21 * 21, 450 + math.floor(n / 21) * 21, 18
    end
    local slot = masks[size]
    return x + slot[1], y + slot[2], size
end
