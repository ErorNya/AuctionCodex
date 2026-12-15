"""Auction Codex runs alone. Only Compat reads the optional Auctionator integration."""

import pathlib
import re
import unittest

from test_addon import ADDON, runtime, toc_files

# Keep optional reads inside the compatibility adapter and reject other dependencies.
FOREIGN = re.compile(r'\b(TSM_API|TradeSkillMaster|Auctionator|AUCTIONATOR_\w+|AuctionDB|LibTSM\w*)\b')
OPTIONAL = {'Auctionator', 'AUCTIONATOR_PRICE_DATABASE', 'AUCTIONATOR_SHOPPING_LISTS'}
STRING = re.compile(r'"(?:[^"\\]|\\.)*"')


def code_lines(path: pathlib.Path):
    for number, line in enumerate(path.read_text(encoding='utf-8').splitlines(), 1):
        code = line.split('--', 1)[0]
        if code.strip():
            yield number, code


class StandaloneTests(unittest.TestCase):
    def test_the_toc_requires_no_other_addon(self):
        toc = (ADDON / 'AuctionCodex.toc').read_text(encoding='utf-8')
        self.assertNotRegex(toc, r'(?im)^##\s*(RequiredDeps|Dependencies|Dep\w*)\s*:')

    def test_only_compat_reads_optional_auctionator_data(self):
        found = [f'{p.name}:{n}: {c.strip()}' for p in toc_files() for n, c in code_lines(p)
                 for name in FOREIGN.findall(STRING.sub('', c))
                 if p.name != 'Compat.lua' or name not in OPTIONAL]
        self.assertEqual(found, [])

    def test_the_addon_loads_and_opens_without_any_library(self):
        lua = runtime()
        G = lua.globals()
        self.assertIsNone(G.LibStub)
        self.assertIsNone(G.Auctionator)
        self.assertIsNone(G.AuctionCodex.Compat.auctionatorList('missing'))
        self.assertEqual(len(G.AuctionCodex.Compat.auctionatorLists()), 0)
        lua.execute("fire('AUCTION_HOUSE_SHOW')")
        self.assertTrue(G.AuctionCodex.UI.frame)


if __name__ == '__main__':
    unittest.main()
