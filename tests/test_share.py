"""Sharing full scans, key bindings in the settings, statistics display."""

import unittest

from test_addon import SETUP, run

SHARE = SETUP + '''local F=ForeverFlip
local Sh=F.Share
sentMessages={}
C_ChatInfo={RegisterAddonMessagePrefix=function() end,
  SendAddonMessage=function(prefix,text,channel,target) sentMessages[#sentMessages+1]={prefix,text,channel,target} end}
function IsInGuild() return true end
function IsInGroup() return true end
fullScan()
'''


class ShareTests(unittest.TestCase):
    def test_changed_chunk_total_cannot_complete_a_sparse_message(self):
        run(SHARE + '''Sh.onMessage(Sh.PREFIX,'mixed:1:3:a','GUILD','Friend')
        Sh.onMessage(Sh.PREFIX,'mixed:4:4:d','GUILD','Friend')
        Sh.onMessage(Sh.PREFIX,'mixed:3:3:c','GUILD','Friend')
        assert(#Sh.pending==0,'missing chunk 2 must keep the message incomplete')
        Sh.onMessage(Sh.PREFIX,'mixed:2:3:b','GUILD','Friend')
        assert(#Sh.pending==1 and Sh.pending[1].text=='abc','original transfer remains usable')''')

    def test_history_days_reject_out_of_window_and_malformed_offsets(self):
        run(SHARE + '''local function decode(days)
            local text='FF3|Realm-Alliance|'..Sh.enc(now)..'|c:10,2s,2s,a,'..days
            return Sh.decode(text).items[1].days
        end
        assert(#decode('zzzzzz.1.2s.a.1')==0,'unbounded day offset')
        assert(#decode(Sh.enc(Sh.HISTORY_DAYS)..'.1.2s.a.1')==0,'outside shared window')
        assert(#decode('.1.2s.a.1')==0,'missing day offset')
        assert(#decode('0.1.2s.a.1.2')==0,'extra fields must not be partially read')
        local valid=decode('0.1.2s.a.1/'..Sh.enc(Sh.HISTORY_DAYS-1)..'.1.2s.a.1')
        assert(#valid==2 and valid[2].o==Sh.HISTORY_DAYS-1,'window boundary is valid')''')

    def test_encode_and_decode_keep_every_item(self):
        run(SHARE + '''local snap=Sh.snapshot();assert(snap and #snap.items>0)
        local back=Sh.decode(Sh.encode(snap));assert(back.scope==snap.scope and back.at==snap.at and #back.items==#snap.items)
        for i,it in ipairs(snap.items) do
            local b=back.items[i];assert(b.key==it.key and b.m==math.floor(it.m) and b.n==it.n,it.key)
        end''')

    def test_gear_names_with_separators_survive(self):
        run(SHARE + '''local snap={scope='Realm-Alliance',at=now,items={{key='g:20:odd, name;x|y%',m=1000,min=900,n=2}}}
        local back=Sh.decode(Sh.encode(snap));assert(back.items[1].key=='g:20:odd, name;x|y%')''')

    def test_non_ascii_names_survive_without_admitting_control_bytes(self):
        run(SHARE + r"""local U = F.Util
        GetLocale = function() return 'ruRU' end
        local key = 'g:10001:черное одеяние из магической ткани'
        local text = 'FF1|Realm-Alliance|100|' .. key .. ',42e,42e,1b;g:2:bad%00name,1,1,1;g:3:bad%7Fname,1,1,1'
        local back = Sh.decode(text)
        assert(#back.items == 1 and back.items[1].key == key)
        assert(Sh.decode(Sh.encode(back)).items[1].key == key)
        assert(U.key('gear', 10001, 'черное одеяние из магической ткани') == key)
        assert(U.key('gear', 527, 'Épée DE glace') == 'g:527:Épée de glace')
        assert(not U.otherLanguage(key))
        GetLocale = function() return 'enUS' end
        assert(U.otherLanguage(key))""")

    def test_sync_name_matches_the_learned_local_gear_ending(self):
        run(SHARE + """local U = F.Util
        GetLocale = function() return 'ruRU' end
        F.Data.adoptEndings(F.db)
        U.learnEnding(10001, 0, 'Черное одеяние из магической ткани')
        F.Data.adoptEndings(F.db)
        local text = 'FF1|Realm-Alliance|100|g:10001:черное одеяние из магической ткани,42e,42e,1b'
        assert(Sh.decode(text).items[1].key == 'g:10001:#0')
        assert(U.key('gear', 10001, 'Черное одеяние из магической ткани') == 'g:10001:#0')""")

    def test_sending_paces_messages_and_receiving_merges(self):
        run(SHARE + '''assert(Sh.send('GUILD'));local n=#Sh.outbox;assert(n>=1)
        run(0.1);assert(#sentMessages==1);run(n*0.35+0.5);assert(#sentMessages==n and #Sh.outbox==0)
        -- another player of the realm receives it a day later
        now=now+86400;local at=Sh.decode(table.concat((function()
            local parts={} for _,m in ipairs(sentMessages) do parts[#parts+1]=m[2]:match('^%w+:%w+:%w+:(.*)$') end return parts end)())).at
        F.Scan.last=nil;F.db.sharedSeen={} -- the receiver holds no scan of the sender's
        for _,m in ipairs(sentMessages) do Sh.onMessage('ForeverFlip',m[2],'GUILD','Friend-Realm') end
        run(0.5) -- decoded and merged a slice per frame
        local h=F.Data.market(F.db,F.Engine.scope()).history['c:10']
        assert(h.shared and h.shared.from=='Friend-Realm' and h.shared.at==at,'merged')
        assert(#Sh.received==1 and Sh.received[1].items>0)''')

    def test_newer_shared_price_becomes_the_usual_price(self):
        run(SHARE + '''local h=F.Data.market(F.db,F.Engine.scope()).history['c:10']
        local own=h.scan.market
        local merged=Sh.merge({scope=F.Engine.scope(),at=now+300,items={{key='c:10',m=own*2,min=50,n=30}}},'Friend','GUILD')
        assert(merged==1);local usual,at,from=F.Market.usual(h);assert(usual==own*2 and from=='Friend')
        assert(h.days[#h.days].min==50,'the day record takes the lower price')''')

    def test_rejects_duplicates_other_realms_and_old_scans(self):
        run(SHARE + '''local items={{key='c:10',m=100,min=90,n=5}}
        local _,why=Sh.merge({scope='Other-Alliance',at=now,items=items},'X');assert(why=='other_realm')
        _,why=Sh.merge({scope='Realm-Alliance',at=now-8*86400,items=items},'X');assert(why=='old')
        _,why=Sh.merge({scope='Realm-Alliance',at=F.Scan.last.at,items=items},'X');assert(why=='duplicate','own scan')
        assert(Sh.merge({scope='Realm-Alliance',at=now+300,items=items},'X')==1)
        _,why=Sh.merge({scope='Realm-Alliance',at=now+300,items=items},'X');assert(why=='duplicate')
        _,why=Sh.merge({scope='Realm-Alliance',at=now+3600,items=items},'X');assert(why=='old','a scan from the future')''')

    def test_own_messages_and_disabled_receiving_are_ignored(self):
        run(SHARE + '''Sh.send('GUILD');run(5)
        for _,m in ipairs(sentMessages) do Sh.onMessage('ForeverFlip',m[2],'GUILD','Me') end
        assert(#Sh.received==0)
        F.db.settings.shareReceive=false
        for _,m in ipairs(sentMessages) do Sh.onMessage('ForeverFlip',m[2],'GUILD','Friend') end
        assert(#Sh.received==0)''')

    def test_import_text(self):
        run(SHARE + '''local text=Sh.encode({scope='Realm-Alliance',at=now+600,items={{key='i:30',m=31000,min=30000,n=3}}})
        assert(Sh.import(text)==1);local _,why=Sh.import('hello');assert(why=='share_invalid')''')

    def test_auto_share_after_a_scan(self):
        run(SHARE + '''F.db.settings.shareAuto=true;now=now+901;F.db.lastScan=0;fullScan()
        assert((#Sh.outbox>0 and Sh.outbox[1].channel=='GUILD') or (sentMessages[1] and sentMessages[1][3]=='GUILD'))''')

    def test_sharing_tab(self):
        run(SHARE + '''local UI=F.UI;UI.show('settings');UI.show('settings:share')
        assert(UI.settingFrames.share:IsShown() and not UI.settingFrames.general:IsShown())
        UI.shareGuild:Click();assert(#Sh.outbox>0)
        UI.shareExport:Click();assert(UI.exportFrame.box:GetText():sub(1,4)=='FF3|')''')

    def test_sales_of_older_versions_are_not_read(self):
        run(SHARE + '''local text='FF2|Realm-Alliance|'..Sh.enc(now)..'|c:10,'..Sh.enc(100)..','..Sh.enc(90)..','..Sh.enc(5)
          ..','..Sh.enc(1)..'.'..Sh.enc(90)..'.'..Sh.enc(100)..'.'..Sh.enc(5)..'.'..Sh.enc(194)
        local back=Sh.decode(text);assert(back.items[1].days[1].m==100 and back.items[1].days[1].s==0)
        back=Sh.decode('FF3'..text:sub(4));assert(back.items[1].days[1].s==194)''')

    def test_history_of_several_days_travels_and_is_merged(self):
        run(SHARE + '''local h=F.Data.market(F.db,F.Engine.scope()).history
        local key=next(h);local today=math.floor(F.Scan.last.at/86400)
        h[key].days={{d=today-3,min=900,m=1000,n=4,s=2},{d=today-1,min=950,m=1100,n=5,s=1},{d=today,min=990,m=1200,n=6}}
        local snap=Sh.snapshot();assert(snap.history)
        local text=Sh.encode(snap);assert(text:sub(1,4)=='FF3|')
        local back=Sh.decode(text)
        local it;for _,x in ipairs(back.items) do if x.key==key then it=x end end
        assert(it and #it.days==3 and it.days[1].o==3 and it.days[1].s==2,'three days back, with sales')
        -- Another player receives it: the earlier days join their history.
        h[key].days=nil;F.db.sharedSeen={}
        back.at=back.at+300
        assert(Sh.merge(back,'Friend','import'))
        local d=h[key].days;assert(#d>=3,'days merged: '..#d)
        local found;for _,x in ipairs(d) do if x.d==today-3 then found=x end end
        assert(found and found.min==900 and found.s==2,'the old day with its sales')''')


class KeyTests(unittest.TestCase):
    def test_key_is_captured_and_saved(self):
        run(SETUP + '''local F=ForeverFlip;local UI=F.UI
        bound={};saved=0
        function GetBindingKey(cmd) for k,c in pairs(bound) do if c==cmd then return k end end end
        function SetBinding(key,cmd) bound[key]=cmd end
        function SaveBindings() saved=saved+1 end
        function GetCurrentBindingSet() return 2 end
        function IsShiftKeyDown() return true end
        UI.show('settings');UI.show('settings:keys')
        UI.keyButtons[1]:Click();assert(UI.capturing=='FOREVERFLIP_BUY')
        UI.onCapturedKey('LSHIFT');assert(UI.capturing,'modifiers alone wait')
        UI.onCapturedKey('B');assert(bound['SHIFT-B']=='FOREVERFLIP_BUY' and saved==1)
        UI.refresh();assert(UI.keyButtons[1]:GetText()=='SHIFT-B')
        UI.keyButtons[1].scripts.OnClick(UI.keyButtons[1],'RightButton');assert(not GetBindingKey('FOREVERFLIP_BUY'))''')


class StatisticsDisplayTests(unittest.TestCase):
    def test_unsold_items_show_dashes(self):
        run(SETUP + '''local F=ForeverFlip;local UI=F.UI;local c=F.Data.char(F.db,F.Engine.owner())
        F.Data.addPosition(c,'i:30','Linen Bag',1,20000,'flip',29900,now)
        UI.show('stats');local r=UI.statsTable.rows[1]
        assert(r.cols[2]:GetText()=='-' and r.cols[4]:GetText()=='-' and r.cols[5]:GetText()=='-')''')




class ReceivingInFramesTests(unittest.TestCase):
    def test_a_large_scan_is_merged_a_slice_per_frame(self):
        run(SETUP + '''local F,Sh=ForeverFlip,ForeverFlip.Share
        F.db.settings.shareReceive=true
        local items={}
        local held={}
        for i=1,3000 do items[i]={key='i:'..(5000+i),m=1000+i,min=900+i,n=5}
            held['i:'..(5000+i)]={m=1000+i,from='Peer-Realm',at=now-120} end
        F.db.sharedHeld={[F.Engine.scope()]=held}
        local text=Sh.encode({scope=F.Engine.scope(),at=now-60,items=items})
        Sh.onMessage('ForeverFlip','abc:1:1:'..text,'GUILD','Friend-Realm')
        assert(#Sh.received==0,'nothing is merged in the event itself')
        local frames=0
        while #Sh.received==0 do run(0.05);frames=frames+1;assert(frames<500) end
        assert(frames>2,'spread over several frames: '..frames)
        assert(Sh.received[1].items==3000,Sh.received[1].items)''')



class HeldPriceTests(unittest.TestCase):
    def test_a_strangers_price_for_an_unscanned_item_waits_for_a_second_player(self):
        run(SETUP + '''local F,Sh=ForeverFlip,ForeverFlip.Share
        local scope=F.Engine.scope();local history=F.Data.market(F.db,scope).history
        local function offer(from,at,m) return Sh.merge({scope=scope,at=at,items={{key='i:777',m=m,min=m,n=3}}},from,'CHANNEL') end
        assert(offer('Evil-Realm',now-900,1)==0 and history['i:777']==nil,'one sender sets nothing')
        assert(offer('Evil-Realm',now-800,1)==0 and history['i:777']==nil,'the same sender again sets nothing')
        assert(offer('Other-Realm',now-700,5000)==0 and history['i:777']==nil,'a price 5000 times off does not vouch')
        assert(offer('Other-Realm',now-600,3)==1 and history['i:777'].shared.m==3,'a second, close price is taken')
        assert(F.db.sharedHeld[scope]['i:777']==nil,'the held price is dropped once vouched')''')

    def test_a_strangers_listed_counts_cannot_lift_the_sales_bound(self):
        run(SETUP + '''local F,Sh=ForeverFlip,ForeverFlip.Share
        local scope=F.Engine.scope();local history=F.Data.market(F.db,scope).history
        local today=math.floor((now-900)/86400)
        history['i:780']={units=20,scan={market=100,at=now-3600},days={{d=today-1,m=100,min=90,n=20,lm=100,lmin=90}}}
        local big=10^9
        local items={{key='i:780',m=100,min=100,n=big,days={{o=1,m=100,min=100,n=big,s=big*50}}}}
        assert(Sh.merge({scope=scope,at=now-900,items=items},'Evil-Realm','CHANNEL')==1)
        local h=history['i:780'];assert(h.shared.n==20*Sh.TRUST,'listed count held to the own count: '..tostring(h.shared.n))
        local _,shared=F.Data.daySales(h.days[1])
        assert(shared and shared<=20*Sh.TRUST*96,'units sold bounded by the checked count: '..tostring(shared))
        -- An item the player never saw listed: the stranger's counts and sales are left out.
        history['i:781']={scan={market=100,at=now-3600},days={{d=today-1,m=100,min=90,cm=100,cmin=90}}}
        items={{key='i:781',m=100,min=100,n=big,days={{o=1,m=100,min=100,n=big,s=big}}}}
        assert(Sh.merge({scope=scope,at=now-800,items=items},'Evil-Realm','CHANNEL')==1)
        h=history['i:781'];assert(h.shared.n==nil,'no own count: no listed count')
        local _,unchecked=F.Data.daySales(h.days[1]);assert(not unchecked or unchecked==0,'no own count: no sales')
        -- A count another player brought is the check instead (as a second player vouches for a price).
        h.shared={at=now-850,m=100,n=40,from='Friend-Realm'}
        items={{key='i:781',m=100,min=100,n=big,days={}}}
        assert(Sh.merge({scope=scope,at=now-750,items=items},'Evil-Realm','CHANNEL')==1)
        assert(h.shared.n==40*Sh.TRUST,'held to the other sender count: '..tostring(h.shared.n))
        -- Pasted text keeps its counts as sent.
        history['i:782']={days={{d=today-1,m=100,min=90,cm=100,cmin=90}}}
        assert(Sh.merge({scope=scope,at=now-700,items={{key='i:782',m=100,min=100,n=500}}},'text','import')==1)
        assert(history['i:782'].shared.n==500)''')

    def test_community_data_and_pasted_text_are_not_held(self):
        run(SETUP + '''local F,Sh=ForeverFlip,ForeverFlip.Share
        local scope=F.Engine.scope()
        local items={{key='i:778',m=40,min=40,n=3}}
        assert(Sh.merge({scope=scope,at=now-900,items=items},'community','community')==1)
        assert(Sh.merge({scope=scope,at=now-800,items={{key='i:779',m=40,min=40,n=3}}},'text','import')==1)''')

    def test_held_prices_are_forgotten_after_a_week(self):
        run(SETUP + '''local F,Sh=ForeverFlip,ForeverFlip.Share
        local scope=F.Engine.scope()
        F.db.sharedHeld={[scope]={['i:780']={m=5,from='Old-Realm',at=now-Sh.MAX_AGE-10}}}
        Sh.forgetHeld(now)
        assert(F.db.sharedHeld[scope]==nil)''')


if __name__ == '__main__':
    unittest.main()
