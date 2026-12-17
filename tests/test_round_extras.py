"""Sounds of sales and outbids, the window's size, the data summary, My results, and table headers
that fit their columns in both languages."""

import unittest

from test_addon import SETUP, run, runtime

BASE = SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
ERR_AUCTION_OUTBID_S = "You have been outbid on %s."
local function box(page, setting)
    for _, b in ipairs(UI.settingFrames[page].optionBoxes) do
        if b.setting == setting then return b end
    end
end
'''

PAGES = ['deals', 'shop', 'mybids', 'crafting', 'deals:disenchant', 'sell', 'auctions', 'undercuts',
         'analytics', 'stats', 'journal']


class EventSoundTests(unittest.TestCase):
    def test_a_sale_sounds_once_in_a_few_seconds(self):
        run(BASE + r'''local before = sounds
        fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Linen Cloth.')
        assert(sounds == before + 1, 'a sale sounds')
        fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Linen Cloth.')
        assert(sounds == before + 1, 'a second sale at once makes no second sound')
        now = now + 4
        fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Linen Bag.')
        assert(sounds == before + 2)
        F.db.settings.soundSold = false; now = now + 10
        fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Linen Bag.')
        assert(sounds == before + 2, 'turned off')''')

    def test_an_outbid_on_a_bid_of_ours_sounds(self):
        run(BASE + r'''local before = sounds
        fire('CHAT_MSG_SYSTEM', 'You have been outbid on Linen Bag.')
        assert(sounds == before, 'no bid of ours: no sound')
        F.Bids.outbid = function() return true end
        fire('CHAT_MSG_SYSTEM', 'You have been outbid on Linen Bag.')
        assert(sounds == before + 1)
        F.db.settings.soundOutbid = false; now = now + 10
        fire('CHAT_MSG_SYSTEM', 'You have been outbid on Linen Bag.')
        assert(sounds == before + 1, 'turned off')''')

    def test_the_alerts_page_switches_them(self):
        run(BASE + r'''UI.show('settings:messages')
        local sold, outbid = box('messages', 'soundSold'), box('messages', 'soundOutbid')
        assert(sold:GetChecked() and outbid:GetChecked(), 'on for a new profile')
        sold:SetChecked(false); sold:Click()
        assert(F.db.settings.soundSold == false and F.db.settings.soundOutbid == true)''')


class WindowScaleTests(unittest.TestCase):
    def test_the_display_page_sizes_the_window_and_reset_brings_it_back(self):
        run(BASE + r'''UI.show('settings:display')
        assert(UI.scaleReset:GetText() == '100%')
        UI.scaleDown:Click()
        UI.scaleDown:Click()
        assert(UI.uiScalePercent() == 90 and UI.scaleReset:GetText() == '90%')
        UI.resetSettings()
        assert(UI.uiScalePercent() == 100 and not F.db.settings.windowScale)
        local function migrated(inner, outer, auto)
            local settings = F.Data.open({settings = {windowScale = inner, uiScalePercent = outer, pixelPerfect = auto}}).settings
            assert(settings.windowScale == nil)
            return settings.uiScalePercent
        end
        assert(migrated(.9) == 90 and migrated(1.1, 100) == 110 and migrated(1.1, 80) == 80)
        assert(migrated(.9, 100, true) == 100 and migrated(7) == 100 and migrated('broken') == 100)''')


class DataSummaryTests(unittest.TestCase):
    def test_the_data_page_says_what_is_saved(self):
        run(BASE + r'''fullScan()
        F.db.fitDropped = { at = now, items = 42, constants = 1 }
        F.db.lastScan = F.Engine.clock() - 7200
        UI.show('settings:data')
        local t = UI.safetyText:GetText()
        assert(t:find('Saved: prices of %d+ items on this auction house'), t)
        assert(t:find('Last full scan: 2 h ago.', 1, true), t)
        assert(t:find('At the last logout 42 items', 1, true), t)''')


class ResultsViewTests(unittest.TestCase):
    def test_my_results_lists_every_item_of_the_period(self):
        run(BASE + r'''local c = F.Data.char(F.db, F.Engine.owner())
        c.journal[#c.journal + 1] = { at = now - 60, kind = 'sell', key = 'c:10', name = 'Linen Cloth', qty = 5, amount = 1000, profit = 400 }
        c.journal[#c.journal + 1] = { at = now - 30, kind = 'sell', key = 'c:30', name = 'Linen Bag', qty = 1, amount = 500, profit = -100 }
        UI.show('analytics'); UI.analyticsDays = 1; UI.marketView = 'results'; UI.refreshAnalytics()
        local h = UI.marketTable.headers
        assert(h[2]:GetText() == 'Profit' and h[5]:GetText() == 'Return', h[2]:GetText())
        local rows = UI.marketTable.rows
        assert(rows[1]:IsShown() and rows[2]:IsShown() and not rows[3]:IsShown())
        local first, second = rows[1].cols, rows[2].cols
        assert(first[1]:GetText() == F.Util.money(400) and first[3]:GetText() == '5' and first[4]:GetText():find('67'), first[1]:GetText() .. '|' .. first[3]:GetText())
        assert(second[1]:GetText():find('-' .. F.Util.money(100), 1, true), second[1]:GetText())
        UI.marketView = 'gaps'; UI.refreshAnalytics()
        assert(h[2]:GetText() == 'Usual price', 'the market lists get their names back')''')


class ViewButtonsTests(unittest.TestCase):
    def test_the_list_buttons_share_the_row_and_stay_inside_it(self):
        run(BASE + r'''UI.show('analytics')
        local row, n = UI.viewRow, 0
        for _, b in pairs(UI.viewButtons) do
            n = n + 1
            b.SetWidth = function(s, w) rawset(s, 'testWidth', w) end
            b.GetWidth = function(s) return rawget(s, 'testWidth') or 0 end
        end
        assert(n == 8, n)
        row.GetWidth = function() return 600 end
        UI.layoutViewButtons()
        local w = UI.viewButtons.results:GetWidth()
        assert(w > 60, w)
        assert(6 + n * w + (n - 1) * UI.VIEW_GAP <= 600 - 6, 'the last button ends inside the row')''')


class NameFlickerTests(unittest.TestCase):
    def test_a_row_keeps_its_name_while_the_item_reloads(self):
        run(BASE + r'''local nameOf = UI.shared.nameOf
        local first = nameOf('c:10')
        assert(F.Util.linkName(first) == 'Linen Cloth', first)
        local info = F.Compat.itemInfo
        F.Compat.itemInfo = function() return nil end   -- dropped from the client's cache
        assert(nameOf('c:10') == first, nameOf('c:10'))
        assert(nameOf('c:10', '|cff1eff00|Hitem:10::|h[]|h|r') == first, 'an empty link keeps it too')
        assert(nameOf('c:99999') == 'item:99999', 'never seen: the id')
        F.Compat.itemInfo = info''')


class MenuSummaryTests(unittest.TestCase):
    def test_scan_bar_keeps_the_live_cooldown_when_switching_accents(self):
        run(BASE + r'''local bar, scan = UI.scanBar, F.Scan
        UI.leftPanel.GetHeight = function() return 600 end
        bar.track.GetWidth = function() return 190 end
        enableBrowse()
        fullScan()
        UI.show('deals')
        local function check(accent, layers, width)
            F.db.settings.accent = accent
            UI.theme.applyPreferences()
            UI.paintScan()
            local shown = 0
            for _, w in ipairs(widgets) do
                if w.parent == bar.fill and w.kind == 'Texture' and w:IsShown() then
                    shown = shown + 1
                end
            end
            assert(shown == layers, accent)
            assert(bar.fill:IsShown() and bar.fill.width == width, bar.fill.width)
        end
        check('violet', 1, 190)
        now = now + scan.COOLDOWN / 2
        check('emerald', 2, 95)
        check('violet', 1, 95)
        now = now + scan.COOLDOWN / 2
        UI.paintScan()
        assert(not bar.fill:IsShown())''')

    def test_open_views_leave_the_summary_its_lines(self):
        run(BASE + r'''UI.leftPanel.GetHeight = function() return 417 end
        UI.show('deals')
        local lines = UI.summaryLines
        assert(lines and lines >= 7 and UI.summary:IsShown(), tostring(lines))
        UI.show('journal:disenchant')
        assert(UI.summaryLines == lines and UI.summary:IsShown(), 'the summary keeps its lines')
        assert(UI.menuMaxOffset == 0, 'the views are chips above the page: the menu does not grow')
        local view
        for _, c in ipairs(UI.categories) do
            for _, sub in ipairs(c.subs) do
                for _, k in ipairs(sub.kids or {}) do
                    if k.id == 'journal:disenchant' then view = k end
                end
            end
        end
        assert(view and view:IsShown() and view.selected:IsShown(), 'the open view is in sight')''')

    def test_the_sniper_line_fits_above_the_simple_mode_button(self):
        # The panel as measured in the game (417 high): the six figures and the sniper's line
        # all show, one string a line, none of them below the Simple mode button.
        run(BASE + r'''enableBrowse(); fullScan(); UI.leftPanel.GetHeight = function() return 417 end
        UI.show('deals')
        assert(UI.summaryRows and UI.summaryLines >= 7, tostring(UI.summaryLines))
        local last, n = nil, 0
        for _, fs in ipairs(UI.summaryRows) do
            if fs:IsShown() then n = n + 1; last = fs:GetText() end
        end
        assert(n == 7 and last:find('Sniper', 1, true), n .. ' ' .. tostring(last))
        local room = 417 + UI.summaryTop - UI.SUMMARY_BOTTOM
        assert((n - 1) * UI.SUMMARY_STEP + UI.SUMMARY_TEXT <= room)''')

    def test_sniper_indicator_tracks_the_first_visible_status_line(self):
        run(BASE + r'''enableBrowse(); fullScan(); UI.leftPanel.GetHeight = function() return 417 end
        UI.show('deals')
        local dot, summary = UI.sniperDot, UI.summary:GetText()
        assert(dot:IsShown() and dot.width == dot.height)
        local color
        function dot:SetVertexColor(r,g,b) color = {r,g,b} end
        for _, enabled in ipairs({true, false}) do
            F.db.settings.sniper = enabled
            UI.refreshSummary()
            local c = enabled and UI.theme.rgb.green or UI.theme.rgb.dim
            assert(dot:IsShown() and color[1]==c[1] and color[2]==c[2] and color[3]==c[3])
        end
        UI.summary:SetText("")
        assert(not dot:IsShown())
        UI.summary:SetText(summary)
        assert(UI.sniperDot==dot and dot:IsShown())
        UI.summaryRoom = 80
        UI.paintSummary()
        assert(not dot:IsShown())''')

    def test_the_summary_grows_back_when_the_panel_does_without_a_page_change(self):
        run(BASE + r'''UI.leftPanel.GetHeight = function() return 300 end
        UI.show('deals')
        local short = UI.summaryLines
        UI.leftPanel.GetHeight = function() return 480 end -- the window laid out after
        UI.refresh()
        assert(UI.summaryLines > short, short .. ' -> ' .. UI.summaryLines)''')


class ChooseButtonTests(unittest.TestCase):
    def test_the_full_labels_come_back_whole_after_the_short_ones(self):
        run(BASE + r'''UI.show('sell')
        for _, b in ipairs({ UI.chooseAH, UI.chooseVendor }) do
            b.SetWidth = function(s, w) rawset(s, "testWidth", w) end
            b.GetWidth = function(s) return rawget(s, "testWidth") or 0 end
        end
        local list = UI.sellButtonsList
        list.GetWidth = function() return 300 end
        UI.layoutSellButtons()
        assert(UI.chooseShort and UI.chooseAH:GetText() == 'AH', UI.chooseAH:GetText())
        list.GetWidth = function() return 800 end
        UI.layoutSellButtons()
        for _, b in ipairs({ UI.chooseAH, UI.chooseVendor }) do
            assert(not UI.chooseShort and b:GetText():find('Choose', 1, true), b:GetText())
            assert(not rawget(b, 'labelCut'), 'the label is not cut: ' .. b:GetText() .. ' at ' .. b:GetWidth())
            assert(b:GetWidth() >= #b:GetText() * 7 + 24)
        end''')


class HeaderFitTests(unittest.TestCase):
    """Every fixed column's name fits in its width (the sort arrow takes 13 px), estimated at
    CHAR_WIDTH px a letter; a name that does not fit is cut in the game."""

    def overflow(self, language):
        lua = runtime(open_ah=False)
        pages = '{' + ','.join("'%s'" % p for p in PAGES) + '}'
        return lua.execute(r'''measureText = true
        ForeverFlip.db.settings.language = '%s'; ForeverFlip.Locale.apply('%s')
        fire('AUCTION_HOUSE_SHOW'); ForeverFlip.UI.frame:Show()
        for _, id in ipairs(%s) do ForeverFlip.UI.show(id) end
        local bad = {}
        for _, w in ipairs(widgets) do
            local width = rawget(w, 'columnWidth')
            if width then
                local need = w:GetUnboundedStringWidth()
                if need > width - 13 then
                    bad[#bad + 1] = string.format('%%s (%%d px, needs %%d)', w:GetText(), width, need)
                end
            end
        end
        return table.concat(bad, '; ')''' % (language, language, pages))

    def test_english_headers_fit(self):
        self.assertEqual(self.overflow('en'), '')

    def test_ukrainian_headers_fit(self):
        self.assertEqual(self.overflow('uk'), '')


if __name__ == '__main__':
    unittest.main()
