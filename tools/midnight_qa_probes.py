"""Reproduce Midnight audit scenarios with Forever Flip's offline Lua 5.1 mocks.

Run from the repository root with the same Python + lupa as tests/test_addon.py:
    python -B addon/tools/midnight_qa_probes.py
    python -B addon/tools/midnight_qa_probes.py post_slot confirm_slot --strict

Each probe runs in its own mock client. RISK means the current code exhibited
the unsafe or ambiguous behavior under test. REVIEW is a stress case or a
client-specific policy to verify in game. CLEAR means this particular symptom
was absent. ERROR means the probe
could not run, including failed fixture preconditions. No live calls are made.
Exit codes: 2 for errors, 1 for risks with --strict, otherwise 0.
"""

import argparse
from collections import Counter
from pathlib import Path
import sys
import traceback

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tests"))
from test_addon import SETUP, run
from test_audit import SellingTests
from test_disenchant_button import BOOK


BASE = SETUP + """
local F, H = ForeverFlip, C_AuctionHouse
local A, T, E, D, S = F.AH, F.Trade, F.Engine, F.Deals, F.Scan
local c = E.char()
"""

# Override only dynamic interface checks. The rest of the harness remains
# tests/mock.lua, including its basic auction/request and inventory behavior.
RETAIL = BASE + """
GetBuildInfo = function() return '12.1.5', '', '', 120105 end
assert(A.isRetail(), 'Retail interface override was ignored')
"""

SELL = SellingTests.SELL + """
pick('i:30')
answer()
UI.sellPrice:SetText('1g')
UI.sellQty:SetText('1')
UI.refresh()
C_AuctionHouse.GetAvailablePostCount = function() return 1 end
assert(UI.postButton:IsEnabled(), 'post button initially disabled')
"""

MOVE = """
-- The original bag is still available, but a sword now occupies its old slot.
putBag(0, 2, 30, 1)
putBag(0, 1, 20, 1, 'Northern Shortsword of Healing')
now = now + 0.01
fire('BAG_UPDATE_DELAYED')
UI.postButton:Click()
"""

HOOKS = BASE + """
enableHooks()
A.requestsHooked = false
A.hookRequests()
local function otherRequest()
    local before = A.requestCount()
    H.SendSearchQuery({itemID=20})
    assert(A.requestCount() > before, 'external request was not observed')
    fire('AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED')
end
"""

MAIL = BASE + """
local function rate(field)
    local rates = c.rates and c.rates['linen bag']
    return rates and rates[field] or 0
end
local function openMail()
    MailFrame:Show()
    fire('MAIL_SHOW')
    F.Mail.start()
    run(0.1)
end
"""


def post_case(confirm):
    prepare = """
    postNeedsConfirm = true
    UI.postButton:Click()
    assert(T.pendingPost, 'confirmation not pending')
    """ if confirm else ""
    action = "ConfirmPostItem" if confirm else "PostItem"
    return SELL + prepare + MOVE + f"""
    local call = lastCall('{action}')
    local loc = call and call[2]
    local row = loc and bags[loc.bag][loc.slot]
    return call ~= nil and (not row or row.itemID ~= 30),
        '{action} intended=30 actual=' .. tostring(row and row.itemID or 'no call')
    """


# Each Lua chunk returns (symptom_present, observation). Assertions are for
# fixture preconditions only. A fixed implementation can return false. The
# probes deliberately report current findings and do not encode old behavior
# as a passing test.
PROBES = {
    "disenchant_bound": BOOK + """
        bags[0][2].isBound = true
        b.scripts.PreClick(b)
        local slot = b:GetAttribute('target-slot')
        return b:GetAttribute('type') == 'spell' and slot == 2,
            'bound=2 free=3 target=' .. tostring(slot)
    """,
    "vendor_swap": BASE + """
        local name = 'Northern Shortsword of Healing'
        local key = A.keyFor(20, link(20, name))
        local n = T.VENDOR_BATCH + 1
        assert(n <= 16, 'mock backpack has 16 slots')
        for i = 1, n do putBag(0, i, 20, 1, name) end
        F.Data.addPosition(c, key, name, n, 100, 'vendor', 1070, now)
        MerchantFrame:Show()
        local stacks = T.sellAllToVendor()
        assert(stacks == n and #soldToVendor == n - 1, 'first batch incomplete')
        local slot = next(bags[0])
        putBag(0, slot, 20, 1, 'Northern Shortsword of Nature Protection')
        bags[0][slot].isBound = true
        run(2)
        local sent = false
        for _, sold in ipairs(soldToVendor) do
            if sold.isBound then sent = true end
        end
        return sent, 'replacement sent=' .. tostring(sent) .. ' sold=' .. #soldToVendor
    """,
    "post_slot": post_case(False),
    "confirm_slot": post_case(True),
    "sellable_cache": BASE + """
        putBag(0, 1, 30, 1)
        H.IsSellItemValid = function() return true end
        assert(A.readBags()[1], 'could not seed sellability')
        H.GetAvailablePostCount = function() return 1 end
        H.IsSellItemValid = function() return false end
        A.invalidateBags()
        local row = A.readBags()[1]
        local qty = row and A.postCount(row) or 0
        return qty > 0, 'IsSellItemValid=false postCount=' .. qty
    """,
    "buy_drop": HOOKS + """
        fullScan()
        assert(D.verify('c:10'))
        answer()
        assert(T.buy('c:10'))
        fire('COMMODITY_PRICE_UPDATED', 60, 900)
        assert(T.confirm() and lastCall('ConfirmCommoditiesPurchase'))
        otherRequest()
        fire('COMMODITY_PURCHASE_SUCCEEDED')
        local qty = c.positions['c:10'] and c.positions['c:10'].qty or 0
        return qty ~= 15 and not T.busy(), 'confirmed=15 booked=' .. qty .. ' status=' .. tostring(E.message)
    """,
    "scan_drop": HOOKS + """
        replicateIgnored = true
        assert(S.start())
        otherRequest()
        return not S.busy() and E.message == 'scan_dropped',
            'status=' .. tostring(E.message) .. ' cooldown=' .. S.cooldown()
    """,
    "pet_species": RETAIL + """
        addItem(82800, 'Pet Cage', 0, 'item')
        local function offer(species)
            return A.browseIdentity({id=82800, itemKey={itemID=82800, battlePetSpeciesID=species}})
        end
        local a, b = offer(12), offer(34)
        return a ~= nil and a == b, 'species 12/34 keys=' .. tostring(a) .. ' / ' .. tostring(b)
    """,
    "gear_levels": RETAIL + """
        H.GetItemKeySampleLink = function(key) return link(key.itemID) end
        local function offer(level)
            return A.browseIdentity({id=20, itemKey={itemID=20, itemLevel=level, itemSuffix=0}})
        end
        local a, b = offer(150), offer(220)
        return a ~= nil and a == b, 'ilvl 150/220 keys=' .. tostring(a) .. ' / ' .. tostring(b)
    """,
    "mail_close": MAIL + """
        inbox = {{sender='Auction House', subject='Auction expired: Linen Bag', items=1}}
        local refused = 0
        AutoLootMailItem = function() refused = refused + 1 end
        openMail()
        assert(refused > 0 and #inbox == 1, 'expected a refused take')
        fire('MAIL_CLOSED')
        local first = rate('failed')
        F.Mail.snap = {}  -- simulate losing the session cache, not a full client reload
        openMail()
        fire('MAIL_CLOSED')
        local second = rate('failed')
        return first > 0 or second > 0, 'unchanged inbox, failed counts=' .. first .. '/' .. second
    """,
    "mail_money": MAIL + """
        inbox = {{sender='Auction House', subject='Auction successful: Linen Bag', money=28500,
            invoice={kind='seller', item='Linen Bag', bid=30000, cut=1500, deposit=100, count=1}}}
        local refused = 0
        TakeInboxMoney = function() refused = refused + 1 end
        openMail()
        assert(refused > 0 and inbox[1].money == 28500, 'expected uncollected proceeds')
        local invoices = #(c.invoices or {})
        return invoices > 0 or rate('sold') > 0, 'money still in mailbox, invoices=' .. invoices
            .. ' sold=' .. rate('sold')
    """,
    "mail_sender": MAIL + """
        inbox = {{sender='Alice', subject='Auction expired: Linen Bag', items=1}}
        openMail()
        run(1)
        return rate('failed') > 0 or #inbox == 0,
            'player mail remaining=' .. #inbox .. ' failed=' .. rate('failed')
    """,
    "craft_alternatives": RETAIL + """
        addItem(50, 'Bolt of Linen', 100, 'commodity')
        addItem(51, 'Other Cloth', 100, 'commodity')
        C_TradeSkillUI = {
            GetAllRecipeIDs = function() return {2963} end,
            GetRecipeSchematic = function()
                return {name='Bolt of Linen', outputItemID=50, quantityMin=1, quantityMax=4,
                    reagentSlotSchematics={{required=true, quantityRequired=2,
                        reagents={{itemID=10}, {itemID=51}}}}}
            end,
        }
        fire('TRADE_SKILL_SHOW')
        F.Data.addPosition(c, 'c:10', 'Linen Cloth', 2, 100, 'vendor', 100, now)
        -- No confirmed result or inventory delta identifies the input or yield.
        fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'Cast-test', 2963)
        local left = c.positions['c:10'] and c.positions['c:10'].qty or 0
        local made = c.positions['c:50'] and c.positions['c:50'].qty or 0
        return left ~= 2 or made > 0, 'before result, first input spent=' .. (2-left) .. ' output=' .. made
    """,
    "scan_1024": RETAIL + """
        for i = #auctions + 1, 1024 do addAuction(10, 100, 1) end
        assert(S.start() and H.GetNumReplicateItems() == 1024)
        fire('REPLICATE_ITEM_LIST_UPDATE')
        run(3)
        now = now + 1000
        run(1)
        local total = S.last and S.last.total or 0
        return total ~= 1024, 'sent=1024 accepted=' .. total .. ' status=' .. tostring(E.message)
    """,
    "bank_empty": BASE + """
        local bank = F.Compat.bankIndexes()[1]
        putBag(bank, 1, 10, 20)
        fire('BANKFRAME_OPENED')
        fire('BANKFRAME_CLOSED')
        assert(c.stock.bank[10] == 20, 'missing initial bank snapshot')
        local slots = C_Container.GetContainerNumSlots
        C_Container.GetContainerNumSlots = function(bag)
            if bag == bank then return 0 end
            return slots(bag)
        end
        fire('BANKFRAME_OPENED')
        local qty = c.stock.bank[10] or 0
        return qty ~= 20, 'unchanged stock=20 snapshot=' .. qty
    """,
    "retail_throttle": RETAIL + """
        throttleReady = false
        local ready = 0
        for _ = 1, 21 do
            if A.ready() then ready = ready + 1 end
            now = now + 1
        end
        return ready > 0, 'server ready=false, local permits=' .. ready .. '/21'
    """,
    # Flipside issue #365: on WoW Forever two characters may share the first
    # name and differ by the second value returned by UnitName. E.owner()
    # currently ignores that value, so records can be merged silently.
    "forever_name_collision": BASE + """
        local oldName, oldGuid = UnitName, UnitGUID
        local second, guid = 'Family-A', 'Player-1'
        UnitName = function() return 'Me', second end
        UnitGUID = function() return guid end
        local first = E.owner()
        local firstChar = E.char()
        second, guid = 'Family-B', 'Player-2'
        local secondOwner = E.owner()
        local secondChar = E.char()
        UnitName, UnitGUID = oldName, oldGuid
        return first == secondOwner and firstChar == secondChar,
            'owners=' .. tostring(first) .. ' / ' .. tostring(secondOwner)
                .. ' same-char=' .. tostring(firstChar == secondChar)
    """,
    "sync_quote": BASE + """
        fullScan()
        assert(D.verify('c:10'))
        answer()
        H.StartCommoditiesPurchase = function() fire('COMMODITY_PRICE_UPDATED', 60, 900) end
        assert(T.buy('c:10'))
        local state = T.op and T.op.state
        return state == 'quote', 'synchronous price event, state=' .. tostring(state)
    """,
}

REVIEW = {"scan_1024", "bank_empty", "retail_throttle", "sync_quote"}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("cases", nargs="*", help="probe names, default all")
    parser.add_argument("--list", action="store_true", help="list probe names and exit")
    parser.add_argument("--strict", action="store_true", help="exit 1 for any current RISK")
    args = parser.parse_args()
    if args.list:
        print(*PROBES, sep="\n")
        return 0
    unknown = set(args.cases) - PROBES.keys()
    if unknown:
        parser.error(f"unknown probe(s): {', '.join(sorted(unknown))}. See --list")
    counts = Counter()
    for name in args.cases or PROBES:
        try:
            symptom, observation = run(PROBES[name])
            if not isinstance(symptom, bool) or not isinstance(observation, str):
                raise TypeError("expected (bool, str) from Lua")
            status = "REVIEW" if name in REVIEW else "RISK"
            if not symptom:
                status = "CLEAR"
            print(f"{status:6} {name:20} {observation}")
        except Exception:
            status = "ERROR"
            print(f"ERROR  {name}", file=sys.stderr)
            traceback.print_exc()
        counts[status] += 1
    print("  ".join(f"{key}={counts[key]}" for key in ("RISK", "REVIEW", "CLEAR", "ERROR")))
    if counts["ERROR"]:
        return 2
    return 1 if args.strict and counts["RISK"] else 0


if __name__ == "__main__":
    sys.exit(main())
