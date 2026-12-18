"""The price channel's slot, the mail button's tab and an empty realm name."""

import unittest

from test_addon import SETUP, run


# Both channel-order scenarios use the same lookup over the simulated channel slots.
CHANNEL_NAME = "GetChannelName=function(name) for i=1,10 do if slots[i]==name then return i end end return 0 end\n"


class PriceChannelTests(unittest.TestCase):
    def test_the_join_waits_for_the_games_own_channels(self):
        run('''local S=ForeverFlip.Share
        local asked=0
        JoinTemporaryChannel=function() asked=asked+1 end
        S.canSend=function() return true end
        GetChannelName=function() return 0 end
        GetChannelList=function() end
        ForeverFlip.db.settings.shareChannel=true
        S.joined,S.joinTries=false,0
        assert(not S.join() and asked==0,'no channel yet: wait')
        S.joinTries=S.JOIN_TRIES
        assert(not S.join() and asked==0)
        GetChannelList=function() return 3,'Trade',false end
        assert(not S.join() and asked==0)
        GetChannelList=function() return 1,'General',false end
        assert(S.join() and asked==1,'joined behind General')''')

    def test_the_channel_is_left_at_logout(self):
        run('''local S=ForeverFlip.Share
        local left
        LeaveChannelByName=function(name) left=name end
        S.joined=true
        fire('PLAYER_LOGOUT')
        assert(left==S.CHANNEL and not S.joined)''')


class ChannelOrderTests(unittest.TestCase):
    def test_the_channel_moves_behind_the_games_channels(self):
        run("""local S=ForeverFlip.Share
        -- As the client saved them: General 3, Trade 4; ours joined into the free slot 1.
        local slots={[1]=S.CHANNEL,[3]='General',[4]='Trade'}
        """ + CHANNEL_NAME + """
        GetChannelList=function()
            local out={}
            for i=1,10 do
                if slots[i] then out[#out+1]=i;out[#out+1]=slots[i];out[#out+1]=false end
            end
            return unpack(out)
        end
        C_ChatInfo=C_ChatInfo or {}
        C_ChatInfo.SwapChatChannelsByChannelIndex=function(a,b) slots[a],slots[b]=slots[b],slots[a] end
        Enum.PermanentChatChannelType={None=0,Zone=1,Communities=2}
        local zone={General=true,Trade=true}
        C_ChatInfo.GetChannelInfoFromIdentifier=function(name) return {name=name,channelType=zone[name] and 1 or 0} end
        S.joined=true
        S.toBack()
        assert(slots[1]=='General' and slots[3]=='Trade' and slots[4]==S.CHANNEL)
        S.toBack()
        assert(slots[4]==S.CHANNEL,'already last: nothing moves')""")

    def test_a_channel_the_player_joined_keeps_its_number(self):
        run("""local S=ForeverFlip.Share
        -- General 1, Trade 2, the player's own channel 4; ours joined into the gap at 3.
        local slots={[1]='General',[2]='Trade',[3]=S.CHANNEL,[4]='MyGuildRecruits'}
        """ + CHANNEL_NAME + """
        GetChannelList=function()
            local out={}
            for i=1,10 do
                if slots[i] then out[#out+1]=i;out[#out+1]=slots[i];out[#out+1]=false end
            end
            return unpack(out)
        end
        C_ChatInfo=C_ChatInfo or {}
        C_ChatInfo.SwapChatChannelsByChannelIndex=function(a,b) slots[a],slots[b]=slots[b],slots[a] end
        Enum.PermanentChatChannelType={None=0,Zone=1,Communities=2}
        local zone={General=true,Trade=true}
        C_ChatInfo.GetChannelInfoFromIdentifier=function(name) return {name=name,channelType=zone[name] and 1 or 0} end
        S.joined=true
        S.toBack()
        assert(slots[4]=='MyGuildRecruits' and slots[3]==S.CHANNEL,'the player channel stays on /4')
        -- Without the channel-info API nothing is known to be the game's: nothing moves.
        C_ChatInfo.GetChannelInfoFromIdentifier=nil
        slots={[1]=S.CHANNEL,[3]='General'}
        S.toBack()
        assert(slots[1]==S.CHANNEL and slots[3]=='General')""")


class QueuedMessageTests(unittest.TestCase):
    def test_a_waiting_message_follows_the_channel_to_its_new_number(self):
        run('''local S=ForeverFlip.Share
        local number,sent=1,{}
        GetChannelName=function() return number end
        C_ChatInfo=C_ChatInfo or {}
        C_ChatInfo.SendAddonMessage=function(_,_,_,target) sent[#sent+1]=target return 0 end
        ForeverFlip.db.settings.shareChannel=true
        assert(S.control('Q','test',0))
        number=4 -- moved behind the game's channels while the message waited
        S.nextSend=0
        S.step(GetTime()+60)
        assert(sent[#sent]==4,'not to the old number: '..tostring(sent[#sent]))
        local before=#sent
        assert(S.control('Q','test',0))
        number=0 -- left the channel
        S.nextSend=0
        S.step(GetTime()+120)
        assert(#sent==before,'dropped, not sent anywhere else')''')

class SniperRoundTests(unittest.TestCase):
    def test_gear_is_not_checked_while_a_round_is_open(self):
        run("""local S,D=ForeverFlip.Sniper,ForeverFlip.Deals
        D.needsBrowse=function(key) return key:sub(1,2)=='g:' end
        S.candidates={{key='g:1:bandit',score=9},{key='c:10',score=1}}
        S.query={kind='browse',more=true,at=GetTime()}
        assert(S.next()=='c:10','the plain item first')
        assert(S.next()==nil and #S.candidates==1,'the gear waits')
        S.query=nil
        assert(S.next()=='g:1:bandit','checked once the round is over')""")

    def test_checks_do_not_hold_the_next_page_for_good(self):
        run("""local S=ForeverFlip.Sniper
        S.candidates={{key='c:10',score=1}}
        S.query={kind='browse',more=true,at=GetTime()-S.CHECK_WAIT-1}
        assert(S.next()==nil,'the page goes first now')
        S.query,S.roundAt=nil,GetTime()-S.BETWEEN-1
        assert(S.next()==nil,'and so does the next round')""")


class QueuedScanTests(unittest.TestCase):
    def test_a_click_during_a_sniper_check_scans_when_it_ends(self):
        run("""local F=ForeverFlip
        local S,D=F.Scan,F.Deals
        F.db.settings.sniper=true
        F.AH.isOpen=function() return true end
        F.AH.available=function() return true end
        F.AH.ready=function() return true end
        F.Sniper.inFlight=function() return false end
        S.cooldown=function() return 0 end
        D.search={source='sniper',key='c:10'}
        local ok,why=S.request()
        assert(not ok and why=='scan_queued',tostring(why))
        assert(D.holding(),'nothing new of the background starts')
        S.step()
        assert(not S.job,'the check is still in flight')
        D.search=nil
        S.step()
        assert(S.job and not S.wanted,'sent once the way is free')""")

    def test_a_click_during_the_players_own_check_is_not_queued(self):
        run("""local F=ForeverFlip
        local S,D=F.Scan,F.Deals
        F.AH.isOpen=function() return true end
        S.cooldown=function() return 0 end
        D.search={source='manual',key='c:10'}
        local ok,why=S.request()
        assert(not ok and why=='busy' and not S.wanted,tostring(why))""")


class SellingPageTests(unittest.TestCase):
    def test_a_sniper_gear_check_sends_no_version_on_a_selling_page(self):
        run(SETUP + """local F=ForeverFlip
        local D=F.Deals
        local sent=0
        F.AH.searchKey=function() sent=sent+1 end
        F.AH.ready=function() return true end
        local shown=true
        D.sellHolding=function() return shown end
        D.search={key='g:20:x',source='sniper',item={kind='gear',id=20},phase='keys',waitKey=true,
          keys={{},{}},keyIndex=1,found={},callbacks={},at=now,readyAt=0,priority=2}
        D.step()
        assert(sent==0 and D.search.waitKey,'held on the selling page')
        F.Scan.wanted=now+20
        D.step()
        assert(sent==1,'a queued full scan lets it end')
        F.Scan.wanted,shown=nil,false
        D.search.waitKey,D.search.readyAt=true,0
        D.step()
        assert(sent==2,'goes on elsewhere')""")


class SellingPauseTests(unittest.TestCase):
    def test_the_status_says_the_sniper_rests_on_a_selling_page(self):
        run("""local F=ForeverFlip
        local S,D=F.Sniper,F.Deals
        S.active=function() return true end
        F.AH.isOpen=function() return true end
        D.sellHolding=function() return true end
        assert(S.paused()=='Sniper paused while your mouse is on a Selling page',tostring(S.paused()))
        D.sellHolding=function() return false end
        assert(S.paused()==nil)""")


class PointerTests(unittest.TestCase):
    def test_the_sniper_rests_on_a_selling_page_only_under_the_pointer(self):
        run("""local F=ForeverFlip
        local D,UI=F.Deals,F.UI
        UI.frame:Show();UI.show('sell')
        pointerAway=false
        assert(D.sellHolding() and D.holding(),'about to click')
        pointerAway=true
        F.Engine.interacting=function() return false end
        assert(not D.sellHolding() and not D.holding(),'the pointer is elsewhere')""")


class ReadyDealTests(unittest.TestCase):
    def test_a_checked_deal_under_the_pointer_holds_the_sniper(self):
        run("""local F=ForeverFlip
        local D,UI=F.Deals,F.UI
        F.Engine.interacting=function() return false end
        UI.frame:Show();UI.show('deals:all')
        D.list={{key='c:10',kind='commodity',id=10,verified=F.Engine.clock()-60,mode='flip',
          qty=1,cost=1,profit=1,exit=3,lots={{unit=1,qty=1}}}}
        D.get=function(key) return key=='c:10' and D.list[1] or nil end
        UI.selected,UI.selectedAt='c:10',F.Engine.clock()-60
        pointerAway=false
        assert(D.dealHolding() and D.holding(),'long after the selection')
        pointerAway=true
        assert(not D.dealHolding() and not D.holding(),'the pointer is elsewhere')""")


class ChatWindowTests(unittest.TestCase):
    def test_the_channel_leaves_the_chat_windows_without_writing_into_them(self):
        run('''local S=ForeverFlip.Share
        local removed,touched=0,false
        RemoveChatWindowChannel=function(_,name) if name==S.CHANNEL then removed=removed+1 end end
        ChatFrame_RemoveChannel=function() touched=true end
        S.hide()
        assert(removed>0 and not touched)''')


class MailButtonTests(unittest.TestCase):
    def test_the_button_belongs_to_the_inbox(self):
        run('''MailFrame:Show()
        ForeverFlip.UI.mail(true)
        local b=ForeverFlip.UI.mailButton
        assert(rawget(b,'parent')==InboxFrame)''')


class RealmNameTests(unittest.TestCase):
    def test_the_short_name_stands_in_for_a_realm_never_seen(self):
        run('''local E=ForeverFlip.Engine
        GetRealmName=function() return '' end
        GetNormalizedRealmName=function() return 'ShortName' end
        ForeverFlip.db.realmName=nil
        assert(E.realmName()=='ShortName',E.realmName())
        ForeverFlip.db.realmName='Short Name'
        assert(E.realmName()=='Short Name','the saved name of this realm comes first')
        ForeverFlip.db.realmName='Another Realm'
        assert(E.realmName()=='ShortName','not another realm of the account')''')


if __name__ == '__main__':
    unittest.main()
