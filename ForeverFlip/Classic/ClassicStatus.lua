-- ForeverFlip v3.5.0-beta.1 (UI/UIStatus.lua), adapted for the current engine.
ForeverFlip.classicWindow(function()
    -- ForeverFlip window: status line, refresh, Buy tab marks and the price history window.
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

    -- Status -------------------------------------------------------------------------------------------
    local PROGRESS = {
        scan_waiting = "Waiting for the full scan: %d / %d s",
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
        sell = "Bags",
        auctions = "My auctions",
        undercuts = "Undercuts",
        shop = "Shopping list",
        bids = "Bids",
        crafting = "Crafting",
        levelling = "Levelling",
        transfer = "Between houses",
    }

    -- A newer ForeverFlip, from the helper's data (Raw.update): put before the idle status line, which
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
            return nil
        end
        local line = string.format(L(PROGRESS[key]), done, total)
        if key == "scan_waiting" then
            -- What the server has sent so far: 0 means no answer yet.
            line = line .. " (" .. string.format(L("server list: %d"), F.AH.replicateCount()) .. ")"
        end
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
        local scope = F.Deals.batch.scope
        local line = string.format(L("Checking %s: %d/%d"), L(BATCH_SCOPES[scope] or scope), done, total)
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

    function UI.runningWork()
        for _, work in ipairs({ scanWork, quickWork, batchWork, ownedWork }) do
            local line, share = work()
            if line then
                return line, share
            end
        end
        return nil
    end

    local function quickOffered(cooldown)
        return (cooldown > 0 or not F.Compat.caps.fullScan) and F.Sniper.canQuick()
    end

    -- Whether a press of the scan button does something now.
    function UI.scanReady()
        local op = F.Trade.op
        if op and (op.state == "quote" or op.state == "quoted" or op.state == "awaiting") or F.Trade.postingNow() then
            return false
        end
        if F.Deals.foreground() and not F.Scan.blocking() then
            return false
        end
        if scanWork() then
            return true -- Stop scan
        end
        local cooldown = math.floor(F.Scan.cooldown())
        -- T06/T08: pressable only when the scan would be sent (S.canStart runs Scan.start's checks).
        return (
            quickOffered(cooldown)
            or F.Sniper.quick ~= nil
            or cooldown == 0 and not F.Scan.wanted and (F.Scan.canStart() or F.Scan.behindBackground())
        )
                and true
            or false
    end

    function UI.refreshStatus()
        UI.refreshHouse()
        UI.sniperButton:SetText(L(F.db.settings.sniper and "Sniper: ON" or "Sniper: OFF"))
        UI.sniperBox:SetChecked(F.db.settings.sniper)
        UI.scanButton:SetEnabled(UI.scanReady())
        local scope, keys = UI.statusTargets()
        local batchDone, batchTotal, batchActive, batchFailed = F.Deals.batchProgress()
        if F.Deals.stoppingWork() then
            UI.bulkButton:SetText(L("Stop"))
            UI.bulkButton:SetEnabled(true)
        else
            -- During a full scan this reads Check all (pressable: the checks wait for the scan) rather
            -- than Stop, which used to end the scan the player was waiting for.
            UI.bulkButton:SetText(L("Check all"))
            UI.bulkButton:SetEnabled(
                scope ~= nil and #keys > 0 and F.AH.isOpen() and not F.Trade.busy() and not F.Scan.blocking()
            )
        end
        local op = F.Trade.op
        if op and (op.state == "quote" or op.state == "quoted" or op.state == "awaiting") then
            UI.progress:SetValue(0)
            UI.status:SetText(
                op.state == "quoted" and string.format(L("Price offer ready: press Confirm (%s)."), U.money(op.cost))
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
            UI.scanButton:SetText(L("Stop scan"))
            return
        end
        UI.progress:SetValue(0)
        local cooldown = math.floor(F.Scan.cooldown())
        local Sn = F.Sniper
        -- While the full scan waits for the server's 15 minutes, the same button offers a quick scan
        -- (one browse of the whole house's lowest prices) and still shows when the full one is free.
        local quickOffer = quickOffered(cooldown)
        UI.scanButton:SetText(
            F.Scan.rebuilding() and L("Rebuilding sales statistics…")
                or Sn.quick and L("Stop quick scan")
                or quickOffer and cooldown > 0 and string.format(
                    L("Quick scan (full %d:%02d)"),
                    math.floor(cooldown / 60),
                    cooldown % 60
                )
                or quickOffer and L("Quick scan")
                or not F.Compat.caps.fullScan and L("No full scan")
                or cooldown > 0 and string.format(L("Full scan in %d:%02d"), math.floor(cooldown / 60), cooldown % 60)
                or L("Full scan")
        )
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
        if msg and F.Engine.clock() - (F.Engine.messageAt or 0) < 20 then
            UI.status:SetText(L(MESSAGES[msg] or msg))
            return
        end
        if batch and UI.completedBatch == batch and F.Engine.clock() - (UI.batchSummaryAt or 0) < 20 then
            local summary = string.format(
                L("Checked %s: %d/%d"),
                L(BATCH_SCOPES[batch.scope] or batch.scope),
                batchDone,
                batchTotal
            )
            if batchFailed > 0 then
                -- Still unanswered after the automatic second try (the chat names them).
                summary = summary .. string.format(L(" (%d without an answer)"), batchFailed)
            end
            UI.status:SetText(summary)
            return
        end
        local checked, all = F.Deals.progress()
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
                        UI.age(F.Scan.last.at)
                    )
            )
        else
            UI.status:SetText(UI.updateNote() .. L("Press Full scan to read the whole auction house."))
        end
    end

    -- The open auction house in short, and its colour: Alliance blue, Horde red, neutral gold, the
    -- server's house of both factions (Retail) white.
    local HOUSES = {
        Neutral = { "Neutral AH, 15% cut", "ffd100" },
        Server = { "Server AH", "ffffff" },
        Horde = { "Horde AH", "ff5050" },
        Alliance = { "Alliance AH", "4fa3ff" },
    }
    function UI.houseName()
        local h = HOUSES[F.Engine.side()] or HOUSES.Alliance
        return L(h[1]), h[2]
    end

    -- The house name sits in the middle of the auction house's bottom bar, right of the money display.
    -- The money display is looked up among the auction frame's fields (its name differs between client
    -- versions); without it the name goes to the bar's usual place: the bar is the 26 points under
    -- ForeverFlip's frame, and the money display takes about its first 165 points.
    local function moneyDisplay(ah)
        if type(ah) ~= "table" then
            return nil
        end
        for _, name in ipairs({ "MoneyFrameBorder", "MoneyFrameInset", "MoneyFrame" }) do
            local f = ah[name]
            if type(f) == "table" and type(f.GetRight) == "function" then
                return f
            end
        end
        for name, f in pairs(ah) do
            if
                type(name) == "string"
                and name:find("Money")
                and type(f) == "table"
                and type(f.GetRight) == "function"
            then
                return f
            end
        end
    end

    function UI.placeHouse()
        local badge, f = UI.houseBadge, UI.frame
        local ah = AuctionHouseFrame
        local money = moneyDisplay(ah)
        local moneyRight = money and tonumber(money:GetRight())
        local ahRight = money and type(ah.GetRight) == "function" and tonumber(ah:GetRight())
        local place = (moneyRight and ahRight and ahRight > moneyRight + 100) and "money" or (ah and "bar" or "corner")
        if UI.housePlaced == place then
            return
        end
        UI.housePlaced = place
        badge:ClearAllPoints()
        UI.status:ClearAllPoints()
        UI.status:SetPoint("LEFT", UI.bulkButton, "RIGHT", 10, 0)
        if place == "money" then
            badge:SetPoint("CENTER", money, "RIGHT", (ahRight - moneyRight) / 2, 0)
        elseif place == "bar" then
            badge:SetPoint("CENTER", f, "BOTTOM", 85, -13)
        else
            badge:SetPoint("RIGHT", UI.corner, "LEFT", 0, 0)
            badge:SetJustifyH("RIGHT")
            UI.status:SetPoint("RIGHT", badge, "LEFT", -12, 0)
            UI.status:SetWordWrap(false)
            return
        end
        badge:SetJustifyH("CENTER")
        UI.status:SetPoint("RIGHT", UI.corner, "LEFT", 0, 0)
        UI.status:SetWordWrap(false)
    end

    function UI.refreshHouse()
        if UI.houseBadge then
            UI.placeHouse()
            local name, color = UI.houseName()
            UI.houseBadge:SetText("|cff" .. color .. name .. "|r")
        end
    end

    -- Which auction house the scans and prices belong to: a neutral house (goblin town) keeps its own
    -- history and a 15% cut, so the player must see when ForeverFlip thinks it is open.
    -- The open auction house is named in the bottom bar (UI.houseName); the summary does not repeat it.
    function UI.houseLine()
        return ""
    end

    function UI.refreshSummary()
        UI.fitSummary()
        local last = F.Scan.last
        if not last then
            UI.summary:SetText(UI.houseLine())
            return
        end
        local s = last.stats
        -- One short line per figure, so none wraps in the narrow menu.
        local summary = UI.houseLine()
            .. string.format(
                L("Scan: %s\nAuctions: %d\nItems: %d\nVendor price: %d\nBelow vendor: %d\nSales data: %d"),
                UI.age(last.at),
                last.total,
                s.items,
                s.vendorKnown,
                s.belowVendor,
                s.salesReady or 0
            )
            .. UI.sniperSummary()
        -- Count the blank line above Sniper too. Some clients still render explicit newlines
        -- past SetMaxLines, obscuring the mode button at the bottom of the menu.
        if UI.summaryLines then
            local start = 1
            for i = 1, UI.summaryLines do
                local split = summary:find("\n", start, true)
                if not split then
                    break
                end
                if i == UI.summaryLines then
                    summary = summary:sub(1, split - 1)
                end
                start = split + 1
            end
        end
        UI.summary:SetText(UI.summaryLines == 0 and "" or summary)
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
        if UI.refreshSimple then
            UI.refreshSimple()
        end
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
        if not UI.nativeLook then
            pcall(UI.copyNativeLook)
        end
        if not UI.nativeRows then
            pcall(UI.copyNativeRows)
        end
        UI.refreshStatus()
        UI.refreshSummary()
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
            if UI.settingsTab == "keys" then
                UI.refreshKeys()
            elseif UI.settingsTab == "share" then
                UI.refreshShare()
            elseif UI.settingsTab == "messages" then
                UI.refreshMessages()
            end
        end
    end

    -- Deals in the game's Buy tab ------------------------------------------------------------------------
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
    -- both, twice a second, and a new player buying in the Buy tab saw "ForeverFlip has been blocked
    -- from an action only available to the Blizzard UI". Now the rows come from the game's own method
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

    -- Price history window -------------------------------------------------------------------------------
    local HISTORY_DAYS = F.Market.MONTH_KEPT

    -- T24: the market reference of the window, one row a line; with the house's scan data a day old
    -- (UI.staleData), only that.
    function UI.referenceText(key, h, now)
        local lines = { UI.C.head .. L("Market reference (14 days)") .. "|r" }
        if UI.staleData(now) ~= nil then
            lines[#lines + 1] = UI.C.warn .. L("data out of date, not shown") .. "|r"
            return table.concat(lines, "\n")
        end
        for _, row in ipairs(UI.referenceRows(UI.referenceFor(key, h, now))) do
            lines[#lines + 1] = row.left .. (row.right ~= "" and (": " .. row.right) or "")
        end
        return table.concat(lines, "\n")
    end
    local DAY_PARTS = { "at night (0-6)", "in the morning (6-12)", "in the day (12-18)", "in the evening (18-24)" }
    local WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

    function UI.postTimeText(h, now)
        local best, flat = F.Market.postTime(h, now)
        if not best then
            local reason = flat and L("No clear pattern") or L("not enough scans at different times yet")
            return L("Best time to post") .. ": " .. reason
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

    -- The order book beside the chart: what is listed, by price, from a check of the last five minutes
    -- or else the newest full scan. A click on a level puts the units up to it on the shopping list.
    local BOOK_ROWS, BOOK_WIDTH = 18, 230

    local function createBook(w)
        local book = CreateFrame("Frame", nil, w)
        book:SetSize(BOOK_WIDTH, 440)
        book:SetPoint("TOPLEFT", w, "TOPRIGHT", 2, 0)
        local bg = book:CreateTexture(nil, "BACKGROUND")
        bg:SetColorTexture(0.05, 0.05, 0.06, 0.95)
        bg:SetAllPoints()
        UI.skin("window", book, bg)
        book.title = text(book, "GameFontNormalSmall")
        book.title:SetPoint("TOPLEFT", book, "TOPLEFT", 8, -10)
        book.note = text(book, "GameFontDisableSmall")
        book.note:SetPoint("BOTTOMLEFT", book, "BOTTOMLEFT", 8, 8)
        book.note:SetPoint("BOTTOMRIGHT", book, "BOTTOMRIGHT", -8, 8)
        book.note:SetJustifyH("LEFT")
        book.rows = {}
        for i = 1, BOOK_ROWS do
            local row = CreateFrame("Button", nil, book)
            row:SetSize(BOOK_WIDTH - 16, 20)
            row:SetPoint("TOPLEFT", book, "TOPLEFT", 8, -28 - (i - 1) * 20)
            row.bar = row:CreateTexture(nil, "BACKGROUND")
            row.bar:SetColorTexture(0.25, 0.55, 0.9, 0.35)
            row.bar:SetPoint("LEFT", row, "LEFT", 0, 0)
            row.bar:SetHeight(18)
            row.price = text(row, "GameFontHighlightSmall")
            row.price:SetPoint("LEFT", row, "LEFT", 2, 0)
            row.units = text(row, "GameFontHighlightSmall")
            row.units:SetPoint("RIGHT", row, "RIGHT", -2, 0)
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
        book.title:SetText(L("Listed now, by price"))
        for i, row in ipairs(book.rows) do
            local level = levels[i]
            row.level = level
            if level then
                row.price:SetText(U.money(level.unit))
                row.units:SetText(level.qty .. "  " .. UI.C.dim .. level.total .. "|r")
                row.bar:SetWidth(math.max(1, (BOOK_WIDTH - 16) * level.total / most))
                row:Show()
            else
                row:Hide()
            end
        end
        book.note:SetText(
            #levels == 0 and L("Nothing listed in the data at hand.")
                or string.format(
                    L("Seen %s. Units at the price, then at or below it. Click: shop up to that price."),
                    UI.age(at)
                )
        )
    end

    function UI.showHistory(key, link)
        local h = F.Data.market(F.db, F.Engine.scope()).history[key]
        local w = UI.historyFrame
        if not w then
            w = CreateFrame("Frame", "ForeverFlipHistory", UIParent)
            -- Allow the translated market reference and posting forecast to wrap.
            w:SetSize(520, 600)
            w:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
            w:SetClampedToScreen(true)
            w:SetFrameStrata("DIALOG")
            if w.EnableMouse then
                w:EnableMouse(true)
            end
            local bg = w:CreateTexture(nil, "BACKGROUND")
            bg:SetColorTexture(0.05, 0.05, 0.06, 0.95)
            bg:SetAllPoints()
            UI.skin("window", w, bg)
            UI.padWindow(w)
            w.title = text(w, "GameFontNormal")
            w.title:SetPoint("TOPLEFT", w, "TOPLEFT", 12, -10)
            w.close = button(w, "X", 24, function()
                w:Hide()
            end)
            w.close:SetPoint("TOPRIGHT", w, "TOPRIGHT", -6, -6)
            local right = w.close
            w.range, w.ranges = "month", {}
            for _, option in ipairs({ { "month", "30 d" }, { "week", "7 d" }, { "hours", "24 h" } }) do
                local id, label = option[1], option[2]
                local b = button(w, label, 58, function()
                    w.range = id
                    UI.showHistory(w.key, w.link)
                end)
                b:SetPoint("RIGHT", right, "LEFT", -4, 0)
                w.ranges[id] = b
                right = b
            end
            w.title:SetPoint("RIGHT", right, "LEFT", -6, 0)
            w.title:SetWordWrap(false)
            w.selectedRange = w:CreateTexture(nil, "OVERLAY")
            w.selectedRange:SetColorTexture(1, 0.82, 0, 0.85)
            w.selectedRange:SetHeight(2)
            w.timing = text(w, "GameFontHighlightSmall")
            w.timing:SetPoint("TOPLEFT", w, "BOTTOMLEFT", 12, 237)
            w.timing:SetPoint("TOPRIGHT", w, "BOTTOMRIGHT", -12, 237)
            w.timing:SetWordWrap(false)
            w.timing:SetJustifyH("CENTER")

            -- T24: the market reference, under the title.
            w.reference = text(w, "GameFontHighlightSmall")
            w.reference:SetPoint("TOPLEFT", w, "TOPLEFT", 12, -32)
            w.reference:SetPoint("TOPRIGHT", w, "TOPRIGHT", -12, -32)
            w.reference:SetJustifyH("LEFT")
            w.summary = text(w, "GameFontHighlightSmall")
            w.summary:SetPoint("TOPLEFT", w, "BOTTOMLEFT", 12, 36)
            w.summary:SetPoint("TOPRIGHT", w, "BOTTOMRIGHT", -12, 36)
            w.summary:SetWordWrap(false)
            w.bars = {}
            for i = 1, HISTORY_DAYS do
                local price = w:CreateTexture(nil, "ARTWORK")
                price:SetColorTexture(1, 0.82, 0, 0.8)
                local cheap = w:CreateTexture(nil, "ARTWORK")
                cheap:SetColorTexture(0.25, 0.75, 1, 0.8)
                local sold = w:CreateTexture(nil, "ARTWORK")
                sold:SetColorTexture(0.3, 0.9, 0.3, 0.8)
                local label = text(w, "GameFontDisableSmall")
                w.bars[i] = { price = price, cheap = cheap, sold = sold, label = label }
            end
            UI.createPriceChart(w)
            UI.historyFrame = w
        end
        w.key, w.link = key, link
        w.title:SetText(nameOf(key, link))
        for id, b in pairs(w.ranges) do
            b:SetEnabled(w.range ~= id)
        end
        w.selectedRange:ClearAllPoints()
        w.selectedRange:SetPoint("BOTTOMLEFT", w.ranges[w.range], "BOTTOMLEFT", 8, 0)
        w.selectedRange:SetPoint("BOTTOMRIGHT", w.ranges[w.range], "BOTTOMRIGHT", -8, 0)
        local now, item = F.Engine.clock(), U.parseKey(key)
        local scans = item and F.Raw.pricePoints(F.Engine.scope(), item.id, item.kind == "gear" and item.name or nil)
            or {}
        local days, slots, unit, first, count, top, most = F.historyBuckets(key, h, scans, now, w.range)
        F.historyBars(w, slots, unit, first, count, top, most)
        local series = F.Market.priceSeries(days, scans, now, count, unit)
        UI.drawPriceChart(w, series)
        w.summary:SetText(F.historySummary(key, h, now, series, top))
        w.timing:SetText(F.observedTimes(series))
        w.reference:SetText(UI.referenceText(key, h, now) .. "\n" .. UI.postTimeText(h, now))
        UI.fillBook(w, key)
        w:Show()
    end

    -- T07: the price over time above the bars, drawn with plain textures: the usual price of each
    -- hour or day as a yellow line, the cheapest unit of each raw full scan as blue dots, and grey bands where
    -- no data came (no scan ran). F.Market.priceSeries makes the points.
    UI.CHART = { x = 14, y = 240, width = 492, height = 120, dot = 3 }

    function UI.createPriceChart(w)
        local c = UI.CHART
        local frame = CreateFrame("Frame", nil, w)
        frame:SetSize(c.width, c.height)
        frame:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", c.x, c.y)
        local bg = frame:CreateTexture(nil, "BACKGROUND")
        bg:SetColorTexture(1, 1, 1, 0.04)
        bg:SetAllPoints()
        frame.textures = {}
        frame.used = 0
        frame.high = text(frame, "GameFontDisableSmall")
        frame.high:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
        frame.low = text(frame, "GameFontDisableSmall")
        frame.low:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 2, 2)
        frame.legend = text(frame, "GameFontDisableSmall")
        frame.legend:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 4)
        frame.legend:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 4)
        frame.legend:SetJustifyH("LEFT")
        frame.empty = text(frame, "GameFontDisable")
        frame.empty:SetPoint("CENTER", frame, "CENTER", 0, 0)
        -- The line under the mouse, and what the nearest point says.
        frame.cross = frame:CreateTexture(nil, "OVERLAY")
        frame.cross:SetColorTexture(1, 1, 1, 0.5)
        frame.cross:SetSize(1, c.height)
        frame.cross:Hide()
        frame.read = text(frame, "GameFontHighlightSmall")
        frame.read:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
        frame:EnableMouse(true)
        frame:SetScript("OnEnter", function(self)
            self:SetScript("OnUpdate", function()
                local x = GetCursorPosition()
                UI.hoverChart(self, x / (self:GetEffectiveScale() or 1) - (self:GetLeft() or 0))
            end)
        end)
        frame:SetScript("OnLeave", function(self)
            self:SetScript("OnUpdate", nil)
            self.cross:Hide()
            self.read:SetText("")
        end)
        w.chart = frame
    end

    -- `x` pixels from the chart's left edge: the nearest scan or day there.
    function UI.hoverChart(frame, x)
        local series, c = rawget(frame, "series"), UI.CHART
        if not series or series.empty then
            return
        end
        local span = math.max(1, series.to - series.from)
        local t = series.from + math.max(0, math.min(1, x / (c.width - c.dot))) * span
        local best, bucket
        for _, list in ipairs({ series.scans, series.usual, series.cheap }) do
            for _, p in ipairs(list) do
                if not best or math.abs(p.t - t) < math.abs(best.t - t) then
                    best, bucket = p, list ~= series.scans
                end
            end
        end
        if not best then
            return
        end
        frame.cross:ClearAllPoints()
        frame.cross:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", (best.t - series.from) / span * (c.width - c.dot), 0)
        frame.cross:Show()
        local when = U.stamp(best.t)
        if bucket and series.unit and date then
            local at = math.floor(best.t / series.unit) * series.unit
            when = date(series.unit == 3600 and "%H:%M" or "!%d.%m", at)
        end
        local units = best.n and ", " .. string.format(L("%d listed"), best.n) or ""
        frame.read:SetText(when .. "  " .. U.money(best.v) .. units)
    end

    -- A texture of the chart's pool at (x, y) from its bottom left, `width` by `height`.
    local function chartTexture(frame, x, y, width, height, r, g, b, a)
        frame.used = frame.used + 1
        local t = frame.textures[frame.used]
        if not t then
            t = frame:CreateTexture(nil, "ARTWORK")
            frame.textures[frame.used] = t
        end
        t:ClearAllPoints()
        t:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", x, y)
        t:SetSize(math.max(1, width), math.max(1, height))
        t:SetColorTexture(r, g, b, a)
        t:Show()
        return t
    end

    function UI.drawPriceChart(w, series)
        local frame, c = w.chart, UI.CHART
        for _, t in ipairs(frame.textures) do
            t:Hide()
        end
        frame.used = 0
        frame.series = nil
        frame.cross:Hide()
        frame.read:SetText("")
        frame.legend:SetText(L("Yellow: usual price • blue: cheapest • green: normal range • grey: no data"))
        if series.empty then
            frame.empty:SetText(L("No prices in this range."))
            frame.empty:Show()
            frame.high:SetText("")
            frame.low:SetText("")
            return frame.used
        end
        frame.empty:Hide()
        frame.series = series
        local lowest, highest, median = F.Market.normalRange(series.usual)
        local low, high = F.Market.chartScale(
            series.low,
            series.high,
            median or series.usual[#series.usual] and series.usual[#series.usual].v
        )
        frame.high:SetText(U.money(high))
        frame.low:SetText(U.money(low))
        local span = math.max(1, series.to - series.from)
        local function px(t)
            return (t - series.from) / span * (c.width - c.dot)
        end
        local function py(v)
            -- Leave the top and bottom label rows clear of the line and scan markers.
            return 15 + (v - low) / (high - low) * (c.height - c.dot - 30)
        end
        -- The normal range (the middle half of the days' usual prices).
        if lowest then
            chartTexture(frame, 0, py(lowest), c.width, py(highest) - py(lowest), 0.4, 0.7, 0.4, 0.15)
        end
        for _, g in ipairs(series.gaps) do
            chartTexture(frame, px(g.from), 0, px(g.to) - px(g.from), c.height, 0.5, 0.5, 0.5, 0.25)
        end
        F.historyCurve(frame, series, px, py, chartTexture)
        for _, p in ipairs(series.cheap) do
            chartTexture(frame, px(p.t), py(p.v), c.dot, c.dot, 0.25, 0.75, 1, 0.9)
        end
        -- One dot per scan; at most 300, evenly picked.
        local scans = series.scans
        local every = math.max(1, math.ceil(#scans / 300))
        for i = 1, #scans, every do
            local p = scans[i]
            chartTexture(frame, px(p.t), py(p.v), c.dot, c.dot, 0.25, 0.75, 1, 0.9)
        end
        return frame.used
    end
end)
