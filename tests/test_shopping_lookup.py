"""Items are found for the shopping list by name, ID or Shift-click; the sniper can skip equipment."""

import unittest

from test_addon import SETUP, run

SHOP = SETUP + '''local F=AuctionCodex
local Sh,S=F.Shopping,F.Sniper
enableBrowse()
addItem(8170,'Rugged Leather',0,'commodity');addAuction(8170,500,20)
addItem(8171,'Rugged Hide',0,'commodity');addAuction(8171,900,5)
local got
local function find(text) got=nil;Sh.find(text,function(key,name,message) got={key=key,name=name,message=message} end) end
local function lookup(text) find(text);Sh.step();browseAnswer() end
'''


class LookupTests(unittest.TestCase):
    def test_a_name_the_game_does_not_know_is_searched_on_the_auction_house(self):
        run(SHOP + '''lookup('rugged leather')
        assert(got and got.key=='c:8170' and got.name=='Rugged Leather',got and got.message)''')

    def test_a_part_of_one_name_is_enough(self):
        run(SHOP + '''lookup('d leath');assert(got.key=='c:8170')''')

    def test_several_matches_are_named(self):
        run(SHOP + '''lookup('rugged');assert(not got.key and got.message:find('Rugged Hide',1,true),got.message)''')

    def test_nothing_listed_says_so(self):
        run(SHOP + '''lookup('Dreamfoil');assert(got.message=='not_listed')''')

    def test_an_item_id_works(self):
        run(SHOP + '''find('8170');if not got then Sh.step() end;assert(got.key=='c:8170')''')

    def test_the_add_button_saves_what_the_lookup_finds(self):
        run(SHOP + '''local UI=F.UI;UI.show('shop')
        UI.shopItem:SetText('Rugged Leather');UI.shopMax:SetText('3s');UI.shopAdd:Click()
        Sh.step();browseAnswer();assert(Sh.entry('c:8170') and Sh.entry('c:8170').max==300)''')

    def test_an_item_can_be_ignored_by_name(self):
        run(SHOP + '''local UI=F.UI;UI.show('shop')
        UI.shopItem:SetText('Rugged Leather');UI.shopIgnore:Click()
        Sh.step();browseAnswer();assert(Sh.blocked('c:8170') and not Sh.entry('c:8170'))''')

    def test_shift_click_fills_the_item_box(self):
        run(SETUP + '''enableHooks();ChatFrameUtil={InsertLink=function() return false end}
        local F=AuctionCodex;local UI=F.UI;UI.frame=nil;local p=CreateFrame('Frame');UI.createShop(p)
        UI.shopItem.HasFocus=function() return true end
        ChatFrameUtil.InsertLink(link(30));assert(UI.shopItem:GetText()==link(30))''')

    def test_names_compare_without_case_beyond_ascii(self):
        run(SETUP + r'''local U=AuctionCodex.Util
        assert(U.fold('\195\137toffe')==U.fold('\195\169toffe'))
        assert(U.fold('\208\160\208\163')=='\209\128\209\131')''')


class SniperGearTests(unittest.TestCase):
    def test_equipment_is_left_out_unless_on_the_shopping_list(self):
        run(SHOP + '''local key='g:900:test blade';F.db.settings.sniperNoGear=true
        S.threshold=function() return 1000 end
        assert(not S.judge(key,900,10,{}));assert(S.judge('c:8170',8170,10,{}))
        Sh.add(key,500);assert(S.judge(key,900,10,{}))''')

    def test_waiting_equipment_is_dropped_when_switched_on(self):
        run(SHOP + '''S.candidates={{key='g:900:test blade',score=1},{key='c:8170',score=1}}
        F.db.settings.sniperNoGear=true;S.dropSkipped()
        assert(#S.candidates==1 and S.candidates[1].key=='c:8170')''')


if __name__ == '__main__':
    unittest.main()
