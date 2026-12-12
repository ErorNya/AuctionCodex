-- Auction Codex window: Settings pages.
-- Moved from UI.lua as it was and loaded after it (AuctionCodex.toc); locals of the
-- earlier UI files come through UI.shared.
local UI = AuctionCodex.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local text = S.text
local button = S.button
local editbox = S.editbox
local hint = S.hint

-- Settings page ------------------------------------------------------------------------------------
-- Seven pages, opened from the menu (UI.GROUPS): General (the numbers, with Limits and the Market
-- reset), Automation (what runs by itself, and the notices), Display, Key bindings, Sharing,
-- Messages and Data (what was learned, and the two resets).
-- The model's settings cards: a panel with its title in small capitals on a header band, and rows
-- of a label with its explanation in grey under it, the control at the row's right end, a hairline
-- between rows. `side` 1 is the left half of the page, 2 the right; `y` the card's top.
UI.SET_HEAD, UI.SET_ROW = 30, 38
local function card(p, title, side, y, rows)
    local c = CreateFrame("Frame", nil, p)
    local half = UI.PAGE_GAP / 2
    if side == 1 then
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 0, y)
        c:SetPoint("RIGHT", p, "CENTER", -half, 0)
    else
        c:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, y)
        c:SetPoint("LEFT", p, "CENTER", half, 0)
    end
    c:SetHeight(UI.SET_HEAD + rows * UI.SET_ROW)
    UI.theme.panel(c, UI.theme.rgb.panel, UI.theme.rgb.hair)
    local band = c:CreateTexture(nil, "BORDER")
    local hd = UI.theme.rgb.head
    band:SetColorTexture(hd[1], hd[2], hd[3], 1)
    band:SetPoint("TOPLEFT", c, "TOPLEFT", 1, -1)
    band:SetPoint("TOPRIGHT", c, "TOPRIGHT", -1, -1)
    band:SetHeight(UI.SET_HEAD - 1)
    local t = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if UI.theme.mono then
        t:SetFontObject(UI.theme.mono("CodexCardHead", 10, UI.theme.rgb.blue) or "GameFontNormalSmall")
    end
    t:SetPoint("LEFT", c, "TOPLEFT", 14, -UI.SET_HEAD / 2)
    t:SetText(string.upper(L(title)))
    c.title = t
    c.count = 0
    -- The next row: its label and grey line, a hairline above it; returns the row's vertical
    -- middle (from the card's top) for the control.
    function c.row(label, about)
        local top = -(UI.SET_HEAD + c.count * UI.SET_ROW)
        local line = c:CreateTexture(nil, "ARTWORK")
        local h = c.count == 0 and UI.theme.rgb.hair or UI.theme.rgb.line
        line:SetColorTexture(h[1], h[2], h[3], 1)
        line:SetHeight(1)
        line:SetPoint("TOPLEFT", c, "TOPLEFT", 1, top)
        line:SetPoint("TOPRIGHT", c, "TOPRIGHT", -1, top)
        local name = text(c, "GameFontHighlight")
        name:SetPoint("TOPLEFT", c, "TOPLEFT", 14, top - (about and 5 or 12))
        name:SetPoint("RIGHT", c, "RIGHT", -110, 0)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        name:SetText(L(label))
        local a
        if about then
            a = text(c, "GameFontHighlightSmall")
            a:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
            a:SetPoint("RIGHT", c, "RIGHT", -110, 0)
            a:SetJustifyH("LEFT")
            a:SetWordWrap(false)
            a:SetText(UI.C.dim .. L(about) .. "|r")
        end
        c.count = c.count + 1
        return top - UI.SET_ROW / 2, name, a
    end
    return c
end
UI.settingsCard = card

-- A setting's box at the right end of a card row.
local function cardBox(c, f)
    local mid = c.row(f[2], f[5])
    local e = editbox(c, 86)
    e:SetPoint("RIGHT", c, "TOPRIGHT", -12, mid)
    e:SetJustifyH("RIGHT")
    e.field = f
    hint(e, f[2], f[5])
    e:SetScript("OnTextChanged", UI.updateSave)
    return e
end

-- A switch at the right end of a card row; `body` is its tooltip, `about` the grey line.
local function cardCheck(c, label, body, checked, onClick, about)
    local mid, name = c.row(label, about)
    local box = CreateFrame("CheckButton", nil, c, "UICheckButtonTemplate")
    UI.skin("check", box)
    box:SetSize(40, 20)
    box:SetPoint("RIGHT", c, "TOPRIGHT", -12, mid)
    box:SetChecked(checked)
    box:SetScript("OnClick", function(self, ...)
        return F.Log.action("check " .. tostring(label) .. " " .. tostring(self:GetChecked()), onClick, self, ...)
    end)
    box.label = name
    if body then
        hint(box, label, body)
    end
    return box
end

-- A number as typed in a settings box, a decimal comma ("12,5") and a percent sign ("15%") allowed.
-- Nil for anything else, a negative or an endless number: that box keeps its value, and Save says so.
local function typedNumber(s)
    local plain = tostring(s or ""):gsub(",", "."):gsub("%%", "")
    local v = tonumber(plain)
    if U.finite(v) and v >= 0 then
        return v
    end
end

-- The pages in menu order (UI.GROUPS has the same ids as settings:<id>).
UI.SETTING_PAGES = { "general", "auto", "display", "keys", "share", "messages", "data" }

-- The model's three tabs, each its pages' sections one under another in a scrolling frame, with
-- the height each section needs (nil: the page's whole height, for a section whose buttons sit at
-- its foot).
UI.SETTING_TABS = {
    { id = "settings:display", pages = { "display", "messages", "share", "keys" } },
    { id = "settings", pages = { "general", "auto" } },
    { id = "settings:data", pages = { "data" } },
}
UI.SETTING_HEIGHT = { general = nil, auto = 540, display = 350, messages = 290, share = 330, keys = 320, data = 300 }
UI.SETTING_GAP = 12

-- The tab (its menu id) that holds a settings page id ("settings:keys" -> "settings:display").
function UI.settingTabOf(id)
    if type(id) ~= "string" or id:sub(1, 8) ~= "settings" then
        return nil
    end
    local page = id:match("^settings:(%a+)$") or "general"
    for _, tab in ipairs(UI.SETTING_TABS) do
        for _, name in ipairs(tab.pages) do
            if name == page then
                return tab.id
            end
        end
    end
end

function UI.createSettings(p)
    UI.settingFrames = {}
    UI.settingScrolls = {}
    UI.settingSection = {}
    for _, tab in ipairs(UI.SETTING_TABS) do
        local scroll = CreateFrame("ScrollFrame", nil, p)
        scroll:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
        scroll:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(600, 600)
        if scroll.SetScrollChild then
            scroll:SetScrollChild(child)
        end
        scroll.child, scroll.tab = child, tab
        -- The model's thin scroll bar at the right edge, shown when the sections are taller.
        local thumb = UI.theme and UI.theme.rect(scroll, "OVERLAY", 0, UI.theme.rgb.hair)
        if thumb then
            thumb:SetWidth(3)
            thumb:Hide()
        end
        scroll.thumb = thumb
        local function layout()
            -- Before the window has its size (or where the client cannot tell) the page's usual size.
            local w = tonumber((scroll:GetWidth())) or 0
            local h = tonumber((scroll:GetHeight())) or 0
            if w <= 0 then
                w = 906
            end
            if h <= 0 then
                h = 560
            end
            local y = 0
            for _, name in ipairs(tab.pages) do
                local frame = UI.settingFrames[name]
                local fh = UI.SETTING_HEIGHT[name] or h
                frame:ClearAllPoints()
                frame:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
                frame:SetSize(w - 8, fh)
                UI.settingSection[name] = y
                y = y + fh + UI.SETTING_GAP
            end
            y = y - UI.SETTING_GAP
            child:SetSize(w, math.max(h, y))
            scroll.codexRange = math.max(0, y - h)
            if thumb then
                thumb:SetShown(scroll.codexRange > 0)
                if scroll.codexRange > 0 then
                    local size = math.max(24, h * h / y)
                    local at = (rawget(scroll, "codexOffset") or 0) / scroll.codexRange * (h - size)
                    thumb:ClearAllPoints()
                    thumb:SetHeight(size)
                    thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 0, -at)
                end
            end
        end
        function scroll.to(offset)
            scroll.codexOffset = math.max(0, math.min(rawget(scroll, "codexRange") or 0, offset or 0))
            if scroll.SetVerticalScroll then
                scroll:SetVerticalScroll(scroll.codexOffset)
            end
            layout()
        end
        scroll.layout = layout
        if scroll.EnableMouseWheel then
            scroll:EnableMouseWheel(true)
        end
        scroll:SetScript("OnMouseWheel", function(_, delta)
            scroll.to((rawget(scroll, "codexOffset") or 0) - delta * 60)
        end)
        scroll:SetScript("OnSizeChanged", layout)
        UI.settingScrolls[tab.id] = scroll
        for _, name in ipairs(tab.pages) do
            local frame = CreateFrame("Frame", nil, child)
            frame:SetPoint("TOPLEFT", child, "TOPLEFT", 0, 0)
            frame:SetSize(600, UI.SETTING_HEIGHT[name] or 600)
            UI.settingFrames[name] = frame
        end
    end
    UI.createGeneralSettings(UI.settingFrames.general)
    UI.createAutoSettings(UI.settingFrames.auto)
    UI.createDisplaySettings(UI.settingFrames.display)
    UI.createKeySettings(UI.settingFrames.keys)
    UI.createShareSettings(UI.settingFrames.share)
    UI.createMessageSettings(UI.settingFrames.messages)
    UI.createDataSettings(UI.settingFrames.data)
    for _, scroll in pairs(UI.settingScrolls) do
        scroll.layout()
    end
    UI.setSettingsFrame("general")
end

-- Messages: Auction Codex's chat tab (Log.lua), which categories also go to the general chat, and
-- the error sound.
function UI.createMessageSettings(p)
    -- Left: the chat tab and what also goes to the general chat; right: the sound and the trace.
    local tab = card(p, "Chat tab", 1, 0, 1)
    local mid, _, state = tab.row("Auction Codex tab", "")
    UI.logTabButton = button(tab, "Show the Auction Codex tab", 190, function()
        F.Log.show()
        UI.refreshMessages()
    end)
    UI.logTabButton:SetPoint("RIGHT", tab, "TOPRIGHT", -12, mid)
    hint(
        UI.logTabButton,
        "Chat tab",
        "Errors, deals, sales and scan notes go to the Auction Codex tab of your chat. It is made once; if you close it, make it again here or with /ff log."
    )
    UI.logTabState = state
    state:SetPoint("RIGHT", UI.logTabButton, "LEFT", -8, 0)

    local y = -(UI.SET_HEAD + UI.SET_ROW) - UI.PAGE_GAP
    local echo = card(p, "Also in the general chat", 1, y, #F.Log.ECHOED)
    UI.logEchoBoxes = {}
    for _, category in ipairs(F.Log.ECHOED) do
        UI.logEchoBoxes[category] = cardCheck(
            echo,
            "|cff" .. F.Log.COLORS[category] .. L(F.Log.LABELS[category]) .. "|r",
            nil,
            F.Log.echoes(category),
            function(self)
                F.Log.setEcho(category, self:GetChecked())
            end
        )
    end
    local sound = card(p, "Sound", 2, 0, 1)
    UI.logSoundBox = cardCheck(sound, "Sound for errors", nil, F.Log.soundOn(), function(self)
        F.db.settings.logSound = self:GetChecked() and true or false
    end)
    -- Developer: the saved trace (Log.trace, /ff trace) and DEV mode, which adds every action.
    local dev = card(p, "Developer", 2, -(UI.SET_HEAD + UI.SET_ROW) - UI.PAGE_GAP, 3)
    UI.traceBox = cardCheck(
        dev,
        "Trace searches, checks and slow moments",
        "Saves what each search and Check all waited for and every moment the game waited for Auction Codex. /ff trace shows it; the whole trace is in the saved file.",
        F.Log.tracing(),
        function(self)
            if self:GetChecked() then
                F.db.settings.trace = nil
            else
                F.db.settings.trace = false
            end
            UI.refreshMessages()
        end
    )
    UI.devBox = cardCheck(
        dev,
        "DEV: trace every action",
        "Also saves every game event, click, opened page and the time of each part of a frame. For finding a freeze; the trace keeps the last 2000 lines.",
        F.Log.dev(),
        function(self)
            F.db.settings.dev = self:GetChecked() and true or nil
            if F.db.settings.dev then
                F.db.settings.trace = nil
            end
            UI.refreshMessages()
        end
    )
    local traceMid = dev.row("Trace")
    UI.traceShowButton = button(dev, "Show trace", 110, function()
        for _, line in ipairs(F.Log.traceCommand("")) do
            F.Log.add("info", line, { chat = true, raw = true })
        end
    end)
    UI.traceClearButton = button(dev, "Clear trace", 110, function()
        F.Log.clearTrace()
        UI.refreshMessages()
    end)
    UI.traceClearButton:SetPoint("RIGHT", dev, "TOPRIGHT", -12, traceMid)
    UI.traceShowButton:SetPoint("RIGHT", UI.traceClearButton, "LEFT", -4, 0)
    p:SetScript("OnShow", UI.refreshMessages)
end

-- The clean start (Settings > Data, /ff reset): asked first, then everything but the settings
-- is left out of the file at the reload (Core, PLAYER_LOGOUT).
function UI.confirmReset()
    local function reset()
        F.resetPending = true
        if ReloadUI then
            ReloadUI()
        end
    end
    if not StaticPopupDialogs or not StaticPopup_Show then
        return
    end
    StaticPopupDialogs.AUCTIONCODEX_RESET = {
        text = L(
            "Reset all Auction Codex data?\n\nPrices, sales history, journals, positions and the shopping list of every character are forgotten for good. Settings stay. The interface reloads now."
        ),
        button1 = L("Reset"),
        button2 = L("Cancel"),
        OnAccept = reset,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    UI.popup("AUCTIONCODEX_RESET", true)
end

function UI.refreshMessages()
    if not UI.logEchoBoxes then
        return
    end
    for category, box in pairs(UI.logEchoBoxes) do
        box:SetChecked(F.Log.echoes(category))
    end
    UI.logSoundBox:SetChecked(F.Log.soundOn())
    UI.traceBox:SetChecked(F.Log.tracing())
    UI.devBox:SetChecked(F.Log.dev())
    UI.logTabState:SetText(
        F.Log.chatFrame() and L("The tab is open.") or UI.C.dim .. L("There is no Auction Codex tab now.") .. "|r"
    )
end

-- Limits (once the Safety page, now a section of General): the vendor price margin, the spending
-- limit and the lots left for others, in two columns from `top`. What Auction Codex learned is on the
-- Data page (UI.refreshSafety). The page's Save saves these boxes too (UI.saveSafety).
-- { setting, short label, column, row, full explanation (tooltip) }
local LIMIT_FIELDS = {
    { "vendorMargin", "Vendor price margin, %", 1, 0, "Vendor prices of deals count less by this safety margin, %" },
    {
        "spendLimit",
        "Gold per visit (0 = no limit)",
        2,
        0,
        "Gold one auction house visit may spend on deals (0 = no limit)",
    },
    { "leaveLots", "Units left for others", 1, 1, "Cheap units of a vendor deal left for other buyers" },
}

function UI.createSafetySettings(c)
    UI.safetyBoxes = {}
    for i, f in ipairs(LIMIT_FIELDS) do
        UI.safetyBoxes[i] = cardBox(c, f)
    end
    UI.loadSafety()
end

-- Saves the Limits boxes; true when one of them held no number (it keeps its saved value).
function UI.saveSafety()
    local bad = false
    for _, e in ipairs(UI.safetyBoxes or {}) do
        local key = e.field[1]
        local v = typedNumber(e:GetText())
        if not v then
            bad = true
        elseif key == "spendLimit" then
            -- Gold with its fraction (0.5 is 50 silver), kept to the copper: a limit floored to
            -- 0 would mean no limit at all.
            F.db.settings[key] = v > 0 and math.max(1, math.floor(v * 10000 + 0.5)) / 10000 or 0
        elseif key == "vendorMargin" then
            F.db.settings[key] = U.clamp(math.floor(v), 0, 90)
        else
            F.db.settings[key] = math.floor(v)
        end
    end
    UI.loadSafety()
    return bad
end

function UI.loadSafety()
    for _, e in ipairs(UI.safetyBoxes or {}) do
        e:SetText(tostring(F.db.settings[e.field[1]] or 0))
        e.saved = e:GetText()
    end
    UI.updateSave()
end

-- True when a box of the page holds other text than was loaded into it: only then has Save
-- something to do (the check boxes and presets are saved at once).
function UI.settingsChanged()
    for _, list in ipairs({ UI.settingBoxes or {}, UI.safetyBoxes or {} }) do
        for _, e in ipairs(list) do
            if e.saved ~= nil and e:GetText() ~= e.saved then
                return true
            end
        end
    end
    return false
end

function UI.updateSave()
    if UI.saveButton then
        UI.saveButton:SetEnabled(UI.settingsChanged())
    end
end

-- What the saved file holds (Settings, Data): the items with prices on this house and on all, the
-- journal and the stock of this character, the last full scan, and what the last logout left out.
function UI.dataSummary()
    local lines = {}
    local here, houses, all = 0, 0, 0
    local scope = F.Engine.scope()
    for id, m in pairs(F.db.markets or {}) do
        if type(m) == "table" and type(m.history) == "table" then
            houses = houses + 1
            local n = 0
            for _ in pairs(m.history) do
                n = n + 1
            end
            all = all + n
            if id == scope then
                here = n
            end
        end
    end
    local c = F.Engine.char()
    local held = 0
    for _ in pairs(c.positions or {}) do
        held = held + 1
    end
    lines[#lines + 1] = string.format(
        L("Saved: prices of %d items on this auction house (%d on %d houses); journal %d entries, %d items in stock."),
        here,
        all,
        houses,
        #(c.journal or {}),
        held
    )
    local last = tonumber(F.db.lastScan)
    lines[#lines + 1] = last and last > 0 and string.format(L("Last full scan: %s."), UI.age(last))
        or L("No full scan yet: prices come with the first one.")
    local dropped = F.db.fitDropped
    if type(dropped) == "table" and (tonumber(dropped.items) or 0) > 0 then
        lines[#lines + 1] = string.format(
            L("At the last logout %d items seen longest ago were left out, so the saved file stays loadable."),
            dropped.items
        )
    end
    return lines
end

function UI.refreshSafety()
    if not UI.safetyText then
        return
    end
    local lines = UI.dataSummary()
    local seen = 0
    for _ in pairs(F.db.vendorSeen or {}) do
        seen = seen + 1
    end
    local differ = F.Merchant.differences()
    lines[#lines + 1] = string.format(
        L("Vendor prices confirmed at merchants: %d; different from the game's item data: %d."),
        seen,
        #differ
    )
    for i = 1, math.min(2, #differ) do
        local d = differ[i]
        local name = U.itemInfo(d.id) or ("item " .. d.id)
        lines[#lines + 1] = string.format("  %s: %s (%s %s)", name, U.money(d.seen), L("game says"), U.money(d.client))
    end
    lines[#lines + 1] = L("Sell an item to any merchant once and its real price is used from then on.")
    local bands, learned = 0, 0
    for _, b in pairs(F.db.deSeen or {}) do
        bands = bands + 1
        if (b.n or 0) >= F.Disenchant.LEARN then
            learned = learned + 1
        end
    end
    lines[#lines + 1] = string.format(
        L("Own disenchants: %d item bands seen, %d used instead of the table (from %d disenchants each)."),
        bands,
        learned,
        F.Disenchant.LEARN
    )
    local limit = tonumber(F.db.settings.spendLimit) or 0
    if limit > 0 then
        lines[#lines + 1] = string.format(
            L("Spent on deals this visit: %s of %s."),
            U.money(F.Engine.spent or 0),
            U.money(limit * 10000)
        )
    end
    if (F.AH.forced or 0) > 0 then
        lines[#lines + 1] = string.format(
            L("The auction house throttle was stuck %d times; Auction Codex went on after 5 seconds."),
            F.AH.forced
        )
    end
    UI.safetyText:SetText(table.concat(lines, "\n"))
end

-- The client did not hand over any saved data. On a first install that is normal; otherwise the
-- file was not read, and playing on would overwrite it at logout. The player decides.
function UI.noSavedData()
    if not StaticPopupDialogs or not StaticPopup_Show then
        F.Log.add(
            "info",
            L("No saved data was loaded. If you used Auction Codex before, type /reload now."),
            { chat = true }
        )
        return
    end
    StaticPopupDialogs.AUCTIONCODEX_NO_DATA = {
        text = L(
            "Auction Codex found no saved data.\n\nFirst time? Press Continue.\n\nUsed it before? The game did not read the file: press Reload. Playing on would replace your history at logout."
        ),
        button1 = L("Reload"),
        button2 = L("Continue"),
        OnAccept = function()
            if ReloadUI then
                ReloadUI()
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = false,
    }
    UI.popup("AUCTIONCODEX_NO_DATA")
end

-- Which Settings page shows (UI.SETTING_PAGES); UI.show calls it for settings:<page>.
function UI.setSettingsFrame(id)
    if not UI.settingFrames or not UI.settingFrames[id] then
        id = "general"
    end
    UI.settingsTab = id
    -- The tab holding the page shows, scrolled to its section; the other tabs hide.
    local tabId = UI.settingTabOf(id == "general" and "settings" or "settings:" .. id)
    for key, scroll in pairs(UI.settingScrolls or {}) do
        scroll:SetShown(key == tabId)
    end
    local shown = {}
    for _, tab in ipairs(UI.SETTING_TABS) do
        for _, name in ipairs(tab.pages) do
            shown[name] = tab.id == tabId
        end
    end
    -- Hidden first, so each section of the tab is shown anew and fills its boxes (their OnShow).
    for _, frame in pairs(UI.settingFrames or {}) do
        frame:Hide()
    end
    for key, frame in pairs(UI.settingFrames or {}) do
        if shown[key] then
            frame:Show()
        end
    end
    local scroll = UI.settingScrolls and UI.settingScrolls[tabId]
    if scroll then
        scroll.layout()
        scroll.to(UI.settingSection[id] or 0)
    end
end

-- Key bindings: click a button, press the key. Right-click clears; Escape cancels.
UI.BINDINGS = {
    { "FOREVERFLIP_BUY", "Buy or confirm the selected deal" },
    { "FOREVERFLIP_BUY_NEXT", "Buy the next best deal (check, buy, confirm)" },
    { "FOREVERFLIP_POST", "Post next bought (then Post all)" },
    { "FOREVERFLIP_CANCEL", "Cancel the next undercut auction" },
    { "FOREVERFLIP_SCAN", "Full scan" },
}
local MODIFIER_KEYS = {
    LSHIFT = true,
    RSHIFT = true,
    LCTRL = true,
    RCTRL = true,
    LALT = true,
    RALT = true,
    UNKNOWN = true,
}

function UI.bindingKey(command)
    return GetBindingKey and GetBindingKey(command) or nil
end

-- Binds `key` to `command` in the character's (or account's) binding set; nil key clears it.
function UI.setBinding(command, key)
    if InCombatLockdown and InCombatLockdown() then
        F.Engine.notify("combat")
        return false
    end
    local old = UI.bindingKey(command)
    while old do
        SetBinding(old)
        local again = UI.bindingKey(command)
        if again == old then
            break
        end
        old = again
    end
    if key then
        SetBinding(key, command)
    end
    if SaveBindings and GetCurrentBindingSet then
        SaveBindings(GetCurrentBindingSet())
    end
    F.Engine.changed()
    return true
end

-- A key press as the game names it in bindings: "CTRL-SHIFT-B".
function UI.keyName(key)
    local prefix = ""
    if IsAltKeyDown and IsAltKeyDown() then
        prefix = prefix .. "ALT-"
    end
    if IsControlKeyDown and IsControlKeyDown() then
        prefix = prefix .. "CTRL-"
    end
    if IsShiftKeyDown and IsShiftKeyDown() then
        prefix = prefix .. "SHIFT-"
    end
    return prefix .. key
end

-- The capture ends without a key: the key page was left, or the auction house closed with it.
function UI.cancelCapture()
    UI.capturing = nil
    if UI.keyCatcher then
        UI.keyCatcher:Hide()
    end
end

function UI.captureKey(command)
    UI.capturing = command
    local c = UI.keyCatcher
    if not c then
        -- A child of the key page that still covers the whole screen: when the page goes (another
        -- page, the game's own tab, the auction house closed) the catcher goes with it, and the next
        -- key the player presses walks or casts again instead of being bound and saved.
        c = CreateFrame("Frame", nil, UI.settingFrames.keys)
        c:SetAllPoints(UIParent)
        c:SetFrameStrata("TOOLTIP")
        if c.EnableKeyboard then
            c:EnableKeyboard(true)
        end
        if c.SetPropagateKeyboardInput then
            c:SetPropagateKeyboardInput(false)
        end
        c:SetScript("OnKeyDown", function(_, key)
            UI.onCapturedKey(key)
        end)
        -- The game runs OnHide when a parent hides too. The catcher then hides by its own flag as
        -- well, or it would come back with the page and swallow a key with nothing waiting for it.
        c:SetScript("OnHide", UI.cancelCapture)
        UI.keyCatcher = c
    end
    c:Show()
    UI.refresh()
end

function UI.onCapturedKey(key)
    local command = UI.capturing
    if not command or MODIFIER_KEYS[key] then
        return
    end
    UI.capturing = nil
    if UI.keyCatcher then
        UI.keyCatcher:Hide()
    end
    if key ~= "ESCAPE" then
        UI.setBinding(command, UI.keyName(key))
    end
    UI.refresh()
end

function UI.createKeySettings(p)
    local keys = card(p, "Key bindings", 1, 0, #UI.BINDINGS)
    keys:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    UI.keyButtons = {}
    for i, b in ipairs(UI.BINDINGS) do
        local mid = keys.row(b[2])
        local key = button(keys, "", 170, function()
            UI.captureKey(b[1])
        end)
        key:SetPoint("RIGHT", keys, "TOPRIGHT", -12, mid)
        if key.RegisterForClicks then
            key:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        end
        key:SetScript("OnClick", function(_, mouse)
            if mouse == "RightButton" then
                UI.setBinding(b[1], nil)
            else
                UI.captureKey(b[1])
            end
        end)
        key.command = b[1]
        UI.keyButtons[i] = key
    end
    local how = card(p, "How to set a key", 1, -(UI.SET_HEAD + #UI.BINDINGS * UI.SET_ROW) - UI.PAGE_GAP, 0)
    how:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    how:SetHeight(UI.SET_HEAD + 52)
    UI.keyText = text(how, "GameFontHighlightSmall")
    UI.keyText:SetPoint("TOPLEFT", how, "TOPLEFT", 14, -UI.SET_HEAD - 10)
    UI.keyText:SetPoint("TOPRIGHT", how, "TOPRIGHT", -14, -UI.SET_HEAD - 10)
    UI.keyText:SetJustifyH("LEFT")
    UI.keyText:SetSpacing(4)
    UI.keyText:SetText(
        L(
            "Click a button, then press the key (with Shift, Ctrl or Alt if you like). Right-click clears a key; Escape cancels. The same keys are in the game's Key Bindings window under AddOns."
        )
    )
end

function UI.refreshKeys()
    for _, b in ipairs(UI.keyButtons or {}) do
        if UI.capturing == b.command then
            b:SetText(UI.C.gold .. L("Press a key...") .. "|r")
        else
            b:SetText(UI.bindingKey(b.command) or L("Not bound"))
        end
    end
end

-- Sharing full scans with other players.
function UI.createShareSettings(p)
    local auto = card(p, "Automatic", 1, 0, 4)
    -- Short labels; the whole sentence is the grey line and the tooltip.
    local function toggle(_, setting, label, body)
        return cardCheck(auto, label, body, F.db.settings[setting], function(self)
            F.db.settings[setting] = self:GetChecked() and true or false
        end, body)
    end
    toggle(
        0,
        "shareReceive",
        "Accept scans from guild and group",
        "Accept full scans shared by guild and group members"
    )
    toggle(1, "shareAuto", "Send my scans to the guild", "Send my full scans to the guild after each scan")
    toggle(
        2,
        "rawScans",
        "Keep scans for Auction Codex Sync",
        "Keep my full scans for the Auction Codex Sync helper (community data)"
    )
    local channel = toggle(
        3,
        "shareChannel",
        "Share with the whole realm",
        "Share full scans with every Auction Codex user of the realm"
    )
    channel:HookScript("OnClick", function(self)
        if self:GetChecked() then
            F.Share.join()
        else
            F.Share.leave()
        end
    end)

    local sendCard = card(p, "Send my price history", 2, 0, 4)
    local send = sendCard.title
    -- What is sent, in the heading's tooltip instead of a paragraph on the page.
    local about = CreateFrame("Frame", nil, sendCard)
    about:SetAllPoints(send)
    hint(
        about,
        "Send my price history",
        "What is shared is your price history of the last 7 days (every full scan of those days, by day: cheapest and usual price, units listed and seen sold) and the prices of your last scan. Received history fills the other player's days and sales data and gives a fresh usual price when theirs is older. It never creates deals by itself, and the other player needs Auction Codex too."
    )
    local toMid = sendCard.row("Send to:")
    UI.shareGroup = button(sendCard, "Group", 90, function()
        local _, why = F.Share.send((IsInRaid and IsInRaid()) and "RAID" or "PARTY")
        F.Engine.notify(why)
    end)
    UI.shareGroup:SetPoint("RIGHT", sendCard, "TOPRIGHT", -12, toMid)
    UI.shareGuild = button(sendCard, "Guild", 90, function()
        local _, why = F.Share.send("GUILD")
        F.Engine.notify(why)
    end)
    UI.shareGuild:SetPoint("RIGHT", UI.shareGroup, "LEFT", -4, 0)
    local whisperMid = sendCard.row("Player:")
    UI.shareWhisper = button(sendCard, "Send", 80, function()
        local _, why = F.Share.send("WHISPER", UI.shareName:GetText())
        F.Engine.notify(why)
    end)
    UI.shareWhisper:SetPoint("RIGHT", sendCard, "TOPRIGHT", -12, whisperMid)
    UI.shareName = editbox(sendCard, 120)
    UI.shareName:SetPoint("RIGHT", UI.shareWhisper, "LEFT", -8, 0)
    local exportMid = sendCard.row("Export as text")
    local importMid = sendCard.row("Import text")
    UI.shareExport = button(sendCard, "Export as text", 140, function()
        local snap = F.Share.snapshot()
        if not snap then
            F.Engine.notify("no_scan")
            return
        end
        UI.showText(
            L("Last full scan as text: press Ctrl+A, then Ctrl+C, and send it to a friend."),
            F.Share.encode(snap)
        )
    end)
    UI.shareExport:SetPoint("RIGHT", sendCard, "TOPRIGHT", -12, exportMid)
    UI.shareImport = button(sendCard, "Import text", 140, function()
        UI.showText(L("Paste a shared scan (Ctrl+V), then press Import."), "", function(textValue)
            local merged, why = F.Share.import(textValue)
            F.Engine.notify(merged and "share_received" or why)
            return merged ~= nil
        end)
    end)
    UI.shareImport:SetPoint("RIGHT", sendCard, "TOPRIGHT", -12, importMid)

    local statusTop = -(UI.SET_HEAD + 4 * UI.SET_ROW) - UI.PAGE_GAP
    local status = card(p, "Status", 1, statusTop, 0)
    status:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    status:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
    UI.shareStatusPage = status
    UI.shareLines = {}
end

-- The status as a table of two columns: gold labels in one column, the facts beside them, one fact
-- a line, so no line runs over into the next (one string with the label in front wrapped
-- "Full scans waiting for the helper" under the label). A faint band marks every second group.
local SHARE_TOP, SHARE_LINE, SHARE_LABEL = -40, 20, 150
local function shareLine(n)
    local row = UI.shareLines[n]
    if row then
        return row
    end
    local p = UI.shareStatusPage
    local y = SHARE_TOP - (n - 1) * SHARE_LINE
    row = {}
    row.band = p:CreateTexture(nil, "BORDER")
    row.band:SetColorTexture(1, 1, 1, 0.04)
    row.band:SetPoint("TOPLEFT", p, "TOPLEFT", 1, y + 3)
    row.band:SetPoint("TOPRIGHT", p, "TOPRIGHT", -1, y + 3)
    row.band:SetHeight(SHARE_LINE)
    row.label = text(p, "GameFontNormal")
    row.label:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y)
    row.label:SetWidth(SHARE_LABEL - 8)
    row.label:SetWordWrap(false)
    row.value = text(p, "GameFontHighlight")
    row.value:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + SHARE_LABEL, y)
    row.value:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, y)
    row.value:SetWordWrap(false)
    UI.shareLines[n] = row
    return row
end

local function grey(s)
    return UI.C.dim .. s .. "|r"
end

-- groups: { { label, { value, ... } }, ... }. UI.shareStatus keeps the same as plain text.
local function showShare(groups)
    local n, plain = 0, {}
    for g, group in ipairs(groups) do
        for i, value in ipairs(group[2]) do
            n = n + 1
            local row = shareLine(n)
            row.label:SetText(i == 1 and L(group[1]) or "")
            row.value:SetText(value)
            row.band:SetShown(g % 2 == 1)
            row.label:Show()
            row.value:Show()
            plain[#plain + 1] = (i == 1 and L(group[1]) or "") .. "  " .. value
        end
    end
    for i = n + 1, #UI.shareLines do
        local row = UI.shareLines[i]
        row.band:Hide()
        row.label:Hide()
        row.value:Hide()
    end
    UI.shareStatus = table.concat(plain, "\n")
end

function UI.refreshShare()
    local groups = {}
    local update = F.Raw.updateText()
    if update then
        groups[#groups + 1] = { "Update", { update } }
    end
    local s = F.Share.sending
    if #F.Share.outbox > 0 and s then
        groups[#groups + 1] =
            { "Sending", { string.format(L("%d items, %d messages left"), s.items, #F.Share.outbox) } }
    end
    local community = F.Raw.community
    local official = F.Raw.official(F.Engine.scope())
    if official then
        groups[#groups + 1] =
            { "Blizzard", { string.format(L("Auction data of this house from %s"), UI.age(official)) } }
    elseif community and community.generated then
        -- Downloaded (by the helper, read at /reload) and published (by the data repository) are two
        -- different moments; each is shown with its own time.
        local here = community.scopes and community.scopes[F.Engine.scope()]
        local facts =
            { string.format(L("%d scans, downloaded by the helper %s"), community.scans, UI.age(community.generated)) }
        if here and here.publishedAt then
            facts[#facts + 1] = string.format(L("published %s"), UI.age(here.publishedAt))
        end
        groups[#groups + 1] = { "Community", facts }
        local house
        if here and here.reason then
            house = grey(string.format(L("No community price yet: %s."), here.reason))
        elseif not here or here.scans == 0 then
            house = grey(L("No community price yet: no scan of this auction house is published."))
        elseif here.own >= here.scans then
            house = grey(L("No community price yet: only your own scans are published, and you have them."))
        else
            house = string.format(
                L("%d scans by others, %d new, the newest %s"),
                here.scans - here.own,
                here.merged,
                UI.age(here.newest)
            )
        end
        local facts = { house }
        -- How many players' scans the community price rests on: each one more makes it better.
        if here and here.sharers and here.sharers > 0 then
            facts[#facts + 1] = string.format(L("%d players share scans of this house"), here.sharers)
            if not F.db.settings.rawScans then
                facts[#facts + 1] = grey(L("Add yours: turn on Keep my full scans for the Auction Codex Sync helper"))
            end
        end
        groups[#groups + 1] = { "This house", facts }
    else
        groups[#groups + 1] = { "Community", { grey(L("none: run the Auction Codex Sync helper to get it")) } }
    end
    -- What the helper did with the player's own scans (it lists the ones it shared, read at /reload).
    local shared, newest = F.Raw.sharedSummary()
    local own = {}
    if shared > 0 then
        own[#own + 1] =
            string.format(L("Shared by the helper: %d of your scans, the newest %s"), shared, UI.age(newest))
    end
    if F.db.settings.rawScans then
        local saved = F.Raw.saved()
        own[#own + 1] = #saved > 0 and string.format(L("Full scans waiting for the helper: %d"), #saved)
            or L("all are shared")
    end
    if #own > 0 then
        groups[#groups + 1] = { "My scans", own }
    end
    if #F.Share.received > 0 then
        local got = {}
        for i = 1, math.min(3, #F.Share.received) do
            local r = F.Share.received[i]
            got[#got + 1] = string.format(L("%s (%d items, %s)"), r.from, r.items, UI.age(r.at))
        end
        groups[#groups + 1] = { "Received", got }
    else
        groups[#groups + 1] = { "Received", { grey(L("nothing yet")) } }
    end
    showShare(groups)
    local busy = #F.Share.outbox > 0
    UI.shareGuild:SetEnabled(not busy and F.Scan.last ~= nil)
    UI.shareGroup:SetEnabled(not busy and F.Scan.last ~= nil)
    UI.shareWhisper:SetEnabled(not busy and F.Scan.last ~= nil)
    UI.shareExport:SetEnabled(F.Scan.last ~= nil)
end

function UI.createGeneralSettings(p)
    -- { setting, short label, kind, column, full explanation (tooltip) }
    local fields = {
        { "vendorMinProfit", "Vendor deal", "money", 1, "Minimum profit of a vendor deal, per unit" },
        { "minProfit", "Resale", "money", 1, "Minimum profit of a resale" },
        { "minROI", "Resale return, %", "percent", 1, "Minimum resale return, %" },
        {
            "sellMinReturn",
            "Selling, % over cost",
            "percent",
            1,
            "Least a sale of your stock brings over its real cost (price paid plus deposits lost on reposts), %: posts never go below it",
        },
        { "spendShare", "One deal, % of money", "percent", 2, "Money one deal may use, %" },
        { "itemShare", "One item, % of money", "percent", 2, "Money one item may hold (stock and new resale), %" },
        { "alertMinProfit", "Sound notice from", "money", 1, "Smallest profit with a sound notice" },
        {
            "undercutPercent",
            "Undercut, %",
            "percent",
            2,
            "How far below the cheapest other seller your posts go, %. 0 = one price step below them. Used when you post and when Undercuts reposts.",
        },
        {
            "minPricePercent",
            "Never post below, %",
            "percent",
            2,
            "The lowest a post may go, % of the item's usual price: a cheaper market is not followed below it. 0 = off; the break-even of your stock and a rule's minimum still apply.",
        },
        {
            "maxPricePercent",
            "Ignore sellers above, %",
            "percent+",
            2,
            "When the cheapest seller asks more than this % of the usual price, post at the usual price instead of just under them. 0 = always follow the cheapest seller.",
        },
        -- The Market reset's own limits: sections 3 and 4, under Limits.
        { "medianItemGold", "Per item, g", "gold", 3, "Gold one item may take in this strategy" },
        { "medianDayGold", "Per day, g", "gold", 3, "Gold this strategy may spend in a day (0 turns it off)" },
        {
            "medianShare",
            "% of gold",
            "percent",
            4,
            "Share of the money on hand this strategy may use, % (0 turns it off)",
        },
    }
    -- Left: Minimum profit, Limits, Market reset; right: Money and prices, Posting.
    local count = { 0, 0, 0, 0 }
    for _, f in ipairs(fields) do
        count[f[4]] = count[f[4]] + 1
    end
    local function below(c)
        return c.y - (UI.SET_HEAD + c.rows * UI.SET_ROW) - UI.PAGE_GAP
    end
    local function make(title, side, y, rows)
        local c = card(p, title, side, y, rows)
        c.y, c.rows = y, rows
        return c
    end
    local profit = make("Minimum profit", 1, 0, count[1])
    local money = make("Money and prices", 2, 0, count[2])
    local limits = make("Limits", 1, below(profit), #LIMIT_FIELDS)
    local reset = make("Market reset", 1, below(limits), count[3] + count[4])
    local posting = make("Posting", 2, below(money), 1)
    local into = { profit, money, reset, reset }
    UI.settingBoxes = {}
    for i, f in ipairs(fields) do
        UI.settingBoxes[i] = cardBox(into[f[4]], f)
    end
    UI.createSafetySettings(limits)
    -- The duration of new posts, the same setting as the Duration buttons of the Selling page.
    local mid = posting.row(
        "Auction duration, h",
        "How long new posts stay up. Auto picks it from the item's sales. The Selling page has the same buttons."
    )
    UI.settingDurations = {}
    for i, d in ipairs({ { 1, 1 }, { 2, 2 }, { 3, 3 }, { 0, 0 } }) do
        local b = button(posting, UI.durationLabel(d[1]), i == 4 and 50 or 34, function()
            F.db.settings.duration = d[2]
            F.Engine.changed()
            UI.refreshGeneralSettings()
            UI.refresh()
        end)
        b.value = d[2]
        hint(
            b,
            "Auction duration, h",
            "How long new posts stay up. Auto picks it from the item's sales. The Selling page has the same buttons."
        )
        UI.settingDurations[i] = b
    end
    -- Laid out from the right edge of the card, like the boxes.
    UI.settingDurations[4]:SetPoint("RIGHT", posting, "TOPRIGHT", -12, mid)
    for i = 3, 1, -1 do
        UI.settingDurations[i]:SetPoint("RIGHT", UI.settingDurations[i + 1], "LEFT", -4, 0)
    end
    p:SetScript("OnShow", UI.refreshGeneralSettings)

    -- Bottom: Save and the presets.
    local bar = CreateFrame("Frame", nil, p)
    bar:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
    bar:SetHeight(34)
    local line = bar:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(UI.theme.rgb.blue[1], UI.theme.rgb.blue[2], UI.theme.rgb.blue[3], 0.25)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, 0)
    line:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -4, 0)
    UI.saveButton = button(bar, "Save", 90, function()
        local bad = false
        for _, e in ipairs(UI.settingBoxes) do
            local key, kind = e.field[1], e.field[3]
            local v
            if kind == "money" then
                v = U.parseMoney(e:GetText())
            else
                v = typedNumber(e:GetText())
            end
            if v and v >= 0 then
                if kind == "percent" then
                    v = U.clamp(v / 100, 0, 1)
                elseif kind == "percent+" then
                    v = U.clamp(v / 100, 0, 10)
                end
                F.db.settings[key] = v
            else
                bad = true
            end
        end
        bad = UI.saveSafety() or bad
        UI.loadSettings()
        F.Engine.notify(bad and "not_number" or "saved")
    end)
    UI.saveButton:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 6)
    -- Off while no box was changed; the hover says why, so it works on the disabled button too.
    UI.saveButton:SetMotionScriptsWhileDisabled(true)
    UI.saveButton:SetScript("OnEnter", function(self)
        if GameTooltip then
            local changed = self:IsEnabled()
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L(changed and "Save" or "Nothing to save"), 1, 0.82, 0, 1, true)
            GameTooltip:AddLine(
                L(
                    changed and "Saves the boxes you changed."
                        or "No box was changed. Check boxes and presets are saved at once."
                ),
                1,
                1,
                1,
                true
            )
            UI.tipShow(GameTooltip)
        end
    end)
    UI.saveButton:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    -- The Safety page's own Save, from before the pages were one.
    UI.safetySave = UI.saveButton
    local last = UI.saveButton
    for i, name in ipairs({ "careful", "balanced", "aggressive" }) do
        local b = button(bar, UI.PRESET_LABELS[name], 86, function()
            UI.applyPreset(name)
        end)
        b:SetPoint("LEFT", last, "RIGHT", i == 1 and 14 or 4, 0)
        hint(b, "Presets:", "Set the money and profit thresholds in one click.")
        last = b
        UI["preset_" .. name] = b
    end
    UI.loadSettings()
end

-- Presets set the money and profit thresholds in one click.
UI.PRESET_LABELS = { careful = "Careful", balanced = "Balanced", aggressive = "Aggressive" }
-- The values live in Data (D.PRESETS): a new profile starts on Careful (T27).
UI.PRESETS = F.Data.PRESETS
function UI.applyPreset(name)
    for key, value in pairs(UI.PRESETS[name] or {}) do
        F.db.settings[key] = value
    end
    UI.loadSettings()
    F.Engine.notify("saved")
end

function UI.loadSettings()
    for _, e in ipairs(UI.settingBoxes) do
        local key, kind = e.field[1], e.field[3]
        local v = F.db.settings[key]
        if kind == "money" then
            e:SetText(U.plainMoney(v))
        elseif kind == "gold" then
            e:SetText(string.format("%g", tonumber(v) or 0))
        else
            -- The percent as saved (2.5, not 3): Save reads every box again, so a rounded one would
            -- change a setting the player did not touch.
            e:SetText(string.format("%g", v * 100))
        end
        e.saved = e:GetText()
    end
    UI.loadSafety()
end

-- General shown again: the boxes nobody is typing in show the saved values, and the duration
-- buttons the current one.
function UI.refreshGeneralSettings()
    for _, b in ipairs(UI.settingDurations or {}) do
        b:SetText(L(UI.durationLabel(b.value)))
        b:SetEnabled(F.db.settings.duration ~= b.value)
    end
    local typed = {}
    for _, e in ipairs(UI.settingBoxes or {}) do
        if e.saved ~= nil and e:GetText() ~= e.saved then
            typed[e] = e:GetText()
        end
    end
    UI.loadSettings()
    for e, value in pairs(typed) do
        e:SetText(value)
    end
    UI.updateSave()
end

-- Automation: what Auction Codex does by itself while the auction house is open, and the notices.
-- { setting, label, explanation }, or { heading }; the sniper goes through Deals.setSniper.
local AUTO_OPTIONS = {
    { "Background work" },
    { "autoScan", "Full scan every 15 minutes", "Full scan every 15 minutes while the auction house is open" },
    {
        "autoVerify",
        "Check deals automatically",
        "Check found deals on the auction house automatically (one search per second)",
    },
    { "sniper", "Sniper between scans", "Sniper: between scans, re-read the items most often near a deal" },
    {
        "sniperNoGear",
        "Sniper ignores equipment",
        "The sniper and the quick scan skip weapons and armor, except those on the shopping list",
    },
    {
        "learnBrowsing",
        "Learn from my searches",
        "Learn prices and deals from my own searches in the Buy tab",
    },
    { "Selling" },
    {
        "belowMin",
        "Keep items below their floor",
        "Keep items in the bags when the market is below their floor",
    },
    { "Notices" },
    {
        "tellAuctions",
        "Chat lines about my auctions",
        "A chat line when an auction of yours is undercut, and when a cancelled one is back in your bags",
    },
    { "alerts", "Sound for a buyable deal", "Sound and screen notice when a deal can be bought" },
    { "soundSold", "Sound for a sale", "A coin sound when the game says one of your auctions sold" },
    {
        "soundOutbid",
        "Sound when outbid",
        "An alarm when someone outbids you; the bid can be answered on the shopping list (My bids)",
    },
}

-- Display: what Auction Codex adds to the game's own windows and how its lists look.
local DISPLAY_OPTIONS = {
    { "In the game" },
    { "tooltipPrices", "Prices in item tooltips", "Price history from the scans in item tooltips" },
    { "highlight", "Mark deals in the Buy tab", "Mark deals in the game's Buy tab" },
    {
        "minimapButton",
        "Minimap button",
        "A button on the minimap; where the game has an add-on list by the minimap, Auction Codex is in it either way",
    },
    { "Lists" },
    {
        "hideUnlearned",
        "Learned recipes only",
        "Crafting lists only the recipes this character has learned. The Crafting page has the same switch.",
    },
}

function UI.optionChecked(setting)
    if setting == "belowMin" then
        return F.db.settings.belowMin == "hold"
    end
    if setting == "minimapButton" then
        return UI.minimapWanted and UI.minimapWanted() or false
    end
    return F.db.settings[setting] and true or false
end

function UI.optionSet(setting, on)
    if setting == "sniper" then
        F.Deals.setSniper(on)
    elseif setting == "belowMin" then
        F.db.settings.belowMin = on and "hold" or "min"
    else
        F.db.settings[setting] = on
        if setting == "minimapButton" and UI.updateMinimap then
            UI.updateMinimap()
        end
        if setting == "sniperNoGear" and on then
            F.Sniper.dropSkipped()
        end
    end
end

-- Builds a page of options from the top; returns the y under the last row.
local function optionPage(p, list)
    local y, c = 0, nil
    p.optionBoxes = {}
    for n, o in ipairs(list) do
        if not o[2] then
            local rows = 0
            for k = n + 1, #list do
                if not list[k][2] then
                    break
                end
                rows = rows + 1
            end
            if c then
                y = y - UI.PAGE_GAP
            end
            c = card(p, o[1], 1, y, rows)
            c:SetPoint("RIGHT", p, "RIGHT", 0, 0)
            y = y - (UI.SET_HEAD + rows * UI.SET_ROW)
        else
            local mid, name = c.row(o[2], o[3])
            local box = CreateFrame("CheckButton", nil, c, "UICheckButtonTemplate")
            UI.skin("check", box)
            box:SetSize(40, 20)
            box:SetPoint("RIGHT", c, "TOPRIGHT", -12, mid)
            box:SetChecked(UI.optionChecked(o[1]))
            box:SetScript("OnClick", function(self, ...)
                return F.Log.action("check " .. tostring(o[2]) .. " " .. tostring(self:GetChecked()), function(b)
                    UI.optionSet(o[1], b:GetChecked() and true or false)
                    UI.refresh()
                end, self, ...)
            end)
            box.label = name
            box.setting = o[1]
            p.optionBoxes[#p.optionBoxes + 1] = box
            if o[1] == "sniper" then
                UI.sniperBox = box
            end
        end
    end
    p:SetScript("OnShow", function(self)
        for _, b in ipairs(self.optionBoxes) do
            b:SetChecked(UI.optionChecked(b.setting))
        end
    end)
    return y - UI.PAGE_GAP
end

function UI.createAutoSettings(p)
    local y = optionPage(p, AUTO_OPTIONS)
    -- The smallest profit with a sound is a box of General (it is saved with the others).
    local note = text(p, "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y)
    note:SetPoint("RIGHT", p, "RIGHT", -14, 0)
    note:SetJustifyH("LEFT")
    note:SetText(
        UI.C.dim .. L("The smallest profit that sounds a notice is set on General (Sound notice from).") .. "|r"
    )
end

function UI.createDisplaySettings(p)
    local y = optionPage(p, DISPLAY_OPTIONS)
    -- Window size and language: one card, the buttons at the right end of each row.
    local look = card(p, "Window and language", 1, y, 2)
    look:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    local sizeMid = look.row(
        "Window size",
        "How large Auction Codex draws its window inside the auction house; smaller fits more in the lists."
    )
    local langMid = look.row(
        "Language",
        "Auction Codex's own language. The interface reloads to apply it; the game's language does not change."
    )
    UI.scaleButtons = {}
    local function syncScale()
        local now = UI.windowScale()
        for _, b in ipairs(UI.scaleButtons) do
            b:SetEnabled(math.abs(b.scale - now) > 0.001)
        end
    end
    for i, scale in ipairs(UI.SCALES) do
        local b = button(look, string.format("%d%%", math.floor(scale * 100 + 0.5)), 60, function(self)
            F.db.settings.windowScale = self.scale
            UI.applyScale()
            syncScale()
            UI.refresh()
        end)
        b.scale = scale
        b:SetPoint("RIGHT", look, "TOPRIGHT", -12 - (#UI.SCALES - i) * 64, sizeMid)
        UI.scaleButtons[i] = b
    end
    syncScale()
    local was = p:GetScript("OnShow")
    p:SetScript("OnShow", function(self)
        if was then
            was(self)
        end
        syncScale()
    end)
    local en = button(look, "English", 90, function()
        F.db.settings.language = "en"
        F.Engine.notify("reload")
    end)
    local uk = button(look, "Українська", 90, function()
        F.db.settings.language = "uk"
        F.Engine.notify("reload")
    end)
    uk:SetPoint("RIGHT", look, "TOPRIGHT", -12, langMid)
    en:SetPoint("RIGHT", uk, "LEFT", -4, 0)
    hint(en, "Language (applies after /reload)", "Language (applies after /reload)")
    hint(uk, "Language (applies after /reload)", "Language (applies after /reload)")
end

-- Data: what Auction Codex learned, and the two clean starts (the settings, or everything else).
function UI.createDataSettings(p)
    local learned = card(p, "What Auction Codex learned", 1, 0, 0)
    learned:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    learned:SetHeight(UI.SET_HEAD + 120)
    UI.safetyText = text(learned, "GameFontHighlightSmall")
    UI.safetyText:SetPoint("TOPLEFT", learned, "TOPLEFT", 14, -UI.SET_HEAD - 10)
    UI.safetyText:SetPoint("RIGHT", learned, "RIGHT", -14, 0)
    UI.safetyText:SetHeight(104)
    UI.safetyText:SetJustifyH("LEFT")
    UI.safetyText:SetJustifyV("TOP")
    UI.safetyText:SetSpacing(3)

    -- The two clean starts: one card, a row each, the button at the row's right end.
    local resets = card(p, "Clean start", 1, -(UI.SET_HEAD + 120) - UI.PAGE_GAP, 2)
    resets:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    local function section(_, title, about, label, onClick)
        local mid, name, line = resets.row(title, about)
        name:SetPoint("RIGHT", resets, "RIGHT", -184, 0)
        line:SetPoint("RIGHT", resets, "RIGHT", -184, 0)
        local b = button(resets, label, 160, onClick)
        b:SetPoint("RIGHT", resets, "TOPRIGHT", -12, mid)
        hint(b, title, about)
        return b
    end
    UI.resetSettingsButton = section(
        -176,
        "Settings",
        "Puts every setting back as on a new profile (the Careful preset, nothing running by itself). Prices, sales and journals stay; so do the language and the key bindings.",
        "Reset settings...",
        function()
            UI.confirmResetSettings()
        end
    )
    UI.resetDataButton = section(
        -266,
        "Saved data",
        "Forgets every price, sale, journal and position and starts learning the market anew. Your settings stay. The interface reloads.",
        "Reset all data...",
        function()
            UI.confirmReset()
        end
    )
    p:SetScript("OnShow", UI.refreshSafety)
end

-- Settings back to a new profile's (Data.resetSettings), asked first.
function UI.resetSettings()
    if F.db.settings.sniper then
        F.Deals.setSniper(false)
    end
    F.Data.resetSettings(F.db)
    UI.applyScale()
    UI.loadSettings()
    UI.refreshGeneralSettings()
    F.Engine.notify("saved")
    UI.refresh()
end

function UI.confirmResetSettings()
    if not StaticPopupDialogs or not StaticPopup_Show then
        return
    end
    StaticPopupDialogs.AUCTIONCODEX_RESET_SETTINGS = {
        text = L(
            "Put every Auction Codex setting back as on a new profile?\n\nThresholds, limits and options return to the Careful preset. Your data, language and key bindings stay."
        ),
        button1 = L("Reset"),
        button2 = L("Cancel"),
        OnAccept = UI.resetSettings,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    UI.popup("AUCTIONCODEX_RESET_SETTINGS", true)
end
