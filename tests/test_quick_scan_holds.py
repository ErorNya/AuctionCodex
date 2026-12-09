"""Phantom finds under another language's names, a quick scan stuck behind old candidates, and one
version-price query for the gear of a Check all."""

import unittest

from test_addon import SETUP, run

BASE = '''local F=AuctionCodex;local D,S,U=F.Deals,F.Sniper,F.Util
'''


class QuickScanHoldTests(unittest.TestCase):
    def test_a_name_of_another_language_is_told_by_its_script(self):
        run(BASE + '''assert(not U.otherLanguage('g:80:giant club'))
        assert(U.otherLanguage('g:80:маячащий чекан'))
        assert(not U.otherLanguage('c:10') and not U.otherLanguage('i:10'))
        GetLocale=function() return 'ruRU' end
        assert(U.otherLanguage('g:80:giant club'))
        assert(not U.otherLanguage('g:80:маячащий чекан'))
        D.scope=F.Engine.scope()
        D.add({key='g:80:giant club',id=80,kind='gear',mode='flip',qty=1,cost=1,profit=1,exit=9},D.scope)
        assert(#D.list==0,'no deal of a name no lot here carries')''')

    def test_old_candidates_do_not_hold_a_new_quick_scan(self):
        run(BASE + '''enableBrowse(2);F.db.settings.sniper=false;F.db.settings.autoVerify=false
        S.candidates={{key='c:10',score=1}};S.roundAt=nil
        assert(S.startQuick())
        S.step()
        assert(S.query,'the round is sent')''')

    def test_check_all_asks_the_versions_of_waiting_gear_in_one_query(self):
        run(SETUP + BASE + '''local A=F.AH
        F.db.settings.autoVerify=false
        addItem(21,'Iron Mace',100,'gear')
        local two={ {l=1,s=1}, {l=1,s=2} }
        F.db.itemKeys={ [20]={at=now,list=two}, [21]={at=now,list=two} }
        local asked={}
        A.searchVersions=function(keys) asked[#asked+1]=#keys end
        A.versionPrices=function() return { ['1:1']=500 } end
        A.browseFull=function() return true end
        A.keyInfoReady=function() return true end
        local read={}
        A.searchKey=function(k) read[#read+1]=k.itemID..':'..k.itemSuffix end
        D.startBatch('bids',{'g:20:northern shortsword of healing','g:21:iron mace'},false)
        run(1)
        assert(#asked==1 and asked[1]==4,'both items in one query: '..tostring(asked[1]))
        D.onBrowse()
        run(30)
        assert(#asked==1,'the second item asks nothing more: '..#asked)
        assert(table.concat(read,' '):find('21:1',1,true),table.concat(read,' '))
        assert(not table.concat(read,' '):find(':2',1,true),'unlisted versions are not read')''')


if __name__ == '__main__':
    unittest.main()
