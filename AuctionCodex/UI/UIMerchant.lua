-- Auction Codex window: our own merchant window.
-- Moved from UI.lua as it was and loaded after it (AuctionCodex.toc); locals of the
-- earlier UI files come through UI.shared.
local UI = AuctionCodex.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local text = S.text
local button = S.button
local icon = S.icon

-- Merchant window ----------------------------------------------------------------------------------
-- The Auction Codex page of our merchant window: what to sell to this merchant (one button sells it
-- all) and what to buy here for the auction house. The goods page has a header button that sells the
-- same list at once.
local MERCHANT_SELL_ROWS, MERCHANT_BUY_ROWS = 5, 4
local MERCHANT_BUY_HEIGHT = 44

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

local function merchantRow(parent, y, withButton)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(withButton and 28 or 18)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, y)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -8, y)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(withButton and 22 or 16, withButton and 22 or 16)
    row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.text = text(row, "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(withButton and true or false)
    row.value = text(row, "GameFontHighlightSmall")
    row.value:SetJustifyH("RIGHT")
    if row.EnableMouse then
        row:EnableMouse(true)
    end
    row:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.bag and GameTooltip.SetBagItem then
            GameTooltip:SetBagItem(self.bag, self.slot)
        elseif self.index and GameTooltip.SetMerchantItem then
            GameTooltip:SetMerchantItem(self.index)
        elseif self.link and GameTooltip.SetHyperlink then
            GameTooltip:SetHyperlink(self.link)
        end
        UI.tipShow(GameTooltip)
    end)
    row:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    if withButton then
        row:SetHeight(MERCHANT_BUY_HEIGHT - 2)
        row.icon:SetSize(32, 32)
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", row, "LEFT", 2, 0)
        row.buy = button(row, "Buy", 74, function(self)
            local ok, why = F.Merchant.buy(self.offer)
            if not ok and why then
                F.Engine.notify(why)
            end
            UI.merchant(true)
        end)
        row.buy:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -2)
        row.cost = text(row, "GameFontHighlightSmall")
        row.cost:SetPoint("TOP", row.buy, "BOTTOM", 0, -2)
        row.text:ClearAllPoints()
        row.text:SetFontObject(UI.theme and UI.theme.fontObject("GameFontNormal") or GameFontNormal)
        row.text:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 1)
        row.text:SetPoint("RIGHT", row.buy, "LEFT", -6, 0)
        row.text:SetWordWrap(false)
        row.prices = text(row, "GameFontHighlightSmall")
        row.prices:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -1)
        row.prices:SetPoint("RIGHT", row.buy, "LEFT", -6, 0)
        row.prices:SetJustifyH("LEFT")
        row.prices:SetWordWrap(false)
        row.gain = text(row, "GameFontHighlightSmall")
        row.gain:SetPoint("TOPLEFT", row.prices, "BOTTOMLEFT", 0, -1)
        row.gain:SetPoint("RIGHT", row.buy, "LEFT", -6, 0)
        row.gain:SetJustifyH("LEFT")
        row.gain:SetWordWrap(false)
        local line = row:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 0.82, 0, 0.12)
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, -2)
        line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, -2)
    else
        row.value:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row.text:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
    end
    UI.theme.itemRim(row, row.icon)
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

-- Auction Codex's own merchant window ---------------------------------------------------------------
-- A window of ours on UIParent, as the auction house has: the merchant's goods, the buyback list and
-- the Auction Codex page (what to sell here, what to buy here for the auction house). Nothing is put
-- into the game's merchant frame. That frame stays shown, as hiding it ends the talk with the
-- merchant: while our window is open it is see-through and shrunk to a point; the header's Game
-- window button gives it back as it was, with a small button beside it to come back. Every visit
-- opens on our window.
local MW = {}
UI.merchantWin = MW
local WIN_W, WIN_H, HEAD = 600, 560, 56
local GOODS_PER_PAGE, GOODS_ROW = 10, 56
local BUYBACK_ROWS = 12

local function th()
    return UI.theme
end

-- The game's frame out of sight, or back as it was. Only the widget API: alpha, scale, mouse.
local nativeHidden, nativeScale
local function hideNative(hide)
    local m = MerchantFrame
    if type(m) ~= "table" then
        return
    end
    if hide then
        if not nativeHidden then
            nativeScale = tonumber((m.GetScale and m:GetScale())) or 1
            nativeHidden = true
        end
        m:SetAlpha(0)
        m:SetScale(0.001)
        if m.EnableMouse then
            pcall(m.EnableMouse, m, false)
        end
    elseif nativeHidden then
        nativeHidden = nil
        m:SetAlpha(1)
        m:SetScale(nativeScale or 1)
        if m.EnableMouse then
            pcall(m.EnableMouse, m, true)
        end
    end
end

local function merchantOpen()
    return MerchantFrame and MerchantFrame:IsShown() and true or false
end

-- A row of goods or buyback: icon, name in its quality's colour, price and count; a click buys.
local function goodsRow(parent)
    local C = th().rgb
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(GOODS_ROW - 6)
    if r.RegisterForClicks then
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    th().box(r, "BACKGROUND", 0, "tile")
    local hover = th().rect(r, "HIGHLIGHT", 0, C.white, 0.05)
    hover:SetAllPoints()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(36, 36)
    r.icon:SetPoint("LEFT", r, "LEFT", 7, 0)
    th().itemRim(r, r.icon)
    r.count = text(r, "NumberFontNormal")
    r.count:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", -1, 1)
    r.name = text(r, "GameFontHighlight")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 9, -2)
    r.name:SetPoint("RIGHT", r, "RIGHT", -8, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.price = text(r, "GameFontHighlightSmall")
    r.price:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 9, 2)
    r.price:SetPoint("RIGHT", r, "RIGHT", -8, 0)
    r.price:SetJustifyH("LEFT")
    r.price:SetWordWrap(false)
    r:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.goods and GameTooltip.SetMerchantItem then
            GameTooltip:SetMerchantItem(self.goods)
        elseif self.buyback and GameTooltip.SetBuybackItem then
            GameTooltip:SetBuybackItem(self.buyback)
        elseif self.link and GameTooltip.SetHyperlink then
            GameTooltip:SetHyperlink(self.link)
        end
        UI.tipShow(GameTooltip)
    end)
    r:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    r:Hide()
    return r
end

local function qualityColor(fs, link)
    local id = tonumber(link and link:match("item:(%d+)"))
    local quality = id and select(3, U.itemInfo(id))
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color then
        fs:SetTextColor(color.r, color.g, color.b)
    else
        fs:SetTextColor(1, 1, 1)
    end
end

-- A click on goods buys one; with Shift a full stack. A chat-link click puts the link in the chat.
local function goodsClick(self)
    if IsModifiedClick and IsModifiedClick("CHATLINK") and self.link then
        F.Compat.insertLink(self.link)
        return
    end
    local i = self.goods
    if not i then
        return
    end
    local qty = 1
    if IsShiftKeyDown and IsShiftKeyDown() then
        local id = tonumber(self.link and self.link:match("item:(%d+)"))
        local most = id and select(8, U.itemInfo(id))
        qty = math.max(1, tonumber(most) or 1)
        if self.available and self.available > 0 then
            qty = math.min(qty, self.available)
        end
    end
    F.Compat.merchantBuy(i, qty)
end

local function buybackClick(self)
    if IsModifiedClick and IsModifiedClick("CHATLINK") and self.link then
        F.Compat.insertLink(self.link)
        return
    end
    if self.buyback then
        F.Compat.buyback(self.buyback)
    end
end

local function grid(page, count, onClick)
    local list = {}
    for i = 1, count do
        local r = goodsRow(page)
        local col, line = (i - 1) % 2, math.floor((i - 1) / 2)
        r:SetPoint("TOPLEFT", page, col == 0 and "TOPLEFT" or "TOP", col == 0 and 14 or 5, -14 - line * GOODS_ROW)
        r:SetPoint("RIGHT", page, col == 0 and "CENTER" or "RIGHT", col == 0 and -5 or -14, 0)
        r:SetScript("OnClick", onClick)
        list[i] = r
    end
    return list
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

-- Our window away, the game's merchant window back, with the way back to ours beside it.
function MW.toGame()
    MW.switching = true
    MW.frame:Hide()
    MW.switching = nil
    hideNative(false)
    MW.back:Show()
end

function MW.toOurs()
    MW.back:Hide()
    hideNative(true)
    MW.frame:Show()
    UI.merchant(true)
end

local function buildWindow()
    local T, C = th(), th().rgb
    local W = UI.win
    local win = CreateFrame("Frame", "AuctionCodexMerchant", UIParent)
    MW.frame = win
    win:SetFrameStrata("MEDIUM")
    if win.SetToplevel then
        win:SetToplevel(true)
    end
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetSize(WIN_W, WIN_H)
    local at = F.db and F.db.settings and F.db.settings.merchantPos
    if type(at) == "table" and type(at[3]) == "number" and type(at[4]) == "number" then
        win:SetPoint(at[1], UIParent, at[2], at[3], at[4])
    else
        win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -110)
    end
    T.box(win, "BACKGROUND", -8, "window")
    win:Hide()
    -- Escape closes it, and with it the talk with the merchant.
    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "AuctionCodexMerchant")
    end
    win:SetScript("OnHide", function()
        if not MW.switching and merchantOpen() then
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
    emblem:SetTexture("Interface\\AddOns\\AuctionCodex\\Media\\Logo")
    emblem:SetSize(30, 30)
    emblem:SetPoint("LEFT", head, "LEFT", 16, 0)
    local name = head:CreateFontString(nil, "OVERLAY")
    name:SetFontObject(T.face("CodexMerchantName", 14, C.white) or GameFontHighlight)
    name:SetPoint("TOPLEFT", emblem, "TOPRIGHT", 9, -2)
    name:SetWidth(150)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    local tag = head:CreateFontString(nil, "OVERLAY")
    tag:SetFontObject(T.mono("CodexTagline", 9, C.muted) or GameFontDisableSmall)
    tag:SetText(L("MERCHANT"))
    tag:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
    MW.name = name

    MW.tabs, MW.pages = {}, {}
    local x = 210
    for _, t in ipairs({ { "goods", "Merchant" }, { "buyback", "Buyback" }, { "codex", "Auction Codex" } }) do
        local key = t[1]
        local b = W.headerTab(head, key, t[2], function()
            MW.page(key)
        end)
        b:SetPoint("TOPLEFT", head, "TOPLEFT", x, 0)
        x = x + (tonumber((b:GetWidth())) or 80) + 2
        MW.tabs[key] = b
        local page = CreateFrame("Frame", nil, win)
        page:SetPoint("TOPLEFT", win, "TOPLEFT", 0, -HEAD)
        page:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 44)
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
    local game = W.squareButton(head, "store", "Game window: the merchant's own window", function()
        MW.toGame()
    end)
    game:SetPoint("RIGHT", close, "LEFT", -8, 0)
    MW.close, MW.game = close, game
    -- The tabs end 10 before the window's buttons, whatever their captions measure.
    local right
    for _, key in ipairs({ "codex", "buyback", "goods" }) do
        local b = MW.tabs[key]
        b:ClearAllPoints()
        if right then
            b:SetPoint("TOPRIGHT", right, "TOPLEFT", -2, 0)
        else
            b:SetPoint("TOP", head, "TOP", 0, 0)
            b:SetPoint("RIGHT", game, "LEFT", -10, 0)
        end
        right = b
    end

    -- The foot: the player's gold on the right, repair on the left.
    local foot = CreateFrame("Frame", nil, win)
    foot:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 0, 0)
    foot:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0)
    foot:SetHeight(44)
    local footRule = T.rect(foot, "ARTWORK", 0, C.line)
    footRule:SetHeight(1)
    footRule:SetPoint("TOPLEFT", foot, "TOPLEFT", 1, 0)
    footRule:SetPoint("TOPRIGHT", foot, "TOPRIGHT", -1, 0)
    MW.money = foot:CreateFontString(nil, "OVERLAY")
    MW.money:SetFontObject(T.face("CodexPurse", 14, C.white) or GameFontHighlight)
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
    MW.prev:SetPoint("BOTTOMLEFT", goods, "BOTTOMLEFT", 14, 10)
    MW.next = button(goods, ">", 34, function()
        MW.goodsPage = MW.goodsPage + 1
        UI.merchant(true)
    end)
    MW.next:SetPoint("BOTTOMRIGHT", goods, "BOTTOMRIGHT", -14, 10)
    MW.pageText = text(goods, "GameFontHighlightSmall")
    MW.pageText:SetPoint("BOTTOM", goods, "BOTTOM", 0, 16)
    MW.hint = text(goods, "GameFontDisableSmall")
    MW.hint:SetPoint("BOTTOM", MW.pageText, "TOP", 0, 8)
    MW.hint:SetText(L("Click buys one, Shift-click a stack. Right-click an item in the bags to sell it."))
    goods:EnableMouseWheel(true)
    goods:SetScript("OnMouseWheel", function(_, delta)
        MW.goodsPage = math.max(1, MW.goodsPage - delta)
        UI.merchant(true)
    end)

    local buyback = MW.pages.buyback
    MW.buyback = grid(buyback, BUYBACK_ROWS, buybackClick)
    MW.buybackEmpty = text(buyback, "GameFontDisable")
    MW.buybackEmpty:SetPoint("CENTER", buyback, "CENTER", 0, 0)
    MW.buybackEmpty:SetText(L("Nothing sold here yet."))

    -- The way back from the game's window: a small button of ours over its top edge.
    local back = button(UIParent, "Auction Codex", 120, function()
        MW.toOurs()
    end)
    back:SetFrameStrata("DIALOG")
    back:SetPoint("BOTTOMRIGHT", MerchantFrame, "TOPRIGHT", 0, 2)
    back:Hide()
    MW.back = back
end

-- UI.merchantSelect(true) opens the Auction Codex page, (false) the goods.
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
    local function sectionTitle(fs)
        local t = th()
        local font = t.mono("CodexMerchantSection", 11, t.rgb.word)
        if font then
            fs:SetFontObject(font)
        end
        local mark = view:CreateTexture(nil, "OVERLAY")
        mark.codex = true
        mark:SetTexture("Interface\\AddOns\\AuctionCodex\\Media\\Logo")
        mark:SetSize(18, 18)
        mark:SetPoint("RIGHT", fs, "LEFT", -7, 0)
        local set = fs.SetText
        fs.SetText = function(self, value)
            return set(self, t.caps(value))
        end
    end
    local sellTitle = text(view, "GameFontNormal")
    sellTitle:SetPoint("TOPLEFT", view, "TOPLEFT", 41, -14)
    sectionTitle(sellTitle)
    sellTitle:SetText(L("Sell to this merchant"))
    view.sellRows = {}
    for i = 1, MERCHANT_SELL_ROWS do
        view.sellRows[i] = merchantRow(view, -34 - (i - 1) * 18, false)
    end
    local below = -40 - MERCHANT_SELL_ROWS * 18
    view.sellAll = button(view, "Sell all", 200, sellAll)
    view.sellAll:SetPoint("TOPRIGHT", view, "TOPRIGHT", -14, below)
    -- The one action of the section: violet, as the model's Sell all.
    if th().variant then
        th().variant(view.sellAll, "primary", true)
    end
    -- Gear the class cannot use: its own button (bound pieces are never on the list above).
    view.sellGear = button(view, "Sell gear I can't use", 180, sellGear)
    view.sellGear:SetPoint("TOPLEFT", view, "TOPLEFT", 14, below)
    view.sellNote = text(view, "GameFontDisableSmall")
    view.sellNote:SetJustifyH("LEFT")
    view.sellNote:SetWordWrap(true)
    local line = th().rect(view, "ARTWORK", 0, th().rgb.line)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", view, "TOPLEFT", 12, below - 32)
    line:SetPoint("TOPRIGHT", view, "TOPRIGHT", -12, below - 32)
    local buyTitle = text(view, "GameFontNormal")
    local buyTop = below - 42
    view.noteBelow = below
    buyTitle:SetPoint("TOPLEFT", view, "TOPLEFT", 41, buyTop)
    sectionTitle(buyTitle)
    buyTitle:SetText(L("Buy here, sell on the auction house"))
    view.buyTitle = buyTitle
    view.rows = {}
    for i = 1, MERCHANT_BUY_ROWS do
        view.rows[i] = merchantRow(view, buyTop - 22 - (i - 1) * MERCHANT_BUY_HEIGHT, true)
    end
    view.buyNote = text(view, "GameFontDisableSmall")
    view.buyNote:SetPoint("TOPLEFT", view, "TOPLEFT", 16, buyTop - 26)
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

    -- On the goods page the header has the quick sale: "Sell (14): 2700g", what it does on hover.
    UI.merchantButton = button(MW.head, "Sell to vendor", 90, sellAll)
    UI.merchantButton.smallLabel, UI.merchantButton.labelHeight = true, 22
    UI.merchantButton.fitWidth()
    UI.merchantButton:SetPoint("RIGHT", MW.game, "LEFT", -10, 0)
    UI.merchantButton:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Auction Codex", 1, 0.82, 0)
        GameTooltip:AddLine(
            L(
                "Sells to this merchant the items worth more here than on the auction house. The list is on the Auction Codex tab."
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
    for i, r in ipairs(MW.goods) do
        local index = first + i
        local g = index <= n and F.Compat.merchantGoods(index)
        if g then
            r.goods, r.link, r.available = index, g.link, g.available
            local id = tonumber(g.link and g.link:match("item:(%d+)"))
            r.icon:SetTexture(g.texture or icon(id or 0))
            if r.icon.SetVertexColor then
                if g.usable then
                    r.icon:SetVertexColor(1, 1, 1)
                else
                    r.icon:SetVertexColor(0.9, 0.25, 0.25)
                end
            end
            r.name:SetText(g.name or "?")
            qualityColor(r.name, g.link)
            r.count:SetText(g.stack > 1 and g.stack or "")
            local price = g.price > 0 and U.money(g.price) or ""
            if g.extended then
                price = price .. (price ~= "" and "  " or "") .. UI.C.soft .. L("special currency") .. "|r"
            end
            if g.available >= 0 then
                price = price .. "  " .. UI.C.dim .. string.format(L("%d left"), g.available) .. "|r"
            end
            r.price:SetText(price)
            r:SetEnabled(g.purchasable ~= false)
            r:Show()
        else
            r.goods, r.link = nil, nil
            r:Hide()
        end
    end
    MW.pageText:SetText(string.format(L("Page %d of %d"), MW.goodsPage, pages))
    MW.prev:SetEnabled(MW.goodsPage > 1)
    MW.next:SetEnabled(MW.goodsPage < pages)
end

local function refreshBuyback()
    local n = F.Compat.buybackCount()
    for i, r in ipairs(MW.buyback) do
        local g = i <= n and F.Compat.buybackGoods(i)
        if g then
            r.buyback, r.link = i, g.link
            r.icon:SetTexture(g.texture)
            r.name:SetText(g.name)
            qualityColor(r.name, g.link)
            r.count:SetText(g.stack > 1 and g.stack or "")
            r.price:SetText(U.money(g.price))
            r:Show()
        else
            r.buyback, r.link = nil, nil
            r:Hide()
        end
    end
    MW.buybackEmpty:SetShown(n == 0)
end

function UI.merchantOffers(open)
    -- Part of the Auction Codex tab (UI.merchant).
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
        hideNative(false)
        UI.merchantButton:Hide()
        MW.opened = nil
        return
    end
    -- Each visit opens on our window, on the goods.
    if not MW.opened then
        MW.opened = true
        MW.goodsPage = 1
        MW.back:Hide()
        hideNative(true)
        MW.view = "goods"
        MW.frame:Show()
        for k, page in pairs(MW.pages) do
            page:SetShown(k == "goods")
        end
        for k, tab in pairs(MW.tabs) do
            tab:select(k == "goods")
        end
    end
    MW.name:SetText(UnitName and UnitName("npc") or L("Merchant"))
    MW.updateMoney()
    local cost = F.Compat.repairCost()
    MW.repair:SetShown(cost ~= nil)
    if cost then
        MW.repair:SetText(cost > 0 and (L("Repair all") .. ": " .. U.money(cost)) or L("Nothing to repair"))
        MW.repair:SetEnabled(cost > 0 and (not GetMoney or GetMoney() >= cost))
    end
    refreshGoods()
    refreshBuyback()
    local gear = F.Trade.unusableGearList()
    -- One merchant sale at a time: while one goes, the gear button waits for it.
    local selling = F.Trade.sellingToVendor and F.Trade.sellingToVendor()
    local function busy(text)
        return selling and L("Selling...") or text
    end
    UI.merchantView.sellGear:SetText(
        busy(#gear > 0 and string.format(L("Gear I can't use (%d)"), #gear) or L("No unusable gear"))
    )
    UI.merchantView.sellGear:SetEnabled(#gear > 0 and not selling)
    local list = F.Trade.vendorSellList()
    local total = 0
    for _, v in ipairs(list) do
        total = total + v.price
    end
    -- Items a merchant does not buy, though the item data prices them: said on the page, since
    -- they drop out of the list without a word otherwise. Counted by the list's own bag read
    -- (T.vendorRefusedCount), so the merchant page scans the bags once.
    local refused = F.Trade.vendorRefusedCount or 0
    local view = UI.merchantView
    if #list > 0 and MW.view == "goods" and MW.frame:IsShown() then
        UI.merchantButton:SetText(string.format(L("Sell (%d): %s"), #list, U.money(total)))
        if UI.merchantButton.fitWidth then
            UI.merchantButton.fitWidth()
        end
        UI.merchantButton:Show()
    else
        UI.merchantButton:Hide()
    end
    view.sellNote:ClearAllPoints()
    if #list == 0 then
        view.sellNote:SetPoint("TOPLEFT", view, "TOPLEFT", 8, -30)
        view.sellNote:SetPoint("TOPRIGHT", view, "TOPRIGHT", -8, -30)
    end
    for i, row in ipairs(view.sellRows) do
        local v = list[i]
        if v then
            row.icon:SetTexture(icon(v.id))
            row.bag, row.slot = v.bag, v.slot
            local name = v.link and v.link:gsub("|h%[(.-)%]|h", "|h%1|h") or (v.id and U.itemInfo(v.id)) or v.key
            row.text:SetText(name .. (v.count > 1 and (" x" .. v.count) or ""))
            row.value:SetText(U.money(v.price))
            row:Show()
        else
            row:Hide()
        end
    end
    if #list == 0 then
        view.sellNote:SetText(
            L(
                "Nothing to sell here: no item in the bags is worth more to a merchant (hidden items and items with a keep rule are left out)."
            )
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
        busy(#list > 0 and string.format(L("Sell all (%d): %s"), #list, U.money(total)) or L("Sell all"))
    )
    view.sellAll:SetEnabled(#list > 0 and not selling)
    local offers = F.Merchant.offers()
    view.buyOffset = math.max(0, math.min(view.buyOffset or 0, #offers - MERCHANT_BUY_ROWS))
    view.buyTitle:SetText(
        L("Buy here, sell on the auction house")
            .. (
                #offers > MERCHANT_BUY_ROWS
                    and string.format(
                        " " .. UI.C.dim .. "(%d-%d / %d)|r",
                        view.buyOffset + 1,
                        view.buyOffset + MERCHANT_BUY_ROWS,
                        #offers
                    )
                or ""
            )
    )
    for i, row in ipairs(view.rows) do
        local o = offers[view.buyOffset + i]
        if o then
            local id = tonumber(o.link and o.link:match("item:(%d+)"))
            row.icon:SetTexture(icon(id or 0))
            row.text:SetText(U.linkName(o.link) or o.name or "?")
            local quality = id and select(3, U.itemInfo(id))
            local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
            if color then
                row.text:SetTextColor(color.r, color.g, color.b)
            else
                row.text:SetTextColor(1, 1, 1)
            end
            local dot = " " .. UI.C.dim .. L("•") .. "|r "
            fitLine(
                row.prices,
                UI.C.soft
                    .. L("Vendor")
                    .. "|r "
                    .. U.money(o.unit)
                    .. dot
                    .. UI.C.soft
                    .. L("AH")
                    .. "|r "
                    .. U.money(o.exit),
                U.money(o.unit) .. " " .. UI.C.dim .. "->|r " .. U.money(o.exit)
            )
            local gain = UI.C.good .. "+" .. U.money(math.floor(o.each)) .. "|r"
            local perDay = string.format("~%.1f/%s", o.perDay, L("day"))
            fitLine(row.gain, gain .. " " .. UI.C.soft .. L("each") .. "|r" .. dot .. perDay, gain .. dot .. perDay)
            row.cost:SetText(L("Cost") .. ": " .. U.money(math.ceil(o.unit * o.qty)))
            row.buy.offer = o
            row.index, row.link = o.index, o.link
            row.buy:SetText(L("Buy") .. " " .. o.qty)
            row:Show()
        else
            row:Hide()
        end
    end
    if #offers == 0 then
        view.buyNote:Show()
    else
        view.buyNote:Hide()
    end
    view.buyNote:SetText(L("Nothing here sells for more on the auction house."))
end
