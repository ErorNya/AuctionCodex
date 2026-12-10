"""WoW Forever without realms: the house is named after the region and ruleset."""
import unittest

from test_addon import run

REALMLESS = """
GetRealmName = function() return '' end
GetNormalizedRealmName = function() return '' end
GetCurrentRegionName = function() return 'EU' end
Enum.GameRule = { PvPRuleset = 1, RPRuleset = 2 }
C_GameRules = { IsGameRuleActive = function() return false end }
local F = AuctionCodex
local E, db = F.Engine, F.db
db.realmName = nil
"""


class RealmlessTests(unittest.TestCase):
    def test_the_house_is_named_after_the_ruleset(self):
        run(REALMLESS + """assert(E.realmName() == 'EU Normal', E.realmName())
        assert(E.scope() == 'EU Normal-Alliance' and E.owner() == 'EU Normal-Me', E.scope())
        C_GameRules = { IsGameRuleActive = function(rule) return rule == 1 end }
        assert(E.realmName() == 'EU PvP', E.realmName())""")

    def test_what_was_saved_without_a_name_moves_there(self):
        """The Sync repository also checks the renamed scans against its own seal (test_sync_realmless.py)."""
        run(REALMLESS + """
        db.markets['?-Alliance'] = { history = { a = { n = 'new' } } }
        db.markets['-Alliance'] = { history = { a = { n = 'old' }, b = { n = 'kept' } } }
        db.cuts = { ['?-Alliance'] = 0.05 }
        db.chars['?-Me'] = { journal = { { at = 20 } }, invoices = { { at = 20 } },
            listings = { { at = 20, scope = '?-Alliance' } }, positions = {} }
        db.chars['-Me'] = { journal = { { at = 10 } }, invoices = { { at = 10 } }, positions = { b = 1 } }
        local rows = '1,1,100,0,0,3,0,c,'
        local old = F.Raw.chain(F.Raw.chain(0, rows), '?-Alliance|500|1')
        AuctionCodexRaw = { scans = { { scope = '?-Alliance', realm = '?', at = 500, count = 1, seal = old, rows = rows } } }
        assert(E.rehome() == true)
        local h = db.markets['EU Normal-Alliance'].history
        assert(h.a.n == 'new' and h.b.n == 'kept', 'the newer record stays, the rest is added')
        assert(db.markets['?-Alliance'] == nil and db.markets['-Alliance'] == nil and db.chars['?-Me'] == nil)
        assert(db.cuts['EU Normal-Alliance'] == 0.05)
        local c = db.chars['EU Normal-Me']
        assert(c.journal[1].at == 10 and c.journal[2].at == 20 and c.invoices[1].at == 20 and c.positions.b == 1)
        assert(c.listings[1].scope == 'EU Normal-Alliance')
        assert(E.rehome() == false, 'once')
        local s = AuctionCodexRaw.scans[1]
        assert(s.scope == 'EU Normal-Alliance' and s.realm == 'EU Normal' and s.count == 1, s.scope)
        assert(s.seal == F.Raw.chain(F.Raw.chain(0, rows), 'EU Normal-Alliance|500|1'), 'sealed under the new name')""")

    def test_a_scan_refused_for_its_empty_name_is_renamed_too(self):
        """Issue 3: 3.3.0 kept scans of "-Horde", which Sync refused as a bad auction house name."""
        run(REALMLESS + """
        local rows = '1,1,100,0,0,3,0,c,'
        local old = F.Raw.chain(F.Raw.chain(0, rows), '-Horde|500|1')
        AuctionCodexRaw = { scans = { { scope = '-Horde', realm = '', at = 500, count = 1, seal = old, rows = rows } } }
        assert(E.rehome() == true)
        local s = AuctionCodexRaw.scans[1]
        assert(s.scope == 'EU Normal-Horde' and s.realm == 'EU Normal', s.scope)
        assert(s.seal == F.Raw.chain(F.Raw.chain(0, rows), 'EU Normal-Horde|500|1'), 'sealed under the new name')""")

    def test_a_realm_with_a_name_is_left_alone(self):
        run("""local F = AuctionCodex
        F.db.markets['?-Alliance'] = { history = {} }
        assert(F.Engine.rehome() == false and F.db.markets['?-Alliance'])""")

    def test_own_auctions_under_a_surname(self):
        run("""UnitName = function() return 'Me', 'Surname' end
        local A = AuctionCodex.AH
        A.refreshPlayer()
        assert(A.isPlayer('Me Surname') and A.isPlayer('Me') and not A.isPlayer('Me Other'))""")


if __name__ == '__main__':
    unittest.main()
