"""One item, one set of figures: the quick scan, a row's tooltip, and the price money is counted at."""

import unittest

from test_addon import run

BASE = '''local F=AuctionCodex;local D,UI=F.Deals,F.UI
F.db.settings.vendorMargin=0
addItem(80,'Giant Club',20000,'gear')
D.scope=F.Engine.scope()
local history=F.Data.market(F.db,D.scope).history
local bear='g:80:giant club of the bear'
local function sold(price,units)
    return {scan={at=now,market=price},sales={at=now,pairs=6,hours=24,watched=24,b={1,units,price}}}
end
'''


class OneSetOfFiguresTests(unittest.TestCase):
    def test_an_unknown_ending_is_listed_only_for_the_merchant(self):
        run(BASE + '''history[bear]=sold(1000000,5)
        assert(D.addFound({bear},5000,now,true)==bear)
        local d=D.get(bear)
        assert(d.mode=='vendor' and not d.alt and d.anyEnding,d.mode)''')

    def test_a_rows_tooltip_keeps_the_rows_version(self):
        run(BASE + '''history[bear]=sold(1000000,5)
        history[bear].scan.market=1230000
        local base='|cff1eff00|Hitem:80::::|h[Giant Club]|h|r'
        local owner
        function GameTooltip:SetOwner(o) owner=o end
        function GameTooltip:GetOwner() return owner end
        function GameTooltip:SetItemByID() self.itemLink=base;for _,fn in ipairs(tooltipCalls) do fn(self) end end
        F.Data.market(F.db,D.scope).scannedAt=now
        tooltipLines={}
        UI.showTooltip({},bear,nil)
        local text=table.concat(tooltipLines,' ## ')
        assert(text:find(F.Util.money(1230000),1,true),'the row version: '..text)
        assert(not text:find('other versions',1,true),text)''')

    def test_money_in_is_never_above_what_buyers_paid(self):
        run(BASE + '''history['c:10']={scan={at=now,market=1000},sales={at=now,pairs=6,hours=24,watched=24,b={}}}
        local cap=F.Market.saleCap
        F.Market.saleCap=function() return 300 end
        assert(D.sellPriceOf('c:10')==300)
        F.Market.saleCap=function() return nil end
        assert(D.sellPriceOf('c:10')==1000)
        F.Market.saleCap=cap''')


if __name__ == '__main__':
    unittest.main()
