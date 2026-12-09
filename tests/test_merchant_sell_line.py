"""An item the item data prices but whose game tooltip has no sell price is bought by no merchant
(seen in game: Blinding Powder 125 and no line, Linen Cloth 13 in both)."""

import unittest

from test_addon import run

BASE = '''local F=AuctionCodex;local T,AH=F.Trade,F.AH
F.db.settings.vendorMargin=0
addItem(2930,'Instant Poison',28,'commodity')
addItem(2589,'Linen Cloth',13,'commodity')
asked=0
local lines={[2589]={{leftText='Linen Cloth'},{type=11,price=13}},[2930]={{leftText='Instant Poison'}}}
C_TooltipInfo={GetItemByID=function(id) asked=asked+1;return {lines=lines[id] or {}} end}
'''


class SellLineTests(unittest.TestCase):
    def test_no_price_in_the_tooltip_means_no_vendor_sale(self):
        run(BASE + '''assert(AH.vendorPrice(2589)==13)
        local price,how=AH.vendorPrice(2930,true)
        assert(price==nil and how=='seen',tostring(price))
        assert(AH.refusedByMerchant({itemID=2930}) and not AH.refusedByMerchant({itemID=2589}))
        putBag(0,1,2930,5);MerchantFrame:Show()
        T.vendorSellList()
        assert(T.vendorRefusedCount==1,'the merchant tab says why')''')

    def test_not_believed_before_the_client_has_shown_a_price_line(self):
        run(BASE + '''assert(AH.vendorPrice(2930)==28,'maybe this client never shows one')
        AH.vendorPrice(2589)
        assert(AH.vendorPrice(2930)==nil)''')

    def test_a_price_a_merchant_paid_wins(self):
        run(BASE + '''AH.vendorPrice(2589)
        F.db.vendorSeen=F.db.vendorSeen or {}
        F.db.vendorSeen[2930]={p=28,t=now,c=28}
        assert(AH.vendorPrice(2930)==28)''')

    def test_the_tooltip_is_not_asked_over_and_over(self):
        run(BASE + '''for _=1,20 do AH.vendorPrice(2589);AH.vendorPrice(2930) end
        assert(asked<=2,asked)''')

    def test_a_client_without_tooltip_data_changes_nothing(self):
        run(BASE + '''C_TooltipInfo=nil
        assert(AH.vendorPrice(2930)==28)''')


if __name__ == '__main__':
    unittest.main()
