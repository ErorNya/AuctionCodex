from time import perf_counter

from test_addon import SETUP, runtime


GEAR = SETUP + '''
local F, C, D = ForeverFlip, C_AuctionHouse, ForeverFlip.Deals
local scope = F.Engine.scope()
local market = F.Data.market(F.db,scope)
local list, keys, byID, lots = {}, {}, {}, {}
F.db.settings.median, F.db.settings.minROI = true, 0.05
F.db.settings.medianItemGold, F.db.settings.medianDayGold, F.db.settings.medianShare = 100,100,1
F.db.gearEndings, F.db.itemKeys = {}, {}
F.Util.endingsChanged()

local function makeDeals(size, targets, versions, mixed)
    for v = 1, versions do
        for i = 1, size do
            local id = 10000 + i
            local name, suffix = "Blade "..i.." of "..v, 14300 + v
            if v == 1 then
                addItem(id,"Blade "..i,10,"gear")
                F.db.gearEndings[id] = {}
                F.db.itemKeys[id] = {at=now,list=mixed and {{l=0,s=0}} or {}}
                byID[id], lots[id] = {}, {}
            end
            if not mixed or v < versions-1 then F.db.gearEndings[id][suffix] = F.Util.keyName(name) end
            local itemLink, auction = link(id,name), i*100+v
            local unit = v <= targets and 500 or 8500
            local key = "g:"..id..":#"..suffix
            local version = {itemID=id,itemLevel=18,itemSuffix=suffix}
            local cached = F.db.itemKeys[id].list
            cached[#cached+1] = {l=18,s=suffix,n=F.Util.keyName(name)}
            byID[id][v] = {itemKey=version,minPrice=unit,totalQuantity=1}
            lots[id][suffix] = {{itemLink=itemLink,buyoutAmount=unit,quantity=1,auctionID=auction}}
            if v <= targets then
                local h = {days = {}, scan = {at=now,market=10000}}
                for d = 1, 5 do h.days[d] = {d=math.floor(now/86400)+d-5,m=10000,min=10000,n=10} end
                market.history[key] = h
                local rows = {{unit=unit,qty=1,auctionID=auction,link=itemLink}}
                local g = {key=key,id=id,kind="gear",link=itemLink,market=10000,rows=rows}
                local deal = D.evaluate(g,nil,h,now)
                assert(deal and (deal.strategy=="median" or D.medianOf(deal)))
                keys[#keys+1] = key
                list[#list+1] = deal
            end
        end
    end
    D.replace(list,scope)
    D.view = "median"
end

local function simulate(bulk, gap, page, live)
    local pending, nextReady, browse, shown = nil, now, {}, {}
    local counts = {browse=0, prices=0, exact=0, pages=0, names=0, reads=0, verified=0}
    local function send(kind)
        assert(not pending and throttleReady)
        pending = kind
        nextReady = now + gap
        throttleReady = false
    end
    C.SearchForItemKeys = function(query)
        assert(#query<=100)
        browse, shown = {}, {}
        if D.pre then counts.browse=counts.browse+1 else counts.prices=counts.prices+1 end
        for _,k in ipairs(query) do
            for _,r in ipairs(byID[k.itemID]) do
                if D.pre and k.itemSuffix==0 or r.itemKey.itemSuffix==k.itemSuffix then browse[#browse+1]=r end
            end
        end
        send("browse")
    end
    C.SendBrowseQuery = function(q)
        counts.names = counts.names+1
        local id = tonumber(q.searchString:match("%d+"))
        browse,shown = byID[10000+id],{}
        send("browse")
    end
    C.GetBrowseResults = function() return shown end
    C.HasFullBrowseResults = function() return #shown==#browse end
    C.RequestMoreBrowseResults = function()
        counts.pages = counts.pages+1
        send("browse")
    end
    C.SendSearchQuery = function(key)
        counts.exact = counts.exact+1
        send(key)
    end
    C.GetNumItemSearchResults = function(k) return #(lots[k.itemID][k.itemSuffix] or {}) end
    C.GetItemSearchResultInfo = function(k,i)
        counts.reads = counts.reads+1
        return lots[k.itemID][k.itemSuffix][i]
    end
    C.HasFullItemSearchResults = function() return true end
    local start = now
    assert(D.startBatch("deals:median",keys,true,bulk,live)==#keys)
    for i=1,300000 do
        now = now+0.05
        throttleReady = now>=nextReady
        if pending and throttleReady then
            local p=pending
            pending=nil
            if p=="browse" then
                local first,added = #shown==0,{}
                for j=#shown+1,math.min(#browse,#shown+page) do
                    shown[#shown+1] = browse[j]
                    added[#added+1] = browse[j]
                end
                if first then fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
                else fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED",added) end
            else
                fire("ITEM_SEARCH_RESULTS_UPDATED",p)
            end
        end
        D.step()
        if not D.batch.active then break end
    end
    assert(not D.batch.active and D.batch.done==#keys and D.batch.failed==0)
    assert(#D.list==#keys and (not errors or not errors[1]))
    for _,deal in ipairs(D.list) do
        if deal.verified then
            counts.verified = counts.verified+1
            assert(#deal.rows==1 and deal.rows[1].unit==500)
        end
    end
    counts.simulated_seconds = math.floor((now-start)*10+0.5)/10
    counts.provisional = D.batch.provisional or 0
    return counts
end

return function(size, targets, versions, mixed)
    makeDeals(size, targets, versions, mixed)
    return simulate
end
'''


def benchmark(bulk, size=277, targets=5, versions=30, mixed=True, gap=0.6, page=500, live=0):
    simulate = runtime().execute(GEAR)(size, targets, versions, mixed)
    start = perf_counter()
    results = dict(simulate(bulk, gap, page, live))
    return dict(results, elapsed_seconds=round(perf_counter() - start, 3))


if __name__ == "__main__":
    for variants, mixed_cache in ((16, False), (30, True)):
        for fast in (False, True):
            print(variants, "bulk" if fast else "exact", benchmark(fast, versions=variants, mixed=mixed_cache, live=10))
