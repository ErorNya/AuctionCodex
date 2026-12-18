"""The game's look copied for our widgets, item names and links, coins and quiet chat."""

import unittest

from test_addon import QUIET_SETUP, run


class NativeLookTests(unittest.TestCase):
    def test_native_categories_never_replace_codex_buttons_or_panels(self):
        run(QUIET_SETUP + '''local function tex(atlas)
            return { GetAtlas = function() return atlas end, GetTexture = function() return 1 end,
                GetVertexColor = function() return 1, 1, 1, 1 end, GetBlendMode = function() return 'BLEND' end }
        end
        local font = {}
        local native = {
            GetNormalTexture = function() return tex('native-button') end,
            GetHighlightTexture = function() return tex('native-highlight') end,
            SelectedTexture = tex('native-selected'),
            GetRegions = function() end,
            GetSize = function() return 140, 22 end,
            GetFontString = function() return { GetFontObject = function() return font end } end,
        }
        local nine = { TopEdge = tex('native-top'), Center = tex('native-center') }
        AuctionHouseFrame.CategoriesList = {
            ScrollBox = { ScrollTarget = { GetChildren = function() return native end } },
            NineSlice = nine, Background = tex('native-background'),
        }
        AuctionHouseFrame.BrowseResultsFrame = { ItemList = { NineSlice = nine, Background = tex('native-results') } }
        local function check()
            for _,c in ipairs(UI.categories) do
                assert(not rawget(c,'normal') or c.normal:GetAtlas()~='native-button')
                assert(c.highlight:GetAtlas()~='native-highlight' and c.selected:GetAtlas()~='native-selected')
                assert(c.ffNavIcon and c.ffBar)
            end
            for _,p in ipairs({UI.leftPanel,UI.right}) do
                assert(not rawget(p,'art') and not rawget(p,'NineSlice'))
            end
        end
        UI.refresh()
        check()
        local report=table.concat(UI.lookReport(),' ')
        assert(report:find('native-button',1,true))
        for _,id in ipairs({'settings:display','deals:flip','sell:sale','deals:vendor'}) do
            UI.show(id)
            UI.refresh()
            check()
        end
        fire('AUCTION_HOUSE_CLOSED')
        fire('AUCTION_HOUSE_SHOW')
        UI.refresh()
        check()
        assert(AuctionHouseFrame.CategoriesList.Background:GetAtlas()=='native-background')
        assert(AuctionHouseFrame.BrowseResultsFrame.ItemList.Background:GetAtlas()=='native-results')''')

class LookReportTests(unittest.TestCase):
    def test_the_look_report_runs_without_the_buy_tab(self):
        run(QUIET_SETUP + '''local lines = UI.lookReport()
        assert(#lines >= 1 and lines[1]:find('category list'), lines[1])
        SlashCmdList.FOREVERFLIP('look')''')

class DumpTests(unittest.TestCase):
    def test_the_dump_opens_a_box_to_copy(self):
        run(QUIET_SETUP + '''SlashCmdList.FOREVERFLIP('dump')
        local w = UI.exportFrame
        assert(w and w:IsShown(), 'a box to copy')
        assert(w.box:GetText():find('dump of the auction house window', 1, true), w.box:GetText():sub(1, 200))''')

class NativeMenuLayoutTests(unittest.TestCase):
    def test_the_menu_and_tabs_use_codex_controls(self):
        run(QUIET_SETUP + '''UI.show('bids')
        local deals = UI.categories[1]
        local w, h = deals:GetSize()
        assert(w == 215 and h == 32, 'top entries 215 by 32')
        local sub = deals.subs[1]
        assert(not rawget(deals,'normal') and not rawget(sub,'normal'))
        assert(deals.ffNavIcon and deals.ffBar and sub.ffChipBox)
        assert(deals.selected:IsShown(), 'Bids keeps Deals selected')
        local chip = false
        for _, entry in ipairs(UI.chips or {}) do chip = chip or entry.row == sub end
        assert(chip and sub:IsShown(), 'the pages of the open group are chips above the page')''')

class CoinTests(unittest.TestCase):
    def test_money_shows_coins_and_edit_boxes_get_plain_text(self):
        run('''local U = ForeverFlip.Util
        U.coins = true
        local icons = U.moneyIcons
        assert(icons and icons.g ~= icons.s and icons.s ~= icons.c)
        assert(U.money(123456) == '12' .. icons.g .. ' 34' .. icons.s)
        assert(U.money(2650) == '26' .. icons.s .. ' 50' .. icons.c)
        icons = U.largeMoneyIcons
        assert(U.wallet(123456) == '12' .. icons.g .. ' 34' .. icons.s .. ' 56' .. icons.c)
        U.moneyIcons = nil  -- core-only fallback
        local shown = U.money(123456)
        assert(shown:find('12|T', 1, true) and shown:find('UI-GoldIcon', 1, true) and shown:find('34|T', 1, true) and not shown:find('CopperIcon', 1, true), 'gold and silver, the copper left out: ' .. shown)
        assert(U.money(2650):find('26|T', 1, true) and U.money(2650):find('50|T', 1, true), 'silver and copper')
        assert(U.plainMoney(123456) == '12g 34s 56c', U.plainMoney(123456))
        assert(U.parseMoney(U.plainMoney(123456)) == 123456)
        assert(U.money(-250):sub(1, 1) == '-')''')

class NameLinkTests(unittest.TestCase):
    def test_names_without_brackets_and_shift_click_links_to_chat(self):
        run(QUIET_SETUP + '''fullScan(); UI.show('deals:all'); UI.refresh()
        local row = UI.dealTable.rows[1]
        assert(row:IsShown() and row.link)
        local shown = row.name:GetText()
        assert(not shown:find('[', 1, true) and not shown:find(']', 1, true), shown)
        local inserted
        IsModifiedClick = function(what) return what == 'CHATLINK' end
        ChatEdit_InsertLink = function(l) inserted = l; return true end
        local selectedBefore = UI.selected
        row:Click()
        assert(inserted == row.link, 'the link goes to the chat line')
        assert(UI.selected == selectedBefore, 'a Shift-click does not select the deal')''')

class EmptyLinkNameTests(unittest.TestCase):
    def test_an_own_auction_with_an_empty_link_name_is_named(self):
        run(QUIET_SETUP + '''addItem(82, 'Sharp Throwing Axe', 1200, 'gear')
        owned = {{auctionID = 9, itemKey = {itemID = 82}, itemLink = '|cffffffff|Hitem:82::|h[]|h|r', quantity = 1, buyoutAmount = 5400, status = 0, timeLeftSeconds = 14400}}
        fire('OWNED_AUCTIONS_UPDATED')
        local a = F.Trade.owned[1]
        assert(a.key and a.key:find('sharp throwing axe', 1, true), tostring(a.key))
        UI.show('auctions'); UI.refresh()
        local shown = UI.auctionTable.rows[1].name:GetText()
        assert(shown and shown:find('Sharp Throwing Axe', 1, true), tostring(shown))''')

class QuietTests(unittest.TestCase):
    def test_the_sniper_waits_while_selling_is_open(self):
        run(QUIET_SETUP + '''UI.show('sell')
        assert(D.holding(), 'background work waits on the Selling page')
        UI.show('analytics')
        assert(not D.holding())''')

    DEAL = QUIET_SETUP + """addItem(40, 'Moon Gem', 2000, 'item')
    for i = 1, 30 do addAuction(40, 5000 + i, 1) end
    fullScan()
    addAuction(40, 1001, 1)
    D.verify('i:40'); answer()
    assert(D.get('i:40') and D.get('i:40').verified, 'a checked vendor deal')
    """

    def test_an_item_purchase_is_confirmed_by_the_money_leaving(self):
        run(self.DEAL + """C_AuctionHouse.PlaceBid = function() end -- no purchase event, no chat line
        assert(T.buy('i:40'))
        money = money - 1001
        fire('PLAYER_MONEY')
        assert(not T.op, 'bought: no wait for an event or a chat line')
        assert(F.Data.char(F.db, F.Engine.owner()).positions['i:40'].qty == 1)""")

    def test_a_dropped_purchase_stays_ambiguous_until_owned_answer(self):
        run(self.DEAL + """C_AuctionHouse.PlaceBid = function() end -- the server never answers it
        assert(T.buy('i:40'))
        fire('AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED')
        -- A payload-less drop can belong to another request. Keep the operation alive
        -- and expose the ambiguous state until an owned response settles it.
        assert(T.op and T.ambiguous and F.Engine.message == 'buy_ambiguous', tostring(F.Engine.message))""")


if __name__ == "__main__":
    unittest.main()
