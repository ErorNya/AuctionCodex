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

-- The small white masks use their original indices. Coins only have full-colour art.
function AuctionCodex.UI.smallIconCoord(n)
    if n >= 37 and n <= 39 then
        return
    end
    local x = 66 + n % 21 * 21
    local y = 450 + math.floor(n / 21) * 21
    return x / 512, (x + 18) / 512, y / 512, (y + 18) / 512
end
