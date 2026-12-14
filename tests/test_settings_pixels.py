"""Settings keep their interactive controls when the physical UI scale changes."""
import unittest

from test_addon import run, runtime


PIXELS = """
local F, UI = AuctionCodex, AuctionCodex.UI
local ratio = 1
GetPhysicalScreenSize = function() return 1920, 1080 end
UIParent.GetHeight = function() return 960 end
for _, w in ipairs(widgets) do
    w.GetEffectiveScale = function() return .8 * ratio * 960 / 1080 end
end
UIParent.GetEffectiveScale = function() return .8 end
local function scale(value)
    ratio = value
    UI.theme.refreshEdges()
end
local function texture(parent, width, height)
    for _, w in ipairs(widgets) do
        if w.kind == "Texture" and w.parent == parent and w.width == width and (not height or w.height == height) then
            return w
        end
    end
    error("missing " .. width .. "px texture")
end
local function segment(label)
    for _, w in ipairs(widgets) do
        if w.kind == "FontString" and w:GetText() == label and w.parent.kind == "Button"
            and rawget(w.parent, "codexBg") then return w.parent end
    end
    error("missing segment " .. label)
end
"""


class SettingsPixelTests(unittest.TestCase):
    def test_check_and_slider_keep_their_state_and_draft(self):
        run(PIXELS + """
            UI.show("settings")
            local check = UI.strategySwitches.allFlip
            local art = check.codexSwitch.texture
            local track, knob = texture(check, 36, 20), texture(check, 15, 15)
            local draft, slider
            for _, edit in ipairs(UI.settingBoxes) do
                if edit.field[1] == "minProfit" then draft = edit end
            end
            for _, w in ipairs(widgets) do
                if w.parent == draft.parent and w.kind == "Button" and w.width == 180 then
                    slider = w
                    break
                end
            end
            local rail = texture(slider, 180)
            local saved = F.db.settings.minProfit
            draft:SetText("9.75s")
            local function expectSheet(on)
                assert(art:IsShown() == on)
                assert(track:IsShown() ~= on and knob:IsShown() ~= on)
                assert(draft:GetText() == "9.75s" and F.db.settings.minProfit == saved)
            end
            local height
            rail.SetHeight = function(_, h) height = h end
            scale(1)
            expectSheet(true)
            assert(height == 14)
            local count = #widgets
            check:SetChecked(false)
            scale(1.098)
            expectSheet(false)
            assert(not check:GetChecked() and math.abs(height - 5 - 2 / 1.098) < .001)
            check:SetChecked(true)
            scale(.75)
            expectSheet(false)
            scale(1)
            expectSheet(true)
            assert(check:GetChecked() and #widgets == count)
        """)

    def test_choice_art_swaps_with_live_segments_and_swatches(self):
        run(PIXELS + """
            UI.show("settings:display")
            local coins, letters, simple = segment("Coins"), segment("Letters"), segment("Simple mode")
            local palette = texture(coins.parent, 128, 30)
            local tiles, swatches = {}, {}
            for _, w in ipairs(widgets) do
                if w.parent == coins.parent or w.parent == simple.parent then
                    if w.kind == "Texture" and w.height == 38 then tiles[#tiles + 1] = w end
                    if w.kind == "Button" and math.abs(w.width - 24 * 1180 / 1440) < .01 then
                        swatches[#swatches + 1] = w
                    end
                end
            end
            assert(#tiles == 4 and #swatches == 5)
            local function checkSheet(on)
                assert(palette:IsShown() == on)
                for _, t in ipairs(tiles) do assert(t:IsShown() == on) end
            end
            scale(1)
            checkSheet(true)
            assert(not coins.codexBg:IsShown() and not letters.codexBg:IsShown())
            scale(1.098)
            checkSheet(false)
            assert(coins.codexBg:IsShown() and not letters.codexBg:IsShown())
            letters:Click()
            simple:Click()
            swatches[2]:Click()
            assert(F.db.settings.moneyStyle == "letters" and F.db.settings.openSimple)
            assert(F.db.settings.accent == "emerald" and UI.theme.customAccent)
            local count = #widgets
            for _, size in ipairs({.75, 1.464, 1, 1.098}) do
                scale(size)
                checkSheet(size == 1)
                assert(not coins.codexBg:IsShown())
                for _, b in ipairs({letters, simple}) do
                    assert(b:IsEnabled() and b.codexBg:IsShown() == (size ~= 1))
                    assert(math.abs(b.codexEdge.width * size - 1) < .001)
                    for _, line in ipairs(b.codexEdge) do
                        assert(line:IsShown() == (size ~= 1))
                    end
                end
            end
            assert(#widgets == count)
        """)

    def test_localized_choices_keep_live_widths_at_both_scales(self):
        runtime(open_ah=False).execute("""
            AuctionCodex.Locale.apply("uk")
            measureText = true
            fire("AUCTION_HOUSE_SHOW")
        """ + PIXELS + """
            UI.show("settings:display")
            local b = segment(F.Locale.text("Coins"))
            local width = b.width
            for _, size in ipairs({1, 1.098, 1}) do
                scale(size)
                assert(b.width == width and b.codexBg:IsShown())
            end
        """)
