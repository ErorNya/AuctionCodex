-- Shopping preview and seller controls.
local UI = ForeverFlip.UI
local F, U, L = UI.shared.F, UI.shared.U, UI.shared.L
local button, text, edit = UI.shared.button, UI.shared.text, UI.shared.editbox
local S = F.Shopping

local PAGE = 7
local SELLER_WIDTH, REVIEW_WIDTH = 488, 710
local ROW, HEADER, FOOTER = 43, 82, 50

-- A small paged window shared by the review, the item picker, and the local
-- seller list. Only the visible rows allocate frames.
local function window()
    if UI.shoppingDialog then
        return UI.shoppingDialog
    end
    local w = CreateFrame("Frame", "ForeverFlipShoppingReview", UIParent)
    UI.shoppingDialog = w
    w:SetSize(REVIEW_WIDTH, HEADER + PAGE * ROW + FOOTER)
    UI.scaleWindow(w, REVIEW_WIDTH, HEADER + PAGE * ROW + FOOTER)
    w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    w:SetFrameStrata("DIALOG")
    w:EnableMouse(true)
    local theme, colors = UI.theme, UI.theme.rgb
    theme.panel(w)
    UI.padWindow(w)
    w.close = UI.closeControl(w)
    local function caption(y, right, font)
        local label = text(w, "GameFontHighlightSmall")
        label:SetFontObject(font)
        label:SetPoint("TOPLEFT", w, "TOPLEFT", 18, y)
        label:SetPoint("RIGHT", w, "RIGHT", -right, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        return label
    end
    w.title = caption(-14, 44, theme.text("CodexReviewTitle", 16, colors.white))
    w.summary = caption(-45, 18, theme.text("CodexReviewSummary", 12, colors.soft))
    w.summary:SetWordWrap(true)
    w.empty = text(w, "GameFontHighlight")
    w.empty:SetFontObject(theme.text("CodexSellerEmpty", 14, colors.white))
    w.empty:SetPoint("TOP", w, "TOP", 0, -HEADER - 20)
    w.help = text(w, "GameFontHighlightSmall")
    w.help:SetFontObject(theme.text("CodexSellerHelp", 12, colors.muted))
    w.help:SetPoint("TOP", w.empty, "BOTTOM", 0, -9)
    w.help:SetWidth(SELLER_WIDTH - 48)
    w.help:SetWordWrap(true)
    w.help:SetJustifyH("CENTER")
    local function rule(y)
        local line = theme.rect(w, "ARTWORK", 0, colors.line)
        line:SetPoint("TOPLEFT", w, "TOPLEFT", 14, y)
        line:SetPoint("TOPRIGHT", w, "TOPRIGHT", -14, y)
        line:SetHeight(1)
        return line
    end
    rule(-HEADER)
    w.rows = {}
    local function control(label, width)
        return button(w, label, width, function(self)
            if self.action then
                self.action()
            end
        end)
    end
    for i = 1, PAGE do
        local y = -HEADER - (i - 1) * ROW
        local b = control("Choose", 174)
        b:SetPoint("RIGHT", w, "TOPRIGHT", -18, y - ROW / 2)
        b:SetHeight(28)
        local row = {
            title = caption(y - 6, 204, theme.text("CodexReviewRow", 13, colors.white)),
            info = caption(y - 23, 204, theme.text("CodexReviewDetail", 11, colors.muted)),
            button = b,
            line = rule(y - ROW),
        }
        w.rows[i] = row
    end
    w.prev, w.next, w.back, w.apply =
        control("‹", 42), control("›", 42), control("Cancel", 140), control("Import", 140)
    w.prev:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 18, 16)
    w.page = text(w, "GameFontHighlightSmall")
    w.page:SetWidth(92)
    w.page:SetJustifyH("CENTER")
    w.page:SetPoint("LEFT", w.prev, "RIGHT", 0, 0)
    w.next:SetPoint("LEFT", w.prev, "RIGHT", 92, 0)
    w.apply:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -18, 16)
    w.back:SetPoint("RIGHT", w.apply, "LEFT", -8, 0)
    w.price = edit(w, 100)
    w.price:SetPoint("RIGHT", w.back, "LEFT", -18, 0)
    w.price:Hide()
    w:SetScript("OnHide", function()
        w.preview = nil
        w.price:ClearFocus()
    end)
    return w
end

local function page(title, summary, rows, offset, render, refresh, sellers)
    local w = window()
    offset = math.max(0, math.min(offset or 0, math.floor((#rows - 1) / PAGE) * PAGE))
    local paged = #rows > PAGE
    local count = math.min(#rows - offset, PAGE)
    local footer = (paged or not sellers) and FOOTER or 8
    local height = sellers and (count == 0 and 104 or ROW * count) or PAGE * ROW
    w:SetSize(sellers and SELLER_WIDTH or REVIEW_WIDTH, HEADER + height + footer)
    local icon = sellers and "eye-off" or "shopping-cart"
    w.title:SetText(UI.theme.iconText(icon, 17, UI.theme.rgb.word) .. "  " .. title)
    w.summary:SetText(summary)
    w.empty:SetShown(sellers and count == 0 or false)
    w.help:SetShown(sellers and count == 0 or false)
    w.page:SetShown(paged)
    w.prev:SetShown(paged)
    w.next:SetShown(paged)
    w.page:SetText((offset / PAGE + 1) .. " / " .. math.max(1, math.ceil(#rows / PAGE)))
    w.prev:SetEnabled(offset > 0)
    w.next:SetEnabled(offset + PAGE < #rows)
    w.prev.action = function()
        refresh(offset - PAGE)
    end
    w.next.action = function()
        refresh(offset + PAGE)
    end
    w.price:Hide()
    w.back:Hide()
    w.apply:Hide()
    w.preview = nil
    for i, row in ipairs(w.rows) do
        local data = rows[offset + i]
        local name, info, label, action
        if data then
            name, info, label, action = render(data, offset)
        end
        row.line:SetShown(i < count or i == count and footer == FOOTER)
        row.title:SetText(name or "")
        row.info:SetText(info or "")
        row.button:SetShown(label ~= nil)
        row.button:SetText(label or "")
        row.button.action = action
        row.button:SetEnabled(action ~= nil)
    end
    w:Show()
    return w
end

function UI.showSellers(names)
    local scope = F.Engine.scope()
    local function show(offset)
        local rows = names or F.Sellers.names()
        local function render(name, at)
            local ignored = F.Sellers.ignored(name)
            return name,
                L(ignored and "Ignored" or "Allowed"),
                ignored and L("Allow seller") or L("Ignore seller"),
                function()
                    if F.Sellers.set(name, not ignored, scope) then
                        show(at)
                        UI.refresh()
                    else
                        window():Hide()
                    end
                end
        end
        local title = names and L("Ignore seller") or L("Ignored sellers")
        local w = page(
            title .. "   " .. UI.C.gold .. #rows .. "|r",
            UI.houseName() .. "   ·   " .. L("Purchase exclusions apply only to this auction house."),
            rows,
            offset,
            render,
            show,
            true
        )
        if #rows == 0 then
            w.empty:SetText(names and L("No known sellers.") or L("No sellers ignored here."))
            w.help:SetText(L("Select a deal with a known seller, then choose Ignore seller."))
        end
    end
    show()
end

local reasonText = {
    ignored = "Ignored item",
    unknown = "Unknown item. Search the auction house.",
    price = "No maximum price. Enter a price or a percentage.",
    filters = "Unsupported search filters. Kept as a draft.",
    range = "Invalid price range. Check the minimum and maximum.",
    invalid = "Invalid entry",
    choose = "Choose the item and variant to import.",
    duplicate = "Multiple rules for the same item",
    existing = "A purchase rule already exists.",
    house = "Return to the original auction house.",
    api = "Auctionator could not read this list.",
    limit = "Import limit reached (500 entries or 100,000 characters).",
}

local function plain(s)
    return (tostring(s or ""):gsub("[|%c]", " "))
end

local function summary(c)
    return string.format(
        L("Ready %d    Imported %d    Conflicts %d    Drafts %d    Skipped %d"),
        c.ready,
        c.imported,
        c.conflict,
        c.draft,
        c.skipped
    )
end

local function chooseItem(e, back, offset)
    local function render(item)
        return plain(item.name),
            item.key,
            L("Choose"),
            function()
                e.key, e.label = item.key, item.name
                back()
            end
    end
    local w = page(L("Choose the item and variant to import."), plain(e.name), e.choices, offset, render, function(at)
        chooseItem(e, back, at)
    end)
    w.back:Show()
    w.back.action = back
end

function UI.previewShopping(p, offset)
    local c = S.review(p)
    UI.lastShoppingPreview = p
    local function refresh(at)
        UI.previewShopping(p, at)
    end
    local function render(e, at)
        local function back()
            refresh(at)
        end
        local title = plain(e.label or e.name or e.raw)
        if e.key then
            title = title .. "   [" .. plain(e.key) .. "]"
        end
        if e.qty then
            title = title .. "   ×" .. e.qty
        end
        if e.min then
            title = title
                .. "   "
                .. U.plainMoney(e.min)
                .. " – "
                .. (e.max and U.plainMoney(e.max) or e.percent and e.percent .. "%" or "…")
        elseif e.max then
            title = title .. "   " .. U.plainMoney(e.max)
        elseif e.percent then
            title = title .. "   " .. e.percent .. "%"
        end
        local info = e.reason and UI.C.warn .. L(reasonText[e.reason]) .. "|r"
            or UI.C.good .. (e.imported and L("Imported") or L("Ready to import")) .. "|r"
        if e.reason == "choose" then
            return title, info, L("Choose"), function()
                chooseItem(e, back)
            end
        elseif e.reason == "unknown" then
            return title,
                info,
                L("Search"),
                function()
                    local w = window()
                    w.summary:SetText(L("checking..."))
                    if
                        not S.resolveDraft(p, e, function()
                            if w:IsShown() and w.preview == p then
                                back()
                            end
                        end)
                    then
                        w.summary:SetText(L("Unknown item. Search the auction house."))
                    end
                end
        elseif e.reason == "price" then
            return title,
                info,
                L("Set maximum"),
                function()
                    local w = window()
                    w.price:SetText("")
                    w.price:Show()
                    w.price:SetFocus()
                    w.back:Show()
                    w.back.action = back
                    w.summary:SetText(title .. "   " .. L("Enter a maximum, e.g. 1g 25s or 80%."))
                    w.apply:SetText(L("Apply"))
                    w.apply:Show()
                    w.apply:SetEnabled(true)
                    w.apply.action = function()
                        local max, percent = S.parseMax(w.price:GetText())
                        if (max or percent) and S.validRange(e.min, max) then
                            e.max, e.percent = max, percent
                            w.price:ClearFocus()
                            back()
                        else
                            w.summary:SetText(L(reasonText.range))
                        end
                    end
                end
        end
        return title, info
    end
    local title = p.error and L(reasonText[p.error]) or L("Review shopping list")
    local w = page(title, summary(c), p.rows, offset, render, refresh)
    w.preview = p
    w.apply:Show()
    w.apply:SetText(L("Import"))
    w.apply:SetEnabled(c.ready > 0)
    w.apply.action = function()
        local counts = S.applyPreview(p)
        F.Engine.notify(summary(counts))
        UI.refresh()
        refresh(offset)
    end
end

function UI.auctionatorShopping()
    local names = F.Compat.auctionatorLists()
    local function render(name)
        return plain(name), "", L("Choose"), function()
            UI.previewShopping(S.preview(nil, name))
        end
    end
    local function show(offset)
        page(L("From Auctionator"), L("Choose a shopping list to review."), names, offset, render, show)
    end
    show()
end
