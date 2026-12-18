-- Forever Flip under another interface add-on. ElvUI and EllesmereUI restyle the game's windows,
-- never an add-on's, so Forever Flip hands them its own widgets. With neither, nothing here touches
-- anything. Every call is wrapped: a change in the other add-on leaves a widget with the game's
-- look, never breaks it. All our widgets are made after login, when both have started.
local UI = ForeverFlip.UI

-- EllesmereUI's public skinning API calls back at login, only while the player has its skinning on
-- for this add-on.
local ellesmere
if type(EllesmereUI) == "table" and type(EllesmereUI.RegisterSkin) == "function" then
    pcall(EllesmereUI.RegisterSkin, "ForeverFlip", function(S)
        ellesmere = S
    end)
end

local ELLESMERE = {
    window = "Shell",
    button = "Button",
    editbox = "EditBox",
    check = "Checkbox",
    scrollbar = "ScrollBar",
}
local ELVUI = {
    window = "HandleFrame",
    button = "HandleButton",
    editbox = "HandleEditBox",
    check = "HandleCheckBox",
    scrollbar = "HandleScrollBar",
}

-- ElvUI's skin module, when ElvUI runs with its skins for the game's windows on.
local function elvui()
    local E = type(ElvUI) == "table" and ElvUI[1]
    local s = E and E.private and E.private.skins and E.private.skins.blizzard
    if not (s and s.enable) then
        return nil
    end
    local ok, skins = pcall(E.GetModule, E, "Skins", true)
    return ok and type(skins) == "table" and skins or nil
end

local function apply(kind, frame)
    if ellesmere then
        return pcall(ellesmere[ELLESMERE[kind]], frame)
    end
    local skins = elvui()
    if skins then
        return pcall(skins[ELVUI[kind]], skins, frame)
    end
    return false
end

-- Styles one of our widgets ("window", "button", "editbox", "check", "scrollbar"). `background` is
-- the plain texture of a window of ours, hidden when the other add-on draws one instead.
-- Without either, the Forever Flip look (UITheme.lua) styles it. `label` is the button's caption.
function UI.skin(kind, frame, background, label)
    if frame and apply(kind, frame) then
        if background then
            background:Hide()
        end
    elseif frame and UI.theme then
        ForeverFlip.Engine.try("theme.skin", UI.theme.skin, kind, frame, background, label)
    end
    return frame
end
