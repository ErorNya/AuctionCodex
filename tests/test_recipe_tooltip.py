"""On WoW Forever a recipe's or manual's tooltip hands out the link of the item it makes, while the
tooltip data's id is the recipe itself (issue #15): the tooltip describes the recipe."""

import unittest

from test_addon import SETUP, run

RECIPE = r'''fullScan()
GameTooltip.itemLink = link(10)
local function hover(data)
    tooltipLines = {}
    tooltipCalls[1](GameTooltip, data)
    return UI.tipCache and UI.tipCache.link
end
'''


class RecipeTooltipTests(unittest.TestCase):
    def test_the_tooltip_data_id_wins_over_the_crafted_items_link(self):
        run(SETUP + 'local F, UI = ForeverFlip, ForeverFlip.UI\n' + RECIPE + r'''
        assert(F.Compat.tooltipLink(GameTooltip, { id = 10 }) == link(10), 'the same item keeps its link')
        assert(F.Compat.tooltipLink(GameTooltip, nil) == link(10), 'no data: the tooltip link')
        local recipe = F.Compat.tooltipLink(GameTooltip, { id = 20, hyperlink = link(10) })
        assert(recipe and recipe:match('item:(%d+)') == '20', tostring(recipe))
        assert(F.Compat.tooltipLink(GameTooltip, { id = 20, hyperlink = link(20) }) == link(20))
        local shown = hover({ id = 20 })
        assert(shown and shown:match('item:(%d+)') == '20', 'lines of the recipe: ' .. tostring(shown))''')

    def test_classic_tooltip_describes_the_recipe_too(self):
        from test_classic_ui import classic, clean

        lua = classic()
        lua.execute(RECIPE + r'''
        local asked
        local keyFor = F.AH.keyFor
        F.AH.keyFor = function(id, ...) asked = id; return keyFor(id, ...) end
        hover({ id = 20 })
        F.AH.keyFor = keyFor
        assert(asked == 20, 'the recipe is looked up: ' .. tostring(asked))''')
        clean(lua)


if __name__ == '__main__':
    unittest.main()
