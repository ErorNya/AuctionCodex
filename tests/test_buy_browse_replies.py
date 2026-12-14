"""Buy receives broad or out-of-order pages without a server-side request ID."""

import unittest

from test_addon import run
from test_buy_navigation import BUY


CLOTH = BUY + """
local AH=C_AuctionHouse
local slots={[71]=1,[72]=1,[73]=5,[74]=20}
local levels={[71]=10,[72]=10,[73]=20,[74]=30}
for i,name in ipairs({'Cloth helm','Cloth hat','Cloth vest','Cloth robe'}) do
    addItem(70+i,name,2,'gear')
end
C_Item.GetItemInfoInstant=function(id) return id,'Armor','Cloth','',1,4,1 end
C_Item.GetItemInventoryTypeByID=function(id) return slots[id] end
C_Item.GetItemInfo=function(id)
    if not items[id] then return end
    return items[id].name,link(id),2,30,levels[id],'Armor','Cloth',1,'',134400,2,4,1
end
AH.GetItemKeySampleLink=function(k) return link(k.itemID) end
local full=true
AH.HasFullBrowseResults=function() return full end
local function row(id,level,price)
    return {itemKey={itemID=id,itemLevel=level or 30,itemSuffix=0,battlePetSpeciesID=0},
            minPrice=price or 10,totalQuantity=1}
end
local function reply(...)
    browseShown={...}
    fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
    UI.refreshHousePage()
end
local function range(low,high)
    button('Filter'):Click()
    local apply=button('Apply')
    local a,b=editBoxes(apply.parent)
    a:SetText(tostring(low)); b:SetText(tostring(high)); apply:Click()
    assert(query().minLevel==low and query().maxLevel==high)
end
label('Armor').parent:Click()
label('Cloth').parent:Click()
label('Chest').parent:Click()
"""


RARITY = BUY + """
local AH=C_AuctionHouse
local grades={[71]=1,[72]=3}
local original=AH.GetItemKeyInfo
AH.GetItemKeyInfo=function(key,restricted)
    local info=original(key)
    if info then info.quality=restricted and 3 or grades[key.itemID] end
    return info
end
AH.HasFullBrowseResults=function() return true end
addItem(71,'Common ore',2,'commodity')
addItem(72,'Rare ore',2,'commodity')
local function ore(id)
    return {itemKey={itemID=id,itemLevel=0,itemSuffix=0,battlePetSpeciesID=0},minPrice=15,totalQuantity=2}
end
local function reply(...)
    browseShown={...}
    fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
    UI.refreshHousePage()
end
local function only(grade)
    button('Filter'):Click()
    for _,name in ipairs({'Poor','Common','Uncommon','Rare','Epic','Legendary'}) do
        if label(name).parent:GetChecked()~=(name==grade) then toggle(name) end
    end
    button('Apply'):Click()
    assert(#query().filters==1 and query().filters[1]==Enum.AuctionHouseFilter[grade..'Quality'])
end
"""


class BrowseReplies(unittest.TestCase):
    def test_late_commodity_rarity_reply_does_not_consume_the_new_request(self):
        run(RARITY + """
        only('Common')
        only('Rare')
        reply(ore(71))
        assert(not visible('Common ore'))
        reply(ore(72))
        assert(visible('Rare ore') and not visible('Common ore'))
        """)

    def test_live_rarity_uses_unrestricted_info_for_the_original_key(self):
        run(RARITY + """
        only('Rare')
        local common,rare=ore(71),ore(72)
        local check=AH.GetItemKeyInfo
        AH.GetItemKeyInfo=function(key,restricted)
            local info=check(key,restricted)
            if key~=common.itemKey and key~=rare.itemKey then info.quality=3 end
            return info
        end
        reply(common,rare)
        assert(visible('Rare ore') and not visible('Common ore'))
        """)

    def test_rarity_requires_positive_commodity_identity_and_readable_quality(self):
        run(RARITY + """
        local key=ore(71).itemKey
        local spec={rarities={[3]=true}}
        local function keep() return A.matchesBrowse(71,spec,true,key) end
        local info={itemID=71,isCommodity=true,quality=0}
        AH.GetItemKeyInfo=function() return info end
        assert(not keep())
        for field,value in pairs({itemID=72,isCommodity=false,isEquipment=true,isPet=true,battlePetSpeciesID=100}) do
            local old=info[field]
            info[field]=value
            assert(keep(),field)
            info[field]=nil
            if field=='itemID' or field=='isCommodity' then assert(keep(),field) end
            info[field]=old
        end
        key.battlePetSpeciesID=100
        assert(keep())
        key.battlePetSpeciesID=0
        for _,value in ipairs({-1,6,2.5,0/0,math.huge,'1'}) do
            info.quality=value
            assert(keep())
        end
        info.quality=nil
        assert(keep())
        info.quality=1
        issecretvalue=function(x) return x==1 end
        assert(keep())
        issecretvalue=nil
        assert(not keep())
        assert(A.matchesBrowse(71,spec,true), 'merged results have no specific key')
        assert(A.matchesBrowse(72,spec,true,key), 'key belongs to a different item')
        """)

    def test_unknown_api_or_gear_does_not_claim_a_displaced_rarity_reply(self):
        run(RARITY + """
        local key=ore(71).itemKey
        local rows={{id=71,itemKey=key}}
        local before=A.browseSpec({rarities={[1]=true}})
        local now={rarities={[3]=true}}
        assert(A.displacedBrowse(rows,before,now))
        local function unknown()
            assert(A.matchesBrowse(71,now,true,key))
            assert(not A.displacedBrowse(rows,before,now))
        end
        items[71].commodity=false
        items[71].equipment=true
        unknown()
        AH.GetItemKeyInfo=function() return nil end
        unknown()
        AH.GetItemKeyInfo=function() error('unavailable') end
        unknown()
        AH.GetItemKeyInfo=nil
        unknown()
        """)

    def test_partial_or_mixed_page_does_not_displace_a_rarity_query(self):
        run(RARITY + """
        local rows=A.browseRows({ore(71),ore(72)})
        local before=A.browseSpec({rarities={[1]=true}})
        local now={rarities={[3]=true}}
        assert(not A.displacedBrowse(rows,before,now))
        rows[2]=nil
        assert(not A.displacedBrowse(rows,{rarities={[4]=true}},now))
        AH.HasFullBrowseResults=function() return false end
        assert(not A.displacedBrowse(rows,before,now))
        assert(not A.matchesBrowse(71,now,true,rows[1].itemKey))
        """)

    def test_broad_page_checks_required_level_and_both_chest_slots(self):
        run(CLOTH + """
        range(20,20)
        reply(row(71),row(73),row(74))
        assert(visible('Cloth vest') and not visible('Cloth robe') and not visible('Cloth helm'))
        range(20,30)
        reply(row(71),row(73),row(74))
        assert(visible('Cloth vest') and visible('Cloth robe') and not visible('Cloth helm'))
        """)

    def test_late_level_reply_does_not_consume_the_new_request(self):
        run(CLOTH + """
        range(20,20)
        range(30,30)
        reply(row(73))
        assert(not visible('Cloth vest'))
        reply(row(74))
        assert(visible('Cloth robe') and not visible('Cloth vest'))
        """)

    def test_late_slot_reply_does_not_consume_the_new_request(self):
        run(CLOTH + """
        label('Head').parent:Click()
        assert(query().itemClassFilters[1].inventoryType==1)
        reply(row(73),row(74))
        reply(row(71),row(72))
        assert(visible('Cloth helm') and visible('Cloth hat') and not visible('Cloth robe'))
        """)

    def test_incomplete_page_of_other_slots_can_still_append_matching_rows(self):
        run(CLOTH + """
        label('Head').parent:Click()
        full=false
        reply(row(73),row(74))
        full=true
        fire('AUCTION_HOUSE_BROWSE_RESULTS_ADDED',{row(71)})
        assert(visible('Cloth helm') and not visible('Cloth robe'))
        """)

    def test_exact_key_level_filters_prices_before_coalescing_versions(self):
        run(CLOTH + """
        AH.GetItemKeyRequiredLevel=function(key) return key.itemLevel==42 and 30 or 20 end
        range(30,30)
        reply(row(73,30,10),row(73,42,90))
        local e=label('Cloth vest').parent.entry
        assert(e.price==90 and e.count==1)
        """)

    def test_unavailable_key_level_and_unknown_slot_preserve_server_results(self):
        run(CLOTH + """
        range(20,20)
        range(30,30)
        C_Item.GetItemInventoryTypeByID=nil
        for _,value in ipairs({0,19,'error'}) do
            issecretvalue=function(x) return value==19 and x==19 end
            AH.GetItemKeyRequiredLevel=function(k)
                if value=='error' then error('unavailable') end
                return value
            end
            search:Click()
            reply(row(73,42))
            assert(visible('Cloth vest'))
        end
        """)

    def test_base_data_cannot_disqualify_an_unresolved_version(self):
        run(CLOTH + """
        range(20,20)
        range(30,30)
        AH.GetItemKeySampleLink=nil
        reply(row(73,30))
        assert(visible('Cloth vest · View variants'))
        """)

    def test_level_from_an_identified_sample_takes_precedence_over_the_base_item(self):
        run(CLOTH + """
        local sample=link(73,'Cloth vest of Healing')
        AH.GetItemKeySampleLink=function(k) return sample end
        local baseInfo=C_Item.GetItemInfo
        C_Item.GetItemInfo=function(id)
            if id==sample then return 'Cloth vest of Healing',sample,2,42,30 end
            return baseInfo(id)
        end
        range(30,30)
        reply(row(73,42))
        assert(visible('Cloth vest of Healing'))
        range(20,20)
        reply(row(73,42))
        assert(not visible('Cloth vest of Healing'))
        """)
