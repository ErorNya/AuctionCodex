"""An error inside the addon's own code is reported once, never swallowed."""

import unittest

from test_addon import SETUP, run

BROKEN = SETUP + '''local F=ForeverFlip
local function broken() error('broken on purpose') end
local function reportedAs(name)
    for _, e in ipairs(F.db.errors or {}) do
        if e.message:find(name, 1, true) then return true end
    end
    return false
end
'''


class ErrorReportTests(unittest.TestCase):
    def test_a_failed_bids_query_is_reported_and_waits_for_the_next_refresh(self):
        run(BROKEN + '''F.UI.section='mybids'
        F.AH.queryBids=broken
        F.Bids.liveDue=nil
        F.Bids.step()
        assert(reportedAs('AH.queryBids'))
        assert(F.Bids.liveDue==F.Engine.clock()+F.Bids.LIVE_EVERY)''')

    def test_a_failed_next_page_is_reported_for_both_name_searches(self):
        for importing in ('true', 'false'):
            with self.subTest(importing=importing):
                run(BROKEN + '''F.AH.browseMore=broken
                F.AH.browseNames=function() return {} end
                F.AH.browseFull=function() return false end
                local p={text='linen',sent=true,pages=1,importChoices=''' + importing + '''}
                F.Shopping.lookup=p
                assert(F.Shopping.onBrowse())
                assert(reportedAs('AH.browseMore'))
                assert(p.pages==2 and not p.answered)''')

    def test_a_failing_mail_booking_is_reported(self):
        run(BROKEN + '''enableHooks();F.Mail.hooked=nil;F.Mail.hook()
        F.Mail.record=broken
        inbox[1]={subject='Auction successful: Linen Cloth', money=100}
        TakeInboxMoney(1)
        assert(reportedAs('Mail.record'))''')

    def test_a_failing_save_check_at_logout_is_reported(self):
        run(BROKEN + '''F.Data.fitSave=broken
        fire('PLAYER_LOGOUT')
        assert(reportedAs('Data.fitSave'))''')

    def test_failing_buy_tab_marks_are_reported(self):
        run(BROKEN + '''AuctionHouseFrame:Show(); fire('AUCTION_HOUSE_SHOW')
        F.UI.highlightBrowse=broken
        run(1)
        assert(reportedAs('UI.highlightBrowse'))''')

    def test_a_failing_quote_cancel_is_reported_and_the_purchase_still_ends(self):
        run(BROKEN + '''F.AH.cancelQuote=broken
        F.Trade.op={state='quoted', id=2589, qty=1, at=0}
        F.Trade.cancel()
        assert(F.Trade.op == nil, 'the purchase ends even when the game refuses the cancel')
        assert(reportedAs('AH.cancelQuote'))''')

    def test_a_failing_theme_is_reported_and_the_tooltip_still_shows(self):
        run(BROKEN + '''F.UI.theme.tooltip=broken
        F.UI.tipShow(GameTooltip)
        assert(GameTooltip:IsShown())
        assert(reportedAs('theme.tooltip'))''')

    def test_a_failing_skin_is_reported_and_the_frame_kept(self):
        run(BROKEN + '''F.UI.theme.skin=broken
        local frame = CreateFrame('Button')
        assert(F.UI.skin('button', frame) == frame)
        assert(reportedAs('theme.skin'))''')


if __name__ == "__main__":
    unittest.main()
