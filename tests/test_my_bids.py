"""Shopping list, My bids: every bid of the player, won or lost, and whether to bid again."""
import unittest

from test_addon import SETUP, run

BIDS = SETUP + '''local F, B, UI = ForeverFlip, ForeverFlip.Bids, ForeverFlip.UI
ERR_AUCTION_OUTBID_S = "You have been outbid on %s."
local c = F.Data.char(F.db, F.Engine.owner())
local worth = B.value('i:30', 30, F.Data.market(F.db, F.Engine.scope()).history)
local max = B.maxBid(worth)
local function live(minBid, bid, bidder, buyout, band)
    myBids = { { auctionID = 77, itemKey = { itemID = 30 }, itemLink = '[Linen Bag]', minBid = minBid,
        bidAmount = bid, buyoutAmount = buyout or 0, timeLeft = band or 1, bidder = bidder } }
    fire('BIDS_UPDATED')
end
local function row()
    for _, r in ipairs(B.mine()) do if r.auctionID == 77 then return r end end
end
c.bids = { [77] = { key = 'i:30', name = 'Linen Bag', qty = 1, amount = 500, at = now - 60 } }
'''


class MyBidsTests(unittest.TestCase):
    def test_the_highest_bid_worth_placing_keeps_the_minimum_profit_and_return(self):
        run(SETUP + '''local B = ForeverFlip.Bids
        local s = ForeverFlip.db.settings
        s.minProfit, s.minROI = 100, 0.2
        assert(B.maxBid(2000) == 1666, tostring(B.maxBid(2000)))
        s.minROI = 0
        assert(B.maxBid(2000) == 1900)''')

    def test_a_leading_bid_is_kept(self):
        run(BIDS + '''live(600, 500, 'Player-1')
        local r = row()
        assert(r.status == 'leading' and r.advice == 'hold', r.status .. ' ' .. tostring(r.advice))''')

    def test_an_outbid_bid_is_answered_while_it_still_pays(self):
        run(BIDS + '''live(700, 650, 'Player-2')
        local r = row()
        assert(r.status == 'outbid' and r.advice == 'rebid' and r.price == 700, tostring(r.advice))
        assert(r.profit == worth - 700)
        assert(B.answer(77, 'rebid'))
        local call = lastCall('PlaceBid')
        assert(call[2] == 77 and call[3] == 700, 'bids the next amount the house takes')
        -- Sent, not taken yet: the amount waits until the Bids list shows it.
        assert(c.bids[77].pending.amount == 700 and c.bids[77].amount == 500 and not c.bids[77].outbid)
        assert(not B.answer(77, 'rebid'), 'no second answer while the first waits')
        live(750, 700, 'Player-1')
        assert(c.bids[77].amount == 700 and not c.bids[77].pending and not c.bids[77].outbid)''')

    def test_a_rebid_the_house_dropped_is_not_read_as_leading(self):
        run(BIDS + '''live(700, 650, nil)
        assert(row().status == 'outbid')
        assert(B.answer(77, 'rebid'))
        -- The server dropped it: the highest bid is still the rival's 650, nobody named.
        live(700, 650, nil)
        assert(c.bids[77].amount == 500 and row().status == 'outbid', tostring(row().status))
        now = now + B.PENDING + 1
        live(700, 650, nil)
        assert(not c.bids[77].pending and row().status == 'outbid')''')

    def test_a_rebid_after_another_items_search_searches_first(self):
        run(BIDS + '''live(700, 650, 'Player-2')
        F.AH.lastItemSearch = { id = 999 }
        local ok, why = B.answer(77, 'rebid')
        assert(not ok and why == 'buy_recheck' and not lastCall('PlaceBid'), tostring(why))''')

    def test_outbid_bids_give_their_spending_back(self):
        run(BIDS + '''F.Engine.spent = 0
        live(700, 650, 'Player-2')
        assert(B.answer(77, 'rebid') and F.Engine.spent == 700)
        live(750, 700, 'Player-1')
        assert(F.Engine.spent == 700, 'taken: still held once')
        live(800, 760, 'Player-2')
        assert(F.Engine.spent == 0, 'outbid: the money came back ' .. F.Engine.spent)
        assert(B.answer(77, 'rebid') and F.Engine.spent == 800, 'the rebid counts only itself')''')

    def test_an_outbid_past_its_worth_is_let_go(self):
        run(BIDS + '''live(max + 1, max, 'Player-2')
        assert(row().advice == 'let_go', tostring(row().advice))''')

    def test_a_buyout_that_pays_ends_a_long_auction_now(self):
        run(BIDS + '''live(700, 650, 'Player-2', 900, 3)
        local r = row()
        assert(r.advice == 'buyout' and r.price == 900, tostring(r.advice))
        assert(B.answer(77, 'buyout') and lastCall('PlaceBid')[3] == 900)''')

    def test_not_enough_money_is_said(self):
        run(BIDS + '''live(700, 650, 'Player-2'); money = 600
        assert(row().advice == 'no_money')
        assert(not B.answer(77, 'rebid'))''')

    def test_outbid_keeps_the_bid_open_and_its_end_makes_it_lost(self):
        run(BIDS + '''live(600, 500, 'Player-1')
        fire('CHAT_MSG_SYSTEM', 'You have been outbid on Linen Bag.')
        assert(c.bids[77] and row().status == 'outbid', 'still running: it can be answered')
        myBids = {}; fire('BIDS_UPDATED')
        assert(not c.bids[77] and c.bidLog[#c.bidLog].outcome == 'lost')
        assert(row().status == 'lost')''')

    def test_a_buyout_of_another_lot_does_not_close_a_running_bid(self):
        run(BIDS + '''ERR_AUCTION_WON_S = "You won an auction for %s"
        live(600, 500, 'Player-1')
        -- Another Linen Bag bought outright in the game's Buy tab: the same line as a won bid.
        fire('CHAT_MSG_SYSTEM', 'You won an auction for Linen Bag')
        assert(c.bids[77] and row().status == 'leading', 'the bid still runs')
        -- Its mail names 900, not the bid's 500: a purchase made elsewhere, at its own price.
        F.Trade.onBuyerInvoice({ kind = 'buyer', item = 'Linen Bag', count = 1, bid = 900 }, '|Hitem:30|h[Linen Bag]|h')
        assert(c.bids[77], 'still running after the mail')
        local e = c.journal[#c.journal]
        assert(e.kind == 'buy' and e.amount == 900 and not e.bid, tostring(e.amount))
        -- The bid's own mail later names its amount: that one is the win.
        F.Trade.onBuyerInvoice({ kind = 'buyer', item = 'Linen Bag', count = 1, bid = 500 }, '|Hitem:30|h[Linen Bag]|h')
        assert(not c.bids[77] and c.journal[#c.journal].bid and c.journal[#c.journal].amount == 500)''')

    def test_a_won_bid_is_listed_as_won_with_its_profit(self):
        run(BIDS + '''c.bids[77].value = 2000
        fire('CHAT_MSG_SYSTEM', 'You won an auction for Linen Bag')
        local r = row()
        assert(r and r.status == 'won' and r.profit == 1500, tostring(r and r.status))''')

    def test_without_a_named_bidder_your_own_highest_bid_leads(self):
        run(BIDS + '''live(600, 500, nil)
        assert(row().status == 'leading', 'the highest bid is the one you placed')
        live(700, 650, nil)
        assert(row().status == 'outbid', 'a higher bid than yours')''')

    def test_a_bid_from_the_game_window_is_tracked(self):
        run(BIDS + '''c.bids = {}
        live(700, 650, 'Player-1')
        assert(c.bids[77] and c.bids[77].key == 'i:30' and c.bids[77].native)''')

    def test_the_page_lists_the_bids_and_answers_the_selected(self):
        run(BIDS + '''live(700, 650, 'Player-2')
        UI.show('mybids'); UI.refresh()
        local r = UI.myBidTable.rows[1]
        assert(r:IsShown() and r.cols[7]:GetText():find('outbid'), r.cols[7]:GetText())
        r.scripts.OnClick(r); UI.refresh()
        assert(UI.myBidAgain:IsEnabled() and UI.myBidText:GetText():find('Worth bidding up to'))
        UI.myBidAgain:Click()
        assert(lastCall('PlaceBid')[3] == 700)''')

    def test_a_limit_of_your_own_stops_bid_again_and_shows_on_the_row(self):
        run(BIDS + '''live(700, 650, 'Player-2')
        UI.show('mybids'); UI.refresh()
        local r = UI.myBidTable.rows[1]
        r.scripts.OnClick(r); UI.refresh()
        UI.myBidCap:SetText('6s'); UI.myBidCap.scripts.OnEnterPressed(UI.myBidCap); UI.refresh()
        assert(c.bids[77].cap == 600 and r.cols[4]:GetText():find('6'), r.cols[4]:GetText())
        local ok, why = F.Bids.answer(77, 'rebid')
        assert(not ok and why == 'over_cap', tostring(why))
        UI.myBidCap:SetText(''); UI.myBidCap.scripts.OnEnterPressed(UI.myBidCap)
        assert(c.bids[77].cap == nil)
        UI.myBidAgain:Click()
        assert(lastCall('PlaceBid')[3] == 700, 'without a limit Bid again bids')''')

    def test_purchase_plan_caps_rebid_by_remaining_budget(self):
        run(BIDS + '''
        c.bids[77].plan = { budget = 650 }
        live(700, 650, 'Player-2')
        local r = row()
        assert(r.waiting == nil and r.maxBid == 650, tostring(r.maxBid))
        local ok, why = B.answer(77, 'rebid')
        assert(not ok and why == 'planned_later', tostring(why))
        assert(not lastCall('PlaceBid'))
        ''')

    def test_editing_a_bid_plan_keeps_accepted_spend_and_daily_count(self):
        run(BIDS + '''
        c.bids[77].plan = {budget=1000,spent=500,perDay=2,day=math.floor(now/86400),today=1}
        live(700,650,'Player-2')
        UI.show('mybids')
        UI.myBidTable.rows[1]:Click()
        UI.myBidBudget:SetText('oops')
        UI.myBidPlanSave:Click()
        assert(c.bids[77].plan.budget==1000)
        UI.myBidBudget:SetText('15s')
        UI.myBidPerDay:SetText('1')
        UI.refresh()
        UI.myBidPlanSave:Click()
        local plan=c.bids[77].plan
        assert(plan.budget==1500 and plan.spent==500 and plan.today==1)
        assert(row().waiting=='today' and not UI.myBidAgain:IsEnabled())
        ''')

    def test_purchase_plan_caps_buyout_and_daily_answers(self):
        run(BIDS + '''
        c.bids[77].plan = { budget = 700, perDay = 1 }
        live(700, 650, 'Player-2', 900, 3)
        local ok, why = B.answer(77, 'buyout')
        assert(not ok and why == 'planned_later', tostring(why))
        assert(not lastCall('PlaceBid'))
        c.bids[77].plan = { budget = 2000, perDay = 1 }
        assert(B.answer(77, 'buyout'))
        live(900, 900, 'Player-1', 900, 3)
        assert(not B.answer(77, 'buyout'), 'the daily answer limit applies after one buyout')
        ''')

    def test_dropped_rebid_does_not_spend_the_plan_or_consume_the_day(self):
        run(BIDS + '''
        c.bids[77].plan = { budget = 700, perDay = 1 }
        live(700, 650, 'Player-2')
        assert(B.answer(77, 'rebid'))
        assert(c.bids[77].plan.spent == nil and c.bids[77].pending.planExtra == 700)
        live(700, 650, nil)
        now = now + B.PENDING + 1
        live(700, 650, nil)
        assert(c.bids[77].plan.spent == nil and c.bids[77].plan.today == nil)
        assert(B.answer(77, 'rebid'), 'a dropped retry can use the unchanged plan')
        ''')

    def test_purchase_plan_blocks_actions_in_a_closed_window(self):
        run(BIDS + '''
        local hour = date('*t', now).hour
        c.bids[77].plan = { from = (hour + 2) % 24, to = (hour + 3) % 24 }
        live(700, 650, 'Player-2')
        local r = row()
        assert(r.waiting == 'hours' and r.advice == 'planned_later', tostring(r.waiting))
        UI.show('mybids'); UI.refresh()
        UI.myBidTable.rows[1]:Click(); UI.refresh()
        assert(not UI.myBidAgain:IsEnabled() and not UI.myBidBuyout:IsEnabled())
        local ok, why = B.answer(77, 'rebid')
        assert(not ok and why == 'planned_later', tostring(why))
        ''')

    def test_the_bids_list_is_asked_for_while_a_bid_runs(self):
        run(BIDS + '''calls = {}
        run(1)
        local asked = false
        for _, call in ipairs(calls) do if call[1] == 'QueryBids' then asked = true end end
        assert(asked)''')


if __name__ == '__main__':
    unittest.main()
