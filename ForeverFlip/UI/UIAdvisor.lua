-- ForeverFlip window: the Advisor pages (F.Advisor): Plan, Stock review, Gathering, Houses, Rivals
-- and Warehouse. One page with six views (advisor:<view>), each its own table and footer; the
-- figures come from F.Advisor, which never touches the window. Locals of the earlier UI files come
-- through UI.shared.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local button = S.button
local icon = S.icon
local table_ = S.table_
local footer = S.footer

UI.advisorView = "plan"
UI.advisorGather = "mining"
UI.advisorStock = "chars"

local VIEWS = {
    plan = {
        { "Action", nil, nil, "What to do now, the most gold a minute first. Click a row to go there." },
        { "Gold", 110, nil, "What it brings, as far as the addon can tell." },
        { "Minutes", 70, nil, "About how long it takes." },
        { "Per minute", 100, nil, "Gold a minute; for a quick turnover, its return a day." },
    },
    positions = {
        { "Name", nil, nil, "Stock you bought and have not sold." },
        { "Qty", 44, nil, "Units held." },
        { "Cost each", 80, nil, "What one unit cost you." },
        { "Sells at", 80, nil, "One step under the cheapest lot now, never above the usual price." },
        { "Result", 80, nil, "What all of it brings at that price after the cut, less what it cost." },
        { "Days", 46, nil, "Days the market needs to take all of it (Est./day)." },
        { "Do", 96, "LEFT", "Sell now, wait, hold, or take it to a merchant." },
    },
    gather = {
        { "Name", nil, nil, "Materials of the profession chosen below." },
        { "Price", 80, nil, "The usual price of one unit." },
        { "Est./day", 70, nil, "Units the market takes a day." },
        { "Market a day", 100, nil, "Gold a day the market pays for it: more than it is worth to gather is not sold." },
        { "You have", 70, nil, "Units in your bags and bank." },
        { "Long price", 80, nil, "The price over the last weeks (30-day average)." },
    },
    houses = {
        { "Name", nil, nil, "Items cheap in one auction house of the realm that sell in another." },
        { "Buy in", 70, "LEFT", "The house to buy in." },
        { "Price", 72, nil, "The cheapest price seen there." },
        { "Sell in", 70, "LEFT", "The house to sell in." },
        { "Sells at", 72, nil, "The usual price there (its cut is taken off the gain)." },
        { "Gain", 50, nil, "Return after that house's cut." },
        { "Est./day", 64, nil, "Units the house you sell in takes a day." },
    },
    rivals = {
        { "Seller", nil, nil, "Sellers who were the cheapest when you checked the price of your items." },
        { "Undercut you", 100, nil, "Times their lot was under your last price." },
        { "Cheapest", 80, nil, "Times they were the cheapest seller of your items." },
        { "Items", 56, nil, "Your items they sell." },
        { "Last seen", 90, nil, "When they were last the cheapest." },
        { "Advice", 96, "LEFT", "Whether to fight them for the price." },
    },
    chars = {
        { "Name", nil, nil, "What your characters of this realm hold, in bags and bank." },
        { "Characters", 180, "LEFT", "Who holds it, and how many." },
        { "Units", 60, nil, "All of them together." },
        { "Value", 100, nil, "At the usual price." },
    },
    merchants = {
        { "Name", nil, nil, "Items merchants sell only a few of at a time." },
        { "Merchant", 120, "LEFT", "Who sells it." },
        { "Zone", 110, "LEFT", "Where." },
        { "Price", 70, nil, "The merchant's price of one." },
        { "A visit", 80, nil, "What the most seen at once brings on the auction house after the cut." },
    },
}

local VERDICT = {
    sell_now = "Sell now",
    vendor = "To a merchant",
    slow = "Slow: price lower",
    wait = "Wait",
    hold = "Hold",
}

local ACTION = {
    buy = "Buy the deals found (%d)",
    post = "Post your items (%d)",
    vendor = "Sell junk to a merchant (%d)",
    undercut = "Repost undercut auctions (%d)",
    liquidate = "Sell stock that loses value (%d)",
    craft = "Craft the queue (%d)",
    sniper = "Turn on the sniper",
}
local GOTO = {
    buy = "deals:all",
    post = "sell",
    undercut = "undercuts",
    liquidate = "advisor:positions",
    craft = "crafting",
}

local MODE = {
    start = "Under 50 gold: sell your own loot and what you gather first; buy only what sells within a day.",
    grow = "50 to 250 gold: the sniper and resale pay best; hold only stock that sells within a day or two.",
    scale = "Over 250 gold: resale alone runs out on one house; Market reset and crafting take the rest.",
}

local GROUP = { mining = "Mining", herbalism = "Herbalism", skinning = "Skinning", cloth = "Cloth" }

local function money(c)
    return U.finite(c) and U.money(math.floor(c + 0.5)) or "-"
end

local function signed(c)
    if not U.finite(c) then
        return "-"
    end
    if c < 0 then
        return UI.C.bad .. "-" .. U.money(math.floor(-c + 0.5)) .. "|r"
    end
    return UI.C.good .. U.money(math.floor(c + 0.5)) .. "|r"
end

local function ago(at)
    if not U.finite(at) then
        return "-"
    end
    local s = math.max(0, F.Engine.clock() - at)
    if s < 3600 then
        return string.format(L("%d min ago"), math.floor(s / 60))
    elseif s < 86400 then
        return string.format(L("%d h ago"), math.floor(s / 3600))
    end
    return string.format(L("%d days ago"), math.floor(s / 86400))
end

local function houseName(scope)
    local side = tostring(scope):match("%-(%a+)$")
    return L(side or tostring(scope))
end

-- Fills the rows of a table from `list` with `fill(row, entry)`; the rest are hidden.
local function fillRows(t, list, fill)
    for i, r in ipairs(t.rows) do
        local e = list[i]
        if e then
            r.key, r.link = nil, nil
            fill(r, e)
            if r.selected then
                r.selected:Hide()
            end
            r:Show()
        else
            r.key = nil
            r:Hide()
        end
    end
end

function UI.createAdvisor(p)
    local list = CreateFrame("Frame", nil, p)
    list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 108)
    UI.advisorTables = {}
    for name, columns in pairs(VIEWS) do
        local t = table_(list, columns, 15, function(row)
            if row.action and GOTO[row.action] then
                UI.show(GOTO[row.action])
            elseif row.action == "sniper" then
                F.Deals.setSniper(true)
                UI.refresh()
            elseif row.fastKey then
                local key = row.fastKey
                UI.show("deals:all")
                UI.revealDeal = key -- the list scrolls to it
                UI.selectDeal(key) -- as a click on its row: selected and checked
            end
        end)
        t.show(false)
        UI.advisorTables[name] = t
    end
    local bar = footer(p, 104)
    UI.advisorText = bar.text
    UI.advisorText:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -8, 30)
    UI.advisorText:SetJustifyV("TOP")
    UI.advisorButtons = {}
    local function add(id, label, width, onClick)
        local b = button(bar, label, width, onClick)
        b:Hide()
        UI.advisorButtons[id] = b
        return b
    end
    -- Plan
    add("sniper", "Sniper: OFF", 110, function()
        F.Deals.setSniper(not F.db.settings.sniper)
        UI.refresh()
    end)
    add("adaptive", "Learning prices: OFF", 150, function()
        F.db.settings.adaptivePrice = not F.db.settings.adaptivePrice
        UI.refresh()
    end)
    add("hardcore", "Hardcore limits", 130, function()
        UI.applyPreset("hardcore")
        F.Engine.notify("saved")
        UI.refresh()
    end)
    add("shopQueue", "Shop queued materials", 170, function()
        local n = F.Advisor.shopQueue()
        F.Engine.notify(n > 0 and "craft_saved" or "craft_nothing")
    end)
    add("clearQueue", "Clear queue", 100, function()
        F.Advisor.clearQueue()
        UI.refresh()
    end)
    -- Gathering
    for _, g in ipairs(F.Advisor.GATHER_ORDER) do
        add("gather_" .. g, GROUP[g], 90, function()
            UI.advisorGather = g
            UI.refresh()
        end)
    end
    -- Warehouse
    add("stock_chars", "Characters", 100, function()
        UI.advisorStock = "chars"
        UI.refresh()
    end)
    add("stock_merchants", "Merchants", 100, function()
        UI.advisorStock = "merchants"
        UI.refresh()
    end)
end

-- Places the buttons of the view shown, left to right along the footer's bottom.
local function showButtons(ids)
    for _, b in pairs(UI.advisorButtons) do
        b:Hide()
    end
    local prev
    for _, id in ipairs(ids) do
        local b = UI.advisorButtons[id]
        b:ClearAllPoints()
        if prev then
            b:SetPoint("LEFT", prev, "RIGHT", 4, 0)
        else
            b:SetPoint("BOTTOMLEFT", UI.advisorText:GetParent(), "BOTTOMLEFT", 6, 4)
        end
        b:Show()
        prev = b
    end
end

local refresh = {}

function refresh.plan(t)
    local A = F.Advisor
    local rows = {}
    for _, a in ipairs(A.plan()) do
        rows[#rows + 1] = a
    end
    for _, f in ipairs(A.fastDeals(3)) do
        rows[#rows + 1] = { id = "fast", fast = f }
    end
    fillRows(t, rows, function(r, a)
        r.icon:SetTexture(nil)
        r.action, r.fastKey = a.id, nil
        if a.id == "fast" then
            local d = a.fast.deal
            local item = U.parseKey(d.key)
            r.icon:SetTexture(item and icon(item.id) or 134400)
            r.fastKey = d.key
            r.name:SetText(string.format(L("Quick turnover: %s"), d.link or d.name or d.key))
            r.cols[1]:SetText(money(d.profit))
            r.cols[2]:SetText(a.fast.days and string.format("%.1f %s", a.fast.days, L("days")) or "-")
            r.cols[3]:SetText(string.format(L("%d%% a day"), math.floor(math.min(a.fast.turnover, 99) * 100 + 0.5)))
            return
        end
        r.name:SetText(string.format(L(ACTION[a.id]), a.count))
        r.cols[1]:SetText(a.gold and money(a.gold) or "?")
        r.cols[2]:SetText(string.format("%.0f", a.minutes))
        r.cols[3]:SetText(a.gold and money(a.gold / a.minutes) or "-")
    end)
    t.empty:SetText(L("Nothing to do right now: scan the auction house or check your items."))
    t.empty:SetShown(#rows == 0)
    local cap = A.capital()
    local lines = {
        string.format(
            L("Money: %s on hand, %s in stock (%d%% of all)."),
            money(cap.cash),
            money(cap.stock),
            UI.pct(cap.stockShare)
        ),
        UI.C.soft .. L(MODE[A.mode(cap.total)]) .. "|r",
    }
    local found, stats, bought, share = A.sniperRate()
    if found then
        lines[#lines + 1] = string.format(
            L("Sniper: found %s an hour; you bought %d of %d (%s an hour)."),
            money(found),
            stats.bought,
            stats.found,
            money(bought)
        )
    else
        lines[#lines + 1] = L("Sniper: no measurement yet (it counts after 10 minutes of running).")
    end
    local hourly = A.goldPerHour(7)
    local tail = hourly and string.format(L("At the auction house: %s an hour (7 days)."), money(hourly)) or ""
    local holidays = A.holidays()
    if holidays[1] then
        tail = tail .. " " .. string.format(L("Holiday soon: %s (in %d days)."), holidays[1].title, holidays[1].day)
    end
    local queue = A.queue()
    if queue[1] then
        local missing = 0
        for _, q in ipairs(queue) do
            missing = missing + #q.missing
        end
        tail = tail .. " " .. string.format(L("Queued crafts: %d, materials missing: %d."), #queue, missing)
    end
    lines[#lines + 1] = tail
    UI.advisorText:SetText(table.concat(lines, "\n"))
    local ids = { "sniper", "adaptive" }
    UI.advisorButtons.sniper:SetText(L(F.db.settings.sniper and "Sniper: ON" or "Sniper: OFF"))
    UI.advisorButtons.adaptive:SetText(
        L(F.db.settings.adaptivePrice and "Learning prices: ON" or "Learning prices: OFF")
    )
    if A.hardcore() then
        ids[#ids + 1] = "hardcore"
    end
    if queue[1] then
        ids[#ids + 1] = "shopQueue"
        ids[#ids + 1] = "clearQueue"
    end
    showButtons(ids)
    return share
end

function refresh.positions(t)
    local all = F.Advisor.positions()
    local list = t.sort(all, function(e, column)
        return ({ e.name, e.qty, e.unit, e.exit, e.result, e.days, VERDICT[e.verdict] })[column]
    end)
    local loss, now = 0, 0
    for _, e in ipairs(all) do
        now = now + (e.net and e.net * e.qty or 0)
        if e.verdict == "sell_now" then
            loss = loss + 1
        end
    end
    fillRows(t, list, function(r, e)
        local item = U.parseKey(e.key)
        r.key = e.key
        r.icon:SetTexture(item and icon(item.id) or 134400)
        r.name:SetText(e.name)
        r.cols[1]:SetText(e.qty)
        r.cols[2]:SetText(money(e.unit))
        r.cols[3]:SetText(money(e.exit))
        r.cols[4]:SetText(signed(e.result))
        r.cols[5]:SetText(e.days and string.format("%.1f", e.days) or "-")
        local v = L(VERDICT[e.verdict])
        r.cols[6]:SetText(e.verdict == "sell_now" and UI.C.bad .. v .. "|r" or v)
    end)
    t.empty:SetText(L("No stock bought for resale."))
    t.empty:SetShown(#all == 0)
    local cap = F.Advisor.capital()
    UI.advisorText:SetText(
        string.format(
            L("Stock: %s at cost; it brings %s at today's prices. %d to sell now."),
            money(cap.stock),
            money(now),
            loss
        )
            .. "\n"
            .. UI.C.soft
            .. L(
                "Sell now: it sells below its cost and slowly, or nothing of it sold for 3 days. Money held in stock that does not sell earns nothing; the same gold turned over each day earns every day."
            )
            .. "|r"
    )
    showButtons({})
end

function refresh.gather(t)
    local g = UI.advisorGather
    local all = F.Advisor.gathering(g)
    local list = t.sort(all, function(e, column)
        return ({ e.name, e.usual, e.perDay, e.market, e.have, e.long })[column]
    end)
    fillRows(t, list, function(r, e)
        r.key = e.key
        r.icon:SetTexture(icon(e.id))
        r.name:SetText(e.name)
        r.cols[1]:SetText(money(e.usual))
        r.cols[2]:SetText(e.perDay and string.format("%.0f", e.perDay) or "-")
        r.cols[3]:SetText(money(e.market))
        r.cols[4]:SetText(e.have > 0 and e.have or "-")
        r.cols[5]:SetText(money(e.long))
    end)
    t.empty:SetText(L("No prices of these materials yet: a full scan gives them."))
    t.empty:SetShown(#all == 0)
    local lines = { string.format(L("%s: what the market pays for, most gold a day first."), L(GROUP[g])) }
    for i, p in ipairs(F.Advisor.processing(g)) do
        if i > 3 then
            break
        end
        lines[#lines + 1] = string.format(
            L("%s: %s%d%% against selling the materials (%s)."),
            p.name,
            p.gain >= 0 and "+" or "",
            UI.pct(p.gain),
            L(p.gain > 0.1 and "craft it" or "sell the materials")
        )
    end
    UI.advisorText:SetText(table.concat(lines, "\n"))
    local ids = {}
    for _, name in ipairs(F.Advisor.GATHER_ORDER) do
        ids[#ids + 1] = "gather_" .. name
        UI.advisorButtons["gather_" .. name]:SetEnabled(name ~= g)
    end
    showButtons(ids)
end

function refresh.houses(t)
    local all, scopes = F.Advisor.houses()
    local list = t.sort(all, function(e, column)
        return ({ e.name, e.from, e.buy, e.to, e.sell, e.gain, e.perDay })[column]
    end)
    fillRows(t, list, function(r, e)
        local item = U.parseKey(e.key)
        r.key = e.key
        r.icon:SetTexture(item and icon(item.id) or 134400)
        r.name:SetText(e.name)
        r.cols[1]:SetText(houseName(e.from))
        r.cols[2]:SetText(money(e.buy))
        r.cols[3]:SetText(houseName(e.to))
        r.cols[4]:SetText(money(e.sell))
        r.cols[5]:SetText(UI.pctText(e.gain))
        r.cols[6]:SetText(string.format("%.0f", e.perDay))
    end)
    t.empty:SetText(
        scopes < 2
                and L(
                    "Only one auction house of this realm is scanned. Scan another (the neutral one in a goblin town) to compare."
                )
            or L("No item is cheap in one house and selling in another by 20% or more.")
    )
    t.empty:SetShown(#all == 0)
    UI.advisorText:SetText(
        string.format(L("Houses scanned on this realm: %d."), scopes)
            .. "\n"
            .. UI.C.soft
            .. L(
                "A faction house and the neutral one can be used by one character: buy in one, carry it, post in the other. The neutral house takes 15%, a faction house 5%."
            )
            .. "|r"
    )
    showButtons({})
end

function refresh.rivals(t)
    local all = F.Advisor.rivals()
    local list = t.sort(all, function(e, column)
        return ({ e.name, e.under, e.cheapest, e.items, e.at, e.avoid and 1 or 0 })[column]
    end)
    fillRows(t, list, function(r, e)
        r.icon:SetTexture(nil)
        r.name:SetText(e.name)
        r.cols[1]:SetText(e.under)
        r.cols[2]:SetText(e.cheapest)
        r.cols[3]:SetText(e.items)
        r.cols[4]:SetText(ago(e.at))
        r.cols[5]:SetText(e.avoid and UI.C.warn .. L("Do not fight") .. "|r" or L("Fine"))
    end)
    t.empty:SetText(L("No seller seen yet: Check prices on My items or My auctions names the cheapest seller."))
    t.empty:SetShown(#all == 0)
    UI.advisorText:SetText(
        UI.C.soft
            .. L(
                "Full scans do not name sellers; a price check of your item does. A seller who undercut you 5 times or more answers every repost: each repost costs a deposit and only lowers the price. Hold the item, sell it elsewhere, or take another item."
            )
            .. "|r"
    )
    showButtons({})
end

function refresh.chars(t)
    local all = F.Advisor.warehouse()
    local list = t.sort(all, function(e, column)
        return ({ e.name, nil, e.total, e.value })[column]
    end)
    fillRows(t, list, function(r, e)
        r.key = e.key
        r.icon:SetTexture(icon(e.id))
        r.name:SetText(e.name)
        local parts = {}
        for who, n in pairs(e.owners) do
            parts[#parts + 1] = who .. " " .. n
        end
        table.sort(parts)
        r.cols[1]:SetText(table.concat(parts, ", "))
        r.cols[2]:SetText(e.total)
        r.cols[3]:SetText(money(e.value))
    end)
    t.empty:SetText(L("Nothing recorded yet: each character's bags are read as they change, the bank when it opens."))
    t.empty:SetShown(#all == 0)
end

function refresh.merchants(t)
    local all = F.Advisor.limited()
    local list = t.sort(all, function(e, column)
        return ({ e.name, e.npc, e.zone, e.price, e.visit })[column]
    end)
    fillRows(t, list, function(r, e)
        r.key = e.key
        r.icon:SetTexture(icon(e.id))
        r.name:SetText(e.name)
        r.cols[1]:SetText(e.npc or "-")
        r.cols[2]:SetText(e.zone or "-")
        r.cols[3]:SetText(money(e.price))
        r.cols[4]:SetText(signed(e.visit))
    end)
    t.empty:SetText(L("No merchant with limited stock seen yet: open a merchant's window to record it."))
    t.empty:SetShown(#all == 0)
end

function UI.refreshAdvisor()
    if not UI.advisorTables then
        return
    end
    local view = UI.advisorView or "plan"
    local name = view
    if view == "stock" then
        name = UI.advisorStock
    end
    for key, t in pairs(UI.advisorTables) do
        t.show(key == name)
    end
    local t = UI.advisorTables[name]
    if not t or not refresh[name] then
        return
    end
    refresh[name](t)
    if view == "stock" then
        UI.advisorText:SetText(
            UI.C.soft
                .. L(
                    "Characters: every item your characters of this realm hold. Merchants: items sold a few at a time, and what a visit brings on the auction house."
                )
                .. "|r"
        )
        UI.advisorButtons.stock_chars:SetEnabled(name ~= "chars")
        UI.advisorButtons.stock_merchants:SetEnabled(name ~= "merchants")
        showButtons({ "stock_chars", "stock_merchants" })
    end
end
