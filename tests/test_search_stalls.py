"""Recipe key resolution and page events must not stall unrelated price checks."""

import unittest

from test_addon import SETUP, run


BASE = SETUP + '''local F=ForeverFlip;local D,T=F.Deals,F.Trade
F.db.settings.autoScan=false;F.db.settings.sniper=false;F.db.settings.autoVerify=false
'''


class SearchStallTests(unittest.TestCase):
    def test_selected_level_and_species_never_use_another_version_cached_for_the_id(self):
        run(BASE + '''enableBrowse()
        F.AH.rememberKey({itemID=20,itemLevel=12})
        F.AH.rememberKey({itemID=30,battlePetSpeciesID=7})
        local sent;C_AuctionHouse.SendSearchQuery=function(key) sent=key end
        local gear='g:20:@18:northern shortsword of healing'
        F.Shopping.add(gear,900,1,'Northern Shortsword of Healing')
        T.checkSelection(gear)
        assert(sent and sent.itemID==20 and sent.itemLevel==18)
        fire('ITEM_SEARCH_RESULTS_UPDATED',{itemID=20,itemLevel=12})
        assert(D.pending(gear) and not F.Shopping.checked[gear])
        fire('ITEM_SEARCH_RESULTS_UPDATED',sent)
        assert(T.readyToBuy(F.Shopping.savedDeal(gear)))
        F.AH.noteItemSearch({itemID=20,itemLevel=12})
        assert(not T.readyToBuy(F.Shopping.savedDeal(gear)))
        run(0.3)
        local pet='i:30:p13'
        F.Shopping.add(pet,31000,1,'Pet')
        T.checkSelection(pet)
        assert(sent.itemID==30 and sent.battlePetSpeciesID==13)
        fire('ITEM_SEARCH_RESULTS_UPDATED',{itemID=30,battlePetSpeciesID=7})
        assert(D.pending(pet) and not F.Shopping.checked[pet])
        fire('ITEM_SEARCH_RESULTS_UPDATED',sent)
        assert(T.readyToBuy(F.Shopping.savedDeal(pet)))
        F.AH.noteItemSearch({itemID=30,battlePetSpeciesID=7})
        assert(not T.readyToBuy(F.Shopping.savedDeal(pet)))
        assert(not F.AH.cachedKeys({id=30,kind='item'}))
        ''')

    def test_selected_item_without_a_plain_key_resolves_its_real_key_immediately(self):
        run(BASE + '''enableBrowse()
        F.Shopping.add('i:30',31000,1,'Linen Bag')
        local info=C_AuctionHouse.GetItemKeyInfo
        C_AuctionHouse.GetItemKeyInfo=function(key)
            if key.itemID==30 and key.itemLevel~=5 then return nil end
            return info(key)
        end
        local exact={itemID=30,itemLevel=5,itemSuffix=0}
        C_AuctionHouse.GetBrowseResults=function() return {{itemKey=exact,minPrice=30000,totalQuantity=1}} end
        local sent;C_AuctionHouse.SendSearchQuery=function(key) sent=key end
        T.checkSelection('i:30')
        assert(D.checkProgress('i:30')=='browse' and not sent)
        browseAnswer()
        assert(sent and sent.itemLevel==5 and D.checkProgress('i:30')=='checking...')
        for _,wrong in ipairs({{itemID=30},{itemID=30,itemLevel=5,battlePetSpeciesID=7}}) do
            fire('ITEM_SEARCH_RESULTS_UPDATED',wrong)
        end
        fire('COMMODITY_SEARCH_RESULTS_UPDATED',30)
        assert(D.pending('i:30') and not F.Shopping.checked['i:30'])
        fire('ITEM_SEARCH_RESULTS_UPDATED',exact)
        assert(not D.checkProgress('i:30') and T.readyToBuy(F.Shopping.savedDeal('i:30')))
        ''')

    def test_silent_item_selection_recovers_by_name_without_trusting_a_late_answer(self):
        for cached in (False, True):
            with self.subTest(cached=cached):
                remember = "F.AH.rememberKey({itemID=30,itemLevel=5})" if cached else ""
                run(BASE + '''enableBrowse()
                F.Shopping.add('i:30',31000,1,'Linen Bag')
                ''' + remember + '''
                T.checkSelection('i:30')
                run(D.VERSION_WAIT+1.1)
                local phase,seconds=D.checkProgress('i:30')
                assert(phase=='browse' and seconds>=D.VERSION_WAIT and seconds<D.FAST_WAIT)
                fire('ITEM_SEARCH_RESULTS_UPDATED',{itemID=30,itemLevel=5})
                assert(not F.Shopping.checked['i:30'] and not F.Shopping.savedDeal('i:30'))
                browseAnswer();assert(D.pending('i:30'));answer()
                assert(T.readyToBuy(F.Shopping.savedDeal('i:30')))
                ''')

    def test_latest_selection_precedes_unsent_checks_and_preserves_callbacks(self):
        run(BASE + '''throttleReady=false
        local UI=F.UI
        F.Shopping.add('c:10',90,1,'Linen Cloth')
        F.Shopping.add('i:30',31000,1,'Linen Bag')
        UI.openShopping('c:10')
        local answers=0
        D.verify('c:10',function() answers=answers+1 end)
        UI.selectShopping('i:30')
        assert(D.checkProgress('i:30')=='queued' and #D.requests==2 and not D.search)
        throttleReady=true;run(0.1)
        assert(D.search.key=='i:30' and D.checkProgress('c:10')=='queued')
        answer();run(0.5)
        assert(T.readyToBuy(F.Shopping.savedDeal('i:30')) and answers==0,'preserve the selected search for Buy')
        run(D.SELECTED_HOLD+1)
        assert(D.search.key=='c:10');answer()
        assert(answers==1 and not D.pending())
        ''')

    def test_older_dropped_selection_yields_before_retry_and_cannot_answer_new_selection(self):
        run(BASE + '''T.checkSelection('c:10');T.checkSelection('i:30')
        assert(D.search.key=='c:10' and D.checkProgress('i:30')=='queued')
        D.onDropped();run(0.3)
        assert(D.search.key=='i:30' and D.pending('c:10'))
        fire('COMMODITY_SEARCH_RESULTS_UPDATED',10)
        assert(D.search.key=='i:30');answer()
        run(0.4);assert(not D.search,'the two second retry delay still applies')
        run(1.5);assert(D.search.key=='c:10');answer()
        assert(not D.pending())
        ''')

    def test_selection_yields_between_versions_but_not_while_waiting_for_a_reply(self):
        run(BASE + '''enableBrowse()
        local key='g:20:northern shortsword of healing'
        F.AH.gearKeys=function() return {{itemID=20,itemLevel=1},{itemID=20,itemLevel=2}} end
        F.AH.rows=function() return {{unit=500,qty=1}},true end
        T.checkSelection(key);D.onBrowse()
        local status,_,index,total=D.checkProgress(key)
        assert(status=='versions' and index==1 and total==2)
        T.checkSelection('c:10')
        assert(D.search.key==key and not D.search.waitKey)
        fire('ITEM_SEARCH_RESULTS_UPDATED',{itemID=20,itemLevel=1})
        run(0.3);assert(D.search.key=='c:10');answer()
        run(0.3);assert(D.search.key==key and D.search.keyIndex==2)
        fire('ITEM_SEARCH_RESULTS_UPDATED',{itemID=20,itemLevel=2})
        assert(not D.pending())
        ''')

    def test_selected_shopping_price_stays_unverified_during_a_stalled_page(self):
        run(BASE + '''F.Shopping.add('c:10',90,1,'Linen Cloth')
        T.checkSelection('c:10');answer()
        local deal=F.Shopping.savedDeal('c:10')
        assert(T.readyToBuy(deal))
        local more=0
        C_AuctionHouse.RequestMoreCommoditySearchResults=function() more=more+1 end
        F.AH.rows=function() return {{unit=60,qty=1}},false end
        run(0.3);T.checkSelection('c:10');throttleReady=false;answer()
        local phase,_,page=D.checkProgress('c:10')
        assert(phase=='pages' and page==2 and more==0 and not T.readyToBuy(deal))
        throttleReady=true;run(0.1);assert(more==1)
        run(D.FAST_WAIT+1.1)
        assert(not D.pending('c:10') and not T.readyToBuy(deal))
        assert(not lastCall('StartCommoditiesPurchase'))
        ''')

    def test_owned_gear_key_does_not_replace_discovery_of_other_versions(self):
        run(BASE + '''enableBrowse()
        owned={{auctionID=70,itemKey={itemID=20,itemLevel=1,itemSuffix=0},
            itemLink=link(20,'Northern Shortsword of Healing'),quantity=1,buyoutAmount=9800,status=0}}
        fire('OWNED_AUCTIONS_UPDATED')
        T.checkPrice('g:20:northern shortsword of healing')
        assert(D.search.phase=='browse','one owned gear key does not reveal every version of the ending')
        ''')

    def test_intentional_pause_between_versions_does_not_use_reply_budget(self):
        run(BASE + '''enableBrowse();local completed=0
        F.AH.gearKeys=function() return {{itemID=20,itemLevel=1}} end
        F.AH.rows=function() return {{unit=500,qty=1}},true end
        D.enqueue('g:20:northern shortsword of healing',function(_,rows,full) assert(full);completed=completed+1 end,'paused',true)
        D.onBrowse();assert(D.search.waitKey)
        F.AH.nativeShown=function() return true end
        run(120);assert(D.search and completed==0,'native UI pause is not a network failure')
        F.AH.nativeShown=function() return false end
        run(0.3);fire('ITEM_SEARCH_RESULTS_UPDATED',{itemID=20,itemLevel=1})
        assert(completed==1 and not D.search)
        ''')

    def test_late_browse_after_timeout_cannot_prove_next_item_is_absent(self):
        run(BASE + '''enableBrowse();local answered,complete
        D.byName[30]=true
        D.enqueue('g:20:northern shortsword of healing',function() end,'first',true)
        D.enqueue('i:30',function(_,rows,full) answered,complete=rows,full end,'next',true)
        run(12);assert(D.search and D.search.key=='i:30')
        F.AH.gearKeys=function() return {} end;F.AH.browseFull=function() return true end
        D.onBrowse()
        assert(answered==nil and complete==false,'a late reply from the timed-out browse is not proof of no sellers')
        ''')

    def test_slow_versions_cannot_hold_every_other_item_for_minutes(self):
        run(BASE + '''enableBrowse();local complete;local finished=0
        local key='g:20:northern shortsword of healing'
        F.AH.gearKeys=function() local keys={} for i=1,60 do keys[i]={itemID=20,itemLevel=i} end return keys end
        F.AH.rows=function() return {{unit=500,qty=1}},true end
        D.enqueue(key,function(_,rows,full) finished=finished+1;complete=full end,'slow',true)
        T.checkPrice('c:10',function() end,true);D.onBrowse()
        local started=now
        for i=1,5 do
            if not D.search or D.search.key~=key then break end
            run(0.3);run(9)
            if D.search and D.search.key==key then fire('ITEM_SEARCH_RESULTS_UPDATED',D.search.keys[D.search.keyIndex]) end
        end
        assert(finished==1 and not complete,'bounded total wait returns an unknown result, never a verified deal')
        assert(now-started<50 and D.search and D.search.key=='c:10','unrelated checks get the connection back')
        ''')

    def test_timed_out_cached_key_is_forgotten_before_a_later_retry(self):
        run(BASE + '''enableBrowse();F.db.itemKeys={[30]={at=now,list={{l=5,s=0}}}}
        D.byName[30]=true
        T.checkPrice('i:30',function() end,true);run(0.3);run(11)
        assert(not F.AH.cachedKeys(F.Util.parseKey('i:30')),'a silent stale key must not be reused forever')
        ''')

    def test_a_sold_out_remembered_version_is_dropped_by_one_price_query(self):
        # Check all's last vendor deals each waited 13 s on a second remembered version that had
        # sold out: WoW Forever does not answer the search of a version nobody sells.
        run(BASE + '''enableBrowse();F.db.itemKeys={[30]={at=now,list={{l=5,s=0},{l=7,s=0}}}}
        local asked,sent=0,{}
        F.AH.searchVersions=function(keys) asked=#keys end
        F.AH.browseFull=function() return true end
        F.AH.searchKey=function(key) sent[#sent+1]=key.itemLevel end
        T.checkPrice('i:30',function() end,true)
        for _=1,60 do if D.search and D.search.key=='i:30' then break end run(0.05) end
        assert(D.search and D.search.phase=='prices' and asked==2,'both versions priced in one query first')
        F.AH.versionPrices=function() return {['5:0']=300} end
        D.onBrowse()
        local s=D.search
        assert(s.phase=='keys' and #s.keys==1 and s.keys[1].itemLevel==5,'only the listed version is read')
        run(0.3);run(0.3)
        assert(#sent==1 and sent[1]==5,'the sold-out version is never asked: '..#sent)
        ''')

    def test_owned_recipe_uses_its_real_key_without_plain_search_timeout(self):
        run(BASE + '''enableBrowse()
        addItem(12226,'Recipe: Crispy Bat Wing',10,'item');addAuction(12226,9799,1)
        local info=C_AuctionHouse.GetItemKeyInfo
        C_AuctionHouse.GetItemKeyInfo=function(key)
            if key.itemID==12226 and key.itemLevel~=1 then return nil end
            return info(key)
        end
        owned={{auctionID=70,itemKey={itemID=12226,itemLevel=1,itemSuffix=0},quantity=1,buyoutAmount=9800,status=0}}
        fire('OWNED_AUCTIONS_UPDATED')
        assert(T.owned[1].key=='i:12226','the exact key also supplies classification when the zero key is unknown')
        local sent={};C_AuctionHouse.SendSearchQuery=function(key) sent[#sent+1]=key end
        T.checkPrice('i:12226')
        assert(#sent==1 and sent[1].itemLevel==1,'use the exact owned recipe key immediately')
        fire('ITEM_SEARCH_RESULTS_UPDATED',{itemID=12226,itemLevel=1,itemSuffix=0})
        assert(T.prices['i:12226'] and T.prices['i:12226'].rows[1].unit==9799)
        assert(not D.pending('i:12226'))
        ''')

    def test_recipe_browse_key_is_reused_for_the_next_check(self):
        run(BASE + '''enableBrowse();addItem(12226,'Recipe: Crispy Bat Wing',10,'item')
        C_AuctionHouse.GetBrowseResults=function() return {{itemKey={itemID=12226,itemLevel=1,itemSuffix=0}}} end
        F.AH.browseAnswer(true)
        local sent;C_AuctionHouse.SendSearchQuery=function(key) sent=key end
        T.checkPrice('i:12226')
        assert(sent and sent.itemLevel==1,'ordinary item keys learned from browsing are reusable')
        ''')

    def test_item_added_page_completes_price_check_and_releases_next_item(self):
        run(BASE + '''local full=false;local completed=0;local more=0
        C_AuctionHouse.RequestMoreItemSearchResults=function() more=more+1 end
        F.AH.rows=function(item) return {{unit=300,qty=1,auctionID=1}},full end
        T.checkPrice('i:30',function() completed=completed+1 end,true)
        T.checkPrice('c:10',function() end,true)
        fire('ITEM_SEARCH_RESULTS_UPDATED',{itemID=30})
        assert(more==1 and completed==0)
        full=true;fire('ITEM_SEARCH_RESULTS_ADDED',{itemID=30})
        assert(completed==1,'ADDED is the reply to RequestMoreItemSearchResults')
        run(0.3);assert(D.search and D.search.key=='c:10','the next item is not held for ten seconds')
        ''')

    def test_commodity_added_page_completes_price_check(self):
        run(BASE + '''local full=false;local completed=0
        C_AuctionHouse.RequestMoreCommoditySearchResults=function() end
        F.AH.rows=function() return {{unit=300,qty=1}},full end
        T.checkPrice('c:10',function() completed=completed+1 end,true)
        fire('COMMODITY_SEARCH_RESULTS_UPDATED',10)
        full=true;fire('COMMODITY_SEARCH_RESULTS_ADDED',10)
        assert(completed==1 and not D.search,'commodity page additions complete the request')
        ''')


if __name__ == '__main__':
    unittest.main()
