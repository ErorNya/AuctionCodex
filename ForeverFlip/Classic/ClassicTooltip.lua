-- ForeverFlip v3.5.0-beta.1 (UI/UITooltip.lua), adapted for the current engine.
ForeverFlip.classicWindow(function()
    -- ForeverFlip window: item tooltips and the post price reasons.
    -- Moved from UI.lua as it was and loaded after it (ForeverFlip.toc); locals of the
    -- earlier UI files come through UI.shared.
    local UI = ForeverFlip.UI
    local S = UI.shared
    local F = S.F
    local U = S.U
    local L = S.L
    local slotName = S.slotName

    -- "Why <price>: <reason>", grey: the one argument for a sell price, on the tooltip and the Resale
    -- panel alike. how: Market.postPrice's reason ("undercut", "sales", "usual"; "normal" and
    -- "estimate" read as "usual"); cheapest: the lot undercut; h: the item's history.
    -- Price explanations and signed money are identical on both interfaces. Keep one implementation
    -- so changes to the wording or colour cannot drift between Modern and Classic.
    UI.priceWhy = UI.common.priceWhy
    UI.signed = UI.common.signed

    -- Item tooltips: what ForeverFlip knows about the item, for the auction house shown in the header.
    -- Each line says where its number comes from, so nothing reads as more certain than it is:
    --   prices        usual price (and its age), cheapest seen today, units listed at the last scan
    --   sales         units sold per day and the median price of sales seen, once measured
    --   yours         stock you bought (and what it cost), your auctions on sale now
    --   selling one   the vendor price (the client's Sell Price), the auction house after the cut
    --                 and the deposits of the tries it takes to sell, and which pays more
    local tipLine = UI.common.tipLine

    local ownSelling = UI.common.ownSelling

    -- ForeverFlip's tooltip block is replaced by a short warning once the house's scan data
    -- are a day old. Fresh data come either way, and either is enough: a complete full scan in the
    -- game (scannedAt; older saved data: peak.at) or a scan of the house brought by the Sync helper
    -- (syncScanAt, Raw.importCommunity). Sync is optional. Prices, Sure, Est/day, analytics and advice
    -- all come from those data. The game's own lines and other addons' lines are left alone.
    UI.STALE_AFTER = 24 * 3600

    -- The time of the newest scan data of this house, by whichever way they came; nil when none.
    function UI.scanDataAt()
        local market = F.Data.market(F.db, F.Engine.scope())
        local best
        for _, at in ipairs({
            market.scannedAt or (type(market.peak) == "table" and market.peak.at) or false,
            market.syncScanAt or false,
        }) do
            if U.finite(at) and (not best or at > best) then
                best = at
            end
        end
        return best
    end

    -- nil while the data are fresh; otherwise their time (false when there are none).
    function UI.staleData(now)
        local at = UI.scanDataAt()
        if not at then
            return false
        end
        if now - at >= UI.STALE_AFTER then
            return at
        end
        return nil
    end

    -- Fit complete strings in the tooltip font. Never divide by the reported
    -- width of a single "=" (it can be nearly zero on a hidden FontString).
    -- The hard limit is independent of the meter and of any previous hover.
    local function fitRule(middle, target, plain)
        local lo, hi, best, measured = 1, 66, middle, plain
        while lo <= hi do
            local n = math.floor((lo + hi) / 2)
            local left = math.floor(n / 2)
            local text = UI.C.gold
                .. string.rep("=", left)
                .. "|r"
                .. middle
                .. UI.C.gold
                .. string.rep("=", n - left)
                .. "|r"
            local size = UI.tipTextWidth(text)
            if size and size >= plain + n * 2 and size <= target then
                best, measured, lo = text, size, n + 1
            else
                hi = n - 1
            end
        end
        return best, measured
    end

    function UI.fitTipRules(layout, width)
        local head = UI.C.gold
            .. " FOREVER FLIP:|r |cff"
            .. (layout.colour or "ffffff")
            .. layout.house:upper()
            .. "|r "
        local foot = UI.C.gold .. " X |r"
        local title, ending = UI.tipTextWidth(head), UI.tipTextWidth(foot)
        if not title or not ending or title > UI.TIP_WIDTH_MAX or ending > UI.TIP_WIDTH_MAX then
            local side = UI.C.gold .. "===|r"
            layout.head, layout.bottom = side .. head .. side, side .. foot .. side
            layout.wrapRules = true
            return
        end
        local skew = UI.tipSkew()
        local target = math.min(UI.TIP_WIDTH_MAX, math.max(width, title + 54))
        local topWidth, bottomWidth
        layout.bottom, bottomWidth = fitRule(foot, math.min(UI.TIP_WIDTH_MAX, target - skew), ending)
        -- With a narrow font the footer can hit the sign limit first.
        layout.head, topWidth = fitRule(head, math.min(target, bottomWidth + skew + 3), title)
        layout.fit = { head = topWidth, foot = bottomWidth, skew = skew }
    end

    local function staleWarning(tooltip, at)
        local orange = function(text)
            tooltip:AddLine("  " .. text, 1, 0.6, 0.3, true)
        end
        tooltip:AddLine(UI.C.gold .. "ForeverFlip|r  " .. UI.C.warn .. L("data out of date, not shown") .. "|r")
        orange(
            at and string.format(L("Last auction scan data: %s."), UI.age(at))
                or L("No auction scan data of this house yet.")
        )
        orange(L("Run a Full scan, or ForeverFlip Sync and then /reload."))
    end

    -- The production chain of the item: sell it on the auction house, to a vendor, disenchant it
    -- or craft it into something (F.Market.chainRoutes). Kept per item until the next scan data (or
    -- UI.CHAIN_KEEP seconds: a merchant's price or a recipe can come meanwhile).
    UI.CHAIN_KEEP = 300
    UI.chainCache = {}

    -- The lowest price of an item on this house now: the newer of the cheapest of today's full scan and
    -- the quick scan or sniper browse (Sniper.low, which reads the whole house in a minute). Returns
    -- price, time, own (the lowest may be the player's own lot); nil when neither has one.
    function UI.lowestFor(history, key, id, now)
        local price, at, own
        local h = key and history[key]
        if type(h) == "table" then
            local today = h.days and h.days[#h.days]
            if today and today.d == math.floor(now / 86400) and U.finite(today.min) and today.min > 0 then
                local market = F.Data.market(F.db, F.Engine.scope())
                price, at = today.min, type(h.scan) == "table" and h.scan.at or market.scannedAt
            end
        end
        local kind = id and F.AH.kindOf(id)
        local low = kind and kind ~= "gear" and F.Sniper.low(id)
        if low and U.finite(low.price) and low.price > 0 and (not U.finite(at) or low.at >= at) then
            price, at = low.price, low.at
            -- The game says only that you have a lot among them: "yours" is said when it is that cheap.
            for _, a in ipairs(low.own and F.Trade.owned or {}) do
                own = own or a.id == id and not a.sold and a.price ~= nil and a.price <= price
            end
        end
        return price, at, own
    end

    local lowestOf = UI.common.lowestOf

    -- The recipes the item is a material of (learned, every material priced), best first: { value,
    -- name, low } per unit of the item; low counts the product at its lowest auction house price now
    -- instead of its usual one (nil when it has none). At most `limit` of them.
    function UI.craftRoutes(id, limit, now)
        local history = F.Data.market(F.db, F.Engine.scope()).history
        local unit = F.Crafting.materialCost(history, id)
        now = now or F.Engine.clock()
        local list = {}
        for _, row in ipairs(F.Crafting.profits()) do
            if row.learned and not row.missing then
                local value = F.Market.craftValue(row, id, unit)
                if value and value > 0 then
                    local lowValue
                    local low = row.out and lowestOf(history, row.out, now)
                    if low then
                        local atLow =
                            { value = F.Market.net(low, row.n or 1), cost = row.cost, reagents = row.reagents }
                        lowValue = F.Market.craftValue(atLow, id, unit)
                    end
                    list[#list + 1] = { value = value, name = row.name, low = lowValue }
                end
            end
        end
        table.sort(list, function(a, b)
            return a.value > b.value
        end)
        for i = #list, (limit or #list) + 1, -1 do
            list[i] = nil
        end
        return list
    end

    -- The best recipe the item is a material of: { value, name }, or nil.
    function UI.craftRoute(id)
        return UI.craftRoutes(id, 1)[1]
    end

    function UI.chainFor(key, id, advice, now, qty)
        local stamp = tostring(UI.scanDataAt())
        local c = UI.chainCache[key]
        local net = advice and (advice.belowFloor and advice.marketNet or advice.net)
        qty = qty or F.Deals.sellQty(nil, key)
        if c and c.stamp == stamp and c.net == net and c.qty == qty and now - c.at < UI.CHAIN_KEEP then
            return c.chain
        end
        -- The one Sure of the item: the units to sell at the price to post (Deals.sellQty), as the
        -- Demand line, the deal line and Selling -> My items.
        local sure
        if advice and U.finite(advice.post) then
            sure = F.Deals.sureAt(key, advice.post, now)
        end
        -- A minimum above the market only lifts the price posted: the route is judged at the market
        -- (as Market.sellRoutes and the Best column), or a vendor item would read as an auction one.
        local chain = F.Market.chainRoutes({
            auction = net,
            sure = sure,
            post = advice and advice.post,
            vendor = advice and advice.vendor,
            disenchant = advice and advice.disenchant,
            craft = UI.craftRoute(id),
        })
        UI.chainCache[key] = { stamp = stamp, at = now, net = net, qty = qty, chain = chain }
        return chain
    end

    -- The market reference of an item (F.Market.marketReference): its prices of the last 14 days
    -- from the player's own scans and from shared (community) scans, apart, with the cheapest of the
    -- last own scan. Only the open house's history is read. Kept per item until the house's scan data,
    -- the item's last scans or the day change, or UI.REFERENCE_KEEP seconds pass (the age of the last
    -- scan decides whether its cheapest says anything of now).
    UI.REFERENCE_KEEP = 300
    UI.referenceCache = {}

    function UI.referenceFor(key, h, now)
        local scope = F.Engine.scope()
        local stamp = table.concat({
            tostring(scope),
            tostring(UI.scanDataAt()),
            tostring(math.floor(now / 86400)),
            tostring(type(h) == "table" and type(h.scan) == "table" and h.scan.at),
            tostring(type(h) == "table" and type(h.shared) == "table" and h.shared.at),
        }, "|")
        local c = UI.referenceCache[key]
        if c and c.stamp == stamp and now - c.at < UI.REFERENCE_KEEP then
            return c.ref
        end
        local ref = F.Market.marketReference(h, now)
        UI.referenceCache[key] = { stamp = stamp, at = now, ref = ref }
        return ref
    end

    local refPercent = UI.common.refPercent
    local stackOf = UI.common.stackOf
    local joinMoney = UI.common.joinMoney

    local recommendation = UI.common.recommendation
    local lastSale = UI.common.lastSale

    -- Item tooltip, in this order (each part only when it has something to say):
    --   header       FOREVER FLIP: the house the prices are for
    --   Selling      vendor, lowest and median auction prices, craft and disenchant values (and what
    --                they bring at the lowest prices now), the best and worst time to buy, and the
    --                recommendation (the production chain's best route), then a deal on the list now
    --   Demand       the last scan, sales a day, purchases seen, Sure at the post price
    --   References   community data, the 14-day median / mean, trends
    --   situational  your stock and auctions
    UI.TIP_KEEP = 2
    function UI.tooltipLines(tooltip, data)
        if not F.db or not F.db.settings.tooltipPrices or not tooltip.GetItem then
            return
        end
        -- Retail 12 hides some tooltips' items (in combat, among others): a secret link cannot be read.
        local link = F.Compat.tooltipLink(tooltip, data)
        if type(link) ~= "string" then
            return
        end
        local id = tonumber(link:match("item:(%d+)"))
        local key = id and F.AH.keyFor(id, link)
        local row = UI.rowTip
        if
            row
            and row.id == id
            and tooltip == GameTooltip
            and (not tooltip.GetOwner or tooltip:GetOwner() == row.owner)
        then
            key = row.key
        end
        if not key then
            return
        end
        -- The game draws an item's tooltip again several times a second while it is shown (three
        -- times in one frame, then every 0.25 s, in the trace): the lines worked out for the same item
        -- are written again until the data changes (F.Engine.version) or UI.TIP_KEEP passes. The parts
        -- are compared one by one: joining them into one string made a table on every redraw.
        local count, scope, version = UI.tooltipCount, F.Engine.scope(), F.Engine.version
        local moment = GetTime and GetTime() or F.Engine.clock()
        local kept = UI.tipCache
        if
            kept
            and kept.classic
            and kept.link == link
            and kept.key == key
            and kept.count == count
            and kept.scope == scope
            and kept.version == version
            and moment - kept.at < UI.TIP_KEEP
            and moment >= kept.at
        then
            UI.tipBlock(tooltip, kept.calls, kept.house, kept.colour)
            return
        end
        UI.tipCache = nil
        local market = F.Data.market(F.db, F.Engine.scope())
        local h = market.history[key]
        if type(h) ~= "table" then
            h = nil
        end
        local position = F.Engine.char().positions[key]
        local onSale, onSalePrice = ownSelling(key)
        local usual, usualAt, sharer = F.Market.usual(h)
        -- The same sum as the Sell page and its Best column (F.Trade.quote).
        local quote = F.Trade.quote(key, id)
        local advice = quote and quote.best and quote or nil
        local lastSold = lastSale(key)
        if not usual and not position and onSale == 0 and not advice and not lastSold then
            return
        end
        local now = F.Engine.clock()
        -- No sales a day or Sure for an item nobody can buy at the auction house.
        local bound = UI.neverAuctioned(data, id)
        local stale = UI.staleData(now)
        if stale ~= nil then
            staleWarning(tooltip, stale or nil)
            return
        end
        -- The lines are collected first and written by UI.tipBlock, between rules sized to them.
        local target = tooltip
        tooltip = UI.tipRecorder()
        local section, grey, line = UI.common.tooltipWriters(tooltip, UI.C.head)
        local house, colour = UI.houseName()

        section("Selling")
        -- The units under the mouse: a bag stack, or 1.
        local stack = stackOf(data, id)
        local vendor, vendorHow = advice and advice.vendor, advice and advice.vendorHow
        -- The item data prices some items no merchant buys (Retail's unread Fated Fortune Card, or one
        -- a merchant was seen refusing): AH.vendorPrice says so, and the tooltip with it.
        local noMerchant = false
        if not vendor then
            local how
            vendor, how = F.AH.vendorPrice(id, true)
            noMerchant = not vendor and how == "seen"
            vendorHow = vendorHow or how
        end
        if noMerchant then
            line("Vendor price", L("not bought by merchants"))
        elseif vendor then
            -- The client's item data is what merchants pay (AH.vendorPrice); a note only when a merchant
            -- was seen paying another price for it.
            local client = vendorHow == "seen" and F.AH.clientVendorPrice(id)
            -- For the whole stack, as the game's Sell Price line.
            local notes = {}
            if stack > 1 then
                notes[#notes + 1] = string.format("%d x %s", stack, U.money(vendor))
            end
            if client and client ~= vendor then
                notes[#notes + 1] = string.format(L("a merchant paid this; item data says %s"), U.money(client))
            end
            line("Vendor price", U.money(vendor * stack), #notes > 0 and table.concat(notes, ", ") or nil)
        end
        local low, lowAt, lowOwn = UI.lowestFor(market.history, key, id, now)
        if low then
            line("Lowest AH price", U.money(low), UI.age(lowAt) .. (lowOwn and (", " .. L("yours")) or ""))
        end
        if usual then
            -- A translated source name must not push the price out of its column.
            line("Median AH price", U.money(usual), UI.age(usualAt))
            if sharer then
                local source = F.Raw.siteQuote(F.Engine.scope(), key, h, now) and L("Site")
                    or sharer == "community" and L("Community")
                    or sharer
                tooltip:AddLine("    " .. grey(L("shared by") .. " " .. source), 1, 1, 1, true)
            end
            if stack > 1 then
                line("Whole stack", U.money(usual * stack), string.format("%d x %s", stack, U.money(usual)))
            end
            -- What buyers really paid, when it is well under the asking prices: a resale on Deals
            -- counts on this one (Deals.resaleCap), not on the median.
            local cap = F.Market.saleCap(h)
            if cap and cap < usual * 0.9 then
                line("Sales reach", U.money(cap), L("what buyers paid; asking prices are higher"))
            end
        elseif advice and advice.why == "similar" and U.finite(advice.post) then
            -- No price of its own: the one its other versions sell at, as the Sell page suggests.
            line("Median AH price", U.money(advice.post), L("other versions"))
        end
        for _, warning in ipairs(UI.warningLines(h, now)) do
            tipLine(tooltip, "  " .. warning, "", 1, 0.6, 0.25)
        end
        local crafts = UI.craftRoutes(id, 3, now)
        if #crafts > 0 then
            local values, lows, lower = {}, {}, false
            for _, c in ipairs(crafts) do
                values[#values + 1] = c.value
                if c.low then
                    lows[#lows + 1] = c.low
                    lower = lower or c.low < c.value
                end
            end
            line("Craft", joinMoney(values), #crafts == 1 and crafts[1].name or nil)
            if lower then
                tipLine(tooltip, "    " .. grey(L("AH lower price")), joinMoney(lows))
            end
        end
        local de = advice and advice.disenchant
        if de then
            line("Disenchant", U.money(de))
            local deLow = UI.disenchantLow(id, now)
            if deLow and deLow < de then
                tipLine(tooltip, "    " .. grey(L("AH lower price")), U.money(deLow))
            end
        end
        local timing = h and F.Market.timing(h, now)
        if timing and timing.ready and timing.spread >= 0.05 then
            tooltip:AddLine(" ")
            line("Best time for buy", slotName(timing.low))
            line("Worst time for buy", slotName(timing.high) .. string.format(" (+%d%%)", UI.pct(timing.spread)))
        end
        -- The deal list is the last open house's (as ForeverFlipAPI.GetDeal): once a neutral house
        -- closes, its deals are not on sale at the faction house the prices above come from.
        local sameHouse = not F.Deals.scope or F.Deals.scope == F.Engine.scope()
        local deal = sameHouse and F.Deals.get(key) or nil
        -- One recommendation, with its reason. A resale on Deals sets the auction price: once its lots
        -- are bought, its exit is what the Sell page will suggest (both Market.postPrice).
        local flip = deal and (deal.mode == "flip" and deal or deal.alt and deal.alt.mode == "flip" and deal.alt) or nil
        -- Stock already in the bags is priced as the Sell page posts it: the deal's price holds only
        -- once its lots are bought, which its own line says.
        local ok, bags = pcall(F.Trade.bagCount, key)
        if ok and (tonumber(bags) or 0) > 0 then
            flip = nil
        end
        local chainAdvice, why = advice, nil
        if flip and U.finite(flip.exit) then
            local at = F.Market.advice(id, key, h, flip.exit)
            if at and advice then
                chainAdvice = setmetatable(
                    { net = at.auction, post = flip.exit, belowFloor = false },
                    { __index = advice }
                )
            end
            why = UI.exitWhy(flip, h)
        elseif advice and advice.post then
            if advice.belowFloor then
                why = UI.C.dim .. UI.quoteWhy(advice) .. "|r"
            else
                why = UI.priceWhy(advice.post, advice.why, advice.cheapest, h)
                    or (advice.why and UI.C.dim .. UI.quoteWhy(advice) .. "|r")
            end
        end
        local sellQty = F.Deals.sellQty(flip, key)
        local best, _, bestRoute, bestEntry, close = recommendation(UI.chainFor(key, id, chainAdvice, now, sellQty))
        if deal and U.finite(deal.cost) and (deal.qty or 0) > 0 then
            -- The price of one unit of the lots the deal buys: its count and profit are on the row, and
            -- the one Sure is under Demand.
            local each = math.floor(deal.cost / deal.qty + 0.5)
            local dearest = U.finite(deal.maxUnit) and deal.maxUnit > each and deal.maxUnit or nil
            tipLine(
                tooltip,
                "  " .. L("Deal lots, price each"),
                U.money(each) .. (dearest and " " .. grey(string.format(L("(dearest %s)"), U.money(dearest))) or ""),
                0.25,
                1,
                0.25
            )
        end
        if best then
            -- "Auction at 5g"; the reason only when another route pays nearly as much.
            tipLine(tooltip, "  " .. L("Recommendation"), UI.C.gold .. best .. "|r", 1, 0.82, 0)
            if close and bestRoute == "auction" and why then
                tooltip:AddLine("    " .. why, 1, 1, 1, true)
            end
        elseif bestEntry and bestEntry.unlikely then
            tipLine(tooltip, "  " .. L("Recommendation"), UI.C.gold .. L("hold, nothing sells now") .. "|r", 1, 0.82, 0)
            tooltip:AddLine(
                "    "
                    .. grey(
                        string.format(
                            L(
                                "At %s the auction house is unlikely to sell (Sure %d%%): wait for buyers or a lower price."
                            ),
                            U.money(bestEntry.post or 0),
                            UI.pct(bestEntry.sure or 0)
                        )
                    ),
                1,
                1,
                1,
                true
            )
        end
        if h and not bound then
            section("Demand")
            line("Your last scan", U.finite(market.scannedAt) and UI.age(market.scannedAt) or L("none yet"))
            local at = chainAdvice and chainAdvice.net and chainAdvice.post or usual
            if at then
                local s = F.Deals.rateOf(key, h, at, now, sellQty)
                -- The sample behind Est./day and Sure; below the thresholds the reason, not a number.
                local q = F.Market.quality(h, at, now)
                -- The same number as the Deals column (UI.perDayText); "~" and the reason while it rests
                -- on too few scans.
                if s.sibling then
                    local from = s.peers and L("%d gear items of about this price") or L("%d other versions")
                    line("Estimated sales / day", "~" .. UI.perDayText(s.perDay), string.format(from, s.sibling))
                elseif s.known then
                    line("Estimated sales / day", UI.perDayText(s.perDay, q, s), UI.rateSource(s))
                    if s.siteAt then
                        tooltip:AddLine("    " .. grey(UI.siteDemandNote()), 1, 1, 1, true)
                    elseif not q.reliable then
                        tipLine(tooltip, " ", grey(UI.qualityReason(q)))
                    end
                else
                    line("Estimated sales / day", L("not measured yet (needs two scans)"))
                end
                local e = F.Market.saleEvidence(h, math.floor(at * 0.85))
                line(
                    "Recent sales",
                    e and string.format(L("%d (%d units)"), e.buys, math.floor(e.units + 0.5)) or L("none seen")
                )
                -- The one Sure of the item at the recommended price (Deals.sureAt).
                local sure, approx = F.Deals.sureOf(key, at, sellQty, now)
                local text = L("Sure unknown")
                if sure then
                    text = L("Sure") .. " " .. (approx and ("~" .. UI.pct(sure) .. "%") or UI.sureText(sure))
                end
                line("Sure", string.format(L("Sells at %s - %s"), U.money(at), text))
            end

            section("References")
            local ref = UI.referenceFor(key, h, now)
            local c = ref.community
            line(
                "Community data",
                (c.n or 0) > 0 and string.format(L("median %s • %d d"), U.money(c.median), c.n) or L("no data")
            )
            local all = ref.combined
            if (all.n or 0) > 0 then
                line("14-day median / mean", U.money(all.median) .. " / " .. U.money(all.mean))
            end
            local parts = {}
            for _, t in ipairs(ref.trends) do
                parts[#parts + 1] = t.change and refPercent(t.change) or "-"
            end
            line("Trend 3d / 7d / 14d", table.concat(parts, " / "))
            UI.common.tipTrend(tooltip, h, now, ref, grey, line)
        end
        if not h and not bound then
            UI.common.tipGearDemand(
                key,
                now,
                market,
                chainAdvice and chainAdvice.post or advice and advice.post,
                section,
                line
            )
        end
        UI.common.tipStock(tooltip, section, lastSold, position, onSale, onSalePrice)
        UI.tipCache = {
            classic = true,
            link = link,
            key = key,
            count = count,
            scope = scope,
            version = version,
            at = moment,
            calls = tooltip.calls,
            house = house,
            colour = colour,
        }
        UI.tipBlock(target, tooltip.calls, house, colour)
    end
end)
