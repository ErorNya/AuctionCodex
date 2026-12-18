-- Forever Flip outside the auction house: the add-on compartment entry and the minimap button, the
-- page in the game's Options and the bug report window.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local button = S.button

local LOGO = "Interface\\AddOns\\ForeverFlip\\Media\\Logo"

local function label(parent, font, x, y, value)
    local t = parent:CreateFontString(nil, "OVERLAY", font)
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    t:SetPoint("RIGHT", parent, "RIGHT", -x, 0)
    t:SetJustifyH("LEFT")
    t:SetText(value)
    return t
end

function UI.showReport()
    UI.showText(L("Bug report: press Ctrl+C to copy, then paste it into your message."), F.Report.text())
end

-- Opening
function UI.openOptions()
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    if UI.optionsCategory and Settings and Settings.OpenToCategory then
        local ok = pcall(Settings.OpenToCategory, UI.optionsCategory:GetID())
        return ok
    end
    return false
end

-- The Forever Flip tab while the auction house is open, else the Options page.
function UI.openFromButton(mouse)
    if mouse ~= "RightButton" and F.AH.isOpen() then
        if UI.simpleMode() then
            UI.setMode("expert")
        else
            UI.win.show("codex")
        end
        return
    end
    if not UI.openOptions() then
        local text = "Forever Flip: " .. L("open the auction house and use the Forever Flip tab.")
        F.Log.say(text)
    end
end

function UI.launcherTooltip(owner)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:SetText("Forever Flip " .. U.brand(F.version), 1, 0.82, 0)
    local last = F.Scan.last
    GameTooltip:AddLine(
        last and string.format(L("Last full scan: %s"), UI.age(last.at)) or L("No full scan yet."),
        0.9,
        0.9,
        0.9
    )
    GameTooltip:AddLine(L("Click: the Forever Flip tab at the auction house, else the options."), 0.7, 0.7, 0.7, true)
    GameTooltip:AddLine(L("Right-click: the options."), 0.7, 0.7, 0.7, true)
    UI.tipShow(GameTooltip)
end

-- The add-on compartment (the TOC names these three).
function ForeverFlip_OnCompartmentClick(_, mouse)
    UI.openFromButton(mouse)
end
function ForeverFlip_OnCompartmentEnter(_, owner)
    UI.launcherTooltip(owner)
end
function ForeverFlip_OnCompartmentLeave()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

-- Minimap button
-- Without a choice of the player's it shows only where the client has no add-on compartment.
function UI.minimapWanted()
    local chosen = F.db.settings.minimapButton
    if chosen == nil then
        return AddonCompartmentFrame == nil
    end
    return chosen == true
end

local function place(b)
    local angle = math.rad(tonumber(F.db.settings.minimapAngle) or 200)
    local radius = (Minimap:GetWidth() or 140) / 2 + 6
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function drag(b)
    local x, y = GetCursorPosition()
    local cx, cy = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    F.db.settings.minimapAngle = math.deg(math.atan2(y / scale - cy, x / scale - cx))
    place(b)
end

function UI.updateMinimap()
    if not Minimap or not F.db then
        return
    end
    local b = UI.minimapButton
    if not UI.minimapWanted() then
        if b then
            b:Hide()
        end
        return
    end
    if not b then
        b = CreateFrame("Button", "ForeverFlipMinimapButton", Minimap)
        b:SetSize(26, 26)
        b:SetFrameStrata("MEDIUM")
        b:SetFrameLevel(8)
        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetTexture(LOGO, nil, nil, "TRILINEAR")
        icon:SetAllPoints()
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnClick", function(_, mouse)
            UI.openFromButton(mouse)
        end)
        b:SetScript("OnDragStart", function(self)
            self:SetScript("OnUpdate", drag)
        end)
        local function stopDrag(self)
            self:SetScript("OnUpdate", nil)
        end
        b:SetScript("OnDragStop", stopDrag)
        b:SetScript("OnHide", stopDrag)
        b:SetScript("OnEnter", function(self)
            UI.launcherTooltip(self)
        end)
        b:SetScript("OnLeave", ForeverFlip_OnCompartmentLeave)
        UI.minimapButton = b
    end
    place(b)
    b:Show()
end

-- Options -> AddOns -> Forever Flip
local OPTIONS = {
    { "tooltipPrices", "Price history from the scans in item tooltips" },
    { "highlight", "Mark deals in the game's Buy tab" },
    { "alerts", "Sound and screen notice when a deal can be bought" },
    {
        "tellAuctions",
        "A chat line when an auction of yours is undercut, and when a cancelled one is back in your bags",
    },
    { "minimapButton", "A button on the minimap" },
}

local function buildOptions(p)
    UI.theme.panelArt(p)
    label(p, "GameFontNormalLarge", 16, -16, "Forever Flip " .. U.brand(F.version))
    label(
        p,
        "GameFontHighlightSmall",
        16,
        -40,
        L("Prices, limits, keys and the rest are on the Forever Flip tab at the auction house, under Settings.")
    )
    p.boxes = {}
    local y = -70
    for _, option in ipairs(OPTIONS) do
        local box = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
        box:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y)
        box.setting = option[1]
        UI.skin("check", box)
        box:SetScript("OnClick", function(self)
            UI.optionSet(self.setting, self:GetChecked() and true or false)
            F.Engine.changed()
        end)
        label(p, "GameFontHighlight", 46, y - 8, L(option[2]))
        p.boxes[#p.boxes + 1] = box
        y = y - 28
    end
    local report = button(p, "Bug report...", 150, UI.showReport)
    report:SetPoint("TOPLEFT", p, "TOPLEFT", 16, y - 12)
    local messages = button(p, "Message window", 150, function()
        F.Log.show()
    end)
    messages:SetPoint("LEFT", report, "RIGHT", 8, 0)
    local welcome = button(p, "Welcome window", 150, UI.showWelcome)
    welcome:SetPoint("LEFT", messages, "RIGHT", 8, 0)
end

function UI.registerOptions()
    if UI.optionsFrame or not (Settings and Settings.RegisterCanvasLayoutCategory) then
        return
    end
    local p = CreateFrame("Frame")
    p:Hide()
    p:SetScript("OnShow", function(self)
        if not rawget(self, "boxes") then
            buildOptions(self)
        end
        for _, box in ipairs(self.boxes) do
            box:SetChecked(UI.optionChecked(box.setting))
        end
    end)
    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, p, "Forever Flip")
    if ok and category then
        Settings.RegisterAddOnCategory(category)
        UI.optionsFrame, UI.optionsCategory = p, category
    end
end

-- Data displays subscribe to the broker; the addon never requires a display.
function UI.updateBroker()
    local broker = UI.broker
    if not broker then
        return
    end
    local last = F.Scan.last
    local age = last and last.at and UI.age(last.at, true) or "-"
    broker.gold, broker.deals, broker.scanAge = F.Engine.wallet(), #F.Deals.list, age
    broker.text = string.format(L("%s • %d deals • scan %s"), U.noteMoney(broker.gold), broker.deals, age)
end

function UI.initBroker()
    local lib = LibStub and LibStub("LibDataBroker-1.1", true)
    if not lib or UI.broker then
        return
    end
    UI.broker = lib:NewDataObject("Forever Flip", {
        type = "data source",
        label = "Forever Flip",
        icon = LOGO .. "Mini",
        text = "Forever Flip",
        OnClick = function(_, mouse)
            UI.openFromButton(mouse)
        end,
        OnTooltipShow = function(tip)
            tip:AddLine("Forever Flip", 1, 0.82, 0)
            tip:AddLine(UI.broker and UI.broker.text or L("No full scan yet."))
            tip:AddLine(L("Click: the Forever Flip tab at the auction house, else the options."))
            tip:AddLine(L("Right-click: the options."))
        end,
    })
    if UI.broker then
        UI.updateBroker()
        local ticker, elapsed = CreateFrame("Frame"), 0
        ticker:SetScript("OnUpdate", function(_, dt)
            elapsed = elapsed + dt
            if elapsed >= 5 then
                elapsed = 0
                UI.updateBroker()
            end
        end)
    end
end

-- PLAYER_ENTERING_WORLD (Core).
function UI.enteredWorld()
    UI.registerOptions()
    UI.updateMinimap()
    UI.initBroker()
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.drag = drag
UI.common.label = label
