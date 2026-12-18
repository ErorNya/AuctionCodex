"""The game draws an item tooltip again several times a second while it is shown: the lines worked
out for the item are written again until the data changes or UI.TIP_KEEP passes.

The item tooltip in the player's layout: FOREVER FLIP and the house, then Selling, Demand and
References, then the situational parts (yours, a deal now). The lowest price is the newer of the
full scan's cheapest and the quick scan's (a browse of the whole house).

Item tooltips in an instance on WoW Forever. There the game can hand addons tooltip values as
"secret" values (the Sell Price of the tooltip data, the widths of the tooltip's lines, ...): addon
code may pass them on, but comparing one, adding to it or joining it to a string raises. Clicking an
item link in a dungeon showed:

    tooltip: Interface/AddOns/ForeverFlip/Core/Util.lua:119: attempt to compare local 'n'
    (a secret number value, while execution tainted by 'ForeverFlip')

On WoW Forever a recipe's or manual's tooltip hands out the link of the item it makes, while the
tooltip data's id is the recipe itself (issue #15): the tooltip describes the recipe."""

import unittest

from test_addon import SETUP, clean, run, runtime


HOVER = SETUP + r'''fullScan()
local F, UI = ForeverFlip, ForeverFlip.UI
local quotes = 0
local quote = F.Trade.quote
F.Trade.quote = function(...) quotes = quotes + 1; return quote(...) end
GameTooltip.itemLink = link(10)
local function hover()
    tooltipLines = {}
    tooltipCalls[1](GameTooltip)
    return table.concat(tooltipLines, '\n')
end
'''


class TooltipCacheTests(unittest.TestCase):
    def test_drawing_the_same_tooltip_again_works_nothing_out(self):
        run(HOVER + r'''local first = hover()
        assert(first:find('FOREVER FLIP') and quotes == 1, quotes)
        local again = hover()
        assert(again == first and quotes == 1, 'the same lines without working them out: ' .. quotes)''')

    def test_changed_data_or_time_works_the_lines_out_again(self):
        run(HOVER + r'''hover()
        F.Engine.changed()
        hover()
        assert(quotes == 2, 'new data: ' .. quotes)
        now = now + UI.TIP_KEEP
        hover()
        assert(quotes == 3, 'old lines: ' .. quotes)''')

    def test_classic_tooltip_keeps_its_lines_until_count_or_data_changes(self):
        from test_classic_ui import classic, clean

        lua = classic()
        lua.execute(r'''fullScan()
        local quotes = 0
        local quote = F.Trade.quote
        F.Trade.quote = function(...) quotes = quotes + 1; return quote(...) end
        GameTooltip.itemLink = link(10)
        local function hover()
            tooltipLines = {}
            tooltipCalls[1](GameTooltip)
            return table.concat(tooltipLines, '\n')
        end
        local first = hover()
        assert(first:find('FOREVER FLIP') and quotes == 1, quotes)
        assert(hover() == first and quotes == 1, 'the same lines without working them out: ' .. quotes)
        UI.tooltipCount = 5
        hover()
        assert(quotes == 2, 'another count: ' .. quotes)
        F.Engine.changed()
        hover()
        assert(quotes == 3, 'new data: ' .. quotes)
        UI.tipCache.classic = nil
        hover()
        assert(quotes == 4, 'lines kept by the other look: ' .. quotes)''')
        clean(lua)


TIP = """
    tooltipLines = {}
    GameTooltip.itemLink = link(10)
    for _, fn in ipairs(tooltipCalls) do fn(GameTooltip) end
    return table.concat(tooltipLines, ' ## ')"""


def tip(code):
    return clean(run(SETUP + code + TIP))


class LayoutTests(unittest.TestCase):
    def test_shared_median_price_stays_in_the_price_column(self):
        run(SETUP + """
        fullScan()
        local F = ForeverFlip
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
        local UI, U = ForeverFlip.UI, ForeverFlip.Util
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
        local UI = ForeverFlip.UI
        measureText, CHAR_WIDTH = true, 10
        local rec, target = UI.tipRecorder(), UI.tipRecorder()
        local note = "(14 min ago, shared by community)  2s 25c"
        UI.tipPair(rec, "Median AH price", note, 1, 1, 1)
        assert(rec.calls[1][1] == "AddDoubleLine")
        target.Show = function() end
        for _, enabled in ipairs({true, false}) do
            ForeverFlip.db.settings.tooltipHeading = enabled
            target.calls = {}
            UI.tipBlock(target, rec.calls, "Alliance AH", "9784FF")
            local line = target.calls[enabled and 2 or 1]
            assert(line[1] == "AddLine" and line[6] == true)
            assert(line[2]:find("Median AH price",1,true) and line[2]:find(note,1,true))
        end
        ''')

    def test_invalid_or_unavailable_measurements_cannot_enlarge_or_drop_the_block(self):
        run(SETUP + r'''
        local UI = ForeverFlip.UI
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
            assert(#tooltipLines == 3 and tooltipLines[1]:find("FOREVER FLIP"))
            assert(tooltipLines[2]:find("4s 35c") and tooltipLines[3]:find(" X "))
            for _, line in ipairs({tooltipLines[1], tooltipLines[3]}) do
                for width in line:gmatch("tooltip%-rule:2:(%d+)") do assert(tonumber(width) <= 210) end
            end
        end
        ''')

    def test_tooltip_display_options_do_not_change_trading_advice(self):
        base = """fullScan()
        local prefs = ForeverFlip.db.settings
        ForeverFlip.UI.warningLines = function() return {"Sample warning"} end
        """
        shown = tip(base)
        self.assertIn("Sample warning", shown)
        hidden = tip(base + """
        prefs.tooltipHeading = false
        prefs.tooltipSelling = false
        prefs.tooltipWarnings = false
        """)
        for label in ("FOREVER FLIP:", "Vendor price", "Lowest AH price", "Median AH price", "Sample warning"):
            self.assertNotIn(label, hidden)
        self.assertIn("Recommendation", hidden)
        self.assertIn("Demand", hidden)
        self.assertIn("References", hidden)

    def test_the_sections_come_in_the_layout_order(self):
        text = tip('fullScan()')
        order = ['FOREVER FLIP: ALLIANCE AH', 'Selling', 'Vendor price', 'Lowest AH price',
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
        ForeverFlip.db.tipSkew = { [ForeverFlip.UI.tipFont or ''] = 9 }
        ForeverFlip.UI.tipCache = nil
        return first .. '#' .. draw()''')
        first, second = out.split('#')
        self.assertEqual(first, second)

    def test_a_newer_quick_scan_gives_the_lowest_price(self):
        text = tip('''fullScan()
        local F = ForeverFlip
        F.Sniper.lows = { scope = F.Engine.scope(), [10] = { price = 45, qty = 3, at = F.Engine.clock() + 60 } }''')
        self.assertIn('Lowest AH price', text)
        self.assertIn('ago)  45c', text.split('Lowest AH price')[1].split('##')[0])

    def test_an_older_quick_scan_or_another_house_is_not_used(self):
        text = tip('''fullScan()
        local F = ForeverFlip
        F.Sniper.lows = { scope = 'Elsewhere-Horde', [10] = { price = 45, qty = 3, at = F.Engine.clock() + 60 } }''')
        self.assertIn('ago)  60c', text.split('Lowest AH price')[1].split('##')[0])


    def test_a_deal_now_is_in_selling_after_the_recommendation(self):
        text = tip('''fullScan(); local F = ForeverFlip
        F.Deals.get = function() return { key = 'c:10', mode = 'flip', qty = 2, cost = 100, exit = 75, profit = 30 } end
        F.Deals.sure = function() return 0.5 end''')
        self.assertIn('Deal lots, price each = 50c', text)
        self.assertLess(text.find('Deal lots'), text.find('Demand'), text)
        self.assertLess(text.find('Deal lots'), text.find('Recommendation'), text)


class ExitWhyTests(unittest.TestCase):
    def test_the_resale_panel_says_why_it_sells_at_its_price(self):
        out = run(SETUP + '''local F, UI = ForeverFlip, ForeverFlip.UI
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


# Secret values as the game hands them to an addon: type() says what they hold, issecretvalue()
# says they are secret, tonumber() gives a secret number back as it is, and any comparison with a
# number, sum, join or index raises. Plain Lua cannot raise on `s == s`, which the game does, so a
# check that compares a secret with itself lets it through here and the next comparison raises.
SECRETS = r"""
local proto = newproxy(true)
local mt = getmetatable(proto)
local kinds = setmetatable({}, { __mode = "k" })
local function fail(what)
    return function()
        error("attempt to " .. what .. " a secret value", 2)
    end
end
for _, k in ipairs({ "__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm" }) do
    mt[k] = fail("perform arithmetic on")
end
mt.__lt, mt.__le = fail("compare"), fail("compare")
mt.__concat, mt.__len = fail("concatenate"), fail("get the length of")
mt.__index, mt.__newindex = fail("index"), fail("index")
function secret(kind)
    local s = newproxy(proto)
    kinds[s] = kind or "number"
    return s
end
local rawtype, rawtonumber = type, tonumber
function type(v)
    return kinds[v] or rawtype(v)
end
function tonumber(v, ...)
    if kinds[v] == "number" then
        return v
    end
    return rawtonumber(v, ...)
end
function issecretvalue(v)
    return kinds[v] ~= nil
end
function holdsSecret(t, seen)
    seen = seen or {}
    if issecretvalue(t) then
        return true
    end
    if rawtype(t) ~= "table" or seen[t] then
        return false
    end
    seen[t] = true
    for k, v in pairs(t) do
        if issecretvalue(k) or holdsSecret(v, seen) then
            return true
        end
    end
    return false
end

-- The tooltip's own lines, read through the widget API as in the client. `hide` says what the game
-- keeps secret: the line count, the lines' texts, widths or font, the Sell Price.
hide = {}
GameTooltip.GetName = function()
    return "GameTooltip"
end
GameTooltip.NumLines = function()
    if hide.count then
        return secret()
    end
    return #tooltipLines
end
local function line(side, i)
    local o = {}
    function o:IsShown()
        return true
    end
    function o:CanWordWrap()
        return false
    end
    function o:GetText()
        if hide.text then
            return secret("string")
        end
        return side == "left" and tooltipLines[i] or nil
    end
    function o:GetStringWidth()
        if hide.width then
            return secret()
        end
        return 7 * #tostring(tooltipLines[i] or "")
    end
    o.GetUnboundedStringWidth = o.GetStringWidth
    function o:GetFont()
        if hide.font then
            return "Fonts\\FRIZQT__.TTF", secret(), ""
        end
        return "Fonts\\FRIZQT__.TTF", 12, ""
    end
    return o
end
for i = 1, 120 do
    _G["GameTooltipTextLeft" .. i] = line("left", i)
    _G["GameTooltipTextRight" .. i] = line("right", i)
end

-- One hover of a stack of 5 Linen Cloth (item 10, a merchant pays 1s each), with the tooltip data
-- the game passes on: its Sell Price line (type 11) holds the price of the whole stack.
function hover()
    tooltipLines = {}
    GameTooltip.itemLink = link(10)
    local data = { lines = { { type = 11, price = hide.price and secret() or 500 } } }
    for _, fn in ipairs(tooltipCalls) do
        fn(GameTooltip, data)
    end
    return table.concat(tooltipLines, " ## ")
end

function tooltipErrors()
    local found = {}
    for _, e in ipairs(ForeverFlip.db.errors or {}) do
        found[#found + 1] = e.message
    end
    return table.concat(found, " | ")
end
"""


def instance(hidden=(), measure=False):
    """A runtime after a full scan, with the given tooltip values secret."""
    lua = runtime()
    lua.execute(SETUP + "fullScan()\n" + SECRETS)
    lua.execute("measureText = %s" % ("true" if measure else "false"))
    for name in hidden:
        lua.execute("hide.%s = true" % name)
    return lua


class SecretTooltipTests(unittest.TestCase):
    def test_restricted_meter_and_frame_name_keep_visible_prices(self):
        lua = instance(measure=True)
        lua.execute('''
            local UI = ForeverFlip.UI
            UI.tipTextWidth("")
            UI.tipMeter.GetUnboundedStringWidth = function() return secret() end
            UI.tipMeter.GetStringWidth = function() return secret() end
            GameTooltip.GetName = function() return secret("string") end
        ''')
        for _ in range(2):
            text = clean(lua.eval('hover()'))
            self.assertIn('Vendor price = (5 x 1s 00c)  5s 00c', text)
            self.assertIn('FOREVER FLIP', text)
            self.assertFalse(lua.eval('holdsSecret(ForeverFlip.UI.tipRules)'))
            self.assertEqual(lua.eval('tooltipErrors()'), '')

    def test_a_secret_number_is_no_finite_number(self):
        instance().execute('''local U = ForeverFlip.Util
        assert(U.finite(12) and not U.finite(0 / 0) and not U.finite(math.huge))
        assert(U.finite(secret()) == false)''')

    def test_a_secret_sell_price_prices_one_item(self):
        lua = instance()
        self.assertIn('Vendor price = (5 x 1s 00c)  5s 00c', clean(lua.eval('hover()')))
        lua = instance(['price'])
        text = clean(lua.eval('hover()'))
        self.assertEqual(lua.eval('tooltipErrors()'), '')
        self.assertIn('FOREVER FLIP', text)
        self.assertIn('Vendor price = 1s 00c', text)

    def test_secret_lines_leave_the_block_whole(self):
        everything = ('count', 'text', 'width', 'font', 'price')
        for hidden in [(name,) for name in everything] + [everything]:
            for measure in (False, True):
                with self.subTest(hidden=hidden, measure=measure):
                    lua = instance(hidden, measure)
                    first, again = lua.eval('hover()'), lua.eval('hover()')  # again: the cached lines
                    self.assertEqual(lua.eval('tooltipErrors()'), '')
                    self.assertIn('FOREVER FLIP', first)
                    self.assertIn('FOREVER FLIP', again)
                    self.assertFalse(lua.eval('holdsSecret(ForeverFlip.db.tipSkew)'))
                    self.assertFalse(lua.eval('holdsSecret(ForeverFlip.UI.tipFit)'))


RECIPE = r'''fullScan()
GameTooltip.itemLink = link(10)
local function hover(data)
    tooltipLines = {}
    tooltipCalls[1](GameTooltip, data)
    return UI.tipCache and UI.tipCache.link
end
'''


class RecipeTooltipTests(unittest.TestCase):
    def test_the_tooltip_data_id_wins_over_the_crafted_items_link(self):
        run(SETUP + 'local F, UI = ForeverFlip, ForeverFlip.UI\n' + RECIPE + r'''
        assert(F.Compat.tooltipLink(GameTooltip, { id = 10 }) == link(10), 'the same item keeps its link')
        assert(F.Compat.tooltipLink(GameTooltip, nil) == link(10), 'no data: the tooltip link')
        local recipe = F.Compat.tooltipLink(GameTooltip, { id = 20, hyperlink = link(10) })
        assert(recipe and recipe:match('item:(%d+)') == '20', tostring(recipe))
        assert(F.Compat.tooltipLink(GameTooltip, { id = 20, hyperlink = link(20) }) == link(20))
        local shown = hover({ id = 20 })
        assert(shown and shown:match('item:(%d+)') == '20', 'lines of the recipe: ' .. tostring(shown))''')

    def test_classic_tooltip_describes_the_recipe_too(self):
        from test_classic_ui import classic, clean

        lua = classic()
        lua.execute(RECIPE + r'''
        local asked
        local keyFor = F.AH.keyFor
        F.AH.keyFor = function(id, ...) asked = id; return keyFor(id, ...) end
        hover({ id = 20 })
        F.AH.keyFor = keyFor
        assert(asked == 20, 'the recipe is looked up: ' .. tostring(asked))''')
        clean(lua)



class TooltipDefaultTests(unittest.TestCase):
    def test_tooltip_lines_show_without_shift_on_a_new_profile(self):
        run(SETUP + '''assert(ForeverFlip.Data.DEFAULTS.tooltipShift == false)
        assert(ForeverFlip.db.settings.tooltipShift == false)''')


if __name__ == '__main__':
    unittest.main()
