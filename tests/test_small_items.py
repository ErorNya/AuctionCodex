"""The tooltip's stack value and last sale, the moment before Confirm takes a click, no auction
profit for a product nobody buys, and the one line after the mailbox."""
import unittest

from test_addon import SETUP, run


class SmallItemTests(unittest.TestCase):
    def test_confirm_waits_a_moment(self):
        run(SETUP + """local T = AuctionCodex.Trade
        local now = 100
        GetTime = function() return now end
        T.op = { state = 'quoted', quotedAt = now }
        assert(T.confirmTooSoon())
        now = now + 1
        assert(not T.confirmTooSoon())
        T.op = nil
        assert(not T.confirmTooSoon())""")

    def test_one_line_after_the_mailbox(self):
        run(SETUP + """local F, A = AuctionCodex, AuctionCodex.Advisor
        local char = F.Engine.char()
        F.Data.log(char, { at = F.Engine.clock(), kind = 'sell', key = 'c:1', qty = 9, amount = 100 })
        A.mailOpened()
        assert(A.mailClosed() == nil, 'nothing new')
        A.mailOpened()
        F.Data.log(char, { at = F.Engine.clock(), kind = 'sell', key = 'c:1', qty = 3, amount = 5000 })
        F.Data.log(char, { at = F.Engine.clock(), kind = 'expired', key = 'c:1', qty = 1, amount = 0 })
        local line = A.mailClosed()
        assert(line and line:find('3', 1, true) and not line:find('12', 1, true), tostring(line))
        assert(A.mailClosed() == nil)""")


if __name__ == "__main__":
    unittest.main()
