"""An error inside the addon's own code is reported once, never swallowed."""

import unittest

from test_addon import SETUP, run

BROKEN = SETUP + '''local F=AuctionCodex
local function broken() error('broken on purpose') end
local function reportedAs(name)
    for _, e in ipairs(F.db.errors or {}) do
        if e.message:find(name, 1, true) then return true end
    end
    return false
end
'''


class ErrorReportTests(unittest.TestCase):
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


if __name__ == "__main__":
    unittest.main()
