"""An item the item data prices but no merchant buys: learned from the player's own right-click, and
then no vendor sale anywhere (the tooltip advised buying Blinding Powder for a merchant)."""

import unittest

from test_addon import run

BASE = '''local F=AuctionCodex;local T,V,AH=F.Trade,F.Merchant,F.AH
F.db.settings.autoScan=false;F.db.settings.sniper=false;F.db.settings.autoVerify=false
F.db.settings.vendorMargin=0
ERR_VENDOR_NOT_INTERESTED="The merchant doesn't want that item."
enableHooks();V.hooked=nil;V.hook()
addItem(2930,'Instant Poison',28,'commodity')
addItem(2589,'Linen Cloth',13,'commodity')
merchantWontBuy[2930]=true
putBag(0,1,2930,20)
putBag(0,2,2589,5)
local function click(slot) C_Container.UseContainerItem(0,slot) end
local function refuse() fire('UI_ERROR_MESSAGE',50,ERR_VENDOR_NOT_INTERESTED) end
'''


class RefusedByHandTests(unittest.TestCase):
    def test_a_right_click_the_merchant_refuses_is_learned(self):
        run(BASE + '''MerchantFrame:Show()
        assert(AH.vendorPrice(2930)==28,'priced while nothing is known')
        click(1);refuse()
        assert(AH.refusedItems()[2930],'learned')
        local price,how=AH.vendorPrice(2930,true)
        assert(price==nil and how=='seen','no vendor price anywhere: '..tostring(price))
        assert(F.Log.last('trade'):find('do not buy',1,true),F.Log.last('trade'))
        assert(#T.vendorSellList()<=1)
        assert(T.vendorRefusedCount==1,'the merchant tab says why it is left out')''')

    def test_the_sellable_item_clicked_just_before_is_not_blamed(self):
        run(BASE + '''MerchantFrame:Show()
        click(2);click(1);refuse()
        assert(AH.refusedItems()[2930] and not AH.refusedItems()[2589])''')

    def test_another_error_or_no_merchant_teaches_nothing(self):
        run(BASE + '''MerchantFrame:Hide();click(1);refuse() -- no merchant open
        assert(not AH.refusedItems()[2930])
        MerchantFrame:Show()
        click(1);fire('UI_ERROR_MESSAGE',50,'Not enough energy')
        assert(not AH.refusedItems()[2930])''')

    def test_a_later_sale_takes_the_refusal_back(self):
        run(BASE + '''MerchantFrame:Show()
        AH.noteRefused(2589)
        GetNumBuybackItems=function() return 1 end
        GetBuybackItemLink=function() return 'item:2589' end
        GetBuybackItemInfo=function() return 'Linen Cloth',nil,65,5 end
        C_MerchantFrame=nil
        V.learnBuyback()
        assert(not AH.refusedItems()[2589],'a merchant bought it')''')

    def test_blinding_powder_is_known_from_the_start(self):
        run(BASE + '''addItem(5530,'Blinding Powder',125,'commodity')
        assert(AH.vendorPrice(5530,true)==nil)''')


if __name__ == '__main__':
    unittest.main()
