"""Idle dispatch and item tooltip invalidation in the simulated client."""

import unittest

from test_addon import SETUP, run
from test_gamepad_and_skins import PAD


class IdleDispatchTests(unittest.TestCase):
    def test_one_version_change_per_simple_repaint_event(self):
        run("""
        local E=ForeverFlip.Engine
        for _,event in ipairs({"ADDON_RESTRICTION_STATE_CHANGED","ITEM_KEY_ITEM_INFO_RECEIVED"}) do
            local version=E.version
            E.dirty=false
            fire(event,123)
            assert(E.dirty and E.version==version+1,event)
        end
        """)

    def test_only_held_pad_buttons_tick_and_hiding_ends_drag(self):
        run(SETUP + PAD + """
        Minimap=CreateFrame("Frame")
        UI.updateMinimap()
        local b=UI.minimapButton
        b.scripts.OnDragStart(b)
        assert(b.scripts.OnUpdate)
        b.scripts.OnHide(b)
        assert(not b.scripts.OnUpdate)
        local box=CreateFrame("EditBox")
        box:SetText("3")
        local n=#widgets
        assert(P.startEdit(box))
        local owner=widgets[n+1]
        assert(not owner.scripts.OnUpdate)
        local more=ForeverFlipPadMore
        more.scripts.OnClick(more,"LeftButton",true)
        owner.scripts.OnUpdate(owner,.4)
        assert(box:GetText()=="5")
        more.scripts.OnClick(more,"LeftButton",false)
        assert(not owner.scripts.OnUpdate)
        more.scripts.OnClick(more,"LeftButton",true)
        P.endEdit(true)
        assert(not owner.scripts.OnUpdate and box:GetText()=="3")
        """)

    def test_hidden_wallet_updates_when_shown(self):
        run(SETUP + """
        local F,w=ForeverFlip,ForeverFlip.UI.win
        w.create()
        w.frame:Hide()
        local old=w.money:GetText()
        money=money+100
        w.purse.scripts.OnEvent(w.purse,"PLAYER_MONEY")
        assert(w.money:GetText()==old)
        w.frame:Show()
        w.purse.scripts.OnShow(w.purse)
        assert(w.money:GetText()==F.Util.wallet(money))
        """)

    def test_idle_queues_and_jobs_started_after_closing(self):
        run(SETUP + """
        local F=ForeverFlip
        AuctionHouseFrame:Hide()
        fire("AUCTION_HOUSE_CLOSED")
        F.UI.frame:Hide()
        run(3)
        local calls={}
        for _, name in ipairs({"Shopping","Mail","Raw","Advisor"}) do
            local key=name
            F[name][key=="Advisor" and "tick" or "step"]=function()
                calls[key]=(calls[key] or 0)+1
            end
        end
        F.Scan.auto=function() calls.scan=true end
        run(1)
        assert(not next(calls),"idle dispatch")
        F.Raw.job,F.Shopping.lookup,F.Mail.job,F.Advisor.bagsDirty={},{},{},now
        F.Engine.update(.01)
        assert(calls.Raw==1 and calls.Shopping==1 and calls.Mail==1 and calls.Advisor==1)
        F.Shopping.lookup,F.Shopping.importing=nil,{}
        F.Engine.update(.01)
        assert(calls.Shopping==2 and not calls.scan)
        """)


class ItemCacheTests(unittest.TestCase):
    def test_hot_tooltip_invalidation_across_bags_language_accent_and_owner(self):
        run(SETUP + """
        fullScan()
        local F=ForeverFlip
        GameTooltip.itemLink=link(10)
        local function tip()
            tooltipLines={}
            tooltipCalls[1](GameTooltip)
            assert(#tooltipLines>0 and F.UI.tipCache)
            return F.UI.tipCache
        end
        local first=tip()
        assert(tip()==first)
        putBag(0,1,10,5)
        fire("BAG_UPDATE_DELAYED")
        local bags=tip()
        assert(bags~=first)
        F.Locale.apply("uk")
        local uk=tip()
        assert(uk~=bags and uk.language=="uk")
        F.db.settings.accent="blue"
        local blue=tip()
        assert(blue~=uk and blue.accent=="blue")
        -- Character identity follows the GUID through a display-name rename, so
        -- the cached tooltip remains valid for the same character.
        UnitName=function() return "Alt" end
        assert(tip()==blue)
        """)

    def test_same_link_in_two_bag_slots_or_bound_copies(self):
        run(SETUP + """
        fullScan()
        GameTooltip.itemLink=link(10)
        ITEM_SOULBOUND="Soulbound"
        local function tip(price,label)
            tooltipLines={}
            tooltipCalls[1](GameTooltip,{lines={{type=11,price=price},{leftText=label}}})
            return table.concat(tooltipLines," ")
        end
        assert(tip(500):find("5 x "))
        local second=tip(200)
        assert(second:find("2 x ") and not second:find("5 x "),second)
        assert(second:find("References"))
        assert(not tip(200,"Soulbound"):find("References"),"bound copy")
        assert(tip(200):find("References"))
        """)

    def test_recipe_candidates_and_references_are_read_once(self):
        run(SETUP + """
        fullScan()
        local UI=ForeverFlip.UI
        local crafts,refs=0,0
        local prev,read=UI.craftRoutes,UI.referenceFor
        UI.craftRoutes=function(...) crafts=crafts+1;return prev(...) end
        UI.referenceFor=function(...) refs=refs+1;return read(...) end
        GameTooltip.itemLink=link(10)
        tooltipCalls[1](GameTooltip)
        assert(crafts==1 and refs==1,crafts.." / "..refs)
        """)

    def test_market_character_price_and_clock_changes(self):
        run(SETUP + """
        local F,UI=ForeverFlip,ForeverFlip.UI
        local function chain(vendor)
            return UI.chainFor("c:10",10,{vendor=vendor},now,1)
        end
        local first=chain(10)
        assert(chain(10)==first)
        local revised=chain(20)
        assert(revised.routes[1].value==20)
        F.Engine.house="Neutral"
        local neutral=chain(20)
        assert(neutral~=revised)
        -- A display-name rename keeps the same GUID-backed character owner.
        UnitName=function() return "Alt" end
        local alt=chain(20)
        assert(alt==neutral)
        now=now-1
        assert(chain(20)~=alt)
        """)

    def test_item_caches_are_bounded_and_release_previous_house(self):
        run(SETUP + """
        local F,UI=ForeverFlip,ForeverFlip.UI
        local function size(t)
            local n=0
            for _ in pairs(t) do n=n+1 end
            return n
        end
        local function read(id)
            local k="c:"..id
            UI.referenceFor(k,{},now)
            UI.chainFor(k,id,nil,now,1)
        end
        for id=1,600 do read(id) end
        assert(size(UI.chainCache)<=128 and size(UI.referenceCache)<=128)
        F.Engine.house="Neutral"
        read(601)
        assert(size(UI.chainCache)==1 and size(UI.referenceCache)==1)
        """)
