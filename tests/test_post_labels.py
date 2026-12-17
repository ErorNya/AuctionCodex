"""The Sell page says what its next click does, and shows names of items still loading."""

import unittest

from test_hidden_items import HIDE
from test_addon import run
from test_sorting import SORT


NEXT = SORT + """local T,c=F.Trade,F.Engine.char()
F.db.settings.duration=0
putBag(0,1,10,20)
F.Data.addPosition(c,'c:10','Linen Cloth',7,70,'flip',150,now)
T.prices['c:10']={rows={{unit=150,qty=20}},at=now}
-- Sorted by quantity: personal stock, held, no price, guessed price,
-- then the seven bought cloth and an older, smaller purchase.
for id=11,15 do
    local key='c:'..id
    addItem(id,key,10,'commodity')
    putBag(0,id,id,id==15 and 2 or 50-id)
    if id~=11 then F.Data.addPosition(c,key,key,2,100,'flip',100,now-30) end
    if id~=13 then T.prices[key]={at=now,rows=id==14 and {} or {{unit=500,qty=20}}} end
end
T.held['c:12']=true
UI.show('sell');header(UI.sellTable,'Qty'):Click()
assert(not UI.sellSelected and UI.sellTable.sorted[1].key=='c:11')
local auto=UI.durations[4]
"""


class PostLabelTests(unittest.TestCase):
    def test_auto_and_price_preview_the_bought_quantity_in_shown_order(self):
        run(NEXT + """
        T.expectedHours=function(k,q,p)
            return k=='c:10' and q==7 and p==149 and 176.7 or .1,'own posts'
        end
        T.undercutsPerHour=function() return 3.1 end
        T.depositFor=function(_,q,d) return ({7,26,79})[d] end
        UI.refreshSell()
        assert(UI.sellQtyGhost:GetText()=='7' and auto:GetText()=='Auto')
        for i,v in ipairs({'0','01','49'}) do assert(UI.sellCoins[i].ghost:GetText()==v) end
        tooltipLines={}
        auto:GetScript('OnEnter')(auto)
        assert(table.concat(tooltipLines):find('176.7 h',1,true))
        assert(table.concat(tooltipLines):find('Auto will post for 2 hours.',1,true))
        assert(#calls==0 and not F.Deals.search and #F.Deals.requests==0)
        assert(T.held['c:12'] and not T.held['c:13'] and not T.held['c:14'])
        UI.postNext:Click()
        local post=lastCall('PostCommodity')
        assert(post[2].slot==1 and post[3]==1 and post[4]==7 and post[5]==149)""")

    def test_preview_obeys_client_limit_without_consuming_the_decoy_warning(self):
        run(NEXT + """
        T.prices['c:10'].rows={{unit=150,qty=1},{unit=5000,qty=9}}
        C_AuctionHouse.GetAvailablePostCount=function() return 4 end
        UI.refreshSell()
        assert(UI.sellQtyGhost:GetText()=='4' and next(T.warned)==nil)
        UI.postNext:Click()
        assert(T.warned['c:10'] and not lastCall('PostCommodity'))
        UI.postNext:Click()
        assert(lastCall('PostCommodity')[4]==4)""")

    def test_no_ready_purchase_clears_the_previous_preview(self):
        run(NEXT + """
        T.held['c:10'],T.held['c:15']=true,true
        UI.refreshSell()
        assert(auto:GetText()=='Auto' and UI.sellQtyGhost:GetText()=='')
        for _,box in ipairs(UI.sellCoins) do assert(box.ghost:GetText()=='0') end
        assert(not T.held['c:14'] and #calls==0 and #F.Deals.requests==0)""")

    def test_hidden_page_tracks_sale_and_duration_choices_and_clears_old_estimate(self):
        run(HIDE + """
        F.db.settings.duration=0
        F.db.settings.saleMode='quick'
        UI.refreshSell()
        UI.durations[4]:SetText('Auto · 24')
        hiddenTab:Click()
        assert(UI.durations[4]:GetText()=='Auto')
        UI.saleModes[2]:Click()
        UI.durations[2]:Click()
        assert(UI.saleModes[2].codexSlice.name=='cell-on' and UI.saleModes[1].codexSlice.name=='cell')
        assert(UI.durations[2].codexSlice.name=='cell-on' and UI.durations[4].codexSlice.name=='cell')
        saleTab:Click()
        assert(F.db.settings.duration==2 and UI.saleMode()=='patient')
        assert(not lastCall('PostCommodity') and not lastCall('PostItem'))""")

    def test_post_labels_follow_money_style_without_changing_the_price(self):
        run(HIDE + """
        local price = UI.sellPrice
        price:SetText('3g 4s 5c')
        assert(UI.sellCoins[1].unitLabel:IsShown()) -- no inline coin support in this mock
        F.Util.coins=true
        for _,style in ipairs({'letters','short','coins'}) do
            F.db.settings.moneyStyle=style
            UI.theme.applyPreferences()
            for i,box in ipairs(UI.sellCoins) do
                assert(box.unitLabel:GetText()==('gsc'):sub(i,i))
                assert(box.unitLabel:IsShown()==(style~='coins'))
                assert(box.unitCoin:IsShown()==(style=='coins'))
            end
            assert(price:GetText()=='3g 4s 5c')
        end""")

    def test_without_prices_the_posting_buttons_say_they_check_them(self):
        # The game takes a post only from a click: the first click reads the prices and the next
        # one posts. "Post AH-worthy" on both clicks looked like a button that needs two presses.
        run(HIDE + """T.prices={}
        UI.refresh()
        assert(UI.postAll:GetText():find('^Check prices'),UI.postAll:GetText())
        T.prices['c:10']={at=F.Engine.clock(),rows={{unit=150,qty=100}}}
        UI.refresh()
        assert(UI.postAll:GetText():find('^Post all'),UI.postAll:GetText())""")

    def test_an_item_link_without_a_name_shows_the_items_name(self):
        # While a scan runs the client drops items from its cache, and Retail's bag link reads
        # "[]": put as it was, the row showed "|...".
        run(HIDE + """bags[0][2].hyperlink='|cnIQ1:|Hitem:10::::::::::::|h[]|h|r'
        UI.refresh()
        local r=row('c:10')
        assert(r,'the row is there')
        local text=r.name:GetText()
        assert(not text:find('%[%]'),'no empty link: '..text)""")


    def test_retail_durations_are_twelve_twenty_four_and_forty_eight_hours(self):
        # Retail lists for 12, 24 and 48 hours: the buttons said 2/8/24 and Auto weighed the
        # deposits over WoW Forever's hours.
        run(HIDE + """assert(UI.durations[1]:GetText()=='2 h' and UI.durations[3]:GetText()=='24 h')
        GetBuildInfo=function() return '12.0.1','1','Nov 1 2026',120001 end
        F.Trade.readDurations()
        UI.refresh()
        local H=F.Trade.DURATION_HOURS
        assert(H[1]==12 and H[2]==24 and H[3]==48,table.concat(H,','))
        assert(UI.durations[1]:GetText()=='12 h',UI.durations[1]:GetText())
        assert(UI.durations[3]:GetText()=='48 h',UI.durations[3]:GetText())
        assert(UI.durations[4]:GetText():find('^Auto'),UI.durations[4]:GetText())""")


if __name__ == '__main__':
    unittest.main()
