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
    def test_scale_change_repaints_open_cards_without_reloading_merchant_data(self):
        run(BASE + '''
        local UI=F.UI
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local win, view=UI.merchantWin, UI.merchantView
        win.page('codex')
        local native=UI.theme.nativePixels
        local sharp=false
        UI.theme.nativePixels=function(frame)
            if frame==view then return sharp end
            return native(frame)
        end
        local function unexpected() error('merchant data reloaded on scale change') end
        F.Compat.merchantCount, F.Compat.buybackCount=unexpected, unexpected
        F.Trade.vendorSellList, F.Merchant.offers=unexpected, unexpected
        local card=view.sellList
        for _,value in ipairs({false,true,false}) do
            sharp=value
            win.frame.codexScaleChanged()
            assert(view.sharpCards==sharp and card.filteredSurface==sharp)
            assert(card.plainFill:IsShown()~=sharp)
            assert(card.material[1]:IsShown()==sharp)
            assert(win.view=='codex' and win.frame:IsShown())
        end
        ''')

    def test_merchant_pages_use_the_available_rows_and_keep_real_indices(self):
        run(BASE + r'''
        local UI=F.UI
        local n, back=14, 11
        local item={name='Fine Thread', price=10, available=-1, stack=1, usable=true}
        F.Compat.merchantCount=function() return n end
        F.Compat.merchantGoods=function() return item end
        F.Compat.buybackCount=function() return back end
        F.Compat.buybackGoods=function() return item end
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local win=UI.merchantWin
        assert(not win.goods[1].wideStock and win.goods[10].goods==10)
        assert(not win.buyback[10].wideStock and win.buyback[11].wideStock)
        win.next:Click()
        local rows=win.goods
        assert(rows[1].wideStock and rows[4].wideStock and not rows[5]:IsShown())
        assert(rows[1].name:GetSize()==279 and rows[1].price:GetSize()==212)
        assert(rows[1].goods==11 and rows[4].goods==14)
        assert(rows[4].stockTop+rows[4].stockStep >= 422)
        win.prev:Click()
        assert(rows[1].name:GetSize()==211 and rows[1].price:GetSize()==211)
        assert(not rows[1].wideStock and not rows[4].wideStock and rows[10].goods==10)
        for i=1,12 do
            n,back=math.min(i,10),i
            UI.merchant(true)
            for _,lst in ipairs({rows, win.buyback}) do
                local goods=lst==rows
                local count=goods and n or back
                local endY=lst[count].stockTop+lst[count].stockStep
                assert(endY <= (goods and 428 or 466) and lst[count].stockStep <= 152)
                if count>=3 then assert(endY >= (goods and 420 or 458)) end
                for j,r in ipairs(lst) do
                    assert(r:IsShown()==(j<=count))
                    if j<=count then assert((goods and r.goods or r.buyback)==j) end
                end
            end
        end
        ''')

    def test_long_names_and_currency_use_separate_rows_and_collapse_after_restock(self):
        run(BASE + '''
        local UI = F.UI
        local name = "Shredder Operating Manual - Page 16"
        local item = { name=name, price=2467890, extended=true, available=12, stack=1, usable=true }
        measureText, CHAR_WIDTH = true, 8
        F.Compat.merchantCount = function() return 10 end
        F.Compat.merchantGoods = function() return item end
        F.Compat.buybackCount = function() return 12 end
        F.Compat.buybackGoods = function() return item end
        MerchantFrame:Show()
        fire("MERCHANT_SHOW")
        local win = UI.merchantWin
        local row, back = win.goods[1], win.buyback[12]
        for _,r in ipairs({row,back}) do
            assert(r:IsShown() and r.nameMore:IsShown())
            assert(r.name:GetText() .. " " .. r.nameMore:GetText() == name)
            assert(r.name:GetStringWidth() <= 211 and r.nameMore:GetStringWidth() <= 211)
        end
        assert(row.price:GetText():find("12 left") and row.priceMore:GetText():find("special currency"))
        assert(row.priceMore:IsShown() and not back.priceMore:IsShown())
        local tall = row.stockStep
        item.name, item.extended, item.available = "Thread", false, 0
        UI.merchant(true)
        local short = row.stockStep
        assert(short < tall and not row.nameMore:IsShown() and not row.priceMore:IsShown())
        assert(row.name:GetText() == "Thread" and row.price:GetText():find("0 left"))
        assert(not row:IsEnabled())
        ''')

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
