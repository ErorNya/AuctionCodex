-- ForeverFlip v3.5.0-beta.1 (UI/UISimple.lua), adapted for the current engine.
ForeverFlip.classicWindow(function()
    -- ForeverFlip's simple mode: a small window beside the auction house with the three everyday
    -- jobs (buy, sell, my auctions) and one big button for each, and the welcome page of the first
    -- opening. Expert mode is the ForeverFlip tab. The buttons do what the tab's buttons do (F.Trade,
    -- F.Deals); nothing is bought, posted or cancelled without a click. Its look is the game's own, as
    -- the tab's: the portrait window, red buttons, the auction house's list art.
    local UI = ForeverFlip.UI
    local S = UI.shared
    local F = S.F
    local U = S.U
    local L = S.L
    local MESSAGES = S.MESSAGES
    local icon = S.icon
    local nameOf = S.nameOf
    local button = S.button
    local inset = S.inset
    local text = S.text

    -- As tall as the auction house (800 x 538), so the two stand as one pair of windows.
    local WIDTH, HEIGHT, ROWS, ROW = 400, 538, 9, 36
    local LOGO = "Interface\\AddOns\\ForeverFlip\\Media\\Logo"

    -- A button of the game's, that redraws the window after its click.
    local function action(parent, caption, width, onClick)
        return button(parent, caption, width, function(self)
            onClick(self)
            UI.refresh()
        end)
    end

    -- A movable window with the frame the auction house itself has: portrait, title, close button.
    local function window(name, width, height, title)
        local w = CreateFrame("Frame", name, UIParent, "PortraitFrameTemplate")
        w:SetSize(width, height)
        w:SetFrameStrata("HIGH")
        w:SetClampedToScreen(true)
        w:EnableMouse(true)
        w:SetMovable(true)
        w:RegisterForDrag("LeftButton")
        local portrait = rawget(w, "PortraitContainer")
        if portrait and portrait.portrait then
            portrait.portrait:SetTexture(LOGO)
        end
        local bar = rawget(w, "TitleContainer")
        local caption = bar and bar.TitleText
        if not caption then
            caption = text(w, "GameFontNormal")
            caption:SetPoint("TOP", w, "TOP", 0, -5)
        end
        caption:SetText(title)
        -- Our own handler: the template's goes through the game's panel manager.
        w.close = rawget(w, "CloseButton") or button(w, "X", 24, function() end)
        w.close:SetScript("OnClick", function()
            w:Hide()
        end)
        w:SetScript("OnDragStart", w.StartMoving)
        w:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local x, y = self:GetLeft(), self:GetTop()
            if x and y and self.remember then
                F.db.settings[self.remember] = { x = x, y = y }
            end
        end)
        UI.skin("window", w)
        UI.padWindow(w)
        return w
    end

    -- The auction house's height and scale, whatever the player or another add-on made them.
    local function matchHouse(w)
        local house = AuctionHouseFrame
        if not house then
            return
        end
        local _, height = house:GetSize()
        if U.finite(height) and height >= HEIGHT then
            w:SetHeight(height)
        end
        local own = house.GetEffectiveScale and house:GetEffectiveScale()
        local root = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
        if U.finite(own) and U.finite(root) and own > 0 and root > 0 then
            w:SetScale(own / root)
        end
    end

    local function place(w)
        matchHouse(w)
        local at = F.db.settings[w.remember]
        w:ClearAllPoints()
        if type(at) == "table" then
            w:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at.x, at.y)
        elseif AuctionHouseFrame then
            w:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 8, 0)
        else
            w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end
    end

    -- Modes -------------------------------------------------------------------------------------------
    function UI.simpleMode()
        return F.db.settings.mode ~= "expert"
    end

    -- The game's own Buy tab, as if the player had clicked it: our tab gives way to it.
    local function showBuyTab()
        local house = AuctionHouseFrame
        local tab = house and rawget(house, "BuyTab")
        if tab and F.AH.isOpen() then
            -- Other addons hook the Buy tab's click: their error must not stop the switch.
            pcall(tab.Click, tab)
        end
    end

    -- "simple" opens the small window beside the game's Buy tab; "expert" the ForeverFlip tab.
    function UI.setMode(mode)
        F.db.settings.mode = mode == "expert" and "expert" or "simple"
        if UI.simpleMode() then
            showBuyTab()
            -- Away from the auction house the choice is only kept: the window comes with the house.
            if F.AH.isOpen() then
                UI.showSimple()
            end
            return
        end
        if UI.simple then
            UI.simple:Hide()
        end
        if F.AH.isOpen() then
            UI.openFromButton()
        end
    end

    -- Welcome -----------------------------------------------------------------------------------------
    local STEPS = {
        { "INV_Misc_Spyglass_03", "1. Scan", "ForeverFlip reads the whole auction house, once in 15 minutes." },
        { "INV_Misc_Coin_02", "2. Buy", "It lists lots cheaper than what they sell for. You check and buy." },
        { "INV_Misc_Bag_10", "3. Sell", "It prices your items and posts them, one click each." },
    }

    function UI.showWelcome()
        local w = UI.welcomeFrame
        if not w then
            w = window("ForeverFlipWelcome", 460, 420, L("Welcome to ForeverFlip"))
            w:SetFrameStrata("DIALOG")
            w:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
            local page = inset(w, "auctionhouse-background-index")
            page:SetPoint("TOPLEFT", w, "TOPLEFT", 6, -64)
            page:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -6, 40)
            for i, step in ipairs(STEPS) do
                local y = -16 - (i - 1) * 60
                local picture = page:CreateTexture(nil, "ARTWORK")
                picture:SetTexture("Interface\\Icons\\" .. step[1])
                picture:SetSize(36, 36)
                picture:SetPoint("TOPLEFT", page, "TOPLEFT", 16, y)
                local head = text(page, "GameFontNormalLarge")
                head:SetPoint("TOPLEFT", page, "TOPLEFT", 64, y)
                head:SetText(L(step[2]))
                local body = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                body:SetJustifyH("LEFT")
                body:SetPoint("TOPLEFT", page, "TOPLEFT", 64, y - 20)
                body:SetPoint("RIGHT", page, "RIGHT", -14, 0)
                body:SetText(L(step[3]))
            end
            local promise = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            promise:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -206)
            promise:SetPoint("RIGHT", page, "RIGHT", -16, 0)
            promise:SetJustifyH("LEFT")
            promise:SetText(
                L(
                    "Nothing is bought, posted or cancelled without your click. Sales speed is learned from your own scans, so it fills in over the first days."
                )
            )
            local ask = text(page, "GameFontNormal")
            ask:SetPoint("BOTTOM", page, "BOTTOM", 0, 14)
            ask:SetText(L("How do you want to work? You can switch at any time."))
            w.simpleChoice = action(w, "Simple mode", 180, function()
                w:Hide()
                UI.setMode("simple")
            end)
            w.simpleChoice:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 8, 9)
            w.expertChoice = action(w, "Expert mode", 180, function()
                w:Hide()
                UI.setMode("expert")
            end)
            w.expertChoice:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -8, 9)
            UI.welcomeFrame = w
        end
        w:Show()
    end

    -- The auction house opened (UI.attach): the welcome the first time, else the window of the mode.
    function UI.auctionHouseShown()
        if not F.db.introSeen then
            F.db.introSeen = true
            UI.showWelcome()
        elseif UI.simpleMode() then
            UI.showSimple()
        end
    end

    function UI.auctionHouseClosed()
        if UI.simple then
            UI.simple:Hide()
        end
        if UI.welcomeFrame then
            UI.welcomeFrame:Hide()
        end
    end

    -- The simple window --------------------------------------------------------------------------------
    local state = { tab = "buy", offset = 0 }
    UI.simpleState = state

    local function dealRows()
        local out = {}
        for _, d in ipairs(F.Deals.list) do
            out[#out + 1] = {
                key = d.key,
                link = d.link,
                detail = string.format(L("Buy %d for %s"), d.qty or 1, U.money(d.cost or 0)),
                value = U.finite(d.profit) and "+" .. U.money(d.profit) or "",
                good = true,
            }
        end
        return out
    end

    local function sellRows(list)
        local out, counts = {}, F.Trade.bagCounts()
        for _, item in ipairs(list) do
            -- What a click posts at; without a fresh price the Sell page's estimate, marked "~".
            local price = F.Trade.clickPrice(item)
            local quote = not price and F.Trade.quote(item.key, item.id)
            local guess = quote and U.finite(quote.post) and quote.post > 0 and "~ " .. U.money(quote.post)
            out[#out + 1] = {
                key = item.key,
                link = item.link,
                detail = string.format(L("%d in your bags"), counts[item.key] or 0),
                value = price and U.money(price) or guess or L("price not checked"),
                good = price ~= nil,
            }
        end
        return out
    end

    local STATUS = { sold = "sold", undercut = "undercut", cheapest = "cheapest", alone = "only yours" }

    local function auctionRows()
        local out = {}
        for _, a in ipairs(F.Trade.owned or {}) do
            local status = F.Trade.ownedStatus(a)
            out[#out + 1] = {
                key = a.key or ("i:" .. a.id),
                link = a.link,
                detail = string.format(L("%d at %s each"), a.qty, U.money(a.price or 0)),
                value = L(STATUS[status] or "not checked"),
                good = status ~= "undercut",
            }
        end
        return out
    end

    local TABS = {
        {
            id = "buy",
            label = "Buy",
            amount = "Profit",
            rows = dealRows,
            empty = "No deals yet. Scan the auction house.",
        },
        {
            id = "sell",
            label = "Sell",
            amount = "Price each",
            rows = sellRows,
            empty = "Nothing in your bags to post.",
        },
        {
            id = "auctions",
            label = "My auctions",
            amount = "Status",
            rows = auctionRows,
            empty = "You have no auctions.",
        },
    }

    local function tabOf(id)
        for _, t in ipairs(TABS) do
            if t.id == id then
                return t
            end
        end
        return TABS[1]
    end

    -- What the services see while this window is the one in use (Engine.screen).
    function UI.simpleScreen(screen)
        local w = UI.simple
        if not (w and w:IsShown()) then
            return false
        end
        screen.frame, screen.shown, screen.simple = true, true, true
        screen.section = state.tab == "buy" and "deals" or state.tab == "sell" and "sell" or "auctions"
        screen.filter, screen.selected, screen.selectedAt = "all", state.selected, state.selectedAt
        screen.buyHoverKey, screen.vendorOrder, screen.order = state.hover, nil, nil
        screen.pointer = w.IsMouseOver and w:IsMouseOver() and true or false
        return true
    end

    local function select_(key)
        local op = F.Trade.op
        if op and (op.state == "quote" or op.state == "quoted") and not F.Trade.matchesQuote(key, "all") then
            F.Trade.cancel() -- Confirm must never buy an item other than the selected one
        end
        state.selected, state.selectedAt = key, F.Engine.clock()
        if state.tab == "buy" and key then
            F.Trade.checkSelection(key)
        end
    end

    -- A deal picked for the player (the buy keys) is highlighted here too.
    F.Engine.listen("select", function(key)
        local w = UI.simple
        if w and w:IsShown() and state.tab == "buy" then
            state.selected, state.selectedAt = key, F.Engine.clock()
        end
    end)

    local function say(why)
        if why then
            F.Engine.notify(why)
        end
    end

    local function primary()
        if state.tab == "buy" then
            if state.selected then
                UI.buyDeal(state.selected, "all")
            end
        elseif state.tab == "sell" then
            local _, why = F.Trade.postAll(true)
            say(why)
        else
            local _, why = F.Trade.cancelNextUndercut()
            say(why)
        end
    end

    -- Check all, as on the tab: every entry of the open list is searched again, one after another; Stop
    -- while that (or anything else queued) runs.
    local function secondary()
        if F.Deals.stoppingWork() then
            F.Deals.stopAll()
            UI.refresh()
            return
        end
        local keys = {}
        if state.tab == "auctions" then
            keys = F.Trade.ownedKeys()
        else
            for _, e in ipairs(state.tab == "sell" and F.Trade.toPostAll(true) or F.Deals.list) do
                keys[#keys + 1] = e.key
            end
        end
        if #keys > 0 then
            F.Engine.message = nil
            local scope = state.tab == "buy" and "deals:all" or state.tab
            F.Deals.startBatch(scope, keys, state.tab == "buy")
            F.Engine.changed()
            UI.refresh()
        end
    end

    -- A tab with the art of the tab's menu entries, laid out as the game's category buttons: the button
    -- is 21 high, its plate 32 (the art has an empty strip below), the selection and highlight 21. A
    -- plate stretched over the button drew the caption low and the selection below the other tabs.
    local function tabButton(parent, width, caption, onClick)
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(width, 21)
        local function art(layer, atlas, w, h, point, x)
            local t = b:CreateTexture(nil, layer)
            t:SetAtlas(atlas)
            t:SetSize(w, h)
            t:SetPoint(point, b, point, x, 0)
            return t
        end
        art("BACKGROUND", "auctionhouse-nav-button", width + 4, 32, "TOPLEFT", -2)
        b.selected = art("ARTWORK", "auctionhouse-nav-button-select", width, 21, "LEFT", 0)
        b.selected:SetBlendMode("ADD")
        art("HIGHLIGHT", "auctionhouse-nav-button-highlight", width, 21, "LEFT", 0)
        local label = text(b, "GameFontNormal")
        label:SetPoint("CENTER", b, "CENTER", 0, 0)
        label:SetText(caption)
        b:SetScript("OnClick", function()
            F.Engine.input()
            onClick()
            UI.refresh()
        end)
        return b
    end

    -- Shift-click, as on the game's own items: into the chat line while one is typed, else the item's
    -- name goes into the auction house's search box and the Buy tab searches for it.
    local function lookUp(key, link)
        local item = U.parseKey(key)
        local itemLink = link or (item and select(2, U.itemInfo(item.id)))
        if F.Compat.typingChat() then
            if itemLink then
                F.Compat.insertLink(itemLink)
            end
            return
        end
        local name = U.linkName(itemLink) or (item and U.itemInfo(item.id))
        if not name or not F.AH.isOpen() then
            return
        end
        showBuyTab()
        local bar = AuctionHouseFrame and rawget(AuctionHouseFrame, "SearchBar")
        local box = bar and rawget(bar, "SearchBox")
        if box then
            box:SetText(name)
        end
        F.AH.playerBrowse(name)
    end

    local function createRow(page, i)
        local r = CreateFrame("Button", nil, page)
        r:SetSize(WIDTH - 46, ROW) -- room on the right for the scrollbar
        r:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -50 - (i - 1) * ROW)
        local function art(layer, atlas)
            local t = r:CreateTexture(nil, layer)
            t:SetAtlas(atlas)
            t:SetAllPoints()
            return t
        end
        if i % 2 == 0 then
            art("BACKGROUND", "auctionhouse-rowstripe-1")
        end
        art("HIGHLIGHT", "auctionhouse-ui-row-highlight"):SetBlendMode("ADD")
        r.mark = art("ARTWORK", "auctionhouse-ui-row-select")
        r.mark:SetBlendMode("ADD")
        r.mark:SetAlpha(0.55)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(28, 28)
        r.icon:SetPoint("LEFT", r, "LEFT", 6, 0)
        r.value = text(r, "GameFontHighlight")
        r.value:SetPoint("RIGHT", r, "RIGHT", -8, 0)
        r.value:SetJustifyH("RIGHT")
        r.name = text(r, "GameFontHighlight")
        r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 44, -6)
        r.name:SetPoint("RIGHT", r.value, "LEFT", -8, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.detail = text(r, "GameFontDisableSmall")
        r.detail:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 44, 6)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnClick", function(self, mouse)
            F.Engine.input()
            if F.historyClick(self, mouse) then
                return
            end
            if self.key and IsModifiedClick and IsModifiedClick("CHATLINK") then
                lookUp(self.key, self.link)
                return
            end
            select_(self.key)
            UI.refresh()
        end)
        r:SetScript("OnEnter", function(self)
            if self.key then
                UI.showTooltip(self, self.key, self.link)
            end
        end)
        r:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        return r
    end

    local function progressBar(w)
        local back = CreateFrame("Frame", nil, w)
        back:SetPoint("TOPLEFT", w, "TOPLEFT", 8, -64)
        back:SetPoint("TOPRIGHT", w, "TOPRIGHT", -8, -64)
        back:SetHeight(20)
        local shade = back:CreateTexture(nil, "BACKGROUND")
        shade:SetAllPoints()
        shade:SetColorTexture(0, 0, 0, 0.6)
        local bar = CreateFrame("StatusBar", nil, back)
        bar:SetPoint("TOPLEFT", back, "TOPLEFT", 2, -2)
        bar:SetPoint("BOTTOMRIGHT", back, "BOTTOMRIGHT", -2, 2)
        bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        bar:SetStatusBarColor(0.8, 0.6, 0.05)
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0)
        bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bar.text:SetPoint("LEFT", bar, "LEFT", 6, 0)
        bar.text:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
        bar.text:SetWordWrap(false)
        return bar
    end

    -- Prices are read as soon as the Sell tab shows its items, so the first press already posts.
    local function readSellPrices(list)
        if not list or not F.AH.isOpen() then
            state.asked = nil
            return
        end
        state.asked = state.asked or {}
        local now, due = F.Engine.clock(), {}
        for _, item in ipairs(list) do
            if now - (state.asked[item.key] or -1000) > 300 then
                state.asked[item.key] = now
                due[#due + 1] = item
            end
        end
        if #due > 0 then
            F.Trade.readPrices(due)
        end
    end

    -- The game takes one post for each press of a button or key, never several. A notch of the wheel
    -- over the button counts as a press, so while the mouse is there rolling posts item after item. The
    -- binding is a temporary one of our own frame: nothing in the player's key bindings changes.
    local function wheelPost(w)
        local press = CreateFrame("Button", "ForeverFlipWheelPost", w)
        press:RegisterForClicks("AnyDown")
        press:SetScript("OnClick", function()
            w.main:Click()
        end)
        local function fighting()
            return InCombatLockdown and InCombatLockdown()
        end
        function w.holdWheel()
            if state.tab ~= "sell" or fighting() or not SetOverrideBindingClick then
                return
            end
            w:EnableMouseWheel(false) -- or the window would take the wheel to scroll its list
            for _, key in ipairs({ "MOUSEWHEELUP", "MOUSEWHEELDOWN" }) do
                SetOverrideBindingClick(press, true, key, "ForeverFlipWheelPost", "LeftButton")
            end
            if GameTooltip then
                GameTooltip:SetOwner(w.main, "ANCHOR_TOP")
                GameTooltip:SetText(L("Roll the mouse wheel here: one item is posted per notch."), 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end
        function w.releaseWheel()
            w:EnableMouseWheel(true)
            if ClearOverrideBindings and not fighting() then
                ClearOverrideBindings(press)
            end
            if GameTooltip then
                GameTooltip:Hide()
            end
        end
        -- Bindings cannot be cleared once combat locks them: this event comes just before.
        press:SetScript("OnEvent", function()
            w.releaseWheel()
        end)
        press:RegisterEvent("PLAYER_REGEN_DISABLED")
        w.wheelPress = press
    end

    local function createSimple()
        local w = window("ForeverFlipSimple", WIDTH, HEIGHT, "ForeverFlip")
        w.remember = "simpleAt"
        w.scan = action(w, "Full scan", 110, function()
            UI.scanClick()
        end)
        w.scan:SetPoint("TOPRIGHT", w, "TOPRIGHT", -8, -32)
        w.say = text(w, "GameFontNormal")
        w.say:SetPoint("TOPLEFT", w, "TOPLEFT", 66, -30)
        w.say:SetPoint("RIGHT", w.scan, "LEFT", -6, 0)
        w.say:SetJustifyH("LEFT")
        w.say:SetWordWrap(false)
        w.sub = text(w, "GameFontHighlightSmall")
        w.sub:SetPoint("TOPLEFT", w, "TOPLEFT", 66, -46)
        w.sub:SetPoint("RIGHT", w.scan, "LEFT", -6, 0)
        w.sub:SetJustifyH("LEFT")
        w.sub:SetWordWrap(false)

        w.progress = progressBar(w)

        local page = inset(w, "auctionhouse-background-index")
        page:SetPoint("TOPLEFT", w, "TOPLEFT", 6, -88)
        page:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -6, 40)
        w.tabs = {}
        local third = (WIDTH - 20) / #TABS
        for i, t in ipairs(TABS) do
            local b = tabButton(page, third - 2, L(t.label), function()
                state.tab, state.offset = t.id, 0
                F.Engine.message = nil -- the last tab's news
                select_(nil)
            end)
            b:SetPoint("TOPLEFT", page, "TOPLEFT", 4 + (i - 1) * third, -8)
            w.tabs[t.id] = b
        end
        local header = CreateFrame("Frame", nil, page)
        header:SetSize(WIDTH - 46, 16)
        header:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -34)
        w.column = text(header, "GameFontNormalSmall")
        w.column:SetPoint("LEFT", header, "LEFT", 6, 0)
        w.amount = text(header, "GameFontNormalSmall")
        w.amount:SetPoint("RIGHT", header, "RIGHT", -8, 0)
        local function wheel(_, delta)
            state.offset = math.max(0, state.offset - delta)
            UI.refresh()
        end
        w.bar = UI.scrollBar(page, header, ROWS * ROW, function(offset)
            state.offset = offset
            UI.refresh()
        end, wheel)
        w.rows = {}
        for i = 1, ROWS do
            w.rows[i] = createRow(page, i)
        end
        w:EnableMouseWheel(true)
        w:SetScript("OnMouseWheel", wheel)
        w.empty = page:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
        w.empty:SetPoint("LEFT", page, "LEFT", 30, 20)
        w.empty:SetPoint("RIGHT", page, "RIGHT", -30, 20)
        w.message = page:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        w.message:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 10, 8)
        w.message:SetPoint("RIGHT", page, "RIGHT", -10, 0)
        w.message:SetJustifyH("CENTER")

        w.expert = action(w, "Expert mode", 110, function()
            UI.setMode("expert")
        end)
        w.expert:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 8, 9)
        w.main = action(w, "Buy", 150, primary)
        w.main:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -8, 9)
        w.second = action(w, "Check all", 116, secondary)
        w.second:SetPoint("RIGHT", w.main, "LEFT", -4, 0)
        wheelPost(w)
        -- The button is greyed while a post is on its way: the wheel must still be held and released.
        if w.main.SetMotionScriptsWhileDisabled then
            w.main:SetMotionScriptsWhileDisabled(true)
        end
        w.main:SetScript("OnEnter", function()
            w.holdWheel()
            if state.tab == "buy" and state.selected then
                state.hover = state.selected
                F.Trade.prepareBuy(state.selected, "all")
            end
        end)
        w.main:SetScript("OnLeave", function()
            w.releaseWheel()
            state.hover = nil
        end)
        w:SetScript("OnHide", function()
            w.releaseWheel()
            state.hover, state.asked = nil, nil
            select_(nil)
        end)
        UI.simple = w
        return w
    end

    function UI.showSimple()
        local w = UI.simple or createSimple()
        place(w)
        w:Show()
        UI.refresh()
    end

    local function advice(rows)
        local last = F.Scan.last
        if F.Scan.busy() then
            return L("Scanning the auction house...")
        elseif not last then
            return L("Start with a full scan.")
        elseif rows == 0 then
            return L("Nothing to do here right now.")
        elseif state.tab == "buy" then
            return state.selected and L("Press Buy when it is ready.") or L("Pick a deal below.")
        elseif state.tab == "sell" then
            return L("One item per click or wheel notch.")
        end
        return L("Each click cancels one undercut auction.")
    end

    local function refreshProgress(w)
        local line, share = UI.runningWork()
        local running = line ~= nil
        if not line then
            local cooldown = math.floor(F.Scan.cooldown())
            local last = F.Scan.last
            line = last and string.format(L("Last full scan: %s"), UI.age(last.at)) or L("No full scan yet.")
            if cooldown > 0 then
                share = math.max(0, 1 - cooldown / F.Scan.window())
                line = line
                    .. "  •  "
                    .. string.format(L("Full scan in %d:%02d"), math.floor(cooldown / 60), cooldown % 60)
            end
        end
        if running then
            w.progress:SetStatusBarColor(0.8, 0.6, 0.05)
        else
            w.progress:SetStatusBarColor(0.15, 0.3, 0.45)
        end
        w.progress:SetValue(share or 0)
        w.progress.text:SetText(line)
    end

    function UI.refreshSimple()
        local w = UI.simple
        if not (w and w:IsShown()) then
            return
        end
        -- The Sell tab's items, read from the bags once for the whole refresh.
        local list = state.tab == "sell" and F.Trade.toPostAll(true) or nil
        readSellPrices(list)
        local tab = tabOf(state.tab)
        local rows = tab.rows(list)
        state.offset = math.max(0, math.min(state.offset, #rows - ROWS))
        local found = false
        for _, e in ipairs(rows) do
            found = found or e.key == state.selected
        end
        if state.selected and not found then
            select_(nil)
        end
        w.say:SetText(advice(#rows))
        w.sub:SetText(UI.houseName())
        refreshProgress(w)
        w.scan:SetText(F.Scan.busy() and L("Stop scan") or F.Scan.cooldown() > 0 and L("Quick scan") or L("Full scan"))
        w.scan:SetEnabled(UI.scanReady())
        for _, t in ipairs(TABS) do
            w.tabs[t.id].selected:SetShown(t.id == state.tab)
        end
        for i, r in ipairs(w.rows) do
            local e = rows[i + state.offset]
            if e then
                local item = U.parseKey(e.key)
                r.key, r.link = e.key, e.link
                r.icon:SetTexture(icon(item.id))
                r.name:SetText((nameOf(e.key, e.link):gsub("|h%[(.-)%]|h", "|h%1|h")))
                r.detail:SetText(e.detail)
                r.value:SetText((e.good and UI.C.good or UI.C.gold) .. e.value .. "|r")
                r.mark:SetShown(e.key == state.selected)
                r:Show()
            else
                r.key, r.link = nil, nil
                r:Hide()
            end
        end
        w.bar.update(state.offset, #rows, ROWS)
        w.column:SetText(
            #rows > ROWS
                    and string.format(
                        "%s " .. UI.C.dim .. "(%d-%d / %d)|r",
                        L("Item"),
                        state.offset + 1,
                        state.offset + ROWS,
                        #rows
                    )
                or L("Item")
        )
        w.amount:SetText(L(tab.amount))
        w.empty:SetText(L(tab.empty))
        w.empty:SetShown(#rows == 0)
        local message = F.Engine.message
        if message and F.Engine.clock() - (F.Engine.messageAt or 0) < 20 then
            w.message:SetText(L(MESSAGES[message] or message))
        else
            w.message:SetText("")
        end

        local stop = F.Deals.stoppingWork()
        w.second:SetText(L(stop and "Stop" or "Check all"))
        w.second:SetEnabled(
            stop and true
                or #rows > 0 and F.AH.isOpen() and not F.Trade.busy() and not F.Scan.blocking() and true
                or false
        )
        if state.tab == "buy" then
            local caption, ready = UI.buyState(state.selected and F.Deals.get(state.selected, "all"))
            w.main:SetText(caption)
            w.main:SetEnabled(ready)
        elseif state.tab == "sell" then
            w.main:SetText(
                F.Trade.postReady(list) and string.format(L("Post next (%d)"), #list) or L("Check prices, then post")
            )
            w.main:SetEnabled(#list > 0 and not F.Trade.posting and F.Trade.wayReady())
        else
            local n = #F.Trade.undercutList()
            w.main:SetText(string.format(L("Cancel undercut (%d)"), n))
            w.main:SetEnabled(n > 0)
        end
    end
end)
