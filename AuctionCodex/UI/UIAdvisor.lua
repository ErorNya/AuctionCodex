-- Auction Codex window: the Advisor pages (F.Advisor): Plan, Stock review, Gathering, Houses, Rivals
-- and Warehouse. One page with six views (advisor:<view>), each its own table and footer; the
-- figures come from F.Advisor, which never touches the window. Locals of the earlier UI files come
-- through UI.shared.
local UI = AuctionCodex.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local button = S.button
local icon = S.icon
local table_ = S.table_
local text = S.text
local nameOf = S.nameOf

UI.advisorView = "plan"
UI.advisorGather = "mining"
UI.advisorStock = "chars"

local VIEWS = {
    plan = {
        { "Name", nil, nil, "What to do now, the most gold a minute first. Click a row to go there." },
        {
            "Gold",
            110,
            nil,
            "What you gain: profit for buying, what the auction house pays above a merchant for posting, the merchant's money for junk.",
        },
        { "Minutes", 164.9, nil, "About how long it takes." },
        { "Per minute", 203.3, nil, "Gold a minute; for a quick turnover, its return a day." },
    },
    positions = {
        { "Name", nil, nil, "Stock you bought and have not sold." },
        { "Qty", 91.2, nil, "Units held." },
        { "Cost each", 94.8, nil, "What one unit cost you." },
        {
            "Sells at",
            80,
            nil,
            "The price My items would post at. Orange: the market is below your minimum, shown is what buyers pay now.",
        },
        { "Result", 169.2, nil, "What all of it brings at that price after the cut, less what it cost." },
        { "Days", 105.2, nil, "Days the market needs to take all of it (Est./day)." },
        { "Do", 96, "LEFT", "Sell now, wait, hold, or take it to a merchant." },
    },
    gather = {
        { "Name", nil, nil, "Materials of the profession chosen below." },
        { "Price", 113.7, nil, "The usual price of one unit." },
        { "Est./day", 153.5, nil, "Units the market takes a day." },
        {
            "Market a day",
            176.7,
            nil,
            "Gold a day the market pays for it: more than it is worth to gather is not sold.",
        },
        { "You have", 153.5, nil, "Units in your bags, bank and mail." },
        { "Long price", 171.5, nil, "The price over the last weeks (30-day average)." },
    },
    houses = {
        { "Name", nil, nil, "Items cheap in one auction house of the realm that sell in another." },
        { "Buy in", 70, "LEFT", "The house to buy in." },
        { "Price", 72, nil, "The cheapest price seen there." },
        { "Sell in", 70, "LEFT", "The house to sell in." },
        { "Sells at", 72, nil, "The usual price there (its cut is taken off the gain)." },
        { "Gain", 50, nil, "Return after that house's cut." },
        { "Est./day", 64, nil, "Units the house you sell in takes a day." },
        {
            "Carry",
            56,
            dataOnly = true,
            nil,
            "How many to take: what that house sells in half a day to a day, less what is already listed there.",
        },
        { "Seen", 70, nil, "How long ago the buy price was seen. Grey: more than a day ago, it may be gone." },
    },
    rivals = {
        { "Name", nil, nil, "Sellers who were the cheapest when you checked the price of your items." },
        { "Your item", 146, "LEFT", "Your item they were last cheapest on; +N: how many more." },
        { "Undercut you", 172.1, nil, "Times their lot was under your last price in the last 7 days." },
        { "Cheapest", 151.3, nil, "Times they were the cheapest seller of your items." },
        { "Last seen", 164.4, nil, "When they were last the cheapest." },
        { "Advice", 116.6, "LEFT", "Whether to fight them for the price." },
    },
    chars = {
        { "Name", nil, nil, "What your characters of this realm hold, in bags, bank and mail." },
        { "Characters", 322, nil, "Which character holds it; with several, how many each." },
        { "Units", 203.2, nil, "All of them together." },
        { "Value", 194.6, nil, "At the usual price." },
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
    goodday = "Good day to sell (%d)",
}
local GOTO = {
    buy = "deals:all",
    post = "sell",
    undercut = "undercuts",
    liquidate = "advisor:positions",
    craft = "crafting",
    goodday = "sell",
    total = "deals:all",
    siteplan = "deals:shop",
    siteitem = "deals:shop",
}

-- The picture of each action of the plan.
local ACTION_ICON = {
    buy = "guide-coins",
    post = "guide-post",
    vendor = "guide-bag",
    undercut = "guide-clock",
    liquidate = "guide-coins",
    craft = "guide-craft",
    sniper = "guide-target",
    goodday = "guide-calendar",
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

local function sellsIn(days)
    if not U.finite(days) then
        return "-"
    elseif days <= 0 then
        return L("at once")
    elseif days < 1 then
        return string.format(L("%d h"), math.max(1, math.floor(days * 24 + 0.5)))
    end
    return string.format("%.1f %s", days, L("days"))
end

-- Profit against cost: "+35%", and from ten times the money on, "x12".
local function returnText(ratio)
    if ratio >= 9 then
        return "x" .. math.floor(ratio + 1.5)
    end
    return "+" .. math.floor(ratio * 100 + 0.5) .. "%"
end

local function houseName(scope)
    local side = tostring(scope):match("%-(%a+)$")
    return L(side or tostring(scope))
end

-- Fills the rows of a table from `list` with `fill(row, entry)`; the rest are hidden.
local function fillRows(t, list, fill)
    t.count = t.total or #list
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

-- As the model's Advisor pages: the view's table in its card, the view's advice in a card under it,
-- and the button row (Reset figures and the view's own buttons) at the bottom.
UI.ADVISOR_NOTE = 60
function UI.createAdvisor(p)
    local list = UI.pageList(p, 0, false, UI.PAGE_ROW + UI.PAGE_GAP + UI.ADVISOR_NOTE)
    UI.advisorPage, UI.advisorList = p, list
    UI.advisorTables = {}
    for name, columns in pairs(VIEWS) do
        local t = table_(list, columns, 13, function(row)
            if row.action and GOTO[row.action] then
                UI.show(GOTO[row.action])
            elseif row.action == "sniper" then
                F.Deals.setSniper(true)
                F.Advisor.cache.plan = nil
                UI.refresh()
            elseif row.action == "vendor" then
                F.Engine.notify("open_merchant")
                UI.refresh()
            elseif type(row.stockKey) == "string" then
                UI.sellStock(row.stockKey)
            elseif row.fastKey then
                local key = row.fastKey
                UI.show("deals:all")
                UI.revealDeal = key -- the list scrolls to it
                UI.selectDeal(key) -- as a click on its row: selected and checked
            end
        end, nil, UI.PAGE_SIZE)
        t.show(false)
        UI.advisorTables[name] = t
    end
    -- A plan row names what it is made of.
    UI.advisorTables.plan.rowTooltip = function(row)
        if row.action == "header" then
            return true
        end
        local items = row.items
        if type(items) ~= "table" or not items[1] then
            return false
        end
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetText(row.name:GetText() or "", 1, 1, 1)
        for i = 1, math.min(5, #items) do
            local e = items[i]
            local value = e.note or e.gold and money(e.gold) or e.count and ("x" .. e.count) or ""
            UI.tipPair(GameTooltip, e.name, value, 1, 0.82, 0)
        end
        if #items > 5 then
            GameTooltip:AddLine(string.format(L("and %d more"), #items - 5), 0.7, 0.7, 0.7)
        end
        UI.tipShow(GameTooltip)
        return true
    end
    -- A house row tells what carrying it takes.
    UI.advisorTables.houses.rowTooltip = function(row)
        local e = row.house
        if type(e) ~= "table" then
            return false
        end
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetText(row.name:GetText() or "", 1, 1, 1)
        UI.tipPair(GameTooltip, L("Listed there"), tostring(e.listed or "?"), 1, 0.82, 0)
        UI.tipPair(GameTooltip, L("Bag slots for the most"), tostring(e.slots), 1, 0.82, 0)
        UI.tipPair(GameTooltip, L("Cost of the most"), money(e.buy * e.carryMost), 1, 0.82, 0)
        UI.tipShow(GameTooltip)
        return true
    end
    -- A rival's row names every item of yours they sell.
    UI.advisorTables.rivals.rowTooltip = function(row)
        local e = row.rival
        if type(e) ~= "table" then
            return false
        end
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetText(e.name, 1, 1, 1)
        for i = 1, math.min(8, #e.keys) do
            GameTooltip:AddLine(nameOf(e.keys[i]), 1, 1, 1)
        end
        if #e.keys > 8 then
            GameTooltip:AddLine(string.format(L("and %d more"), #e.keys - 8), 0.7, 0.7, 0.7)
        end
        GameTooltip:AddLine(L("Click: open the item on My items."), 0.5, 0.8, 1)
        UI.tipShow(GameTooltip)
        return true
    end
    local bar = CreateFrame("Frame", nil, p)
    bar:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, UI.PAGE_ROW + UI.PAGE_GAP)
    bar:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, UI.PAGE_ROW + UI.PAGE_GAP)
    bar:SetHeight(UI.ADVISOR_NOTE)
    UI.theme.panel(bar, UI.theme.rgb.panel, UI.theme.rgb.hair)
    UI.advisorNote = bar
    UI.advisorText = text(bar, "GameFontHighlightSmall")
    UI.advisorText:SetPoint("TOPLEFT", bar, "TOPLEFT", 12, -8)
    UI.advisorText:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -12, 6)
    UI.advisorText:SetJustifyH("LEFT")
    UI.advisorText:SetJustifyV("TOP")
    UI.advisorText:SetSpacing(3)
    UI.advisorButtons = {}
    local function add(id, label, width, onClick)
        local b = button(p, label, width, onClick)
        b:Hide()
        UI.advisorButtons[id] = b
        return b
    end
    -- Plan
    -- Keep the short action list legible. Open the full basket, capital
    -- summary and expected gold without leaving the selected house.
    add("details", "Plan details", 135, function()
        UI.planExpanded = not UI.planExpanded
        UI.advisorTables.plan.offset = 0
        UI.refresh()
    end)
    add("sellers", "Ignore seller", 154, function()
        local names = {}
        for _, rival in ipairs(F.Advisor.rivals()) do
            names[#names + 1] = rival.name
        end
        UI.showSellers(names)
    end)
    UI.advisorReset = button(p, "Reset figures", 100, function()
        F.Advisor.resetSniper()
        UI.refresh()
    end)
    UI.tip(
        UI.advisorReset,
        nil,
        "Forgets what the sniper found and what you bought of it, and starts measuring again.",
        "ANCHOR_TOP"
    )
    add("sniper", "Sniper: OFF", 96, function()
        F.Deals.setSniper(not F.db.settings.sniper)
        F.Advisor.cache.plan = nil
        UI.refresh()
    end)
    add("adaptive", "Learning prices: OFF", 150, function()
        F.db.settings.adaptivePrice = not F.db.settings.adaptivePrice
        UI.refresh()
    end)
    add("hardcore", "Hardcore limits", 110, function()
        UI.applyPreset("hardcore")
        F.Engine.notify("saved")
        UI.refresh()
    end)
    add("shopQueue", "Shop queued materials", 160, function()
        local n = F.Advisor.shopQueue()
        F.Engine.notify(n > 0 and "craft_saved" or "craft_nothing")
    end)
    add("clearQueue", "Clear queue", 90, function()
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

-- Places the buttons of the view shown on the page's button row: Reset figures first (where the
-- view has it, as in the model), then the view's own, left to right.
local function showButtons(ids)
    for _, b in pairs(UI.advisorButtons) do
        b:Hide()
    end
    local row = {}
    if UI.advisorReset:IsShown() then
        row[1] = UI.advisorReset
    end
    for _, id in ipairs(ids) do
        local b = UI.advisorButtons[id]
        b:Show()
        row[#row + 1] = b
    end
    UI.buttonRow(UI.advisorPage, row)
    if UI.advisorView == "gather" or UI.advisorView == "stock" then
        for _, b in ipairs(row) do
            UI.theme.variant(b, "filter", true)
        end
    end
    if row[1] and UI.advisorList.footerHeight > 0 then
        -- Empty markets still need their filters. Place the whole linked
        -- button row inside the unused part of the list.
        row[1]:SetPoint("BOTTOMLEFT", UI.advisorList, "BOTTOMLEFT", 12, 8)
    end
end

-- Reserve the right amount of room before t.sort fits the visible rows.
-- Gathering and Warehouse keep their filter buttons even when empty.
local advisorGap = 12 * 787 / 960
local function advisorRows(t, entries, value, noteHeight)
    local view = UI.advisorView
    local filters = view == "gather" or view == "stock"
    local inset = filters and #entries == 0 and t ~= UI.advisorTables.merchants
    UI.advisorList.footerHeight = inset and UI.PAGE_ROW + 16 or 0
    local bottom = (view == "plan" or (filters and not inset)) and UI.PAGE_ROW + advisorGap or 0
    local note = #entries > 0 or view == "plan" or view == "positions" or t == UI.advisorTables.merchants
    if view == "plan" and t.brief then
        note = false
    end
    if note then
        local height = noteHeight or UI.ADVISOR_NOTE
        UI.advisorNote:SetHeight(height)
        UI.advisorNote:SetPoint("BOTTOMLEFT", UI.advisorPage, "BOTTOMLEFT", 0, bottom)
        UI.advisorNote:SetPoint("BOTTOMRIGHT", UI.advisorPage, "BOTTOMRIGHT", 0, bottom)
        bottom = bottom + height + advisorGap
    end
    UI.advisorList:SetPoint("BOTTOMRIGHT", UI.advisorPage, "BOTTOMRIGHT", 0, math.max(advisorGap, bottom))
    return value and t.sort(entries, value) or t.window(entries)
end

local refresh = {}
local planWidths = { [2] = 0, [3] = 164.9, [4] = 211.8 }

function refresh.plan(t)
    local A = F.Advisor
    local rows = {}
    for _, a in ipairs(A.shownPlan()) do
        rows[#rows + 1] = a
    end
    -- The Plan chip counts its actions alone, not the best buys and plans under them.
    UI.advisorPlanCount = #rows
    -- Keep imported plans, active production queues and hardcore controls
    -- in view. They need the extra amount column and the full action row.
    local plans, queue = F.Plans.list(F.Engine.scope()), A.queue()
    local optional = not (plans[1] or queue[1] or A.hardcore()) and #rows > 0
    t.brief = optional and not UI.planExpanded
    t.columnWidths(t.brief and planWidths or nil)
    local basket = not t.brief and A.basket()
    if basket and basket.deals[1] then
        rows[#rows + 1] = { id = "header" }
        local all = {}
        for i, f in ipairs(basket.deals) do
            if i <= 5 then
                rows[#rows + 1] = { id = "fast", fast = f }
            end
            all[i] = { name = nameOf(f.deal.key, f.deal.link), gold = f.gain }
        end
        rows[#rows + 1] = { id = "total", items = all, basket = basket }
    end
    -- The site's plans for this auction house (F.Plans), with what is left to buy of each item.
    for _, p in ipairs(plans) do
        rows[#rows + 1] = { id = "siteplan", plan = p }
        for _, row in ipairs(p.items) do
            if tonumber(row.item) then
                rows[#rows + 1] = { id = "siteitem", plan = p, row = row, left = F.Plans.left(p, row) }
            end
        end
    end
    fillRows(t, advisorRows(t, rows), function(r, a)
        r.icon:SetTexture(nil)
        r.action, r.fastKey, r.items = a.id, nil, a.items
        if a.id == "header" then
            -- These deals are counted in days and return, not in minutes: their own column names.
            r.name:SetText(UI.C.gold .. L("Best buys for your gold") .. "|r")
            r.cols[1]:SetText(UI.C.gold .. L("Expected") .. "|r")
            r.cols[2]:SetText(UI.C.gold .. L("Sells in") .. "|r")
            r.cols[3]:SetText(UI.C.gold .. L("Return") .. "|r")
        elseif a.id == "siteplan" then
            r.name:SetText(UI.C.gold .. string.format(L("Site plan: %s"), tostring(a.plan.title or a.plan.id)) .. "|r")
            r.cols[1]:SetText(UI.C.gold .. L("Buy up to") .. "|r")
            r.cols[2]:SetText(UI.C.gold .. L("Left") .. "|r")
            r.cols[3]:SetText(UI.C.gold .. L("Sell at") .. "|r")
        elseif a.id == "siteitem" then
            local id, row = tonumber(a.row.item), a.row
            r.icon:SetTexture(icon(id) or 134400)
            r.name:SetText(nameOf("i:" .. id))
            r.cols[1]:SetText(money(tonumber(row.max)))
            local want = tonumber(row.quantity)
            r.cols[2]:SetText(
                a.left == nil and "-"
                    or a.left == 0 and (UI.C.good .. L("done") .. "|r")
                    or string.format("%d / %d", a.left, want)
            )
            r.cols[3]:SetText(row.action == "buy_and_vendor" and L("merchant") or money(tonumber(row.target)))
        elseif a.id == "fast" then
            local d = a.fast.deal
            local item = U.parseKey(d.key)
            r.icon:SetTexture(item and icon(item.id) or 134400)
            r.fastKey = d.key
            r.name:SetText(nameOf(d.key, d.link))
            r.cols[1]:SetText(signed(a.fast.gain))
            r.cols[2]:SetText(sellsIn(a.fast.days))
            r.cols[3]:SetText(returnText(a.fast.gain / d.cost))
        elseif a.id == "total" then
            local b = a.basket
            r.name:SetText(UI.C.gold .. string.format(L("In all: %d deals for %s"), #b.deals, money(b.cost)) .. "|r")
            r.cols[1]:SetText(signed(b.gain))
            r.cols[2]:SetText("")
            r.cols[3]:SetText(returnText(b.gain / b.cost))
        else
            UI.theme.asset(r.icon, ACTION_ICON[a.id] or "guide-coins")
            r.name:SetText("|cff76c74d" .. string.format(L(ACTION[a.id]), a.count) .. "|r")
            r.cols[1]:SetText(a.gold and signed(a.gold) or "-")
            r.cols[2]:SetText(a.minutes < 1 and "<1" or string.format("%.0f", a.minutes))
            r.cols[3]:SetText(a.gold and money(a.gold / a.minutes) or "-")
        end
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
    local tail = hourly and string.format(L("At the auction house: %s an hour (7 days)."), signed(hourly)) or ""
    local holidays = A.holidays()
    local holiday = holidays[1]
    if holiday then
        tail = tail
            .. " "
            .. (
                holiday.day == 0 and string.format(L("Holiday today: %s."), holiday.title)
                or string.format(L("Holiday soon: %s (in %d days)."), holiday.title, holiday.day)
            )
    end
    if queue[1] then
        local missing = 0
        for _, q in ipairs(queue) do
            missing = missing + #q.missing
        end
        tail = tail .. " " .. string.format(L("Queued crafts: %d, materials missing: %d."), #queue, missing)
    end
    lines[#lines + 1] = tail
    for i, line in ipairs(lines) do
        if i ~= 2 then
            lines[i] = line:gsub("^([^:|]+:)", UI.C.gold .. "%1|r")
        end
    end
    UI.advisorText:SetText(table.concat(lines, "\n"))
    local ids = {}
    if optional then
        UI.advisorButtons.details:SetText(L(t.brief and "Plan details" or "Plan"))
        ids[#ids + 1] = "details"
    end
    ids[#ids + 1] = "sniper"
    ids[#ids + 1] = "adaptive"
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
    -- A hardcore realm with a craft queue fills the row.
    UI.advisorReset:SetShown(not (A.hardcore() and queue[1]))
    showButtons(ids)
    return share
end

function refresh.positions(t)
    local all = F.Advisor.positions()
    local loss, now = 0, 0
    for _, e in ipairs(all) do
        now = now + (e.net and e.net * e.qty or 0)
        if e.verdict == "sell_now" then
            loss = loss + 1
        end
    end
    local cap = F.Advisor.capital()
    local summary = string.format(
        L("Stock cost %s  •  Estimated net proceeds for priced items %s  •  Sell now %d"),
        money(cap.stock),
        money(now),
        loss
    )
    local advice =
        L("Sell now flags a loss with over 2 days to sell, or stock held 3+ days without a price or sales estimate.")
    -- Keep both lines visible, allowing more room for translations and
    -- large money totals that wrap in smaller windows.
    local label = UI.advisorText
    local width = tonumber((label:GetWidth())) or 0
    local height = UI.ADVISOR_NOTE
    if width > 0 and label.GetUnboundedStringWidth then
        local function lines(line)
            label:SetText(line)
            local w = label:GetUnboundedStringWidth()
            return w and math.max(1, math.ceil(w / width)) or 2
        end
        height = UI.PAGE_ROW + 14 * (lines(summary) + lines(advice) - 2)
    end
    label:SetText(summary .. "\n" .. UI.C.soft .. advice .. "|r")
    local list = advisorRows(t, all, function(e, column)
        return ({ nameOf(e.key, nil, e.name), e.qty, e.unit, e.exit, e.result, e.days, VERDICT[e.verdict] })[column]
    end, height)
    fillRows(t, list, function(r, e)
        local item = U.parseKey(e.key)
        r.key, r.stockKey = e.key, e.key
        r.icon:SetTexture(item and icon(item.id) or 134400)
        r.name:SetText(nameOf(e.key, nil, e.name))
        r.cols[1]:SetText(e.qty)
        r.cols[2]:SetText(money(e.unit))
        r.cols[3]:SetText(e.floored and UI.C.warn .. money(e.exit) .. "|r" or money(e.exit))
        r.cols[4]:SetText(signed(e.result))
        r.cols[5]:SetText(e.days and string.format("%.1f", e.days) or "-")
        local v = L(VERDICT[e.verdict])
        r.cols[6]:SetText(e.verdict == "sell_now" and UI.C.bad .. v .. "|r" or v)
    end)
    t.empty:SetText(L("No stock bought for resale."))
    t.empty:SetShown(#all == 0)
    showButtons({})
end

function refresh.gather(t)
    local g = UI.advisorGather
    local all = F.Advisor.gathering(g)
    local list = advisorRows(t, all, function(e, column)
        return ({ e.name, e.usual, e.perDay, e.market, e.have, e.long })[column]
    end)
    fillRows(t, list, function(r, e)
        r.key = e.key
        r.icon:SetTexture(icon(e.id))
        r.name:SetText(nameOf(e.key))
        r.cols[1]:SetText(money(e.usual))
        r.cols[2]:SetText(e.perDay and string.format("%.0f", e.perDay) or "-")
        r.cols[3]:SetText(money(e.market))
        r.cols[4]:SetText(e.have > 0 and e.have or "-")
        r.cols[5]:SetText(money(e.long))
    end)
    t.emptyHint(L("No prices of these materials yet: a full scan gives them."))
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
    local list = advisorRows(t, all, function(e, column)
        return ({ e.name, e.from, e.buy, e.to, e.sell, e.gain, e.perDay, e.carryMost, e.at })[column]
    end)
    fillRows(t, list, function(r, e)
        local item = U.parseKey(e.key)
        r.key = e.key
        r.icon:SetTexture(item and icon(item.id) or 134400)
        r.name:SetText(nameOf(e.key))
        r.cols[1]:SetText(houseName(e.from))
        r.cols[2]:SetText(e.fresh and money(e.buy) or UI.C.dim .. money(e.buy) .. "|r")
        r.cols[3]:SetText(houseName(e.to))
        r.cols[4]:SetText(money(e.sell))
        r.cols[5]:SetText(UI.pctText(e.gain))
        r.cols[6]:SetText(string.format("%.0f", e.perDay))
        r.house = e
        local carry = e.carryMost < 1 and "0"
            or e.carry < e.carryMost and e.carry .. "-" .. e.carryMost
            or tostring(e.carryMost)
        r.cols[7]:SetText(carry)
        r.cols[8]:SetText(e.fresh and ago(e.at) or UI.C.dim .. ago(e.at) .. "|r")
    end)
    t.emptyHint(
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
    local list = advisorRows(t, all, function(e, column)
        return ({
            e.name,
            e.keys[1] and nameOf(e.keys[1]),
            e.under,
            e.cheapest,
            e.at,
            e.avoid and 2 or e.under > 0 and 1 or 0,
        })[column]
    end)
    fillRows(t, list, function(r, e)
        local key = e.keys[1]
        local item = key and U.parseKey(key)
        r.icon:SetTexture(item and icon(item.id) or 134400)
        r.rival, r.stockKey = e, key
        r.name:SetText(e.name)
        local what = key and nameOf(key) or "-"
        r.cols[1]:SetText(e.items > 1 and (what .. " +" .. (e.items - 1)) or what)
        r.cols[2]:SetText(e.under > 0 and UI.C.bad .. e.under .. "|r" or UI.C.dim .. "0|r")
        r.cols[3]:SetText(e.cheapest)
        r.cols[4]:SetText(ago(e.at))
        r.cols[5]:SetText(
            e.avoid and UI.C.bad .. L("Do not fight") .. "|r"
                or e.under > 0 and UI.C.warn .. L("Watch") .. "|r"
                or UI.C.good .. L("Fine") .. "|r"
        )
    end)
    t.emptyHint(L("No seller seen yet: Check prices on My items or My auctions names the cheapest seller."))
    t.empty:SetShown(#all == 0)
    local avoid = 0
    for _, e in ipairs(all) do
        avoid = avoid + (e.avoid and 1 or 0)
    end
    UI.advisorText:SetText(
        UI.C.gold
            .. string.format(L("Sellers seen: %d, not worth fighting: %d."), #all, avoid)
            .. "|r\n"
            .. UI.C.soft
            .. L("Check prices on your items to see who is cheapest. Undercuts count only for items you have posted.")
            .. "\n"
            .. L("5 undercuts in 7 days: reposting only lowers the price. Hold the item or sell another.")
            .. "|r"
    )
    UI.advisorButtons.sellers:SetEnabled(#all > 0)
    showButtons({ "sellers" })
end

function refresh.chars(t)
    local all = F.Advisor.warehouse()
    local function holders(e)
        local names = {}
        for who in pairs(e.owners) do
            names[#names + 1] = who
        end
        table.sort(names)
        if #names > 1 then
            for i, who in ipairs(names) do
                names[i] = who .. " " .. e.owners[who]
            end
        end
        return table.concat(names, ", ")
    end
    local list = advisorRows(t, all, function(e, column)
        return ({ e.name, holders(e), e.total, e.value })[column]
    end)
    fillRows(t, list, function(r, e)
        r.key = e.key
        r.icon:SetTexture(icon(e.id))
        r.name:SetText(nameOf(e.key))
        r.cols[1]:SetText(holders(e))
        r.cols[2]:SetText(e.total)
        r.cols[3]:SetText(money(e.value))
    end)
    t.emptyHint(
        L("Nothing recorded yet: each character's bags are read as they change, the bank and the mail when they open.")
    )
    t.empty:SetShown(#all == 0)
end

function refresh.merchants(t)
    local all = F.Advisor.limited()
    local list = advisorRows(t, all, function(e, column)
        return ({ e.key and nameOf(e.key, nil, e.name) or e.name, e.npc, e.zone, e.price, e.visit })[column]
    end)
    fillRows(t, list, function(r, e)
        r.key = e.key
        r.icon:SetTexture(icon(e.id))
        r.name:SetText(e.key and nameOf(e.key, nil, e.name) or e.name)
        r.cols[1]:SetText(e.npc or "-")
        r.cols[2]:SetText(e.zone or "-")
        r.cols[3]:SetText(money(e.price))
        r.cols[4]:SetText(signed(e.visit))
    end)
    t.empty:SetText(L("No merchant with limited stock seen yet: open a merchant's window to record it."))
    t.empty:SetShown(#all == 0)
end

-- The warning on My items and Undercuts when a seller not worth fighting is the cheapest.
function UI.rivalLine(key)
    local name, under = F.Advisor.rivalOn(key)
    if not name then
        return nil
    end
    return UI.C.bad
        .. string.format(
            L(
                "%s undercut you %d times in 7 days and is the cheapest now: posting again will likely only lower the price."
            ),
            name,
            under
        )
        .. "|r"
end

function UI.refreshAdvisor()
    if not UI.advisorTables then
        return
    end
    local view = UI.advisorView or "plan"
    if view ~= "plan" then
        UI.advisorReset:Hide()
    end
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
    local stockReview = view == "positions"
    local bar, label = UI.advisorNote, UI.advisorText
    bar.codexBg:SetShown(not stockReview)
    for _, edge in ipairs(bar.codexEdge) do
        edge:SetShown(not stockReview)
    end
    label:SetFontObject(
        stockReview and UI.theme.text("CodexStockAdvice", 10, UI.theme.rgb.white)
            or UI.theme.fontObject("GameFontHighlightSmall")
    )
    label:SetSpacing(stockReview and 2 or 3)
    label:SetPoint("TOPLEFT", bar, "TOPLEFT", 12, stockReview and -3 or -8)
    label:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -12, stockReview and 3 or 6)
    refresh[name](t)
    -- Populate the other tabs once on entry to a new market. Reuse those
    -- counts on redraws, refreshing each view from its table as it is opened.
    local market = F.Engine.scope()
    if UI.advisorCountScope ~= market or not UI.advisorCounts then
        UI.advisorCounts = {}
        UI.advisorCountScope = market
        local A = F.Advisor
        local sources = {
            plan = A.shownPlan,
            positions = A.positions,
            houses = A.houses,
            rivals = A.rivals,
            gather = function()
                return A.gathering(UI.advisorGather)
            end,
            stock = UI.advisorStock == "merchants" and A.limited or A.warehouse,
        }
        for tab, read in pairs(sources) do
            if tab ~= view then
                local rows = read()
                UI.advisorCounts[tab] = #rows
            end
        end
    end
    UI.advisorCounts[view] = view == "plan" and UI.advisorPlanCount or t.count
    if UI.theme and UI.theme.chipCount then
        for v, n in pairs(UI.advisorCounts) do
            local row = UI.menuKids and UI.menuKids["advisor:" .. v]
            if row then
                UI.theme.chipCount(row, n)
            end
        end
        if UI.chips and UI.layoutChips then
            UI.layoutChips(UI.chips)
        end
    end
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
    -- The empty row carries the diagnostic on hover. Keep the whole card
    -- available for actual advice and any actions relevant to this view.
    local compact = t.count == 0 and t.emptyMessage ~= nil
    UI.advisorNote:SetShown(not compact and not t.brief)
    if compact then
        local detail = t.emptyMessage .. "\n" .. (UI.advisorText:GetText() or "")
        if detail ~= t.advisorDetail then
            UI.tip(t.empty, nil, detail, "ANCHOR_TOP")
            t.advisorDetail = detail
        end
    end
end
