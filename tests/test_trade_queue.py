"""The trade queue: stuck and late answers, one purchase on screen at a time, busy and ordered buy
ways."""

import unittest

from test_addon import QUIET_SETUP, run


class StuckStateTests(unittest.TestCase):
    def test_a_quote_nobody_confirms_ends_after_a_minute(self):
        run(QUIET_SETUP + '''fullScan(); D.verify('c:10'); answer()
        assert(T.buy('c:10')); fire('COMMODITY_PRICE_UPDATED', 60, 900)
        assert(T.op and T.op.state == 'quoted')
        run(61)
        assert(not T.op and F.Engine.message == 'quote_expired', 'searches and checks go on again')''')

    def test_a_request_the_api_keeps_refusing_ends_and_spends_no_budget(self):
        run(QUIET_SETUP + '''F.AH.search = function() error('refused') end
        T.checkPrice('c:10')
        for _ = 1, 50 do run(0.2) end
        assert(not D.pending('c:10'), 'given up after three tries')
        assert(#D.sent == 0, 'nothing was sent, so nothing counts against the 100 a minute')''')

    def test_an_error_in_one_part_does_not_stop_the_others(self):
        run(QUIET_SETUP + '''local steps = 0
        local trade = F.Trade.step
        F.Trade.step = function(...) steps = steps + 1; return trade(...) end
        F.Scan.step = function() error('scan broke') end
        run(1)
        assert(steps > 0, 'the trade step still runs')''')

class QueueTests(unittest.TestCase):
    def test_a_single_check_goes_before_a_check_all_batch(self):
        run(QUIET_SETUP + '''for i = 1, 20 do T.checkPrice('c:' .. (900 + i), function() end, true) end
        T.checkPrice('c:10')
        local next = D.search and D.search.key == 'c:10' or D.requests[1].key == 'c:10'
        assert(next, 'the click is next, not after the batch')''')

    def test_a_sniper_candidate_that_could_not_start_is_kept(self):
        run(QUIET_SETUP + '''F.Sniper.candidates = { { key = 'c:10', score = 1 } }
        F.Sniper.active = function() return true end
        D.request = function() return false end
        F.db.settings.sniper = true; D.scope = F.Engine.scope(); D.lastRequest = -10
        D.snipe()
        assert(F.Sniper.candidates[1] and F.Sniper.candidates[1].key == 'c:10', 'back in the list')''')

    def test_reading_a_scan_does_not_hold_back_checks(self):
        run(QUIET_SETUP + '''local S = F.Scan
        S.job = { state = 'reading' }
        assert(not S.blocking(), 'reading is local work')
        S.job = { state = 'waiting' }
        assert(S.blocking(), 'waiting for the answer still holds searches back')
        S.job = nil''')

class LateAnswerTests(unittest.TestCase):
    def test_answers_after_the_house_closed_check_nothing(self):
        run(QUIET_SETUP + '''fullScan()
        local called = false
        D.verifyCallback = function() called = true end
        fire('AUCTION_HOUSE_CLOSED'); AuctionHouseFrame:Hide() -- the game hides it
        D.onResults(10)
        assert(not called, 'a late answer does not mark a deal checked')''')

    def test_a_bid_check_without_an_answer_reads_no_old_results(self):
        run(QUIET_SETUP + '''fullScan()
        F.Bids.candidates = { { key = 'i:30', id = 30, count = 1, value = 100000, bid = 100, profit = 1000 } }
        local read = false
        F.Bids.read = function() read = true end
        local done = false
        F.Bids.check('i:30', function() done = true end)
        run(12)
        assert(done and not read, 'the timeout is no answer')''')

class PurchaseOnScreenTests(unittest.TestCase):
    def test_selecting_another_deal_drops_the_quote(self):
        run(QUIET_SETUP + '''fullScan(); D.verify('c:10'); answer()
        assert(T.buy('c:10')); fire('COMMODITY_PRICE_UPDATED', 60, 900)
        UI.selectDeal('i:30')
        assert(not T.op and lastCall('CancelCommoditiesPurchase'), 'Confirm cannot buy c:10 now')''')

    def test_buy_next_confirms_the_quoted_deal_and_shows_it(self):
        run(QUIET_SETUP + '''fullScan(); D.verify('c:10'); answer()
        UI.selected = 'c:10'; assert(T.buy('c:10')); fire('COMMODITY_PRICE_UPDATED', 60, 900)
        UI.selected = nil
        F.Engine.keyBuyNext()
        assert(UI.selected == 'c:10' and T.op.state == 'awaiting')''')

    def test_the_status_line_follows_the_purchase(self):
        run(QUIET_SETUP + '''fullScan(); D.verify('c:10'); answer()
        assert(T.buy('c:10')); UI.refresh()
        assert(UI.status:GetText():find('Asking'), UI.status:GetText())
        fire('COMMODITY_PRICE_UPDATED', 60, 900); UI.refresh()
        assert(UI.status:GetText():find('Confirm'), UI.status:GetText())''')

class BuyBusyTests(unittest.TestCase):
    def test_a_busy_way_is_said_on_the_click_and_cleared_for_the_next(self):
        run(QUIET_SETUP + '''fullScan(); D.verify('c:10'); answer()
        UI.selected = 'c:10'
        D.search = { key = 'c:999', item = { id = 999, kind = 'commodity' }, source = 'sniper', at = now, callbacks = {} }
        assert(T.canBuy(D.get('c:10')), 'Buy stays enabled for a ready deal')
        local ok, why = T.buy('c:10')
        assert(not ok and why == 'buy_busy' and D.holding(), 'said, and the background rests')
        D.search = nil
        assert(T.buy('c:10'), 'the next click buys')''')

class BuyWayTests(unittest.TestCase):
    def test_a_busy_buy_click_holds_check_all_back(self):
        run(QUIET_SETUP + '''local D = F.Deals
        D.holdUntil = now + 5
        D.enqueue('c:10', function() end, 'x', true)
        run(1.1)
        assert(not D.search, 'a Check all search waits while the player is buying')
        now = now + 6; run(1.1)
        assert(D.search or #D.requests == 0, 'it goes on afterwards')''')

    def test_selecting_a_checked_deal_holds_check_all_only_briefly(self):
        run(QUIET_SETUP + '''local D = F.Deals
        UI.frame:Show(); UI.show('deals:all')
        D.list = {{key='c:10', kind='commodity', id=10, verified=now, cost=1, profit=1, lots={}}}
        D.byKey = nil
        local get = D.get
        D.get = function(k) if k == 'c:10' then return D.list[1] end return get(k) end
        UI.selected, UI.selectedAt = 'c:10', now
        assert(D.buyHolding('c:30'), 'another search waits while the player is about to buy')
        assert(not D.buyHolding('c:10'), 'the selected item is never held behind its own selection')
        now = now + D.SELECTED_HOLD + 1
        assert(not D.buyHolding('c:30'), 'a deal only looked at no longer holds Check all')
        D.list[1].verified = now
        assert(D.buyHolding('c:30'), 'a fresh check of it holds again, briefly')
        D.get = get''')

    def test_a_held_gear_search_of_the_selected_item_goes_on(self):
        run(QUIET_SETUP + '''local D = F.Deals
        UI.frame:Show(); UI.show('deals:all')
        local s = {key='g:20:x', item={kind='gear', id=20}, source='batch', waitKey=true, keys={{itemID=20}},
          keyIndex=1, phase='keys', at=now, callbacks={}}
        D.search = s
        local get = D.get
        D.get = function(k) if k == 'g:20:x' then return {key=k, verified=now} end return get(k) end
        UI.selected, UI.selectedAt = 'g:20:x', now
        D.step()
        assert(not s.waitKey, 'the next step of its own search is sent')
        D.get = get; D.search = nil''')

    def test_one_button_buys_and_confirms_a_commodity(self):
        run(QUIET_SETUP + '''fullScan()
        local key
        for _, d in ipairs(F.Deals.list) do if d.kind == 'commodity' then key = d.key end end
        if not key then return end
        UI.show('deals:all'); UI.selectDeal(key)
        local n = 0
        while F.Deals.pending(key) or F.Deals.search do if F.Deals.search then answer() end run(1.1); n = n + 1; assert(n < 30) end
        UI.refresh()
        assert(UI.buyButton:GetText():find('2', 1, true), UI.buyButton:GetText())
        UI.buyButton:Click()
        if F.Trade.op and F.Trade.op.state == 'quote' then fire('COMMODITY_PRICE_UPDATED', F.Trade.op.cost, F.Trade.op.cost) end
        UI.refresh()
        if F.Trade.op and F.Trade.op.state == 'quoted' then
            assert(UI.buyButton:GetText():find('Confirm', 1, true), 'the same button confirms')
            assert(not UI.confirmButton:IsShown())
        end''')


if __name__ == "__main__":
    unittest.main()
