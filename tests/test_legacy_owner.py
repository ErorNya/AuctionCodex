"""History saved by 3.4 under realm and first name joins the character's current record."""

import unittest

from test_addon import QUIET_SETUP, run


class LegacyOwner(unittest.TestCase):
    def test_a_beta_record_made_first_still_gets_the_old_journal_stock_and_gold(self):
        run(QUIET_SETUP + '''
        local E, db = F.Engine, F.db
        local realm = E.realmName()
        UnitName = function() return 'Me' end
        local legacy = E.owner()
        assert(legacy == realm .. '-Me')
        -- 3.4: the journal, an item's totals, stock and gold by day under realm and first name
        db.chars[legacy] = {
            journal = { { at = 100, kind = 'buy', key = 'c:10', qty = 5, price = 50 } },
            stats = { ['c:10'] = { bought = 5, spent = 250, sold = 0, earned = 0, profit = 0, days = 1, lost = 0 } },
            positions = { ['c:10'] = { qty = 5, cost = 250 } },
        }
        db.gold = { [legacy] = { [20000] = 5000 } }
        db.characterIdentity, db.identityCollisions = {}, {}
        -- the beta: a surname, and a record under the full name made before the old one moved
        UnitName = function() return 'Me', 'Surname' end
        local full = realm .. '-Me Surname'
        db.characterIdentity[full] = { owner = full, guid = 'Player-1', name = 'Me Surname', realm = realm }
        db.chars[full] = {
            journal = { { at = 200, kind = 'buy', key = 'c:10', qty = 1, price = 60 } },
            stats = { ['c:10'] = { bought = 1, spent = 60, sold = 0, earned = 0, profit = 0, days = 1, lost = 0 } },
            positions = { ['c:10'] = { qty = 1, cost = 60 } },
        }
        db.gold[full] = { [20001] = 6000 }
        assert(E.owner() == full)
        local c = db.chars[full]
        assert(not db.chars[legacy] and not db.gold[legacy], 'nothing left under the old key')
        assert(#c.journal == 2 and c.journal[1].at == 100 and c.journal[2].at == 200)
        assert(c.stats['c:10'].bought == 6 and c.stats['c:10'].spent == 310)
        assert(c.positions['c:10'].qty == 6 and c.positions['c:10'].cost == 310)
        assert(db.gold[full][20000] == 5000 and db.gold[full][20001] == 6000)
        assert(E.owner() == full and #c.journal == 2, 'joined once')''')

    def test_an_old_record_another_guid_owns_stays_apart(self):
        run(QUIET_SETUP + '''
        local E, db = F.Engine, F.db
        local realm = E.realmName()
        local legacy = realm .. '-Me'
        db.chars[legacy] = { journal = { { at = 100, kind = 'buy', key = 'c:10', qty = 5 } } }
        db.characterIdentity = { [legacy] = { owner = legacy, guid = 'Player-2', name = 'Me', realm = realm } }
        UnitName = function() return 'Me', 'Surname' end
        E.owner()
        assert(db.chars[legacy] and #db.chars[legacy].journal == 1)''')


if __name__ == "__main__":
    unittest.main()


class StaleFileList(unittest.TestCase):
    def test_installing_over_a_running_game_asks_for_a_restart_and_leaves_the_save(self):
        from test_addon import HERE, load_lua, toc_files
        import lupa.lua51 as lupa
        lua = lupa.LuaRuntime(unpack_returned_tuples=True)
        load_lua(lua, HERE / "mock.lua")
        lua.execute("""
            C_AddOns = { GetAddOnMetadata = function(name, field) return '3.4.0' end }
            said = {}
            DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) said[#said + 1] = text end }
            ForeverFlipData = { schemaVersion = 5, chars = { ['Realm-Me'] = { journal = { { at = 1 } } } } }
            saved = ForeverFlipData
        """)
        for path in toc_files():
            load_lua(lua, path)
        out = lua.execute("""
            fire('ADDON_LOADED', 'ForeverFlip'); fire('PLAYER_LOGIN'); fire('AUCTION_HOUSE_SHOW'); fire('PLAYER_LOGOUT')
            assert(not ForeverFlip.db, 'nothing starts')
            assert(ForeverFlipData == saved and saved.schemaVersion == 5 and #saved.chars['Realm-Me'].journal == 1,
                'the save is written back as it was read')
            local n = #said
            SlashCmdList.FOREVERFLIP('')
            assert(#said == n + 1, '/ff repeats the message')
            return said[1]
        """)
        self.assertIn("3.4.0", out)
        self.assertIn("Exit the game", out)

    def test_a_matching_file_list_starts_normally(self):
        from test_addon import HERE, load_lua, toc_files
        import lupa.lua51 as lupa
        lua = lupa.LuaRuntime(unpack_returned_tuples=True)
        load_lua(lua, HERE / "mock.lua")
        for path in toc_files():
            load_lua(lua, path)
        lua.execute("C_AddOns = { GetAddOnMetadata = function() return ForeverFlip.version end }")
        lua.execute("fire('ADDON_LOADED', 'ForeverFlip')")
        self.assertTrue(lua.eval("ForeverFlip.db ~= nil"))
