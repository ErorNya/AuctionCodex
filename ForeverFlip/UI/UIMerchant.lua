-- Forever Flip window: our own merchant window.
-- Moved from UI.lua as it was and loaded after it (ForeverFlip.toc); locals of the
-- earlier UI files come through UI.shared.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local text = S.text
local button = S.button
local icon = S.icon

-- Merchant window
-- The Forever Flip page of our merchant window: what to sell to this merchant (one button sells it
-- all) and what to buy here for the auction house. The goods page has a footer button that sells the
-- same list at once.
-- The design pane is taller than the game window. Keep item art square
-- and fit rows to the available height, with room for the refusal notice.
local MERCHANT_SELL_ROWS, MERCHANT_BUY_ROWS = 4, 3
local SELL_ROW, MERCHANT_BUY_HEIGHT, OFFER_GAP = 26, 68, 6
local INSET, LIST_TOP, ACTION_HEIGHT = 12, -46, 32
-- The Forever Flip page: its rows inside the cards, the cards 10 in from the window.
local PAD = 20
-- The height of a card's heading, over its hairline.
local CARD_HEAD = 32
-- 460 wide since 18 December 2026: the goods are one list, as narrow as the game's own window allows
-- for a name, a price and the count held.
local WIN_W, WIN_H, HEAD, TALL_HEAD = 460, 590, 46, 56
local FOOT = 44
-- The tabs have a row of their own under the name: in the narrow window they took the name's room.
local TABS = 36
local MW = {}

-- Sets one line of a buy row: `full` when it fits beside the Buy button, else `short` (a large
-- price ran onto a second line, over the next row).
local function fitLine(fs, full, short)
    fs:SetText(full)
    local room = fs:GetWidth() or 0
    local need = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth() or 0
    if room > 0 and need > room then
        fs:SetText(short)
    end
end

-- The gradient, rules and plain card surfaces share one atlas. Item art,
-- prices, text, buttons and mouse targets are independent of these fills.
local function merchantMaterial(owner, u, v, width, height, level)
    local tex = owner:CreateTexture(nil, "BACKGROUND", nil, level or -8)
    tex.ff = true
    tex:SetTexture(UI.theme.PATH .. "merchant-light")
    tex:SetTexCoord(u / 1024, (u + width) / 1024, v / 1024, (v + height) / 1024)
    tex:SetSize(width, height)
    return tex
end

-- Stretch only the quiet interior of the card. The one-pixel rules follow
-- its real boundaries, even when two offers share the height of three.
local function cardSurface(frame, filtered, stripe)
    if frame.filteredSurface == filtered then
        return
    end
    frame.filteredSurface = filtered
    local parts = rawget(frame, "material")
    if filtered and not parts then
        parts = {}
        for half = 0, 1 do
            local tex = merchantMaterial(frame, 4 + half * 288, stripe and 656 or 576, 288, 68)
            tex:SetPoint("TOPLEFT", frame, half == 0 and "TOPLEFT" or "TOP", 0, 0)
            tex:SetPoint("BOTTOMRIGHT", frame, half == 0 and "BOTTOM" or "BOTTOMRIGHT", 0, 0)
            parts[#parts + 1] = tex
        end
        frame.material = parts
    end
    if parts then
        local visible = filtered and (not stripe or frame:IsShown())
        for _, tex in ipairs(parts) do
            tex:SetShown(visible)
        end
    end
    if not filtered and not rawget(frame, "plainFill") then
        local t = UI.theme
        frame.plainFill = t.rect(frame, "BACKGROUND", -7, stripe and t.rgb.grayB or t.rgb.panel)
        frame.plainFill:SetAllPoints()
    end
    if rawget(frame, "plainFill") then
        frame.plainFill:SetShown(not filtered)
    end
    if not stripe then
        UI.theme.border(frame, UI.theme.rgb.line)
    end
end

local function itemIcon(row, size, inset)
    local art = row:CreateTexture(nil, "ARTWORK")
    art:SetSize(size, size)
    art:SetPoint("LEFT", row, "LEFT", inset, 0)
    UI.theme.itemRim(row, art)
    return art
end

local function offerLine(fs, font)
    fs:SetFontObject(font)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function arrangeOffers(view, large, stacks, offers, refused)
    local native = UI.theme.nativePixels(view)
    local sales = math.min(MERCHANT_SELL_ROWS, stacks or rawget(view, "saleCount") or 4)
    local count = math.min(MERCHANT_BUY_ROWS, offers or rawget(view, "offerCount") or 3)
    local note = refused or rawget(view, "refusals") or 0
    local head = (MW.headerHeight or HEAD) + TABS
    if
        view.largeOffers == large
        and view.sharpCards == native
        and view.saleCount == sales
        and view.offerCount == count
        and view.refusals == note
        and view.headHeight == head
    then
        return
    end
    view.saleCount, view.offerCount, view.refusals, view.headHeight = sales, count, note, head
    view.largeOffers = large
    view.sharpCards = native
    local fixed = -LIST_TOP + 6 + ACTION_HEIGHT + 10 + 8 + CARD_HEAD + 8
    local room = WIN_H - head - FOOT - fixed - 16 - (sales > 0 and note > 0 and 24 or 0)
    local listHeight = count == 0 and 196 or count == 1 and 172 or count == 2 and 124 or 114
    if sales == 0 then
        listHeight = 76
    end
    local height = large and 70 or MERCHANT_BUY_HEIGHT
    if count > 0 then
        local gaps = OFFER_GAP * (count - 1)
        height = math.max(large and 67 or 64, math.floor((room - listHeight - gaps) / count))
        listHeight = room - height * count - gaps
    end
    view.sellList:SetHeight(listHeight)
    cardSurface(view.sellList, native)
    local step = (listHeight - 2) / math.max(sales, 1)
    for i, row in ipairs(view.sellRows) do
        local top = -1 - math.floor((i - 1) * step)
        local h = math.floor(i * step) + top + 1
        row:SetPoint("TOPLEFT", view.sellList, "TOPLEFT", 1, top)
        row:SetPoint("TOPRIGHT", view.sellList, "TOPRIGHT", -1, top)
        row:SetHeight(h)
        local size = math.max(20, math.min(36, h - 6))
        row.icon:SetSize(size, size)
        if i % 2 == 0 then
            cardSurface(row, native, true)
        end
    end
    local below = LIST_TOP - listHeight - 6
    view.sellAll:SetPoint("TOPRIGHT", view, "TOPRIGHT", -PAD, below)
    view.sellGear:SetPoint("TOPLEFT", view, "TOPLEFT", PAD, below)
    local sellBottom = below - ACTION_HEIGHT - 10
    view.sellCard:SetPoint("TOPLEFT", view, "TOPLEFT", PAD - 10, -6)
    view.sellCard:SetPoint("BOTTOMRIGHT", view, "TOPRIGHT", -PAD + 10, sellBottom)
    local cardTop = sellBottom - 8
    local title = cardTop - CARD_HEAD / 2 + 6
    view.divider:SetPoint("TOP", view, "TOP", 0, title + 12)
    view.buyTitle:SetPoint("TOPLEFT", view, "TOPLEFT", PAD + 22, title)
    view.buyTitle:SetPoint("TOPRIGHT", view, "TOPRIGHT", -PAD - 68, title)
    for i, b in ipairs(view.pager) do
        b:SetPoint("TOPRIGHT", view, "TOPRIGHT", -PAD - (2 - i) * 32, title + 5)
    end
    view.offerTop = cardTop - CARD_HEAD - 8
    view.buyCard:SetPoint("TOPLEFT", view, "TOPLEFT", PAD - 10, cardTop)
    view.buyCard:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -PAD + 10, 6)
    local leading = math.min(21, math.floor(height / 4))
    for i, row in ipairs(view.rows) do
        local top = view.offerTop - (i - 1) * (height + OFFER_GAP)
        row:SetHeight(height)
        row:SetPoint("TOPLEFT", view, "TOPLEFT", PAD, top)
        row:SetPoint("TOPRIGHT", view, "TOPRIGHT", -PAD, top)
        cardSurface(row, native and not large)
        for n, line in ipairs({ row.text, row.prices, row.gain, row.cost }) do
            local dy = math.floor((height - 3 * leading - (large and 15 or 14)) / 2) + (n - 1) * leading
            line:SetPoint("TOPLEFT", row, "TOPLEFT", 66, -dy)
            line:SetPoint("TOPRIGHT", row.buy, "TOPLEFT", -10, (height - ACTION_HEIGHT) / 2 - dy)
        end
    end
end

local function itemTip(row)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if rawget(row, "goods") and GameTooltip.SetMerchantItem then
        GameTooltip:SetMerchantItem(row.goods)
        GameTooltip:AddLine(
            L("Click to buy the quantity below. Shift-click buys a stack. Right-click a bag item to sell it."),
            1,
            1,
            1,
            true
        )
    elseif rawget(row, "buyback") and GameTooltip.SetBuybackItem then
        GameTooltip:SetBuybackItem(row.buyback)
    elseif rawget(row, "bag") and GameTooltip.SetBagItem then
        GameTooltip:SetBagItem(row.bag, row.slot)
    elseif rawget(row, "index") and GameTooltip.SetMerchantItem then
        GameTooltip:SetMerchantItem(row.index)
    elseif rawget(row, "link") and GameTooltip.SetHyperlink then
        GameTooltip:SetHyperlink(row.link)
    end
    UI.tipShow(GameTooltip, true)
end

local function leaveItem(row)
    if GameTooltip and GameTooltip:IsOwned(row) then
        GameTooltip:Hide()
    end
end

-- A wheel event reuses the button under the mouse without another OnEnter.
local function displayRow(row, item, changed)
    row:SetShown(not not item)
    if GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(row) then
        if not row:IsVisible() then
            GameTooltip:Hide()
        elseif changed then
            itemTip(row)
        end
    end
end

local function merchantRow(parent, y, offerSlot, inset)
    local row = CreateFrame("Frame", nil, parent)
    inset = inset or 8
    row:SetHeight(offerSlot and MERCHANT_BUY_HEIGHT or SELL_ROW)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, y)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -inset, y)
    row.icon = itemIcon(row, offerSlot and 40 or 20, offerSlot and 13 or 10)
    row.text = text(row, "GameFontHighlightSmall")
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    if row.EnableMouse then
        row:EnableMouse(true)
    end
    row:SetScript("OnEnter", itemTip)
    row:SetScript("OnLeave", leaveItem)
    if offerSlot then
        -- A card: the icon over the four lines' height, the name, the prices, the gain, the cost,
        -- and the Buy button at the right, in the middle.
        row.buy = button(row, "Buy", 74, function(self)
            local ok, why = F.Merchant.buy(self.offer)
            if not ok and why then
                F.Engine.notify(why)
            end
            UI.merchant(true)
        end)
        row.buy.labelHeight = ACTION_HEIGHT
        row.buy:SetHeight(ACTION_HEIGHT)
        row.buy:SetPoint("RIGHT", row, "RIGHT", -12, 0)
        UI.theme.variant(row.buy, "primary", true)
        local t, c = UI.theme, UI.theme.rgb
        local secondary = t.face("ForeverFlipOfferDetail", 11, c.muted, "")
        offerLine(row.text, t.strong("ForeverFlipOfferName", 12, c.white))
        row.prices = offerLine(text(row), secondary)
        row.gain = offerLine(text(row), t.face("ForeverFlipOffer", 12, c.white, ""))
        row.cost = offerLine(text(row), secondary)
    else
        local font = UI.theme.face("ForeverFlipSellStack", 12, UI.theme.rgb.white, "")
        row.value = text(row)
        row.value:SetJustifyH("RIGHT")
        row.text:SetFontObject(font)
        row.value:SetFontObject(font)
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 10, 0)
        row.value:SetPoint("RIGHT", row, "RIGHT", -10, 0)
        row.text:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
    end
    return row
end

-- The sale goes in paced batches (Trade.stepVendor), which prints what really sold at the end.
local function sellAll()
    F.Trade.sellAllToVendor()
    UI.merchant(true)
end

-- Gear goes the same paced way: the chat says what really sold once the sale ends (Trade).
local function sellGear()
    F.Trade.sellUnusableGear()
    UI.merchant(true)
end

-- Forever Flip's own merchant window
-- A window of ours on UIParent, as the auction house has: the merchant's goods, the buyback list and
-- the Forever Flip page (what to sell here, what to buy here for the auction house). Nothing is put
-- into the game's stock list. Its frame stays shown, as hiding it ends the talk with the
-- merchant: while our window is open it is see-through and shrunk to a point; the header's Game
-- window button gives it back as it was, with a small button beside it to come back. Every visit
-- opens on our window.
UI.merchantWin = MW
local GOODS_PER_PAGE, GOODS_ROW, GOODS_TOP = 10, 80, 10
local GOODS_ICON, GOODS_PAD, GOODS_GAP = 30, 8, 10
local GOODS_WIDTH = WIN_W / 2 - INSET - 4 - 2 * GOODS_PAD - GOODS_ICON - GOODS_GAP
local BUYBACK_ROWS = 12

local function th()
    return UI.theme
end

-- The game's frame out of sight, or back as it was. Only the widget API: alpha, scale, mouse, anchor.
local nativeHidden, nativeAlpha, nativeMouse, nativePoints
-- The game sizes the merchant's tabs to their captions. Measured while the frame was shrunk, a
-- caption reads a thousand times too wide: MerchantFrameTab1 came back 14,186 pixels wide, a bar
-- across the screen. The widths read before shrinking go back with the size.
local nativeTabs
local function tabFrames()
    local tabs = {}
    for i = 1, 4 do
        local tab = _G["MerchantFrameTab" .. i]
        if tab and tab.GetWidth and tab.SetWidth then
            tabs[#tabs + 1] = tab
        end
    end
    return tabs
end
local function readTabs()
    local widths = {}
    for _, tab in ipairs(tabFrames()) do
        local ok, width = pcall(tab.GetWidth, tab)
        if ok and type(width) == "number" and width > 0 and width < 1000 then
            widths[tab] = width
        end
    end
    return widths
end
local function restoreTabs(widths)
    for _, tab in ipairs(tabFrames()) do
        local ok, width = pcall(tab.GetWidth, tab)
        local saved = widths and widths[tab]
        if ok and type(width) == "number" and width >= 1000 then
            pcall(tab.SetWidth, tab, saved or 115)
        end
    end
end
-- The game's panel layout anchors its frames with offsets divided by their scale. Laid out again
-- while the frame was shrunk, its offsets grew a thousandfold and Game window showed it far off
-- screen. The anchor read before shrinking goes back with the size.
local function readPoints(m)
    if not (m.GetNumPoints and m.GetPoint) then
        return nil
    end
    local ok, n = pcall(m.GetNumPoints, m)
    if not ok or type(n) ~= "number" or n < 1 then
        return nil
    end
    local points = {}
    for i = 1, n do
        local point, rel, relPoint, x, y = m:GetPoint(i)
        if not point then
            return nil
        end
        points[i] = { point, rel, relPoint, x or 0, y or 0 }
    end
    return points
end
-- Where the game's panel layout puts a left-hand panel such as the merchant's.
local PANEL_SPOT = { "TOPLEFT", nil, "TOPLEFT", 16, -116 }
-- An anchor taken while the frame was shrunk has offsets a thousand times too large: no screen is
-- 5000 pixels away, so such an anchor is not the one the player saw.
local function sanePoints(points)
    for _, p in ipairs(points or {}) do
        if math.abs(p[4] or 0) > 5000 or math.abs(p[5] or 0) > 5000 then
            return nil
        end
    end
    return points
end
-- The frame's edges against the screen's: false only when they are known to lie outside it.
local function onScreen(m)
    local left, top = m.GetLeft and m:GetLeft(), m.GetTop and m:GetTop()
    local width, height =
        UIParent and UIParent.GetWidth and UIParent:GetWidth(), UIParent and UIParent.GetHeight and UIParent:GetHeight()
    if type(left) ~= "number" or type(top) ~= "number" or type(width) ~= "number" or type(height) ~= "number" then
        return true
    end
    return left > -100 and left < width - 50 and top > 50 and top < height + 100
end
local function restorePoints(m, points)
    if not m.ClearAllPoints or not m.SetPoint then
        return
    end
    -- The anchor read when the merchant opened can be missing (the layout had not run yet) or
    -- already shrunk: Game window then hid our window and showed the game's far off screen.
    points = sanePoints(points)
    if points then
        pcall(m.ClearAllPoints, m)
        for _, p in ipairs(points) do
            pcall(m.SetPoint, m, p[1], p[2] or UIParent, p[3] or p[1], p[4], p[5])
        end
    end
    local current = sanePoints(readPoints(m))
    if not points and current and onScreen(m) then
        return
    end
    if not current or not onScreen(m) then
        pcall(m.ClearAllPoints, m)
        pcall(m.SetPoint, m, PANEL_SPOT[1], UIParent, PANEL_SPOT[3], PANEL_SPOT[4], PANEL_SPOT[5])
    end
end
-- Out of sight without shrinking: fully transparent, its mouse off, parked off the left edge of the
-- screen at its own size. A shrunk frame (scale 0.001) had the game measure its tab captions and
-- price lines a thousand times too wide, so Game window showed a bar across the screen, tabs on
-- top of each other and no prices. The panel layout puts the frame back on screen when another
-- panel opens; the hook parks it again while ours is in front.
local nativeClamped, parking, parkHooked
local function park(m)
    parking = true
    pcall(m.ClearAllPoints, m)
    pcall(m.SetPoint, m, "TOPRIGHT", UIParent, "TOPLEFT", -4000, 0)
    parking = false
end
local function hideNative(hide)
    local m = MerchantFrame
    -- Retail frames may be userdata while the test harness uses tables.  The
    -- widget methods are the contract we need, so do not reject a real frame
    -- solely because of its Lua type.
    if not m or not m.SetAlpha then
        return
    end
    if hide then
        if not nativeHidden then
            nativeAlpha = tonumber((m.GetAlpha and m:GetAlpha())) or 1
            nativeMouse = true
            if m.IsMouseEnabled then
                nativeMouse = m:IsMouseEnabled() ~= false
            end
            nativeClamped = m.IsClampedToScreen and m:IsClampedToScreen() and true or false
            nativePoints = readPoints(m)
            nativeTabs = readTabs()
            nativeHidden = true
        end
        if not parkHooked and hooksecurefunc and type(_G.UpdateUIPanelPositions) == "function" then
            parkHooked = true
            pcall(hooksecurefunc, "UpdateUIPanelPositions", function()
                local frame = MerchantFrame
                if nativeHidden and not parking and frame and frame:IsShown() then
                    park(frame)
                end
            end)
        end
        -- A frame left shrunk by an earlier version of this code gets its size back first.
        if m.GetScale and m.SetScale and (tonumber((m:GetScale())) or 1) < 0.3 then
            m:SetScale(1)
        end
        m:SetAlpha(0)
        if m.EnableMouse then
            pcall(m.EnableMouse, m, false)
        end
        if m.SetClampedToScreen then
            pcall(m.SetClampedToScreen, m, false)
        end
        park(m)
    elseif nativeHidden then
        nativeHidden = nil
        -- A value read while the game's frame faded in would give it back invisible: Game window
        -- then showed nothing. Only a visible alpha returns.
        m:SetAlpha(nativeAlpha and nativeAlpha >= 0.5 and nativeAlpha or 1)
        if m.SetClampedToScreen then
            pcall(m.SetClampedToScreen, m, nativeClamped)
        end
        restorePoints(m, nativePoints)
        nativePoints = nil
        restoreTabs(nativeTabs)
        nativeTabs = nil
        if m.EnableMouse then
            pcall(m.EnableMouse, m, nativeMouse)
        end
    end
end

local function merchantOpen()
    return MerchantFrame and MerchantFrame:IsShown() and true or false
end

-- The quantity picker and purchase prompts live on UIParent, so shrinking
-- MerchantFrame leaves them active. Its own helper checks the picker owner
-- and leaves a bag split alone. Never accept a purchase on the way back.
local function cancelNativeActions()
    if MerchantFrame_CloseStackSplitFrame then
        pcall(MerchantFrame_CloseStackSplitFrame)
    end
    if StaticPopup_Hide then
        pcall(StaticPopup_Hide, "CONFIRM_PURCHASE_TOKEN_ITEM")
        pcall(StaticPopup_Hide, "CONFIRM_PURCHASE_NONREFUNDABLE_ITEM")
        pcall(StaticPopup_Hide, "CONFIRM_HIGH_COST_ITEM")
        pcall(StaticPopup_Hide, "CONFIRM_PURCHASE_ITEM_DELAYED")
    end
    -- The repair button toggles the mode. Older clients implement its
    -- handler inline, without the global function.
    if not InRepairMode then
        return
    end
    local ok, repairing = pcall(InRepairMode)
    if not ok or not repairing then
        return
    end
    if MerchantRepairItemButton_OnClick then
        pcall(MerchantRepairItemButton_OnClick)
    elseif HideRepairCursor and pcall(HideRepairCursor) and MerchantFrame.UnregisterEvent then
        pcall(MerchantFrame.UnregisterEvent, MerchantFrame, "PLAYER_MONEY")
    end
end

-- A wrapping FontString grows equally above and below its centre anchor.
-- Use individual baselines so the name can never grow over a price.
local function stockLine(row, font)
    local fs = text(row)
    fs:SetFontObject(font)
    fs:SetJustifyH("LEFT")
    fs:SetWidth(GOODS_WIDTH)
    fs:SetWordWrap(false)
    return fs
end

-- A row of goods or buyback: icon, name in its quality's colour, price and count; a click buys.
local function goodsRow(parent, index)
    local C = th().rgb
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(GOODS_ROW - 6)
    if r.RegisterForClicks then
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    th().surface(r, C.panel, C.line)
    -- Alternate rows use the same quiet grey as the rest of the window. It
    -- keeps a long merchant page readable without adding another border or
    -- changing the native item's hit target.
    if index and index % 2 == 0 then
        local stripe = th().rect(r, "BACKGROUND", -6, C.grayB, 0.18)
        stripe:SetAllPoints()
        r.ffStripe = stripe
    end
    local hover = th().rect(r, "HIGHLIGHT", 0, C.white, 0.05)
    hover:SetAllPoints()
    r.icon = itemIcon(r, GOODS_ICON, GOODS_PAD)
    r.count = text(r, "NumberFontNormal")
    r.count:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", -1, 1)
    local title = th().face("ForeverFlipGoodsName", 13, C.white, "")
    local price = th().face("ForeverFlipGoodsPrice", 12, C.soft, "")
    r.name, r.nameMore = stockLine(r, title), stockLine(r, title)
    r.price, r.priceMore = stockLine(r, price), stockLine(r, price)
    r:SetScript("OnEnter", itemTip)
    r:SetScript("OnLeave", leaveItem)
    r:Hide()
    return r
end

local function qualityColor(row, link)
    local id = tonumber(link and link:match("item:(%d+)"))
    local quality = id and select(3, U.itemInfo(id))
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    local r, g, b = color and color.r or 1, color and color.g or 1, color and color.b or 1
    row.name:SetTextColor(r, g, b)
    row.nameMore:SetTextColor(r, g, b)
end

local function fitsLine(fs, value, room)
    fs:SetText(value)
    local width = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
    return not U.finite(width) or width <= room
end

local function splitName(fs, name, room)
    if fitsLine(fs, name, room) then
        return
    end
    -- Split at a word boundary. Never slice a translated character.
    local first
    for at, word in name:gmatch("()(%S+)") do
        local nextLine = name:sub(1, at + #word - 1)
        if first and not fitsLine(fs, nextLine, room) then
            fs:SetText(first)
            return name:sub(at)
        end
        first = nextLine
    end
end

local function join(a, b)
    if a == "" then
        return b
    end
    return b == "" and a or (a .. "  " .. b)
end

local function stockText(r, g, buyback)
    local name = g.name or "?"
    local money = (buyback or g.price > 0) and U.noteMoney(g.price) or ""
    local currency = not buyback and g.extended and (UI.C.soft .. L("special currency") .. "|r") or ""
    local left = not buyback and g.available >= 0 and (UI.C.dim .. string.format(L("%d left"), g.available) .. "|r")
        or ""
    -- What the bags, bank and mail already hold of it, which the game's window does not say.
    local id = tonumber(g.link and g.link:match("item:(%d+)"))
    local held = not buyback and id and F.Crafting.have(id) or 0
    if held > 0 then
        left = join(left, UI.C.dim .. string.format(L("you have %d"), held) .. "|r")
    end
    local last = rawget(r, "stock")
    if
        last
        and last.name == name
        and last.money == money
        and last.currency == currency
        and last.left == left
        and last.size == th().textDelta
    then
        return
    end
    r.stock = { name = name, money = money, currency = currency, left = left, size = th().textDelta }
    local width = WIN_W - 2 * (INSET + GOODS_PAD) - GOODS_ICON - GOODS_GAP

    local extra
    local price = join(join(money, currency), left)
    -- A long translated price or name can use a second line without crossing over.
    local priceWidth = math.floor(width * 0.46)
    local nameWidth = width - priceWidth - 12
    local more = splitName(r.name, name, nameWidth)
    if not fitsLine(r.price, price, priceWidth) then
        if currency ~= "" and fitsLine(r.price, join(money, left), priceWidth) then
            extra = currency
        elseif left ~= "" then
            r.price:SetText(money)
            extra = join(currency, left)
        end
    end
    r.nameMore:SetText(more or "")
    r.priceMore:SetText(extra or "")
    for _, fs in ipairs({ r.name, r.nameMore, r.price, r.priceMore }) do
        local right = fs == r.price or fs == r.priceMore
        fs:SetWidth(right and priceWidth or nameWidth)
        fs:SetJustifyH(right and "RIGHT" or "LEFT")
        local shown = (fs:GetText() or "") ~= ""
        fs:SetShown(shown)
        if shown then
            fs:ClearAllPoints()
            if right then
                fs:SetPoint("RIGHT", r, "RIGHT", -GOODS_PAD, fs == r.priceMore and -7 or extra and 8 or 0)
            else
                local y = fs == r.nameMore and -7 or more and 8 or 0
                fs:SetPoint("LEFT", r.icon, "RIGHT", GOODS_GAP, y)
            end
        end
    end
end

local function canBuyGoods(g)
    -- Merchants report -1 for unlimited stock and 0 for a sold-out item.
    return g and g.purchasable ~= false and g.available ~= 0
end

-- A merchant may reuse a slot or update a price before MERCHANT_UPDATE.
-- Availability can change without changing the offer and is checked live.
local function sameGoods(row, index, item)
    return item
        and rawget(row, "goods") == index
        and rawget(row, "link") == item.link
        and row.stock.name == item.name
        and row.goodsStack == item.stack
        and row.goodsPrice == item.price
        and row.extended == item.extended
end

-- A click on goods buys one; with Shift a full stack. A chat-link click puts the link in the chat.
local function goodsClick(self)
    if IsModifiedClick and IsModifiedClick("CHATLINK") and rawget(self, "link") then
        F.Compat.insertLink(self.link)
        return
    end
    local i = rawget(self, "goods")
    if not i or not merchantOpen() then
        return
    end
    local g = i <= F.Compat.merchantCount() and F.Compat.merchantGoods(i)
    if not sameGoods(self, i, g) then
        UI.merchant(true)
        return
    end
    if not canBuyGoods(g) then
        return
    end
    local qty = math.max(1, math.floor(tonumber(MW.amount and MW.amount:GetText()) or 1))
    if IsShiftKeyDown and IsShiftKeyDown() then
        local id = tonumber(g.link and g.link:match("item:(%d+)"))
        local most = id and select(8, U.itemInfo(id))
        qty = math.max(1, tonumber(most) or 1)
    end
    if g.available > 0 then
        qty = math.min(qty, g.available)
    end
    F.Compat.merchantBuy(i, qty)
end

local function sameBuyback(row, item)
    return item
        and rawget(row, "buyback")
        and rawget(row, "link") == item.link
        and row.stock.name == item.name
        and row.buybackStack == item.stack
        and row.buybackPrice == item.price
end

local function buybackClick(self)
    if IsModifiedClick and IsModifiedClick("CHATLINK") and rawget(self, "link") then
        F.Compat.insertLink(self.link)
        return
    end
    -- Selling another item shifts the buyback slots even before MERCHANT_UPDATE.
    local i = rawget(self, "buyback")
    if not i or not merchantOpen() then
        return
    end
    if i > F.Compat.buybackCount() or not sameBuyback(self, F.Compat.buybackGoods(i)) then
        UI.merchant(true)
        return
    end
    F.Compat.buyback(i)
end

local function grid(page, count, onClick)
    local list = {}
    for i = 1, count do
        local r = goodsRow(page, i)
        r:SetScript("OnClick", onClick)
        list[i] = r
    end
    return list
end

-- One column: the narrow window has room for a name, a price and the count held on one row.
local function arrangeStock(page, list, count)
    if count == 0 then
        return
    end
    local top = GOODS_TOP
    local reserve = list == MW.goods and 42 or 4
    local room = WIN_H - FOOT - MW.headerHeight - TABS - top - reserve
    local pitch = math.min(56, math.floor(room / #list))
    local step = pitch - 2
    for i = 1, count do
        local r = list[i]
        if rawget(r, "stockTop") ~= top or rawget(r, "stockStep") ~= step then
            r.stockTop, r.stockStep, r.wideStock = top, step, true
            r:SetHeight(step - 2)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", page, "TOPLEFT", INSET, -top)
            r:SetPoint("TOPRIGHT", page, "TOPRIGHT", -INSET, -top)
        end
        top = top + pitch
    end
end

function MW.page(key)
    MW.view = key
    for k, page in pairs(MW.pages) do
        page:SetShown(k == key)
    end
    for k, tab in pairs(MW.tabs) do
        tab:select(k == key)
    end
    UI.merchant(true)
end

local function merchantName(name)
    local T = th()
    if F.Compat.secret(name) then
        name = L("Merchant")
    end
    if MW.npcName == name and MW.tabSize == T.textDelta then
        return
    end
    MW.npcName, MW.tabSize = name, T.textDelta
    -- Compact padding leaves room for the merchant's name when the tab
    -- text gets larger. Keep the tab icon aligned with its caption.
    for key, tab in pairs(MW.tabs) do
        local metrics = T.metrics.header
        local prefix = key == "codex" and metrics.mark + metrics.space or 0
        local width = tonumber((tab.label:GetStringWidth())) or 60
        tab:SetWidth(width + prefix + 22)
        tab.label:ClearAllPoints()
        tab.label:SetPoint("LEFT", tab, "LEFT", 11 + prefix, 1)
    end
    local function place(fs, y)
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", MW.head, "LEFT", 55, y)
        fs:SetPoint("RIGHT", MW.game, "LEFT", -8, y - 1)
    end
    place(MW.name, 7)
    local room = MW.name:GetWidth()
    local more = splitName(MW.name, name, U.finite(room) and room > 0 and room or 120)
    if more then
        place(MW.name, 18)
    end
    place(MW.nameMore, 0)
    MW.nameMore:SetText(more or "")
    MW.nameMore:SetShown(more ~= nil)
    place(MW.tag, more and -17 or -10)
    -- Let a wrapped NPC name use the taller header without changing the
    -- window or rescaling the artwork underneath the tabs.
    local height = more and TALL_HEAD or HEAD
    if MW.headerHeight ~= height then
        MW.headerHeight = height
        MW.head:SetHeight(height)
    end
end

local function buildWindow()
    local T, C = th(), th().rgb
    local W = UI.win
    local win = CreateFrame("Frame", "ForeverFlipMerchant", UIParent)
    MW.frame = win
    -- Keep the replacement above the native merchant frame.  The native frame
    -- is faded and shrunk while this one is open, but some clients still draw
    -- its chrome on the medium strata for one frame after MERCHANT_SHOW.
    win:SetFrameStrata("DIALOG")
    if win.SetToplevel then
        win:SetToplevel(true)
    end
    win:SetMovable(true)
    win:EnableMouse(true)
    win:SetSize(WIN_W, WIN_H)
    UI.scaleWindow(win, WIN_W, WIN_H)
    local at = F.db and F.db.settings and F.db.settings.merchantPos
    if type(at) == "table" and type(at[3]) == "number" and type(at[4]) == "number" then
        win:SetPoint(at[1], UIParent, at[2], at[3], at[4])
    else
        win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -110)
    end
    -- The main window's frame: fill, hatch, light, outline and the two cut corners (top left,
    -- bottom right).
    T.box(win, "BACKGROUND", -8, "window")
    win:Hide()
    -- Escape closes it, and with it the talk with the merchant.
    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "ForeverFlipMerchant")
    end
    win:SetScript("OnHide", function()
        -- Alt+Z hides UIParent and triggers this handler on a still-open window.
        if not win:IsShown() and not MW.switching and merchantOpen() then
            F.Compat.closeMerchant()
        end
    end)

    local head = CreateFrame("Frame", nil, win)
    head:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
    head:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, 0)
    head:SetHeight(HEAD)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function()
        win:StartMoving()
    end)
    head:SetScript("OnDragStop", function()
        win:StopMovingOrSizing()
        local point, _, relPoint, x, y = win:GetPoint(1)
        if point and x and y and F.db and F.db.settings then
            F.db.settings.merchantPos = { point, relPoint or point, math.floor(x + 0.5), math.floor(y + 0.5) }
        end
    end)
    MW.head = head
    local rule = T.rect(head, "ARTWORK", 0, C.line)
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 1, 0)
    rule:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", -1, 0)
    local emblem = head:CreateTexture(nil, "OVERLAY")
    emblem:SetTexture("Interface\\AddOns\\ForeverFlip\\Media\\Logo", nil, nil, "TRILINEAR")
    emblem:SetSize(30, 30)
    emblem:SetPoint("LEFT", head, "LEFT", 16, 0)
    MW.name, MW.nameMore = head:CreateFontString(nil, "OVERLAY"), head:CreateFontString(nil, "OVERLAY")
    for _, fs in ipairs({ MW.name, MW.nameMore }) do
        fs:SetFontObject(T.face("ForeverFlipMerchantName", 14, C.white) or GameFontHighlight)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
    end
    local tag = head:CreateFontString(nil, "OVERLAY")
    tag:SetFontObject(T.mono("ForeverFlipTagline", 9, C.muted) or GameFontDisableSmall)
    tag:SetText(L("MERCHANT"))
    tag:SetJustifyH("LEFT")
    tag:SetWordWrap(false)
    MW.tag = tag

    local strip = CreateFrame("Frame", nil, win)
    strip:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    strip:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, 0)
    strip:SetHeight(TABS)
    local stripRule = T.rect(strip, "ARTWORK", 0, C.line)
    stripRule:SetHeight(1)
    stripRule:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", 1, 0)
    stripRule:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", -1, 0)
    MW.strip = strip
    MW.tabs, MW.pages = {}, {}
    for _, t in ipairs({ { "goods", "Merchant" }, { "buyback", "Buyback" }, { "codex", "Forever Flip" } }) do
        local key = t[1]
        local b = W.headerTab(strip, key, t[2], function()
            MW.page(key)
        end, true)
        MW.tabs[key] = b
        local page = CreateFrame("Frame", nil, win)
        page:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, 0)
        page:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, FOOT)
        page:Hide()
        MW.pages[key] = page
    end

    local close = W.squareButton(head, "control-close", nil, function()
        MW.switching = true
        win:Hide()
        MW.switching = nil
        F.Compat.closeMerchant()
    end)
    close:SetPoint("RIGHT", head, "RIGHT", -12, 0)
    -- Switch presentation only. Hiding MerchantFrame itself would end
    -- the conversation and invalidate the merchant item indices.
    MW.back = button(MerchantFrame, "Forever Flip", 128, function()
        if not MW.native or not merchantOpen() then
            return
        end
        cancelNativeActions()
        MW.back:Hide()
        MW.native = nil
        hideNative(true)
        win:Show()
        UI.merchant(true)
    end)
    MW.back:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 6, -6)
    MW.back:SetClampedToScreen(true)
    MW.back:Hide()
    local game = W.squareButton(head, "store", "Game window: the merchant's own window", function()
        if not MW.opened or not merchantOpen() then
            return
        end
        if GameTooltip then
            GameTooltip:Hide()
        end
        MW.native, MW.switching = true, true
        win:Hide()
        MW.switching = nil
        hideNative(false)
        MW.back:Show()
    end)
    game:SetPoint("RIGHT", close, "LEFT", -8, 0)
    MW.close, MW.game = close, game
    -- The tabs run from the left of their row, whatever their captions measure.
    local left
    for _, key in ipairs({ "goods", "buyback", "codex" }) do
        local b = MW.tabs[key]
        b:ClearAllPoints()
        if left then
            b:SetPoint("TOPLEFT", left, "TOPRIGHT", 2, 0)
        else
            b:SetPoint("TOPLEFT", strip, "TOPLEFT", INSET, 0)
        end
        b:SetHeight(TABS - 2)
        left = b
    end

    -- The footer keeps sale actions away from the tab hit areas.
    local foot = CreateFrame("Frame", nil, win)
    foot:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 0, 0)
    foot:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0)
    MW.foot = foot
    foot:SetHeight(FOOT)
    local footRule = T.rect(foot, "ARTWORK", 0, C.line)
    footRule:SetHeight(1)
    footRule:SetPoint("TOPLEFT", foot, "TOPLEFT", 1, 0)
    footRule:SetPoint("TOPRIGHT", foot, "TOPRIGHT", -1, 0)
    MW.money = foot:CreateFontString(nil, "OVERLAY")
    MW.money:SetFontObject(T.face("ForeverFlipPurse", 14, C.white) or GameFontHighlight)
    MW.money:SetPoint("RIGHT", foot, "RIGHT", -16, 0)
    MW.repair = button(foot, "Repair all", 160, function()
        F.Compat.repairAll()
        UI.merchant(true)
    end)
    MW.repair:SetPoint("LEFT", foot, "LEFT", 12, 0)
    local function money()
        MW.money:SetText(U.wallet(GetMoney and GetMoney() or 0))
    end
    foot:SetScript("OnShow", money)
    foot:SetScript("OnEvent", function()
        money()
        if win:IsShown() then
            UI.merchant(true)
        end
    end)
    if foot.RegisterEvent then
        foot:RegisterEvent("PLAYER_MONEY")
        foot:RegisterEvent("MERCHANT_UPDATE")
    end
    MW.updateMoney = money

    -- The goods, ten to a page as in the game's window.
    local goods = MW.pages.goods
    MW.goods = grid(goods, GOODS_PER_PAGE, goodsClick)
    MW.goodsPage = 1
    MW.prev = button(goods, "<", 34, function()
        MW.goodsPage = math.max(1, MW.goodsPage - 1)
        UI.merchant(true)
    end)
    MW.prev:SetSize(32, 28)
    MW.next = button(goods, ">", 34, function()
        MW.goodsPage = MW.goodsPage + 1
        UI.merchant(true)
    end)
    MW.next:SetSize(32, 28)
    MW.pageText = text(goods, "GameFontHighlightSmall")
    MW.pageText:SetFontObject(T.face("ForeverFlipGoodsPager", 12, C.soft, ""))
    MW.prev:SetPoint("RIGHT", MW.pageText, "LEFT", -12, 0)
    MW.next:SetPoint("LEFT", MW.pageText, "RIGHT", 12, 0)
    -- How many a click buys (the game asks in a picker after a Shift-click); Shift still buys a stack.
    MW.amount = S.editbox(goods, 44)
    MW.amount:SetNumeric(true)
    MW.amount:SetMaxLetters(3)
    MW.amount:SetJustifyH("RIGHT")
    MW.amount:SetText("1")
    MW.amount:SetPoint("RIGHT", goods, "BOTTOMRIGHT", -INSET, 24)
    MW.amountLabel = text(goods, "GameFontHighlightSmall")
    MW.amountLabel:SetFontObject(T.face("ForeverFlipGoodsAmount", 12, C.soft, ""))
    MW.amountLabel:SetText(L("A click buys"))
    MW.amountLabel:SetPoint("RIGHT", MW.amount, "LEFT", -8, 0)
    UI.tip(
        MW.amount,
        "A click buys",
        "How many a click on the goods buys. Shift-click buys a full stack.",
        "ANCHOR_TOP"
    )
    goods:EnableMouseWheel(true)
    goods:SetScript("OnMouseWheel", function(_, delta)
        MW.goodsPage = math.max(1, MW.goodsPage - delta)
        UI.merchant(true)
    end)

    local buyback = MW.pages.buyback
    MW.buyback = grid(buyback, BUYBACK_ROWS, buybackClick)
    MW.buybackEmpty = text(buyback, "GameFontDisable")
    MW.buybackEmpty:SetFontObject(T.face("ForeverFlipBuybackNote", 13, C.muted, ""))
    MW.buybackEmpty:SetPoint("CENTER", buyback, "CENTER", 0, 0)
    MW.buybackEmpty:SetWidth(WIN_W - 2 * INSET)
    MW.buybackEmpty:SetJustifyH("CENTER")
    MW.buybackEmpty:SetWordWrap(true)
    MW.buybackEmpty:SetText(L("Items you sell to this merchant can be bought back here."))
end

-- UI.merchantSelect(true) opens the Forever Flip page, (false) the goods.
-- Opens a tab of our merchant window by its key ("goods", "buyback", "codex").
function UI.merchantPage(key)
    if MW.frame and MW.pages[key] then
        MW.page(key)
    end
end

function UI.merchantSelect(on, closing)
    if not MW.frame then
        return
    end
    if closing then
        return
    end
    MW.page(on and "codex" or "goods")
end

local function createMerchantTab()
    buildWindow()
    local view = MW.pages.codex
    UI.merchantView = view
    UI.merchantTab = MW.tabs.codex

    -- The model's section titles: the emblem, then the name in spaced violet capitals.
    local function sectionTitle(fs, emblem, owner)
        local t = th()
        local font = t.strong("ForeverFlipMerchantSection", 11, t.rgb.word)
        if font then
            fs:SetFontObject(font)
        end
        -- The settings cards' heading: a line icon in the accent before the name.
        local mark = (owner or view):CreateTexture(nil, "OVERLAY")
        mark.ff = true
        t.asset(mark, "icon-" .. (emblem or "coins"))
        mark:SetSize(14, 14)
        mark:SetVertexColor(t.rgb.blue[1], t.rgb.blue[2], t.rgb.blue[3])
        mark:SetPoint("RIGHT", fs, "LEFT", -8, 0)
        fs.mark = mark
        local set = fs.SetText
        fs.SetText = function(self, value)
            return set(self, t.caps(value))
        end
    end
    -- Two cards as on the settings pages: a panel with its heading over a hairline, the rows in it.
    local function card()
        local c = CreateFrame("Frame", nil, view)
        th().box(c, "BACKGROUND", -6, "panel")
        local rule = th().rect(c, "BORDER", 0, th().rgb.line)
        rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", c, "TOPLEFT", 10, -CARD_HEAD)
        rule:SetPoint("TOPRIGHT", c, "TOPRIGHT", -10, -CARD_HEAD)
        return c
    end
    view.sellCard, view.buyCard = card(), card()
    local sellTitle = text(view.sellCard, "GameFontNormal")
    sellTitle:SetPoint("TOPLEFT", view, "TOPLEFT", PAD + 22, -6 - CARD_HEAD / 2 + 6)
    sectionTitle(sellTitle, "store", view.sellCard)
    sellTitle:SetText(L("Sell to this merchant"))
    -- The list (.mlist): a bordered panel, its rows striped every second one; the wheel scrolls it.
    view.sellList = CreateFrame("Frame", nil, view)
    view.sellList:SetPoint("TOPLEFT", view, "TOPLEFT", PAD, LIST_TOP)
    view.sellList:SetPoint("TOPRIGHT", view, "TOPRIGHT", -PAD, LIST_TOP)
    view.sellOffset = 0
    local function sellWheel(_, delta)
        view.sellOffset = math.max(0, (view.sellOffset or 0) - delta)
        UI.merchant(true)
    end
    view.sellWheel = sellWheel
    view.sellRows = {}
    for i = 1, MERCHANT_SELL_ROWS do
        local row = merchantRow(view.sellList, 0, false, 1)
        if row.EnableMouseWheel then
            row:EnableMouseWheel(true)
            row:SetScript("OnMouseWheel", sellWheel)
        end
        view.sellRows[i] = row
    end
    -- The two buttons share the width (.mbtns): gear the class cannot use, then Sell all.
    local half = (WIN_W - 2 * PAD - 8) / 2
    view.sellAll = button(view, "Sell all", half, sellAll)
    -- The one action of the section: violet, as the model's Sell all.
    if th().variant then
        th().variant(view.sellAll, "primary", true)
    end
    -- Gear the class cannot use: its own button (bound pieces are never on the list above).
    view.sellGear = button(view, "Sell gear I can't use", half, sellGear)
    for _, b in ipairs({ view.sellAll, view.sellGear }) do
        b.labelHeight = ACTION_HEIGHT
        b:SetSize(half, ACTION_HEIGHT)
    end
    view.sellNote = text(view, "GameFontDisableSmall")
    view.sellNote:SetJustifyH("LEFT")
    view.sellNote:SetWordWrap(true)
    view.sellNote:SetFontObject(UI.theme.face("ForeverFlipSellNote", 11, UI.theme.rgb.muted))
    view.divider = th().rect(view, "BACKGROUND", 0, th().rgb.line)
    view.divider:SetSize(WIN_W - 2 * PAD, 1)
    view.divider:Hide()
    local buyTitle = text(view.buyCard, "GameFontNormal")
    buyTitle:SetWordWrap(false)
    sectionTitle(buyTitle, "shopping-cart", view.buyCard)
    buyTitle:SetText(L("Buy here, sell on the auction house"))
    view.buyTitle = buyTitle
    view.rows = {}
    for i = 1, MERCHANT_BUY_ROWS do
        view.rows[i] = merchantRow(view, 0, i, PAD)
    end
    view.buyNote = text(view, "GameFontDisableSmall")
    view.buyNote:SetFontObject(th().face("ForeverFlipOfferNote", 12, th().rgb.muted, ""))
    view.buyNote:SetPoint("TOPLEFT", view.rows[1], "TOPLEFT", 0, -8)
    view.buyNote:SetPoint("TOPRIGHT", view.rows[1], "TOPRIGHT", 0, -8)
    UI.offerPanel = view -- the buy rows (UI.offerPanel.rows)
    -- More offers than rows: the mouse wheel over the buy list scrolls it.
    view.buyOffset = 0
    local function wheel(_, delta)
        view.buyOffset = math.max(0, (view.buyOffset or 0) - delta)
        UI.merchant(true)
    end
    for _, row in ipairs(view.rows) do
        if row.EnableMouseWheel then
            row:EnableMouseWheel(true)
            row:SetScript("OnMouseWheel", wheel)
        end
    end
    view.buyWheel = wheel
    -- The pager at the right of the title (.pager): a page of offers back or on.
    view.pager = {}
    for i, step in ipairs({ -1, 1 }) do
        local b = button(view, step < 0 and "<" or ">", 26, function()
            -- The last page can overlap its predecessor to keep all rows filled.
            -- Go back to the preceding page boundary, even after that short hop.
            local page = view.buyOffset / MERCHANT_BUY_ROWS
            local target = step < 0 and math.ceil(page) - 1 or math.floor(page) + 1
            view.buyOffset = math.max(0, target * MERCHANT_BUY_ROWS)
            UI.merchant(true)
        end)
        b.labelHeight = 22
        b:SetSize(28, 22)
        th().variant(b, "pager", true)
        view.pager[i] = b
    end
    arrangeOffers(view, (th().textDelta or 0) > 0)
    MW.frame.ffScaleChanged = function()
        -- Reuse the displayed counts and offsets. Scaling must not rescan the bags or merchant.
        if MW.frame:IsShown() then
            arrangeOffers(view, view.largeOffers)
        end
    end

    -- On the goods page, show the quick sale beside the repair and wallet.
    UI.merchantButton = button(MW.foot, "Sell to vendor", 90, sellAll)
    UI.merchantButton.smallLabel, UI.merchantButton.labelHeight = true, 22
    UI.merchantButton.fitWidth()
    UI.merchantButton:SetPoint("LEFT", MW.foot, "LEFT", 14, 0)
    UI.merchantButton:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Forever Flip", 1, 0.82, 0)
        if self.fullSale then
            GameTooltip:AddLine(self.fullSale, 1, 1, 1, true)
        end
        GameTooltip:AddLine(
            L(
                "Sells to this merchant the items worth more here than on the auction house. The list is on the Forever Flip tab."
            ),
            1,
            1,
            1,
            true
        )
        UI.tipShow(GameTooltip)
    end)
    UI.merchantButton:SetScript("OnLeave", function(self)
        if GameTooltip and GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end)
    UI.merchantButton:Hide()
end

local function refreshGoods()
    local n = F.Compat.merchantCount()
    local pages = math.max(1, math.ceil(n / GOODS_PER_PAGE))
    MW.goodsPage = math.max(1, math.min(MW.goodsPage or 1, pages))
    local first = (MW.goodsPage - 1) * GOODS_PER_PAGE
    local count = math.min(GOODS_PER_PAGE, n - first)
    for i, r in ipairs(MW.goods) do
        local index = first + i
        local g = index <= n and F.Compat.merchantGoods(index)
        local changed = not sameGoods(r, index, g)
        if g then
            r.goods, r.link = index, g.link
            r.goodsStack, r.goodsPrice, r.extended = g.stack, g.price, g.extended
            local id = tonumber(g.link and g.link:match("item:(%d+)"))
            r.icon:SetTexture(g.texture or icon(id or 0))
            if r.icon.SetVertexColor then
                if g.usable then
                    r.icon:SetVertexColor(1, 1, 1)
                else
                    r.icon:SetVertexColor(1, 0.48, 0.48)
                end
            end
            stockText(r, g, false)
            qualityColor(r, g.link)
            r.count:SetText(g.stack > 1 and g.stack or "")
            r:SetEnabled(canBuyGoods(g))
        else
            r.goods, r.link = nil, nil
            r.goodsStack, r.goodsPrice, r.extended = nil, nil, nil
        end
        displayRow(r, g, changed)
    end
    arrangeStock(MW.pages.goods, MW.goods, count)
    MW.pageText:ClearAllPoints()
    MW.pageText:SetPoint("CENTER", MW.pages.goods, "BOTTOMLEFT", 128, 24)
    MW.pageText:SetText(string.format(L("Page %d of %d"), MW.goodsPage, pages))
    MW.prev:SetEnabled(MW.goodsPage > 1)
    MW.next:SetEnabled(MW.goodsPage < pages)
end

local function refreshBuyback()
    local n = math.min(BUYBACK_ROWS, F.Compat.buybackCount())
    for i, r in ipairs(MW.buyback) do
        local g = i <= n and F.Compat.buybackGoods(i)
        local changed = not sameBuyback(r, g)
        if g then
            r.buyback, r.link = i, g.link
            r.buybackStack, r.buybackPrice = g.stack, g.price
            r.icon:SetTexture(g.link and icon(tonumber(g.link:match("item:(%d+)"))) or g.texture)
            stockText(r, g, true)
            qualityColor(r, g.link)
            r.count:SetText(g.stack > 1 and g.stack or "")
        else
            r.buyback, r.link = nil, nil
            r.buybackStack, r.buybackPrice = nil, nil
        end
        displayRow(r, g, changed)
    end
    arrangeStock(MW.pages.buyback, MW.buyback, n)
    MW.buybackEmpty:SetShown(n == 0)
end

function MW.refreshLayout()
    if not UI.merchantView or not MW.npcName or not MW.frame:IsShown() then
        return
    end
    merchantName(MW.npcName)
    arrangeOffers(UI.merchantView, (th().textDelta or 0) > 0)
    if MW.view == "goods" then
        refreshGoods()
    end
    if MW.view == "buyback" then
        refreshBuyback()
    end
end

function UI.merchantOffers(open)
    -- Part of the Forever Flip tab (UI.merchant).
    if open then
        UI.merchant(true)
    end
end

function UI.merchant(open)
    if not MerchantFrame then
        return
    end
    if not UI.merchantTab then
        createMerchantTab()
    end
    if not open then
        -- The merchant closed: our window and the way back go, the game's frame is as it was.
        MW.switching = true
        MW.frame:Hide()
        MW.switching = nil
        MW.back:Hide()
        MW.native = nil
        hideNative(false)
        UI.merchantButton:Hide()
        MW.opened = nil
        return
    end
    if MW.native then
        return
    end
    -- Each visit opens on our window, on the goods.
    if not MW.opened then
        MW.opened = true
        MW.goodsPage = 1
        UI.merchantView.buyOffset, UI.merchantView.sellOffset = 0, 0
        hideNative(true)
        MW.view = "goods"
        MW.frame:Show()
        if MW.frame.Raise then
            MW.frame:Raise()
        end
        for k, page in pairs(MW.pages) do
            page:SetShown(k == "goods")
        end
        for k, tab in pairs(MW.tabs) do
            tab:select(k == "goods")
        end
    end
    merchantName(UnitName and UnitName("npc") or L("Merchant"))
    MW.updateMoney()
    local cost = F.Compat.repairCost()
    MW.repair:SetShown(cost ~= nil)
    if cost then
        if MW.repair.tipCost ~= cost then
            UI.tip(MW.repair, "Repair all", U.money(cost), "ANCHOR_TOP")
            MW.repair.tipCost = cost
        end
        MW.repair:SetText(cost > 0 and (L("Repair all") .. ": " .. U.money(cost)) or L("Nothing to repair"))
        -- Ukrainian labels and large coin values can need more room than the
        -- default button. Fit it before placing the sell button beside it.
        if MW.repair.fitWidth then
            MW.repair.fitWidth()
        end
        MW.repair:SetEnabled(cost > 0 and (not GetMoney or GetMoney() >= cost))
    end
    refreshGoods()
    refreshBuyback()
    local gear = F.Trade.unusableGearList()
    -- One merchant sale at a time: while one goes, the gear button waits for it.
    local selling = F.Trade.sellingToVendor and F.Trade.sellingToVendor()
    local function busy(message)
        return selling and L("Selling...") or message
    end
    UI.merchantView.sellGear:SetText(
        busy(#gear > 0 and string.format(L("Gear I can't use (%d)"), #gear) or L("No unusable gear"))
    )
    UI.merchantView.sellGear:SetEnabled(#gear > 0 and not selling)
    -- Present the bags in inventory order without changing sale priority.
    local list = {}
    for i, stack in ipairs(F.Trade.vendorSellList()) do
        list[i] = stack
    end
    table.sort(list, function(a, b)
        if a.bag ~= b.bag then
            return (a.bag or 0) < (b.bag or 0)
        end
        return (a.slot or 0) < (b.slot or 0)
    end)
    local total = 0
    for _, v in ipairs(list) do
        total = total + v.price
    end
    -- Items a merchant does not buy, though the item data prices them: said on the page, since
    -- they drop out of the list without a word otherwise. Counted by the list's own bag read
    -- (T.vendorRefusedCount), so the merchant page scans the bags once.
    local refused = F.Trade.vendorRefusedCount or 0
    local view = UI.merchantView
    local offers = F.Merchant.offers()
    arrangeOffers(view, (th().textDelta or 0) > 0, #list, #offers, refused)
    if #list > 0 and MW.view == "goods" and MW.frame:IsShown() then
        local sell = UI.merchantButton
        local wallet = MW.money:GetStringWidth() or 0
        local room = WIN_W - math.max(100, wallet) - 16 - INSET - 12
        local repairWidth = cost ~= nil and MW.repair:GetSize() + 12 or 0
        sell.fullSale = string.format(L("Sell (%d): %s"), #list, U.money(total))
        sell:SetText(sell.fullSale)
        sell.fitWidth()
        if sell:GetSize() + repairWidth > room then
            sell:SetText(string.format(L("Sell (%d)"), #list))
            sell.fitWidth()
        end
        -- Keep the cost visible on hover when all three amounts won't fit.
        if repairWidth > 0 and sell:GetSize() + repairWidth > room then
            MW.repair:SetText(L("Repair all"))
            MW.repair.fitWidth()
            MW.repair:SetWidth(math.max(80, math.min(MW.repair:GetSize(), room - sell:GetSize() - 12)))
            MW.repair:fitLabel()
            repairWidth = MW.repair:GetSize() + 12
        end
        sell:ClearAllPoints()
        sell:SetPoint("LEFT", MW.foot, "LEFT", INSET + repairWidth, 0)
        sell:SetEnabled(not selling)
        sell:Show()
    else
        UI.merchantButton:Hide()
    end
    view.sellNote:ClearAllPoints()
    if #list == 0 then
        view.sellNote:SetPoint("TOPLEFT", view, "TOPLEFT", PAD, LIST_TOP - 8)
        view.sellNote:SetPoint("TOPRIGHT", view, "TOPRIGHT", -PAD, LIST_TOP - 8)
    elseif refused > 0 then
        -- Keep a full sale list readable even when some inventory cannot be sold.
        view.sellNote:SetPoint("BOTTOMLEFT", view, "BOTTOMLEFT", PAD, 4)
        view.sellNote:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -PAD, 4)
    end
    view.sellOffset = math.max(0, math.min(view.sellOffset or 0, #list - MERCHANT_SELL_ROWS))
    view.sellList:SetShown(#list > 0)
    for i, row in ipairs(view.sellRows) do
        local v = list[i + view.sellOffset]
        local changed = v and (row.bag ~= v.bag or row.slot ~= v.slot or rawget(row, "link") ~= v.link)
        if rawget(row, "filteredSurface") and rawget(row, "material") then
            for _, tex in ipairs(row.material) do
                tex:SetShown(v ~= nil)
            end
        end
        if v then
            row.icon:SetTexture(icon(v.id))
            row.bag, row.slot, row.link = v.bag, v.slot, v.link
            local name = v.link and v.link:gsub("|h%[(.-)%]|h", "|h%1|h") or (v.id and U.itemInfo(v.id)) or v.key
            -- The merchant list uses neutral labels. Keep the original link for hover.
            local label = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            row.text:SetText(label .. (v.count > 1 and (" x" .. v.count) or ""))
            row.value:SetText(U.tableMoney(v.price, true))
        end
        displayRow(row, v, changed)
    end
    if #list == 0 then
        view.sellNote:SetText(
            L("Nothing to sell here: no item in the bags is worth more to a merchant (hidden items are left out).")
        )
    else
        view.sellNote:SetText("")
    end
    if refused > 0 then
        local note = string.format(L("%d item(s) here are not bought by merchants and are left out."), refused)
        -- Retail's GetText gives nil for an empty string.
        local prev = view.sellNote:GetText() or ""
        view.sellNote:SetText(prev ~= "" and (prev .. " " .. note) or note)
    end
    view.sellAll:SetText(
        busy(#list > 0 and string.format(L("Sell all (%d): %s"), #list, U.plainMoney(total)) or L("Sell all"))
    )
    view.sellAll:SetEnabled(#list > 0 and not selling)
    view.buyOffset = math.max(0, math.min(view.buyOffset or 0, #offers - MERCHANT_BUY_ROWS))
    view.buyTitle:SetText(
        L("Buy here, sell on the auction house")
            .. (
                #offers > 0
                    and string.format(
                        " " .. UI.C.dim .. "(%d-%d / %d)|r",
                        view.buyOffset + 1,
                        math.min(#offers, view.buyOffset + MERCHANT_BUY_ROWS),
                        #offers
                    )
                or ""
            )
    )
    for i, row in ipairs(view.rows) do
        local o = offers[view.buyOffset + i]
        local changed = o and (row.index ~= o.index or rawget(row, "link") ~= o.link)
        if o then
            local id = tonumber(o.link and o.link:match("item:(%d+)"))
            row.icon:SetTexture(icon(id or 0))
            row.text:SetText(U.linkName(o.link) or o.name or "?")
            local dot = " " .. L("•") .. " "
            fitLine(
                row.prices,
                L("Vendor") .. " " .. U.noteMoney(o.unit) .. dot .. L("AH") .. " " .. U.noteMoney(o.exit),
                U.noteMoney(o.unit) .. " " .. UI.C.dim .. "->|r " .. U.noteMoney(o.exit)
            )
            -- The model's line is green throughout: the gain, "each" and the sales a day.
            local gain = "+" .. U.money(math.floor(o.each))
            local perDay = string.format("~%.1f/%s", o.perDay, L("day"))
            local sep = " " .. L("•") .. " "
            fitLine(
                row.gain,
                UI.C.good .. gain .. " " .. L("each") .. sep .. perDay .. "|r",
                UI.C.good .. gain .. sep .. perDay .. "|r"
            )
            row.cost:SetText(L("Cost") .. ": " .. U.noteMoney(math.ceil(o.unit * o.qty)))
            row.buy.offer = o
            row.index, row.link = o.index, o.link
            row.buy:SetText(L("Buy") .. " " .. o.qty)
            if row.buy.fitWidth then
                row.buy.fitWidth()
            end
        end
        displayRow(row, o, changed)
    end
    if #offers == 0 then
        view.buyNote:Show()
    else
        view.buyNote:Hide()
    end
    view.pager[1]:SetEnabled(view.buyOffset > 0)
    view.pager[2]:SetEnabled(view.buyOffset + MERCHANT_BUY_ROWS < #offers)
    view.buyNote:SetText(L("Nothing here sells for more on the auction house."))
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.fitLine = fitLine
