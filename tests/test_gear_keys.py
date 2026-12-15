"""Gear keys by the game's ending number, the same in every client language, and the move of what
was saved under translated names."""
import unittest

from test_addon import SETUP, run


class GearKeyTests(unittest.TestCase):
    def test_a_learned_ending_moves_saved_data_at_the_next_login(self):
        run(SETUP + """local F, U = AuctionCodex, AuctionCodex.Util
        F.db.gearEndings, F.db.gearPending = {}, nil
        U.endingsChanged()
        local old = U.key('gear', 527, 'Wolf Blade of the Tiger')
        assert(old == 'g:527:wolf blade of the tiger')
        local market = F.Data.market(F.db, F.Engine.scope())
        market.history[old] = { days = { { d = 5, m = 100 } } }
        local char = F.Engine.char()
        char.positions[old] = { qty = 2, cost = 500 }
        F.db.shopping = { [old] = { max = 90, qty = 1 } }
        char.journal[#char.journal + 1] = { key = old, kind = 'buy' }
        local link = '|cff1eff00|Hitem:527::::::::22:1484::1:1:12727|h[Wolf Blade of the Tiger]|h|r'
        assert(U.endingFromLink(527, link) == 14307)
        U.learnEnding(527, U.endingFromLink(527, link), U.linkName(link))
        assert(U.key('gear', 527, 'Wolf Blade of the Tiger') == old, 'not in the middle of a session')
        assert(F.Data.adoptEndings(F.db) == 1)
        local new = 'g:527:#14307'
        assert(U.key('gear', 527, 'Wolf Blade of the Tiger') == new)
        local item = U.parseKey(new)
        assert(item.suffix == 14307 and item.name == 'wolf blade of the tiger')
        assert(market.history[new].days[1].m == 100 and market.history[old] == nil)
        assert(char.positions[new].qty == 2 and F.db.shopping[new].max == 90)
        assert(char.journal[#char.journal].key == new)
        assert(not U.otherLanguage(new) and U.otherLanguage('g:527:#14308'))
        assert(U.currentKey(old) == new)""")

    def test_another_client_language_keeps_the_numbered_data(self):
        run(SETUP + """local F, U = AuctionCodex, AuctionCodex.Util
        F.db.gearEndings, F.db.gearPending, F.db.gearLocale = {}, nil, nil
        U.endingsChanged()
        U.learnEnding(527, 14307, 'Blade of the Tiger')
        F.Data.adoptEndings(F.db)
        local market = F.Data.market(F.db, F.Engine.scope())
        market.history['g:527:#14307'] = { days = { { d = 5, m = 100 } } }
        GetLocale = function() return 'ruRU' end
        F.Data.adoptEndings(F.db)
        assert(U.parseKey('g:527:#14307').name == '')
        -- The Russian name's own data, from before its number was known.
        local ru = 'клинок тигра'
        market.history['g:527:' .. ru] = { days = { { d = 6, m = 120 } } }
        U.learnEnding(527, 14307, 'Клинок тигра')
        F.Data.adoptEndings(F.db)
        local h = market.history['g:527:#14307']
        assert(#h.days == 2 and h.days[1].d == 5 and market.history['g:527:' .. ru] == nil)""")

    def test_exact_name_precedes_a_case_folded_alias(self):
        run(SETUP + """local F, U = AuctionCodex, AuctionCodex.Util
        F.db.gearEndings = { [527] = { [1] = 'клинок', [2] = 'Клинок' } }
        U.endingsChanged()
        assert(U.key('gear', 527, 'клинок') == 'g:527:#1')
        assert(U.key('gear', 527, 'Клинок') == 'g:527:#2')
        assert(U.fold('ЁЄІЇҐ É×') == 'ёєіїґ é×')""")


if __name__ == "__main__":
    unittest.main()
