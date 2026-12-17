"""WoW Forever without realms: the house is named after the region and ruleset."""
import unittest

from test_addon import run

REALMLESS = """
GetRealmName = function() return '' end
GetNormalizedRealmName = function() return '' end
GetCurrentRegionName = function() return 'EU' end
Enum.GameRule = { PvPRuleset = 1, RPRuleset = 2 }
C_GameRules = { IsGameRuleActive = function() return false end }
local F = ForeverFlip
local E, db = F.Engine, F.db
db.realmName = nil
"""


class RealmlessTests(unittest.TestCase):
    def test_a_saved_name_from_another_region_does_not_override_the_active_ruleset(self):
        run(REALMLESS + """db.realmName = 'US Normal'
        C_GameRules = { IsGameRuleActive = function(rule) return rule == 1 end }
        assert(E.scope() == 'EU PvP-Alliance', E.scope())
        local function pack(scope, value)
            return 'FF3|'..scope..'|'..F.Share.enc(now)..'|c:10,'..value..',1,2,'
        end
        local eu, us, rp = E.scope(), 'US PvP-Alliance', 'EU Roleplay PvP-Alliance'
        ForeverFlipShared={scans={pack(eu,'a'),pack(us,'b'),pack(rp,'c')},
            official={[eu]=now,[us]=now,[rp]=now}}
        assert(F.Raw.importCommunity()==1)
        assert(db.markets[eu].history['c:10'].shared.m==10)
        assert(not db.markets[us] and not db.markets[rp])""")

    def test_home_market_is_saved_before_a_first_scan_even_on_hardcore(self):
        run(REALMLESS + """
        E.house = 'Neutral'
        E.handle('PLAYER_ENTERING_WORLD')
        assert(db.chars['EU Normal-Me'].homeScope == 'EU Normal-Alliance')
        Enum.GameRule.HardcoreRuleset = 3
        C_GameRules = { IsGameRuleActive = function(rule) return rule == 3 end }
        UnitFactionGroup = function() return 'Horde' end
        E.handle('PLAYER_ENTERING_WORLD')
        assert(db.chars['EU Normal-Me'].homeScope == 'EU Normal (HC)-Horde')
        UnitFactionGroup = function() return nil end
        E.handle('PLAYER_ENTERING_WORLD')
        assert(db.chars['EU Normal-Me'].homeScope == 'EU Normal (HC)-Horde')""")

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
        ForeverFlipRaw = { scans = { { scope = '?-Alliance', realm = '?', at = 500, count = 1, seal = old, rows = rows } } }
        assert(E.rehome() == true)
        local h = db.markets['EU Normal-Alliance'].history
        assert(h.a.n == 'new' and h.b.n == 'kept', 'the newer record stays, the rest is added')
        assert(db.markets['?-Alliance'] == nil and db.markets['-Alliance'] == nil and db.chars['?-Me'] == nil)
        assert(db.cuts['EU Normal-Alliance'] == 0.05)
        local c = db.chars['EU Normal-Me']
        assert(c.journal[1].at == 10 and c.journal[2].at == 20 and c.invoices[1].at == 20 and c.positions.b == 1)
        assert(c.listings[1].scope == 'EU Normal-Alliance')
        assert(E.rehome() == false, 'once')
        local s = ForeverFlipRaw.scans[1]
        assert(s.scope == 'EU Normal-Alliance' and s.realm == 'EU Normal' and s.count == 1, s.scope)
        assert(s.seal == F.Raw.chain(F.Raw.chain(0, rows), 'EU Normal-Alliance|500|1'), 'sealed under the new name')""")

    def test_a_scan_refused_for_its_empty_name_is_renamed_too(self):
        """Issue 3: 3.3.0 kept scans of "-Horde", which Sync refused as a bad auction house name."""
        run(REALMLESS + """
        local rows = '1,1,100,0,0,3,0,c,'
        local old = F.Raw.chain(F.Raw.chain(0, rows), '-Horde|500|1')
        ForeverFlipRaw = { scans = { { scope = '-Horde', realm = '', at = 500, count = 1, seal = old, rows = rows } } }
        assert(E.rehome() == true)
        local s = ForeverFlipRaw.scans[1]
        assert(s.scope == 'EU Normal-Horde' and s.realm == 'EU Normal', s.scope)
        assert(s.seal == F.Raw.chain(F.Raw.chain(0, rows), 'EU Normal-Horde|500|1'), 'sealed under the new name')""")

    def test_a_realm_with_a_name_is_left_alone(self):
        run("""local F = ForeverFlip
        F.db.markets['?-Alliance'] = { history = {} }
        assert(F.Engine.rehome() == false and F.db.markets['?-Alliance'])""")

    def test_own_auctions_under_a_surname(self):
        run("""UnitName = function() return 'Me', 'Surname' end
        local A = ForeverFlip.AH
        A.refreshPlayer()
        assert(A.isPlayer('Me Surname') and A.isPlayer('Me') and not A.isPlayer('Me Other'))""")


if __name__ == '__main__':
    unittest.main()
