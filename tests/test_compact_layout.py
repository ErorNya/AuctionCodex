"""T26: list pages use the height they have: no whole empty row above the bottom panel."""

import re
import unittest
from pathlib import Path

from test_addon import SETUP, run

# UI.lua and its page files (UI*.lua): the window's whole source.
ADDON = Path(__file__).resolve().parent.parent / 'AuctionCodex'
UI = ''.join(path.read_text(encoding='utf-8') for path in sorted((ADDON / 'UI').glob('*.lua')))
PAGE = 432  # height of a page (the Crafting page's note: 432 - 108 = 324 = 24 + 15 x 20)
HEADER, ROW = 24, 20
PAGE_MODEL = 640  # the page in the model's window, 780 x 640 after the top bar

# (rows constant, the function creating the page)
PAGES = [
    ('BID_ROWS', 'createBids'),
    ('DEAL_ROWS', 'createDeals'),
    ('CRAFT_ROWS', 'createCrafting'),
]


def rows_of(name):
    return int(re.search(r'^local %s = (\d+)' % name, UI, re.M).group(1))


def bottom_of(function):
    body = UI[UI.index('function UI.%s(p)' % function):]
    return int(re.search(r'list:SetPoint\("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, (\d+)\)', body).group(1))


class CompactListTests(unittest.TestCase):
    def test_the_rows_fit_the_list_and_leave_no_empty_row(self):
        for name, function in PAGES:
            with self.subTest(page=function):
                room = PAGE - bottom_of(function)
                used = HEADER + rows_of(name) * ROW
                self.assertLessEqual(used, room, '%s: %d rows need %d of %d px' % (name, rows_of(name), used, room))
                if name != 'DEAL_ROWS':  # Deals keeps a filter bar between its list and the footer
                    self.assertLess(room - used, ROW, '%s leaves a whole row empty' % name)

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
