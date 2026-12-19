"""The Buy materials window of Crafting and Levelling: a long plan scrolls inside the window instead
of running past its bottom edge, and a greyed Buy materials button says why it is greyed."""

import unittest

from test_addon import run


ITEMS = """
    local F = ForeverFlip
    local items = {}
    for i = 1, 14 do
        addItem(100 + i, 'Material ' .. i, 0, 'commodity')
        items[i] = { key = 'c:' .. (100 + i), id = 100 + i, qty = i, max = 10, total = 10 * i, name = 'Material ' .. i }
    end
"""


class MaterialPopupTests(unittest.TestCase):
    def test_a_long_plan_scrolls_inside_the_window(self):
        out = run(ITEMS + """
            local w = F.UI.showMaterialPopup('level', items, { title = 'Buy materials for Enchanting' }, function() end)
            assert(w and w:IsShown())
            local shown = 0
            for _, r in ipairs(w.rows) do
                if r:IsShown() then shown = shown + 1 end
            end
            assert(shown == 8, 'eight rows fit, got ' .. shown)
            assert(w.rows[1].name:GetText() == 'Material 1')
            w.scripts.OnMouseWheel(w, -3)
            assert(w.rows[1].name:GetText() == 'Material 4', w.rows[1].name:GetText())
            w.scripts.OnMouseWheel(w, -20)
            assert(w.rows[8].name:GetText() == 'Material 14', 'the last material can be reached')
            return w.offset
        """)
        self.assertEqual(out, 6)

    def test_a_short_plan_has_no_empty_rows(self):
        run(ITEMS + """
            local w = F.UI.showMaterialPopup('craft', { items[1], items[2] }, {}, function() end)
            local shown = 0
            for _, r in ipairs(w.rows) do
                if r:IsShown() then shown = shown + 1 end
            end
            assert(shown == 2)
        """)

    def test_a_greyed_buy_materials_says_why(self):
        run("""
            local F = ForeverFlip
            local UI = F.UI
            local button, stop = CreateFrame('Button'), CreateFrame('Button')
            F.AH.isOpen = function() return false end
            UI.common.materialButton('craft', button, stop, true)
            assert(not button:IsEnabled())
            assert(button.ffDisabledWhy == 'Open the auction house to buy materials.')
            F.AH.isOpen = function() return true end
            UI.common.materialButton('craft', button, stop, false)
            assert(button.ffDisabledWhy:find('Nothing to buy', 1, true))
            UI.common.materialButton('craft', button, stop, true)
            assert(button:IsEnabled() and not rawget(button, 'ffDisabledWhy'))
        """)


if __name__ == "__main__":
    unittest.main()
