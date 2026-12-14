"""Item tooltips in an instance on WoW Forever. There the game can hand addons tooltip values as
"secret" values (the Sell Price of the tooltip data, the widths of the tooltip's lines, ...): addon
code may pass them on, but comparing one, adding to it or joining it to a string raises. Clicking an
item link in a dungeon showed:

    tooltip: Interface/AddOns/AuctionCodex/Core/Util.lua:119: attempt to compare local 'n'
    (a secret number value, while execution tainted by 'AuctionCodex')
"""

import re
import unittest

from test_addon import SETUP, runtime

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
    for _, e in ipairs(AuctionCodex.db.errors or {}) do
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


def clean(text):
    return re.sub(r'\|c[0-9a-fA-F]{8}|\|r', '', text)


class SecretTooltipTests(unittest.TestCase):
    def test_restricted_meter_and_frame_name_keep_visible_prices(self):
        lua = instance(measure=True)
        lua.execute('''
            local UI = AuctionCodex.UI
            UI.tipTextWidth("")
            UI.tipMeter.GetUnboundedStringWidth = function() return secret() end
            UI.tipMeter.GetStringWidth = function() return secret() end
            GameTooltip.GetName = function() return secret("string") end
        ''')
        for _ in range(2):
            text = clean(lua.eval('hover()'))
            self.assertIn('Vendor price = (5 x 1s 00c)  5s 00c', text)
            self.assertIn('AUCTION CODEX', text)
            self.assertFalse(lua.eval('holdsSecret(AuctionCodex.UI.tipRules)'))
            self.assertEqual(lua.eval('tooltipErrors()'), '')

    def test_a_secret_number_is_no_finite_number(self):
        instance().execute('''local U = AuctionCodex.Util
        assert(U.finite(12) and not U.finite(0 / 0) and not U.finite(math.huge))
        assert(U.finite(secret()) == false)''')

    def test_a_secret_sell_price_prices_one_item(self):
        lua = instance()
        self.assertIn('Vendor price = (5 x 1s 00c)  5s 00c', clean(lua.eval('hover()')))
        lua = instance(['price'])
        text = clean(lua.eval('hover()'))
        self.assertEqual(lua.eval('tooltipErrors()'), '')
        self.assertIn('AUCTION CODEX', text)
        self.assertIn('Vendor price = 1s 00c', text)

    def test_secret_lines_leave_the_block_whole(self):
        everything = ('count', 'text', 'width', 'font', 'price')
        for hidden in [(name,) for name in everything] + [everything]:
            for measure in (False, True):
                with self.subTest(hidden=hidden, measure=measure):
                    lua = instance(hidden, measure)
                    first, again = lua.eval('hover()'), lua.eval('hover()')  # again: the cached lines
                    self.assertEqual(lua.eval('tooltipErrors()'), '')
                    self.assertIn('AUCTION CODEX', first)
                    self.assertIn('AUCTION CODEX', again)
                    self.assertFalse(lua.eval('holdsSecret(AuctionCodex.db.tipSkew)'))
                    self.assertFalse(lua.eval('holdsSecret(AuctionCodex.UI.tipFit)'))


if __name__ == '__main__':
    unittest.main()
