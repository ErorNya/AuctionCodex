"""T26: list pages use the height they have: no whole empty row above the bottom panel."""

import re
import unittest
from pathlib import Path

from test_addon import SETUP, run

# UI.lua and its page files (UI*.lua): the window's whole source.
ADDON = Path(__file__).resolve().parent.parent / 'AuctionCodex'
UI = ''.join(path.read_text(encoding='utf-8') for path in sorted((ADDON / 'UI').glob('*.lua')))
PAGE_MODEL = 640


def rows_of(name):
    return int(re.search(r'^local %s = (\d+)' % name, UI, re.M).group(1))


class CompactListTests(unittest.TestCase):
    def test_packed_rows_reclaim_only_padding_for_the_hint(self):
        run(SETUP + '''
        local F, UI = AuctionCodex, AuctionCodex.UI
        local entries = {}
        for i = 1, 21 do entries[i] = i end
        for _, t in ipairs({UI.dealTable, UI.vendorTable}) do
            local parent, height = t.frame.parent, 351
            local heights, gap, scroll = {}
            function parent:GetHeight() return height end
            function parent.cardInset(inset) gap = inset end
            function t.bar:SetHeight(h) scroll = h end
            for _, row in ipairs(t.rows) do
                function row:SetHeight(h) heights[self] = h end
            end
            for _, compact in ipairs({false, true, false}) do
                F.db.settings.compactRows = compact
                local shown = t.window(entries)
                assert(#shown == (compact and 10 or 9))
                local tail = t.rows[#shown]
                local actual = heights[tail] or t.rowHeight
                assert(gap == 6 and scroll == (#shown - 1) * t.rowHeight + actual)
                assert(actual == (compact and t.rowHeight or 30))
                assert(scroll + gap <= height - 33 and t.bar:IsShown())
                t.offset = 99
                shown = t.window(entries)
                assert(shown[#shown] == 21 and t.bar.forward:IsEnabled() == false)
                assert(t.bar.back:IsEnabled())
                t.window({1, 2})
                assert(gap == 6 and (heights[tail] or t.rowHeight) == t.rowHeight)
                assert(t.offset == 0 and not t.bar:IsShown())
                t.window(entries)
                height = 362
                t.window(entries)
                assert((heights[tail] or t.rowHeight) == t.rowHeight)
                assert(scroll == t.size * t.rowHeight)
                height = 351
            end
        end
        ''')

    def test_stats_fit_between_the_expanded_market_and_the_weekly_summary(self):
        run(SETUP + '''
        fullScan()
        local F, UI = AuctionCodex, AuctionCodex.UI
        UI.show("stats")
        local entries, market = {}
        for i = 1, 21 do entries[i] = i end
        for _, w in ipairs(widgets) do
            if w.kind == "Button" and w.parent == UI.statsToggle.parent and w:GetText() == "Market" then
                market = w
            end
        end
        assert(market and UI.statsToggle:IsVisible())
        local height = 613
        for _, panel in ipairs({UI.tradeList, UI.priceList}) do
            -- The height last measured before the anchors changed can lag behind.
            function panel:GetHeight() return 613 end
            local offset = 0
            function panel:SetPoint(point, other, relative, x, y)
                if point == 'TOPLEFT' then offset = y end
            end
            function panel:GetTop() return height + offset end
            function panel:GetBottom() return 0 end
        end
        for _, compact in ipairs({false, true}) do
            F.db.settings.compactRows = compact
            for _, expanded in ipairs({true, false}) do
                market:Click()
                assert(UI.marketPanel:IsShown() == expanded)
                for _, t in ipairs({UI.statsTable, UI.priceTable}) do
                    UI.statsToggle:Click()
                    local panel = t.frame.parent
                    assert(panel:IsVisible())
                    for _, room in ipairs({613, 550, 613}) do
                        height = room
                        local shown = t.window(entries)
                        local free = panel:GetTop() - panel:GetBottom() - UI.PAGE_SIZE.head - 2
                        free = free - UI.PAGE_ROW - 12
                        assert(#shown == math.min(#t.rows, math.floor(free / t.rowHeight)), #shown)
                        if expanded and height == 613 then assert(#shown == (compact and 7 or 6)) end
                        assert(t.bar:IsShown())
                    end
                end
            end
        end
        ''')

    def test_the_rows_fit_the_list_and_leave_no_empty_row(self):
        # Exercise the actual table in both densities. Mock just the space
        # allocated by frame anchors, which the unit-test client does not solve.
        run(SETUP + '''
        local F, UI = AuctionCodex, AuctionCodex.UI
        local entries = {}
        for i = 1, 25 do entries[i] = i end
        local function check(t, room)
            t.frame.parent.GetHeight = function() return room end
            for _, compact in ipairs({false, true}) do
                F.db.settings.compactRows = compact
                local shown = t.window(entries)
                local used = UI.PAGE_SIZE.head + 2 + #shown * t.rowHeight
                assert(used <= room, 'table exceeds its available room')
                assert(room - used < t.rowHeight, 'space for another whole row')
                assert(#shown == t.size and #shown <= #t.rows)
            end
        end
        for _, t in ipairs({UI.dealTable, UI.vendorTable, UI.bidTable, UI.craftTable}) do
            for _, height in ipairs({259, 302, 345, 351}) do check(t, height) end
        end
        ''')

    def test_strategy_footer_reflows_before_the_list_is_laid_out(self):
        run(SETUP + '''
        local UI = AuctionCodex.UI
        local room = 0
        local list = UI.craftTable.frame.parent
        function list:SetPoint(point, other, relative, x, y)
            if point == 'BOTTOMRIGHT' then room = 625 - UI.KPI_HEIGHT - 10 - y end
        end
        function list:GetHeight() return room end
        for _, open in ipairs({true, false, true, false}) do
            UI.craftProfOpen = open
            UI.refreshCrafting()
            assert(room == (open and 309 or 353), room)
            assert(UI.craftTable.size == (open and 7 or 9), UI.craftTable.size)
        end
        ''')

    def test_the_tables_have_the_rows(self):
        run(SETUP + '''local UI = AuctionCodex.UI
        assert(#UI.shopTable.rows == 10, #UI.shopTable.rows)
        assert(#UI.bidTable.rows == 15 and #UI.myBidTable.rows == 11, #UI.bidTable.rows)''')

    def test_the_model_pages_fit_their_rows(self):
        # Shopping list and My bids follow the model: input row (Shopping list only), the table
        # at its row height, the chart card, the button row; their rows fill the list.
        for name, top in (('SHOP_ROWS', 33 + 8), ('MY_BID_ROWS', 0)):
            with self.subTest(page=name):
                room = PAGE_MODEL - top - (47 + 8 + 112 + 8)
                used = 31 + rows_of(name) * 35
                self.assertLessEqual(used, room + 35)


if __name__ == '__main__':
    unittest.main()
