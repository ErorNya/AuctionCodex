-- Forever Flip window: status line, refresh, Buy tab marks and the price history window.
-- Moved from UI.lua as it was and loaded after it (ForeverFlip.toc); locals of the
-- earlier UI files come through UI.shared.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local MESSAGES = S.MESSAGES
local text = S.text
local button = S.button
local nameOf = S.nameOf

-- Status
local PROGRESS = {
    scan_reading = "Reading auctions %d / %d",
    scan_recovering = "Loading item data for the remaining auctions %d / %d",
    scan_finishing = "Evaluating items %d / %d",
}

local BATCH_SCOPES = {
    ["deals:all"] = "All deals",
    ["deals:vendor"] = "Vendor deals",
    ["deals:flip"] = "Resale",
    ["deals:median"] = "Market reset",
    ["deals:shop"] = "Shopping deals",
    ["deals:disenchant"] = "Disenchant",
    sell = "Bags",
    auctions = "My auctions",
    undercuts = "Undercuts",
    shop = "Shopping list",
    bids = "Bids",
    mybids = "My bids",
    journal = "Journal",
    crafting = "Crafting",
    levelling = "Levelling",
    transfer = "Between houses",
}

-- A newer Forever Flip, from the helper's data (Raw.update): put before the idle status line, which
-- does not wrap and is cut at its end.
function UI.updateNote()
    local latest = F.Raw.update()
    return latest
            and ("|cff40ff40" .. string.format(L("Update %s available"), F.Util.brand(latest.version)) .. "|r • ")
        or ""
end

-- The long work running now, as a line and how far it is (0..1): the scan, the quick scan, a batch
-- of price checks, the checks of the player's own auctions. Nil when nothing runs. The tab's status
-- line and the simple window's progress bar both read these.
local function scanWork()
    local key, done, total = F.Scan.progress()
    if not key then
        if F.Scan.wanted then
            return L("Full scan queued · waiting for the current request"), 0
        end
        return nil
    end
    if key == "scan_waiting" then
        local seen = F.Scan.job.seen or 0
        if seen > 0 then
            return string.format(L("Receiving auctions · %d received · %d s elapsed"), seen, done), 0
        end
        return string.format(L("Full scan requested · waiting for server · %d s elapsed"), done), 0
    end
    local line = string.format(L(PROGRESS[key]), done, total)
    return line, total > 0 and done / total or 0
end

local function quickWork()
    local quickItems, quickFound, quickLeft = F.Sniper.quickProgress()
    if not quickItems then
        return nil
    end
    local line = quickLeft and string.format(L("Quick scan: %d found • checking, %d left"), quickFound, quickLeft)
        or string.format(L("Quick scan: %d items read • %d found"), quickItems, quickFound)
    local why = F.Sniper.quickPaused()
    if why then
        line = line .. " • " .. L(why)
    end
    return line, 0
end

local function batchWork()
    local done, total, active = F.Deals.batchProgress()
    if not active then
        return nil
    end
    local batch = F.Deals.batch
    local scope = batch.scope
    local line
    if batch.checkingLots then
        local first = batch.listingStart or 0
        done, total = done - first, total - first
        line = string.format(L("Checking listings %d/%d"), done, total)
    elseif batch.bulk then
        if batch.wide then
            line = string.format(L("Matching listings • %d results read"), batch.pre and batch.pre.count or 0)
        else
            done = math.max(done, batch.screened or 0)
            line = string.format(L("Checking prices %d/%d"), done, total)
        end
    else
        line = string.format(L("Checking %s: %d/%d"), L(BATCH_SCOPES[scope] or scope), done, total)
    end
    if F.Deals.batchPaused() then
        line = line .. " • " .. L("paused while you sell or use the game's own page")
    end
    return line, total > 0 and done / total or 0
end

local function ownedWork()
    local left = F.Trade.checksRemaining()
    if left <= 0 then
        return nil
    end
    local total = math.max(F.Trade.checkTotal or left, left)
    return string.format(L("Checking prices of your auctions: %d/%d"), total - left, total), (total - left) / total
end

function UI.common.workProgress(scan, batch)
    local checks = { scan, quickWork, batch, ownedWork }
    return function()
        for _, work in ipairs(checks) do
            local line, share = work()
            if line then
                return line, share
            end
        end
        return nil
    end
end

UI.runningWork = UI.common.workProgress(scanWork, batchWork)

local function quickOffered(cooldown)
    return (cooldown > 0 or not F.Compat.caps.fullScan) and F.Sniper.canQuick()
end

-- What the scan button says when no full scan runs; Simple mode's button says the same.
function UI.scanCaption()
    if F.Scan.wanted then
        return L("Cancel queued scan")
    end
    if F.Scan.busy() then
        return L("Stop scan")
    end
    local cooldown = math.floor(F.Scan.cooldown())
    local quickOffer = quickOffered(cooldown)
    return F.Scan.rebuilding() and L("Rebuilding sales statistics…")
        or F.Sniper.quick and L("Stop quick scan")
        or quickOffer and cooldown > 0 and string.format(
            L("Quick scan (full %d:%02d)"),
            math.floor(cooldown / 60),
            cooldown % 60
        )
        or quickOffer and L("Quick scan")
        or not F.Compat.caps.fullScan and L("No full scan")
        or cooldown > 0 and string.format(L("Full scan in %d:%02d"), math.floor(cooldown / 60), cooldown % 60)
        or L("Full scan")
end

-- Whether a press of the scan button does something now.
function UI.scanReady()
    if F.Scan.wanted then
        return true
    end
    local op = F.Trade.op
    if op and (op.state == "quote" or op.state == "quoted" or op.state == "awaiting") or F.Trade.postingNow() then
        return false
    end
    if F.Deals.foreground() and not F.Scan.blocking() then
        return false
    end
    if F.Scan.busy() then
        return true -- Stop scan
    end
    local cooldown = math.floor(F.Scan.cooldown())
    -- Pressable only when the scan would be sent (S.canStart runs Scan.start's checks).
    return (
        quickOffered(cooldown)
        or F.Sniper.quick ~= nil
        or cooldown == 0 and (F.Scan.canStart() or F.Scan.behindBackground())
    )
            and true
        or false
end

-- The model's scan: the scan button fills from the left with a light layer as the scan runs, and a
-- thin bar under the scan figures shows the same, or between scans the time left to the next full one.
function UI.paintScan()
    local share = 0
    if F.Scan.busy() then
        local _, s = scanWork()
        share = s or 0
    end
    local fill = UI.scanFill
    if fill then
        local w = tonumber((UI.scanButton:GetWidth())) or 0
        fill:SetWidth(math.max(1, w * share))
        fill:SetShown(share > 0)
    end
    local bar = UI.scanBar
    if bar then
        local wait = F.Scan.window()
        local left = F.Scan.busy() and share or math.max(0, math.min(1, F.Scan.cooldown() / wait))
        local w = bar.track:GetWidth() or 0
        bar.fill:SetWidth(math.max(1, w * left))
        bar.fill:SetShown(left > 0 and not bar.hidden)
    end
end

function UI.refreshStatus()
    UI.refreshHouse()
    UI.paintScan()
    UI.sniperButton:SetText(L(F.db.settings.sniper and "Sniper: ON" or "Sniper: OFF"))
    if UI.sniperBox then
        UI.sniperBox:SetChecked(F.db.settings.sniper)
    end
    UI.scanButton:SetEnabled(UI.scanReady())
    local batchDone, batchTotal, batchActive, batchFailed = F.Deals.batchProgress()
    if F.Deals.stoppingWork() then
        UI.bulkButton:SetText(L("Stop"))
        UI.bulkButton:SetEnabled(true)
    else
        -- During a full scan this reads Check all (pressable: the checks wait for the scan):
        -- Stop would end the scan the player is waiting for.
        UI.bulkButton:SetText(L("Check all"))
        UI.bulkButton:SetEnabled(
            F.AH.isOpen() and not F.Trade.busy() and not F.Scan.blocking() and UI.hasStatusTargets()
        )
    end
    local op = F.Trade.op
    if op and (op.state == "quote" or op.state == "quoted" or op.state == "awaiting") then
        UI.progress:SetValue(0)
        UI.status:SetText(
            op.state == "quoted" and L("Confirm") .. "  ·  " .. UI.quoteText(op)
                or op.state == "quote" and L("Asking the auction house for the price of the purchase...")
                or L("Buying: waiting for the auction house...")
        )
        return
    end
    if F.Trade.postingNow() then
        UI.progress:SetValue(0)
        UI.status:SetText(L(MESSAGES.post_sent))
        return
    end
    local foreground, active = F.Deals.foreground()
    if foreground and not F.Scan.blocking() then
        UI.progress:SetValue(0)
        UI.status:SetText(L(active and "checking..." or "queued"))
        return
    end
    local scanLine, scanShare = scanWork()
    if scanLine then
        UI.status:SetText(scanLine)
        UI.progress:SetValue(scanShare)
        -- The scan's own Stop: the button beside the progress offers it while a scan runs (Check
        -- all no longer does, since it means "check the page" during one). Its tooltip says so.
        UI.scanButton:SetText(UI.scanCaption())
        return
    end
    UI.progress:SetValue(0)
    -- While the full scan waits for the server's 15 minutes, the same button offers a quick scan
    -- (one browse of the whole house's lowest prices) and still shows when the full one is free.
    UI.scanButton:SetText(UI.scanCaption())
    local quickLine = quickWork()
    if quickLine then
        UI.status:SetText(quickLine)
        UI.progress:SetValue(0)
        return
    end
    local batch = F.Deals.batch
    if batchActive then
        local line, share = batchWork()
        UI.status:SetText(line)
        UI.progress:SetValue(share)
        return
    elseif batch and batchTotal > 0 and UI.completedBatch ~= batch then
        UI.completedBatch, UI.batchSummaryAt = batch, F.Engine.clock()
    end
    -- Check prices of My auctions: its progress belongs up here, with the other running work.
    local ownedLine, ownedShare = ownedWork()
    if ownedLine then
        UI.status:SetText(ownedLine)
        UI.progress:SetValue(ownedShare)
        return
    end
    local msg = F.Engine.message
    if msg and msg ~= "scan_done" and F.Engine.clock() - (F.Engine.messageAt or 0) < 20 then
        UI.status:SetText(L(MESSAGES[msg] or msg))
        return
    end
    if batch and UI.completedBatch == batch and F.Engine.clock() - (UI.batchSummaryAt or 0) < 20 then
        local summary = batch.bulk
                and string.format(
                    L("Verified %d • Price only %d • removed %d"),
                    batch.exact or 0,
                    batch.provisional or 0,
                    batch.settled or 0
                )
            or string.format(L("Checked %s: %d/%d"), L(BATCH_SCOPES[batch.scope] or batch.scope), batchDone, batchTotal)
        if batchFailed > 0 then
            -- Still unanswered after the automatic second try (the chat names them).
            summary = summary .. string.format(L(" (%d without an answer)"), batchFailed)
        end
        UI.status:SetText(summary)
        return
    end
    -- The same figure as the All chip and the menu's Deals badge (UI.dealCount).
    local checked, all = F.Deals.progress()
    if UI.dealCount then
        local count, _, verified = UI.dealCount("all")
        all, checked = count, verified or 0
    end
    local hot = F.Scan.hot and #F.Scan.hot or 0
    if UI.selected and F.Deals.pending(UI.selected) then
        UI.status:SetText(L(F.Deals.search and F.Deals.search.key == UI.selected and "checking..." or "queued"))
    elseif F.Sniper.paused() then
        UI.status:SetText(L(F.Sniper.paused()))
    elseif F.Sniper.active() and F.Sniper.rounds > 0 then
        UI.status:SetText(string.format(L("Deals: %d • checked: %d"), all, checked))
    elseif F.Scan.last and F.db.settings.sniper and hot > 0 then
        UI.status:SetText(
            string.format(
                L("Deals: %d • checked: %d • sniper watches %d items, %d checks"),
                all,
                checked,
                hot,
                F.Deals.snipes or 0
            )
        )
    elseif F.Deals.search then
        UI.status:SetText(string.format(L("Checking deals on the auction house: %d / %d"), checked, all))
    elseif F.Scan.last then
        UI.status:SetText(
            UI.updateNote()
                .. string.format(
                    L("Deals: %d • checked: %d • from the scan %s"),
                    all,
                    checked,
                    UI.age(F.Scan.last.at, true)
                )
        )
    else
        UI.status:SetText(UI.updateNote() .. L("Press Full scan to read the whole auction house."))
    end
end

-- The open auction house in short, and its colour as the model's faction dot: Alliance blue, Horde
-- red, neutral gold, the server's house of both factions (Retail) white.
local HOUSES = {
    Neutral = { "Neutral AH, 15% cut", "D6B04A" },
    Server = { "Server AH", "ECECF2" },
    Horde = { "Horde AH", "E0443A" },
    Alliance = { "Alliance AH", "4A7CF0" },
}
-- The house as the window's header names it: the side alone, its cut under it.
function UI.houseShort()
    local side = F.Engine.side()
    local name = HOUSES[side] and side or "Alliance"
    return L(name == "Server" and "Server AH" or name), math.floor((F.Market.CUT or 0.05) * 100 + 0.5)
end
function UI.houseName()
    local h = HOUSES[F.Engine.side()] or HOUSES.Alliance
    return L(h[1]), h[2]
end

-- The house name sits in the header row left of the gold, as the site's faction badge, and the
-- status line runs along the toolbar from the bulk button to the right edge.
function UI.placeHouse()
    local badge = UI.houseBadge
    if UI.housePlaced ~= "expert" then
        UI.housePlaced = "expert"
        -- The house is named in the window's header (UIWindow.lua), so the old badge stays hidden.
        badge:Hide()
        UI.status:ClearAllPoints()
        UI.status:SetPoint("LEFT", UI.bulkButton, "RIGHT", 12, 0)
        UI.status:SetPoint("RIGHT", UI.corner, "LEFT", 0, 0)
        UI.status:SetWordWrap(false)
    end
    if UI.expertWallet then
        -- The gold is in the window's header (UIWindow.lua).
        UI.expertWallet:Hide()
    end
end

function UI.refreshHouse()
    if UI.houseBadge then
        UI.placeHouse()
        local name, color = UI.houseName()
        UI.houseBadge:SetText("|cff" .. color .. name .. "|r")
    end
    if UI.win and UI.win.refreshHouse then
        UI.win.refreshHouse()
    end
    if UI.menuBadges then
        UI.menuBadges()
    end
end

-- The open auction house is named in the bottom bar (UI.houseName); the summary does not repeat it.
function UI.refreshSummary()
    UI.fitSummary()
    local last = F.Scan.last
    local s = last and last.stats or {}
    -- One short line per figure, so none wraps in the narrow menu.
    local figures = string.format(
        L("Scan: %s\nAuctions: %d\nItems: %d\nVendor price: %d\nBelow vendor: %d\nSales data: %d"),
        F.Scan.busy() and L("running…") or last and UI.age(last.at, true) or L("Not scanned"),
        last and last.total or 0,
        s.items or 0,
        s.vendorKnown or 0,
        s.belowVendor or 0,
        s.salesReady or 0
    )
    -- Thousands are grouped (402,427), as in the concept.
    figures = figures:gsub("%d%d%d%d+", function(digits)
        local grouped = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse()
        return (grouped:gsub("^,", ""))
    end)
    -- The blank line before the sniper's figures goes when the room is one line short: the sniper's
    -- state matters more than the gap.
    local sniper = UI.sniperSummary()
    local _, breaks = (figures .. sniper):gsub("\n", "")
    -- The themed summary draws that blank line as a short gap (UI.SUMMARY_GAP), so it costs less.
    local fits = UI.summaryLines and breaks + 1 <= UI.summaryLines
    if UI.summaryRows and UI.summaryRoom then
        fits = (breaks - 1) * UI.SUMMARY_STEP + UI.SUMMARY_GAP + UI.SUMMARY_TEXT <= UI.summaryRoom
    end
    if UI.summaryLines and not fits then
        sniper = sniper:gsub("^\n\n", "\n")
    end
    UI.summary:SetText(figures .. sniper)
end

-- Sniper figures for the summary on the left.
function UI.sniperSummary()
    if not F.db.settings.sniper then
        return "\n\n" .. L("Sniper: off")
    end
    if not F.Sniper.active() then
        return "\n\n" .. string.format(L("Sniper: %d checks"), F.Deals.snipes or 0)
    end
    if F.Sniper.paused() then
        return "\n\n" .. L(F.Sniper.paused())
    end
    return "\n\n"
        .. string.format(
            L("Sniper: %d rounds\nRead %d • found %d\nChecks: %d"),
            F.Sniper.rounds,
            F.Sniper.items,
            F.Sniper.found,
            F.Deals.snipes or 0
        )
end

function UI.refresh()
    local phase = F.Log.dev() and F.Log.ms()
    if UI.refreshHousePage then
        UI.refreshHousePage()
    end
    if UI.refreshSimple then
        UI.refreshSimple()
    end
    F.Log.uiTime("trading", phase, UI.section)
    local f = UI.frame
    if not f then
        return
    end
    -- IsVisible also counts the parents: the window keeps its own shown flag inside the auction
    -- house frame after the auction house closes, and a page nobody sees is not drawn (OnShow draws
    -- it when it comes back). Frames without a real IsVisible answer nil: IsShown is asked then.
    local visible = f.IsVisible and f:IsVisible()
    if visible == nil then
        visible = f:IsShown()
    end
    if not visible then
        return
    end
    F.Engine.urgent, F.Engine.dirty = false, false
    phase = phase and F.Log.ms()
    if UI.section == "transfer" then
        UI.refreshTransfer()
    elseif UI.section == "deals" then
        UI.refreshDeals()
    elseif UI.section == "shop" then
        UI.refreshShop()
    elseif UI.section == "bids" then
        UI.refreshBids()
    elseif UI.section == "mybids" then
        UI.refreshMyBids()
    elseif UI.section == "sell" then
        UI.refreshSell()
    elseif UI.section == "auctions" then
        UI.refreshAuctions()
    elseif UI.section == "undercuts" then
        UI.refreshUndercuts()
    elseif UI.section == "stats" then
        UI.refreshStats()
    elseif UI.section == "analytics" then
        UI.refreshAnalytics()
    elseif UI.section == "crafting" then
        UI.refreshCrafting()
    elseif UI.section == "levelling" then
        UI.refreshLevelling()
    elseif UI.section == "journal" then
        UI.refreshJournal()
    elseif UI.section == "advisor" then
        UI.refreshAdvisor()
    elseif UI.section == "settings" then
        if UI.settingsTab == "display" then
            UI.standardAuctionButton:SetEnabled(UI.canShowStandardAuction())
        elseif UI.settingsTab == "keys" then
            UI.refreshKeys()
        elseif UI.settingsTab == "share" then
            UI.refreshShare()
        elseif UI.settingsTab == "messages" then
            UI.refreshMessages()
        elseif UI.settingsTab == "developer" then
            UI.refreshDeveloper()
        end
    end
    F.Log.uiTime("page", phase, UI.section)
    -- Check all needs the current filter and sort, including the first time this page opens.
    phase = phase and F.Log.ms()
    UI.refreshStatus()
    UI.refreshSummary()
    F.Log.uiTime("toolbar", phase, UI.section)
end

-- Deals in the game's Buy tab
-- Rows of the game's browse results get a green mark when the item has a deal now, or when its
-- lowest price is at or below what the sniper would check. Only reads what the game shows.
-- A row is marked when its price is at or below what can still hold a deal (the sniper's threshold:
-- vendor price, resale, shopping list, disenchant), or, in the item list, when the item has a deal.
local function dealItem(id, price, link, perRow)
    if not id then
        return false
    end
    if not perRow then
        for _, d in ipairs(F.Deals.list) do
            if d.id == id then
                return true
            end
        end
    end
    if not price or price <= 0 then
        return false
    end
    local key = F.AH.keyFor(id, link)
    if not key and F.AH.kindOf(id) ~= "gear" then
        key = U.key(F.AH.kindOf(id) or "item", id)
    end
    local limit = key and F.Sniper.threshold(key, id, F.Data.market(F.db, F.Engine.scope()).history)
    return limit ~= nil and price <= limit
end

-- The game's lists: browse results (one row per item), the auctions of an item, the price tiers of
-- a commodity.
local BUY_LISTS = {
    { "BrowseResultsFrame", false },
    { "ItemBuyFrame", true },
    { "CommoditiesBuyFrame", true },
}

-- The game's row -> its mark texture. Kept here from the first line that uses it: highlightBrowse
-- runs from the update loop before this section is read.
local marks = setmetatable({}, { __mode = "k" })

function UI.highlightBrowse()
    if not AuctionHouseFrame or not F.db then
        return
    end
    -- Off: the game's rows are not looked at at all. The marks of the rows seen before the switch
    -- were turned off are hidden here, once (hideMarks empties the table), and not twice a second.
    if not F.db.settings.highlight then
        if next(marks) then
            UI.hideMarks()
        end
        return
    end
    for _, spec in ipairs(BUY_LISTS) do
        local frame = rawget(AuctionHouseFrame, spec[1])
        local list = type(frame) == "table" and rawget(frame, "ItemList")
        local box = type(list) == "table" and rawget(list, "ScrollBox")
        if type(box) == "table" and frame:IsShown() then
            UI.markRows(box, spec[2], frame)
        end
    end
end

-- The marks in the game's Buy tab must leave its code untouched: the game blames an addon for any
-- protected action (a purchase) whose code read a value the addon wrote or made. Calling the list's
-- own Lua methods (ForEachFrame, GetElementData, GetItemID) or writing a field into its rows did
-- both, and the player buying in the Buy tab sees "Forever Flip has been blocked from an action
-- only available to the Blizzard UI". So the rows come from the game's own method
-- ScrollBox:GetFrames() (the view's list; the widget is not a Lua table, so not ScrollTarget),
-- their data is only read (rawget), and the marks are kept here (in `marks`, above highlightBrowse).

-- Walk the rows of a shared ScrollBox. It is a frame of the client, not a Lua table: a field read
-- with rawget returns nothing, so it is only asked for its own method (tests pass plain tables).
local function eachRow(box, fn)
    local get = rawget(box, "GetFrames")
    if type(get) ~= "function" then
        return
    end
    local ok, frames = pcall(get, box)
    if not ok or type(frames) ~= "table" then
        return
    end
    for _, row in ipairs(frames) do
        fn(row)
    end
end

-- `button.rowData` and `button.elementData`, as the game's own row code reads them (the shared ScrollBox
-- view stores the element data where the frames it made keep their data).
local function rowData(row)
    local data = rawget(row, "rowData")
    if type(data) ~= "table" then
        data = rawget(row, "elementData")
    end
    return data
end

-- The mark of a row of the game's Buy tab (tests and the off switch).
function UI.markOf(row)
    return marks[row]
end

function UI.hideMarks()
    for row, mark in pairs(marks) do
        mark:Hide()
        marks[row] = nil
    end
end

function UI.markRows(box, perRow, frame)
    local on = F.db.settings.highlight
    eachRow(box, function(row)
        local data = rowData(row)
        local id, price, link
        if type(data) == "table" then
            local key = rawget(data, "itemKey")
            id = type(key) == "table" and rawget(key, "itemID") or rawget(data, "itemID")
            if not id and frame then
                local itemKey = rawget(frame, "itemKey")
                id = type(itemKey) == "table" and rawget(itemKey, "itemID") or rawget(frame, "itemID")
            end
            price = data.minPrice or data.buyoutAmount or data.unitPrice
            link = data.itemLink
            if data.containsOwnerItem or (data.numOwnerItems or 0) >= (data.quantity or 1) then
                id = nil
            end
        end
        local mark = marks[row]
        if not mark and not on then
            return
        end
        -- One look at the price per row: the cost (the deals list, then the sniper's market history)
        -- is too high to pay twice a second for the same row.
        local deal = on and id and dealItem(id, price, link, perRow)
        if not mark and deal then
            mark = row:CreateTexture(nil, "OVERLAY")
            marks[row] = mark
            mark:SetColorTexture(0.25, 1, 0.25, 0.9)
            mark:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
            mark:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
            mark:SetWidth(4)
        end
        if mark then
            mark:SetShown(not not deal)
        end
    end)
end

-- Price history window
-- Auctionator contributes to the same 14-day reference as the tooltip. The
-- display range can be longer, using the full history rings for the chart.
local HISTORY_DAYS = F.Scan.DAYS
local theme = UI.theme
local rgb = theme.rgb
local HISTORY_WIDTH, HISTORY_HEIGHT = 798, 704
local BOOK_ROWS, BOOK_WIDTH, ROW_HEIGHT = 18, 268, 26

-- The facts of the reference card: as many rows as it has room for, each FACT_ROW high.
local HISTORY_FACTS, FACT_ROW = 9, 21
local NEWLINE = string.char(10)

local function historyLabel(parent, font, align)
    local label = parent:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(font)
    label:SetJustifyH(align or "LEFT")
    label:SetWordWrap(false)
    return label
end

local function divider(parent, y)
    local rule = theme.rect(parent, "BORDER", 0, rgb.line)
    rule:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -y)
    rule:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -1, -y)
    rule:SetHeight(1)
end

function UI.historyLegend(series)
    local function marker(color, label)
        return theme.iconText("dot", 11, color) .. " " .. label
    end
    local items = {
        marker({ 1, 0.82, 0 }, L("Usual price")),
        marker({ 0.25, 0.75, 1 }, L("Cheapest")),
        marker({ 0.4, 0.7, 0.4 }, L("Normal range")),
        marker(rgb.muted, L("No data")),
    }
    if series.auctionator then
        items[#items + 1] = marker({ 0.8, 0.55, 1 }, "Auctionator")
    end
    return table.concat(items, "    ")
end

local function referenceLines(key, h, now, imported)
    if imported then
        return { theme.code.word .. L("Auctionator median low") .. "|r  " .. U.money(imported.reference) }
    end
    local lines = { theme.code.word .. L("Market reference (14 days)") .. "|r" }
    if UI.staleData(now) ~= nil then
        lines[#lines + 1] = UI.C.warn .. L("data out of date, not shown") .. "|r"
    else
        for _, row in ipairs(UI.referenceRows(UI.referenceFor(key, h, now))) do
            local ink = row.r == 1 and UI.C.warn or row.g == 1 and UI.C.good or theme.code.muted
            lines[#lines + 1] = ink .. row.left .. (row.right ~= "" and ": |r" .. row.right or "|r")
        end
    end
    return lines
end

-- The reference as the history window's facts: { label, value, ink } a row (ink: a colour code
-- for a row that is a statement with no figure). The caption row of referenceLines is left out.
local function referenceFacts(key, h, now, imported)
    local facts = {}
    if imported then
        facts[1] = { L("Auctionator median low"), U.money(imported.reference) }
        return facts
    end
    if UI.staleData(now) ~= nil then
        facts[1] = { L("data out of date, not shown"), "", UI.C.warn }
        return facts
    end
    local notes = {}
    for _, row in ipairs(UI.referenceRows(UI.referenceFor(key, h, now))) do
        local ink = row.r == 1 and UI.C.warn or row.g == 1 and UI.C.good or nil
        if row.right ~= "" then
            facts[#facts + 1] = { row.left, row.right, ink }
        else
            -- A statement: after the figures, the longest (the external source) last.
            notes[#notes + 1] = { row.left, "", ink or theme.code.muted }
        end
    end
    table.sort(notes, function(a, b)
        return #a[1] < #b[1]
    end)
    local post = UI.postTimeText(h, now)
    local label = L("Best time to post")
    if post:sub(1, #label + 2) == label .. ": " then
        facts[#facts + 1] = { label, post:sub(#label + 3), theme.code.word }
    end
    for _, n in ipairs(notes) do
        facts[#facts + 1] = n
    end
    return facts
end

-- Keep the text helper available to integrations that render the reference outside the popup.
function UI.referenceText(key, h, now)
    return table.concat(referenceLines(key, h, now), "\n")
end
local DAY_PARTS = { "at night (0-6)", "in the morning (6-12)", "in the day (12-18)", "in the evening (18-24)" }
local WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

function UI.postTimeText(h, now)
    local best, flat = F.Market.postTime(h, now)
    if not best then
        return L("Best time to post")
            .. ": "
            .. (flat and L("No clear pattern") or L("not enough scans at different times yet"))
    end
    local function percent(factor)
        return string.format("%+d%%", math.floor((factor - 1) * 100 + 0.5))
    end
    if best.preliminary then
        local day = best.day and L(WEEKDAYS[best.day]) or ""
        local part = best.part and L(DAY_PARTS[best.part]) or ""
        local time = day .. (best.day and best.part and " " or "") .. part
        local change = percent((best.price or 1) * (best.dayPrice or 1))
        return L("Best time to post") .. ": " .. time .. " (" .. change .. ") · " .. L("Site estimate")
    end
    local line = L("Best time to post")
        .. ": "
        .. L(DAY_PARTS[best.part])
        .. ", "
        .. string.format(L("price %s"), percent(best.price))
    if best.listed then
        line = line .. ", " .. string.format(L("listed %s"), percent(best.listed))
    end
    return line .. "; " .. string.format(L("dearest day: %s (%s)"), L(WEEKDAYS[best.day]), percent(best.dayPrice))
end

-- Price, units at that price and cumulative units share the same columns across all levels.
local function createBook(w)
    local book = CreateFrame("Frame", nil, w)
    book:SetPoint("TOPRIGHT", w, "TOPRIGHT", -10, -65)
    book:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -10, 10)
    book:SetWidth(BOOK_WIDTH)
    theme.panel(book)
    book.title = historyLabel(book, theme.strong("ForeverFlipBookTitle", 13))
    book.title:SetPoint("TOPLEFT", book, "TOPLEFT", 12, -13)
    book.title:SetText(theme.iconText("layers", 15, rgb.word) .. "  " .. L("Listed now, by price"))
    local band = theme.rect(book, "BACKGROUND", 0, rgb.head)
    band:SetPoint("TOPLEFT", book, "TOPLEFT", 1, -44)
    band:SetSize(BOOK_WIDTH - 2, 29)
    local function column(caption, side, inset)
        local heading = historyLabel(book, theme.monoFont(), side)
        heading:SetPoint(side, band, side, inset, 0)
        heading:SetText(theme.caps(L(caption)))
    end
    column("Price", "LEFT", 12)
    column("Qty", "RIGHT", -78)
    column("Total", "RIGHT", -12)
    divider(book, 44)
    divider(book, 73)
    divider(book, 74 + ROW_HEIGHT * BOOK_ROWS)
    book.age = historyLabel(book, theme.text("ForeverFlipBookAge", 11, rgb.soft))
    book.age:SetPoint("BOTTOMLEFT", book, "BOTTOMLEFT", 13, 57)
    book.note = historyLabel(book, theme.text("ForeverFlipBookNote", 11, rgb.muted))
    book.note:SetPoint("TOPLEFT", book.age, "BOTTOMLEFT", 0, -7)
    book.note:SetWidth(BOOK_WIDTH - 25)
    book.note:SetWordWrap(true)
    book.note:SetSpacing(2)
    book.empty = historyLabel(book, theme.bodyFont(), "CENTER")
    book.empty:SetPoint("CENTER", book, "CENTER", 0, 0)
    book.empty:SetWidth(BOOK_WIDTH - 36)
    book.empty:SetWordWrap(true)
    book.empty:SetText(L("Nothing listed in the data at hand."))
    book.rows = {}
    for i = 1, BOOK_ROWS do
        local row = CreateFrame("Button", nil, book)
        row:SetSize(BOOK_WIDTH - 2, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", book, "TOPLEFT", 1, -74 - (i - 1) * ROW_HEIGHT)
        row.bar = theme.rect(row, "BACKGROUND", 0, rgb.info, 0.23)
        row.bar:SetPoint("LEFT", row, "LEFT", 0, 0)
        row.bar:SetHeight(ROW_HEIGHT - 2)
        theme.rect(row, "HIGHLIGHT", 0, rgb.blue, 0.18):SetAllPoints()
        row.price = historyLabel(row, theme.numericFont())
        row.price:SetPoint("LEFT", row, "LEFT", 12, 0)
        row.price:SetWidth(121)
        row.units = historyLabel(row, theme.numericFont(), "RIGHT")
        row.units:SetPoint("RIGHT", row, "RIGHT", -78, 0)
        row.units:SetWidth(53)
        row.total = historyLabel(row, theme.text("ForeverFlipBookTotal", 12, rgb.soft), "RIGHT")
        row.total:SetPoint("RIGHT", row, "RIGHT", -12, 0)
        row.total:SetWidth(62)
        row:SetScript("OnClick", function(self)
            local level = self.level
            if level and F.Shopping.add(w.key, level.unit, level.total, book.itemName) then
                F.Engine.notify(
                    string.format(L("On the shopping list: up to %d at %s each."), level.total, U.money(level.unit))
                )
            end
        end)
        book.rows[i] = row
    end
    w.book = book
end

function UI.fillBook(w, key)
    if not rawget(w, "book") then
        createBook(w)
    end
    local book, item = w.book, U.parseKey(key)
    book.itemName = item and U.itemInfo(item.id) or nil
    local check, lots, at = F.Trade.prices[key], nil, nil
    if check and F.Engine.clock() - check.at <= 300 and check.rows[1] then
        lots, at = check.rows, check.at
    elseif item then
        lots, at = F.Raw.lots(F.Engine.scope(), item.id, item.kind == "gear" and item.name or nil)
    end
    local levels = F.Market.levels(lots or {})
    local most = 1
    for i = 1, math.min(BOOK_ROWS, #levels) do
        most = math.max(most, levels[i].total)
    end
    book.empty:SetShown(#levels == 0)
    for i, row in ipairs(book.rows) do
        local level = levels[i]
        row.level = level
        if level then
            row.price:SetText(U.money(level.unit))
            row.units:SetText(tostring(level.qty))
            row.total:SetText(tostring(level.total))
            row.bar:SetWidth(math.max(1, (BOOK_WIDTH - 2) * level.total / most))
            row:Show()
        else
            row:Hide()
        end
    end
    book.age:SetText(
        #levels > 0 and theme.iconText("clock", 12, rgb.word) .. "  " .. L("Last seen") .. "  " .. UI.age(at) or ""
    )
    book.note:SetText(#levels > 0 and L("Click a price to add all units at or below it to your shopping list.") or "")
end

-- Resolve only items the player looks at. A full catalogue import at login
-- would cost frames and would duplicate another addon's saved variables.
local imported = {}
local function auctionatorSeries(key, now)
    local entry, epoch = F.Compat.auctionatorPrices(U.parseKey(key), F.Engine.side(), F.Engine.hardcore())
    if not entry then
        return
    end
    local cached = imported[key]
    local today = math.floor((now - epoch) / 86400)
    local utc = math.floor(now / 86400)
    local lows = rawget(entry, "l")
    local low = type(lows) == "table" and rawget(lows, tostring(today))
    if cached and cached.entry == entry and cached.day == today and cached.utc == utc and cached.low == low then
        return cached.history
    end
    local ok, history = pcall(F.Data.auctionatorDays, entry, epoch, now, F.Scan.DAYS)
    if ok and history and history.reference then
        imported[key] = { entry = entry, day = today, utc = utc, low = low, history = history }
        return history
    end
end

local function inHistory(day, today)
    return U.finite(day) and day > today - HISTORY_DAYS and day <= today
end

local function recentQuote(q, today)
    return type(q) == "table" and (not U.finite(q.at) or inHistory(math.floor(q.at / 86400), today))
end

function UI.localHistory(key, h, now)
    if not key then
        return
    end
    -- Saved day records and rings can outlive every price in the displayed window.
    if h then
        local today = math.floor(now / 86400)
        if recentQuote(h.scan, today) or recentQuote(h.shared, today) then
            return
        end
        for _, day in ipairs(h.days or {}) do
            if inHistory(day.d, today) and (day.min or day.m) then
                return
            end
        end
        if
            h.mo and #F.Market.ringPoints(h.mo, today, HISTORY_DAYS) > 0
            or h.hr and #F.Market.ringPoints(h.hr, math.floor(now / 3600), F.Market.HOURS_KEPT) > 0
        then
            return
        end
    end
    local source = auctionatorSeries(key, now)
    if source and h and (h.mo or h.t or h.siteHours or h.sharedDays) then
        -- The month chart can still show earlier FF prices. Keep rings and
        -- time-of-day observations off the cached Auctionator series.
        return {
            days = source.days,
            reference = source.reference,
            source = source.source,
            hr = h.hr,
            mo = h.mo,
            siteHours = h.siteHours,
            sharedDays = h.sharedDays,
            siteSoldDays = h.siteSoldDays,
            siteSoldHours = h.siteSoldHours,
            localSoldDays = h.localSoldDays,
            t = h.t,
        }
    end
    return source
end

-- A first scan may create a quote with no daily records at all (rare items),
-- or just one day. Keep that quote and fill missing dates on the chart only
-- until FF can draw its own trend. Never mutate the saved or imported tables.
function UI.chartHistory(key, h, now)
    if not h then
        return UI.localHistory(key, h, now)
    end
    local today, byDay, count = math.floor(now / 86400), {}, 0
    local function remember(day)
        if inHistory(day.d, today) and not byDay[day.d] then
            byDay[day.d], count = day, count + 1
        end
    end
    for _, day in ipairs(h.days or {}) do
        if day.min or day.m then
            remember(day)
        end
    end
    if count > 1 then
        return h
    end
    local recorded = count
    for _, q in ipairs({ h.scan or false, h.shared or false }) do
        if q and U.finite(q.at) and (q.market or q.m or q.low or q.min) then
            remember({ d = math.floor(q.at / 86400), m = q.market or q.m or q.low or q.min, min = q.low or q.min })
        end
    end
    for _, point in ipairs(F.Market.ringPoints(h.mo, today, HISTORY_DAYS)) do
        remember({ d = point.d, m = point.v })
    end
    -- Two FF dates need no external lows. A scan or ring point that supplied
    -- the second date still has to reach the chart, even without Auctionator.
    local source = count < 2 and auctionatorSeries(key, now)
    if not source and count == recorded then
        return h
    end
    local display = {
        days = {},
        hr = h.hr,
        mo = h.mo,
        siteHours = h.siteHours,
        sharedDays = h.sharedDays,
        siteSoldDays = h.siteSoldDays,
        siteSoldHours = h.siteSoldHours,
        localSoldDays = h.localSoldDays,
        -- Preserve demand data when the display-only history is expanded with
        -- external lows. The Sales chart reads these fields as well as days.
        sales = h.sales,
        flow = h.flow,
        scan = h.scan,
        shared = h.shared,
        lots = h.lots,
        lotsAt = h.lotsAt,
        t = h.t,
        externalDays = {},
    }
    for _, day in ipairs(source and source.days or {}) do
        if not byDay[day.d] then
            display.externalDays[day.d] = true
            byDay[day.d] = day
        end
    end
    for d = today - HISTORY_DAYS + 1, today do
        if byDay[d] then
            display.days[#display.days + 1] = byDay[d]
        end
    end
    return display
end

function UI.showHistory(key, link)
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local now = F.Engine.clock()
    local importedHistory = UI.localHistory(key, h, now)
    local w = UI.historyFrame
    if not w then
        w = CreateFrame("Frame", "ForeverFlipHistory", UIParent)
        w:SetSize(HISTORY_WIDTH, HISTORY_HEIGHT)
        UI.scaleWindow(w, HISTORY_WIDTH, HISTORY_HEIGHT)
        w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        F.moveHistory(w)
        w:SetFrameStrata("DIALOG")
        UI.skin("window", w)
        UI.padWindow(w)
        local caption = historyLabel(w, theme.tracked("ForeverFlipHistoryCaption", 10.5, rgb.word))
        caption:SetPoint("TOPLEFT", w, "TOPLEFT", 267, -20)
        caption:SetText(theme.iconText("trending-up", 15, rgb.word) .. "  " .. theme.caps(L("Price history")))
        w.close = UI.closeControl(w)
        w.close:ClearAllPoints()
        w.close:SetPoint("TOPRIGHT", w, "TOPRIGHT", -11, -15)
        w.range, w.ranges = "month", {}
        local right
        for _, option in ipairs({ { "month", "30 d" }, { "week", "7 d" }, { "hours", "24 h" } }) do
            local id, label = option[1], option[2]
            local b = button(w, label, 65, function()
                w.range = id
                UI.showHistory(w.key, w.link)
            end)
            b:SetText(theme.caps(L(label)))
            b:SetHeight(27)
            theme.variant(b, "filter", true)
            if right then
                b:SetPoint("RIGHT", right, "LEFT", -4, 0)
            else
                b:SetPoint("RIGHT", w.close, "LEFT", -14, 0)
            end
            w.ranges[id], right = b, b
        end
        local reference = CreateFrame("Frame", nil, w)
        reference:SetPoint("TOPLEFT", w, "TOPLEFT", 10, -65)
        reference:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 10, UI.CHART.y + UI.CHART.height + 30)
        reference:SetWidth(500)
        theme.panel(reference)
        w.icon = reference:CreateTexture(nil, "ARTWORK")
        w.icon:SetSize(26, 26)
        w.icon:SetPoint("TOPLEFT", reference, "TOPLEFT", 13, -10)
        theme.itemRim(reference, w.icon)
        w.title = historyLabel(reference, theme.strong("ForeverFlipHistoryItem", 14))
        w.title:SetPoint("LEFT", w.icon, "RIGHT", 10, 0)
        w.title:SetWidth(438)
        divider(reference, 46)
        -- The facts as the settings cards' rows: the name in grey at the left, the figure in white at
        -- the right, a hairline between rows; statements with no figure take the whole row. What the
        -- rows show is also one text (w.reference), for the hover and the tests.
        w.referenceText = ""
        w.reference = {
            GetText = function()
                return w.referenceText
            end,
        }
        local factsCaption = historyLabel(reference, theme.tracked("ForeverFlipHistoryFactsCaption", 9.5, rgb.word))
        factsCaption:SetPoint("TOPLEFT", reference, "TOPLEFT", 13, -58)
        factsCaption:SetText(theme.caps(L("Market reference (14 days)")))
        w.factsCaption = factsCaption
        local labelFont = theme.text("ForeverFlipHistoryFactLabel", 11, rgb.soft)
        local valueFont = theme.text("ForeverFlipHistoryFactValue", 11.5, rgb.white)
        w.facts = {}
        for i = 1, HISTORY_FACTS do
            local y = 74 + (i - 1) * FACT_ROW
            local row = {}
            row.label = historyLabel(reference, labelFont)
            row.label:SetPoint("TOPLEFT", reference, "TOPLEFT", 13, -y - 4)
            row.value = historyLabel(reference, valueFont, "RIGHT")
            row.value:SetPoint("TOPRIGHT", reference, "TOPRIGHT", -13, -y - 4)
            row.label:SetPoint("RIGHT", row.value, "LEFT", -10, 0)
            row.rule = theme.rect(reference, "BORDER", 0, rgb.line, 0.6)
            row.rule:SetPoint("TOPLEFT", reference, "TOPLEFT", 12, -y - FACT_ROW + 1)
            row.rule:SetPoint("TOPRIGHT", reference, "TOPRIGHT", -12, -y - FACT_ROW + 1)
            row.rule:SetHeight(1)
            w.facts[i] = row
        end
        function w.setFacts(facts)
            local plain = {}
            for i, row in ipairs(w.facts) do
                local f = facts[i]
                row.label:SetShown(f ~= nil)
                row.value:SetShown(f ~= nil and f[2] ~= "")
                row.rule:SetShown(f ~= nil and facts[i + 1] ~= nil)
                if f then
                    row.label:SetText((f[3] or "") .. f[1] .. (f[3] and "|r" or ""))
                    row.value:SetText(f[2])
                    -- A statement runs the whole width.
                    row.label:SetPoint("RIGHT", row.value, "LEFT", f[2] == "" and 0 or -10, 0)
                end
            end
            for _, f in ipairs(facts) do
                plain[#plain + 1] = f[1] .. (f[2] ~= "" and ": " .. f[2] or "")
            end
            w.referenceText = L("Market reference (14 days)") .. NEWLINE .. table.concat(plain, NEWLINE)
        end
        w.timing = historyLabel(w, theme.text("ForeverFlipHistoryTiming", 11, rgb.soft), "CENTER")
        w.timing:SetPoint("TOPLEFT", w, "BOTTOMLEFT", UI.CHART.x, 234)
        w.timing:SetWidth(UI.CHART.width)
        w.timing:SetWordWrap(true)
        w.timing:SetSpacing(2)
        w.timing:SetMaxLines(2)
        w.summary = historyLabel(w, theme.text("ForeverFlipHistorySummary", 10.75, rgb.soft))
        w.summary:SetPoint("TOPLEFT", w, "BOTTOMLEFT", UI.CHART.x, 36)
        w.summary:SetWidth(UI.CHART.width)
        w.summary:SetSpacing(2)
        w.summary:SetWordWrap(true)
        w.summary:SetMaxLines(2)
        w.bars = {}
        for i = 1, F.Market.MONTH_KEPT do
            local price = w:CreateTexture(nil, "ARTWORK")
            price:SetColorTexture(1, 0.82, 0, 0.8)
            local cheap = w:CreateTexture(nil, "ARTWORK")
            local sold = w:CreateTexture(nil, "ARTWORK")
            sold:SetColorTexture(0.3, 0.9, 0.3, 0.8)
            local label = text(w, "GameFontDisableSmall")
            w.bars[i] = { price = price, cheap = cheap, sold = sold, label = label }
        end
        UI.createPriceChart(w)
        UI.historyFrame = w
    end
    w.key, w.link = key, link
    local item = U.parseKey(key)
    w.icon:SetTexture(item and S.icon(item.id) or 134400)
    w.title:SetText(UI.listName(nameOf(key, link)))
    for id, b in pairs(w.ranges) do
        b:SetEnabled(w.range ~= id)
    end
    local display = importedHistory or h and UI.chartHistory(key, h, now)
    local scans = item and F.Raw.pricePoints(F.Engine.scope(), item.id, item.kind == "gear" and item.name or nil) or {}
    local days, slots, unit, first, count, top, most = F.historyBuckets(key, display, scans, now, w.range, h)
    F.historyBars(w, slots, unit, first, count, top, most)
    local series = F.Market.priceSeries(days, scans, now, count, unit)
    UI.drawPriceChart(w, series)
    w.timing:SetText(F.observedTimes(series))
    w.summary:SetText(F.historySummary(key, h, now, series, top, importedHistory))
    w.factsCaption:SetShown(not importedHistory)
    local facts = referenceFacts(key, h, now, importedHistory)
    w.setFacts(facts)
    if importedHistory then
        w.referenceText = L("Auctionator median low") .. " " .. U.money(importedHistory.reference)
    end
    UI.fillBook(w, key)
    w:Show()
end

-- The price over time above the bars, drawn with plain textures: the usual price of each
-- hour or day as a yellow line, the cheapest unit of each raw full scan as blue dots, and grey bands where
-- no data came (no scan ran). F.Market.priceSeries makes the points.
UI.CHART = { x = 14, y = 240, width = 492, height = 120, dot = 3 }

function UI.createPriceChart(w)
    local c = UI.CHART
    local frame = CreateFrame("Frame", nil, w)
    frame:SetSize(c.width, c.height)
    frame:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", c.x, c.y)
    UI.theme.editor(frame)
    frame.textures = {}
    frame.used = 0
    frame.high = text(frame, "GameFontDisableSmall")
    frame.high:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
    frame.low = text(frame, "GameFontDisableSmall")
    frame.low:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 2, 2)
    frame.legend = historyLabel(frame, theme.text("ForeverFlipHistoryLegend", 10.75, rgb.soft), "CENTER")
    frame.legend:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 8)
    frame.legend:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 8)
    frame.empty = text(frame, "GameFontDisable")
    frame.empty:SetPoint("CENTER", frame, "CENTER", 0, 0)
    -- The line under the mouse, and what the nearest point says.
    frame.cross = frame:CreateTexture(nil, "OVERLAY")
    frame.cross:SetColorTexture(1, 1, 1, 0.5)
    frame.cross:SetSize(1, c.height)
    frame.cross:Hide()
    frame.read = text(frame, "GameFontHighlightSmall")
    frame.read:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
    F.trackHistory(frame)
    w.chart = frame
end

UI.hoverChart = F.hoverHistory

-- A texture of the chart's pool at (x, y) from its bottom left, `width` by `height`.
local function chartTexture(frame, x, y, width, height, r, g, b, a, dot)
    frame.used = frame.used + 1
    local t = frame.textures[frame.used]
    if not t then
        t = frame:CreateTexture(nil, "ARTWORK")
        frame.textures[frame.used] = t
    end
    t:ClearAllPoints()
    t:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", x, y)
    t:SetSize(math.max(1, width), math.max(1, height))
    if dot then
        UI.theme.asset(t, "chart-dot")
        t:SetVertexColor(r, g, b, a)
    else
        t:SetVertexColor(1, 1, 1, 1)
        t:SetColorTexture(r, g, b, a)
    end
    t:Show()
    return t
end

function UI.drawPriceChart(w, series)
    return F.drawHistoryChart(w, series, chartTexture)
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.ownedWork = ownedWork
UI.common.quickWork = quickWork
