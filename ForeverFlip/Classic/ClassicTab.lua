-- ForeverFlip v3.5.0-beta.1 (UI/UITab.lua), adapted for the current engine.
ForeverFlip.classicWindow(function()
    -- ForeverFlip window: auction house tab, attach, mailbox button and age text.
    -- Moved from UI.lua as it was and loaded after it (ForeverFlip.toc); locals of the
    -- earlier UI files come through UI.shared.
    local UI = ForeverFlip.UI
    local S = UI.shared
    local F = S.F
    local U = S.U
    local L = S.L
    local gold = S.gold

    -- Each time the auction house opens: place the tab now, and again after 0.5 and 2 seconds, since
    -- other addons add their tabs on the same event, some of them a moment later.
    local RECHECK = { 0.5, 2 }
    function UI.tabShown()
        if UI.tabLib then
            UI.tabFirst()
        end
        local root = UI.tabRoot or UI.tabLibRoot
        if not root then
            return
        end
        UI.placeTab()
        local waited, next = 0, 1
        root:SetScript("OnUpdate", function(self, elapsed)
            waited = waited + (elapsed or 0)
            if waited >= RECHECK[next] then
                next = next + 1
                UI.placeTab()
                if UI.tabLib then
                    UI.tabFirst()
                end
                if not RECHECK[next] then
                    self:SetScript("OnUpdate", nil)
                end
            end
        end)
    end

    function UI.attach()
        if UI.tab then
            UI.tabShown()
            return
        end
        if not AuctionHouseFrame then
            return
        end
        UI.create()
        local lib = LibStub and LibStub("LibAHTab-1-0", true)
        if lib and lib.CreateTab then
            local ok = pcall(function()
                lib:CreateTab("ForeverFlip", UI.frame, "ForeverFlip", "ForeverFlip")
            end)
            if ok then
                UI.tab, UI.tabLib = lib, lib
                -- Rechecked each time the auction house opens, on a frame of our own (other addons
                -- add their tabs on the same event, some a moment later).
                UI.tabLibRoot = CreateFrame("Frame", nil, AuctionHouseFrame)
                UI.tabLibRoot:SetSize(1, 1)
                UI.tabLibRoot:SetScript("OnShow", UI.tabShown)
                UI.tabShown()
                return
            end
        end
        -- Without LibAHTab (it comes with Auctionator or TSM) the tab is built the way LibAHTab builds
        -- it: the button sits on a plain frame after the game's last tab, not on AuctionHouseFrame.
        -- Any step that fails falls back to a plain button, so the page stays reachable.
        local tabs = AuctionHouseFrame.Tabs
        local root = CreateFrame("Frame", nil, AuctionHouseFrame)
        root:SetSize(10, 10)
        UI.tabRoot = root
        if tabs and #tabs > 0 then
            root:SetPoint("TOPLEFT", tabs[#tabs], "TOPRIGHT")
        else
            root:SetPoint("TOPLEFT", AuctionHouseFrame, "BOTTOMLEFT", 20, 0)
        end
        local function call(f, ...)
            if f then
                pcall(f, ...)
            end
        end
        local ok, b = pcall(function()
            local tab = CreateFrame("Button", "ForeverFlipTab", root, "AuctionHouseFrameDisplayModeTabTemplate")
            tab:SetText("ForeverFlip")
            if PanelTemplates_TabResize then
                PanelTemplates_TabResize(tab, 20, nil, 70)
            end
            return tab
        end)
        if not ok or not b then
            F.Engine.report("AH tab: " .. tostring(b))
            b = CreateFrame("Button", "ForeverFlipTabButton", root, "UIPanelButtonTemplate")
            b:SetSize(100, 22)
            b:SetText("ForeverFlip")
        end
        b:SetPoint("TOPLEFT", root, "TOPLEFT", 3, 0)
        call(PanelTemplates_DeselectTab, b)
        UI.frame:Hide()
        b:SetScript("OnClick", function()
            call(AuctionHouseFrame.SetDisplayMode, AuctionHouseFrame, {})
            AuctionHouseFrame.displayMode = nil
            for _, t in ipairs(tabs or {}) do
                call(PanelTemplates_DeselectTab, t)
            end
            call(PanelTemplates_SelectTab, b)
            -- The house is named in the bottom bar (UI.houseName), not twice: the title stays the addon.
            call(AuctionHouseFrame.SetTitle, AuctionHouseFrame, "ForeverFlip")
            UI.frame:Show()
        end)
        if hooksecurefunc and AuctionHouseFrame.SetDisplayMode then
            pcall(hooksecurefunc, AuctionHouseFrame, "SetDisplayMode", function(_, mode)
                if type(mode) == "table" and #mode > 0 then
                    UI.frame:Hide()
                    call(PanelTemplates_DeselectTab, b)
                end
            end)
        end
        UI.tab = b
        root:SetScript("OnShow", UI.tabShown)
        UI.tabShown()
    end

    function UI.refreshPostAll()
        local allList, worthyList = F.Trade.toPostAll(), F.Trade.toPostAll(true)
        local all, worthy = #allList, #worthyList
        -- Without a price for any item the click only reads the prices (Trade.postReady): the label
        -- says so, and the next click posts.
        local function label(name, list)
            if #list > 0 and not F.Trade.postReady(list) then
                return L("Check prices") .. " (" .. #list .. ")"
            end
            return L(name) .. " (" .. #list .. ")"
        end
        UI.postAll:SetText(label("Post all", allList))
        UI.postAll:SetEnabled(all > 0 and not F.Trade.posting and F.Trade.wayReady())
        UI.postAuction:SetText(label("Post AH-worthy", worthyList))
        UI.postAuction:SetEnabled(worthy > 0 and not F.Trade.posting and F.Trade.wayReady())
    end

    -- The Best column of the Sell page: where one unit brings the most, and how much.
    local BEST = { vendor = "Vendor", auction = "AH", disenchant = "Disenchant" }
    -- Why the Best column says what it says: the two routes read side by side for one unit, so the
    -- choice is visible instead of trusted. A vendor pays at once with no cut and no deposit; the
    -- auction house pays after its cut and after the deposits a lot is expected to lose. Prices that
    -- are only an estimate are marked, and a route that cannot be taken says why.
    -- Why the Best column says what it says, in the Undercuts page's shape: a verdict led by its
    -- subject, then each route in two lines, the chosen one first and marked: what one unit brings,
    -- then in grey how. The same sums as the column and its hover (F.Trade.quote).
    -- What decided the route, in one sentence: the deposits a slow seller loses, the cut, a merchant
    -- that does not buy it, or the materials. Read at the market price the route was chosen at.
    local function bestReason(w, q, vendor, auction)
        local cut = UI.pct(F.Market.CUT)
        local post = q.belowFloor and q.marketPost or q.post
        local lost = (q.belowFloor and q.marketLost or q.lost) or 0
        local tries = (q.belowFloor and q.marketTries or q.tries) or 1
        local perDay = q.belowFloor and q.marketPerDay or q.perDay
        if w.name == "vendor" then
            if not (auction and post) then
                return nil
            end
            if lost > 0 and auction + lost > vendor then
                local pace = perDay and perDay >= 0.05 and string.format(L("it sells about %.1f a day"), perDay)
                    or L("it hardly sells")
                return string.format(
                    L(
                        "at %s %s: about %d posts are expected to expire before one sells, and their lost deposits (%s) cost more than the auction house would gain over a vendor."
                    ),
                    U.money(post),
                    pace,
                    math.max(1, math.floor(tries - 1 + 0.5)),
                    U.money(lost)
                )
            end
            return string.format(
                L("after the %d%% cut, %s on the auction house brings %s: less than the %s a vendor pays at once."),
                cut,
                U.money(post),
                U.money(auction),
                U.money(vendor)
            )
        elseif w.name == "auction" then
            if not vendor then
                return L("no merchant buys it: the auction house is the only way to sell it.")
            end
            if not (auction and post) then
                return nil
            end
            return string.format(
                L(
                    "%s on the auction house brings %s after the %d%% cut and %s of expected lost deposits: %s more than a vendor pays."
                ),
                U.money(post),
                U.money(auction),
                cut,
                U.money(lost),
                U.money(auction - vendor)
            )
        elseif w.name == "disenchant" then
            return string.format(
                L("the materials bring %s, more than the auction house (%s) or a vendor (%s)."),
                U.money(q.disenchant or 0),
                auction and U.money(auction) or "-",
                vendor and U.money(vendor) or "-"
            )
        end
        return nil
    end

    local ROUTE = UI.ROUTE
    function UI.bestLines(w)
        local q = w.quote or {}
        local vendor = q.vendor and q.vendor > 0 and q.vendor or nil
        -- The route is chosen at the market price; a minimum above it only lifts the price posted.
        local auction = q.belowFloor and q.marketNet or q.net
        local verdict
        if w.name == "vendor" then
            verdict = string.format(
                L("Vendor pays %s each; auction at current market prices brings %s."),
                U.money(vendor or 0),
                auction and U.money(auction) or "-"
            )
        elseif w.name == "auction" then
            verdict = vendor
                    and auction
                    and string.format(L("the auction house brings %s more than a vendor."), U.money(auction - vendor))
                or L("the auction house: no merchant buys it.")
        elseif w.name == "undecided" then
            verdict = L("not decided: both the auction house and a vendor pay.")
        elseif w.name == "disenchant" then
            verdict = string.format(
                L("disenchanting brings %s more than selling it."),
                U.money(math.max(0, (q.disenchant or 0) - math.max(vendor or 0, auction or 0)))
            )
        elseif q.guess then
            verdict = L("not decided: the auction house price is only a guess until the listings are read.")
        else
            verdict = L("not decided yet: the auction house price is not known.")
        end
        if w.chosen then
            verdict = verdict .. " " .. UI.C.dim .. L("(your choice)") .. "|r"
        end
        local head = { gold("Best") .. " " .. verdict }
        -- Both routes pay: the reason is the verdict's (F.Market.routeVerdict), unless the player chose.
        local verdictOf = not w.chosen and w.routes and w.routes.verdict
        local reason = verdictOf and UI.verdictReason(verdictOf, w.routes) or bestReason(w, q, vendor, auction)
        if reason then
            head[2] = gold("Why") .. " " .. reason
        end
        local lines = {}
        local detail = UI.optionDetail
        local function route(id, brings, how)
            local best = w.name == id
            local v = ROUTE[id]
            lines[#lines + 1] = UI.optionHead(best, v[1], v[2]) .. "  " .. brings .. UI.optionMark(best, "(best)")
            if how then
                lines[#lines + 1] = detail(how)
            end
        end
        local order = { "auction", "vendor", "disenchant" }
        for i, id in ipairs(order) do
            if id == w.name then
                table.remove(order, i)
                table.insert(order, 1, id)
                break
            end
        end
        for _, id in ipairs(order) do
            if id == "auction" then
                if q.net and q.post then
                    local how = string.format(
                        L("posted at %s: the %d%% cut %s, deposits expected to be lost %s"),
                        U.money(q.post),
                        UI.pct(F.Market.CUT),
                        U.money(q.post - F.Market.net(q.post, 1)),
                        U.money(q.lost or 0)
                    )
                    if q.profit then
                        how = how .. "; " .. L("profit each") .. " " .. UI.signed(q.profit)
                    end
                    route("auction", string.format(L("brings %s each"), U.money(q.net)), how)
                else
                    route(
                        "auction",
                        L("no price yet"),
                        q.guess and L("only a guess so far: Check price reads the listings")
                            or L("Check price reads the current listings")
                    )
                end
            elseif id == "vendor" then
                if vendor then
                    local how = L("at once, no cut and no deposit")
                    if q.vendorHow == "estimate" then
                        how = how .. "; " .. L("less the safety margin")
                    end
                    route("vendor", string.format(L("pays %s each"), U.money(vendor)), how)
                else
                    route("vendor", L("does not buy it"))
                end
            elseif q.disenchant and q.disenchant > 0 then
                route(
                    "disenchant",
                    string.format(L("about %s in materials"), U.money(q.disenchant)),
                    L("the expected materials at their current prices")
                )
            end
        end
        return head, lines
    end

    function UI.bestTooltip(cell, w, name)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(cell, "ANCHOR_TOP")
        local q = w.quote or {}
        local cut = UI.pct(F.Market.CUT)
        local both = w.routes and w.routes.both and w.name ~= "disenchant" and true or false
        GameTooltip:SetText(
            L("Best") .. ": " .. (w.name == "undecided" and (L("AH") .. " / " .. L("V")) or (L(BEST[w.name]) or w.name)),
            1,
            0.82,
            0,
            1,
            true
        )
        GameTooltip:AddLine(name or "", 1, 1, 1, true)
        GameTooltip:AddLine(" ")
        if both then
            UI.routeLines(w.routes, w.name)
        end

        -- The vendor route: the game's item data, confirmed or not.
        local vendor, how = q.vendor, q.vendorHow
        if vendor and vendor > 0 then
            UI.tipPair(
                GameTooltip,
                L("Vendor") .. (how == "estimate" and " *" or ""),
                U.money(vendor),
                1,
                1,
                1,
                1,
                0.73,
                0.3
            )
        else
            UI.tipPair(GameTooltip, L("Vendor"), L("does not buy it"), 1, 1, 1, 0.6, 0.6, 0.6)
        end

        -- The auction route: what one unit brings after the cut and the deposits, when it is known.
        if q.net then
            UI.tipPair(
                GameTooltip,
                string.format(L("AH after the %d%% cut"), cut),
                U.money(q.net) .. (q.guess and (" " .. L("(estimate)")) or ""),
                1,
                1,
                1,
                0.25,
                1,
                0.25
            )
            if q.lost and q.lost > 0 then
                UI.tipPair(GameTooltip, L("Deposits expected to be lost"), "-" .. U.money(q.lost), 1, 1, 1, 1, 0.4, 0.4)
            end
        else
            UI.tipPair(
                GameTooltip,
                L("AH"),
                q.guess and L("not enough price data") or L("no answer yet"),
                1,
                1,
                1,
                0.6,
                0.6,
                0.6
            )
        end

        -- The difference, on the route the column chose.
        if q.value and vendor and vendor > 0 then
            GameTooltip:AddLine(" ")
            local diff = U.money(math.abs((q.value or 0) - vendor))
            if w.name == "vendor" or (w.name == "undecided" and vendor >= (q.value or 0)) then
                GameTooltip:AddLine(string.format(L("A vendor pays %s more for it."), diff), 1, 0.73, 0.3, true)
            else
                GameTooltip:AddLine(
                    string.format(L("The auction house brings %s more for it."), diff),
                    0.25,
                    1,
                    0.25,
                    true
                )
            end
        end
        -- Only a price lowered by the safety margin is a guess, as the Sell page's * says.
        if vendor and how == "estimate" then
            GameTooltip:AddLine(L("Vendor price less the safety margin of Settings → Safety."), 1, 0.82, 0, true)
        end
        if q.belowFloor then
            GameTooltip:AddLine(
                L("The market is below your minimum: wait, change the settings, or choose another route."),
                1,
                0.4,
                0.4,
                true
            )
        end
        GameTooltip:Show()
    end

    function UI.refreshPostNext()
        local n = #F.Trade.toPost()
        UI.postNext:SetText(L("Post next bought") .. " (" .. n .. ")")
        UI.postNext:SetEnabled(n > 0 and not F.Trade.posting and F.Trade.wayReady())
    end

    -- How long ago a time was: "5 min ago", "3 h ago", "2 d ago".
    function UI.age(at)
        if not U.finite(at) then
            return "?"
        end
        local s = math.max(0, F.Engine.clock() - at)
        if s < 3600 then
            return string.format(L("%d min ago"), math.floor(s / 60))
        elseif s < 2 * 86400 then
            return string.format(L("%d h ago"), math.floor(s / 3600))
        end
        return string.format(L("%d d ago"), math.floor(s / 86400))
    end

    -- One way to say where a post price (F.Trade.quote) comes from, on the tooltip and the Sell page.
end)
