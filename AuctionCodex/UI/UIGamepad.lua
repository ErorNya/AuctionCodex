-- Controller support for WoW Forever's gamepad interface. The Auction Codex tab is part of the
-- auction house window, which the game already drives; our own windows have to be added to the
-- game's list of open windows, or the cursor never reaches them. Two things a mouse does and a
-- controller cannot are added: scrolling a list past its last row, and changing a number in a box.
--
-- Rules the game sets: FrameShown / FrameHidden only out of combat (so every window leaves the list
-- as combat starts); B hides the window ourselves (the game's own click on our button would be
-- tainted); bindings are override bindings on a frame of ours, never the game's binding groups; the
-- next-frame pass runs from our own OnUpdate, not C_Timer. With mouse and keyboard nothing runs.
local UI = AuctionCodex.UI
local U = AuctionCodex.Util
local L = UI.shared.L

local P = { windows = {}, lists = {}, on = false, combat = false }
UI.pad = P

local HOLD_DELAY, REPEAT_EVERY, FASTER = 0.35, 0.08, 8

function P.available()
    return GamepadMode ~= nil
        and GamepadMode.FrameControlsManager ~= nil
        and InputUtil ~= nil
        and InputUtil.IsGamepadUIEnabled ~= nil
end

local function blocked()
    return P.combat or InCombatLockdown and InCombatLockdown() and true or false
end

local function later()
    if P.driver then
        P.driver:Show()
    end
end

-- Windows -----------------------------------------------------------------------------------------
function UI.padWindow(frame)
    if not P.available() then
        return
    end
    P.windows[#P.windows + 1] = { frame = frame, listed = false }
    frame:HookScript("OnShow", later)
    frame:HookScript("OnHide", later)
    frame.SmartNavigationCloseHandler = function()
        if P.editing then
            P.endEdit(true)
        else
            frame:Hide()
        end
        return true
    end
    later()
end

-- The D-pad past the first or last shown row scrolls the list by one and keeps the cursor on the
-- row at that edge; at the end of the list the game moves the cursor on as usual.
function P.edge(list, row, direction)
    local first, last
    for _, r in ipairs(list.rows) do
        if r:IsShown() then
            first, last = first or r, r
        end
    end
    if row ~= (direction > 0 and last or first) then
        return nil
    end
    local before = list.offset or 0
    list.offset = math.max(0, before + direction)
    UI.refresh()
    if (list.offset or 0) == before then
        return nil
    end
    return true
end

local function applyList(list)
    local directions = SMART_NAV_INPUT_DIRECTION
    if not (directions and SmartNavigation_AddJumpNavigationOverride) then
        return true
    end
    for _, row in ipairs(list.rows) do
        for direction, step in pairs({ [directions.DOWN] = 1, [directions.UP] = -1 }) do
            local ok = pcall(SmartNavigation_AddJumpNavigationOverride, row, direction, function()
                local fine, where = pcall(P.edge, list, row, step)
                if fine then
                    return where
                end
            end)
            if not ok then
                return false
            end
        end
    end
    return true
end

function UI.padList(list)
    if not P.available() then
        return
    end
    P.lists[#P.lists + 1] = list
    later()
end

-- Brings the game's list of windows in line with what is open.
function P.update()
    if blocked() then
        return
    end
    local manager = GamepadMode.FrameControlsManager
    for _, w in ipairs(P.windows) do
        local want = P.on and w.frame:IsShown() or false
        if want ~= w.listed then
            w.listed = want
            if want then
                manager:FrameShown(w.frame)
            else
                manager:FrameHidden(w.frame)
            end
        end
    end
    for _, list in ipairs(P.lists) do
        if P.on and not list.padded then
            list.padded = applyList(list)
        end
    end
end

-- Numbers -----------------------------------------------------------------------------------------
-- A on a box starts changing it; left and right step it (held: faster), A keeps the value, B puts
-- the old one back. A whole number steps by 1, a price by about 1% of itself.
function P.stepped(value, direction, times)
    local percent = value:match("^%s*(%d+)%s*%%%s*$")
    if percent then
        return math.max(1, tonumber(percent) + direction * times) .. "%"
    end
    local number = value == "" and 0 or tonumber(value)
    if number then
        return tostring(math.max(0, number + direction * times))
    end
    local copper = U.parseMoney(value)
    if not copper then
        return nil
    end
    local unit = 1
    while unit * 1000 <= copper do
        unit = unit * 10
    end
    return U.plainMoney(math.max(unit, copper + direction * unit * times))
end

local function write(box, value)
    box:SetText(value)
    local changed = box:GetScript("OnTextChanged")
    if changed then
        changed(box, true) -- as typed by the player
    end
end

local function step(direction, times)
    local e = P.editing
    if not e then
        return
    end
    local value = P.stepped(e.box:GetText() or "", direction, times)
    if value then
        write(e.box, value)
    end
end

local owner, held

local function padButton(name, direction)
    local b = CreateFrame("Button", name, UIParent)
    b:RegisterForClicks("AnyDown", "AnyUp")
    b:SetScript("OnClick", function(_, _, down)
        if direction == 0 then
            return -- up and down: swallowed, the cursor stays on the box
        end
        held = down and { direction = direction, elapsed = 0, count = 0 } or nil
        if down then
            step(direction, 1)
        end
    end)
end

local function bindings()
    if owner then
        return
    end
    owner = CreateFrame("Frame")
    padButton("AuctionCodexPadLess", -1)
    padButton("AuctionCodexPadMore", 1)
    padButton("AuctionCodexPadStay", 0)
    owner:SetScript("OnUpdate", function(_, elapsed)
        if not held then
            return
        end
        held.elapsed = held.elapsed + elapsed
        if held.elapsed < (held.count == 0 and HOLD_DELAY or REPEAT_EVERY) then
            return
        end
        held.elapsed, held.count = 0, held.count + 1
        step(held.direction, held.count > FASTER and 10 or 1)
    end)
end

function P.startEdit(box)
    if not P.on or blocked() then
        return false
    end
    P.endEdit(false)
    bindings()
    P.editing = { box = box, before = box:GetText() }
    for key, name in pairs({ PADDLEFT = "Less", PADDRIGHT = "More", PADDUP = "Stay", PADDDOWN = "Stay" }) do
        SetOverrideBindingClick(owner, true, key, "AuctionCodexPad" .. name, "LeftButton")
    end
    if GameTooltip then
        GameTooltip:SetOwner(box, "ANCHOR_TOP")
        GameTooltip:SetText(L("Left / right: change it (hold for faster)"), 1, 1, 1)
        GameTooltip:AddLine(L("A: done, B: undo"), 0.8, 0.8, 0.8)
        UI.tipShow(GameTooltip)
    end
    return true
end

function P.endEdit(undo)
    local e = P.editing
    if not e then
        return
    end
    P.editing, held = nil, nil
    if owner and not (InCombatLockdown and InCombatLockdown()) then
        ClearOverrideBindings(owner)
    end
    if GameTooltip then
        GameTooltip:Hide()
    end
    if undo then
        write(e.box, e.before)
    end
end

function UI.padBox(box)
    if not P.available() then
        return
    end
    box.OnSmartNavClick = function(self)
        if P.editing and P.editing.box == self then
            P.endEdit(false)
        else
            P.startEdit(self)
        end
    end
    box:HookScript("OnHide", function(self)
        if P.editing and P.editing.box == self then
            P.endEdit(false)
        end
    end)
end

-- Events ------------------------------------------------------------------------------------------
local function leaveForCombat()
    P.endEdit(false)
    for _, w in ipairs(P.windows) do
        if w.listed then
            w.listed = false
            GamepadMode.FrameControlsManager:FrameHidden(w.frame)
        end
    end
end

function P.event(event, arg)
    if event == "PLAYER_REGEN_DISABLED" then
        leaveForCombat() -- before the game starts refusing these calls
        P.combat = true
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        P.combat = false
    elseif event == "INPUT_DEVICE_INTERFACE_TRANSITION" then
        P.endEdit(false)
        local types = Enum and Enum.InputDeviceInterfaceType
        if types then
            P.on = arg == types.Gamepad
        else
            P.on = InputUtil.IsGamepadUIEnabled() and true or false
        end
        if not P.on then -- the game forgets its window list itself
            for _, w in ipairs(P.windows) do
                w.listed = false
            end
        end
    else
        P.on = InputUtil.IsGamepadUIEnabled() and true or false
    end
    later()
end

if P.available() then
    P.on = InputUtil.IsGamepadUIEnabled() and true or false
    P.driver = CreateFrame("Frame")
    P.driver:Hide()
    P.driver:SetScript("OnUpdate", function(self)
        self:Hide()
        P.update()
    end)
    local events = CreateFrame("Frame")
    for _, event in ipairs({
        "PLAYER_ENTERING_WORLD",
        "PLAYER_REGEN_DISABLED",
        "PLAYER_REGEN_ENABLED",
        "INPUT_DEVICE_INTERFACE_TRANSITION",
    }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function(_, event, arg)
        P.event(event, arg)
    end)
end
