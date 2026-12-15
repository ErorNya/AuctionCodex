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

    def test_both_price_packs_are_optional_dependencies(self):
        toc = (check_savedata.HERE.parent / 'AuctionCodex' / 'AuctionCodex.toc').read_text(encoding='utf-8')
        deps = next(line for line in toc.splitlines() if line.startswith('## OptionalDeps:'))
        names = [name.strip() for name in deps.split(':', 1)[1].split(',')]
        self.assertLess(names.index('AuctionCodex_Shared'), names.index('AuctionCodex_Official'))

    def test_official_prices_reach_the_saved_realm_even_with_an_older_shared_pack(self):
        for shared in (False, True):
            with self.subTest(shared=shared):
                folder, game, saved = account('c:6')
                with folder:
                    original = saved.read_bytes()
                    addons = game / 'Interface' / 'AddOns'
                    if shared:
                        community = addons / 'AuctionCodex_Shared' / 'Data.lua'
                        community.parent.mkdir(parents=True)
                        community.write_text('AuctionCodexShared = { generated = 1000, scans = {} }', encoding='utf-8')
                    official = addons / 'AuctionCodex_Official' / 'Data.lua'
                    official.parent.mkdir(parents=True)
                    official.write_text("""
                        local s = AuctionCodexShared or {}
                        AuctionCodexShared = s
                        s.generated = s.generated or 46656
                        s.official = { ["EU-Alliance"] = 46656 }
                        s.scans = { 'FF1|EU-Alliance|1000|c:5,2s,2s,5' }
                    """, encoding='utf-8')
                    notes, errors = check_savedata.check(game, saved)
                    self.assertEqual(errors, [], notes)
                    self.assertTrue(any('EU-Alliance: 2 price entries' in n for n in notes), notes)
                    self.assertEqual(original, saved.read_bytes())

    def test_a_deal_without_prices_is_told(self):
        found = self.broken('c:6')
        self.assertTrue(any('c:5' in line for line in found), found)
        self.assertFalse(any('language' in line for line in found), found)

    def test_names_of_another_language_in_the_newest_scan_are_told(self):
        found = self.broken('g:7:меч')
        self.assertTrue(any('language' in line for line in found), found)


if __name__ == '__main__':
    unittest.main()
