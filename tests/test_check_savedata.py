"""tools/check_savedata.py: the rules the real saved data is held to."""

import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / 'tools'))
import check_savedata  # noqa: E402


def account(language_key):
    folder = tempfile.TemporaryDirectory()
    game = pathlib.Path(folder.name)
    saved = game / 'WTF' / 'Account' / 'ONE' / 'SavedVariables' / 'AuctionCodex.lua'
    saved.parent.mkdir(parents=True)
    (game / 'WTF' / 'Config.wtf').write_text('SET textLocale "enUS"', encoding='utf-8')
    saved.write_text('''AuctionCodexData = { markets = { ["EU-Alliance"] = {
        history = { ["%s"] = { scan = { at = 1000, market = 500 } } },
        last = { at = 1000, stats = {}, deals = { { key = "c:5", mode = "flip", profit = 1 } } },
    } } }''' % language_key, encoding='utf-8')
    return folder, game, saved


class SavedDataCheckTests(unittest.TestCase):
    def broken(self, key):
        folder, game, saved = account(key)
        with folder:
            return check_savedata.check(game, saved)[1]

    def test_a_deal_without_prices_is_told(self):
        found = self.broken('c:6')
        self.assertTrue(any('c:5' in line for line in found), found)
        self.assertFalse(any('language' in line for line in found), found)

    def test_names_of_another_language_in_the_newest_scan_are_told(self):
        found = self.broken('g:7:меч')
        self.assertTrue(any('language' in line for line in found), found)


if __name__ == '__main__':
    unittest.main()
