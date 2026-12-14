"""T28: Settings, General holds what the Safety page held (a Limits section); one Save saves it all.
Later: seven pages, Automation, Display and Data split off General and Messages."""

import unittest

from test_addon import SETUP, run

BASE = SETUP + r'''local F, UI = AuctionCodex, AuctionCodex.UI
local function boxes()
    local box = {}
    for _, e in ipairs(UI.settingBoxes) do box[e.field[1]] = e end
    for _, e in ipairs(UI.safetyBoxes) do box[e.field[1]] = e end
    return box
end
'''


class MergedSettingsTests(unittest.TestCase):
    def test_scale_buttons_resize_codex_and_leave_the_inner_content_setting_alone(self):
        run(BASE + r'''UI.show('settings:display')
        UI.uiScaleLimit = function() return 130 end
        UI.syncUIScale()
        local down, reset, up = UI.scaleDown, UI.scaleReset, UI.scaleUp
        assert(not UI.gameOptions:IsShown() and reset:GetText() == '100%')
        down:Click()
        assert(UI.uiScalePercent() == 95 and reset:GetText() == '95%')
        up:Click()
        assert(UI.uiScalePercent() == 100 and reset:GetText() == '100%')
        for i = 1, 7 do up:Click() end
        assert(UI.uiScalePercent() == 130 and reset:GetText() == '130%' and not up:IsEnabled())
        reset:Click()
        assert(up:IsEnabled() and UI.uiScalePercent() == 100)
        for i = 1, 7 do down:Click() end
        assert(UI.uiScalePercent() == 70 and not down:IsEnabled() and reset:GetText() == '70%')
        assert(UI.windowScale() == 1)
        UI.moreDisplay:Click()
        UI.scaleButtons[1]:Click()
        assert(UI.windowScale() == .9 and UI.uiScalePercent() == 70)
        reset:Click()
        assert(down:IsEnabled() and UI.uiScalePercent() == 100 and UI.windowScale() == .9)''')

    def test_scale_buttons_follow_available_room_without_overwriting_the_preference(self):
        run(BASE + r'''UI.show('settings:display')
        local limit = 107
        UI.uiScaleLimit = function() return limit end
        UI.syncUIScale()
        UI.scaleUp:Click()
        assert(UI.scaleReset:GetText() == '105%' and UI.scaleUp:IsEnabled())
        UI.scaleUp:Click()
        assert(UI.uiScalePercent() == 107 and UI.scaleReset:GetText() == '107%' and not UI.scaleUp:IsEnabled())
        limit = 100
        UI.syncUIScale()
        UI.scaleUp:Click()
        assert(UI.uiScalePercent() == 107 and UI.scaleReset:GetText() == '100%' and not UI.scaleUp:IsEnabled())
        limit = 130
        UI.syncUIScale()
        assert(UI.scaleReset:GetText() == '107%' and UI.scaleUp:IsEnabled())
        limit = 100
        UI.syncUIScale()
        UI.scaleDown:Click()
        assert(UI.uiScalePercent() == 95 and UI.scaleReset:GetText() == '95%')
        UI.scaleReset:Click()
        assert(UI.uiScalePercent() == 100 and not UI.scaleUp:IsEnabled())''')

    def test_display_scroll_range_tracks_the_extra_controls(self):
        run(BASE + r'''UI.show('settings:display')
        local scroll = UI.settingScrolls['settings:display']
        local closed = scroll.codexRange
        UI.moreDisplay:Click()
        local expanded = scroll.codexRange
        assert(expanded > closed and UI.gameOptions:IsShown())
        scroll.to(expanded)
        UI.moreDisplay:Click()
        assert(scroll.codexRange == closed and scroll.codexOffset == closed)
        scroll.to(0)
        assert(not UI.gameOptions:IsShown() and scroll.codexOffset == 0)''')

    def test_strategy_switches_and_profit_drafts_move_together(self):
        run(BASE + r'''UI.show('settings')
        local box, s = boxes(), F.db.settings
        local before = s.vendorMinProfit
        local function checkMode(advanced)
            for _, key in ipairs({'allFlip', 'allMedian', 'allVendor', 'allDisenchant', 'allShop'}) do
                assert(UI.strategySwitches[key]:IsVisible() == not advanced, key)
            end
            for _, key in ipairs({'minROI', 'vendorMinProfit', 'alertMinProfit'}) do
                assert(box[key]:IsVisible() == not advanced, key)
            end
            assert(box.spendLimit:IsVisible() == advanced)
            assert(box.minProfit:IsVisible())
        end
        checkMode(false)
        box.vendorMinProfit:SetText('3s 1c')
        UI.advancedSettings:Click()
        checkMode(true)
        assert(s.vendorMinProfit == before)
        box.undercutPercent:SetText('2')
        UI.advancedSettings:Click()
        checkMode(false)
        assert(box.vendorMinProfit:GetText() == '3s 1c' and UI.saveButton:IsEnabled())
        UI.saveButton:Click()
        assert(s.vendorMinProfit == 301 and math.abs(s.undercutPercent - .02) < 1e-9)''')

    def test_seven_pages_and_the_old_safety_page_opens_general(self):
        run(BASE + r'''local settings = UI.categories[#UI.categories]
        assert(#settings.subs == 3, 'Interface, Deals and scanning, Tooltip and data')
        for i, id in ipairs(UI.SETTING_PAGES) do
            assert(UI.settingFrames[id], id)
            UI.show(i == 1 and 'settings' or 'settings:' .. id)
            assert(UI.settingsTab == id and UI.settingFrames[id]:IsShown(), id)
        end
        for _, sub in ipairs(settings.subs) do assert(sub.id ~= 'settings:safety', 'no Safety entry') end
        assert(UI.settingFrames.safety == nil, 'no separate page')
        UI.show('settings:keys')
        UI.show('settings:safety')     -- a page saved by an older version, or an old message
        assert(UI.section == 'settings' and UI.settingsTab == 'general' and UI.settingFrames.general:IsShown())''')

    def test_limits_link_and_drafts_across_pages(self):
        run(BASE + r'''UI.show('settings:safety')
        assert(UI.advancedSettings:GetText() == 'Strategies and profit')
        local limits = boxes()
        limits.spendLimit:SetText('0.25')
        UI.advancedSettings:Click()
        local sure, cost = UI.allFilters[1], UI.allFilters[2]
        assert(sure:GetText() == '0%' and cost:GetText() == 'no limit')
        sure:SetText('37%')
        cost:SetText('1,5g')
        UI.show('settings:data')
        UI.show('settings:safety')
        UI.refreshGeneralSettings()
        assert(limits.spendLimit:GetText() == '0.25' and cost:GetText() == '1,5g')
        UI.saveButton:Click()
        local s = F.db.settings
        assert(s.spendLimit == .25 and s.allMaxGold == 1.5 and s.allMinSure == .37)
        assert(cost:GetText() == '1.5g' and sure:GetText() == '37%')
        cost:SetText('bad')
        UI.saveButton:Click()
        assert(s.allMaxGold == 1.5)
        cost:SetText('0')
        UI.saveButton:Click()
        assert(s.allMaxGold == 0 and cost:GetText() == 'no limit')''')

    def test_one_save_saves_every_box(self):
        run(BASE + r'''UI.show('settings')
        local box = boxes()
        local n = 0
        for _ in pairs(box) do n = n + 1 end
        assert(n == 16, n .. ' boxes on the page')
        box.vendorMargin:SetText('150'); box.spendLimit:SetText('2,5'); box.leaveLots:SetText('3.7')
        box.minROI:SetText('40'); box.undercutPercent:SetText('2')
        UI.saveButton:Click()
        local s = F.db.settings
        assert(s.vendorMargin == 90 and s.spendLimit == 2.5 and s.leaveLots == 3, 'the limits are saved')
        assert(math.abs(s.minROI - 0.4) < 1e-9 and math.abs(s.undercutPercent - 0.02) < 1e-9, 'the rest too')
        assert(box.vendorMargin:GetText() == '90', 'the box shows what was kept')
        -- A box without a number keeps its value, and Save says so instead of "saved".
        box.leaveLots:SetText('lots'); UI.saveButton:Click()
        assert(s.leaveLots == 3 and box.leaveLots:GetText() == '3')''')

    def test_save_is_off_until_a_box_changes(self):
        run(BASE + r'''UI.show('settings')
        local box = boxes()
        assert(not UI.saveButton:IsEnabled(), 'nothing to save on a fresh page')
        UI.saveButton.scripts.OnEnter(UI.saveButton)
        assert(GameTooltip:GetText() == 'Nothing to save', tostring(GameTooltip:GetText()))
        box.leaveLots:SetText('4')
        assert(UI.saveButton:IsEnabled(), 'a changed box can be saved')
        box.leaveLots:SetText(box.leaveLots.saved)
        assert(not UI.saveButton:IsEnabled(), 'typed back as it was')
        box.minROI:SetText('40'); UI.saveButton:Click()
        assert(not UI.saveButton:IsEnabled(), 'off again once saved')
        UI.applyPreset('balanced')
        assert(not UI.saveButton:IsEnabled(), 'a preset is saved at once')''')

    def test_the_sections_do_not_overlap_and_stay_above_the_bottom_bar(self):
        # The mock keeps no anchors: record the y of each TOPLEFT/TOPRIGHT anchor on the page while
        # the page is built again on a fresh frame.
        run(BASE + r'''local p = CreateFrame('Frame', nil, UI.frame)
        local ys, labels = {}, {}
        local function track(w)
            rawset(w, 'SetPoint', function(self, point, rel, _, _, y)
                if rel == p and (point == 'TOPLEFT' or point == 'TOPRIGHT') then ys[#ys + 1] = { self, y } end
            end)
            rawset(w, 'SetHeight', function(self, h) rawset(self, 'height', h) end)
            rawset(w, 'SetText', function(self, v) rawset(self, 'text', v); labels[v] = self end)
            return w
        end
        local create = CreateFrame
        CreateFrame = function(...) return track(create(...)) end
        rawset(p, 'CreateFontString', function(self) return track(create('FontString', nil, self)) end)
        rawset(p, 'CreateTexture', function(self) return track(create('Texture', nil, self)) end)
        UI.createGeneralSettings(p)
        CreateFrame = create
        -- Each card ends its height below its top; the bottom bar is the last 34 px of the page,
        -- 583 px high in the AH window.
        local lowest = 0
        for _, a in ipairs(ys) do lowest = math.min(lowest, a[2] - (rawget(a[1], 'height') or 0)) end
        assert(lowest >= -(583 - 34), 'lowest card ends at ' .. lowest)
        assert(#UI.safetyBoxes == 3 and #UI.settingDurations == 4, 'Limits, Market reset and Posting on the page')''')

    def test_what_was_learned_is_on_the_data_page(self):
        run(BASE + r'''UI.show('settings:data')
        assert(UI.safetyText:GetText():find('Vendor prices confirmed at merchants', 1, true), UI.safetyText:GetText())
        assert(UI.resetDataButton and UI.resetSettingsButton, 'both resets are on the page')''')

    def test_the_market_reset_limits_are_the_deals_page_ones(self):
        run(BASE + r'''UI.show('settings')
        local box = boxes()
        box.medianItemGold:SetText('75'); box.medianShare:SetText('40'); UI.saveButton:Click()
        local s = F.db.settings
        assert(s.medianItemGold == 75 and math.abs(s.medianShare - 0.4) < 1e-9, 'saved as the Deals page saves them')
        -- Changed elsewhere: the page shows the new value when it is opened again.
        s.medianDayGold = 333
        UI.show('settings:keys'); UI.show('settings')
        assert(box.medianDayGold:GetText() == '333', box.medianDayGold:GetText())
        -- A box being typed in keeps its text.
        box.minROI:SetText('41'); UI.show('settings:keys'); UI.show('settings')
        assert(box.minROI:GetText() == '41' and UI.saveButton:IsEnabled())''')

    def test_the_duration_buttons_are_the_selling_ones(self):
        run(BASE + r'''UI.show('settings')
        UI.settingDurations[4]:Click()
        assert(F.db.settings.duration == 0 and not UI.settingDurations[4]:IsEnabled())
        UI.settingDurations[1]:Click()
        assert(F.db.settings.duration == 1 and UI.settingDurations[4]:IsEnabled())''')

    def test_options_pages_follow_the_setting(self):
        run(BASE + r'''UI.show('settings:display')
        local boxes = UI.settingFrames.display.optionBoxes
        local unlearned
        for _, b in ipairs(boxes) do if b.setting == 'hideUnlearned' then unlearned = b end end
        assert(unlearned and not unlearned:GetChecked())
        F.db.settings.hideUnlearned = true -- the Crafting page's own switch
        UI.show('settings:keys'); UI.show('settings:display')
        assert(unlearned:GetChecked(), 'shown again, the box follows')
        unlearned:SetChecked(false); unlearned:Click()
        assert(F.db.settings.hideUnlearned == false)
        UI.show('settings:auto')
        local hold
        for _, b in ipairs(UI.settingFrames.auto.optionBoxes) do if b.setting == 'belowMin' then hold = b end end
        hold:SetChecked(true); hold:Click()
        assert(F.db.settings.belowMin == 'hold')''')

    def test_reset_settings_keeps_the_language_and_the_data(self):
        run(BASE + r'''local s = F.db.settings
        s.language = 'uk'; s.minROI = 0.9; s.autoScan = true; s.belowMin = 'hold'; s.medianDayGold = 1
        F.Deals.setSniper(false)
        F.db.markets.keep = { marker = true }
        UI.show('settings:data')
        UI.resetSettings()
        s = F.db.settings
        local careful = F.Data.PRESETS.careful
        assert(s.language == 'uk', 'the language stays')
        assert(math.abs(s.minROI - careful.minROI) < 1e-9 and s.autoScan == false and s.belowMin == 'min')
        assert(s.medianDayGold == F.Data.DEFAULTS.medianDayGold and s.sniper == F.Data.NEW_INSTALL.sniper, 'a new profile starts with the sniper on')
        assert(F.db.markets.keep and F.db.markets.keep.marker, 'the data stays')
        local box = boxes()
        assert(box.minROI:GetText() == string.format('%g', careful.minROI * 100), 'the boxes show it')''')


if __name__ == '__main__':
    unittest.main()
