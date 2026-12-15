"""Buttons fit their labels: a translation longer than the width widens the button instead of
running past its frame (the Ukrainian "Sell gear I can't use" ran off the merchant window)."""

import unittest

from test_addon import run, runtime

BASE = "local F=AuctionCodex;local UI=F.UI\n"
MERCHANT = "addItem(2589,'Linen Cloth',100000,'commodity')\nputBag(0,1,2589,20)\nMerchantFrame:Show()\nUI.merchant(true)\n"


class FitButtonTests(unittest.TestCase):
    def test_strategy_footer_fits_translated_actions(self):
        for language in ("en", "uk"):
            with self.subTest(language=language):
                runtime(open_ah=False).execute(BASE + """
                F.db.settings.language = "%s"
                F.Locale.apply(F.db.settings.language)
                fire("AUCTION_HOUSE_SHOW")
                UI.show("bids")
                for _, b in ipairs({UI.bidButton, UI.craftShop, UI.levelShop, UI.transferState.take}) do
                    assert(b.labelHeight == UI.PAGE_ROW and b.width >= 156)
                    assert(b.width >= UI.labelWidth(b) + 20, b:GetText())
                end
                for _, b in ipairs({UI.bidIgnore, UI.bidCheck}) do
                    assert(b.height == UI.PAGE_ROW and b.width == math.max(88, UI.labelWidth(b) + 20), b:GetText())
                end
                if F.db.settings.language == "uk" then
                    assert(UI.bidCheck:GetText() == "Перевірити ціну" and UI.bidCheck.width > 88)
                    for _, b in ipairs({UI.checkButton, UI.ignoreSeller}) do
                        assert(b.width >= UI.labelWidth(b) + 20, b:GetText())
                    end
                end
                """ % language)

    def test_a_button_grows_for_a_label_longer_than_its_width(self):
        run(BASE + """local b=UI.fitButton(CreateFrame('Button',nil,UIParent),100)
        b:SetText('short')
        b.fitWidth()
        local short=b.width
        b:SetText('Продати непридатне спорядження')
        b.fitWidth()
        assert(b.width>short,'a longer label widens the button')
        assert(b.width>=100,'never narrower than the width asked for')""")

    def test_the_gear_button_fits_its_ukrainian_label(self):
        run(BASE + """F.db.settings.language='uk'
        """ + MERCHANT + """
        local b=UI.merchantView.sellGear
        assert(b and b:GetText()~='','the gear button exists with its label')
        assert(b.width>=#b:GetText()*7,'the button is at least as wide as its label needs')""")

    def test_the_merchant_button_fits_a_long_total(self):
        run(BASE + """F.db.settings.language='uk'
        """ + MERCHANT + """
        local b=UI.merchantButton
        assert(b,'the merchant button exists')
        b:SetText('Продати торговцю (12): 1 234 56 78')
        b.fitWidth()
        assert(b.width>=#b:GetText()*7,'the count and total are not cut off')""")


    def test_the_merchant_button_is_short_small_and_says_what_it_is(self):
        # "Sell to vendor (14): 2700g 97s" in the normal font ran past the merchant window.
        run(BASE + """F.db.settings.vendorMargin = 0
        addItem(71, 'Murloc Fin', 28, 'commodity'); putBag(0, 1, 71, 4)
        F.Data.market(F.db, F.Engine.scope()).history['c:71'] = { scan = { at = now, market = 20 } }
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local b=UI.merchantButton
        assert(b:GetText():find('^Sell %(1%): '),b:GetText())
        assert(b.height==22,'a little lower than the header buttons: '..tostring(b.height))
        b:GetScript('OnEnter')(b)
        assert(GameTooltip:IsShown(),'the hover says it is Auction Codex')
        b:GetScript('OnLeave')(b)""")


if __name__ == '__main__':
    unittest.main()
