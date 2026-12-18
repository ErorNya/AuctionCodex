"""Settings keep their interactive controls when the physical UI scale changes."""
import unittest

from test_addon import run, runtime


PIXELS = """
local F, UI = ForeverFlip, ForeverFlip.UI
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
                if w.parent == draft.parent and w.kind == "Button" and w.width == 128 then
                    slider = w
                    break
                end
            end
            local rail = texture(slider, 128)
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
            local textSize = segment("Normal")
            local tiles, swatches = {}, {}
            for _, w in ipairs(widgets) do
                if w.parent == coins.parent or w.parent == simple.parent or w.parent == textSize.parent then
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
            ForeverFlip.Locale.apply("uk")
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

    def test_pixel_perfect_uses_live_controls_at_the_same_physical_ratio(self):
        run(PIXELS + """
            UI.show("settings:display")
            local coins, shop = segment("Coins"), segment("Shopping list")
            local check = UI.strategySwitches.allFlip
            local palette = texture(coins.parent, 128, 30)
            local rule = coins.parent:CreateTexture()
            local divider = coins.parent:CreateTexture()
            function UI.win.frame:GetTop() return 860 end
            function coins.parent:GetTop() return 710 end
            function rule:SetHeight(h) self.h = h end
            function divider:SetHeight(h) self.h = h end
            UI.theme.tableRule(divider, coins.parent, 25, 30, 2, 0)
            local draft = UI.settingBoxes[1]
            draft:SetText("13s")
            measureText = true
            for _,on in ipairs({false, true, false, true}) do
                UI.setPixelPerfect(on)
                UI.theme.panelRule(rule, coins.parent, 36)
                assert(UI.theme.nativePixels(coins) and UI.theme.filteredArt(coins) ~= on)
                assert(palette:IsShown() ~= on and coins.codexBg:IsShown() == on)
                assert(check.codexSwitch.texture:IsShown() ~= on)
                assert(rule.h == (on and 1 or 5) and divider.h == (on and 1 or 5))
                assert(shop.width >= #"Shopping list" * CHAR_WIDTH + 14)
                assert(draft:GetText() == "13s")
            end
        """)

    def test_exact_mode_uses_readable_sizes_and_restores_manual_fonts(self):
        run(PIXELS + """
            local T = UI.theme
            GameFontHighlight = { GetFont = function() return "font", 12, "" end }
            GameFontHighlightSmall = GameFontHighlight
            function CreateFont(key)
                local f = {}
                function f:CopyFontObject() self.shadow = 1 end
                function f:SetShadowOffset(x, y) self.shadow = x + y end
                function f:SetFont(file, size) self.file, self.size = file, size end
                function f:SetTextColor() end
                _G[key] = f
                return f
            end
            local heading = T.tracked("CodexCardHead", 9.25, T.rgb.white)
            local label = T.text("CodexSettingLabel", 12)
            local pref = T.face("CodexPreference", 10, T.rgb.white)
            local desc = T.text("CodexSettingDescription", 10)
            local button = T.text("CodexBtnPrimary", 12)
            local status = T.statusFont("CodexStatus", 11.9)
            local original = label.file
            for _,on in ipairs({true, false, true, false}) do
                F.db.settings.pixelPerfect = on
                T.refreshFonts()
                assert(heading.size == (on and 11 or 9.25))
                assert(label.size == (on and 13 or 12))
                assert(pref.size == (on and 12 or 10) and desc.size == pref.size)
                assert(heading.shadow == (on and 0 or 1))
                assert(button.shadow == heading.shadow and status.shadow == heading.shadow)
                assert(label.file == (on and T.INTER or original))
                assert(button.file == (on and T.INTER_BOLD or original))
                assert(status.size == (on and 12 or 11.9))
            end
            F.db.settings.pixelPerfect = true
            scale(.81)
            assert(math.abs(label.size * .81 - 11) < .001)
            GetLocale = function() return "koKR" end
            local fallback = T.text("CodexSettingFallback", 12)
            assert(fallback.file ~= T.INTER and fallback.file ~= T.INTER_BOLD)
        """)

    def test_exact_icons_use_matching_masks_and_live_controls_on_each_toggle(self):
        run(PIXELS + """
            UI.show("settings:display")
            local T = UI.theme
            local panel = segment("Coins").parent
            local nav = UI.categories[6]
            -- At the real panel width the ten settings tabs keep full-size icons.
            function UI.chipBar:GetWidth() return 913 end
            local chip = UI.chips[1].row
            local knob = texture(UI.strategySwitches.allFlip, 15, 15)
            local icons = {
                {nav.codexNavIcon, 18}, {chip.codexNavIcon, 14}, {panel.headingIcon, 16},
                {UI.win.tabs.buy.icon, 14}, {UI.win.mode.icon, 16}, {UI.win.close.icon, 16},
            }
            for _, pair in ipairs(icons) do
                local icon = pair[1]
                function icon:GetWidth() return self.width end
                function icon:SetTexCoord(l, r, t, b)
                    self.maskW, self.maskH = (r - l) * 512, (b - t) * 512
                end
            end
            for _, on in ipairs({true, false, true, false}) do
                UI.setPixelPerfect(on)
                T.refreshIcons()
                assert(knob.width == (on and 16 or 15) and knob.height == knob.width)
                assert(nav.codexNavWash ~= on and nav.codexBar:IsShown() == on)
                if on then
                    for _, pair in ipairs(icons) do
                        local icon, side = pair[1], pair[2]
                        assert(icon.width == side and icon.height == side, tostring(icon.width))
                        assert(icon.maskW == side and icon.maskH == side, tostring(icon.maskW))
                        assert(T.scaledIcons[icon])
                    end
                    assert(chip.width == math.floor(chip.width))
                else
                    assert(nav.codexNavIcon.width == 22 and not T.scaledIcons[nav.codexNavIcon])
                    assert(panel.headingIcon.width == 14 and UI.win.mode.icon.width == 19)
                end
            end
        """)

    def test_switching_at_one_to_one_remeasures_translated_tabs_and_footer(self):
        run(PIXELS + """
            UI.show("deals:all")
            local buy, sell = UI.win.tabs.buy, UI.win.tabs.sell
            local check, cancel = UI.checkButton:GetFontString(), UI.cancelButton:GetFontString()
            local plain = UI.theme.check(CreateFrame("CheckButton", nil, UI.frame))
            plain:SetChecked(true)
            local knob = texture(plain, 15, 15)
            buy.label:SetText("КУПІВЛЯ")
            function buy.label:GetStringWidth() return F.db.settings.pixelPerfect and 56.3 or 50.7 end
            function sell:SetPoint(_, _, _, x) self.x = x end
            function check:GetUnboundedStringWidth() return F.db.settings.pixelPerfect and 104 or 102 end
            function cancel:GetUnboundedStringWidth() return F.db.settings.pixelPerfect and 66 or 64 end
            local m = UI.theme.metrics.header
            for _, on in ipairs({true, false, true, false}) do
                UI.setPixelPerfect(on)
                local width = on and 111 or 50.7 + 2 * m.pad + m.icon + m.space
                assert(math.abs(buy.width - width) < .001)
                assert(math.abs(sell.x - (on and 249 or m.start + m.gap) - width) < .001)
                assert(UI.win.more.icon.width == 10)
                assert(UI.checkButton.width == (on and 124 or 122))
                assert(UI.cancelButton.width == (on and 78 or 76))
                assert(knob.width == (on and 16 or 15) and plain:GetChecked())
            end
        """)

    def test_strategy_tabs_preserve_labels_icons_and_counts(self):
        run(PIXELS + """
            UI.setPixelPerfect(true)
            local room = 913
            function UI.chipBar:GetWidth() return room end
            function UI.chipBar:SetHeight(height) self.height = height end
            function UI.chipBar:GetHeight() return self.height end
            measureText = true
            for _, page in ipairs({"deals:disenchant", "journal:vendor"}) do
                UI.show(page)
                local rows = {}
                local journal = page == "journal:vendor"
                local offset = journal and UI.KID_ROW or 0
                for _, chip in ipairs(UI.chips) do
                    if (chip.kid or false) == journal then
                        local row = chip.row
                        rows[#rows + 1] = row
                        function row:SetPoint(_, _, _, x, y) self.x, self.y = x, -y - offset end
                    end
                end
                assert(#rows == 9)
                for _, width in ipairs({913, 840, 1300, 913}) do
                    room = width
                    local grid = width < 1300
                    local expectedHeight = grid and 62 or 28
                    local positions = {}
                    for _, counts in ipairs({{116, 7, 111, 3, 392, 1, 0, 11, 0}, {}, {0, 0, 0, 0, 0, 0, 0, 0, 0}}) do
                        for i, row in ipairs(rows) do
                            UI.theme.chipCount(row, counts[i] or 1234)
                        end
                        UI.layoutChips(UI.chips)
                        assert(UI.chipBar:GetHeight() == expectedHeight)
                        local right = 0
                        for i, row in ipairs(rows) do
                            local icon, count = row.codexNavIcon, row.codexBadge.text
                            assert(row.x == math.floor(row.x) and row.width == math.floor(row.width))
                            assert(row.y == (grid and i > 5 and 34 or 0))
                            assert(row.height == (i == 1 and expectedHeight or 28))
                            assert(icon:IsShown() and icon.width == 14)
                            assert(count:GetText() == tostring(counts[i] or 1234) and count:IsShown())
                            assert(row.width >= icon.width + row.label:GetStringWidth() + count:GetStringWidth() + 24)
                            if grid then
                                positions[i] = positions[i] or row.x
                                assert(row.x == positions[i])
                                if i > 5 then
                                    assert(row.x == rows[i - 4].x and row.width == rows[i - 4].width)
                                end
                                if i == 6 then right = rows[1].width end
                            end
                            assert(i == 1 and row.x == 0 or row.x >= right + (grid and 6 or 4))
                            right = row.x + row.width
                        end
                        assert(right <= room and (not grid or right == room))
                    end
                end
                UI.setPixelPerfect(false)
                assert(UI.chipBar:GetHeight() == 28 and rows[1].height == 28)
                UI.setPixelPerfect(true)
                assert(UI.chipBar:GetHeight() == 62 and rows[1].height == 62)
                UI.show("settings:display")
                assert(UI.chipBar:GetHeight() == 28)
            end
        """)

    def test_emblem_uses_the_whole_image_when_leaving_the_header_sheet(self):
        run(PIXELS + """
            local W = UI.win
            local tab = W.headerTab(W.head, "codex", "Forever Flip", function() end, false, true, 525)
            local emblem
            for _,w in ipairs(widgets) do
                if w.parent == W.head and w.kind == "Texture" and w.width == 39 then emblem = w end
            end
            for _,icon in ipairs({tab.icon, emblem}) do
                function icon:SetTexCoord(l,r,t,b) self.full = l == 0 and r == 1 and t == 0 and b == 1 end
            end
            for _,on in ipairs({true, false, true}) do
                UI.setPixelPerfect(on)
                tab:select(true)
                assert(tab.icon.full == on and emblem.full == on)
            end
        """)
