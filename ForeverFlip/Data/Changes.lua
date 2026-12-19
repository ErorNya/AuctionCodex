-- What's new, as the welcome window shows it after an update (UI.showWelcome). The newest release
-- first; its version must be F.version (tests/test_welcome.py holds this), so a release without its
-- notes fails the tests. A few lines each, in the player's words: the full notes are CHANGELOG.md.
-- Every line needs its Ukrainian in Locale/Locale.lua.
local F = ForeverFlip

F.CHANGES = {
    {
        version = "3.6.0-beta.4",
        lines = {
            "Forever Flip works with ElvUI and EllesmereUI again: pages and Settings no longer stay blank.",
        },
    },
    {
        version = "3.6.0-beta.3",
        lines = {
            "Journal and Analytics history saved by 3.4 comes back after the update.",
            "A preset changes the deals listed, even on an older scan.",
            "Est./day and Sure show for gear and rarely sold items, marked with ~.",
            "Buy materials buys at the current price when the planned one is gone, and says so first.",
            "Game window on the merchant shows the merchant's own window again.",
            "Sync can install 7 days of prices without an account: Get 7 day prices [Beta].",
        },
    },
    {
        version = "3.6.0-beta.2",
        lines = {
            "Sure uses the site's sales when your own scans have not measured an item yet, marked with ~.",
            "The Shopping list suggests item names as you type, with their usual price.",
            "The chart's views are one bar with icons: History, Buy time, Sell time and Sales.",
            "The line under the deals table shows profit after the deposit, as the Profit column does.",
            "Recipe tooltips describe the recipe itself, not the item it makes.",
            "The auction house window appears once it is filled, without partial redraws.",
        },
    },
    {
        version = "3.6.0-beta.1",
        lines = {
            "Forever Flip has a new look and a window of its own, with Buy, Sell and Auctions inside.",
            "Plans you make on the Forever Flip site come into the game through Sync.",
            "Price history and the best times to buy and sell use hourly prices.",
        },
    },
}

-- The notes newer than `seen` (a version string, nil: only the newest), at most `most` releases.
function F.changesSince(seen, most)
    local out = {}
    for _, entry in ipairs(F.CHANGES) do
        if entry.version == seen or #out >= (most or 2) then
            break
        end
        out[#out + 1] = entry
        if not seen then
            break
        end
    end
    return out
end
