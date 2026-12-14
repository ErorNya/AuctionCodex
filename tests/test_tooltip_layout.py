"""The item tooltip in the player's layout: AUCTION CODEX and the house, then Selling, Demand and
References, then the situational parts (yours, a deal now). The lowest price is the newer of the
full scan's cheapest and the quick scan's (a browse of the whole house)."""

import re
import unittest

from test_addon import SETUP, run

TIP = """
    tooltipLines = {}
    GameTooltip.itemLink = link(10)
    for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
    return table.concat(tooltipLines, ' ## ')"""


def clean(text):
    return re.sub(r'\|c[0-9a-fA-F]{8}|\|r', '', text)


def tip(code):
    return clean(run(SETUP + code + TIP))


class LayoutTests(unittest.TestCase):
    def test_shared_median_price_stays_in_the_price_column(self):
        run(SETUP + """
        fullScan()
        local F = AuctionCodex
        local h = F.Data.market(F.db, F.Engine.scope()).history['c:10']
        for _, name in ipairs({'community', 'A very long source name with its realm'}) do
            h.shared = {m=296, at=now+1, from=name}
            F.UI.tipCache = nil
            GameTooltip.itemLink = link(10)
            for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
            local calls = F.UI.tipCache.calls
            local found = false
            for i,c in ipairs(calls) do
                if c[2]:find('Median AH price',1,true) then
                    assert(c[1]=='AddDoubleLine' and c[3]:find(F.Util.money(296),1,true))
                    assert(not c[3]:find('shared by',1,true))
                    assert(calls[i+1][1]=='AddLine' and calls[i+1][6]==true)
                    assert(calls[i+1][2]:lower():find(name:lower(),1,true))
                    found = true
                end
            end
            assert(found)
        end
        """)

    def test_coin_atlas_and_bars_use_their_visible_width_on_every_hover(self):
        run(SETUP + r'''
        local UI, U = AuctionCodex.UI, AuctionCodex.Util
        measureText, U.coins = true, true
        UI.tipTextWidth("")
        -- Some clients return the width of the entire escape on a hidden font string.
        local reads = 0
        UI.tipMeter.GetUnboundedStringWidth = function(self)
            reads = reads + 1
            return #self:GetText() * 6
        end
        local price = U.money(225)
        assert(price:find("Codex%-icons") and UI.tipTextWidth(price) == 4 * 6 + 2 * 11)
        assert(UI.tipTextWidth("|cffAABBCC" .. price .. "|r") == 4 * 6 + 2 * 11)
        local bars = UI.tipSpark({{v=1}, {v=2}, {v=3}})
        assert(UI.tipTextWidth(bars) == 3 * 4 + 2 * 2)
        local rec = UI.tipRecorder()
        UI.tipPair(rec, "Median AH price", "(14 min ago, shared by community)  " .. price, 1, 1, 1)
        UI.tipPair(rec, " ", bars, 1, 1, 1)
        local function draw()
            tooltipLines = {}
            UI.tipBlock(GameTooltip, rec.calls, "Alliance AH", "9784FF")
            for _, line in ipairs({tooltipLines[1], tooltipLines[4]}) do
                assert(line:find("tooltip%-rule"))
                assert(UI.tipTextWidth(line) <= 420, line)
            end
            assert(tooltipLines[2]:find(price,1,true) and tooltipLines[3]:find(bars,1,true))
            return table.concat(tooltipLines)
        end
        local first = draw()
        local n = reads
        assert(first == draw() and reads == n + 2, "hover must reuse the fitted rules")
        ''')

    def test_long_columns_wrap_without_losing_values_with_or_without_heading(self):
        run(SETUP + r'''
        local UI = AuctionCodex.UI
        measureText, CHAR_WIDTH = true, 10
        local rec, target = UI.tipRecorder(), UI.tipRecorder()
        local note = "(14 min ago, shared by community)  2s 25c"
        UI.tipPair(rec, "Median AH price", note, 1, 1, 1)
        assert(rec.calls[1][1] == "AddDoubleLine")
        target.Show = function() end
        for _, enabled in ipairs({true, false}) do
            AuctionCodex.db.settings.tooltipHeading = enabled
            target.calls = {}
            UI.tipBlock(target, rec.calls, "Alliance AH", "9784FF")
            local line = target.calls[enabled and 2 or 1]
            assert(line[1] == "AddLine" and line[6] == true)
            assert(line[2]:find("Median AH price",1,true) and line[2]:find(note,1,true))
        end
        ''')

    def test_invalid_or_unavailable_measurements_cannot_enlarge_or_drop_the_block(self):
        run(SETUP + r'''
        local UI = AuctionCodex.UI
        measureText = true
        UI.tipTextWidth("")
        local meter = UI.tipMeter
        local rec = UI.tipRecorder()
        UI.tipPair(rec, "Vendor price", "4s 35c", 1, 1, 1)
        for _, value in ipairs({2200, 0, -2, math.huge, 0/0, false}) do
            UI.tipRules = nil
            meter.GetUnboundedStringWidth = function()
                if value == false then error("not available") end
                return value
            end
            meter.GetStringWidth = function() return nil end
            GameTooltip.NumLines = function() error("cannot read") end
            GameTooltip.GetName = function() error("cannot read") end
            tooltipLines = {}
            UI.tipBlock(GameTooltip, rec.calls, "Alliance AH", "9784FF")
            assert(#tooltipLines == 3 and tooltipLines[1]:find("AUCTION CODEX"))
            assert(tooltipLines[2]:find("4s 35c") and tooltipLines[3]:find(" X "))
            for _, line in ipairs({tooltipLines[1], tooltipLines[3]}) do
                for width in line:gmatch("tooltip%-rule:2:(%d+)") do assert(tonumber(width) <= 210) end
            end
        end
        ''')

    def test_tooltip_display_options_do_not_change_trading_advice(self):
        base = """fullScan()
        local prefs = AuctionCodex.db.settings
        AuctionCodex.UI.warningLines = function() return {"Sample warning"} end
        """
        shown = tip(base)
        self.assertIn("Sample warning", shown)
        hidden = tip(base + """
        prefs.tooltipHeading = false
        prefs.tooltipSelling = false
        prefs.tooltipWarnings = false
        """)
        for label in ("AUCTION CODEX:", "Vendor price", "Lowest AH price", "Median AH price", "Sample warning"):
            self.assertNotIn(label, hidden)
        self.assertIn("Recommendation", hidden)
        self.assertIn("Demand", hidden)
        self.assertIn("References", hidden)

    def test_the_sections_come_in_the_layout_order(self):
        text = tip('fullScan()')
        order = ['AUCTION CODEX: ALLIANCE AH', 'Selling', 'Vendor price', 'Lowest AH price',
                 'Median AH price', 'Recommendation', 'Demand', 'Your last scan', 'Estimated sales / day',
                 'Recent sales', 'Sure = Sells at', 'References', 'Community data', '14-day median / mean',
                 'Trend 3d / 7d / 14d']
        at = [text.find(part) for part in order]
        self.assertNotIn(-1, at, text)
        self.assertEqual(at, sorted(at), text)

    def test_a_redrawn_tooltip_keeps_its_rules(self):
        # The game redraws a shown item tooltip (a cooldown counts down); the rules must not move.
        out = run(SETUP + '''measureText = true
        fullScan()
        local function draw()
            tooltipLines = {}
            GameTooltip.itemLink = link(10)
            for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
            return tooltipLines[1] .. '|' .. tooltipLines[#tooltipLines]
        end
        local first = draw()
        AuctionCodex.db.tipSkew = { [AuctionCodex.UI.tipFont or ''] = 9 }
        AuctionCodex.UI.tipCache = nil
        return first .. '#' .. draw()''')
        first, second = out.split('#')
        self.assertEqual(first, second)

    def test_a_newer_quick_scan_gives_the_lowest_price(self):
        text = tip('''fullScan()
        local F = AuctionCodex
        F.Sniper.lows = { scope = F.Engine.scope(), [10] = { price = 45, qty = 3, at = F.Engine.clock() + 60 } }''')
        self.assertIn('Lowest AH price', text)
        self.assertIn('ago)  45c', text.split('Lowest AH price')[1].split('##')[0])

    def test_an_older_quick_scan_or_another_house_is_not_used(self):
        text = tip('''fullScan()
        local F = AuctionCodex
        F.Sniper.lows = { scope = 'Elsewhere-Horde', [10] = { price = 45, qty = 3, at = F.Engine.clock() + 60 } }''')
        self.assertIn('ago)  60c', text.split('Lowest AH price')[1].split('##')[0])


    def test_a_deal_now_is_in_selling_after_the_recommendation(self):
        text = tip('''fullScan(); local F = AuctionCodex
        F.Deals.get = function() return { key = 'c:10', mode = 'flip', qty = 2, cost = 100, exit = 75, profit = 30 } end
        F.Deals.sure = function() return 0.5 end''')
        self.assertIn('Deal lots, price each = 50c', text)
        self.assertLess(text.find('Deal lots'), text.find('Demand'), text)
        self.assertLess(text.find('Deal lots'), text.find('Recommendation'), text)


class ExitWhyTests(unittest.TestCase):
    def test_the_resale_panel_says_why_it_sells_at_its_price(self):
        out = run(SETUP + '''local F, UI = AuctionCodex, AuctionCodex.UI
        F.Market.usual = function() return 13474 end
        F.Market.saleCap = function() return 6950 end
        local capped = UI.exitWhy({ mode = 'flip', kind = 'gear', exit = 6900, exitNext = 13474 }, {})
        local nextLot = UI.exitWhy({ mode = 'flip', kind = 'gear', exit = 13473, exitNext = 13474 }, {})
        local vendor = UI.exitWhy({ mode = 'vendor', exit = 100 }, {})
        return capped .. ' @@ ' .. nextLot .. ' @@ ' .. tostring(vendor)''')
        capped, next_lot, vendor = [clean(x) for x in out.split(' @@ ')]
        self.assertIn('Why 69s', capped)
        self.assertIn('really paid', capped)
        self.assertIn('69s 50c', capped)
        self.assertIn('next lot', next_lot)
        self.assertEqual(vendor, 'nil')


if __name__ == '__main__':
    unittest.main()
