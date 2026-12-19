import unittest

from test_addon import SETUP, run, runtime
from test_classic_ui import classic

BASE = SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
local function boxes()
    local box = {}
    for _, e in ipairs(UI.settingBoxes) do box[e.field[1]] = e end
    for _, e in ipairs(UI.safetyBoxes) do box[e.field[1]] = e end
    return box
end
'''


class MergedSettingsTests(unittest.TestCase):
    def test_one_scale_control_for_all_windows(self):
        run(BASE + r'''UI.show('settings:display')
        UI.uiScaleLimit = function() return 130 end
        UI.syncUIScale()
        local down, reset, up = UI.scaleDown, UI.scaleReset, UI.scaleUp
        assert(not UI.gameOptions and not UI.scaleButtons and reset:GetText() == '100%')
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
        assert(not F.db.settings.windowScale)
        reset:Click()
        assert(down:IsEnabled() and UI.uiScalePercent() == 100)''')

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

    def test_all_settings_are_reachable_without_a_scrollbar(self):
        run(BASE + r'''local settings = UI.categories[#UI.categories]
        local pages = {'presets', 'general', 'safety', 'display', 'tooltips', 'messages', 'keys', 'share', 'data', 'developer'}
        assert(settings.group.label == 'Settings')
        assert(#settings.subs == #pages and not UI.settingScrolls and not UI.advancedSettings)
        UI.show('settings:display')
        local seen = {}
        for i, id in ipairs(pages) do
            local tab = settings.subs[i]
            assert(UI.SETTING_PAGES[i] == id and tab:IsVisible() and tab:IsEnabled(), id)
            tab:Click()
            assert(UI.settingsTab == id and UI.settingFrames[id]:IsVisible(), id)
            for name, f in pairs(UI.settingFrames) do
                assert(f:IsVisible() == (name == id), name)
            end
            for _, b in ipairs(UI.settingFrames[id].optionBoxes) do
                assert(not seen[b.setting], b.setting)
                seen[b.setting] = id
            end
            assert(UI.section == 'settings' and UI.devBox:IsVisible() == (id == 'developer'))
            local edit = id == 'general' or id == 'safety' or id == 'presets'
            assert(UI.settingsBar:IsVisible() == edit and UI.saveButton:IsVisible() == edit, id)
        end
        assert(seen.soundSold == 'messages' and seen.belowMin == 'safety')
        for _, name in ipairs({'settings:auto', 'settings:general', 'settings'}) do
            UI.show(name)
            assert(UI.settingsTab == 'general' and UI.settingFrames.general:IsVisible())
        end''')

    def test_profit_alert_and_limit_edits_are_preserved_across_tabs(self):
        run(BASE + r'''UI.show('settings')
        local box, s = boxes(), F.db.settings
        local before = s.vendorMinProfit
        for _, key in ipairs({'allFlip', 'allMedian', 'allVendor', 'allDisenchant', 'allShop'}) do
            assert(UI.strategySwitches[key]:IsVisible(), key)
        end
        assert(not box.minROI:IsVisible() and not box.minProfit:IsVisible())
        UI.show('settings:safety')
        assert(box.spendLimit:IsVisible() and not box.vendorMinProfit:IsVisible() and not box.vendorMinDeal:IsVisible())
        box.undercutPercent:SetText('2')
        UI.show('settings:messages')
        assert(not box.alertMinProfit:IsVisible() and UI.alertPresets:IsVisible())
        UI.alertPresets:Click()
        assert(UI.settingsTab == 'presets')
        box.minROI:SetText('21')
        box.vendorMinProfit:SetText('3s 1c')
        box.alertMinProfit:SetText('1s')
        UI.show('settings')
        assert(s.vendorMinProfit == before)
        assert(box.vendorMinProfit:GetText() == '3s 1c' and UI.saveButton:IsEnabled())
        UI.saveButton:Click()
        assert(s.vendorMinProfit == 301 and math.abs(s.undercutPercent - .02) < 1e-9)
        assert(s.alertMinProfit == 100 and math.abs(s.minROI - .21) < 1e-9)''')

    def test_all_profiles_edit_only_their_eight_fields_and_keep_unrelated_drafts(self):
        for load in (runtime, classic):
            with self.subTest(interface=load.__name__):
                load().execute(BASE + """
                UI.show('settings')
                local b, settings = boxes(), F.db.settings
                assert(#UI.PRESET_ORDER == 5)
                local initial = settings.spendLimit
                b.spendLimit:SetText('1,25')
                b.undercutPercent:SetText('3')
                UI.show('settings:presets')
                local fields = {'minROI','minProfit','vendorMinProfit','vendorMinDeal',
                    'vendorMinROI','spendShare','itemShare','alertMinProfit'}
                local independent = {}
                for k,v in pairs(settings) do independent[k]=v end
                for _,k in ipairs(fields) do independent[k]=nil end
                local updates, refresh = 0, F.Scan.onSettings
                F.Scan.onSettings=function(keepVendor)
                    updates=updates+1
                    refresh(keepVendor)
                end
                for _, name in ipairs({'careful','balanced','aggressive','hardcore','vendorHunter'}) do
                    local profile, button = F.Data.PRESETS[name], UI.presetButtons[name]
                    assert(button:IsVisible() and button:IsEnabled(), name)
                    local before=updates
                    button:Click()
                    assert(updates==before+1, name)
                    for _,k in ipairs(fields) do assert(profile[k]~=nil,name..' '..k) end
                    for k,v in pairs(independent) do assert(settings[k]==v,name..' changed '..k) end
                    assert(UI.currentPreset() == name and UI.saveButton:IsVisible())
                    local count = 0
                    for k, v in pairs(profile) do
                        count = count + 1
                        assert(b[k]:IsVisible() and settings[k] == v and b[k].saved == b[k]:GetText(), k)
                    end
                    assert(count == 8)
                    for k, field in pairs(b) do
                        assert(field:IsVisible() == (profile[k] ~= nil), k)
                    end
                    assert(settings.spendLimit == initial and b.spendLimit:GetText() == '1,25')
                    assert(b.undercutPercent:GetText() == '3' and UI.saveButton:IsEnabled())
                end
                b.minROI:SetText('24')
                UI.saveButton:Click()
                assert(not UI.currentPreset() and settings.minROI == .24)
                assert(settings.spendLimit == 1.25 and settings.undercutPercent == .03)
                assert(not UI.saveButton:IsEnabled())
                UI.applyPreset('unknown')
                assert(settings.minROI == .24)
                UI.presetButtons.careful:Click()
                assert(settings.minROI == .35 and settings.spendShare == .5 and settings.vendorMinDeal == 1000)
                assert(UI.currentPreset() == 'careful' and not UI.saveButton:IsEnabled())
                """)

    def test_limits_and_drafts_across_pages(self):
        run(BASE + r'''UI.show('settings:safety')
        local limits = boxes()
        limits.spendLimit:SetText('0.25')
        UI.show('settings')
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
        assert(n == 18, n .. ' boxes on the page')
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
        run(BASE + r'''local barY, anchor
        function UI.settingsBar:SetPoint(point, rel, _, _, y)
            if point == 'TOPLEFT' then barY, anchor = y, rel end
        end
        for _, id in ipairs(UI.SETTING_PAGES) do
            UI.show('settings:' .. id)
            local bottom = UI.settingsBar:IsVisible() and 566 or 623
            local ends = {0, 0}
            local cards = UI.settingFrames[id].settingsCards
            for _, c in ipairs(cards) do
                local side = c.switchColumn
                local top = -c.designTop
                local last = top + c.contentHeight
                assert(top >= ends[side] and last <= bottom, id .. ' ' .. side)
                if c.count > 0 then
                    local pitch = (c.contentHeight - UI.SET_HEAD) / c.count
                    assert(pitch >= 40 and pitch <= 60, id .. ' ' .. pitch)
                    if id == 'display' or id == 'keys' or id == 'messages' then
                        assert(pitch == UI.SET_ROW, id)
                    end
                else
                    assert(c.contentHeight > UI.SET_HEAD and c.contentHeight < 250, id)
                end
                ends[side] = last
                if c.count == 0 and (id == 'keys' or id == 'share' or id == 'presets') then
                    assert(top >= ends[2])
                    ends[2] = last
                end
            end
            local last = math.max(ends[1], ends[2])
            assert(last < bottom, id)
            if UI.settingsBar:IsVisible() then
                assert(anchor == UI.settingFrames[id] and -barY == last + 10, id)
            end
        end
        assert(#UI.safetyBoxes == 3 and #UI.settingDurations == 4)''')

    def test_settings_text_cards_resize_with_their_content(self):
        run(BASE + """
            UI.show('settings:share')
            local status = UI.shareStatusPage
            local initial = status.contentHeight
            F.Share.received = {{from='Alice', items=4, at=now}, {from='Bob', items=3, at=now}}
            UI.refreshShare()
            assert(status.contentHeight == initial + 30)
            F.Share.received = {}
            UI.refreshShare()
            assert(status.contentHeight == initial)
            UI.show('settings:data')
            for _, h in ipairs({105, 154, 400, 93}) do
                function UI.safetyText:GetStringHeight() return h end
                UI.refreshSafety()
                local card = UI.learnedCard
                assert(card.contentHeight == math.min(623 + card.designTop, UI.SET_HEAD + h + 22))
            end
        """)

    def test_what_was_learned_is_on_the_data_page(self):
        run(BASE + r'''UI.show('settings:data')
        assert(UI.safetyText:GetText():find('Vendor prices confirmed at merchants', 1, true), UI.safetyText:GetText())
        assert(UI.resetDataButton and UI.resetSettingsButton, 'both resets are on the page')''')

    def test_market_reset_limits_save_and_refresh(self):
        run(BASE + r'''UI.show('settings:safety')
        local box = boxes()
        box.medianItemGold:SetText('75'); box.medianShare:SetText('40'); UI.saveButton:Click()
        local s = F.db.settings
        assert(s.medianItemGold == 75 and math.abs(s.medianShare - 0.4) < 1e-9, 'saved as the Deals page saves them')
        -- Changed elsewhere: the page shows the new value when it is opened again.
        s.medianDayGold = 333
        UI.show('settings:keys'); UI.show('settings:safety')
        assert(box.medianDayGold:GetText() == '333', box.medianDayGold:GetText())
        -- A box being typed in keeps its text.
        box.minROI:SetText('41'); UI.show('settings:keys'); UI.show('settings')
        assert(box.minROI:GetText() == '41' and UI.saveButton:IsEnabled())''')

    def test_the_duration_buttons_are_the_selling_ones(self):
        run(BASE + r'''UI.show('settings:safety')
        UI.settingDurations[4]:Click()
        assert(F.db.settings.duration == 0 and not UI.settingDurations[4]:IsEnabled())
        UI.settingDurations[1]:Click()
        assert(F.db.settings.duration == 1 and UI.settingDurations[4]:IsEnabled())''')

    def test_options_pages_follow_the_setting(self):
        run(BASE + r'''UI.show('settings:display')
        local boxes = UI.settingFrames.display.optionBoxes
        local mark
        for _, b in ipairs(boxes) do
            assert(b.setting ~= 'hideUnlearned')
            if b.setting == 'highlight' then mark = b end
        end
        assert(mark)
        F.db.settings.highlight = true
        UI.show('settings:keys'); UI.show('settings:display')
        assert(mark:GetChecked(), 'shown again, the box follows')
        mark:SetChecked(false); mark:Click()
        assert(F.db.settings.highlight == false)
        UI.show('settings:safety')
        local hold
        for _, b in ipairs(UI.settingFrames.safety.optionBoxes) do if b.setting == 'belowMin' then hold = b end end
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
