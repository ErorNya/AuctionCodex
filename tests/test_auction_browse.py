"""Player Buy queries use the native house filters. Local previews only show verified matches."""

import unittest

from test_addon import run


BROWSE = '''
local A, AH = AuctionCodex.AH, C_AuctionHouse
enableBrowse()
Enum.AuctionHouseFilter = {
  UncollectedOnly=1, UsableOnly=2, PoorQuality=6, CommonQuality=7,
  UncommonQuality=8, RareQuality=9, EpicQuality=10, LegendaryQuality=11
}
local function query() return lastCall('SendBrowseQuery')[2] end
'''


class PlayerBrowseTests(unittest.TestCase):
    def test_native_filters_have_named_fields_and_use_the_game_enums(self):
        run(BROWSE + '''
        Enum.AuctionHouseFilter.EpicQuality = 99
        local spec = {class=2, sub={{classID=4, subClassID=0, inventoryType=1},
            {classID=4, subClassID=1}}, minLevel=12, maxLevel=32,
            usable=true, uncollected=true, rarities={[0]=true,[4]=true,[5]=true}}
        assert(A.playerBrowse('Hood', spec))
        local q = query()
        assert(q.searchString=='Hood' and q.minLevel==12 and q.maxLevel==32)
        assert(q.sorts[1].sortOrder==Enum.AuctionHouseSortOrder.Price and not q.sorts[1].reverseSort)
        assert(#q.itemClassFilters==2)
        local first,second = unpack(q.itemClassFilters)
        assert(first.classID==4 and first.subClassID==0 and first.inventoryType==1)
        assert(second.classID==4 and second.subClassID==1 and second.inventoryType==nil)
        table.sort(q.filters)
        assert(table.concat(q.filters,',')=='1,2,6,11,99')
        assert(A.playerBrowse('', {class=0}))
        q = query()
        assert(#q.itemClassFilters==1 and q.itemClassFilters[1].classID==0)
        assert(q.itemClassFilters[1].subClassID==nil and #q.filters==0)
        ''')

    def test_name_only_and_background_scans_never_inherit_player_filters(self):
        run(BROWSE + '''
        assert(A.playerBrowse('x',{class=1, usable=true, minLevel=20}))
        Enum.AuctionHouseFilter=nil
        local function plain(text)
          local q=query()
          assert(q.searchString==text and not q.minLevel and not q.maxLevel)
          assert(#q.itemClassFilters==0 and #q.filters==0)
        end
        assert(A.playerBrowse('Linen')); plain('Linen')
        A.browse(); plain('')
        A.nameBrowse('Iron'); plain('Iron')
        ''')

    def test_unsupported_or_rejected_queries_do_not_retry_unfiltered(self):
        run(BROWSE + '''
        local n = 0
        AH.SendBrowseQuery=function() n=n+1; return false end
        assert(A.playerBrowse('',{usable=true})==false and n==1)
        AH.SendBrowseQuery=function() n=n+1; error('refused') end
        assert(A.playerBrowse('A')==false and n==2)
        Enum.AuctionHouseFilter.RareQuality=nil
        for _, spec in ipairs({{rarities={[3]=true}}, {rarities={}}, {sub={}}, {sub={{4,0}}},
          {minLevel=5,maxLevel=3}, {class=-1}}) do
          assert(A.playerBrowse('',spec)==false and n==2)
        end
        Enum.AuctionHouseFilter=nil
        assert(A.playerBrowse('',{uncollected=true})==false and n==2)
        AH.SendBrowseQuery=nil
        assert(A.playerBrowse('1')==false)
        ''')

    def test_serial_changes_only_when_a_browse_is_replaced(self):
        run(BROWSE + '''
        AH.SearchForFavorites=function() end
        enableHooks(); A.browseHooked=false; A.hookBrowse(); A.hookBrowse()
        assert(A.browseSerial==0)
        assert(A.playerBrowse('',{class=1})); assert(A.browseSerial==1)
        A.browseMore(); assert(A.browseSerial==1)
        A.searchKeys({1}); assert(A.browseSerial==2)
        AH.SendBrowseQuery({searchString='Other'}); assert(A.browseSerial==3)
        AH.SearchForFavorites(); assert(A.browseSerial==4)
        ''')


class LocalBrowseTests(unittest.TestCase):
    def test_local_class_subclass_and_inventory_types_are_a_union(self):
        run(BROWSE + '''
        C_Item.GetItemInfoInstant=function(id) return id, '', '', 'INVTYPE_HEAD', 1, 4, 0 end
        C_Item.GetItemInventoryTypeByID=function(id) return 1 end
        assert(A.matchesBrowse(10,{class=4}))
        assert(A.matchesBrowse(10,{class=0})==false)
        local spec = {class=2, sub={{classID=4,subClassID=0,inventoryType=3},{classID=4,subClassID=1}}}
        assert(A.matchesBrowse(10,spec)==false)
        spec.sub[2]={classID=4,inventoryType=1}
        assert(A.matchesBrowse(10,spec))
        C_Item.GetItemInventoryTypeByID=nil
        assert(A.matchesBrowse(10,spec)==nil)
        spec.sub[2]={classID=4,subClassID=0}
        assert(A.matchesBrowse(10,spec))
        ''')

    def test_required_level_is_inclusive_and_not_the_item_level(self):
        run(BROWSE + '''
        addItem(10,'Hat',0,'gear')
        C_Item.GetItemInfo=function() return 'Hat', '', 0, 100, 25, '', '', 1, '', 1, 0, 4, 1 end
        assert(A.matchesBrowse(10,{class=4, minLevel=25, maxLevel=25, rarities={[0]=true}}))
        assert(A.matchesBrowse(10,{minLevel=0,maxLevel=0}))
        assert(A.matchesBrowse(10,{minLevel=26})==false)
        assert(A.matchesBrowse(10,{maxLevel=24})==false)
        assert(A.matchesBrowse(10,{rarities={[1]=true}})==false)
        assert(A.matchesBrowse(10,{rarities={}})==false)
        ''')

    def test_missing_data_is_queued_and_hidden_values_are_never_matches(self):
        run(BROWSE + '''
        addItem(10,'Hat',0,'gear')
        items[10].cached=false
        assert(A.matchesBrowse(10,{minLevel=10})==nil)
        assert(A.matchesBrowse(10,{rarities={[2]=true}})==nil)
        A.pump(1); assert(#requestedItems==1 and requestedItems[1]==10)
        items[10].cached=true
        assert(A.matchesBrowse(10,{minLevel=10}))
        issecretvalue=function(x) return x==20 end
        assert(A.matchesBrowse(10,{minLevel=10})==nil)
        C_Item.GetItemInfoInstant=function() error('unavailable') end
        assert(A.matchesBrowse(10,{class=1})==nil)
        ''')

    def test_live_rows_cannot_cross_a_known_class_subclass_or_slot(self):
        run(BROWSE + '''
        addItem(10,'Hat',0,'gear')
        local spec={class=4, sub={{classID=4,subClassID=1,inventoryType=1}}}
        C_Item.GetItemInfo=function() return 'Hat', '', 2, 20, 20, '', '', 1, '', 1, 0, 7 end
        assert(A.matchesBrowse(10,spec,true)==false)
        C_Item.GetItemInfoInstant=function(id) return id, '', '', '', 1, 4, 2 end
        assert(A.matchesBrowse(10,spec,true)==false)
        C_Item.GetItemInfoInstant=function(id) return id, '', '', '', 1, 4, 1 end
        C_Item.GetItemInventoryTypeByID=function() return 3 end
        assert(A.matchesBrowse(10,spec,true)==false)
        C_Item.GetItemInventoryTypeByID=function() return 1 end
        assert(A.matchesBrowse(10,spec,true))
        assert(A.matchesBrowse(10,{rarities={}},true)==false)
        ''')

    def test_live_rows_pass_native_filters_and_local_unknowns_stay_unknown(self):
        run(BROWSE + '''
        assert(A.matchesBrowse(10,nil) and A.matchesBrowse(10,{}))
        assert(A.matchesBrowse(10,{uncollected=true})==nil)
        C_Item.IsUsableItem=function() return true end
        assert(A.matchesBrowse(10,{usable=true})==nil)
        C_PlayerInfo={CanUseItem=function(id) return id==10 end}
        assert(A.matchesBrowse(10,{usable=true}))
        assert(A.matchesBrowse(11,{usable=true})==false)
        C_PlayerInfo.CanUseItem=function() error('restricted') end
        assert(A.matchesBrowse(10,{usable=true})==nil)
        assert(A.matchesBrowse(10,{class=1,minLevel=32,usable=true,uncollected=true},true))
        ''')
