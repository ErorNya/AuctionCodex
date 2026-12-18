"""P0 regressions for character identity and immutable merchant queue entries."""

import unittest

from test_addon import run


class IdentitySafetyTests(unittest.TestCase):
    def test_same_name_and_different_guid_get_separate_character_records(self):
        run(
            """local E,F = ForeverFlip.Engine,ForeverFlip
            local oldName,oldGuid = UnitName,UnitGUID
            local family,guid = 'Family-A','Player-101'
            UnitName=function() return 'Same',family end; UnitGUID=function() return guid end
            local first,firstChar=E.owner(),E.char()
            family,guid='Family-A','Player-202'
            local second,secondChar=E.owner(),E.char()
            assert(first ~= second and firstChar ~= secondChar)
            assert(second:find('Player-202',1,true))
            assert(#F.db.identityCollisions == 1 and F.db.identityCollisions[1].previous == 'Player-101')
            UnitName,UnitGUID=oldName,oldGuid"""
        )

    def test_surname_is_part_of_legacy_owner_key(self):
        run(
            """local E=ForeverFlip.Engine
            local oldName,oldGuid = UnitName,UnitGUID
            UnitName=function() return 'Same','Family-A' end; UnitGUID=function() return 'Player-301' end
            local a=E.owner()
            UnitName=function() return 'Same','Family-B' end; UnitGUID=function() return 'Player-302' end
            local b=E.owner()
            assert(a ~= b and a:find('Family%-A') and b:find('Family%-B'))
            UnitName,UnitGUID=oldName,oldGuid"""
        )

    def test_old_first_name_record_is_migrated_with_a_collision_report(self):
        run(
            """local E,F=ForeverFlip.Engine,ForeverFlip
            local oldName,oldGuid=UnitName,UnitGUID
            F.db.characterIdentity['Realm-Me']=nil
            F.db.chars['Realm-Me']={positions={['i:10']={qty=2}}}
            UnitName=function() return 'Me','Surname' end; UnitGUID=function() return 'Player-303' end
            local owner=E.owner()
            assert(owner=='Realm-Me Surname' and F.db.chars[owner].positions['i:10'].qty==2)
            assert(not F.db.chars['Realm-Me'] and #F.db.identityCollisions==1)
            UnitName,UnitGUID=oldName,oldGuid"""
        )

    def test_guid_keeps_owner_stable_through_a_rename(self):
        run(
            """local E=ForeverFlip.Engine
            local oldName,oldGuid=UnitName,UnitGUID
            local family='Family-A'
            UnitName=function() return 'Same',family end; UnitGUID=function() return 'Player-404' end
            local first=E.owner()
            family='Family-Renamed'
            local renamed=E.owner()
            assert(first==renamed, first..' / '..renamed)
            UnitName,UnitGUID=oldName,oldGuid"""
        )


class VendorQueueSafetyTests(unittest.TestCase):
    def test_replaced_stack_is_not_sent_or_booked(self):
        run(
            """local F,T=ForeverFlip,ForeverFlip.Trade
            local c=F.Data.char(F.db,F.Engine.owner())
            addItem(20,'Northern Shortsword',1070,'gear')
            for i=1,7 do putBag(0,i,20,1,'Northern Shortsword of Healing') end
            local key=F.AH.keyFor(20,bags[0][1].hyperlink)
            F.Data.addPosition(c,key,'Northern Shortsword of Healing',7,100,'vendor',1070,now)
            MerchantFrame:Show(); assert(T.sellAllToVendor()==7)
            putBag(0,7,20,1,'Northern Shortsword of Nature Protection')
            run(2)
            assert(#soldToVendor==6 and c.positions[key].qty==1)"""
        )


if __name__ == "__main__":
    unittest.main()
