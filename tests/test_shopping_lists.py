"""Shopping lists: a price as a percentage of the normal one, text export and import, and the line
at login."""
import unittest

from test_addon import SETUP, run


class ShoppingListTests(unittest.TestCase):
    def test_a_percentage_follows_the_normal_price(self):
        run(SETUP + """local F, S = AuctionCodex, AuctionCodex.Shopping
        local max, percent = S.parseMax(' 80% ')
        assert(max == nil and percent == 80 and S.parseMax('0%') == nil and S.parseMax('2s') == 200)
        local key = 'c:100'
        assert(S.add(key, nil, 5, 'Cloth', nil, 80))
        local history = F.Data.market(F.db, F.Engine.scope()).history
        history[key] = nil
        assert(S.entry(key).max == 0, 'no normal price: nothing is bought')
        assert(S.evaluate({ { unit = 1, qty = 5 } }, key, 1e6) == nil)
        local usual = F.Market.usual
        F.Market.usual = function() return 1000 end
        history[key] = { days = { { d = math.floor(F.Engine.clock() / 86400), min = 700 } } }
        assert(S.entry(key).max == 800 and S.maxPrice(key) == 800)
        assert(S.evaluate({ { unit = 700, qty = 9 } }, key, 1e6).qty == 5)
        assert(S.loginCheck():find('1', 1, true))
        history[key].days[1].min = 900
        assert(S.loginCheck() == nil)
        F.Market.usual = usual""")

    def test_export_and_import(self):
        run(SETUP + """local F, S = AuctionCodex, AuctionCodex.Shopping
        F.db.shopping = {}
        items[100] = items[100] or { name = 'Cloth', vendor = 1, commodity = true, cached = true }
        S.add('c:100', 250, 20, 'Cloth^;|x')
        S.add('g:527:#14307', nil, nil, 'blade of the tiger', nil, 75)
        local text = S.export()
        assert(text:find('max=250;qty=20', 1, true) and text:find('s=14307;max=75%', 1, true), text)
        assert(not text:find('|', 1, true))
        F.db.shopping = {}
        F.AH.kindOf = function(id) return id == 527 and 'gear' or 'commodity' end
        local taken, skipped = S.import(text .. '^No id;max=5')
        assert(taken == 2 and skipped == 1, taken .. ' ' .. skipped)
        assert(F.db.shopping['c:100'].max == 250 and F.db.shopping['c:100'].qty == 20)
        assert(F.db.shopping['g:527:#14307'].percent == 75)
        -- An item the game does not know yet waits, and is given up after a while.
        F.AH.kindOf = function() return nil end
        assert(S.import('x^A;id=100;max=1s') == 1 and S.importing)
        F.AH.kindOf = function() return 'commodity' end
        S.step()
        assert(not S.importing and F.db.shopping['c:100'].max == 100)""")


if __name__ == "__main__":
    unittest.main()
