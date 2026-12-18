"""What the site reads about the player's style: the market behind each buy and post, and the character."""

import unittest

from test_addon import SETUP, run

BASE = SETUP + '''local F=ForeverFlip
addItem(50,'Bolt of Linen Cloth',100,'commodity')
for i=1,4 do addAuction(50,900,5) end
fullScan()
'''


class TraderProfileTests(unittest.TestCase):
    def test_a_buy_and_a_post_record_the_usual_price_and_the_cheapest_lot(self):
        run(BASE + '''local c=F.Data.char(F.db,F.Engine.owner())
        local scope=F.Engine.scope();local h=F.Data.market(F.db,scope).history['c:50']
        F.Data.log(c,{at=100,kind='buy',key='c:50',name='Bolt',qty=2,amount=1700})
        F.Data.log(c,{at=101,kind='post',key='c:50',name='Bolt',qty=2,amount=1900})
        local buy,post=c.journal[#c.journal-1],c.journal[#c.journal]
        local usual=math.floor(F.Market.usual(h)+0.5)
        assert(buy.scope==scope and buy.mkt==usual and buy.low==math.floor(h.scan.low+0.5),tostring(buy.mkt))
        assert(post.mkt==usual and post.low==buy.low)''')

    def test_a_sale_and_an_unknown_item_carry_no_market_context(self):
        run(BASE + '''local c=F.Data.char(F.db,F.Engine.owner())
        F.Data.log(c,{at=100,kind='sell',key='c:50',name='Bolt',qty=1,amount=850,scope=F.Engine.scope()})
        F.Data.log(c,{at=101,kind='buy',key='c:999',name='X',qty=1,amount=5})
        assert(c.journal[#c.journal-1].mkt==nil and c.journal[#c.journal].mkt==nil and c.journal[#c.journal].low==nil)''')

    def test_the_character_profile_is_saved_on_entering_the_world(self):
        run(BASE + '''UnitClass=function() return 'Mage','MAGE',8 end
        UnitLevel=function() return 60 end
        GetProfessions=function() return 1,nil,nil,nil,5 end
        GetProfessionInfo=function(i)
          if i==1 then return 'Tailoring',nil,285,300,nil,nil,197 end
          return 'Cooking',nil,150,300,nil,nil,185 end
        fire('PLAYER_ENTERING_WORLD')
        local p=F.Data.char(F.db,F.Engine.owner()).profile
        assert(p.class=='MAGE' and p.level==60 and p.faction,tostring(p.class))
        assert(#p.profs==2 and p.profs[1].line==197 and p.profs[1].rank==285 and p.profs[1].max==300)''')

    def test_a_client_without_profession_answers_keeps_the_last_list(self):
        run(BASE + '''GetProfessions=function() return 1 end
        GetProfessionInfo=function() return 'Tailoring',nil,285,300,nil,nil,197 end
        F.Crafting.saveProfile(10)
        GetProfessions=nil
        local p=F.Crafting.saveProfile(20)
        assert(p.at==20 and #p.profs==1 and p.profs[1].line==197)''')


if __name__ == "__main__":
    unittest.main()
